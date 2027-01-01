extends SceneTree
## Checks the test room's level data and debug tools. Run: timeout 120 "$G" --headless --path . -s tests/test_room_test.gd

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Settings := preload("res://scripts/settings.gd")
const ItemDef := preload("res://scripts/item_def.gd")
const DIRS := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]
var fails := 0


func check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		fails += 1


func _init() -> void:
	DungeonMap.use_level(DungeonMap.TEST_ROOM_PATH)
	_check_data()
	DungeonMap.use_level("")
	check("floor 1 comes back", DungeonMap.MAP.size() == 25 and DungeonMap.START_TILE == Vector2i(5, 9) and DungeonMap.SIGNS.size() == 2 and DungeonMap.MONSTERS.size() == 24)
	DungeonMap.use_level(DungeonMap.TEST_ROOM_PATH)
	await _check_game()
	DungeonMap.use_level("")
	print("DONE fails=", fails)
	quit(fails)


func _check_data() -> void:
	var map: Array = DungeonMap.MAP
	check("start is floor", not DungeonMap.is_blocked(DungeonMap.START_TILE))
	# Every station can be walked to from the start (doors count as passable; cracked and corrupted walls stay shut).
	var seen := {DungeonMap.START_TILE: true}
	var todo := [DungeonMap.START_TILE]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in DIRS:
			var n: Vector2i = c + d
			if not seen.has(n) and (not DungeonMap.is_wall(n) or DungeonMap.is_rune_wall(n) or DungeonMap.STRUCTURES.any(func(s): return s.kind == "skull_door" and s.cell + DIRS[s.side] == n)):  # (A rune wall opens, and a secret door.)
				seen[n] = true
				todo.append(n)
	var stations_ok := DungeonMap.STATIONS.size() >= 9
	for st in DungeonMap.STATIONS:
		stations_ok = stations_ok and seen.has(st.cell)
	check("every station is reachable", stations_ok)
	var items_ok := true
	for e in DungeonMap.ITEMS:
		items_ok = items_ok and load(e.def) != null and seen.has(e.cell)
	check("all items load and can be reached", items_ok)
	var every := true
	var dir := DirAccess.open("res://data/items")
	for f in dir.get_files():
		if f.ends_with(".tres"):
			var found := false
			for e in DungeonMap.ITEMS:
				found = found or e.def.ends_with("/" + f)
			every = every and found
	check("one of every item is on the table", every)
	var mons_ok := true
	for e in DungeonMap.MONSTERS:
		mons_ok = mons_ok and load(e.def) != null and (seen.has(e.cell) if not load(e.def).wall_monster else DungeonMap.is_wall(e.cell) and DIRS.any(func(d): return seen.has(e.cell + d)))
	check("monsters load and stand on floor, or in a wall beside it", mons_ok)
	var corr_ok := true
	var types := {}
	for z in map.size():
		for x in map[z].size():
			types[map[z][x]] = true
			if map[z][x] == 7:
				corr_ok = corr_ok and DungeonMap.CORRUPTION.has(Vector2i(x, z))
	check("corrupted walls have entries", corr_ok)
	check("a wall of each type (normal, destructible, corrupted)", types.has(1) and types.has(6) and types.has(7))
	var signs_ok := true
	for s in DungeonMap.SIGNS:
		signs_ok = signs_ok and seen.has(s.cell) and DungeonMap.is_wall(s.cell + DIRS[s.side])
	check("every sign stands on floor with a wall behind", signs_ok)
	var torch_ok := true
	for t in DungeonMap.TORCHES:
		torch_ok = torch_ok and seen.has(Vector2i(t.x, t.y)) and DungeonMap.is_wall(Vector2i(t.x, t.y) + DIRS[t.z])
	check("every torch hangs on a wall", torch_ok)
	var amb_ok := true
	for a in DungeonMap.AMBUSHES:
		amb_ok = amb_ok and a.triggers.all(func(t): return seen.has(t))
		for m in a.monsters:
			amb_ok = amb_ok and (m.has("beside") or seen.has(m.cell) or m.cell == a.get("wall")) and load(m.def) != null
	check("every ambush gives itself away: two clues, one for the dark", DungeonMap.AMBUSHES.all(func(a): return preload("res://scripts/ambush_clues.gd").problem(a) == ""))
	check("ambush tiles are floor, and spawns are floor or the wall that bursts", amb_ok)
	check("an arch to test shadows against", DungeonMap.STRUCTURES.any(func(e): return e.kind == "arch" and seen.has(e.cell)))
	check("puzzle door has a plate and a lever", DungeonMap.DOOR_IDS.values().has("puzzle_door") and DungeonMap.PLATES.size() == 1 and DungeonMap.LEVERS.any(func(l): return l.target == "puzzle_door"))


## The sealed pen: walking in seals both doors, killing what is inside opens them and raises a reliquary, and H lists the puzzles.
## Floor drains (scripts/drain_site.gd, Stage 1 of the drain tentacles): two in the hall, one with a tentacle.
func _check_drains(tools: Node, player: Node) -> void:
	var drains := get_nodes_in_group("drains")
	var with_t: Node = null
	var plain: Node = null
	for d in drains:
		if d.tentacle:
			with_t = d
		else:
			plain = d
	check("the test room has two drains, one with a tentacle and one without (and no tentacle sprite on the plain one)",
			drains.size() == 2 and with_t != null and plain != null and with_t.cell == Vector2i(10, 14) and plain.cell == Vector2i(30, 14) and plain._sprite == null)
	var station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Floor drains")[0]
	check("a station faces the tentacle drain from 4 tiles away", with_t.watching(station.cell, station.facing))
	check("it watches only 2 to 4 tiles away: 5 and 1 do not", not with_t.watching(Vector2i(5, 14), 3) and not with_t.watching(Vector2i(9, 14), 3) and with_t.watching(Vector2i(8, 14), 3))
	check("it watches only when faced: not with the party's back to it or looking along the hall", not with_t.watching(Vector2i(6, 14), 1) and not with_t.watching(Vector2i(6, 14), 0) and not with_t.watching(Vector2i(6, 14), 2))
	check("a drain never blocks the way", not DungeonMap.is_blocked(with_t.cell))
	var from: Vector2i = station.cell
	with_t.rng.seed = 7
	with_t.state = with_t.State.HIDDEN
	with_t.emerges = 0
	with_t.step(0.1, from, 3)
	check("seen from the right place it waits a random moment first", with_t.state == with_t.State.WAIT and with_t.timer >= with_t.WAIT_MIN and with_t.timer <= with_t.WAIT_MAX)
	with_t.step(0.1, Vector2i(6, 14), 0)
	check("look away and it goes back to hiding", with_t.state == with_t.State.HIDDEN)
	with_t.step(0.1, from, 3)
	with_t.step(5.0, from, 3)
	check("after the delay it emerges, splashing", with_t.state == with_t.State.EMERGE and with_t.emerges == 1 and with_t._sprite.visible and with_t._splash_left > 0.0)
	for i in 30:
		with_t.step(0.1, from, 3)
		if with_t.state == with_t.State.IDLE:
			break
	with_t.step(0.1, from, 3)
	check("it finishes rising and idles on the looping frames", with_t.state == with_t.State.IDLE and with_t._sprite.frame >= 6 and with_t._sprite.frame < 12 and with_t.timer >= with_t.IDLE_MIN)
	var seen := {}
	for i in 12:
		with_t.timer = 99.0
		with_t.step(0.1, from, 3)
		seen[with_t._sprite.frame] = true
	check("the idle loops through several frames", seen.size() >= 4)
	with_t.step(0.1, Vector2i(9, 14), 3)
	check("a step onto an adjacent tile whips it back down", with_t.state == with_t.State.RETRACT)
	for i in 20:
		with_t.step(0.1, Vector2i(9, 14), 3)
		if with_t.state == with_t.State.REST:
			break
	check("then it is gone and rests for a while before it may show itself again", with_t.state == with_t.State.REST and not with_t._sprite.visible and with_t.timer >= with_t.REST_MIN)
	with_t.step(0.1, from, 3)
	check("it does not come back while it rests", with_t.state == with_t.State.REST)
	with_t.timer = 0.0
	with_t.step(0.1, from, 3)
	with_t.step(0.1, from, 3)
	check("rested, it waits to be seen again", with_t.state == with_t.State.WAIT)
	with_t.state = with_t.State.IDLE
	with_t.timer = 99.0
	get_first_node_in_group("fight_tracker").blow()
	with_t.step(0.1, from, 3)
	check("a fight breaking out sends it back down", with_t.state == with_t.State.RETRACT)
	with_t.state = with_t.State.HIDDEN
	with_t.emerges = 0
	plain.step(1.0, from, 3)
	check("the plain drain does nothing at all", plain.state == plain.State.HIDDEN and plain.emerges == 0)
	for name in ["drain_gurgle", "drain_slither", "drain_slurp", "drain_drip"]:
		check("sound %s exists" % name, FileAccess.file_exists("res://audio/sfx/%s.wav" % name) or ResourceLoader.exists("res://audio/sfx/%s.wav" % name))
	check("the placeholder art is flagged in its info file", JSON.parse_string(FileAccess.get_file_as_string("res://art/drain/info.json")).get("placeholder", false))


## The Troll station: two tiles south of him, facing him. He bellows once (shout_wait), the speed lines run, and he does not shout again at once.
func _check_troll_shout(player: Node) -> void:
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var matches := DungeonMap.STATIONS.filter(func(s): return s.name == "Troll")
	check("the test room has a Troll station", matches.size() == 1)
	if matches.is_empty():
		return
	var station: Dictionary = matches[0]
	var troll_entry: Dictionary = DungeonMap.MONSTERS.filter(func(e): return str(e.def).ends_with("troll.tres"))[0]
	var ahead: Vector2i = station.cell + Vector2i(0, -2)
	check("the station is two tiles from the arena's Troll, with a clear line", ahead == troll_entry.cell and DungeonMap.has_line_of_sight(station.cell, ahead))
	party.god_mode = true
	player.restore(station.cell, station.facing)
	await create_timer(0.2).timeout
	var troll: Node = dungeon.spawn_monster(load("res://data/monsters/troll.tres"), ahead)
	var overlay: Node = get_first_node_in_group("shout_overlay")
	check("the shout overlay is in the game", overlay != null)
	check("the Troll has a shout ready", troll.def.shout_range > 0 and troll.behaviour.shout_wait == 0.0)
	troll._on_tick()
	check("he stops to bellow: the shout is spent and his next step waits", troll.behaviour.shout_wait > 10.0 and troll.move_wait >= troll.def.shout_seconds)
	var lines := false
	var t := 0.0
	while t < 1.6 and not lines:
		await create_timer(0.05).timeout
		t += 0.05
		lines = overlay != null and overlay.step >= 0
	check("after the pause the speed lines rush out", lines)
	await create_timer(troll.behaviour.shout_roar_seconds() + 0.3).timeout  # (The lines last as long as the roar.)
	check("they are gone again afterwards", overlay.step == -1)
	var spent: float = troll.behaviour.shout_wait
	troll._on_tick()
	check("he does not shout again until it is ready", troll.behaviour.shout_wait <= spent)
	troll.free()
	party.god_mode = false
	DungeonMap.occupied.clear()


## The tentacled horror's station: three tiles from him down a clear line, his grab drags the party to his side and holds it.
func _check_horror_grab(player: Node) -> void:
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	DungeonMap.occupied.clear()
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var matches := DungeonMap.STATIONS.filter(func(s): return s.name == "Tentacled horror")
	check("the test room has a Tentacled horror station", matches.size() == 1)
	if matches.is_empty():
		return
	var station: Dictionary = matches[0]
	var entry: Dictionary = DungeonMap.MONSTERS.filter(func(e): return str(e.def).ends_with("horror.tres"))[0]
	var facing_dir: Vector2i = [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)][station.facing]
	var ahead: Vector2i = station.cell + facing_dir * 3
	check("the station faces the horror three tiles away, with a clear line", ahead == entry.cell and DungeonMap.has_line_of_sight(station.cell, ahead))
	var slug_station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Giant slug").front()
	check("the Giant slug station faces a slug three tiles away, with a clear line", DungeonMap.MONSTERS.any(func(e): return e.def.ends_with("slug.tres") and e.cell == slug_station.cell + Vector2i(0, 3)) and DungeonMap.has_line_of_sight(slug_station.cell, slug_station.cell + Vector2i(0, 3)))
	var den: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Skull slug").front()
	check("the Skull slug station faces its hole four tiles away, too far to wake it, behind a door of its own", DungeonMap.is_door(Vector2i(11, 49))
			and DungeonMap.MONSTERS.any(func(e): return e.def.ends_with("skullslug.tres") and e.cell == den.cell + Vector2i(0, 4)) and DungeonMap.has_line_of_sight(den.cell, den.cell + Vector2i(0, 4)))
	check("he has his own pen behind a door: no other monster stands within 5 tiles of him",
			DungeonMap.MONSTERS.all(func(e): return e == entry or (e.cell - entry.cell).length() > 5.0) and DungeonMap.is_door(Vector2i(8, 39)))
	party.god_mode = true
	player.restore(station.cell, station.facing)
	await create_timer(0.2).timeout
	var horror: Node = dungeon.spawn_monster(load("res://data/monsters/horror.tres"), ahead)
	horror.move_wait = 0.0
	horror._on_tick()
	await create_timer(1.0).timeout
	check("he grabs: the party is dragged to his side and held, the tentacles over the view",
			party.is_grabbed() and player.cell == ahead - facing_dir and get_first_node_in_group("grab_overlay").rect.visible)
	party.release_grab()
	horror.free()
	party.god_mode = false
	DungeonMap.occupied.clear()


## The trap-shut ambush (7d.4): from its station through the door, the third step slams it; it holds until both rats are dead.
func _check_trap_shut(player: Node) -> void:
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var field: Node = get_first_node_in_group("ambushes")
	var door := Vector2i(35, 37)
	var station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Trap shut").front()
	party.fight.in_fight = false
	party.god_mode = true
	player.restore(station.cell, station.facing)
	dungeon.open_door(door)
	await create_timer(0.9).timeout
	for i in 3:
		player._try_move(Vector2i(1, 0))
		await create_timer(0.3).timeout
	check("three steps from the Trap shut station spring it", field.pending() and player.cell == Vector2i(37, 37))
	await create_timer(3.2).timeout
	check("...its door slams and is sealed, with two rats inside", DungeonMap.is_sealed(door) and not DungeonMap.open_doors.has(door) and field.living("test_shut").size() == 2)
	for n in field.living("test_shut"):
		n.free()
	field.look()
	check("...and the seal goes with them", not DungeonMap.is_sealed(door))
	party.god_mode = false
	party.fight.in_fight = false
	field.look()
	DungeonMap.occupied.clear()


## The Iron Gauntlet's passage: a tunnel at the end of it, and the thing comes out a step from the station.
func _check_gauntlet(player: Node) -> void:
	var station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Iron Gauntlet").front()
	var dungeon: Node = get_first_node_in_group("dungeon")
	for n in get_nodes_in_group("monsters"):
		n.free()
	DungeonMap.occupied.clear()
	check("the Iron Gauntlet is in the wall behind a tunnel", DungeonMap.MONSTERS.any(func(m): return m.cell == Vector2i(30, 56) and m.def.ends_with("gauntlet.tres")) and DungeonMap.is_wall(Vector2i(30, 56))
			and DungeonMap.STRUCTURES.any(func(s): return s.kind == "tunnel" and s.cell == Vector2i(29, 56) and s.side == 3))
	var g: Node = dungeon.spawn_monster(load("res://data/monsters/gauntlet.tres"), Vector2i(30, 56))
	player.restore(station.cell, station.facing)
	await create_timer(0.3).timeout
	check("...unseen from the station", g.behaviour.lurking)
	player._try_move(Vector2i(1, 0))
	await create_timer(0.4).timeout
	player._try_move(Vector2i(1, 0))
	await create_timer(0.4).timeout
	check("...and two steps on it has reached out", not g.behaviour.lurking and g.sprite.visible)
	g.free()
	DungeonMap.occupied.clear()
	get_first_node_in_group("party").fight.in_fight = false


## The ambush limbs (7d.3): their room has a station at each end, a step from its trigger; the hand comes out of the wall and holds a
## hero, the tentacles come up round the party.
func _check_limbs(player: Node) -> void:
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	DungeonMap.occupied.clear()
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var field: Node = get_first_node_in_group("ambushes")
	for what in [["Giant hand", "test_hand"], ["Tentacles", "test_tentacles"]]:
		var station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == what[0]).front()
		var a: Dictionary = DungeonMap.AMBUSHES.filter(func(e): return e.id == what[1]).front()
		check("the %s station is one step from its trigger" % what[0], a.triggers.has(station.cell + player.DIRS[station.facing]) and field != null)
	party.fight.in_fight = false
	player.restore(Vector2i(37, 29), 0)
	field.spring("test_hand")
	await create_timer(3.6).timeout
	var hand: Array = field.living("test_hand")
	check("the hand is in the wall ahead, which still stands", hand.size() == 1 and hand[0].cell == Vector2i(37, 28) and DungeonMap.is_wall(Vector2i(37, 28)) and player.facing == 0)
	hand[0].attack_cooldown = 0.0
	await create_timer(0.6).timeout
	check("...and it holds a front-row hero", party.members.any(func(m): return party.is_seized(m) and m.slot < 2))
	hand[0].free()
	await process_frame
	check("...no longer when it is gone", not party.members.any(func(m): return party.is_seized(m)))
	field.look()
	DungeonMap.occupied.clear()
	party.fight.in_fight = false
	player.restore(Vector2i(37, 33), 2)
	field.spring("test_tentacles")
	await create_timer(3.0).timeout
	var limbs: Array = field.living("test_tentacles")
	check("three tentacles stand in front, left and right", limbs.map(func(l): return party.side_of(l.cell)) == ["front", "left", "right"])
	player._try_move(Vector2i(0, -1))
	check("...and the party cannot step", player.cell == Vector2i(37, 33))
	for l in limbs:
		l.free()
	field.look()
	party.fight.in_fight = false
	field.look()
	DungeonMap.occupied.clear()
	for m in party.members:
		m.hp = party.stats(m).max_hp


