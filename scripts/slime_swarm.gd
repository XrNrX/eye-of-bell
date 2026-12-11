extends Node
## The slime swarm (built on request; only the test room has swarm slimes so far). The node "SlimeSwarm" (group "slime_swarm"),
## made by the dungeon builder, watches every monster whose MonsterDef has a `merge_into` (the "Swarm" group: Slime -> Ooze ->
## Megaslimezoid -> Gloopocalypse, data/monsters/swarm_*.tres).
## - Turns: the game is real time, so the swarm keeps its own turn clock, TURN_SECONDS a turn (paused with the game). Every
##   MERGE_EVERY turns it looks for clusters: MERGE_EVERY - 1 it WARNS (the slimes in a cluster stop, wobble and glow, and a gloopy
##   sound plays), on the next turn the warned ones that still touch MERGE. Only slimes within AWAKE_RANGE tiles of the party
##   gather (a swarm across the level does not merge unseen).
## - A cluster is merge_size (3) or more slimes of the same kind touching side by side (not corners). A slime in a doorway or a
##   narrow corridor (walls on both sides) never joins one, so doors and corridors keep clusters apart.
## - A merge: one monster of the next tier on the tile nearest the cluster's middle, with HP_FACTOR (1.5) times the cluster's
##   combined HP (Monster.max_hp_override) and the tier's own attack. The slimes it is made of go without a death: no XP, no loot.
## - A death: a monster with `split_into` breaks into `split_count` of the tier below on the free tiles nearest its body
##   (a Megaslimezoid into 4 Oozes); they sit out REST_CHECKS merge checks first.
## The wobble and glow are a PLACEHOLDER drawn in code (Monster._process); the rule is a PixelLab VFX effect for anything kept.

const DungeonMap := preload("res://scripts/dungeon_map.gd")

const TURN_SECONDS := 1.8
const MERGE_EVERY := 3
const HP_FACTOR := 1.5
const REST_CHECKS := 2
const AWAKE_RANGE := 8  # Tiles (diagonals count one) from the party within which slimes merge.
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var turn := 0
var clock := 0.0
var merges: Array = []  # For tests: {"from": kind, "into": kind, "count", "hp", "cell"} per merge.
var splits: Array = []  # For tests: {"from": kind, "into": kind, "count", "cell"} per split.


func _ready() -> void:
	add_to_group("slime_swarm")


func _process(delta: float) -> void:
	clock += delta
	while clock >= TURN_SECONDS:
		clock -= TURN_SECONDS
		next_turn()


## One turn of the swarm's clock: a warning the turn before a merge, the merge on every MERGE_EVERY-th.
func next_turn() -> void:
	turn += 1
	if turn % MERGE_EVERY == MERGE_EVERY - 1:
		warn()
	elif turn % MERGE_EVERY == 0:
		merge()


## The slimes that could merge now: swarm kinds below the top tier, alive, free of statuses (a held or polymorphed one does not),
## not resting after a split, near the party, and not in a doorway or narrow corridor.
func ready_slimes() -> Array:
	# filter() keeps each monster the test says true for. By hand it is:
	#   var out := []
	#   for mon in get_tree().get_nodes_in_group("monsters"):
	#       if _can_merge(mon):
	#           out.append(mon)
	#   return out
	return get_tree().get_nodes_in_group("monsters").filter(func(mon): return _can_merge(mon))


func _can_merge(mon: Node) -> bool:
	return is_instance_valid(mon) and not mon.dying and str(mon.def.get("merge_into")) != "" and mon.statuses.is_empty() \
			and mon.merge_rest <= 0 and open_tile(mon.cell) and _near_party(mon.cell)


static func _near_party(c: Vector2i) -> bool:
	var d := c - DungeonMap.player_cell
	return maxi(absi(d.x), absi(d.y)) <= AWAKE_RANGE


## Can a slime on this tile be part of a cluster? Not in a doorway, and not in a corridor one tile wide.
static func open_tile(c: Vector2i) -> bool:
	if DungeonMap.is_door(c):
		return false
	var walled_ew := DungeonMap.is_wall(c + Vector2i(1, 0)) and DungeonMap.is_wall(c + Vector2i(-1, 0))
	var walled_ns := DungeonMap.is_wall(c + Vector2i(0, 1)) and DungeonMap.is_wall(c + Vector2i(0, -1))
	return not walled_ew and not walled_ns


## Groups of slimes of one kind touching side by side, merge_size or more in a group.
func clusters(slimes: Array) -> Array:
	var by_cell := {}
	for mon in slimes:
		by_cell[mon.cell] = mon
	var seen := {}
	var out := []
	for mon in slimes:
		if seen.has(mon):
			continue
		var group := [mon]
		seen[mon] = true
		var i := 0
		while i < group.size():  # Spread out from the first slime to every touching one of the same kind.
			var here: Node = group[i]
			i += 1
			for dir in DIRS:
				var other = by_cell.get(here.cell + dir)
				if other != null and not seen.has(other) and other.def == mon.def:
					seen[other] = true
					group.append(other)
		if group.size() >= int(mon.def.merge_size):
			out.append(group)
	return out


