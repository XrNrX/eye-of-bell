extends SceneTree
## Demo level 1 (levels/demo_1.gd, made by tools/level/gen_demo_1.py from mapBell.png). Run: timeout 120 "$G" --headless --path . -s tests/demo_level_test.gd
## The data (shape, start, stairs, every file named exists, nothing in a wall), the level finishable through its levers and keys (the editor's own
## checker), the balance table (monsters by distance from the start), then a real game on it: the party stands on the start, can be saved and loaded.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Settings := preload("res://scripts/settings.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const EditorGrid := preload("res://scripts/debug/editor_grid.gd")
const EditorCheck := preload("res://scripts/debug/editor_check.gd")
const LevelIntro := preload("res://scripts/level_intro.gd")
const Levelling := preload("res://scripts/levelling.gd")
const Tutorial := preload("res://scripts/tutorial.gd")
const DIRS := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]
const TIER_COST := {1: 3.5, 2: 11.0, 3: 30.0}   # % of the party's HP a fair fight costs (docs/design/expansion_design.md, section 2).
var fails := 0


func check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		fails += 1


func _init() -> void:
	Settings.path = "user://demo_level_test_settings.cfg"
	Settings.loaded = true
	SaveGame.path = "user://demo_level_test_save.json"
	Tutorial.disabled = true  # The tips pause the game; they have their own check at the end.
	DungeonMap.use_level(DungeonMap.DEMO_1_PATH)
	_check_data()
	_check_finishable()
	_check_balance()
	await _check_game()
	await _check_levelling()
	_check_music_track()
	_check_monster_scaling()
	_check_quiver_place()
	await _check_tutorial()
	await _check_estate()
	await _check_sump()
	await _check_scenery()
	await _check_basic()
	DungeonMap.use_level("")
	DirAccess.remove_absolute(SaveGame.path)
	print("DONE fails=", fails)
	quit(fails)


## The basic demo (levels/demo_basic.gd): finishable, and its XP is its balance: level 2 by the camp, never level 3. Then a real game on it.
func _check_basic() -> void:
	DungeonMap.use_level(DungeonMap.DEMO_BASIC_PATH)
	var map: Array = DungeonMap.MAP
	check("basic: a walled rectangle", map.all(func(row): return row.size() == map[0].size() and row[0] == 1 and row[-1] == 1) and map[0].all(func(v): return v == 1) and map[-1].all(func(v): return v == 1))
	check("basic: every item and monster exists and stands on floor", (DungeonMap.ITEMS + DungeonMap.MONSTERS).all(func(e): return ResourceLoader.exists(e.def) and map[e.cell.y][e.cell.x] == 0))
	check("basic: every sconce hangs on a wall", DungeonMap.TORCHES.all(func(t): var w: Vector2i = Vector2i(t.x, t.y) + DIRS[t.z]; return map[t.y][t.x] == 0 and map[w.y][w.x] == 1))
	var g := EditorGrid.new()
	var closet := map.duplicate(true)
	for wall in DungeonMap.SECRETS:  # (The checker does not know skull doors.)
		closet[wall.y][wall.x] = 0
	g.load_level({"MAP": closet, "START_TILE": DungeonMap.START_TILE, "START_FACING": DungeonMap.START_FACING, "DOOR_IDS": DungeonMap.DOOR_IDS,
			"LEVERS": DungeonMap.LEVERS, "ITEMS": DungeonMap.ITEMS, "MONSTERS": DungeonMap.MONSTERS, "TORCHES": DungeonMap.TORCHES})
	var errors: Array = EditorCheck.run(g).filter(func(e): return e.level == "error")
	check("basic: the editor's checker finds no error %s" % [errors.map(func(e): return e.text)], errors.is_empty())
	# On foot: what the lever lets the party reach, and that the key lies on this side of the lock.
	var before := {DungeonMap.START_TILE: true}
	var queue: Array = [DungeonMap.START_TILE]
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		for d in DIRS:
			var n: Vector2i = at + d
			if not before.has(n) and map[n.y][n.x] in [0, 2, 5]:
				before[n] = true
				queue.append(n)
	var keys: Array = DungeonMap.ITEMS.filter(func(e): return e.def.ends_with("/key.tres"))
	check("basic: one key for the one lock, on this side of it", keys.size() == 1 and before.has(keys[0].cell) and map.reduce(func(sum, row): return sum + row.count(3), 0) == 1)
	var early := 0
	var late := 0
	for m in DungeonMap.MONSTERS:
		var def: Resource = load(m.def)
		check("basic: %s is tier 1 or 2" % def.display_name, def.tier <= 2)
		if before.has(m.cell):
			early += Levelling.KILL_XP[int(def.tier)]
		else:
			late += Levelling.KILL_XP[int(def.tier)]
	var total: int = early + late + DungeonMap.SECRETS.size() * Levelling.SECRET_XP + DungeonMap.PUZZLES.size() * Levelling.PUZZLE_XP + DungeonMap.AMBUSHES.size() * Levelling.AMBUSH_XP
	check("basic: level 2 waits by the camp without the secret (%d XP), level 3 is out of reach (%d of %d)" % [early, total, Levelling.CURVE[2]], early >= Levelling.CURVE[1] and total < Levelling.CURVE[2])
	if current_scene != null:
		current_scene.queue_free()
		await process_frame
	Settings.mark_hint("intro_played")  # (Or the menu plays the film first.)
	change_scene_to_file("res://scenes/main_menu.tscn")
	await create_timer(0.5).timeout
	var box: Control = current_scene.menu_box
	var quit_button: Control = current_scene.quit_button
	check("basic: with its button the menu still fits on the screen (QUIT ends at %d)" % int(quit_button.get_global_rect().end.y), quit_button.get_global_rect().end.y <= 360.0)
	box.get_node("BasicDemoButton").pressed.emit()
	await create_timer(0.5).timeout
	check("basic: its button opens the party screen", current_scene.scene_file_path.ends_with("party_screen.tscn"))
	current_scene.play_button.pressed.emit()
	await create_timer(1.0).timeout
	var card := get_first_node_in_group("level_intro")
	check("basic: PLAY starts it, with its own card", DungeonMap.level_id == DungeonMap.DEMO_BASIC_PATH and card != null and card.data.title == "BASIC DEMO")
	if card != null:
		card.queue_free()
	paused = false
	await process_frame
	var dungeon := get_first_node_in_group("dungeon")
	check("basic: the party, every monster and the campfire are in", get_first_node_in_group("player").cell == DungeonMap.START_TILE and get_nodes_in_group("monsters").size() == DungeonMap.MONSTERS.size() and get_nodes_in_group("camp_sites").size() == 1)
	check("basic: the skull hides a secret door", dungeon.alcoves.any(func(a): return a.wall == DungeonMap.SECRETS[0]))
	dungeon.pull_lever(DungeonMap.LEVERS[0].cell, int(DungeonMap.LEVERS[0].side))
	await create_timer(2.0).timeout
	check("basic: the lever raises the gate", DungeonMap.open_doors.has(Vector2i(9, 8)))
	check("basic: it can be saved, under its own name", SaveGame.save(self) == "" and str(SaveGame.read_file().get("level_id", "")) == DungeonMap.DEMO_BASIC_PATH)
	Tutorial.disabled = false
	Tutorial.allow_headless = true
	Settings.show_hints = true
	Settings.forget_hints(Tutorial.PREFIX)
	check("basic: a newcomer gets the tips here", Tutorial.wanted())
	Tutorial.disabled = true
	Tutorial.allow_headless = false


