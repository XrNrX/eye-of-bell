extends RefCounted
## A hero's own numbers (docs/code_review.md S3). `Party.Member.base` is one, copied from the class (CharacterDef) when the run
## begins, raised by levels and saved. `Party.stats(m)` returns a copy with gear and buffs applied: read that, never the
## shared CharacterDef. The field names are CharacterDef's, so CombatRules takes either.

const SaveData := preload("res://scripts/save_data.gd")
const Levelling := preload("res://scripts/levelling.gd")

## The whole numbers, which are saved. (trap_set_time is a fraction and is saved beside them.)
const WHOLE := ["max_hp", "max_mana", "attack", "defence", "speed", "damage_min", "damage_max",
		"dexterity", "crit_base", "finesse_crit", "spell_crit", "helpless_crit",
		"strength", "constitution", "intelligence", "wisdom", "charisma"]

var max_hp := 0
var max_mana := 0
var attack := 0
var defence := 0
var speed := 0
var damage_min := 0
var damage_max := 0
var dexterity := 10
var crit_base := 0
var finesse_crit := 0
var spell_crit := 0
var helpless_crit := 0
var trap_set_time := 1.0
var strength := 10
var constitution := 10
var intelligence := 10
var wisdom := 10
var charisma := 10
# What the scores add, worked out by Party.stats (never saved: they follow from the scores).
var hit_bonus := 0           # Percentage points to hit with any weapon (Dexterity).
var melee_bonus := 0         # Melee and thrown damage, added to the minimum (Strength).
var melee_max_bonus := 0     # ...and to the maximum (Strength's cycle raises the maximum first).
var spell_damage_bonus := 0  # Damage spells (Intelligence, a Mage).
var heal_bonus := 0          # Heal spells (Wisdom, a Cleric).
var song_bonus := 0          # Percent stronger songs (Charisma, a Bard).
var charm := 0               # Charisma spent: monsters that could hit two heroes pick the other one more often.


## Take every number from a CharacterDef (or from another of these).
func take(source: Object) -> void:
	for key in WHOLE:
		set(key, source.get(key))
	trap_set_time = source.get("trap_set_time")


## Work the six scores into the other numbers: every point above the class's own score is a small step up, every one below it (a
## poor roll on the party screen) the same step down (Levelling.score_gains). Party.stats and the party screen both use this.
func apply_scores(class_def: Resource) -> void:
	var up := {}
	for key in Levelling.SCORES:
		up[key] = Levelling.score_gains(key, int(get(key)) - int(class_def.get(key)), class_def.magic)
	max_hp = maxi(1, max_hp + int(up.constitution.hp))
	max_mana = maxi(0, max_mana + int(up.intelligence.get("mana", 0)) + int(up.wisdom.get("mana", 0)) + int(up.charisma.get("mana", 0)))
	melee_bonus = int(up.strength.min_damage)
	melee_max_bonus = int(up.strength.max_damage)
	hit_bonus = int(up.strength.hit) + int(up.dexterity.hit)
	charm = int(up.charisma.get("charm", 0))
	song_bonus = Levelling.SONG_STEP * int(up.charisma.get("song", 0))
	spell_damage_bonus = int(up.intelligence.get("spell", 0))
	heal_bonus = int(up.wisdom.get("heal", 0))
	dexterity = class_def.dexterity + int(up.dexterity.crit)  # Crit reads Dexterity: 1% for every crit step.


## Strength's share of a blow (melee, fists, throws). A weak arm never takes the damage under 1.
func add_melee_bonus() -> void:
	damage_min = maxi(1, damage_min + melee_bonus)
	damage_max = maxi(damage_min, damage_max + melee_max_bonus)


func to_data() -> Dictionary:
	var out := {"trap_set_time": trap_set_time}
	for key in WHOLE:
		out[key] = get(key)
	return out


## Put saved numbers on top of what is here (a number the save lacks stays as it is).
func from_data(d: Dictionary) -> void:
	for key in WHOLE:
		if d.has(key):
			set(key, int(d[key]))
	trap_set_time = float(d.get("trap_set_time", trap_set_time))


## "" if this saved block is usable. Node-free, like every validate_state.
static func data_error(d: Variant) -> String:
	if not d is Dictionary:
		return "The saved hero stats are damaged."
	for key in d:
		if not SaveData.is_number(d[key]):
			return "The saved hero stats are damaged."
	return ""
