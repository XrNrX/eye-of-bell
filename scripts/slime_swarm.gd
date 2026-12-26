extends Node
## The slime swarm (built on request; only the test room has swarm slimes so far). The node "SlimeSwarm" (group "slime_swarm"),
## made by the dungeon builder, decides what every swarm slime (a MonsterDef with a `merge_into`: Slime -> Ooze -> Megaslimezoid
## -> Gloopocalypse, data/monsters/swarm_*.tres) does on its move turn. The walker's turn asks take_turn() AFTER its own attack
## check, so the order of what a slime does, highest first, is:
##   a. ATTACK: the party is in reach. It fights (it does not run off mid-fight). That is the walker's turn, before it asks.
##   b. MERGE: it touches one or more others side by side: they all merge at once into one bigger slime.
##   c. REGROUP: other slimes are within REGROUP_RANGE steps of walking (the grid path, not a straight line). The whole cluster
##      (every slime linked to it by such walks) heads for one shared meeting point: the tile nearest the cluster's average
##      position that can be walked on and is more than PARTY_CLEAR tiles from the party. It is worked out again every turn, and
##      the path there costs NEAR_PARTY_COST extra on each tile beside the party, so they go round the party, not past it.
##   d. NORMAL: nothing to merge with. It chases or wanders like any monster.
## - Size: every swarm slime has a size, how many small slimes it is made of (MonsterDef.swarm_size for a fresh one; a merged one
##   keeps its own, Monster.swarm_size, saved). A merge adds the sizes up and the result is the biggest kind of the family whose
##   swarm_size fits: Slime 1 (small), Ooze 2 (big), Megaslimezoid 3 (the SUPER slime), Gloopocalypse 6 (the top: it never merges).
##   Its HP is the parts' HP added up (and its maximum their maximums); the bigger kinds are drawn bigger and have their own numbers.
## - Merging needs every slime in it on an open tile (not a doorway or a one-tile corridor: open_tile), so doors and corridors keep
##   slimes apart; the meeting point is always an open tile. Only slimes within AWAKE_RANGE tiles of the party join in, so a swarm
##   across the level does not grow unseen.
## - A death: a monster with `split_into` breaks into `split_count` of the tier below on the free tiles nearest its body; they sit
##   out REST_TURNS of their own turns before they regroup or merge.
## - Debug: SlimeSwarm.debug_log (the test room's / key) prints every swarm slime's state and target tile on each of its turns.
## The merge's look is the PixelLab effect art/spells/slime_merge/merge_sheet.png (spell_effects.slime_merge); the code-drawn wobble
## (Monster._merge_wobble) is only its fallback when the sheet is missing.

const DungeonMap := preload("res://scripts/dungeon_map.gd")

const REGROUP_RANGE := 5    # Steps of walking within which another slime pulls it into a regroup.
const PARTY_CLEAR := 2      # The meeting point is never within this many tiles of the party (diagonals count one).
const NEAR_PARTY_COST := 10 # Extra path cost of a tile beside the party, so a regrouping slime goes round it.
const AWAKE_RANGE := 8      # Tiles (diagonals count one) from the party within which slimes regroup and merge.
const REST_TURNS := 3       # Turns a slime that has just split off sits out before it regroups or merges.
const MEET_SEARCH := 8      # How far round the cluster's middle to look for a meeting point.
const PATH_LIMIT := 60      # Most path cost looked at when walking to the meeting point.
const MERGE_WOBBLE := 1.0   # Seconds the new slime wobbles and glows after a merge (only when the merge effect's sheet is missing).
const MERGE_REVEAL := 0.45  # Seconds into the merge effect (art/spells/slime_merge) when the new slime appears: as the splat bursts.
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static var debug_log := false  # Print each slime's state and target every turn (test room: the / key).