## The double tap (7d.5b): a fake-out in the corridor, a gate with a lever, and the real one inside, which slams the gate.
func _check_double_tap(player: Node) -> void:
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	DungeonMap.occupied.clear()
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var field: Node = get_first_node_in_group("ambushes")
	var gate := Vector2i(29, 52)
	var station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Double tap").front()
	var fake: Dictionary = field.entry("test_fake")
	var after: Dictionary = field.entry("test_double")
	check("the double tap: every ambush here is fair", DungeonMap.AMBUSHES.all(func(a): return field.AmbushClues.problem(a) == ""))
	check("the double tap station faces its fake-out down a corridor", station.cell.y == fake.triggers[0].y and fake.triggers[0].x > station.cell.x and station.facing == 3 and DungeonMap.area_exits("double_room") == [gate])
	party.fight.in_fight = false
	player.restore(fake.triggers[0] + Vector2i(-1, 0), 3)
	await create_timer(0.1).timeout
	player._try_move(Vector2i(1, 0))
	await create_timer(2.4).timeout
	check("the fake-out goes off and leaves nothing but a skull", DungeonMap.ambush_state(fake) == "done" and get_nodes_in_group("monsters").is_empty() and field.fakes.skulls.test_fake.visible)
	player.restore(Vector2i(28, 52), 0)
	player._interact()
	await create_timer(1.9).timeout
	check("the lever raises the gate", DungeonMap.open_doors.has(gate))
	player.restore(Vector2i(31, 52), 3)
	await create_timer(0.1).timeout
	player._try_move(Vector2i(1, 0))
	var limbs: Array = field.living("test_double")
	check("three steps in, tentacles at once and the gate sealed", limbs.size() == 3 and DungeonMap.is_sealed(gate) and not DungeonMap.open_doors.has(gate))
	for l in limbs:
		l.free()
	await create_timer(2.2).timeout
	check("...until they are dead: the gate rises again", not DungeonMap.is_sealed(gate) and DungeonMap.open_doors.has(gate))
	party.fight.in_fight = false
	field.look()
	player.restore(Vector2i(20, 14), 0)
	await create_timer(0.2).timeout
	check("far away it is armed again, with a bat this time", DungeonMap.ambush_state(fake) == "armed" and DungeonMap.ambush_state(after) == "" and fake.fake == "bat")
	DungeonMap.occupied.clear()
	for m in party.members:
		m.hp = party.stats(m).max_hp


func _check_blood(player: Node) -> void:
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	DungeonMap.occupied.clear()
	var dungeon: Node = get_first_node_in_group("dungeon")
	var matches := DungeonMap.STATIONS.filter(func(s): return s.name == "Blood")
	check("the test room has a Blood station", matches.size() == 1)
	if matches.is_empty():
		return
	var station: Dictionary = matches[0]
	var ahead: Vector2i = station.cell + Vector2i(0, -1)
	var entry: Array = DungeonMap.MONSTERS.filter(func(e): return e.cell == ahead)
	check("a goblin that holds its ground stands one tile ahead of it", entry.size() == 1 and str(entry[0].def).ends_with("goblin.tres") and entry[0].get("holds", false))
	player.restore(station.cell, station.facing)
	await create_timer(0.2).timeout
	var goblin: Node = dungeon.spawn_monster(load("res://data/monsters/goblin.tres"), ahead, 500)
	var marks: Node = get_first_node_in_group("blood_marks")
	var before: int = marks.marks.size()
	goblin.take_hit({"hit": true, "damage": 1, "chance": 100, "by": 0, "blood": "cut"})
	check("a cut there marks the floor", marks.marks.size() > before)
	goblin.take_hit({"hit": true, "damage": 1, "chance": 100, "by": 0, "blood": "crush"})
	check("a crushing blow there splashes the view", get_first_node_in_group("blood_splash").showing)
	get_first_node_in_group("blood_splash").clear()
	goblin.free()
	DungeonMap.occupied.clear()


func _check_pen(tools: Node, player: Node) -> void:
	var dungeon: Node = get_first_node_in_group("dungeon")
	var west := Vector2i(29, 26)
	var north := Vector2i(33, 25)
	var exits: Array = DungeonMap.area_exits("pen")
	check("the pen has two doors and no other way out", exits.size() == 2 and exits.has(west) and exits.has(north) and DungeonMap.area_openings("pen").is_empty())
	var station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Sealed pen")[0]
	for n in get_nodes_in_group("monsters"):
		n.free()   # (The pacing checks before this one cleared the room: put the pen's skeleton back.)
	dungeon.spawn_monster(load("res://data/monsters/skeleton.tres"), Vector2i(34, 27)).holds_ground = true
	tools._teleport(station)
	tools._refresh_help()
	check("the help lists the puzzles and which conditions hold (%s)" % tools.puzzle_label.text.replace("\n", " / "), tools.puzzle_label.text.contains("PEN_SEAL  OPEN") and tools.puzzle_label.text.contains("- PARTY_IN PEN"))
	player._interact()
	await create_timer(1.0).timeout
	for i in 2:
		player._try_move(Vector2i(1, 0))
		await create_timer(0.5).timeout
	await create_timer(1.0).timeout
	check("stepping into the pen seals both doors", DungeonMap.puzzles_done.has("pen_seal") and DungeonMap.is_sealed(west) and DungeonMap.is_sealed(north) and not DungeonMap.open_doors.has(west))
	check("and not solved while its skeleton lives", not DungeonMap.puzzles_done.has("pen_purged"))
	var show: Node = dungeon.seal_show
	var on_door: Array = show.door_seals.get(west, [])
	check("show: a seal on both faces of each sealed door, riding on the door, and the mortar glows", show.door_seals.size() == 2 and on_door.size() == 3
			and on_door[0].get_parent() == dungeon.doors[west] and show.glows.has("pen") and show.glows.pen.size() > 6)
	var first: int = on_door[0].frame
	await create_timer(0.4).timeout
	check("show: the seal is alive (its frames turn)", on_door[0].frame != first)
	for m in get_nodes_in_group("monsters"):
		if DungeonMap.area_has("pen", m.cell):
			m.take_hit({"hit": true, "damage": 999, "chance": 100, "crit": false, "by": 0})
	await create_timer(0.4).timeout
	var chest_at := Vector2i(31, 27)
	check("show: the seals crumble and the glow dissolves", show.door_seals.is_empty() and show.glows.is_empty() and show.effects.size() >= 4)
	check("show: the chest is still coming up, its items hidden and out of reach", dungeon.reliquary_rising(chest_at) and show.chests[chest_at].sprite.frame == 0
			and not dungeon.items[chest_at].sprite.visible and show.chests[chest_at].sprite.position.y < 0.45)
	player.restore(Vector2i(30, 27), 3)
	player.world_click()
	check("show: a click takes nothing from a rising chest", not get_first_node_in_group("cursor").is_holding() and dungeon.item_at(chest_at) != null)
	await create_timer(2.6).timeout
	check("show: it stands, opens by itself and shows its items; the one-shots are gone", not dungeon.reliquary_rising(chest_at) and show.chests[chest_at].sprite.frame == 1
			and dungeon.items[chest_at].sprite.visible and is_equal_approx(show.chests[chest_at].sprite.position.y, 0.5) and show.effects.is_empty())
	player.world_click()
	check("show: and the items can be taken from it", get_first_node_in_group("cursor").is_holding())
	dungeon.place_item(chest_at, get_first_node_in_group("cursor").release())
	tools._refresh_help()
	check("killing it opens the seals and raises the reliquary", DungeonMap.puzzles_done.has("pen_purged") and not DungeonMap.is_sealed(west) and not DungeonMap.is_sealed(north)
			and DungeonMap.reliquaries.has(Vector2i(31, 27)) and dungeon.item_at(Vector2i(31, 27)) != null and tools.puzzle_label.text.contains("PEN_PURGED  SOLVED"))
	get_first_node_in_group("fight_tracker").in_fight = false   # Leave things quiet for the checks after this one.
	get_first_node_in_group("banter").reset_timers()


## The braziers: lit only by a Fireball or a torch taken from a wall, snuffed bare-handed; both
## burning break the ward on the closet door; a curse zone refuses them.
func _check_braziers(tools: Node, player: Node) -> void:
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var cursor: Node = get_first_node_in_group("cursor")
	var hud: Node = get_first_node_in_group("hud")
	var north := Vector2i(15, 25)
	var south := Vector2i(15, 27)
	var door := Vector2i(17, 26)
	for n in get_nodes_in_group("monsters"):
		n.free()
	if cursor.is_holding():
		cursor.release()
	var field: Node = dungeon.braziers
	check("two braziers stand dark, each with a bowl, no flame and no light", field.braziers.size() == 4 and field.braziers[north].prop.visible
			and not field.braziers[north].flame.visible and not field.braziers[north].light.visible and not DungeonMap.brazier_lit[north])
	var station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Braziers")[0]
	tools._teleport(station)
	var keep := []
	for m in party.members:
		keep.append(m.hands.duplicate())
		m.hands = [null, null]
	await create_timer(0.3).timeout
	player.restore(north - Vector2i(1, 0), 3)
	player._try_move(Vector2i(1, 0))
	await create_timer(0.4).timeout
	var walker: Node = dungeon.spawn_monster(load("res://data/monsters/skeleton.tres"), north + Vector2i(1, 0))
	check("a brazier is solid: neither the party nor a monster steps onto it, but sight passes (%s)" % hud.last_message, player.cell == north - Vector2i(1, 0)
			and hud.last_message == "The brazier is in the way." and not walker._can_enter(north) and not DungeonMap.is_blocked(north)
			and not get_first_node_in_group("traps").can_set(north).is_empty())
	walker.free()
	player.world_click()
	var needs := "It needs a torch from the wall."
	check("with no flame the coals stay cold (%s)" % hud.last_message, not DungeonMap.brazier_lit[north] and hud.last_message == needs)
	var torch: Resource = load("res://data/items/torch.tres")
	for own in [torch, load("res://data/items/candle.tres")]:
		party.members[0].hands = [load("res://scripts/item_stack.gd").of(own, 1), null]
		await create_timer(0.3).timeout
		player.world_click()
		check("the party's own %s does not light it" % own.display_name.to_lower(), not DungeonMap.brazier_lit[north] and hud.last_message == needs)
	var sconce := Vector3i(16, 25, 3)
	var taken: RefCounted = dungeon.take_sconce_torch(sconce, torch)
	check("a torch taken from a wall sconce carries the mark", taken != null and taken.from_wall and taken.take_one().from_wall)
	taken.count = 1
	var SaveData := preload("res://scripts/save_data.gd")
	check("and keeps it, with its time, through a save and a stow into a backpack", SaveData.data_to_stack(SaveData.stack_to_data(taken)).from_wall
			and taken.copy(1).from_wall and is_equal_approx(taken.copy(1).burn_left, taken.burn_left))
	party.members[0].hands = [taken, null]
	await create_timer(0.3).timeout
	player.world_click()
	await create_timer(0.2).timeout
	var light: OmniLight3D = field.braziers[north].light
	check("a wall torch in a hand lights it: the flame shows and its light is a sprite light", DungeonMap.brazier_lit[north] and field.braziers[north].flame.visible
			and light.visible and light.is_in_group("sprite_lights") and absf(light.base_energy - 1.4) < 0.01 and light.omni_range == 7.0)
	party.members[0].hands = [null, null]
	await create_timer(0.3).timeout
	check("and it lights the party's way with nothing in their hands", party.tile_is_lit())
	player.world_click()
	check("an empty-handed click snuffs it", not DungeonMap.brazier_lit[north] and hud.last_message == "You snuff the brazier.")
	cursor.hold(torch)
	dungeon.set_brazier(north, true)
	player.world_click()
	check("with something on the cursor the click puts it down and leaves the fire alone", DungeonMap.brazier_lit[north] and not cursor.is_holding() and dungeon.item_at(north) != null)
	player.world_click()
	check("an item lying there is picked up before the brazier is touched", DungeonMap.brazier_lit[north] and cursor.is_holding())
	cursor.release()
	dungeon.set_brazier(north, false)
	# A Fireball: down the row the north brazier stands in.
	player.restore(Vector2i(12, 25), 3)
	var mage: Variant = party.members.filter(func(m): return m.class_id() == "mage")[0]
	mage.mana = float(mage.def.max_mana)
	mage.cooldown_left = 0.0
	var fireball: Resource = load("res://data/spells/fireball.tres")
	mage.hands = [load("res://scripts/item_stack.gd").of(load("res://data/items/spellbook.tres"), 1), null]
	var cast: bool = party.cast(mage.slot, 0, fireball)
	await create_timer(2.0).timeout
	check("a Fireball can be aimed at a dark brazier and lights it", cast and DungeonMap.brazier_lit[north])
	check("one brazier does not break the ward", not DungeonMap.puzzles_done.has("brazier_ward") and not DungeonMap.open_doors.has(door))
	dungeon.set_brazier(north, false)
	dungeon.ignite_braziers_along(Vector2i(10, 26), Vector2i(16, 26))
	check("a Fireball passing within a tile lights both", DungeonMap.brazier_lit[north] and DungeonMap.brazier_lit[south])
	await create_timer(1.0).timeout
	check("both burning break the ward and the door opens", DungeonMap.puzzles_done.has("brazier_ward") and DungeonMap.open_doors.has(door))
	dungeon.set_brazier(north, false)
	check("and it stays open when one is snuffed", DungeonMap.puzzle_doors.has("brazier_door"))
	var thrown: RefCounted = taken.copy(1)
	dungeon.set_pile(north, [])
	dungeon.place_item(north, thrown)
	dungeon.lights.drop(north, thrown)
	check("a torch thrown onto its tile does not light it", not DungeonMap.brazier_lit[north])
	dungeon.set_pile(north, [])
	dungeon.oil.add_slick(north + Vector2i(-1, 0))
	dungeon.oil.ignite(north + Vector2i(-1, 0))
	check("nor does burning oil beside it", not DungeonMap.brazier_lit[north])
	dungeon.set_brazier(north, true)
	# A curse zone: it will not light, and one burning goes out.
	var real_zones: Array = DungeonMap.CURSE_ZONES
	DungeonMap.CURSE_ZONES = [{"id": "test_brazier", "tiles": [south]}]
	await create_timer(0.3).timeout
	check("a brazier a curse zone covers goes out", not DungeonMap.brazier_lit[south])
	check("and will not light there", not dungeon.ignite_brazier(south) and not DungeonMap.brazier_lit[south])
	DungeonMap.CURSE_ZONES = real_zones
	for i in party.members.size():
		party.members[i].hands = keep[i]
	get_first_node_in_group("fight_tracker").in_fight = false
	get_first_node_in_group("banter").reset_timers()