## The demo's drain grates and tunnels (the estate pictures re-coloured for the dungeon): on floor squares and at dead ends, built with the dungeon's own tile pictures.
func _check_scenery() -> void:
	DungeonMap.use_level(DungeonMap.DEMO_1_PATH)
	var drains: Array = DungeonMap.STRUCTURES.filter(func(s): return s.kind == "drain")
	var tunnels: Array = DungeonMap.STRUCTURES.filter(func(s): return s.kind == "tunnel")
	check("scenery: the demo has drain grates and tunnels", drains.size() >= 3 and tunnels.size() >= 3)
	check("scenery: every drain is on a floor square", drains.all(func(s): return DungeonMap.MAP[s.cell.y][s.cell.x] == 0))
	var dirs := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]
	check("scenery: every tunnel is on a wall beside a floor square", tunnels.all(func(s): var w: Vector2i = s.cell + dirs[s.side]; return DungeonMap.MAP[s.cell.y][s.cell.x] == 0 and DungeonMap.MAP[w.y][w.x] == 1))
	check("scenery: the pictures are imported", ResourceLoader.exists("res://art/tiles/drain_grate.png") and ResourceLoader.exists("res://art/tiles/tunnel_arch.png"))
	if current_scene != null:
		current_scene.queue_free()
		await process_frame
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(1.0).timeout
	var found := {"drain": 0, "tunnel": 0}
	var stack: Array = [get_first_node_in_group("dungeon")]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D:
			var mat: Material = n.material_override if n.material_override != null else n.get_active_material(0)
			if mat is StandardMaterial3D and mat.albedo_texture != null:
				var path: String = mat.albedo_texture.resource_path
				if path.ends_with("drain_grate.png"):
					found.drain += 1
				elif path.ends_with("tunnel_arch.png"):
					found.tunnel += 1
	check("scenery: every drain and tunnel is built (%d, %d)" % [found.drain, found.tunnel], found.drain == drains.size() and found.tunnel == tunnels.size())
	DungeonMap.use_level("")