var merges: Array = []     # For tests: {"from": [kinds], "into": kind, "count", "size", "hp", "cell"} per merge.
var splits: Array = []     # For tests: {"from": kind, "into": kind, "count", "cell"} per split.
var log_lines: Array = []  # For tests: the debug lines (kept whether or not they are printed), last 200.
var last_merged: Node = null  # For tests: the slime the last merge made.


func _ready() -> void:
	add_to_group("slime_swarm")


## A swarm slime's move turn (the walker's turn asks, once it is sure it cannot strike the party). Returns what it decided:
## {"state": "merge" | "regroup" | "normal" | "rest", "dir": the step to take (ZERO: stay), "target": the meeting point or null,
## "leader": the slime that will perform the merge}. After a "merge" the slime that asked is part of a merge that happens at the end of
## the frame (request_merge): it must do nothing more.
func take_turn(mon: Node) -> Dictionary:
	var plan := _decide(mon)
	_log(mon, plan)
	return plan


func _decide(mon: Node) -> Dictionary:
	if mon.is_merging:  # Already part of a merge waiting for the end of the frame: it does nothing else.
		return {"state": "merge", "dir": Vector2i.ZERO, "target": null}
	if mon.merge_rest > 0:
		mon.merge_rest -= 1
		return {"state": "rest", "dir": Vector2i.ZERO, "target": null}
	if not can_join(mon):
		return {"state": "normal", "dir": Vector2i.ZERO, "target": null}
	# b. Touching others: merge now.
	var group := touching_group(mon)
	if group.size() >= 2:
		var leader = request_merge(group)
		if leader != null:
			return {"state": "merge", "dir": Vector2i.ZERO, "target": null, "leader": leader}
	# c. Others a short walk away: regroup.
	var cluster := regroup_cluster(mon)
	if cluster.size() < 2:
		return {"state": "normal", "dir": Vector2i.ZERO, "target": null}
	var target = meeting_point(cluster)
	if target == null:
		return {"state": "normal", "dir": Vector2i.ZERO, "target": null}
	return {"state": "regroup", "dir": path_step(mon, target), "target": target}


## Can this monster regroup and merge now? A swarm kind below the top, alive, free of statuses (a held or polymorphed one does
## not), not resting after a split, near the party.
func can_join(mon: Node) -> bool:
	return is_instance_valid(mon) and not mon.dying and not mon.is_merging and str(mon.def.get("merge_into")) != "" and mon.statuses.is_empty() \
			and mon.merge_rest <= 0 and _near_party(mon.cell) and not top_dead()


## Once the biggest slime of the swarm has been killed, the swarm grows no bigger for the run: no swarm slime merges or regroups again, so
## what is left of it can only shrink (pieces still split off as they die) and every piece can simply be killed.
const TOP_DEAD_FLAG := "swarm.top_dead"
## "The biggest" must be a grown slime, a Megaslimezoid's size or more: killing one small slime among equals does not end the merging.
const GROWN_SIZE := 3


## A swarm slime has died (Monster._die, before any pieces come out of it). If it was grown and nothing alive in the swarm is bigger, the
## swarm is broken: from now on nothing merges or regroups. (The Gloopocalypse, the biggest kind, always is.)
func slime_died(mon: Node) -> void:
	var size := size_of(mon)
	if size < GROWN_SIZE:
		return
	for other in get_tree().get_nodes_in_group("monsters"):
		if other != mon and is_instance_valid(other) and not other.dying and str(other.def.resource_path).contains("swarm_") and size_of(other) > size:
			return  # A bigger one is still alive: that one is the biggest.
	DungeonMap.set_flag(TOP_DEAD_FLAG, true)


static func top_dead() -> bool:
	return bool(DungeonMap.flag(TOP_DEAD_FLAG, false))


## Every swarm slime that could take part now.
func joiners() -> Array:
	# filter() keeps each monster the test says true for. By hand it is:
	#   var out := []
	#   for mon in get_tree().get_nodes_in_group("monsters"):
	#       if can_join(mon):
	#           out.append(mon)
	#   return out
	return get_tree().get_nodes_in_group("monsters").filter(func(mon): return can_join(mon))