## The skull arches: an honest one answers and stays; the secret door's sinks into the floor, once, is solid until it is down, and is saved.
## The fallen adventurers (7j.1): one body of each kind, then chance.
func _check_remains(tools: Node, player: Node, press: Callable) -> void:
	var Field: GDScript = load("res://scripts/remains_field.gd")
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var hud: Node = get_first_node_in_group("hud")
	var cursor: Node = get_first_node_in_group("cursor")
	var banter: Node = get_first_node_in_group("banter")
	if cursor.is_holding():
		cursor.release()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	var said := func(text: String) -> bool: return hud.lines.any(func(l): return str(l).contains(text))
	var heard := []
	var hear := func(kind, hero): heard.append([kind, hero])
	root.get_node("GameEvents").remains_searched.connect(hear)
	var bodies := {}
	for b in dungeon.remains.bodies:
		bodies[b.cell] = b
	check("remains: seven bodies, every look and every kind, each on floor with a wall at its back", bodies.size() == 7 and [1, 2, 3, 4].all(func(look): return bodies.values().any(func(b): return b.entry.look == look))
			and Field.KINDS.all(func(k): return bodies.values().any(func(b): return b.entry.get("kind", "") == k))
			and bodies.values().all(func(b): return not DungeonMap.is_blocked(b.cell) and DungeonMap.is_wall(b.cell + DIRS[b.entry.side])))
	check("remains: chances add up to 100 and every find is an item", Field.CHANCES.values().reduce(func(a, b): return a + b) == 100 and Field.FINDS.all(func(f): return ResourceLoader.exists("res://data/items/%s.tres" % f[1]) and f[2] >= 1 and f[2] <= f[3] and f[3] <= maxi(1, load("res://data/items/%s.tres" % f[1]).max_stack)))
	var sneak = party.searcher()
	check("remains: the sneak does the searching", sneak != null and sneak.def.role == "sneak")
	var sneak_hp: int = sneak.hp
	sneak.hp = 0
	check("remains: ...or the first hero living", party.searcher() == party.members.filter(func(m): return m.is_alive())[0])
	sneak.hp = sneak_hp

	# Items, with a click.
	var at := Vector2i(13, 16)
	var whole: Texture2D = bodies[at].sprite.texture
	player.restore(at + Vector2i(0, -1), 2)
	var xp: int = party.xp
	party.fight.in_fight = true
	player.world_click()
	check("remains: not in a fight", DungeonMap.remains_searched.is_empty() and hud.last_message == "Not in the middle of a fight.")
	party.fight.in_fight = false
	player.world_click()
	await create_timer(0.1).timeout
	check("remains: a click finds what it holds (%s)" % [dungeon.pile_at(at).map(func(s): return s.label())], dungeon.pile_at(at).size() == 2 and not cursor.is_holding() and said.call("goes through the satchel.") and said.call("Inside: Healing Potion, Stale Bread x2."))
	check("remains: 5 XP, the news, and it looks searched", party.xp == xp + 5 and heard == [["items", sneak.hero_index]] and bodies[at].sprite.texture != whole)
	player.world_click()
	check("remains: the next click takes what lies there", cursor.is_holding() and dungeon.pile_at(at).size() == 1)
	cursor.release()
	dungeon.set_pile(at, [])
	player._interact()
	check("remains: once only", hud.last_message == "There is nothing left here." and heard.size() == 1 and party.xp == xp + 5)

	# A note, with F; read again.
	at = Vector2i(14, 16)
	player.restore(at + Vector2i(0, -1), 2)
	player._interact()
	await process_frame
	var notes := get_nodes_in_group("note_panel")
	check("remains: a note opens its panel, all of it on the screen", notes.size() == 1 and notes[0].label.text.begins_with("If you find me") and Rect2(0, 0, 640, 360).encloses(notes[0].get_global_rect()))
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc, true)
	await process_frame
	await process_frame
	check("remains: Esc puts it away, and opens no menu", get_nodes_in_group("note_panel").is_empty() and not paused)
	player._interact()
	check("remains: a note can be read again", get_nodes_in_group("note_panel").size() == 1 and heard.size() == 2)
	player.restore(at + Vector2i(0, -2), 2)
	await process_frame
	await process_frame
	check("remains: ...and walking off closes it", get_nodes_in_group("note_panel").is_empty())

	player.restore(Vector2i(16, 15), 2)
	player._interact()
	check("remains: an empty one", said.call("The pockets are empty. Somebody was here first.") and dungeon.item_at(Vector2i(16, 16)) == null)

	# The bite.
	at = Vector2i(17, 16)
	player.restore(at + Vector2i(0, -1), 2)
	party.god_mode = false
	sneak.hp = party.stats(sneak).max_hp
	var others: Array = party.members.filter(func(m): return m != sneak).map(func(m): return m.hp)
	banter.reset_timers()
	player._interact()
	var lost: int = party.stats(sneak).max_hp - sneak.hp
	check("remains: a bite costs the searcher 1 to 3 (%d), nobody else, and leaves the trap" % lost, lost >= 1 and lost <= 3 and party.members.filter(func(m): return m != sneak).map(func(m): return m.hp) == others
			and dungeon.item_at(at) != null and dungeon.item_at(at).def.resource_path.ends_with("/bear_trap.tres") and dungeon.traps.armed_at(at) == null)

	# It sits up.
	at = Vector2i(25, 16)
	player.restore(at + Vector2i(0, -1), 2)
	player._interact()
	var risen = DungeonMap.occupied.get(at)
	check("remains: one gets up where it sat, slow to strike", risen != null and risen.def.resource_path.ends_with("/skeleton.tres") and risen.attack_cooldown > 1.0)
	await process_frame
	await process_frame
	check("remains: ...and there is no body there any more", not bodies[at].sprite.visible and dungeon.remains.body_at(at).is_empty())
	dungeon.clear_monsters()
	party.fight.in_fight = false

	# Saving.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(dungeon.save_state()))
	check("remains: five are in the save, a damaged list is refused", saved.remains.size() == 5 and dungeon.validate_state(saved) == "" and dungeon.validate_state(saved.merged({"remains": [{"cell": [1, 1], "kind": "gold"}]}, true)) != "")
	var before: Dictionary = DungeonMap.remains_searched.duplicate()
	dungeon.remains.load_state([])
	check("remains: an older save has every body whole", DungeonMap.remains_searched.is_empty() and bodies[Vector2i(13, 16)].sprite.texture == whole)
	dungeon.remains.load_state(saved.remains)
	check("remains: loading puts them back, with no news", DungeonMap.remains_searched == before and bodies[Vector2i(13, 16)].sprite.texture != whole and heard.size() == 5)

	# Chance.
	load("res://scripts/combat_rules.gd").seed_rng(7)
	var counts := {}
	for i in 1000:
		var kind: String = Field.roll_kind(Vector2i(18, 16))
		counts[kind] = counts.get(kind, 0) + 1
	check("remains: chance finds something about half the time, and never a note (%s)" % counts, counts.items > 480 and counts.items < 620 and counts.nothing > 190 and counts.bite > 70 and counts.sits_up > 40 and not counts.has("note"))
	var near: Dictionary = DungeonMap.AMBUSHES.filter(func(a): return DungeonMap.ambush_state(a) == "armed")[0]
	check("remains: nothing gets up beside an ambush", range(300).all(func(_i): return Field.roll_kind(near.triggers[0]) != "sits_up"))
	press.call(KEY_F7)
	check("remains: F7 makes every body whole again", DungeonMap.remains_searched.is_empty())
	player.restore(Vector2i(18, 15), 2)
	player._interact()
	check("remains: one left to chance gives something (%s)" % heard.back()[0], heard.size() == 6 and heard.back()[0] in Field.KINDS and heard.back()[0] != "note")
	root.get_node("GameEvents").remains_searched.disconnect(hear)
	dungeon.clear_monsters()
	party.fight.in_fight = false
	sneak.hp = party.stats(sneak).max_hp
	for c in bodies:
		dungeon.set_pile(c, [])
	DungeonMap.remains_searched.clear()
	dungeon.remains.sync()


func _check_skull_arch(player: Node) -> void:
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var hud: Node = get_first_node_in_group("hud")
	var cursor: Node = get_first_node_in_group("cursor")
	if cursor.is_holding():
		cursor.release()
	var honest: Dictionary = dungeon.skull_arch_at(Vector2i(14, 2), 0)
	var secret: Dictionary = dungeon.skull_arch_at(Vector2i(20, 2), 0)
	var wall := Vector2i(20, 1)
	check("both skull arches stand in the wall, skull and candle in each", not honest.is_empty() and not secret.is_empty() and [honest, secret].all(func(a): return a.node.skull.visible and a.node.flame.visible and a.light.visible))
	check("only the secret one's skull looks aside", not honest.node.secret and secret.node.secret and absf(secret.node.skull.rotation.y) > absf(honest.node.skull.rotation.y) + 0.3)
	check("the face behind an arch is gone (its picture has the hole in it)", not dungeon._decor._faces.has(Vector3i(14, 1, 2)) and not dungeon._decor._faces.has(Vector3i(20, 1, 2)))
	player.restore(Vector2i(14, 2), 0)
	player.world_click()
	check("an honest skull does not move", hud.last_message == "An old skull. It does not move." and DungeonMap.is_wall(Vector2i(14, 1)) and DungeonMap.skull_doors.is_empty())
	player.restore(Vector2i(20, 2), 1)
	player._interact()
	check("facing another wall, F touches nothing", DungeonMap.skull_doors.is_empty())
	player.restore(Vector2i(20, 2), 0)
	var xp: int = party.xp
	var opened := []
	var hear := func(w): opened.append(w)
	root.get_node("GameEvents").secret_door_opened.connect(hear)
	player._interact()
	check("F on the secret's skull opens it (%s)" % hud.last_message, opened == [wall] and hud.lines.any(func(l): return str(l).contains("The skull turns. The wall sinks.")))
	check("the way is shut until the slab is down, and it is touched only once", DungeonMap.is_wall(wall) and dungeon.touch_skull(Vector2i(20, 2), 0) == "")
	await create_timer(0.2).timeout
	check("it counts as a secret found", party.xp == xp + 40)
	await create_timer(3.4).timeout
	check("then it is floor, with what it hid, and marked on the map", not DungeonMap.is_wall(wall) and dungeon.item_at(wall) != null and load("res://scripts/map_symbols.gd").icon_for(wall) == "secret")
	check("the arch is gone, the honest one is not", dungeon.alcoves.has(honest) and not dungeon.alcoves.any(func(a): return a.wall == wall))
	root.get_node("GameEvents").secret_door_opened.disconnect(hear)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(dungeon.save_state()))
	check("the open door is in the save, and a damaged list is refused", saved.skull_doors.size() == 1 and int(saved.skull_doors[0][0]) == 20 and int(saved.skull_doors[0][1]) == 1 and dungeon.validate_state(saved) == "" and dungeon.validate_state(saved.merged({"skull_doors": ["x"]}, true)) != "")
	DungeonMap.skull_doors.clear()
	dungeon.load_state(saved)
	check("a load opens it with no show", not DungeonMap.is_wall(wall) and opened.size() == 1)
	saved.erase("skull_doors")
	check("an older save has none, and is fine", dungeon.validate_state(saved) == "")


## The skulls that give: a jewel, a lamp that never burns out, and one that blows up and leaves its jewel. And what a jewel does to a weapon.
func _check_gambling_skulls(player: Node) -> void:
	const ItemStack := preload("res://scripts/item_stack.gd")
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var hud: Node = get_first_node_in_group("hud")
	var said := func(text: String) -> bool: return hud.lines.any(func(l): return str(l).contains(text))
	var pack_has := func(file: String) -> int:
		var n := 0
		for m in party.members:
			for st in m.backpack:
				if st != null and st.def.resource_path.ends_with(file):
					n += st.count
		return n
	var kept := []  # The packs are full here: make room, and put it all back after.
	for m in party.members:
		kept.append(m.backpack.duplicate())
		m.backpack.fill(null)
		party.heal(m, 999, "test", true)
	var god: bool = party.god_mode
	party.god_mode = false
	var jewel: Dictionary = dungeon.skull_arch_at(Vector2i(21, 4), 3)
	var bomb: Dictionary = dungeon.skull_arch_at(Vector2i(21, 6), 3)
	var lamp: Dictionary = dungeon.skull_arch_at(Vector2i(21, 8), 3)
	check("three gambling skulls, each with its tell", jewel.node.eyes.size() == 2 and bomb.node.eyes.size() == 2 and bomb.node.skull.material_override != null and lamp.node.eyes.size() == 2 and not lamp.node.flame.visible and lamp.light.visible)

	player.restore(Vector2i(21, 4), 3)
	player.world_click()
	await create_timer(0.1).timeout
	check("the jewelled skull gives its stone, once", said.call("A stone comes loose from its eye.") and pack_has.call("blood_stone.tres") == 1 and jewel.node.skull.visible and not jewel.node.eyes[0].visible)
	player.world_click()
	check("...and after that is an old skull", hud.last_message == "An old skull. It does not move." and pack_has.call("blood_stone.tres") == 1)

	player.restore(Vector2i(21, 8), 3)
	player._interact()
	await create_timer(0.1).timeout
	check("the glowing skull comes away as a lamp, and its niche is dark and empty", pack_has.call("skull_lamp.tres") == 1 and not lamp.node.skull.visible and not lamp.light.visible and dungeon.touch_skull(Vector2i(21, 8), 3) == "empty")
	var m = party.members[0]
	var hands: Array = m.hands.duplicate()
	var light: RefCounted = ItemStack.of(load("res://data/items/skull_lamp.tres"), 1)
	m.hands = [null, light]
	party._tick_lights(m, 5000.0)
	check("the lamp never burns out, and is a candle's light", m.hands[1] == light and light.seconds_left() == light.def.burn_seconds and party.held_lights().has(light) and light.def.light_energy == load("res://data/items/candle.tres").light_energy)
	party.flames_out = true
	check("...but cursed air puts it out", party.snuffed(light) and not party.held_lights().has(light))
	party.flames_out = false

	var sword: RefCounted = ItemStack.of(load("res://data/items/short_sword.tres"), 1)
	m.hands = [sword, null]
	var set_it: Dictionary = party.use_item(m.slot, load("res://data/items/blood_stone.tres"))
	check("a blood stone makes a sword drink (%s)" % set_it.message, set_it.used and sword.def.quality == "enchanted" and sword.def.effect == "thirsty" and sword.def.source_path().ends_with("short_sword.tres"))
	var again: Dictionary = party.use_item(m.slot, load("res://data/items/ember_stone.tres"))
	check("an enchanted one takes no second stone, and the stone is kept", not again.used and sword.def.effect == "thirsty")
	m.hands = [null, null]
	check("nor do empty hands", not party.use_item(m.slot, load("res://data/items/pale_stone.tres")).used)
	m.hands = [ItemStack.of(load("res://data/items/azure_brand.tres"), 1), null]
	check("nor does a legendary", not party.use_item(m.slot, load("res://data/items/pale_stone.tres")).used)
	m.hands = hands

	# The one that blows: stepping back is enough, staying hurts the front row and never kills.
	var health := func() -> Array: return party.members.map(func(h): return h.hp)
	player.restore(Vector2i(21, 6), 3)
	player.world_click()
	check("the cracked skull rattles, and nothing has happened yet", hud.last_message == "The skull rattles. Something hisses." and bomb.node.fuse > 0.0 and dungeon.item_at(Vector2i(21, 6)) == null)
	player.restore(Vector2i(20, 6), 3)
	var before: Array = health.call()
	await create_timer(1.7).timeout
	check("a step back is enough, and its stone lies on the floor", health.call() == before and dungeon.item_at(Vector2i(21, 6)) != null and dungeon.item_at(Vector2i(21, 6)).def.resource_path.ends_with("ember_stone.tres"))
	check("the skull is gone and its candle out", not bomb.node.skull.visible and not bomb.light.visible and dungeon.touch_skull(Vector2i(21, 6), 3) == "empty")
	dungeon.take_item(Vector2i(21, 6))
	DungeonMap.flags.erase(bomb.node.flag)
	await create_timer(0.1).timeout
	check("(put back)", bomb.node.skull.visible and bomb.light.visible)
	party.members[0].hp = 1
	player.restore(Vector2i(21, 6), 3)
	before = health.call()
	player.world_click()
	await create_timer(1.7).timeout
	var after: Array = health.call()
	check("staying costs the front row 2 to 5 each, the back row nothing, and never the last HP (%s -> %s)" % [before, after], after[0] == 1 and before[1] - after[1] >= 1 and before[1] - after[1] <= 5 and after[2] == before[2] and after[3] == before[3])
	dungeon.take_item(Vector2i(21, 6))
	DungeonMap.flags.erase(bomb.node.flag)
	await create_timer(0.1).timeout
	dungeon.set_alcove_lit(bomb, false)
	var had: int = pack_has.call("ember_stone.tres")
	player.world_click()
	check("with its candle out there is nothing to set it off", bomb.node.fuse < 0.0 and pack_has.call("ember_stone.tres") == had + 1)
	for i in party.members.size():
		party.members[i].backpack = kept[i]
		party.heal(party.members[i], 999, "test")
	party.god_mode = god


## The rune room: the runes show only in the dark (braziers snuffed, no flame in a hand), come in by steps, go when light returns, and
## touching them opens the wall.
func _check_runes(tools: Node, player: Node) -> void:
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var hud: Node = get_first_node_in_group("hud")
	for n in get_nodes_in_group("monsters"):
		n.free()
	if get_first_node_in_group("cursor").is_holding():
		get_first_node_in_group("cursor").release()
	var wall := Vector2i(3, 36)
	var front := Vector2i(3, 35)
	var near := Vector2i(2, 33)
	var far := Vector2i(4, 35)
	var r: Dictionary = dungeon.rune_field.runes.test_runes
	var station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Runes")[0]
	var keep := []
	for m in party.members:
		keep.append(m.hands.duplicate())
		m.hands = [null, null]
	tools._teleport(station)
	await create_timer(1.5).timeout
	check("the rune room starts lit by its two braziers, and no rune shows", DungeonMap.brazier_lit[near] and DungeonMap.brazier_lit[far]
			and not dungeon.rune_field.is_dark(r.entry) and r.level == 0.0 and not r.sprite.visible and not r.fade.visible and DungeonMap.is_wall(wall))
	dungeon.set_brazier(far, false)
	await create_timer(1.3).timeout
	check("one brazier still burning is enough to hide them", r.level == 0.0)
	dungeon.set_brazier(near, false)
	await create_timer(0.5).timeout
	check("both snuffed and no flame held: they come in by dim steps (%.2f)" % r.level, dungeon.rune_field.is_dark(r.entry) and r.fade.visible and not r.sprite.visible
			and r.level > 0.2 and r.level < 1.0)
	check("and cannot be touched yet", dungeon.runes_shown(front, 2) == "" and not dungeon.read_runes(front, 2))
	await create_timer(1.0).timeout
	check("after a second they are alive on the wall", r.sprite.visible and not r.fade.visible and dungeon.runes_shown(front, 2) == "test_runes")
	var torch: Resource = load("res://data/items/torch.tres")
	party.members[0].hands = [load("res://scripts/item_stack.gd").of(torch, 1), null]
	await create_timer(0.8).timeout
	check("a torch in a hand hides them again", r.level == 0.0 and not r.sprite.visible and dungeon.runes_shown(front, 2) == "")
	party.members[0].hands = [load("res://scripts/item_stack.gd").of(load("res://data/items/candle.tres"), 1), null]
	await create_timer(1.3).timeout
	check("so does a candle", r.level == 0.0)
	party.members[0].hands = [null, null]
	await create_timer(1.3).timeout
	player.restore(front, 1)
	player.world_click()
	check("facing another wall, a click reads nothing", not DungeonMap.runes_read.has("test_runes"))
	player.restore(front, 2)
	await create_timer(0.2).timeout
	player._interact()
	check("F at the shown runes reads them (%s)" % hud.last_message, DungeonMap.runes_read.has("test_runes") and hud.last_message == "The stone gives way.")
	check("the puzzle condition is met at once, and the wall is still solid while it opens", DungeonMap.puzzles_done.has("rune_reading") and DungeonMap.is_wall(wall))
	await create_timer(3.5).timeout
	check("then it is floor, the runes are gone and the closet is open", not DungeonMap.is_wall(wall) and not DungeonMap.is_blocked(wall) and not r.sprite.visible and not r.fade.visible)
	for i in 2:
		player._try_move(Vector2i(0, 1))
		await create_timer(0.5).timeout
	check("and the party can walk through", player.cell == Vector2i(3, 37))
	var saved: Dictionary = dungeon.save_state()
	check("the read runes are in the save, and a damaged list is refused", saved.runes_read == ["test_runes"] and dungeon.validate_state(saved) == "")
	var bad: Dictionary = saved.duplicate(true)
	bad.runes_read = [3]
	check("...refused", dungeon.validate_state(bad) != "")
	for i in party.members.size():
		party.members[i].hands = keep[i]
	await create_timer(0.5).timeout   # (Hands full again: let any remark about a light be said before the quiet is reset.)
	get_first_node_in_group("fight_tracker").in_fight = false
	get_first_node_in_group("banter").reset_timers()


