extends RefCounted
## A hero's own numbers (docs/code_review.md S3). `Party.Member.base` is one, copied from the class (CharacterDef) when the run
## begins, raised by levels and saved. `Party.stats(m)` returns a copy with gear and buffs applied: read that, never the
## shared CharacterDef. The field names are CharacterDef's, so CombatRules takes either.

const SaveData := preload("res://scripts/save_data.gd")

## The whole numbers, which are saved. (trap_set_time is a fraction and is saved beside them.)
const WHOLE := ["max_hp", "max_mana", "attack", "defence", "speed", "damage_min", "damage_max",
		"dexterity", "crit_base", "finesse_crit", "spell_crit", "helpless_crit"]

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