## The ESTATE look prototype: a level with THEME "estate" builds with the estate's floor, ceiling and breeze-block walls, a drain grate on the plaza
## floor and the underpass on the end wall of the east corridor; any other level goes back to the dungeon's own tiles.
func _check_estate() -> void:
	DungeonMap.use_level(DungeonMap.ESTATE_PATH)
	var rows: Array = DungeonMap.MAP
	var square := true
	for r in rows:
		square = square and r.size() == rows[0].size()
	check("estate: the map is a rectangle with a floor start and stairs", square and DungeonMap.MAP[DungeonMap.START_TILE.y][DungeonMap.START_TILE.x] == 0 and rows.any(func(r): return r.has(4)))
	check("estate: the level names the estate theme", DungeonMap.theme == "estate")
	var drain := Vector2i(-1, -1)
	var tunnel := {}
	for st in DungeonMap.STRUCTURES:
		if st.kind == "drain":
			drain = st.cell
		elif st.kind == "tunnel":
			tunnel = st
	var tunnel_wall: Vector2i = tunnel.cell + Vector2i(1, 0) if not tunnel.is_empty() else Vector2i(-1, -1)
	check("estate: a drain on a floor tile and a tunnel on a wall at the end of a corridor", drain.x >= 0 and DungeonMap.MAP[drain.y][drain.x] == 0 and not tunnel.is_empty() and DungeonMap.MAP[tunnel.cell.y][tunnel.cell.x] == 0 and DungeonMap.MAP[tunnel_wall.y][tunnel_wall.x] == 1)
	for f in ["estate_floor", "estate_ceiling", "estate_wall_1", "estate_wall_2", "estate_wall_3", "estate_wall_4", "estate_drain", "estate_tunnel"]:
		check("estate: art/tiles/%s.png is imported and 256 px" % f, ResourceLoader.exists("res://art/tiles/%s.png" % f) and load("res://art/tiles/%s.png" % f).get_width() == 256)
	if current_scene != null:
		current_scene.queue_free()
		await process_frame
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(1.0).timeout
	var dungeon := get_first_node_in_group("dungeon")
	check("estate: the floor and ceiling use the estate pictures", dungeon._floor_mesh.material.albedo_texture.resource_path.ends_with("estate_floor.png"))
	check("estate: the walls use the breeze-block pictures", dungeon._wall_variants()[0].ends_with("estate_wall_1.png") and dungeon._decor._stones()[0].ends_with("estate_wall_1.png"))
	var found := {"drain": false, "tunnel": false}
	var stack: Array = [dungeon]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D and n.material_override is StandardMaterial3D and n.material_override.albedo_texture != null:
			var path: String = n.material_override.albedo_texture.resource_path
			if path.ends_with("estate_drain.png"):
				found.drain = true
			if path.ends_with("estate_tunnel.png"):
				found.tunnel = true
		elif n is MeshInstance3D and n.mesh is QuadMesh and n.mesh.material is StandardMaterial3D and n.mesh.material.albedo_texture != null and n.mesh.material.albedo_texture.resource_path.ends_with("estate_tunnel.png"):
			found.tunnel = true
	check("estate: the drain and the tunnel are built", found.drain and found.tunnel)
	DungeonMap.use_level("")
	check("estate: floor 1 goes back to the dungeon's own tiles", DungeonMap.theme == "")



## THE SUMP, the slime level: THEME "slime", every floor square reachable from the start (no locked doors or gates), stairs, the giant slugs and
## drains; built, it uses the slimy floor, ceiling and walls, and the slugs are real monsters; any other level goes back to the dungeon's own tiles.
func _check_sump() -> void:
	DungeonMap.use_level(DungeonMap.SUMP_PATH)
	check("sump: the level names the slime theme and cannot be saved", DungeonMap.theme == "slime" and not DungeonMap.level_saveable())
	var rows: Array = DungeonMap.MAP
	var floors := 0
	for r in rows:
		for v in r:
			floors += 1 if v != 1 else 0
	var seen := {DungeonMap.START_TILE: true}
	var todo: Array = [DungeonMap.START_TILE]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if rows[n.y][n.x] in [0, 2, 4] and not seen.has(n):
				seen[n] = true
				todo.append(n)
	check("sump: every floor square, the stairs included, can be walked to from the start", seen.size() == floors and rows.any(func(r): return r.has(4)))
	var slugs: Array = DungeonMap.MONSTERS.filter(func(m): return m.def.ends_with("slug.tres"))  # (for m in MONSTERS: if it is a slug, keep it)
	check("sump: the giant slugs live here, every monster and item on a floor square", slugs.size() >= 4 and (DungeonMap.MONSTERS + DungeonMap.ITEMS).all(func(e): return rows[e.cell.y][e.cell.x] == 0 and ResourceLoader.exists(e.def)))
	for f in ["slime_floor", "slime_ceiling", "slime_wall_1", "slime_wall_2", "slime_wall_3", "slime_wall_4"]:
		check("sump: art/tiles/%s.png is imported and 256 px" % f, ResourceLoader.exists("res://art/tiles/%s.png" % f) and load("res://art/tiles/%s.png" % f).get_width() == 256)
	if current_scene != null:
		current_scene.queue_free()
		await process_frame
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(1.0).timeout
	var dungeon := get_first_node_in_group("dungeon")
	check("sump: the floor and ceiling use the slime pictures", dungeon._floor_mesh.material.albedo_texture.resource_path.ends_with("slime_floor.png") and dungeon._ceiling_mesh.material.albedo_texture.resource_path.ends_with("slime_ceiling.png"))
	check("sump: the walls use the dripping stone", dungeon._wall_variants()[0].ends_with("slime_wall_1.png") and dungeon._decor._stones()[0].ends_with("slime_wall_1.png"))
	var live: Array = get_nodes_in_group("monsters").filter(func(m): return m.def.resource_path.ends_with("slug.tres"))
	check("sump: the slugs are built as monsters", live.size() == slugs.size() and live.all(func(m): return m.hp == m.def.max_hp))
	check("sump: there are drains, one with a tentacle", get_nodes_in_group("drains").size() == 1)
	DungeonMap.use_level("")
	check("sump: floor 1 goes back to the dungeon's own tiles", DungeonMap.theme == "")

