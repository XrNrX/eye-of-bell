extends RefCounted
## THE PARTY THE PLAYER CHOSE on the party screen (roadmap 8b, party_screen.gd), waiting for main.tscn to build it. Party._ready
## reads it, so starting the same run again (Game over's Restart reloads the scene) keeps the choice. The main menu clears it.
## Loading a save sets it from the saved party (save_game.gd calls `take`), so Restart then starts with THAT party, fresh.

const Levelling := preload("res://scripts/levelling.gd")
const ClassList := preload("res://scripts/class_list.gd")

## The hero_index standing in each position (Party.formation), or empty for the ready-made order.
static var formation: Array[int] = []
## hero_index -> class id. A hero with no entry has the ready-made class (Party.hero_defs in main.tscn).
static var classes := {}
## hero_index -> their rolled scores (score -> value). A hero with no entry has the class's own.
static var scores := {}

## hero_index -> the name the player gave them. No entry: their own.
static var names := {}
## hero_index -> which portrait (portraits.gd). No entry: the class's own, 0.
static var looks := {}

const NAME_MAX := 14


## A name fit to use: letters, single spaces, hyphens and apostrophes, at most NAME_MAX long. "" when nothing is left.
static func clean_name(text: String, trim := true) -> String:
	var out := ""
	for c in text:
		var letter := c.to_lower() != c.to_upper()
		if letter or ((c == " " or c == "-" or c == "'") and out != "" and not out.right(1) in [" ", "-", "'"]):
			out += c
	out = out.left(NAME_MAX)
	return out.strip_edges() if trim else out


static func clear() -> void:
	formation = []
	classes = {}
	scores = {}
	names = {}
	looks = {}


## The heroes of a loaded save become the choice: who they are and where they stand, not their level, wounds or gear.
static func take(party: Node) -> void:
	clear()
	formation.assign(party.formation)
	for m in party.members:
		classes[m.hero_index] = m.class_id()
		scores[m.hero_index] = m.start.duplicate()
		if m.own_name != "":
			names[m.hero_index] = m.own_name
		if m.look != 0:
			looks[m.hero_index] = m.look


## The class this hero has: the one chosen, else `ready_made`.
static func class_for(hero_index: int, ready_made: Resource) -> Resource:
	var def := ClassList.find(str(classes.get(hero_index, "")))
	return def if def != null else ready_made


## The six scores a hero starts with: rolled, or the class's.
static func scores_for(hero_index: int, class_def: Resource) -> Dictionary:
	return scores.get(hero_index, Levelling.class_scores(class_def)).duplicate()