## The turn before a merge: every slime in a cluster stops, wobbles and glows, and the swarm gloops.
func warn() -> void:
	var found := clusters(ready_slimes())
	for group in found:
		for mon in group:
			mon.merge_warned = true
	if not found.is_empty():
		get_tree().call_group("audio", "play", "slime_gloop")


## The merge: the warned slimes that still form a cluster become one of the next tier. Every slime's warning and one turn of
## its rest after a split are used up.
func merge() -> void:
	# filter() again: of the slimes that could merge, only the ones warned last turn. By hand:
	#   var warned := []
	#   for mon in ready_slimes():
	#       if mon.merge_warned:
	#           warned.append(mon)
	var warned := ready_slimes().filter(func(mon): return mon.merge_warned)
	for group in clusters(warned):
		merge_group(group)
	for mon in get_tree().get_nodes_in_group("monsters"):
		if mon.get("merge_warned") != null:
			mon.merge_warned = false
			mon.merge_rest = maxi(0, mon.merge_rest - 1)


## Merge one cluster into a monster of the next tier.
func merge_group(group: Array) -> Node:
	var dungeon := get_parent()
	var kind: Resource = group[0].def
	# reduce() folds the whole list into one value, carried from slime to slime (the accumulator, here a dictionary). By hand:
	#   var total := {"hp": 0, "count": 0, "sum": Vector2.ZERO, "holds": true}
	#   for mon in group:
	#       total.hp += mon.hp
	#       total.count += 1
	#       total.sum += Vector2(mon.cell)
	#       total.holds = total.holds and mon.holds_ground
	var total: Dictionary = group.reduce(func(acc: Dictionary, mon: Node) -> Dictionary:
		acc.hp += mon.hp
		acc.count += 1
		acc.sum += Vector2(mon.cell)
		acc.holds = acc.holds and mon.holds_ground
		return acc, {"hp": 0, "count": 0, "sum": Vector2.ZERO, "holds": true})
	var middle: Vector2 = total.sum / float(total.count)
	# reduce() with no starting value begins from the first slime and keeps whichever is nearer the middle. By hand:
	#   var keeper = group[0]
	#   for mon in group:
	#       if Vector2(mon.cell).distance_to(middle) < Vector2(keeper.cell).distance_to(middle):
	#           keeper = mon
	var keeper: Node = group.reduce(func(best: Node, mon: Node) -> Node:
		return mon if Vector2(mon.cell).distance_to(middle) < Vector2(best.cell).distance_to(middle) else best)
	var cell: Vector2i = keeper.cell
	var into: Resource = load(kind.merge_into)
	var hp := ceili(total.hp * HP_FACTOR - 0.001)
	for mon in group:
		mon.free()  # Gone at once (its tiles too), with no death: no XP, no loot, no kill news.
	var merged: Node = dungeon.spawn_monster(into, cell)
	merged.max_hp_override = hp
	merged.hp = hp
	merged.holds_ground = total.holds
	merges.append({"from": kind, "into": into, "count": total.count, "hp": hp, "cell": cell})
	get_tree().call_group("audio", "play", "slime_gloop", 0.0, 0.7)
	get_tree().call_group("hud", "show_message", "%d %ss merge into %s %s." % [total.count, str(kind.display_name).to_lower(),
			_article(into.display_name), str(into.display_name).to_lower()])
	get_tree().call_group("banter", "event", "slime_merged", {"monster": into.display_name, "count": total.count})
	return merged


## A swarm monster with split_into died on `cell`: split_count of the tier below come out of it, on the free tiles nearest.
func split(kind: Resource, cell: Vector2i) -> Array:
	if str(kind.get("split_into")) == "" or int(kind.split_count) <= 0:
		return []
	var dungeon := get_parent()
	var into: Resource = load(kind.split_into)
	var pieces := []
	for c in _free_tiles_near(cell, int(kind.split_count)):
		var piece: Node = dungeon.spawn_monster(into, c)
		piece.merge_rest = REST_CHECKS
		pieces.append(piece)
	if not pieces.is_empty():
		splits.append({"from": kind, "into": into, "count": pieces.size(), "cell": cell})
		get_tree().call_group("hud", "show_message", "The %s splits into %d %ss." % [str(kind.display_name).to_lower(),
				pieces.size(), str(into.display_name).to_lower()])
	return pieces


## Up to `count` free floor tiles, nearest first (a walk outward from `cell` over open floor): none with a monster or the party.
func _free_tiles_near(cell: Vector2i, count: int) -> Array:
	var out := []
	var seen := {cell: true}
	var queue := [cell]
	while not queue.is_empty() and out.size() < count:
		var c: Vector2i = queue.pop_front()
		if not DungeonMap.occupied.has(c) and c != DungeonMap.player_cell:
			out.append(c)
		for dir in DIRS:
			var n: Vector2i = c + dir
			if not seen.has(n) and not DungeonMap.is_blocked(n) and seen.size() < 64:
				seen[n] = true
				queue.append(n)
	return out


static func _article(word: String) -> String:
	return "an" if word.substr(0, 1).to_lower() in ["a", "e", "i", "o", "u"] else "a"