## The offering altars (7e.5): solid, they refuse what they did not ask for, keep what they did, and that solves their puzzle.
func _check_altars(tools: Node, player: Node) -> void:
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var hud: Node = get_first_node_in_group("hud")
	var cursor: Node = get_first_node_in_group("cursor")
	var traps: Node = get_first_node_in_group("traps")
	for n in get_nodes_in_group("monsters"):
		n.free()
	if cursor.is_holding():
		cursor.release()
	var Stack := load("res://scripts/item_stack.gd")
	var bone: Resource = load("res://data/items/bone.tres")
	var skull: Resource = load("res://data/items/skull.tres")
	var bone_altar := Vector2i(9, 27)
	var skull_altar := Vector2i(13, 27)
	var station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Altars")[0]
	tools._teleport(station)
	check("two altars stand in the puzzle room, each drawn", DungeonMap.is_altar(bone_altar) and DungeonMap.is_altar(skull_altar) and dungeon.altars.altars.size() == 2)
	check("a bone and a skull lie beside them", dungeon.item_at(Vector2i(10, 26)).def == bone and dungeon.item_at(Vector2i(12, 26)).def == skull)
	player.restore(Vector2i(9, 26), 2)
	await create_timer(0.3).timeout
	player._try_move(Vector2i(0, 1))
	check("the altar is in the way (%s)" % hud.last_message, player.cell == Vector2i(9, 26) and hud.last_message == "The altar is in the way.")
	check("no trap can be set on it, and nothing can be discarded onto it", traps.can_set(bone_altar) != "" and not get_first_node_in_group("inventory").can_drop_on_floor())
	player.world_click()
	check("an empty hand finds it bare (%s)" % hud.last_message, hud.last_message == "A bare stone altar. It waits.")
	cursor.hold(Stack.of(load("res://data/items/key.tres"), 1))
	player.world_click()
	check("the wrong offering is ignored and stays in the hand", hud.last_message == "The altar ignores your offering." and cursor.is_holding() and dungeon.item_at(bone_altar) == null)
	cursor.release()
	cursor.hold(Stack.of(bone, 3))
	player.world_click()
	check("one bone of the three goes on", cursor.is_holding() and cursor.held.count == 2 and dungeon.item_at(bone_altar) != null and dungeon.item_at(bone_altar).count == 1)
	check("and the puzzle is solved: a reliquary rises with its potion", DungeonMap.puzzles_done.has("bone_altar") and DungeonMap.reliquaries.has(Vector2i(8, 27)) and not DungeonMap.puzzles_done.has("skull_altar"))
	check("the offering is gone from sight (nothing floats over the altar) but the altar still holds it", not dungeon.items[bone_altar].sprite.visible and dungeon.item_at(bone_altar) != null)
	player.world_click()
	check("a fed altar takes no more", hud.last_message == "The altar will take no more." and cursor.held.count == 2)
	cursor.release()
	player.world_click()
	check("and keeps what it was given", hud.last_message == "The altar keeps what it was given." and not cursor.is_holding() and dungeon.item_at(bone_altar) != null)
	check("nor can the loot pop-up take it back", player.world_right_click() == null)
	player.restore(Vector2i(13, 25), 2)
	await create_timer(0.3).timeout
	var keep: Array = party.members[0].hands.duplicate()
	party.members[0].hands = [Stack.of(load("res://data/items/dagger.tres"), 1), null]
	party.members[0].cooldown_left = 0.0
	party.act(party.members[0].slot, 0, true)
	await create_timer(0.4).timeout
	check("a thrown dagger falls short of the altar", dungeon.item_at(skull_altar) == null and dungeon.item_at(Vector2i(13, 26)) != null)
	party.members[0].hands = keep
	dungeon.take_item(Vector2i(13, 26))
	player.restore(Vector2i(13, 26), 2)
	cursor.hold(Stack.of(bone, 1))
	player.world_click()
	check("the skull's altar will not have a bone", hud.last_message == "The altar ignores your offering." and not DungeonMap.puzzles_done.has("skull_altar"))
	cursor.release()
	cursor.hold(Stack.of(skull, 1))
	player.world_click()
	check("the skull goes on and its reliquary rises", not cursor.is_holding() and DungeonMap.puzzles_done.has("skull_altar") and DungeonMap.reliquaries.has(Vector2i(12, 27)))
	check("a save holds the offerings and is accepted", dungeon.validate_state(dungeon.save_state()) == "")
	get_first_node_in_group("fight_tracker").in_fight = false
	get_first_node_in_group("banter").reset_timers()


## Weighted plates (7e.6): a heavy enough thing dropped on the plate holds the puzzle door while the party walks through.
func _check_plate(player: Node) -> void:
	var dungeon: Node = get_first_node_in_group("dungeon")
	var cursor: Node = get_first_node_in_group("cursor")
	for n in get_nodes_in_group("monsters"):
		n.free()
	if cursor.is_holding():
		cursor.release()
	var Stack := load("res://scripts/item_stack.gd")
	var hammer: Resource = load("res://data/items/war_hammer.tres")
	var dagger: Resource = load("res://data/items/dagger.tres")
	var plate := Vector2i(8, 20)
	var door := Vector2i(11, 23)
	dungeon.set_pile(plate, [])
	check("the weights: most things 1, leather armour 2, a bear trap 3, the war hammer 4", dagger.weight == 1 and load("res://data/items/leather_armour.tres").weight == 2
			and load("res://data/items/bear_trap.tres").weight == 3 and hammer.weight == 4 and dungeon.plate_weight(plate) == 3)
	player.restore(Vector2i(8, 19), 2)
	await create_timer(1.0).timeout
	check("nobody on the plate: it is up and the door shut", not dungeon.plate_held(plate) and not DungeonMap.open_doors.has(door))
	cursor.hold(Stack.of(dagger, 1))
	player.world_click()
	await create_timer(1.0).timeout
	check("a dagger is too light", dungeon.item_at(plate) != null and not dungeon.plate_held(plate) and not DungeonMap.open_doors.has(door))
	cursor.hold(Stack.of(dagger, 2))
	player.world_click()
	await create_timer(1.0).timeout
	check("two more make three, which is enough: the plate sinks and the door opens", dungeon.plate_held(plate) and dungeon.plates[plate].position.y < 0.0 and DungeonMap.open_doors.has(door))
	player.world_click()
	await create_timer(1.0).timeout
	check("lifting the top ones off lets it rise and the door shut", cursor.is_holding() and cursor.is_holding() and not dungeon.plate_held(plate) and dungeon.plates[plate].position.y > 0.0 and not DungeonMap.open_doors.has(door))
	cursor.release()
	cursor.hold(Stack.of(load("res://data/items/bear_trap.tres"), 1))
	player.world_click()
	await create_timer(0.3).timeout
	check("a trap put on a plate is not set there: it lies on it and holds it", not cursor.is_holding() and get_first_node_in_group("traps").armed_at(plate) == null and dungeon.plate_held(plate))
	dungeon.set_pile(plate, [])
	await create_timer(1.0).timeout
	cursor.hold(Stack.of(hammer, 1))
	player.world_click()
	await create_timer(0.3).timeout
	player.restore(Vector2i(11, 22), 2)
	await create_timer(1.0).timeout
	check("the war hammer holds the door with the party away from the plate", dungeon.plate_held(plate) and DungeonMap.open_doors.has(door))
	for i in 2:
		player._try_move(Vector2i(0, 1))
		await create_timer(0.4).timeout
	check("and the party walks through", player.cell == Vector2i(11, 24) and DungeonMap.open_doors.has(door))
	dungeon.set_pile(plate, [])
	await create_timer(1.0).timeout
	check("taken away, the door shuts behind them", not DungeonMap.open_doors.has(door))
	get_first_node_in_group("fight_tracker").in_fight = false
	get_first_node_in_group("banter").reset_timers()


## Polymorph All (a test room spell): every monster in sight within 4 tiles turns into a chicken for 8 seconds, bosses and those
## further off untouched; a chicken runs and never strikes, killing it kills the monster, and when the time is up it is itself again.
func _check_polymorph(player: Node) -> void:
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var party: Node = get_first_node_in_group("party")
	var dungeon: Node = get_first_node_in_group("dungeon")
	var banter: Node = get_first_node_in_group("banter")
	banter.reset_timers()
	banter.said.clear()
	var spell: Resource = load("res://data/debug/polymorph_all.tres")
	var slot := -1
	var hand := -1
	for m in party.members:
		for h in 2:
			if spell in party.spells_in(m.slot, h):
				slot = m.slot
				hand = h
	check("Polymorph All is in the Mage's spellbook in the test room", slot >= 0 and party.members[slot].class_id() == "mage")
	if slot < 0:
		return
	var tiers: Resource = load("res://scripts/monster_tiers.gd").get_config()
	var row: Dictionary = tiers.rows["polymorphed"]
	var old_chance: Array = row.chance
	row.chance = [100, 100, 100, 100]  # (No dice: everything it can touch turns.)
	party.god_mode = true
	player.restore(Vector2i(20, 14), 3)
	await create_timer(0.3).timeout
	var skeleton: Node = dungeon.spawn_monster(load("res://data/monsters/skeleton.tres"), Vector2i(21, 14))
	var slime: Node = dungeon.spawn_monster(load("res://data/monsters/slime.tres"), Vector2i(22, 13))
	var boss: Node = dungeon.spawn_monster(load("res://data/monsters/warden.tres"), Vector2i(18, 14))
	var far: Node = dungeon.spawn_monster(load("res://data/monsters/skeleton.tres"), Vector2i(26, 14))
	skeleton.hp = skeleton.max_hp() / 2
	var m = party.members[slot]
	m.mana = 20.0
	m.cooldown_left = 0.0
	get_first_node_in_group("fight_tracker").in_fight = true  # (Already fighting: no battle cry takes the banter slot first.)
	banter.reset_timers()
	check("it is cast", party.cast(slot, hand, spell))
	var record: Array = party.last_polymorph
	check("it costs 10 mana", is_equal_approx(m.mana, 10.0))
	check("map() built a record per monster in reach: the monster, its tile and its HP as a percentage (%s)" % str(record.map(func(r): return [r.cell, r.hp_percent])),
			record.size() == 2 and record.any(func(r): return r.monster == skeleton and r.cell == Vector2i(21, 14) and r.hp_percent == 50)
			and record.any(func(r): return r.monster == slime and r.hp_percent == 100))
	check("the two near ones are chickens: the chicken shows and the monster's own sprite is hidden", skeleton.has_status("polymorphed") and slime.has_status("polymorphed")
			and skeleton.disguise_sprite != null and skeleton.disguise_sprite.visible and not skeleton.sprite.visible)
	check("the boss and the one 6 tiles off are untouched", not boss.has_status("polymorphed") and not far.has_status("polymorphed") and boss.sprite.visible)
	check("Brother Felix is smug about it (%s)" % str(banter.said), banter.said.any(func(s): return str(s).begins_with("Brother Felix:")))
	check("it is not ready again at once", not party.spell_ready(slot, spell))
	await create_timer(2.5).timeout
	var d: Vector2i = skeleton.cell - player.cell
	check("a chicken runs from the party and never strikes (now %s away)" % str(d), absi(d.x) + absi(d.y) > 1 and skeleton.blows_struck == 0 and slime.blows_struck == 0)
	slime.take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": m.hero_index})
	check("killing a chicken kills the monster", slime.dying)
	var hp_before: int = skeleton.hp
	skeleton.statuses["polymorphed"].left = 0.01
	await create_timer(0.2).timeout
	check("when the time is up filter() finds it and it is itself again, with the HP it had", not skeleton.has_status("polymorphed") and skeleton.disguise_sprite == null
			and skeleton.sprite.visible and skeleton.hp == hp_before and is_instance_valid(skeleton) and not skeleton.dying)
	row.chance = old_chance
	party.god_mode = false
	for n in get_nodes_in_group("monsters"):
		n.free()
	get_first_node_in_group("fight_tracker").in_fight = false
	banter.reset_timers()