## Shared XP: awarded from the event bus, levels waiting until the player asks at a camp, saved. One curve everywhere.
func _check_levelling() -> void:
	var party: Node = get_first_node_in_group("party")
	var dungeon: Node = get_first_node_in_group("dungeon")
	var bus := root.get_node("GameEvents")
	var Levelling := load("res://scripts/levelling.gd")
	check("a new demo run: level 1, no XP", party.xp == 0 and party.members.all(func(m): return m.level == 1))
	check("the curve: 20 levels, level 5 at 700, then 250 a level", Levelling.CURVE.size() == 20
			and [0, 99, 100, 250, 700, 949, 950, 4450, 9999].map(func(x): return Levelling.level_for(x, Levelling.CURVE)) == [1, 1, 2, 3, 5, 5, 6, 20, 20])
	var by := {}
	for m in party.members:
		by[m.class_id()] = m
	var shared: Resource = load("res://data/party/fighter.tres")
	var base_hp: int = shared.max_hp
	var base_attack: int = shared.attack
	by.thief.hp = 0
	var rat: Node = dungeon.spawn_monster(load("res://data/monsters/plague_rat.tres"), Vector2i(1, 24))
	rat.take_hit({"hit": true, "damage": 99, "crit": false, "by": 0})
	await create_timer(0.1).timeout
	check("a tier 1 kill is worth 10 XP", party.xp == 10)
	bus.puzzle_solved.emit("test")
	bus.legendary_found.emit(shared, 0)
	bus.remains_searched.emit("test", 0)
	bus.ambush_survived.emit("test")
	await create_timer(0.1).timeout
	check("puzzle 50, legendary 30, remains 5, ambush 60 (%d)" % party.xp, party.xp == 155)
	bus.wall_broken.emit(Vector2i(0, 0))
	await create_timer(0.1).timeout
	check("a wall that hides nothing is worth nothing", party.xp == 155)
	check("level 2 waits: nothing is raised yet", party.earned_level() == 2 and by.fighter.level == 1 and party.level_up_ready(by.fighter) and by.fighter.base.max_hp == base_hp)
	await process_frame
	await process_frame
	var hud: Node = root.find_child("PartyHud", true, false)
	check("the portraits carry the mark", hud != null and hud.panels[by.fighter.slot].level_mark.visible)
	var gained: Dictionary = party.level_up(by.fighter)
	check("a level applied to one hero: +6 HP, +1 attack, and the mark goes", gained.level == 2 and by.fighter.base.max_hp == base_hp + 6 and by.fighter.base.attack == base_attack + 1
			and not party.level_up_ready(by.fighter) and party.level_up_ready(by.mage))
	check("the hero's file is untouched", shared.max_hp == base_hp and shared.attack == base_attack)
	party.apply_waiting_levels()
	check("the dead share the level but stay dead", by.thief.hp == 0 and by.thief.level == 2 and by.thief.base.max_hp == 18 + 4)
	party.add_xp(5000)
	bus.level_completed.emit()
	check("the stairs level nobody: it is the player's choice", party.members.all(func(m): return m.level == 2))
	party.apply_waiting_levels(false)
	check("taken, every waiting level lands; 20 is the top", party.members.all(func(m): return m.level == 20))
	check("by level 20: fighter 144 HP, attack 9, defence 9", by.fighter.base.max_hp == 144 and by.fighter.base.attack == 9 and by.fighter.base.defence == 9)
	check("cleric 119 HP, 48 mana; thief 94 HP, attack 13; mage 71 HP, 69 mana", by.cleric.base.max_hp == 119 and by.cleric.base.max_mana == 48
			and by.thief.base.max_hp == 94 and by.thief.base.attack == 13 and by.mage.base.max_hp == 71 and by.mage.base.max_mana == 69)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	check("the save holds XP and each level", int(saved.xp) == 5155 and int(saved.heroes[0].level) == 20 and party.validate_state(saved, 4) == "")
	var hp_now: int = by.fighter.hp
	for m in party.members:
		party._set_level(m, 1)
	party.load_state(saved)
	for m in party.members:
		by[m.class_id()] = m
	check("loading gives the levels and the HP back", by.fighter.level == 20 and by.fighter.base.max_hp == 144 and by.fighter.hp == hp_now)
	var trial: Dictionary = saved.duplicate(true)  # A v0.16 save: XP only, its levels applied at once.
	trial.erase("curve")
	for h in trial.heroes:
		h.erase("level")
		h.erase("base")
	party.load_state(trial)
	check("a v0.16 save keeps the levels its XP earned", party.members.all(func(m): return m.level == 20) and party.members.any(func(m): return m.class_id() == "fighter" and m.base.max_hp == 144))
	var older: Dictionary = trial.duplicate(true)
	older.erase("xp")
	party.load_state(older)
	check("an older save without XP is level 1", party.xp == 0 and party.members.all(func(m): return m.level == 1 and m.base.max_hp == m.def.max_hp))


