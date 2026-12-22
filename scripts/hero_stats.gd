extends RefCounted
## A hero's own numbers (docs/code_review.md S3). `Party.Member.base` is one, copied from the class (CharacterDef) when the run
## begins, raised by levels and saved. `Party.stats(m)` returns a copy with gear and buffs applied: read that, never the
## shared CharacterDef. The field names are CharacterDef's, so CombatRules takes either.

const SaveData := preload("res://scripts/save_data.gd")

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
var charm := 0               # Charisma spent: monsters that could hit two heroes pick the other one more often.


## Take every number from a CharacterDef (or from another of these).
func take(source: Object) -> void:
	for key in WHOLE:
		set(key, source.get(key))
	trap_set_time = source.get("trap_set_time")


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
