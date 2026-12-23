extends Resource
## EVERY CLASS IN THE GAME (roadmap Phase C; docs/design/new_classes_plan.md): the one list the party screen and saves read,
## data/classes.tres. A new class is a file in data/party/ and a line there. The first class of each role is its ready-made hero.

const PATH := "res://data/classes.tres"
const ROLES := ["front", "healer", "sneak", "caster"]
const ROLE_NAMES := {"front": "FRONT", "healer": "HEALER", "sneak": "SNEAK", "caster": "CASTER"}

@export var classes: Array[Resource] = []  # CharacterDef


## The class with this id, or null.
static func find(class_id: String) -> Resource:
	for def in load(PATH).classes:
		if def.class_id == class_id:
			return def
	return null


## The classes a player may choose for a role, in the list's order. One whose abilities are not built is offered in debug builds only.
static func offered(role: String, debug := OS.is_debug_build()) -> Array:
	return load(PATH).classes.filter(func(def): return def.role == role and (debug or not def.unfinished))  # for def in classes: keep it if ...


## The class `by` steps along from this one in its role, round and round.
static func step(def: Resource, by: int) -> Resource:
	var all := offered(def.role)
	return all[posmod(all.find(def) + by, all.size())]