## The slime swarm (scripts/slime_swarm.gd). On each slime's turn: touching slimes merge at once (sizes and HP added up: two small
## make an Ooze, three a Megaslimezoid, the SUPER slime); others a short WALK away regroup on one meeting point clear of the party,
## going round the party; a doorway or a one-tile corridor keeps them apart; nothing splits when it dies; the / key logs it.
func _check_swarm(player: Node, tools: Node, press: Callable) -> void:
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var dungeon: Node = get_first_node_in_group("dungeon")
	var swarm: Node = get_first_node_in_group("slime_swarm")
	var party: Node = get_first_node_in_group("party")
	var banter: Node = get_first_node_in_group("banter")
	check("the dungeon has a slime swarm node", swarm != null)
	if swarm == null:
		return
	banter.reset_timers()
	banter.said.clear()
	party.god_mode = true
	var slime: Resource = load("res://data/monsters/swarm_slime.tres")
	var ooze: Resource = load("res://data/monsters/swarm_ooze.tres")
	var mega_def: Resource = load("res://data/monsters/swarm_megaslimezoid.tres")
	var gloop: Resource = load("res://data/monsters/swarm_gloopocalypse.tres")
	check("sizes pick the kind: 1 slime, 2 ooze, 3-5 Megaslimezoid, 6 Gloopocalypse", swarm.kind_for_size(slime, 1) == slime
			and swarm.kind_for_size(slime, 2) == ooze and swarm.kind_for_size(ooze, 3) == mega_def and swarm.kind_for_size(slime, 5) == mega_def
			and swarm.kind_for_size(mega_def, 6) == gloop)
	var spawn := func(def: Resource, c: Vector2i) -> Node:
		var mon: Node = dungeon.spawn_monster(def, c)
		mon.holds_ground = true
		mon.move_wait = 999.0  # (Moves only when the test gives it a turn.)
		return mon
	var swarm_now := func() -> Array:
		return get_nodes_in_group("monsters").filter(func(mon): return not mon.dying and str(mon.def.merge_into) != "")
	# One turn for every swarm slime: each takes its move turn, then the steps play out.
	var take_turns := func() -> void:
		for mon in swarm_now.call():
			if is_instance_valid(mon) and not mon.dying and not mon._walking:
				mon._on_tick()
		for mon in get_nodes_in_group("monsters"):
			mon.move_wait = 999.0
		await create_timer(0.35).timeout

	# The test case: three slimes 4 tiles apart in a room, the party at the doorway.
	player.restore(Vector2i(34, 41), 1)
	await create_timer(0.3).timeout
	press.call(KEY_SLASH)
	check("/ turns the slime debug log on", swarm.debug_log)
	swarm.log_lines.clear()
	var three: Array = [spawn.call(slime, Vector2i(26, 43)), spawn.call(slime, Vector2i(30, 43)), spawn.call(slime, Vector2i(28, 45))]
	var plan: Dictionary = swarm.take_turn(three[0])
	check("three slimes a short walk apart regroup on one tile clear of the party (%s)" % str(plan.get("target")),
			plan.state == "regroup" and plan.target != null and swarm.tiles_apart(plan.target, player.cell) > swarm.PARTY_CLEAR
			and swarm.take_turn(three[1]).target == plan.target and swarm.take_turn(three[2]).target == plan.target)
	var turns := 0
	while turns < 6 and swarm.merges.filter(func(m): return m.size == 3).is_empty():
		await take_turns.call()
		turns += 1
	var supers: Array = swarm_now.call().filter(func(mon): return mon.def == mega_def)
	var made: Node = supers[0] if supers.size() == 1 else null
	check("within ~4 turns they meet away from the door and merge into the SUPER slime (%d turns)" % turns,
			made != null and turns <= 5 and swarm_now.call().size() == 1 and swarm.size_of(made) == 3
			and swarm.tiles_apart(made.cell, player.cell) > 1)
	check("its HP is the parts' HP added up (18)", made != null and made.hp == 18 and made.max_hp() == 18)
	check("it is drawn bigger than a slime", made != null and made.sprite.pixel_size > slime.pixel_size)
	check("the debug log tells each slime's state and target", swarm.log_lines.any(func(l): return str(l).contains("REGROUP ->"))
			and swarm.log_lines.any(func(l): return str(l).contains("MERGE ->")))
	check("Brother Felix is smug about it", banter.said.any(func(s): return str(s).begins_with("Brother Felix:")))
	check("a merged slime saves its size and its maximum HP", made != null and int(made.save_state().size) == 3 and int(made.save_state().max_hp) == 18)
	press.call(KEY_SLASH)
	check("/ turns it off again", not swarm.debug_log)
	# Unless one is killed first: the other two make only an Ooze.
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var two: Array = [spawn.call(slime, Vector2i(26, 43)), spawn.call(slime, Vector2i(30, 43)), spawn.call(slime, Vector2i(28, 45))]
	two[2].take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	await process_frame
	turns = 0
	while turns < 8 and swarm_now.call().size() > 1:
		await take_turns.call()
		turns += 1
	check("kill one first and the other two only make an Ooze", swarm_now.call().size() == 1 and swarm_now.call()[0].def == ooze)
	# A slime at the party fights rather than merging; touching slimes merge at once; doors and corridors keep them apart.
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var fighter: Node = spawn.call(slime, Vector2i(33, 41))
	var partner: Node = spawn.call(slime, Vector2i(32, 41))
	fighter._on_tick()
	check("a slime beside the party attacks instead of merging", is_instance_valid(fighter) and not fighter.dying
			and str(swarm.log_lines.back()).contains("ATTACK"))
	var fx: Node = get_first_node_in_group("spell_effects")
	var live_before: int = fx.live
	var merges_before: int = swarm.merges.size()
	partner._on_tick()
	check("its partner on its own turn asks to merge: both are marked, and the merge waits for the end of the frame", partner.is_merging
			and fighter.is_merging and not partner.dying and swarm.merges.size() == merges_before)
	await process_frame
	check("then merges with it, once", (not is_instance_valid(partner) or partner.dying) and swarm.merges.size() == merges_before + 1)
	var ooze_made: Node = swarm_now.call().filter(func(mon): return mon.def == ooze).front() if swarm_now.call().any(func(mon): return mon.def == ooze) else null
	check("the merge plays its PixelLab effect and the new slime waits for the splat", fx.live == live_before + 1
			and ooze_made != null and not ooze_made.visible)
	await create_timer(swarm.MERGE_REVEAL + 0.1).timeout
	check("then it appears", is_instance_valid(ooze_made) and ooze_made.visible)
	check("and rises out of a puddle: its PixelLab forming clip plays, and it holds still until it has risen", is_instance_valid(ooze_made)
			and ooze_made._one_shot == ooze.form_frames and ooze.form_frames.size() == 9 and ooze_made.move_wait > 0.3
			and [ooze, mega_def, gloop].all(func(d): return d.form_frames.size() == 9 and d.form_frames[8] < d.hframes))
	check("each tier has its own sheet", [slime, ooze, mega_def, gloop].all(func(d): return str(d.sheet.resource_path).contains(d.resource_path.get_file().get_basename())))
	await process_frame
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	dungeon.open_door(Vector2i(25, 46))
	await create_timer(0.9).timeout
	var in_door: Node = spawn.call(slime, Vector2i(25, 46))
	spawn.call(slime, Vector2i(25, 45))
	var in_corridor: Node = spawn.call(slime, Vector2i(31, 46))
	spawn.call(slime, Vector2i(31, 45))
	check("a slime in a doorway or a one-tile corridor merges with nobody", swarm.touching_group(in_door).size() == 1
			and swarm.touching_group(in_corridor).size() == 1)
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	# Path distance, not a straight line: two tiles apart through a wall is a long walk round by the door.
	var north: Node = spawn.call(slime, Vector2i(28, 45))
	spawn.call(slime, Vector2i(28, 47))
	check("two slimes either side of a wall are not a regroup (the walk is 8)", swarm.regroup_cluster(north).size() == 1)
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	# The path goes round the party, never across the tiles beside it.
	player.restore(Vector2i(30, 43), 1)
	await create_timer(0.3).timeout
	spawn.call(slime, Vector2i(28, 42))
	var east: Node = spawn.call(slime, Vector2i(32, 42))  # (4 steps apart, the short way past the party's side.)
	var goal = swarm.meeting_point(swarm.regroup_cluster(east))
	var route := [east.cell]
	for i in 12:
		if not is_instance_valid(east) or east.dying:
			break
		east._on_tick()
		east.move_wait = 999.0
		if is_instance_valid(east) and not east.dying:
			route.append(east.cell)
		await create_timer(0.35).timeout
	check("the meeting point is clear of the party and the walk there goes round it (%s, %s)" % [str(goal), str(route)],
			goal != null and swarm.tiles_apart(goal, player.cell) > 2 and route.size() > 2
			and not route.any(func(c): return swarm.beside_party(c)) and (not is_instance_valid(east) or east.dying))
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	# Nothing splits: every swarm slime dies for good when killed, and no new slime comes out of it.
	player.restore(Vector2i(34, 43), 1)
	await create_timer(0.3).timeout
	for kind in [slime, ooze, mega_def, gloop]:
		check("%s has nothing to split into" % kind.display_name, str(kind.split_into) == "" and int(kind.split_count) == 0)
		var one: Node = dungeon.spawn_monster(kind, Vector2i(28, 42))
		one.take_hit({"hit": true, "damage": 9999, "chance": 100, "crit": false, "by": 0})
		await process_frame
		var left := get_nodes_in_group("monsters").filter(func(mon): return not mon.dying)
		check("killed, a %s dies for good: nothing spawns from it (%d left)" % [kind.display_name, left.size()], one.dying and left.is_empty())
		for x in get_nodes_in_group("monsters"):
			x.free()
		await process_frame
	DungeonMap.set_flag(swarm.TOP_DEAD_FLAG, false)  # (The Megaslimezoid and Gloopocalypse just killed were the biggest alive.)
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var s_a: Node = dungeon.spawn_monster(slime, Vector2i(28, 42), 3)
	var s_b: Node = dungeon.spawn_monster(slime, Vector2i(29, 42), 2)
	swarm.request_merge([s_a, s_b])
	await process_frame
	var joined: Node = swarm.last_merged
	check("two Slimes of 3 and 2 HP merge into an Ooze of 5 HP whose maximum is 5: merging builds no spare HP", joined.hp == 5 and joined.max_hp() == 5)
	# Merging is idempotent: four Oozes touching at once, every one of them taking its turn (and forced merges on top), make ONE slime.
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var quad: Array = []
	for c in [Vector2i(27, 42), Vector2i(28, 42), Vector2i(29, 42), Vector2i(28, 43)]:
		quad.append(spawn.call(ooze, c))
	var hp_in := 0
	for m in quad:
		hp_in += m.hp
	var merges_at: int = swarm.merges.size()
	var leaders := []
	for m in quad:
		leaders.append(swarm.take_turn(m).get("leader"))
	var forced_again = swarm.request_merge(quad)
	var forced_part = swarm.request_merge([quad[1], quad[3]])
	var lowest: Node = quad[0]
	for m in quad:
		if m.get_instance_id() < lowest.get_instance_id():
			lowest = m
	check("four touching Oozes all take their turn: one merge is asked for, led by the lowest instance id; the other turns and forced merges ask nothing",
			leaders[0] == lowest and leaders.slice(1).all(func(l): return l == null) and forced_again == null and forced_part == null
			and quad.all(func(m): return m.is_merging and not m.dying) and swarm.merges.size() == merges_at)
	await process_frame
	await process_frame
	var after_quad: Array = get_nodes_in_group("monsters").filter(func(mon): return not mon.dying)  # (Four Oozes make a Gloopocalypse.)
	check("at the end of the frame exactly one slime is made of them, with exactly their HP (%d slimes, %d merges)" % [after_quad.size(), swarm.merges.size() - merges_at],
			swarm.merges.size() == merges_at + 1 and after_quad.size() == 1 and after_quad[0].hp == hp_in and swarm.size_of(after_quad[0]) == 8 and after_quad[0].def == gloop
			and get_nodes_in_group("monsters").size() == 1)
	# One killed before the end of the frame is left out; with only one left nothing merges and it is free again.
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var pair: Array = [spawn.call(ooze, Vector2i(27, 42)), spawn.call(ooze, Vector2i(28, 42))]
	swarm.request_merge(pair)
	pair[1].take_hit({"hit": true, "damage": 999, "chance": 100, "crit": false, "by": 0})
	merges_at = swarm.merges.size()
	await process_frame
	check("an Ooze killed while its merge waits is left out: nothing merges, and the other is free to merge again",
			swarm.merges.size() == merges_at and is_instance_valid(pair[0]) and not pair[0].dying and not pair[0].is_merging)
	# Once the biggest slime has been killed, the swarm grows no bigger.
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	DungeonMap.set_flag(swarm.TOP_DEAD_FLAG, false)  # (The Megaslimezoids killed above were each the biggest alive.)
	var small_a: Node = dungeon.spawn_monster(slime, Vector2i(27, 42))
	var mid_b: Node = dungeon.spawn_monster(ooze, Vector2i(29, 42))
	small_a.take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	mid_b.take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	await process_frame
	check("killing small slimes (a Slime, an Ooze) does not stop the swarm growing", not swarm.top_dead())
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var mega_small: Node = dungeon.spawn_monster(mega_def, Vector2i(27, 42))
	var mega_big: Node = dungeon.spawn_monster(mega_def, Vector2i(29, 46))
	mega_big.swarm_size = 5
	mega_small.take_hit({"hit": true, "damage": 999, "chance": 100, "crit": false, "by": 0})
	await process_frame
	check("killing a Megaslimezoid while a bigger one lives does not stop it either", not swarm.top_dead())
	mega_big.take_hit({"hit": true, "damage": 999, "chance": 100, "crit": false, "by": 0})
	await process_frame
	var after_big := get_nodes_in_group("monsters").filter(func(mon): return not mon.dying)
	var fresh: Node = dungeon.spawn_monster(ooze, Vector2i(28, 42))
	check("killing the biggest (a size-5 Megaslimezoid) does: nothing spawns, the swarm grows no bigger, and an Ooze cannot merge (%d left)" % after_big.size(),
			swarm.top_dead() and after_big.is_empty() and not swarm.can_join(fresh))
	DungeonMap.set_flag(swarm.TOP_DEAD_FLAG, false)
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	check("the Gloopocalypse is not dead yet, so the top kind is still allowed", not swarm.top_dead() and swarm.can_join(dungeon.spawn_monster(mega_def, Vector2i(28, 42))))
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var big: Node = dungeon.spawn_monster(gloop, Vector2i(28, 42))
	var before_n := get_nodes_in_group("monsters").size()
	big.take_hit({"hit": true, "damage": 9999, "chance": 100, "crit": false, "by": 0})
	await process_frame
	var left_over := get_nodes_in_group("monsters").filter(func(mon): return not mon.dying)
	check("the Gloopocalypse dies for good: nothing spawns from him (%d left) and the run remembers it is dead" % left_over.size(), left_over.is_empty() and big.dying and swarm.top_dead() and before_n == 1)
	check("the Gloopocalypse has no pieces to leave", str(gloop.split_into) == "" and int(gloop.split_count) == 0)
	var meg: Node = dungeon.spawn_monster(mega_def, Vector2i(28, 42))
	meg.merge_rest = 0
	check("and the swarm is broken: a Megaslimezoid cannot join a merge", not swarm.can_join(meg))
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	var bits := []
	for x in [27, 28, 29]:
		bits.append(dungeon.spawn_monster(ooze if x != 29 else slime, Vector2i(x, 42)))
	check("nor can anything smaller: Oozes and slimes touching side by side stay as they are and stay apart", bits.all(func(m): return not swarm.can_join(m))
			and swarm.touching_group(bits[0]).size() == 1 and swarm.regroup_cluster(bits[0]).size() == 1)
	DungeonMap.set_flag(swarm.TOP_DEAD_FLAG, false)
	for n in get_nodes_in_group("monsters"):
		n.free()
	await process_frame
	party.god_mode = false
	for n in get_nodes_in_group("monsters"):
		n.free()
	get_first_node_in_group("fight_tracker").in_fight = false
	banter.reset_timers()


## One dart looks like one dart (floor, cursor, quick slot, hand), two or more like the bundle.
func _check_single_dart() -> void:
	var dungeon: Node = get_first_node_in_group("dungeon")
	var party: Node = get_first_node_in_group("party")
	var cursor: Node = get_first_node_in_group("cursor")
	var darts: Resource = load("res://data/items/darts.tres")
	var Stack := preload("res://scripts/item_stack.gd")
	check("darts have art for one, different from the bundle's", darts.single_icon != null and darts.hud_texture(1) == darts.single_hud_icon and darts.hud_texture(2) == darts.hud_icon
			and darts.shown_icon(1) == darts.single_icon and darts.shown_icon(5) == darts.icon and darts.floor_texture(1) == darts.single_floor_icon and darts.floor_texture(3) == darts.floor_icon)
	var other: Resource = load("res://data/items/dagger.tres")
	check("an item without it keeps its one picture", other.floor_texture(1) == other.floor_icon and other.shown_icon(1) == other.icon)
	var at := Vector2i(6, 6)
	dungeon.set_pile(at, [])
	dungeon.place_item(at, Stack.of(darts, 1))
	check("one dart on the floor lies as one", dungeon.items[at].sprite.texture == darts.single_floor_icon)
	dungeon.place_item(at, Stack.of(darts, 1))
	check("a second landing on it makes the bundle", dungeon.items[at].sprite.texture == darts.floor_icon and dungeon.item_at(at).count == 2)
	dungeon.item_at(at).count = 1
	await process_frame
	await process_frame
	check("and taking one back off leaves one", dungeon.items[at].sprite.texture == darts.single_floor_icon)
	dungeon.set_pile(at, [])
	if cursor.is_holding():
		cursor.release()
	cursor.hold(Stack.of(darts, 3))
	var bundle: bool = cursor.icon.texture == darts.icon
	cursor.held.count = 1
	cursor.refresh()
	check("on the cursor too", bundle and cursor.icon.texture == darts.single_icon)
	cursor.release()
	var m: Variant = party.members[0]
	var keep: Variant = m.quick[0]
	var keep_hand: Variant = m.hands[1]
	party.set_quick(m.slot, 0, Stack.of(darts, 1))
	m.hands[1] = Stack.of(darts, 1)
	await process_frame
	await process_frame
	var hud: Node = get_first_node_in_group("party_hud")
	var found_quick := false
	var found_hand := false
	for node in hud.find_children("*", "TextureRect", true, false):
		found_quick = found_quick or node.texture == darts.single_hud_icon
	for node in hud.find_children("*", "TextureButton", true, false):
		found_hand = found_hand or node.texture_normal == darts.single_hud_icon
	check("and in a quick slot and a hand", found_quick and found_hand)
	party.set_quick(m.slot, 0, keep)
	m.hands[1] = keep_hand