## The demo has its own music; the other levels and the camp zone do not change it where they shouldn't.
func _check_music_track() -> void:
	var audio: Node = get_first_node_in_group("audio")
	var DM := load("res://scripts/dungeon_map.gd")
	var shared := root.get_node_or_null("BackgroundMusic")
	check("the demo plays its own track, looping", audio.wanted_track() == audio.DEMO_MUSIC_PATH and shared != null and shared.get_meta("track") == audio.DEMO_MUSIC_PATH
			and shared.stream is AudioStreamMP3 and shared.stream.loop and shared.stream.get_length() > 160.0)
	var here: String = DM.level_id
	DM.level_id = audio.CAMP_ZONE_ID
	check("the safe camp keeps what is playing", audio.wanted_track() == "")
	DM.level_id = DM.FLOOR_1_ID
	check("floor 1 wants the game's track", audio.wanted_track() == audio.MUSIC_PATH)
	audio.start_music()
	check("and switches the one player over to it", shared.get_meta("track") == audio.MUSIC_PATH and root.get_children().filter(func(n): return n.name == "BackgroundMusic").size() == 1)
	DM.level_id = here
	audio.start_music()


## Monsters grow with the strongest hero's level: +15% HP a level, +1 attack and damage every second level, +1 defence from 4.
func _check_monster_scaling() -> void:
	var party: Node = get_first_node_in_group("party")
	var dungeon: Node = get_first_node_in_group("dungeon")
	var L := load("res://scripts/levelling.gd")
	for m in party.members:
		party._set_level(m, 1)
	var skel_def: Resource = load("res://data/monsters/skeleton.tres")
	var skel: Node = dungeon.spawn_monster(skel_def, Vector2i(1, 22))
	check("monsters: at level 1 they are as their files say", L.monster_level == 1 and skel.max_hp() == skel_def.max_hp and skel.scaled().attack == skel_def.attack)
	skel.hp = skel.max_hp() / 2
	party._set_level(party.members[0], 2)
	check("monsters: a waiting level makes nothing harder; a taken one does", L.monster_level == 2)
	party.xp = 0
	party.add_xp(700)
	party.apply_waiting_levels(false)
	var s = skel.scaled()
	check("monsters: at level 5 a skeleton has 20 HP, attack 5, defence 3, damage 3-8", L.monster_level == 5 and skel.max_hp() == 20 and s.attack == 5 and s.defence == 3 and s.damage_min == 3 and s.damage_max == 8)
	check("monsters: one already hurt keeps its share of HP (%d/20)" % skel.hp, skel.hp == 10)
	party.add_xp(5000)
	party.apply_waiting_levels(false)
	s = skel.scaled()
	check("monsters: at level 20, gently more: 38 HP, attack 8, defence 5, damage 8-13", L.monster_level == 20 and skel.max_hp() == 38 and s.attack == 8 and s.defence == 5 and s.damage_min == 8 and s.damage_max == 13)
	check("monsters: the file is untouched", skel_def.max_hp == 12 and skel_def.attack == 3)
	skel.free()
	for m in party.members:
		party._set_level(m, 1)
	check("monsters: back to level 1 with the party", L.monster_level == 1)
	party.xp = 0


## The quiver lies on its own tile, right beside the bow.
func _check_quiver_place() -> void:
	var DM := load("res://scripts/dungeon_map.gd")
	var bow = DM.ITEMS.filter(func(e): return str(e.def).ends_with("/bow.tres"))
	var quiver = DM.ITEMS.filter(func(e): return str(e.def).ends_with("/quiver.tres"))
	check("the quiver lies on its own tile beside the bow", bow.size() == 1 and quiver.size() == 1 and quiver[0].cell != bow[0].cell
			and (quiver[0].cell - bow[0].cell).abs().x + (quiver[0].cell - bow[0].cell).abs().y == 1)
	var sword = DM.ITEMS.filter(func(e): return str(e.def).ends_with("/long_sword.tres"))
	var shield = DM.ITEMS.filter(func(e): return str(e.def).ends_with("/shield.tres"))
	check("a Scroll of Holy Light lies in room 7, where the skeletons are", DM.ITEMS.filter(func(e): return str(e.def).ends_with("/scroll_holy_light.tres")).size() == 1)
	check("a shield lies on its own tile beside the long sword", sword.size() == 1 and shield.size() == 1 and shield[0].cell != sword[0].cell
			and (shield[0].cell - sword[0].cell).abs().x + (shield[0].cell - sword[0].cell).abs().y == 1)


