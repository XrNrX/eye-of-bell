extends RefCounted
## Broken rests (roadmap 7h.4; rules in docs/combat_design.md "Broken rests"): how likely something finds a resting party, where it can
## appear, and what it is. Static helpers only: scripts/camp.gd rolls the dice and runs the show. What comes is an ordinary monster with
## `Monster.intruder` set: it pays no XP, drops nothing, and no puzzle counts it.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")
const CampZone := "res://levels/camp_zone.gd"

const ROLLS := [10.0, 20.0, 30.0]    # Seconds into the rest.
const CHANCE_SPOT := 0.03            # At a camp spot, or beside a campfire.
const CHANCE_DEAD_END := 0.06        # Only one way off the tile.
const CHANCE_OPEN := 0.12
const WATCH_SHARE := 0.5             # A minion keeps watch.
const STEPS_AWAY := 2
const TWO_COME := 0.5                # Otherwise one.
const KINDS := ["res://data/monsters/plague_rat.tres", "res://data/monsters/slime.tres", "res://data/monsters/skeleton.tres",
		"res://data/monsters/goblin.tres"]
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]  # N, W, S, E, as Player.DIRS.

const BROKEN_FLAG := "camp.broken"   # The last rest was broken: the next one to last 10 s is left alone. A run flag, so it is saved.
const WOKEN_FLAG := "camp.woken"     # The groggy line is still owed, once what came is dead.


## The chance at each roll on this tile (0: never).
static func chance(cell: Vector2i, watched := false) -> float:
	if DungeonMap.level_id == CampZone or DungeonMap.tuning != null:  # The Hearth Coal's room, and the Gauntlet.
		return 0.0
	var out := CHANCE_OPEN
	if DungeonMap.camp_spot_at(cell) or _by_a_campfire(cell):
		out = CHANCE_SPOT
	elif ways_off(cell) <= 1:
		out = CHANCE_DEAD_END
	return out * (WATCH_SHARE if watched else 1.0)


## How many of the tile's four sides are neither wall nor shut door.
static func ways_off(cell: Vector2i) -> int:
	return DIRS.filter(func(d): return not DungeonMap.is_blocked(cell + d)).size()


static func _by_a_campfire(cell: Vector2i) -> bool:
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			if DungeonMap.is_campfire(cell + Vector2i(x, y)):
				return true
	return false


## The free tiles two steps from the party that it has a clear line to, the ones in front of it first.
static func tiles(cell: Vector2i, facing: int) -> Array:
	var seen := {cell: true}
	var edge := [cell]
	for i in STEPS_AWAY:
		var next := []
		for from in edge:
			for d in DIRS:
				var to: Vector2i = from + d
				if not seen.has(to) and _free(to):
					seen[to] = true
					next.append(to)
		edge = next
	var out := edge.filter(func(c): return DungeonMap.has_line_of_sight(c, cell))
	var ahead: Vector2i = DIRS[facing]
	var front := func(c: Vector2i) -> int: return (c - cell).x * ahead.x + (c - cell).y * ahead.y
	out.sort_custom(func(a, b):
		if front.call(a) != front.call(b):
			return front.call(a) > front.call(b)
		return a.y < b.y or (a.y == b.y and a.x < b.x))  # (Any fixed order will do.)
	return out


static func _free(cell: Vector2i) -> bool:
	return not (DungeonMap.is_blocked(cell) or DungeonMap.is_stairs(cell) or DungeonMap.is_campfire(cell) or DungeonMap.is_brazier(cell)
			or DungeonMap.is_altar(cell) or DungeonMap.is_occupied(cell) or DungeonMap.is_sealed(cell))


## One or two monsters step out of the dark. Returns them (none if there is no tile for them).
static func come(dungeon: Node, cell: Vector2i, facing: int) -> Array:
	var spots := tiles(cell, facing)
	var out := []
	var count := 2 if CombatRules.rng().randf() < TWO_COME else 1
	for i in mini(count, spots.size()):
		var kind: String = KINDS[CombatRules.rng().randi_range(0, KINDS.size() - 1)]
		var monster: Node = dungeon.spawn_monster(load(kind), spots[i])
		monster.intruder = true
		out.append(monster)
	return out


## Is anything that broke a rest still alive?
static func any_left(tree: SceneTree) -> bool:
	return tree.get_nodes_in_group("monsters").any(func(m): return is_instance_valid(m) and m.intruder and not m.dying and m.hp > 0)