## The monster pacing station: its tuning keys, the pack, and flanking (one monster at a time, only after being held back).
func _check_pacing(tools: Node, press: Callable, player: Node) -> void:
	for n in get_nodes_in_group("monsters"):
		n.free()
	var skel: Resource = load("res://data/monsters/skeleton.tres")
	var step0: float = skel.step_interval
	var react0: float = skel.reaction_delay
	tools.tune_index = 0
	press.call(KEY_BRACKETRIGHT)
	check("] raises every monster's step interval", is_equal_approx(skel.step_interval, step0 + 0.1))
	press.call(KEY_O)
	press.call(KEY_BRACKETLEFT)
	check("O then [ lowers the reaction delay", is_equal_approx(skel.reaction_delay, maxf(0.0, react0 - 0.1)))
	tools._refresh_help()
	check("the help shows the pacing table", tools.help_label.text.contains("MONSTER PACING") and tools.help_label.text.contains("SKELETON"))
	press.call(KEY_Y)
	check("Y puts the pacing back from the files", is_equal_approx(skel.step_interval, step0) and is_equal_approx(skel.reaction_delay, react0))
	var station: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Monster pacing")[0]
	tools._teleport(station)
	press.call(KEY_SEMICOLON)
	check("; spawns a pack of three ahead", get_nodes_in_group("monsters").size() == 3)
	for n in get_nodes_in_group("monsters"):
		n.free()
	# Flanking, in the open arena: the party faces north with a skeleton in front and two more coming from the sides.
	var dungeon: Node = get_first_node_in_group("dungeon")
	player.restore(Vector2i(6, 6), 0)
	var lead: Node = dungeon.spawn_monster(skel, Vector2i(6, 5))
	var second: Node = dungeon.spawn_monster(skel, Vector2i(8, 6))
	var third: Node = dungeon.spawn_monster(skel, Vector2i(4, 6))
	for m in [lead, second, third]:
		m.move_wait = 999.0  # Their own clocks are stopped: the test moves them.
	var beside := func(m: Node) -> bool:
		var d: Vector2i = m.cell - player.cell
		return absi(d.x) + absi(d.y) == 1
	for i in 4:
		second.behaviour.held_back = 0.0
		second._on_tick()
		third.behaviour.held_back = 0.0
		third._on_tick()
	check("monsters queue behind the one at the party instead of going round (%s, %s)" % [second.cell, third.cell],
			not beside.call(second) and not beside.call(third))
	for i in 3:
		second.behaviour.held_back = skel.flank_after + 0.1
		second._on_tick()
	check("after being held back a while one may go round to the party's side (%s)" % second.cell, beside.call(second) and second.behaviour._has_pass())
	for i in 3:
		third.behaviour.held_back = 99.0
		third._on_tick()
	check("only one monster at a time goes round (%s)" % third.cell, not beside.call(third))
	for n in get_nodes_in_group("monsters"):
		n.free()
	# The traps station: a bear trap already armed, and one to pick up.
	var traps_room: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Traps")[0]
	tools._teleport(traps_room)
	var trap_field: Node = get_first_node_in_group("traps")
	check("the traps station has an armed bear trap", trap_field != null and trap_field.armed_at(Vector2i(34, 20)) != null)
	# The held-monster room: 9 holds the monster in front, 0 frees it.
	var held_room: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Held monster")[0]
	tools._teleport(held_room)
	tools._spawn("res://data/monsters/skeleton.tres")
	var target: Node = get_nodes_in_group("monsters")[0]
	press.call(KEY_9)
	check("9 holds the monster in front", target.has_status("held"))
	press.call(KEY_0)
	check("0 frees every held monster", not target.has_status("held"))
	await _check_abilities(target)
	for n in get_nodes_in_group("monsters"):
		n.free()
	# The item table: right-click the pile in front for the loot pop-up.
	var table: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Item table")[0]
	tools._teleport(table)
	await process_frame
	var the_party: Node = get_first_node_in_group("party")
	var the_dungeon: Node = get_first_node_in_group("dungeon")
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	var pile_before: int = the_dungeon.pile_at(front).size()
	var loot: Node = player.world_right_click(Vector2(200, 120))
	await process_frame
	check("right-click on a pile opens the loot pop-up on the pop-up layer, a row per hero and Take all", loot != null and pile_before >= 2
			and loot.get_parent() == get_first_node_in_group("popups") and loot.rows.size() == 4 and loot.take_all_button != null)
	var first = loot.rows[0].member
	var top = the_dungeon.item_at(front)
	var pack_count := func(m, def): return m.backpack.filter(func(s): return s != null and s.def == def).reduce(func(a, s): return a + s.count, 0)
	var had: int = pack_count.call(first, top.def)
	var top_count: int = top.count
	loot.choose(0)
	await process_frame
	check("choosing a hero puts the item in their backpack and takes it off the floor", pack_count.call(first, top.def) == had + top_count
			and the_dungeon.pile_at(front).size() == pile_before - 1 and (not is_instance_valid(loot) or loot.is_queued_for_deletion()))
	check("...with a line saying who stowed it", str(get_first_node_in_group("hud").last_message).begins_with("%s stows" % first.name()))
	# A dead hero is listed last, and can still carry.
	var thief = the_party.members.filter(func(m): return m.class_id() == "thief")[0]
	thief.hp = 0
	loot = player.world_right_click()
	check("a dead hero is listed last", loot != null and loot.rows[-1].member == thief)
	loot.take_all()
	await process_frame
	check("Take all shares the pile out and empties the tile", the_dungeon.item_at(front) == null
			and str(get_first_node_in_group("hud").last_message).contains(" takes "))
	thief.hp = thief.def.max_hp
	# Can't use and full: the leather armour (the Mage can't wear it) and a full pack.
	var armour: Resource = load("res://data/items/leather_armour.tres")
	the_dungeon.place_item(front, armour)
	var mage = the_party.members.filter(func(m): return m.class_id() == "mage")[0]
	var saved_pack: Array = mage.backpack.duplicate()
	for i in mage.backpack.size():
		if mage.backpack[i] == null:
			mage.backpack[i] = load("res://scripts/item_stack.gd").of(load("res://data/items/key.tres"), 1)
	loot = player.world_right_click()
	var mage_row: Dictionary = loot.rows.filter(func(r): return r.member == mage)[0]
	check("the Mage's row says can't use and full, and is disabled", not mage_row.usable and mage_row.room == "FULL" and mage_row.button.disabled)
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	check("Esc closes it", not is_instance_valid(loot) or loot.is_queued_for_deletion())
	var first_hero = the_party.carry_order()[0]
	first_hero.backpack[first_hero.backpack.size() - 1] = null  # (The test room stocks every item in the packs: leave this one room.)
	loot = player.world_right_click()
	var key2 := InputEventKey.new()
	key2.physical_keycode = KEY_1
	key2.pressed = true
	var first_now = loot.rows[0].member
	root.push_input(key2)
	await process_frame
	key2.pressed = false
	root.push_input(key2)
	check("1 gives it to the first hero listed", first_now.backpack.any(func(s): return s != null and s.def == armour) and the_dungeon.item_at(front) == null)
	mage.backpack = saved_pack
	# The light room: dark (sconces: one lit, two unlit, two empty), a torch and candles to try, and = burns the lit lights down.
	var light_room: Dictionary = DungeonMap.STATIONS.filter(func(s): return s.name == "Light and dark")[0]
	tools._teleport(light_room)
	var room_torches: Array = DungeonMap.TORCHES.filter(func(t): return t.y >= 33 and t.y <= 38 and t.x >= 6 and t.x <= 19)
	var dungeon_node: Node = get_first_node_in_group("dungeon")
	var on_table = dungeon_node.item_at(Vector2i(10, 34))
	check("the light room is dark and has torches to pick up", room_torches.all(func(t): return t.w != DungeonMap.SCONCE_LIT or t.x == 9) and on_table != null and on_table.def.is_light())
	var kinds := {}
	for t in room_torches:
		kinds[t.w] = int(kinds.get(t.w, 0)) + 1
	check("the light room has sconces of all three kinds (lit, unlit with a torch, empty)", kinds.size() == 3 and dungeon_node.sconce_at(Vector3i(9, 33, 0)) == DungeonMap.SCONCE_UNLIT
			and dungeon_node.sconce_at(Vector3i(15, 33, 0)) == DungeonMap.SCONCE_EMPTY and dungeon_node.sconce_at(Vector3i(9, 38, 2)) == DungeonMap.SCONCE_LIT)
	var lit: Array = get_first_node_in_group("party").held_lights()
	press.call(KEY_EQUAL)
	check("= burns every lit light down to its last seconds", not lit.is_empty() and lit.all(func(s): return s.seconds_left() <= 10.0))
	check("the light room has a curse zone over its east end, with haze", DungeonMap.curse_zone_at(Vector2i(16, 36)) == "light_room" and DungeonMap.curse_zone_at(Vector2i(12, 36)) == ""
			and dungeon_node.curse._haze.size() == 48 and DungeonMap.zone_tier_violations().is_empty())
	press.call(KEY_BACKSLASH)
	check("the backslash key lifts the zone (no haze, flames live) and puts it back", DungeonMap.zone_cleared("light_room") and dungeon_node.curse._haze.is_empty() and not dungeon_node.flame_blocked(Vector2i(16, 36)))
	press.call(KEY_BACKSLASH)
	check("and again: it is back", not DungeonMap.zone_cleared("light_room") and dungeon_node.curse._haze.size() == 48 and dungeon_node.flame_blocked(Vector2i(16, 36)))
	var fight: Node = get_first_node_in_group("party").fight
	var waited := 0.0
	while fight.in_fight and waited < 8.0:  # Let the fight these monsters started end, so later checks start calm.
		await create_timer(0.25).timeout
		waited += 0.25


