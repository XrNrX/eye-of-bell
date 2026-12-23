extends RefCounted
## THE PARTY THE PLAYER CHOSE on the party screen (roadmap 8b, party_screen.gd), waiting for main.tscn to build it. Party._ready
## reads it, so starting the same run again (Game over's Restart reloads the scene) keeps the choice. The main menu clears it.

const Levelling := preload("res://scripts/levelling.gd")

## The hero_index standing in each position (Party.formation), or empty for the ready-made order.
static var formation: Array[int] = []
## hero_index -> their rolled scores (score -> value). A hero with no entry has the class's own.
static var scores := {}


static func clear() -> void:
	formation = []
	scores = {}


## The six scores a hero starts with: rolled, or the class's.
static func scores_for(hero_index: int, class_def: Resource) -> Dictionary:
	return scores.get(hero_index, Levelling.class_scores(class_def)).duplicate()
