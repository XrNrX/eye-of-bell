extends SceneTree
## The safe campfire zone (a Hearth Coal's trip, scripts/camp_zone.gd). Run: timeout 120 "$G" --headless --path . -s tests/camp_zone_test.gd
## A real scene change both ways: floor 1 -> the zone -> the exact tile, facing and monsters left behind.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Settings := preload("res://scripts/settings.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const RunState := preload("res://scripts/run_state.gd")
const CampZone := preload("res://scripts/camp_zone.gd")
const CampTransition := preload("res://scripts/camp_transition.gd")
const COAL := "res://data/items/hearth_coal.tres"
var fails := 0


func check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		fails += 1


func _init() -> void:
	Settings.path = "user://camp_zone_test_settings.cfg"
	Settings.loaded = true
	SaveGame.path = "user://camp_zone_test_save.json"
	DungeonMap.use_level("")
	RunState.clear()
	CampZone.snapshot = {}
	CampTransition.skip = true   # The trips below change scene at once; the show itself is checked at the end.
	var coal: Resource = load(COAL)
	check("the Hearth Coal is a consumable that opens the camp zone", coal != null and coal.opens_camp_zone and coal.type == 2)
	check("floor 1 holds exactly one Hearth Coal", _coals_on_floor_1() == 1)
	var zone: Dictionary = load(CampZone.ZONE_PATH).get_script_constant_map()
	check("the zone level has a fire, no monsters and a start on floor", zone.MONSTERS.is_empty() and zone.STRUCTURES.size() == 1 and zone.STRUCTURES[0].kind == "campfire" and zone.MAP[zone.START_TILE.y][zone.START_TILE.x] == 0)

	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await create_timer(0.8).timeout
	var party := get_first_node_in_group("party")
	var player := get_first_node_in_group("player")
	var dungeon := get_first_node_in_group("dungeon")
	# Floor 1 has 24 monsters and no tile is out of sight of all of them: keep one (a skeleton at the far dead end) and rest at the other end.
	dungeon.clear_monsters()
	var kept: Node = dungeon.spawn_monster(load("res://data/monsters/skeleton.tres"), Vector2i(20, 22), 2)
	var spot := Vector2i(6, 7)
	player.restore(spot, 3)
	check("the party may rest here", party.camp_refusal() == "")
	var monsters_before := get_nodes_in_group("monsters").size()
	party.members[1].hp = 3
	var solved := []   # Every puzzle that fires during the trips: none should (the camp room has no rats, floor 1 still places three).
	root.get_node("GameEvents").puzzle_solved.connect(func(id): solved.append(id))

	var result: Dictionary = party.use_item(0, coal)
	check("using the coal is accepted and closes the inventory", result.used and result.close)
	await create_timer(1.2).timeout
	check("the party is in the safe zone", CampZone.in_zone() and DungeonMap.level_id == CampZone.ZONE_PATH)
	player = get_first_node_in_group("player")
	party = get_first_node_in_group("party")
	check("they stand at the zone's start facing the fire, with no monsters", player.cell == zone.START_TILE and player.facing == zone.START_FACING and get_nodes_in_group("monsters").is_empty() and get_nodes_in_group("camp_sites").size() == 1)
	var site: Node = get_nodes_in_group("camp_sites")[0]
	await process_frame
	await process_frame
	var camper = get_first_node_in_group("party")
	check("each bedroll has its hero's name floating over it", site.names.size() == 4 and range(4).all(func(i): return site.names[i].visible and site.names[i].text == camper.member(i).short_name(12) and site.names[i].position.y > site.bedrolls[i].position.y + 0.5))
	var view: Node = site.get_viewport().get_parent()
	var cam: Camera3D = site.get_viewport().get_camera_3d()
	check("a click on a name finds that hero; a click on the ceiling finds none", view._camper_at(cam.unproject_position(site.names[0].global_position)) == 0
			and view._camper_at(cam.unproject_position(site.names[1].global_position)) == 1 and view._camper_at(Vector2(5, 5)) == -1)
	var camp_node: Node = get_first_node_in_group("camp")
	var inventory: Node = get_first_node_in_group("inventory")
	player.click_camper(1)
	check("with nothing waiting, a name opens that hero's pack", inventory.visible and inventory.focused_slot == 1 and not camp_node.active)
	inventory.hide_screen()
	paused = false
	var xp_before: int = camper.xp
	camper.add_xp(100, "test")
	player.click_camper(2)
	check("with a level waiting, a name makes camp and that hero levels first", camp_node.active and camper.member(2).level == 2 and camper.member(0).level == 1)
	camp_node.end(false)
	player._click_campfire(player.cell + player.DIRS[player.facing])
	var menu: Node = player.last_campfire_menu
	check("the campfire offers LEVEL UP while someone is waiting", menu != null and menu.level_button != null)
	check("choosing it makes camp and levels everyone waiting", menu.level_up() and camp_node.active)
	camp_node.skip_levels()
	check("and they all have it", camper.members.all(func(h): return h.level == 2))
	camp_node.end(false)
	for h in camper.members:
		camper._set_level(h, 1)
		h.hp = mini(h.hp, camper.stats(h).max_hp)
	camper.xp = xp_before
	check("the zone cannot be saved", SaveGame.save(self) == "This level can't be saved.")
	check("the coal will not work inside the zone", party.use_item(0, coal).used == false)
	party.members[1].hp = 7   # Rested (or fed) at camp: what they leave with.
	var fire_menu: Node = null
	player.world_click()
	await process_frame
	fire_menu = player.last_campfire_menu
	check("the fire's pop-up has BREAK CAMP here", fire_menu != null and fire_menu.break_button != null)
	DungeonMap.set_flag("banter.told.campfire.boots")  # (A chat told in the zone.)
	check("BREAK CAMP takes the party back", fire_menu.break_camp())
	await create_timer(1.2).timeout
	check("floor 1 is back, not the zone", not CampZone.in_zone() and DungeonMap.level_id == DungeonMap.FLOOR_1_ID)
	player = get_first_node_in_group("player")
	party = get_first_node_in_group("party")
	check("the party is on the exact tile, facing as before", player.cell == spot and player.facing == 3)
	check("a chat told at the camp stays told", DungeonMap.has_flag("banter.told.campfire.boots"))
	check("the monsters are as they were", get_nodes_in_group("monsters").size() == monsters_before and get_nodes_in_group("monsters")[0].hp == 2)
	check("the party comes back as it is now (a hero rested at camp)", party.members[1].hp == 7)
	check("breaking camp solves no puzzle on the way back (%s)" % str(solved), solved.is_empty() and DungeonMap.puzzles_done.is_empty() and DungeonMap.curse_zone_at(Vector2i(8, 17)) == "cave")
	check("nothing waits to be applied", SaveGame.pending.is_empty() and CampZone.snapshot.is_empty() and not RunState.has())
	# The show: smoke builds over the view with the game held still, then the change runs; a trip that falls through clears the smoke again.
	CampTransition.skip = false
	var ran := [false]
	var layer: Node = CampTransition.play(self, func():
		ran[0] = true
		return false)
	check("the smoke show starts, pauses the game and draws the smoke", layer != null and paused and layer.picture.visible and layer.frames > 8)
	await create_timer(layer.duration() * 0.5).timeout
	check("half way through the view is not yet dark", layer.dim.color.a < 0.9 and not ran[0])
	await create_timer(layer.duration() * 0.5 + 0.4).timeout
	check("when the smoke is thick the change runs", ran[0] and layer.dim.color.a >= 0.9 or layer.phase != 0)
	await create_timer(layer.duration() + 1.0).timeout
	check("a trip that fell through clears the smoke, gives the game back and removes the layer", not is_instance_valid(layer) and not paused)
	# End to end with the show: the coal, the smoke, the scene change under it, the smoke clearing in the zone, then the same back.
	ran[0] = false
	party = get_first_node_in_group("party")
	player = get_first_node_in_group("player")
	player.restore(Vector2i(6, 7), 3)
	check("the coal is accepted (with the show)", party.use_item(0, coal).used)
	await create_timer(1.0).timeout
	check("the smoke is building and the game is held still", paused and get_first_node_in_group("player") == player and not CampZone.in_zone())
	await create_timer(layer_wait()).timeout
	check("the party is in the zone, the smoke cleared and the game running", CampZone.in_zone() and not paused and _transition_layers() == 0)
	player = get_first_node_in_group("player")
	player.world_click()
	await process_frame
	player.last_campfire_menu.break_camp()
	await create_timer(layer_wait()).timeout
	check("and back on floor 1 the same way", not CampZone.in_zone() and not paused and _transition_layers() == 0 and get_first_node_in_group("player").cell == Vector2i(6, 7))
	DungeonMap.use_level("")
	print("DONE fails=", fails)
	quit(fails)


func _coals_on_floor_1() -> int:
	var n := 0
	for e in DungeonMap.ITEMS:
		if str(e.def) == COAL:
			n += int(e.get("count", 1))
	return n


## Long enough for smoke to build, the scene to change and the smoke to clear (seconds).
func layer_wait() -> float:
	return 2.8 + 0.5 + 2.8 + 1.0


func _transition_layers() -> int:
	var n := 0
	for c in root.get_children():
		if c.get_script() == CampTransition:
			n += 1
	return n