func _check_game() -> void:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await create_timer(0.8).timeout
	var tools: Node = null
	for c in scene.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("test_room_tools.gd"):
			tools = c
	check("tools are added in a debug build", tools != null)
	if tools == null:
		return
	var party: Node = get_first_node_in_group("party")
	var player: Node = get_first_node_in_group("player")
	var dungeon: Node = get_first_node_in_group("dungeon")
	var in_packs := {}
	for m in party.members:
		for st in m.backpack:
			if st != null:
				in_packs[st.def.resource_path.get_file()] = true
	var all_items := Array(DirAccess.open("res://data/items").get_files()).filter(func(f): return f.ends_with(".tres"))
	var missing := all_items.filter(func(f):
		var def: Resource = load("res://data/items/" + f)
		return not in_packs.has(f) and party.is_equippable(def) and (def.gives.is_empty() or party_can_use(def)))  # (F3 brings another class's own item with the class.)
	check("every piece of gear is in the backpacks on arrival, but for the class items nobody here can use, and the packs are full (%d items, missing: %s)" % [all_items.size(), missing], missing.is_empty() and in_packs.size() >= 40)
	var signs := 0
	for n in dungeon.get_children():
		if n.name.begins_with("Sign_"):
			signs += 1
	check("signs are built", signs == DungeonMap.SIGNS.size())
	check("player starts at the hall", player.cell == Vector2i(20, 14))
	# The test room stocks every hero's pack with things to try: each hero gets a near-equal share of data/items, and what they hold is theirs to use.
	var packs: Array = []
	var every_usable := true
	for m in get_first_node_in_group("party").members:
		var held: Array = m.backpack.filter(func(st): return st != null)
		packs.append(held.size())
		for st in held:
			if st.def.type == ItemDef.Type.FOCUS and st.def.magic != m.def.magic:
				every_usable = false
			elif m.class_id() in st.def.cant_use and party_can_use(st.def):  # (A charm is for classes the ready-made four are not.)
				every_usable = false
	_check_quality_station()
	_check_class_items()
	_check_armour_station()
	_check_shared_weapons()
	check("every hero has a stocked pack (%s stacks) of items they can use" % str(packs), packs.min() >= 6 and packs.max() - packs.min() <= 3 and every_usable)
	# DISCARD in the inventory: a full pack is never a trap. The item is dropped on the floor in front, and can be picked up again.
	var inv := get_first_node_in_group("inventory")
	var hand_cursor := get_first_node_in_group("cursor")
	var the_dungeon := get_first_node_in_group("dungeon")
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	while the_dungeon.item_at(front) != null:   # (An empty tile: a drop onto a matching stack would merge into it.)
		the_dungeon.take_item(front)
	var ItemStackS := load("res://scripts/item_stack.gd")
	check("the inventory has a DISCARD button and the window stays on screen", inv.discard_button != null and Rect2(0, 0, 640, 360).encloses(inv.window.get_global_rect()))
	check("DISCARD with an empty hand does nothing", not inv.discard_held())
	var darts: RefCounted = ItemStackS.of(load("res://data/items/darts.tres"), 3)
	hand_cursor.hold(darts)
	check("DISCARD drops the stack on the floor in front", inv.discard_held() and not hand_cursor.is_holding() and the_dungeon.item_at(front) == darts and "drops 3 darts" in inv.status_label.text)
	the_dungeon.take_item(front)
	var key: RefCounted = ItemStackS.of(load("res://data/items/key.tres"), 1)
	hand_cursor.hold(key)
	check("a key (or any item) is dropped at once, never lost", inv.discard_held() and the_dungeon.item_at(front) == key)
	the_dungeon.take_item(front)
	hand_cursor.hold(ItemStackS.of(load("res://data/items/key.tres"), 1))
	var here: Vector2i = player.cell
	player.cell = Vector2i(0, 0)   # A wall in front: nowhere to drop it.
	check("with nowhere to drop it the item stays on the cursor", not inv.discard_held() and hand_cursor.is_holding() and "nowhere" in inv.status_label.text)
	player.cell = here
	hand_cursor.release()
	# Double-clicking an item in the inventory opens its pop-up (DROP, COMBINE), through real input routing: the first click picks the item up, the
	# second puts it back and opens the menu.
	var dm := get_first_node_in_group("party")
	var bread: Resource = load("res://data/items/stale_bread.tres")
	var hero0 = dm.members[0]
	for i in hero0.backpack.size():
		hero0.backpack[i] = null
	hero0.backpack[0] = ItemStackS.of(bread, 3)
	hero0.backpack[2] = ItemStackS.of(bread, 4)
	hero0.backpack[5] = ItemStackS.of(bread, 2)
	inv.show_screen(0)
	await process_frame
	await process_frame
	var cell_a: Control = inv.backpack_slots[0]
	var at: Vector2 = cell_a.get_global_rect().get_center()
	var click_at := func(double: bool):
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		ev.position = at
		ev.global_position = at
		ev.double_click = double
		root.push_input(ev, true)
	click_at.call(false)
	check("one click picks the stack up", hand_cursor.is_holding() and hand_cursor.held.count == 3)
	click_at.call(true)
	await process_frame
	var item_menu := get_first_node_in_group("item_menu")
	check("the second click puts it back and opens the item pop-up", not hand_cursor.is_holding() and hero0.backpack[0] != null and item_menu != null)
	check("the pop-up offers DROP and COMBINE (3 stacks of bread)", item_menu != null and not item_menu.drop_button.disabled and item_menu.combinable == 3 and not item_menu.combine_button.disabled)
	if item_menu != null:
		check("COMBINE merges the pack's bread into full stacks", item_menu.combine() >= 1)
		var total := 0
		var stacks := 0
		for st in hero0.backpack:
			if st != null and st.def == bread:
				total += st.count
				stacks += 1
		check("nine bread now lie in two stacks (5 and 4), none lost", total == 9 and stacks == 2)
		inv.refresh()
		at = inv.backpack_slots[0].get_global_rect().get_center()
		click_at.call(false)
		click_at.call(true)
		await process_frame
		item_menu = get_first_node_in_group("item_menu")
		check("combining again changes nothing (5 and 4 cannot merge)", item_menu != null and item_menu.combine() == 0 and "already" in inv.status_label.text)
		inv.refresh()
		click_at.call(false)
		click_at.call(true)
		await process_frame
		item_menu = get_first_node_in_group("item_menu")
		var front_cell: Vector2i = player.cell + player.DIRS[player.facing]
		while the_dungeon.item_at(front_cell) != null:
			the_dungeon.take_item(front_cell)
		if item_menu != null:
			var dropped_count: int = hero0.backpack[0].count
			check("DROP puts the whole stack on the floor in front", item_menu.drop() and hero0.backpack[0] == null and the_dungeon.item_at(front_cell) != null and the_dungeon.item_at(front_cell).count == dropped_count)
	inv.hide_screen()
	# The campfire station: a camp at (21,21) with four bedrolls, an animated flame and a flickering light the dark rules count.
	var camps := get_nodes_in_group("camp_sites")
	var camp_ok: bool = camps.size() == 1 and camps[0].cell == Vector2i(21, 21) and camps[0].bedrolls.size() == 4 and camps[0].flame != null and camps[0].light != null
	check("the campfire station has a camp with four bedrolls, a flame and a light", camp_ok)
	check("a campfire tile is not walkable but does not block sight", DungeonMap.is_campfire(Vector2i(21, 21)) and not DungeonMap.is_campfire(Vector2i(20, 21)) and not DungeonMap.is_blocked(Vector2i(21, 21)))
	if camp_ok:
		# Walking into the fire: the party stays where it is.
		player.cell = Vector2i(21, 20)
		player.position = DungeonMap.cell_to_world(player.cell)
		player._try_move(Vector2i(0, 1))
		check("the party cannot step into the campfire", player.cell == Vector2i(21, 20))
		# Clicking the fire in front opens its pop-up: make camp and cook (greyed with nothing raw).
		player.facing = 2
		player.world_click()
		await process_frame
		var fire_menu: Node = player.last_campfire_menu
		check("clicking the campfire opens its pop-up", fire_menu != null and is_instance_valid(fire_menu) and fire_menu.is_in_group("campfire_menu"))
		if fire_menu != null and is_instance_valid(fire_menu):
			check("COOK is greyed with nothing raw to cook", fire_menu.cook_button.disabled == (fire_menu.raw_count <= 0))
			check("MAKE CAMP makes camp at the fire", fire_menu.make_camp() and get_first_node_in_group("camp").active)
			get_first_node_in_group("camp").end()
			check("the pop-up closes after a choice", fire_menu.is_queued_for_deletion())
		player.cell = Vector2i(20, 14)
		player.position = DungeonMap.cell_to_world(player.cell)
		var flame: Node = camps[0].flame
		var t0: float = flame.t
		await create_timer(0.3).timeout
		check("its flame is playing and its light is a sprite light", flame.t > t0 and camps[0].light.is_in_group("sprite_lights") and camps[0].light.light_energy > 0.0)
		var ahead: Vector2 = Vector2(camps[0].global_position.x, camps[0].global_position.z)
		var lit := false
		for l in get_nodes_in_group("sprite_lights"):
			lit = lit or (l == camps[0].light and Vector2(l.global_position.x, l.global_position.z).distance_to(ahead) < l.omni_range)
		check("the fire's light reaches the camp (so the dark penalty does not apply beside it)", lit)
		# The bedrolls are plump rounded 3D mats (the PixelLab bed picture wrapped over them), thick, resting on the floor, fixed in place: nothing tips or
		# turns them toward the camera.
		var bed_ok := true
		var before := []
		var thick := 0.0
		for bed in camps[0].bedrolls:
			var is_mesh: bool = bed is MeshInstance3D and bed.mesh is ArrayMesh
			bed_ok = bed_ok and is_mesh
			if not is_mesh:
				continue
			var box: AABB = bed.mesh.get_aabb()
			thick = box.size.y
			var mat: StandardMaterial3D = bed.material_override
			bed_ok = bed_ok and box.size.y > 0.2 and box.size.y < 0.4 and bed.mesh.surface_get_array_len(0) > 4000 and absf(box.position.y) < 0.001 and box.size.x > 1.7 and box.size.z > 0.6 					and absf(bed.position.y) < 0.001 and absf(bed.rotation.x) < 0.0001 and absf(bed.rotation.z) < 0.0001 					and mat != null and mat.albedo_texture != null and mat.albedo_texture.resource_path.ends_with("art/camp/bed.png")
			before.append(bed.global_transform)
		# The cloth detail: the picture is the patchwork sleeping bag (175 x 70 px) and each patch of it swells on its own in the geometry, with a crease along
		# the seams and the strapped roll standing taller than the patches.
		var site = camps[0]
		var tex_w: int = site.bedrolls[0].material_override.albedo_texture.get_width()
		var a_of := func(px: float) -> float: return px / float(tex_w) * 2.0 - 1.0
		var b_row: float = -0.5   # The middle of the top row of patches (pixel row 17 of 70).
		var centre: float = site._bed_height(a_of.call(96.0), b_row)    # The middle of the middle patch.
		var seam: float = site._bed_height(a_of.call(71.0), b_row)      # The seam between it and the first patch.
		var other: float = site._bed_height(a_of.call(50.0), b_row)     # The middle of the first patch.
		var roll: float = site._bed_height(a_of.call(14.0), 0.0)
		check("the bed is the patchwork bag (%d px wide): each patch swells (%.3f) over its seam (%.3f), and the roll stands taller (%.3f)" % [tex_w, centre, seam, roll],
				tex_w == 175 and centre - seam > 0.03 and other - seam > 0.03 and roll > centre)
		get_first_node_in_group("player").restore(Vector2i(21, 17), 2)
		await create_timer(0.3).timeout
		get_first_node_in_group("player").restore(Vector2i(17, 21), 3)
		await create_timer(0.3).timeout
		var still := true
		for k in before.size():
			still = still and camps[0].bedrolls[k].global_transform.is_equal_approx(before[k])
		check("the four bedrolls are thick rounded mats (%.2f tall) standing on the floor, and do not move or turn when the camera does" % thick, bed_ok and still and before.size() == 4)
	check("monsters are in the arena and the held-monster room", get_nodes_in_group("monsters").size() == DungeonMap.MONSTERS.size())

	var press := func(code: Key):
		var e := InputEventKey.new()
		e.pressed = true
		e.keycode = code
		tools._unhandled_input(e)
	press.call(KEY_H)
	check("H shows the help", tools.help.visible)
	check("the help shows the fight state", tools.help_label.text.contains("FIGHT  OFF"))
	press.call(KEY_H)
	check("H hides it again", not tools.help.visible)
	# Camp survival: a bedroll in front of the station, ash where the party rests, the wound key, the free camp key and the status line.
	var wood_pile = dungeon.item_at(Vector2i(21, 19))
	check("the camp survival station has a bedroll in front of it and ash on the camp spot", wood_pile != null and wood_pile.def.makes_camp and wood_pile.count == 3
			and DungeonMap.camp_spot_at(Vector2i(21, 20)) and get_nodes_in_group("camp_spot_marks").size() == 1)
	# The legendary station: the Test Blade (a framework item in data/debug) lies in front of it, fighter only.
	var blade = dungeon.item_at(Vector2i(36, 9))
	var fighter_m = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var cleric_m = party.members.filter(func(m): return m.class_id() == "cleric")[0]
	check("the legendary station has the Test Blade in front of it: legendary, with its text, fighter only", blade != null and blade.def.legendary and blade.def.legend_text().contains("Price:")
			and party.can_equip(fighter_m, blade.def) and not party.can_equip(cleric_m, blade.def))
	var azure = dungeon.item_at(Vector2i(35, 9))
	check("the legendary station also has the Azure Brand on the floor: a real legendary, for the fighter and the thief but not the cleric",
			azure != null and azure.def.resource_path.ends_with("azure_brand.tres") and azure.def.legendary and party.can_equip(fighter_m, azure.def) and not party.can_equip(cleric_m, azure.def))
	var station_sign := ""
	for s_entry in DungeonMap.SIGNS:
		if s_entry.cell == Vector2i(35, 12):
			station_sign = s_entry.text
	check("the legendary station's sign no longer says it is not built", station_sign.contains("AZURE BRAND") and station_sign.contains("TEST BLADE") and not station_sign.contains("NOT BUILT"))
	check("the help shows whether the party may camp", tools.help_label.text.contains("CAMP   "))
	press.call(KEY_COMMA)
	var wounded := true
	for m in party.members:
		wounded = wounded and m.hp < m.def.max_hp and m.mana == 0.0 and m.sick_left > 0.0
	check(", wounds, drains and sickens the party for the camp test", wounded)
	var camp_node: Node = get_first_node_in_group("camp")
	press.call(KEY_PERIOD)
	check(". makes camp without a bedroll when the party may, and the help says it is resting", camp_node != null and camp_node.active and party.camping)
	camp_node.undisturbed = true
	var chatter: Node = get_first_node_in_group("banter")
	chatter.reset_timers()
	var lines_before: int = chatter.said.size()
	camp_node._process(4.5)
	check("and a few seconds in somebody starts a campfire chat", chatter.said.size() == lines_before + 1)
	camp_node._process(31.0)
	var healed := true
	for m in party.members:
		healed = healed and m.hp == m.def.max_hp
	check("and the rest heals everyone and ends", healed and not camp_node.active and not party.camping)
	press.call(KEY_PERIOD)
	press.call(KEY_PERIOD)
	check(". again while resting breaks the rest", camp_node.breaking > 0.0)
	camp_node._process(1.0)
	var woken: Array = get_nodes_in_group("monsters").filter(func(m): return m.intruder)
	check("and something stands by the party", not camp_node.active and woken.size() in [1, 2])
	for intruder in woken:
		intruder.free()
	party.fight._end()
	press.call(KEY_G)
	check("G god mode", party.god_mode)
	var m0 = get_nodes_in_group("monsters")[0]
	var hp0 := 0
	for m in party.members:
		hp0 += m.hp
	for i in 30:
		party.take_hit_from(m0)
	var hp1 := 0
	for m in party.members:
		hp1 += m.hp
	check("god mode: hits land on nobody", hp1 == hp0)
	press.call(KEY_G)
	party.members[0].hp = 1
	party.members[0].mana = 0.0
	press.call(KEY_R)
	check("R refills HP and mana", party.members[0].hp == party.members[0].def.max_hp and party.members[0].mana == float(party.members[0].def.max_mana))
	press.call(KEY_Z)
	check("Z kills all monsters", get_nodes_in_group("monsters").size() == 0)
	check("...and they leave their corpses", get_first_node_in_group("corpses").piles.size() > 3)
	press.call(KEY_F2)
	check("F2 raises a minion", party.minions.size() == 1)
	press.call(KEY_F2)
	press.call(KEY_F2)
	check("...two at the most", party.minions.size() == 2)
	party.dismiss_minions(true)
	press.call(KEY_F4)
	check("F4 with no Barbarian says so", "F3" in str(get_first_node_in_group("hud").last_message))
	press.call(KEY_F3)
	check("F3 lists the twelve classes", is_instance_valid(tools.menu))
	var stood: Dictionary = party.save_state()
	tools.change_class(load("res://data/party/barbarian.tres"))
	var angry = party.members.filter(func(m): return m.class_id() == "barbarian")[0]
	check("...and a Barbarian takes the Fighter's place", party.members.size() == 4 and angry.hp == party.stats(angry).max_hp and angry.name() == "Hrolf")
	press.call(KEY_F4)
	await create_timer(0.2).timeout
	check("F4 fills his rage bar, and it catches", angry.raging_left > 9.0)
	tools.change_class(load("res://data/party/ranger.tres"))
	var archer = party.members.filter(func(m): return m.class_id() == "ranger")[0]
	var stood_at: Array = [player.cell, player.facing]
	player.restore(Vector2i(12, 33), 2)  # T "Tracking".
	press.call(KEY_INSERT)
	party._tick_tracking()
	var prey = DungeonMap.occupied.get(Vector2i(12, 35))
	check("Insert: a skeleton two tiles ahead, which the Ranger smells", prey != null and prey.holds_ground and party.scent.has("ahead") and prey.smelled)
	if prey != null:
		prey.queue_free()
		DungeonMap.occupied.erase(prey.cell)
		await process_frame
	player.restore(stood_at[0], stood_at[1])
	check("Insert: his quiver is full", archer.hands[0].def.ammo != null and archer.hands[1].loaded == 40)
	press.call(KEY_HOME)
	check("Home with no Bard says so", "No Bard" in str(get_first_node_in_group("hud").last_message))
	tools.change_class(load("res://data/party/bard.tres"))
	var singer = party.members.filter(func(m): return m.class_id() == "bard")[0]
	var heard := []
	for i in 4:
		press.call(KEY_HOME)
		heard.append("" if singer.songs.is_empty() else singer.songs[0].spell.song)
	check("Home goes through a Bard's songs to silence", heard == ["marching", "supper", "patience", ""])
	party.load_state(stood)
	press.call(KEY_END)
	check("End with no Spellsword says so", "No Spellsword" in str(get_first_node_in_group("hud").last_message))
	tools.change_class(load("res://data/party/spellsword.tres"))
	var corwin = party.members.filter(func(m): return m.class_id() == "spellsword")[0]
	var blades := []
	for i in 4:
		press.call(KEY_END)
		blades.append("" if corwin.enchants.is_empty() else corwin.enchants[0].spell.enchantment)
	check("End goes through a Spellsword's enchantments to a bare blade %s" % [blades], blades == ["fire", "frost", "shock", ""])
	party.load_state(stood)
	press.call(KEY_DELETE)
	tools._judgement_or_vow()
	check("F1 with no Paladin says so", "No Paladin" in str(get_first_node_in_group("hud").last_message))
	tools.change_class(load("res://data/party/paladin.tres"))
	var aldric = party.members.filter(func(m): return m.class_id() == "paladin")[0]
	tools._judgement_or_vow()
	var was_ready: bool = aldric.judge != null
	tools._judgement_or_vow()
	var broke: bool = aldric.vow_broken
	tools._judgement_or_vow()
	check("F1 readies a Paladin's Judgement, then breaks and mends his Vow", was_ready and broke and not aldric.vow_broken)
	tools._next_shape()
	check("Delete with no Druid says so", "No Druid" in str(get_first_node_in_group("hud").last_message))
	tools.change_class(load("res://data/party/druid.tres"))
	var morwen = party.members.filter(func(m): return m.class_id() == "druid")[0]
	var forms := []
	for i in 4:
		press.call(KEY_DELETE)
		forms.append("" if morwen.shape == null else morwen.shape.shape)
	check("Delete goes through a Druid's shapes %s" % [forms], forms == ["bear", "wolf", "", "bear"])
	party.load_state(stood)
	tools.change_class(load("res://data/party/monk.tres"))
	var tam = party.members.filter(func(m): return m.class_id() == "monk")[0]
	check("F3 to a Monk leaves him 8 things to carry", tam.backpack.size() == 8)
	press.call(KEY_PAGEDOWN)
	check("Page Down: every dodge is sure, and there is something to dodge", party.sure_dodge and party.dodge_chance(tam) == 1.0 and DungeonMap.occupied.get(player.cell + player.DIRS[player.facing]) != null)
	press.call(KEY_PAGEDOWN)
	check("...and again: by chance", not party.sure_dodge and is_equal_approx(party.dodge_chance(tam), 0.15))
	get_first_node_in_group("dungeon").clear_monsters()
	party.load_state(stood)
	tools.change_class(load("res://data/party/necromancer.tres"))
	var raiser = party.members.filter(func(m): return m.class_id() == "necromancer")[0]
	raiser.mana = 0.0
	press.call(KEY_PAGEUP)
	var grave: Vector2i = player.cell + player.DIRS[player.facing]
	var corpses: Node = get_first_node_in_group("dungeon").corpses
	check("Page Up lays a corpse in front and fills his mana", corpses.corpse_at(grave) != null and raiser.mana == float(party.stats(raiser).max_mana))
	check("...which he raises", party.cast(raiser.slot, party.ABILITY_HAND, load("res://data/spells/raise_dead.tres")) and party.minions.size() == 1)
	party.dismiss_minions(true)
	corpses.clear()
	party.load_state(stood)
	tools._spawn("res://data/monsters/slime.tres")
	check("V spawns a monster in front", get_nodes_in_group("monsters").size() == 1)
	tools._open_spawn_list()
	var popups: Node = get_first_node_in_group("popups")
	check("the spawn list opens on the pop-up layer", popups.open_count == 1 and is_instance_valid(tools.menu) and tools.menu.get_parent() == popups)
	var labels := []
	for b in tools.menu.find_children("*", "Button", true, false):
		labels.append(b.text)
	check("the spawn list shows each monster's tier (%s)" % ", ".join(labels), labels.has("SKELETON  T1") and labels.has("SKELETON GUARD  T2"))
	press.call(KEY_ESCAPE)
	await process_frame
	await process_frame
	check("Escape closes it", popups.open_count == 0)
	tools._open_teleport_list()
	check("the teleport list opens", popups.open_count == 1)
	tools._close_menu()
	await process_frame
	await process_frame
	var st: Dictionary = DungeonMap.STATIONS[5]
	tools._teleport(st)
	check("T teleports to a station", player.cell == st.cell and player.facing == st.facing)
	press.call(KEY_B)
	check("B switches banter off", not get_first_node_in_group("banter").enabled)
	tools._refresh_help()
	check("the help shows banter off", tools.help_label.text.contains("BANTER        OFF"))
	press.call(KEY_B)
	get_first_node_in_group("banter").set_quiet("test room check")
	tools._refresh_help()
	check("the help shows banter quiet and why", tools.help_label.text.contains("QUIET (test room check)"))
	get_first_node_in_group("banter").set_quiet("test room check", false)
	var hit_overlay: Node = get_first_node_in_group("hit_overlay")
	var before_fx: int = hit_overlay.playing.size() if hit_overlay else 0
	press.call(KEY_MINUS)
	check("- plays a monster's hit effect", hit_overlay != null and hit_overlay.playing.size() == before_fx + 1)
	press.call(KEY_J)
	check("J switches screen shake off", not load("res://data/combat_feel.tres").screen_shake_enabled)
	press.call(KEY_J)
	var fog_before: bool = Settings.fog
	press.call(KEY_N)
	check("N toggles fog without touching the saved setting", tools.fog_on != fog_before and Settings.fog == fog_before)
	await _check_pacing(tools, press, player)
	await _check_single_dart()
	await _check_pen(tools, player)
	await _check_drains(tools, player)
	await _check_troll_shout(player)
	await _check_horror_grab(player)
	await _check_gauntlet(player)
	await _check_limbs(player)
	await _check_double_tap(player)
	await _check_trap_shut(player)
	await _check_blood(player)
	await _check_braziers(tools, player)
	await _check_runes(tools, player)
	await _check_skull_arch(player)
	await _check_gambling_skulls(player)
	await _check_remains(tools, player, press)
	await _check_altars(tools, player)
	await _check_plate(player)
	await _check_polymorph(player)
	await _check_swarm(player, tools, press)
	_check_fake_level_up(tools, press)
	_check_perk_jump(tools, press)
	press.call(KEY_X)
	press.call(KEY_U)
	# The ambush: walk onto the trigger.
	for n in get_nodes_in_group("monsters"):
		n.free()
	var banter: Node = get_first_node_in_group("banter")
	banter.reset_timers()
	banter.said.clear()
	player.restore(Vector2i(3, 16), 2)
	player._try_move(Vector2i(0, 1))  # Within 6 tiles of the trigger: the warning.
	await create_timer(0.3).timeout
	check("the ambush gives its warning on the way in", banter.said == ["Brother Felix: I smell evil."])
	player.restore(Vector2i(3, 21), 2)
	player._try_move(Vector2i(0, 1))
	var field: Node = get_first_node_in_group("ambushes")
	check("the ambush tile starts the build-up", field.pending() and get_nodes_in_group("monsters").is_empty())
	await create_timer(2.05).timeout
	check("then the cracked wall breaks and its monsters are out", get_nodes_in_group("monsters").size() == 2 and not DungeonMap.is_wall(Vector2i(2, 22)))
	check("...and the party faces it", player.facing == 1)
	check("the ambush keeps banter quiet", banter.is_quiet() and field.quiet)
	check("...but the battle cry gets through", banter.said.size() >= 2 and banter.said[1] == "Brother Felix: I did say!")
	await create_timer(1.0).timeout
	check("...and its answer", banter.said.has("Brannoc: Shut up, cleric!") and not banter.said.has("Brannoc: Shut up."))
	for n in get_nodes_in_group("monsters"):
		n.free()  # The fight is over once it has been quiet for a moment: banter may speak, and the Cleric remarks on the Fighter.
	var said_before: int = banter.said.size()
	var waited := 0.0
	while field.quiet and waited < 8.0:
		await create_timer(0.25).timeout
		waited += 0.25
	check("when the ambush's fight is over banter is let speak again", not field.quiet and not banter.is_quiet())
	check("...with the Cleric's grudging remark", banter.said.size() > said_before and (str(banter.said[-1]).contains("not so bad with a sword") or str(banter.said[-1]).contains("adequate")))
	check("beaten, it waits while the party is near, then is armed again", DungeonMap.ambush_state(DungeonMap.AMBUSHES[0]) == "done")
	player.restore(Vector2i(20, 14), 3)
	await create_timer(0.1).timeout
	check("...once the party has left", DungeonMap.ambush_state(DungeonMap.AMBUSHES[0]) == "armed")
	press.call(KEY_F11)
	check("F11 takes the party to the nearest ambush and springs it", field.pending() and player.cell == Vector2i(3, 22))
	await create_timer(2.1).timeout
	check("...the same again, the wall already open", field.living("test_corridor").size() == 2)
	for n in get_nodes_in_group("monsters"):
		n.free()
	field.look()
	party.fight.in_fight = false
	field.look()
	player.restore(Vector2i(20, 14), 3)
	await create_timer(0.2).timeout
	for m in party.members:  # (Empty the stocked packs: the checks below count the stones and arrows in them.)
		for i in m.backpack.size():
			m.backpack[i] = null
	# The slingshot: fires a stone from the backpack at the first monster in line, spends it, needs ammo.
	for n in get_nodes_in_group("monsters"):
		n.free()
	player.restore(Vector2i(20, 14), 3)
	var sling: Resource = load("res://data/items/slingshot.tres")
	var stone: Resource = load("res://data/items/stone.tres")
	var hero = party.members[0]
	hero.hands[0] = preload("res://scripts/item_stack.gd").of(sling, 1)
	hero.backpack[0] = preload("res://scripts/item_stack.gd").of(stone, 3)
	hero.cooldown_left = 0.0
	check("a slingshot is fired, not swung", party.action_for(0, 0) == party.Act.FIRE)
	var target = get_first_node_in_group("dungeon").spawn_monster(load("res://data/monsters/skeleton.tres"), Vector2i(22, 14))
	var hp_before: int = target.hp
	party.act(0, 0)
	check("a shot spends one stone", hero.backpack[0].count == 2)
	check("a shot starts the cooldown", hero.cooldown_left > 0.0)
	hero.backpack[0].count = 40  # Enough that misses cannot decide the test.
	for i in 40:
		hero.cooldown_left = 0.0
		if not is_instance_valid(target) or target.dying or target.hp < hp_before:
			break
		party.act(0, 0)
	check("shots hurt the monster ahead", not is_instance_valid(target) or target.hp < hp_before or target.dying)
	hero.backpack[0].count = 1
	hero.cooldown_left = 0.0
	party.act(0, 0)
	check("the stones run out", hero.backpack[0] == null)
	hero.cooldown_left = 0.0
	party.act(0, 0)
	check("no stones, no shot, no cooldown", hero.cooldown_left == 0.0)
	# The bow shoots arrows, not stones: stones in the pack are no use to it.
	hero.hands[0] = preload("res://scripts/item_stack.gd").of(load("res://data/items/bow.tres"), 1)
	hero.backpack[0] = preload("res://scripts/item_stack.gd").of(stone, 2)
	hero.cooldown_left = 0.0
	party.act(0, 0)
	check("a bow does not shoot stones", hero.backpack[0].count == 2 and hero.cooldown_left == 0.0)
	hero.backpack[0] = preload("res://scripts/item_stack.gd").of(load("res://data/items/arrow.tres"), 2)
	party.act(0, 0)
	check("a bow shoots an arrow", hero.backpack[0].count == 1 and hero.cooldown_left > 0.0)
	hero.hands[0] = null
	hero.backpack[0] = null
	var shadows_before: bool = Settings.spell_shadows
	press.call(KEY_P)
	check("P toggles every shadow light", Settings.spell_shadows != shadows_before and get_nodes_in_group("shadow_lights").size() > 0 and get_nodes_in_group("shadow_lights").all(func(l): return l.shadow_enabled == Settings.spell_shadows))
	var dungeon_node := get_first_node_in_group("dungeon")
	var floor_before: Resource = dungeon_node._floor_mesh.material.albedo_texture
	press.call(KEY_QUOTELEFT)
	var estate_floor: Resource = dungeon_node._floor_mesh.material.albedo_texture
	check("backtick puts the estate look on: floor, ceiling and walls take the estate pictures", DungeonMap.theme == "estate" and estate_floor != floor_before and estate_floor.resource_path.ends_with("estate_floor.png") and dungeon_node._ceiling_mesh.material.albedo_texture.resource_path.ends_with("estate_ceiling.png") and dungeon_node._theme_swaps.filter(func(e): return e.mat.albedo_texture == e.estate).size() == dungeon_node._theme_swaps.size())
	press.call(KEY_QUOTELEFT)
	check("a second press puts the slime look on: slimy floor, ceiling and walls", DungeonMap.theme == "slime" and dungeon_node._floor_mesh.material.albedo_texture.resource_path.ends_with("slime_floor.png") and dungeon_node._ceiling_mesh.material.albedo_texture.resource_path.ends_with("slime_ceiling.png") and dungeon_node._theme_swaps.all(func(e): return e.mat.albedo_texture == e.slime and not e.mat.normal_enabled))
	press.call(KEY_QUOTELEFT)
	check("and a third press brings the classic dungeon back, normal maps included", DungeonMap.theme == "" and dungeon_node._floor_mesh.material.albedo_texture == floor_before and dungeon_node._theme_swaps.all(func(e): return e.mat.albedo_texture == e.classic and e.mat.normal_enabled == e.normal))
	press.call(KEY_P)
	check("a test-room save is refused", preload("res://scripts/save_game.gd").save(self) != "")