static func _near_party(c: Vector2i) -> bool:
	return tiles_apart(c, DungeonMap.player_cell) <= AWAKE_RANGE


static func tiles_apart(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Can a slime on this tile be part of a merge? Not in a doorway, and not in a corridor one tile wide.
static func open_tile(c: Vector2i) -> bool:
	if DungeonMap.is_door(c):
		return false
	var walled_ew := DungeonMap.is_wall(c + Vector2i(1, 0)) and DungeonMap.is_wall(c + Vector2i(-1, 0))
	var walled_ns := DungeonMap.is_wall(c + Vector2i(0, 1)) and DungeonMap.is_wall(c + Vector2i(0, -1))
	return not walled_ew and not walled_ns


## The slimes touching `mon` side by side, and the ones touching those, all on open tiles (`mon` first). One slime alone: [mon].
func touching_group(mon: Node) -> Array:
	if not open_tile(mon.cell):
		return [mon]
	var by_cell := {}
	for other in joiners():
		if open_tile(other.cell):
			by_cell[other.cell] = other
	var group := [mon]
	var seen := {mon: true}
	var i := 0
	while i < group.size():  # Spread out from `mon` to every touching slime.
		var here: Node = group[i]
		i += 1
		for dir in DIRS:
			var other = by_cell.get(here.cell + dir)
			if other != null and not seen.has(other):
				seen[other] = true
				group.append(other)
	return group


## How many steps of walking each tile within `limit` is from `from` (walls and shut doors stop it, the party's tile too; other
## monsters do not, since a slime can wait for one to move).
static func walk_steps(from: Vector2i, limit: int) -> Dictionary:
	var steps := {from: 0}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		if steps[c] >= limit:
			continue
		for dir in DIRS:
			var n: Vector2i = c + dir
			if not steps.has(n) and not DungeonMap.is_blocked(n) and n != DungeonMap.player_cell:
				steps[n] = steps[c] + 1
				queue.append(n)
	return steps


## The regroup cluster: `mon` and every slime it is linked to by walks of REGROUP_RANGE steps or less (a chain: A near B near C
## puts all three in it), so every slime of a cluster finds the same cluster and the same meeting point.
func regroup_cluster(mon: Node) -> Array:
	var others := joiners()
	var cluster := [mon]
	var seen := {mon: true}
	var i := 0
	while i < cluster.size():
		var steps := walk_steps(cluster[i].cell, REGROUP_RANGE)
		i += 1
		# filter() again: the slimes not yet in the cluster that this one can walk to. By hand:
		#   var near := []
		#   for other in others:
		#       if not seen.has(other) and steps.has(other.cell):
		#           near.append(other)
		var near := others.filter(func(other): return not seen.has(other) and steps.has(other.cell))
		for other in near:
			seen[other] = true
			cluster.append(other)
	return cluster


## The cluster's meeting point: the tile nearest its average position that can be walked to (from the cluster's top-left slime,
## so every slime of it measures from the same one), is an open tile (so they can merge there) and is more than PARTY_CLEAR tiles
## from the party. Ties go to the top, then the left, so every slime picks the same one. null if there is none near.
func meeting_point(cluster: Array) -> Variant:
	# reduce() adds up every slime's tile, carried from slime to slime (the accumulator). By hand:
	#   var sum := Vector2.ZERO
	#   for mon in cluster:
	#       sum += Vector2(mon.cell)
	var sum: Vector2 = cluster.reduce(func(acc: Vector2, mon: Node) -> Vector2: return acc + Vector2(mon.cell), Vector2.ZERO)
	var middle := sum / float(cluster.size())
	var centre := Vector2i(roundi(middle.x), roundi(middle.y))
	# reduce() again, keeping the top-left slime. By hand:
	#   var anchor = cluster[0]
	#   for mon in cluster:
	#       if mon.cell.y < anchor.cell.y or (mon.cell.y == anchor.cell.y and mon.cell.x < anchor.cell.x):
	#           anchor = mon
	var anchor: Node = cluster.reduce(func(a: Node, mon: Node) -> Node:
		return mon if mon.cell.y < a.cell.y or (mon.cell.y == a.cell.y and mon.cell.x < a.cell.x) else a)
	var reach := walk_steps(anchor.cell, MEET_SEARCH * 3)
	var best = null
	var best_d := INF
	for y in range(centre.y - MEET_SEARCH, centre.y + MEET_SEARCH + 1):
		for x in range(centre.x - MEET_SEARCH, centre.x + MEET_SEARCH + 1):
			var c := Vector2i(x, y)
			if not reach.has(c) or DungeonMap.is_campfire(c) or DungeonMap.is_brazier(c) or DungeonMap.is_altar(c) \
					or not open_tile(c) or tiles_apart(c, DungeonMap.player_cell) <= PARTY_CLEAR:
				continue
			var d := Vector2(c).distance_squared_to(middle)
			if d < best_d - 0.0001:  # (Scanned top to bottom, left to right: the first of equals wins.)
				best = c
				best_d = d
	return best


## The first step of the cheapest walk from `mon` to the meeting point (a cheapest-first search). Each step costs 1, and
## NEAR_PARTY_COST more onto a tile beside the party. When another slime already stands on the meeting point, the free tiles
## beside it are the goal instead. ZERO when it is there already or no way is found.
func path_step(mon: Node, target: Vector2i) -> Vector2i:
	var goals := {}
	var holder = DungeonMap.occupied.get(target)
	if holder == null or holder == mon:
		goals[target] = true
	else:
		for dir in DIRS:
			if target + dir == mon.cell or mon._can_enter(target + dir):
				goals[target + dir] = true
	if goals.has(mon.cell):
		return Vector2i.ZERO
	var cost := {mon.cell: 0}
	var first := {mon.cell: Vector2i.ZERO}
	var open: Array[Vector2i] = [mon.cell]
	while not open.is_empty():
		# The cheapest tile not yet looked at (a short list: a plain scan does).
		var pick := 0
		for i in range(1, open.size()):
			if cost[open[i]] < cost[open[pick]]:
				pick = i
		var c: Vector2i = open[pick]
		open.remove_at(pick)
		if goals.has(c):
			return first[c]
		for dir in DIRS:
			var n: Vector2i = c + dir
			if not mon._can_enter(n):
				continue
			var step_cost := 1 + (NEAR_PARTY_COST if beside_party(n) else 0)
			var total: int = cost[c] + step_cost
			if total > PATH_LIMIT or (cost.has(n) and cost[n] <= total):
				continue
			if not cost.has(n):
				open.append(n)
			cost[n] = total
			first[n] = dir if c == mon.cell else first[c]
	return Vector2i.ZERO


static func beside_party(c: Vector2i) -> bool:
	var d := c - DungeonMap.player_cell
	return absi(d.x) + absi(d.y) == 1


## A slime's size: how many small slimes it is made of.
static func size_of(mon: Node) -> int:
	return int(mon.swarm_size) if int(mon.swarm_size) > 0 else int(mon.def.swarm_size)


## The kind of the family (the one `kind` belongs to) for a slime of `size`: down to the smallest by split_into, then up by
## merge_into while the next kind's swarm_size still fits.
static func kind_for_size(kind: Resource, size: int) -> Resource:
	var k := kind
	while str(k.split_into) != "":
		k = load(k.split_into)
	while str(k.merge_into) != "":
		var up: Resource = load(k.merge_into)
		if int(up.swarm_size) > size:
			break
		k = up
	return k


## THE way to merge slimes (a slime's own turn and any forced merge, a test's or a debug key's, all come here). Idempotent: a slime
## already in a merge, dying or freed is left out, and with fewer than two left nothing happens. Every slime in it is marked
## `is_merging` (it then does nothing, and no other merge can take it), and the merge itself runs once, deferred to the end of the
## frame, performed by the slime with the lowest instance id. Returns that leader, or null when there is nothing to merge.
func request_merge(group: Array) -> Node:
	# filter() keeps each slime the test says true for. By hand it is:
	#   var members := []
	#   for mon in group:
	#       if is_instance_valid(mon) and not mon.dying and not mon.is_merging:
	#           members.append(mon)
	var members := group.filter(func(mon): return is_instance_valid(mon) and not mon.dying and not mon.is_merging)
	if members.size() < 2:
		return null
	# reduce() keeps whichever slime has the lower instance id. By hand:
	#   var leader = members[0]
	#   for mon in members:
	#       if mon.get_instance_id() < leader.get_instance_id():
	#           leader = mon
	var leader: Node = members.reduce(func(best: Node, mon: Node) -> Node:
		return mon if mon.get_instance_id() < best.get_instance_id() else best)
	for mon in members:
		mon.is_merging = true
	_perform_merge.call_deferred(leader, members)
	return leader


## The deferred half of request_merge: only the leader performs it, and only with the slimes still there (one killed in the
## meantime is left out; with fewer than two left the rest are released and nothing merges).
func _perform_merge(leader: Node, members: Array) -> void:
	var group := members.filter(func(mon): return is_instance_valid(mon) and not mon.dying)  # (The ones still in play.)
	if not is_instance_valid(leader) or leader.dying or group.size() < 2 or not group.has(leader):
		for mon in group:
			mon.is_merging = false
		return
	_merge_now(group)


## Merge touching slimes into one: their sizes and HP added up, on the tile nearest their middle. The slimes it is made of go
## without a death (no XP, no loot, no kill news) and leave the tree at the end of the frame. Only _perform_merge calls it.
func _merge_now(group: Array) -> Node:
	var dungeon := get_parent()
	# reduce() folds the whole list into one value, carried from slime to slime (the accumulator, here a dictionary). By hand:
	#   var total := {"hp": 0, "max": 0, "size": 0, "count": 0, "sum": Vector2.ZERO, "holds": true, "kinds": []}
	#   for mon in group:
	#       total.hp += mon.hp
	#       total.max += mon.max_hp()
	#       total.size += size_of(mon)
	#       total.count += 1
	#       total.sum += Vector2(mon.cell)
	#       total.holds = total.holds and mon.holds_ground
	#       total.kinds.append(mon.def)
	var total: Dictionary = group.reduce(func(acc: Dictionary, mon: Node) -> Dictionary:
		acc.hp += mon.hp
		acc.max += mon.max_hp()
		acc.size += size_of(mon)
		acc.count += 1
		acc.sum += Vector2(mon.cell)
		acc.holds = acc.holds and mon.holds_ground
		acc.kinds.append(mon.def)
		return acc, {"hp": 0, "max": 0, "size": 0, "count": 0, "sum": Vector2.ZERO, "holds": true, "kinds": []})
	var middle: Vector2 = total.sum / float(total.count)
	# reduce() with no starting value begins from the first slime and keeps whichever is nearer the middle. By hand:
	#   var keeper = group[0]
	#   for mon in group:
	#       if Vector2(mon.cell).distance_to(middle) < Vector2(keeper.cell).distance_to(middle):
	#           keeper = mon
	var keeper: Node = group.reduce(func(best: Node, mon: Node) -> Node:
		return mon if Vector2(mon.cell).distance_to(middle) < Vector2(best.cell).distance_to(middle) else best)
	var cell: Vector2i = keeper.cell
	var into := kind_for_size(group[0].def, total.size)
	for mon in group:
		_retire(mon)
	var merged: Node = dungeon.spawn_monster(into, cell)
	merged.swarm_size = total.size
	merged.max_hp_override = total.hp  # (Its maximum is what it holds: merging heals nothing and builds no spare HP.)
	merged.hp = total.hp
	merged.holds_ground = total.holds
	_show_merge(merged, cell)
	last_merged = merged
	get_tree().call_group("fight_tracker", "merged", group, merged)
	merges.append({"from": total.kinds, "into": into, "count": total.count, "size": total.size, "hp": total.hp, "cell": cell})
	get_tree().call_group("audio", "play", "slime_gloop", 0.0, 0.7)
	get_tree().call_group("hud", "show_message", "%d slimes merge into %s %s." % [total.count, _article(into.display_name),
			str(into.display_name).to_lower()])
	get_tree().call_group("banter", "event", "slime_merged", {"monster": into.display_name, "count": total.count})
	return merged


## The merge's look: the PixelLab merge effect on the tile, the new slime hidden until its splat bursts; with no effect sheet,
## the code-drawn wobble (PLACEHOLDER) instead.
func _show_merge(merged: Node, cell: Vector2i) -> void:
	var fx := get_tree().get_first_node_in_group("spell_effects")
	if fx == null or not fx.slime_merge(cell):
		merged.wobble_left = MERGE_WOBBLE
		return
	merged.visible = false
	get_tree().create_timer(MERGE_REVEAL, false).timeout.connect(func():
		if is_instance_valid(merged):
			merged.visible = true
			merged.rise_from_puddle())


## Take a slime out of play at once without a death: its tiles freed, out of the monster list, hidden, gone at the end of the
## frame (it may be the one whose turn this is, still running).
func _retire(mon: Node) -> void:
	if not is_instance_valid(mon) or mon.is_queued_for_deletion():
		return
	mon.dying = true
	mon._release_tiles()
	mon.remove_from_group("monsters")
	mon.visible = false
	mon.queue_free()


## A swarm monster with split_into died on `cell`: split_count of the tier below come out of it, on the free tiles nearest.
func split(kind: Resource, cell: Vector2i, parent_max := 0) -> Array:
	if str(kind.get("split_into")) == "" or int(kind.split_count) <= 0:
		return []
	var dungeon := get_parent()
	var into: Resource = load(kind.split_into)
	var pieces := []
	# The pieces share split_hp_percent of the parent's maximum (never more than their own kind's maximum each, at least 1): no HP out of nothing.
	var count := int(kind.split_count)
	var pool: int = maxi(count, ceili(float(parent_max if parent_max > 0 else int(kind.max_hp)) * float(kind.split_hp_percent) / 100.0))
	var tiles := _free_tiles_near(cell, count)
	for i in tiles.size():
		var share: int = mini(int(into.max_hp), maxi(1, pool / count + (1 if i < pool % count else 0)))
		var piece: Node = dungeon.spawn_monster(into, tiles[i], share)
		piece.max_hp_override = share
		piece.merge_rest = REST_TURNS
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


## One debug line per slime turn: who, where, its size, what it decided and where it is going.
func _log(mon: Node, plan: Dictionary) -> void:
	var target = plan.get("target")
	var line := "[slime] %s#%d at %s size %d: %s" % [mon.def.display_name, mon.get_instance_id() % 10000, mon.cell, size_of(mon),
			str(plan.state).to_upper()]
	if plan.state == "regroup":
		line += " -> %s step %s" % [target, plan.dir]
	elif plan.state == "merge" and is_instance_valid(plan.get("leader")):
		line += " -> led by #%d" % (plan.leader.get_instance_id() % 10000)
	log_lines.append(line)
	if log_lines.size() > 200:
		log_lines.pop_front()
	if debug_log:
		print(line)


## The attack turn (the walker's turn, a swarm slime that can strike): logged too, so the debug shows every turn.
func log_attack(mon: Node) -> void:
	_log(mon, {"state": "attack", "dir": Vector2i.ZERO, "target": null})


static func _article(word: String) -> String:
	return "an" if word.substr(0, 1).to_lower() in ["a", "e", "i", "o", "u"] else "a"