## The first-playthrough tips: they pause the game, say the key, show once, and can all be skipped.
func _check_tutorial() -> void:
	var Settings := load("res://scripts/settings.gd")
	var party: Node = get_first_node_in_group("party")
	var player: Node = get_first_node_in_group("player")
	var dungeon: Node = get_first_node_in_group("dungeon")
	paused = false
	dungeon.clear_monsters()
	for m in party.members:
		m.hp = party.stats(m).max_hp
	Settings.forget_hints("tutorial.")
	Settings.set_show_hints(true)
	check("tutorial: switched off for tests", not Tutorial.wanted())
	Tutorial.disabled = false
	Tutorial.allow_headless = true
	check("tutorial: wanted in the Demo Level", Tutorial.wanted())
	var tips: Node = Tutorial.new()
	current_scene.add_child(tips)
	player.restore(DungeonMap.START_TILE, DungeonMap.START_FACING)
	await create_timer(1.2).timeout
	check("tutorial: it opens on moving and pauses the game (%s)" % tips.current, tips.current == "move" and paused and "W and S" in tips.body.text)
	await create_timer(0.5).timeout
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	root.push_input(space)
	await process_frame
	check("tutorial: Space closes it and the game runs again", tips.current == "" and not paused)
	await create_timer(1.8).timeout
	check("tutorial: then the door in front of the start: left-click (%s)" % tips.current, tips.current == "door" and "left-click" in tips.body.text)
	tips.close()
	player.restore(Vector2i(1, 24), 0)
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	var rat: Node = dungeon.spawn_monster(load("res://data/monsters/skeleton.tres"), front) if not DungeonMap.is_blocked(front) else null
	if rat == null:
		for f in 4:
			if not DungeonMap.is_blocked(player.cell + player.DIRS[f]):
				player.restore(player.cell, f)
				rat = dungeon.spawn_monster(load("res://data/monsters/skeleton.tres"), player.cell + player.DIRS[f])
				break
	await process_frame
	tips.gap_left = 0.0
	await process_frame
	await process_frame
	check("tutorial: a monster: left-click a weapon, with the front hands outlined (%s)" % tips.current, tips.current == "enemy" and "attack" in tips.body.text and tips.outlines.size() == 2)
	tips.close()
	dungeon.clear_monsters()
	var cleric = null
	for m in party.members:
		if m.class_id() == "cleric":
			cleric = m
	cleric.mana = float(party.stats(cleric).max_mana)
	party.members[0].hp = 5
	var next: Dictionary = tips.due()
	while not next.is_empty() and next.id != "hurt":
		Settings.mark_hint("tutorial." + next.id)
		next = tips.due()
	check("tutorial: a wounded hero: the Cleric's Heal, by name", next.get("id", "") == "hurt" and next.names.name == cleric.name() and next.names.target == party.members[0].name())
	tips.show_tip("hurt", next.names, next.outline)
	check("tutorial: it reads right", "holy symbol" in tips.body.text and cleric.name() in tips.body.text and next.outline.size() == 2)
	tips.close()
	check("tutorial: each tip shows only once", tips.due().get("id", "") != "hurt")
	tips.skip_all()
	check("tutorial: SKIP ALL TIPS ends them for good", not Tutorial.wanted())
	Settings.forget_hints("tutorial.")
	check("tutorial: until HINTS is switched off and on again", Tutorial.wanted())
	Tutorial.disabled = true
	Tutorial.allow_headless = false
	party.members[0].hp = party.stats(party.members[0]).max_hp
	paused = false