## ' opens the fake level-up list: each class through the same level-up screen, faked up to level 3, changing nothing.
## K: a hero to their next perk level, which waits for a camp; there the real screen offers the pick of two, and the pick's line shows.
func _check_perk_jump(tools: Node, press: Callable) -> void:
	var party: Node = get_first_node_in_group("party")
	var camp: Node = get_first_node_in_group("camp")
	var f = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var keep := {"xp": party.xp, "level": f.level, "points": f.points, "choices": f.perk_choices.duplicate(), "base": f.base.to_data()}
	press.call(KEY_K)
	check("K opens the next-perk list", tools.has_method("_open_perk_jump_list") and get_first_node_in_group("popups") != null)
	tools._close_menu()
	party._set_level(f, 3)
	tools.jump_to_perk(f)
	check("K: the fighter waits at level 4 with level 5 to take at a camp", f.level == 4 and party.level_up_ready(f) and tools.next_perk_level(f) == 5)
	if camp == null:
		check("K: a camp node to take it at", false)
		return
	camp.begin()
	camp.click_hero(f.slot)
	var screen: Control = camp.screen
	check("K then camp: the level-up screen offers the pick of two (%s)" % ", ".join(screen.data.get("perks", []).map(func(p): return p.name)),
			screen.visible and screen.data.perks.size() == 2 and screen.perk_boxes.size() == 2)
	screen.finish()
	screen.choose("cleave")
	check("K then camp: picking Cleave shows his line (%s)" % screen.line_label.text, screen.line_label.text == f.name() + ": One swing. Two problems.")
	screen.press_next()
	check("K then camp: the pick is his", f.perk_choices.get(5) == "cleave" and party.perk_value(f, "cleave") > 0.0)
	camp.end(false)
	party.xp = keep.xp
	party._set_level(f, keep.level)
	f.base.from_data(keep.base)
	f.points = keep.points
	f.perk_choices = keep.choices


func _check_fake_level_up(tools: Node, press: Callable) -> void:
	var party: Node = get_first_node_in_group("party")
	var levels: Array = party.members.map(func(m): return m.level)
	var hp: Array = party.members.map(func(m): return m.base.max_hp)
	press.call(KEY_APOSTROPHE)
	var popups := get_first_node_in_group("popups")
	check("' opens the fake level-up list", tools.has_method("_open_fake_level_list") and popups != null)
	tools._close_menu()
	var seen := []
	tools._fake_level_up(party.members.duplicate())
	var screen: Control = tools.fake_screen
	for i in party.members.size():
		var m = party.members[i]
		check("fake level-up: %s on the screen" % m.name(), screen != null and screen.visible and screen.name_label.text == m.name()
				and screen.data.to == (3 if levels[i] < 3 else levels[i] + 1))
		screen.finish()
		if levels[i] < 3:
			check("fake level-up: %s's perk shows (%s)" % [m.name(), screen.data.perks[0].name if not screen.data.perks.is_empty() else "none"],
					screen.perk_boxes.size() == 1 and screen.perk_box.visible and screen.data.perks[0].icon != null)
		check("fake level-up: %s says something (%s)" % [m.name(), screen.line_label.text], screen.line_label.text.begins_with(m.name() + ": "))
		seen.append(screen.data.class)
		screen.press_next()
	check("fake level-up: every class went through the one template (%s)" % ", ".join(seen), seen.size() == 4 and not screen.visible)
	check("fake level-up: nobody really levelled", party.members.map(func(m): return m.level) == levels and party.members.map(func(m): return m.base.max_hp) == hp)


## Class abilities (C.2) with the stand-in the room gives the Fighter: the round mark beside the name, the list, a cast with nothing
## in hand, the uses per rest, the recast wait, the slowed status and the flinch.
func _check_abilities(target: Node) -> void:
	var party: Node = get_first_node_in_group("party")
	var hud: Node = root.find_child("PartyHud", true, false)
	var f = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var other = party.members.filter(func(m): return m.class_id() == "cleric")[0]
	var spell: Resource = load("res://data/debug/test_ability.tres")
	f.cooldown_left = 0.0
	target.max_hp_override = 500
	target.hp = 500
	target.attack_cooldown = 50.0
	await process_frame
	await process_frame
	var button: Control = hud.panels[f.slot].ability_button
	check("abilities: the mark shows for the Fighter, in the scroll's place", button.is_visible_in_tree() and not hud.panels[f.slot].scroll_button.visible)
	check("abilities: a hero without any keeps the scroll", not hud.panels[other.slot].ability_button.visible and hud.panels[other.slot].scroll_button.visible)
	check("abilities: the panel is no taller", hud.panels[f.slot].root.size == hud.panels[other.slot].root.size and hud.panels[f.slot].portrait.global_position.y == hud.panels[other.slot].portrait.global_position.y)
	var click := func(at: Vector2):
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = at
			e.global_position = at
			root.push_input(e, true)
	click.call(button.get_global_rect().get_center())
	await process_frame
	await process_frame
	check("abilities: a click opens the list", hud.menu != null and hud.menu_owner.hand == party.ABILITY_HAND)
	if hud.menu == null:
		return
	check("abilities: it lists the class's own, with the uses left", hud.menu.rows.size() == 1 and hud.menu.rows[0].cost.text == "x3" and hud.menu.get_global_rect().encloses(hud.menu.rows[0].cost.get_global_rect()))
	click.call(hud.menu.rows[0].button.get_global_rect().get_center())
	await process_frame
	check("abilities: choosing it casts it with nothing in hand", target.has_status("slowed") and f.cooldown_left > 0.0 and hud.menu == null)
	check("abilities: slowed takes steps and blows at half speed", target._status_scale("move_time_scale") == 2.0 and target._status_scale("attack_time_scale") == 2.0)
	check("abilities: one use is spent, and it waits to recharge", party.uses_left(f, spell) == 2 and party.spell_wait_left(f.slot, spell) > 0.0)
	for i in 2:
		f.cooldown_left = 0.0
		f.spell_wait.clear()
		party.cast(f.slot, party.ABILITY_HAND, spell)
	f.cooldown_left = 0.0
	f.spell_wait.clear()
	check("abilities: a fourth is refused until a rest", party.uses_left(f, spell) == 0 and not party.cast(f.slot, party.ABILITY_HAND, spell) and f.cooldown_left == 0.0)
	party._on_camp_perks()
	check("abilities: a camp brings them back", party.uses_left(f, spell) == 3)
	check("abilities: another hero cannot cast it", not party.cast(other.slot, party.ABILITY_HAND, spell))
	target.remove_status("slowed", false)
	# The flinch rule: any tier 1 or 2 monster, never a tougher one or a boss.
	var was: Resource = target.def
	target._swinging = true
	target.attack_cooldown = 0.1
	check("flinch: a skeleton loses its swing, though it does not fear fire", not was.fears_fire and not target.recoil(target.cell) and target.flinch(target.cell) and not target._swinging and target.attack_cooldown > 0.5)
	target.def = load("res://data/monsters/troll.tres")
	check("flinch: a troll stands its ground", not target.flinch(target.cell))
	target.def = was


## Can anyone in the party hold or wear it?
func party_can_use(def: Resource) -> bool:
	return get_first_node_in_group("party").members.any(func(m): return not m.class_id() in def.cant_use)


## The shared weapons in their row.
func _check_shared_weapons() -> void:
	var dungeon = get_first_node_in_group("dungeon")
	var names := range(24, 31).map(func(x): return dungeon.item_at(Vector2i(x, 7)).def.display_name if dungeon.item_at(Vector2i(x, 7)) != null else "")
	check("shared weapons: seven in a row and the bolts beside them", names == ["Spear", "Greatsword", "Great Axe", "Rapier", "Throwing Axe", "Crossbow", "Quarterstaff"]
			and dungeon.item_at(Vector2i(29, 8)).count == 20 and DungeonMap.STATIONS.any(func(s): return s.name == "Shared weapons"))


## The armour station: the four pieces in a row, light to heavy.
func _check_armour_station() -> void:
	var dungeon = get_first_node_in_group("dungeon")
	var row := range(30, 34).map(func(x): return dungeon.item_at(Vector2i(x, 8)))
	check("armour: studded leather, chainmail, plate and warded robes at the station", row.all(func(s): return s != null and s.def.type == 1)
			and row.map(func(s): return s.def.defence_bonus) == [4, 5, 6, 2] and DungeonMap.STATIONS.any(func(s): return s.name == "Armour"))
	check("armour: a cap, a helm and a hood behind it", [31, 32, 33].all(func(x): return dungeon.item_at(Vector2i(x, 7)) != null and dungeon.item_at(Vector2i(x, 7)).def.type == 14))
	var pile: Array = dungeon.items[Vector2i(31, 10)].pile
	check("worn gear: one thing for every other place on the body, in a pile at its station", ["legs", "boots", "gloves", "cloak", "neck", "ring"].all(func(p): return pile.any(func(s): return ItemDef.body_place(s.def.type) == p) and dungeon.items[Vector2i(32, 10)].pile.any(func(s): return ItemDef.body_place(s.def.type) == p))
			and DungeonMap.STATIONS.any(func(s): return s.name == "Worn gear"))


## The class items: a station on the item table, and F3's class finds its own in the pack.
func _check_class_items() -> void:
	var dungeon = get_first_node_in_group("dungeon")
	var laid := range(29, 34).map(func(x): return dungeon.item_at(Vector2i(x, 3)))
	laid.append_array(range(26, 34).map(func(x): return dungeon.item_at(Vector2i(x, 5))))
	check("class items: all thirteen lie at the station, with a sign and a T entry", laid.all(func(s): return s != null and s.def.does != "")
			and DungeonMap.STATIONS.any(func(s): return s.name == "Class items") and DungeonMap.SIGNS.any(func(s): return s.text.begins_with("CLASS ITEMS")))
	var party = get_first_node_in_group("party")
	var tools = root.find_children("*", "", true, false).filter(func(n): return n.get_script() != null and str(n.get_script().resource_path).ends_with("test_room_tools.gd"))[0]
	var before: Dictionary = party.save_state()
	tools.change_class(load("res://data/party/bard.tres"))
	var m = party.members.filter(func(o): return o.class_id() == "bard")[0]
	var lute: Resource = load("res://data/items/magic_lute.tres")
	check("class items: F3's Bard holds his lute and has the magic one in the pack", m.hands[1] != null and m.hands[1].def == load("res://data/items/lute.tres")
			and m.backpack.any(func(s): return s != null and s.def == lute))
	var f = party.members.filter(func(o): return o.class_id() == "fighter")[0]
	for i in f.backpack.size():
		f.backpack[i] = load("res://scripts/item_stack.gd").of(load("res://data/items/mace.tres"), 1)
	tools.change_class(load("res://data/party/barbarian.tres"))
	check("class items: ...and it finds room in a full pack", f.backpack[-1].def == load("res://data/items/bearskin.tres"))
	party.load_state(before)


## The weapon quality station: one of each quality, enchantment and curse on the floor by the legendaries, as quality items (scripts/quality.gd).
func _check_quality_station() -> void:
	var Q: GDScript = load("res://scripts/quality.gd")
	var dungeon = get_first_node_in_group("dungeon")
	var seen := {}
	for y in range(3, 7):
		for x in range(35, 39):
			var stack = dungeon.item_at(Vector2i(x, y))
			if stack == null:
				continue
			for word in [stack.def.quality, stack.def.effect, stack.def.curse]:
				seen[word] = true
	var wanted: Array = Q.QUALITIES + Q.WEAPON_EFFECTS + Q.CURSES + ["thrifty"]
	check("weapon quality: the station has one of each %s" % [wanted.filter(func(w): return not seen.has(w))], wanted.all(func(w): return seen.has(w)))
	check("weapon quality: T goes there, and a sign says what it is", DungeonMap.STATIONS.any(func(s): return s.name == "Weapon quality") and DungeonMap.SIGNS.any(func(s): return s.text.begins_with("WEAPON QUALITY")))