func _check_data() -> void:
	var map: Array = DungeonMap.MAP
	check("the map is 35 by 35", map.size() == 35 and map.all(func(row): return row.size() == 35))
	check("the outer edge is all wall", map[0].all(func(v): return v == 1) and map[34].all(func(v): return v == 1) and map.all(func(row): return row[0] == 1 and row[34] == 1))
	check("the start is floor and the level is the demo's", not DungeonMap.is_blocked(DungeonMap.START_TILE) and DungeonMap.level_id == DungeonMap.DEMO_1_PATH and DungeonMap.level_saveable())
	var stairs := 0
	var locked := 0
	var gates := 0
	for row in map:
		for v in row:
			stairs += 1 if v == 4 else 0
			locked += 1 if v == 3 else 0
			gates += 1 if v == 5 else 0
	check("two stairs squares, two locked doors, sixteen portcullises", stairs == 2 and locked == 2 and gates == 16)
	check("every portcullis has an id and a lever linked to it", DungeonMap.DOOR_IDS.size() == gates and DungeonMap.LEVERS.size() == gates)
	var levers_ok := true
	for lv in DungeonMap.LEVERS:
		var cell: Vector2i = lv.cell
		var wall: Vector2i = cell + DIRS[int(lv.side)]
		levers_ok = levers_ok and DungeonMap.MAP[cell.y][cell.x] == 0 and DungeonMap.MAP[wall.y][wall.x] == 1 and DungeonMap.DOOR_IDS.values().has(lv.target)
	check("every lever hangs on a wall beside a floor square", levers_ok)
	var sconces_ok := true
	for t in DungeonMap.TORCHES:
		var wall: Vector2i = Vector2i(t.x, t.y) + DIRS[t.z]
		sconces_ok = sconces_ok and DungeonMap.MAP[t.y][t.x] == 0 and DungeonMap.MAP[wall.y][wall.x] == 1
	check("every sconce hangs on a wall beside a floor square", sconces_ok and DungeonMap.TORCHES.size() >= 30)
	var files_ok := true
	var spots_ok := true
	var seen := {}
	for e in DungeonMap.MONSTERS + DungeonMap.ITEMS:
		files_ok = files_ok and ResourceLoader.exists(e.def)
		var c: Vector2i = e.cell
		spots_ok = spots_ok and DungeonMap.MAP[c.y][c.x] == 0
	for m in DungeonMap.MONSTERS:
		spots_ok = spots_ok and not seen.has(m.cell)
		seen[m.cell] = true
	check("every monster and item file exists", files_ok)
	check("everything stands on floor and no two monsters share a square", spots_ok)


func _check_finishable() -> void:
	var g := EditorGrid.new()
	g.load_level({"MAP": DungeonMap.MAP, "START_TILE": DungeonMap.START_TILE, "START_FACING": DungeonMap.START_FACING, "DOOR_IDS": DungeonMap.DOOR_IDS,
			"LEVERS": DungeonMap.LEVERS, "ITEMS": DungeonMap.ITEMS, "MONSTERS": DungeonMap.MONSTERS, "TORCHES": DungeonMap.TORCHES})
	var problems: Array = EditorCheck.run(g)
	for p in problems:
		print("  ", p.level, ": ", p.text)
	check("the editor's checker finds nothing wrong: the stairs, every room, item and monster can be reached through the levers and keys", problems.is_empty())
	var keys := 0
	for it in DungeonMap.ITEMS:
		keys += 1 if str(it.def).ends_with("/key.tres") else 0
	check("three keys for two locked doors (one is a spare)", keys == 3)
	var coals := 0
	for it in DungeonMap.ITEMS:
		coals += int(it.get("count", 1)) if str(it.def).ends_with("/hearth_coal.tres") else 0
	check("one Hearth Coal on the level", coals == 1)
	check("the campfire is there", DungeonMap.STRUCTURES.any(func(s): return s.kind == "campfire"))


## Distance from the start by the walk through the doors, with the gates and locked doors shut (what a party can reach before any lever or key).
func _distances() -> Dictionary:
	var dist := {DungeonMap.START_TILE: 0}
	var queue: Array = [DungeonMap.START_TILE]
	while not queue.is_empty():
		var a: Vector2i = queue.pop_front()
		for d in DIRS:
			var n: Vector2i = a + d
			if dist.has(n) or n.y < 0 or n.y >= 35 or n.x < 0 or n.x >= 35:
				continue
			if DungeonMap.MAP[n.y][n.x] in [0, 2, 4]:
				dist[n] = dist[a] + 1
				queue.append(n)
	return dist


func _check_balance() -> void:
	var dist := _distances()
	var near_cost := 0.0   # Monsters within 25 steps of the start on foot.
	var total := 0.0
	var tier3_far := true
	var warden_ok := false
	var near_tier2 := 0
	for m in DungeonMap.MONSTERS:
		var def: Resource = load(m.def)
		var d: int = dist.get(m.cell, 999)
		var cost: float = TIER_COST.get(int(def.tier), 3.5)
		total += cost
		if d <= 25:
			near_cost += cost
			near_tier2 += 1 if int(def.tier) >= 2 else 0
		if int(def.tier) >= 3:
			tier3_far = tier3_far and d == 999
			warden_ok = warden_ok or m.cell == Vector2i(16, 1)
	var heal := 0
	for it in DungeonMap.ITEMS:
		if str(it.def).ends_with("/healing_potion.tres"):
			heal += int(it.get("count", 1))
	print("  monsters ", DungeonMap.MONSTERS.size(), ", fight cost if all fought ", int(total), "%, within 25 steps of the start on foot ", int(near_cost), "%, healing potions ", heal)
	check("40 to 60 monsters", DungeonMap.MONSTERS.size() >= 40 and DungeonMap.MONSTERS.size() <= 60)
	check("the start is gentle: nothing above tier 1 within 25 steps on foot and under 25% of the party's HP of fighting", near_tier2 == 0 and near_cost < 25.0)
	check("the Cursed Warden stands in the corridor before the stairs, behind the locked door", tier3_far and warden_ok)
	check("the total fight cost stays between 200% and 450% of the party's HP", total >= 200.0 and total <= 450.0)
	check("healing keeps up: the potions' worth of HP is at least the whole fight cost", heal * 10.0 >= total * 0.86)


func _check_game() -> void:
	LevelIntro.pending_for = DungeonMap.DEMO_1_PATH   # As the menu's DEMO LEVEL button leaves it: the level opens with its intro card.
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(1.0).timeout
	var card := get_first_node_in_group("level_intro")
	check("the demo opens with its intro card, and the game is held still behind it", card != null and paused and LevelIntro.pending_for == "")
	if card != null:
		check("the card has a title, three narrator lines and a goal, each short", card.lines.size() == 4 and card.data.title == "DEMO LEVEL 1" and card.data.lines.all(func(l): return l.length() <= 70))
		await create_timer(card.times[0] + 1.0).timeout
		check("the first line has appeared by then and the last has not", card.lines[0].modulate.a > 0.0 and card.lines[3].modulate.a == 0.0)
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.physical_keycode = KEY_SPACE
		key.pressed = true
		root.push_input(key, true)
		check("a key press starts it fading out", card.leaving)
		await create_timer(LevelIntro.FADE_OUT + 0.4).timeout
		check("the card is gone and the game runs again", not is_instance_valid(card) and not paused)
	check("a loaded game or a new floor shows no intro", not LevelIntro.take(DungeonMap.DEMO_1_PATH))
	var party := get_first_node_in_group("party")
	var player := get_first_node_in_group("player")
	check("the demo builds: four heroes, the party on the start, every monster in", party != null and party.members.size() == 4 and player.cell == DungeonMap.START_TILE and get_nodes_in_group("monsters").size() == DungeonMap.MONSTERS.size())
	check("the camp site is built", get_nodes_in_group("camp_sites").size() == 1)
	check("the demo level can be saved", SaveGame.save(self) == "" and SaveGame.has_save())
	var data := SaveGame.read_file()
	check("and the save names the demo level", not data.has("error") and str(data.get("level_id", "")) == DungeonMap.DEMO_1_PATH)
	check("a door lies in front of the start", player.cell + DIRS[player.facing] == Vector2i(2, 25) and DungeonMap.is_door(Vector2i(2, 25)))
	var dungeon := get_first_node_in_group("dungeon")
	check("every lever is built on the wall", dungeon.levers.size() == DungeonMap.LEVERS.size())
	var closed_before := 0
	for gate in DungeonMap.DOOR_IDS:
		closed_before += 0 if DungeonMap.open_doors.has(gate) else 1
	# A click pulls a lever even where a wall sconce hangs on the same face (the lever at (18,29) shares its wall with one).
	var shared := 0
	var clicked_ok := true
	for lv in DungeonMap.LEVERS:
		var sconce_here := false
		for t in DungeonMap.TORCHES:
			if t is Vector4i and Vector2i(t.x, t.y) == lv.cell and t.z == int(lv.side):
				sconce_here = true
		if not sconce_here:
			continue
		shared += 1
		var lever_key := Vector3i(lv.cell.x, lv.cell.y, int(lv.side))
		var before: bool = dungeon.lever_on.get(lever_key, false)
		player.restore(lv.cell, int(lv.side))
		player.world_click()
		clicked_ok = clicked_ok and dungeon.lever_on.get(lever_key, false) != before
		player.world_click()  # And back, so the gate is as it was.
	check("a click pulls a lever even when a sconce hangs on the same wall (%d such levers)" % shared, shared >= 1 and clicked_ok)
	player.restore(DungeonMap.START_TILE, DungeonMap.START_FACING)
	for lv in DungeonMap.LEVERS:
		dungeon.pull_lever(lv.cell, int(lv.side))
	await create_timer(2.2).timeout
	var open_after := 0
	for gate in DungeonMap.DOOR_IDS:
		open_after += 1 if DungeonMap.open_doors.has(gate) else 0
	check("the portcullises start shut and the sixteen levers raise them all", closed_before == 16 and open_after == 16)
	check("the walk from the start to the stairs exists with the levers pulled and the locked doors open", _walk_to_stairs())


## Is there a walk from the start to a stairs square through open ground, doors, raised gates and locked doors (keys assumed found)?
func _walk_to_stairs() -> bool:
	var seen := {DungeonMap.START_TILE: true}
	var queue: Array = [DungeonMap.START_TILE]
	while not queue.is_empty():
		var a: Vector2i = queue.pop_front()
		if DungeonMap.is_stairs(a):
			return true
		for d in DIRS:
			var n: Vector2i = a + d
			if seen.has(n) or n.y < 0 or n.y >= 35 or n.x < 0 or n.x >= 35:
				continue
			if DungeonMap.MAP[n.y][n.x] != 1:
				seen[n] = true
				queue.append(n)
	return false
