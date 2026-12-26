extends SceneTree
## THE GAUNTLET (levels/gauntlet.gd, scripts/debug/gauntlet.gd), the playtest level. Run: timeout 300 "$G" --headless --path . -s tests/gauntlet_test.gd
## The level and its XP, the gates, camps (the dead raised, a save before any level), the other perk after a reload, ambushes, the slime swarm's rule when one
## is lured away or the game reloaded, defeat and the report, starting at every camp with every finished class, the menu, and that no real level is touched.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Levelling := preload("res://scripts/levelling.gd")
const Settings := preload("res://scripts/settings.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const PartySetup := preload("res://scripts/party_setup.gd")
const Tutorial := preload("res://scripts/tutorial.gd")
const Gauntlet := preload("res://scripts/debug/gauntlet.gd")
const Config := preload("res://scripts/debug/gauntlet_config.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")
const Level := preload("res://levels/gauntlet.gd")
const MAIN := "res://scenes/main.tscn"
const DIRS := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]
var fails := 0
var party: Node
var player: Node
var dungeon: Node
var game: Node


func check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		fails += 1


func _init() -> void:
	Settings.path = "user://gauntlet_test.cfg"
	Settings.loaded = true
	SaveGame.path = "user://gauntlet_test_save.json"
	Config.save_dir = "user://gauntlet_test/"
	Tutorial.disabled = true
	Settings.mark_hint("intro_played")
	await process_frame
	CombatRules.seed_rng(12)
	_check_level()
	await _check_first_zone()
	await _check_other_perk()
	await _check_swarm()
	await _check_ambush()
	await _check_defeat()
	await _check_starts()
	await _check_finish()
	await _check_menu()
	await _check_other_levels()
	for file in DirAccess.get_files_at(Config.save_dir):
		DirAccess.remove_absolute(Config.save_dir + file)
	DirAccess.remove_absolute(Config.save_dir)
	for path in [Settings.path, SaveGame.path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("\n%d failed" % fails)
	quit(fails)


func _settle(seconds := 0.6) -> void:
	paused = false
	await create_timer(seconds).timeout
	party = get_first_node_in_group("party")
	player = get_first_node_in_group("player")
	dungeon = get_first_node_in_group("dungeon")
	game = get_first_node_in_group("gauntlet")


func _begin(camp := 0) -> void:
	for i in 3:   # What the last check killed still has its XP to pay.
		await process_frame
	Gauntlet.start_camp = camp
	Gauntlet.carried = {}
	DungeonMap.use_level(DungeonMap.GAUNTLET_PATH)
	change_scene_to_file(MAIN)
	await _settle()


func _living(zone: int) -> Array:
	return get_nodes_in_group("monsters").filter(func(m): return is_instance_valid(m) and not m.dying and m.hp > 0 and m.zone == zone)


func _kill(monster: Node, by := 0) -> void:
	monster.take_hit({"hit": true, "damage": 9999, "chance": 100, "crit": false, "by": by})


## Put the party in a camp, out of any fight, and let the level notice.
func _walk_to_camp(camp: int) -> void:
	party.fight.in_fight = false
	player.restore(Level.CAMPS[camp - 1].stand, 0)
	game.look()


func _check_level() -> void:
	var cfg: Resource = load(Level.TUNING)
	check("six zones and five camps", Level.ZONES.size() == 6 and Level.CAMPS.size() == 5 and cfg.hp.size() == 6 and cfg.damage.size() == 6 and cfg.xp.size() == 6)
	for camp in range(1, 6):
		var level: int = Config.CAMP_LEVELS[camp - 1]
		var least: int = cfg.xp_at_camp(camp)
		if camp >= 3:  # The four small slimes of zone 3 may merge into one worth less.
			least -= roundi(40 * cfg.xp[2]) - roundi(25 * cfg.xp[2])
		var most: int = cfg.xp_at_camp(camp) + (roundi(Levelling.LEGENDARY_XP * cfg.xp[4]) if camp == 5 else 0)
		check("camp %d finds the party at level %d (%d to %d XP)" % [camp, level, least, most], Levelling.level_for(least, Levelling.CURVE) == level and Levelling.level_for(most, Levelling.CURVE) == level)
	for entry in Level.MONSTERS + Level.ITEMS:
		if Level.MAP[entry.cell.y][entry.cell.x] != 0 or not ResourceLoader.exists(entry.def):
			check("%s stands on a floor" % entry, false)
	for i in Level.CAMPS.size():
		var camp: Dictionary = Level.CAMPS[i]
		var fire: Vector2i = camp.stand + DIRS[camp.facing]
		check("camp %d: a fire in front of where the party stands, nothing of the next zone within 5 tiles" % (i + 1), Level.STRUCTURES.any(func(s): return s.kind == "campfire" and s.cell == fire) and camp.rect.has_point(camp.stand)
				and not Level.MONSTERS.any(func(m): return cfg.zone_of(m.cell) > i and (m.cell - camp.stand).abs().x <= 4 and (m.cell - camp.stand).abs().y <= 4))
	# Behind its gate a zone's fight part is the only way on: with gate n shut nothing past it can be reached.
	for z in 6:
		var seen := _reach(z)
		var past: Array = Level.MONSTERS.filter(func(m): return cfg.zone_of(m.cell) > z)
		check("gate %d holds: everything before it can be reached, nothing after" % (z + 1), Level.MONSTERS.all(func(m): return seen.has(m.cell) == (cfg.zone_of(m.cell) <= z)) and not past.any(func(m): return seen.has(m.cell)))
	var everything := _reach(6)
	check("with the gates open so are the stairs", everything.keys().any(func(c): return Level.MAP[c.y][c.x] == 4))
	for a in Level.AMBUSHES:   # A tile nobody can go round.
		var block := _reach(6, a.triggers[0])
		check("the ambush at %s cannot be walked round" % a.triggers[0], not block.has(Level.CAMPS[3].stand))


## Tiles that can be walked to with the first `gates` gates open.
func _reach(gates: int, without := Vector2i(-1, -1)) -> Dictionary:
	var seen := {Level.START_TILE: true}
	var queue := [Level.START_TILE]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for d in DIRS:
			var n: Vector2i = c + d
			var tile: int = Level.MAP[n.y][n.x]
			if seen.has(n) or tile == 1 or n == without or (tile == 5 and int(Level.DOOR_IDS[n].trim_prefix("gate_")) > gates):
				continue
			seen[n] = true
			queue.append(n)
	return seen


func _check_first_zone() -> void:
	PartySetup.clear()
	await _begin()
	check("the run begins at level 1", party.members.all(func(m): return m.level == 1) and player.cell == Level.START_TILE and game != null and game.running)
	var one: Node = _living(0)[0]
	var plain: int = one.max_hp()
	DungeonMap.tuning.hp[0] *= 2.0
	DungeonMap.tuning.damage[0] *= 3.0
	var numbers := Levelling.monster_stats(one.def)
	check("the tuning file scales a zone's HP and damage", absi(one.max_hp() - plain * 2) <= 1 and one.scaled().damage_max == roundi(numbers.damage_max * DungeonMap.tuning.damage[0]))
	check("and only that zone's", _living(1)[0].max_hp() == DungeonMap.tuning.scale_hp(Levelling.monster_max_hp(_living(1)[0].def), 1) and one.scaled().attack == numbers.attack)
	DungeonMap.tuning.hp[0] /= 2.0
	DungeonMap.tuning.damage[0] /= 3.0
	check("F5 does not save here", SaveGame.save(self) != "" and not FileAccess.file_exists(SaveGame.path))
	check("nor is there anything to load yet", not SaveGame.has_save())
	var gate := Vector2i(15, 8)
	var last: Node = _living(0)[-1]
	for m in _living(0):
		if m != last:
			_kill(m)
	game.look()
	check("the gate waits for the last of them", not DungeonMap.puzzle_doors.has("gate_1"))
	last.cell = Vector2i(30, 8)   # Lured away it still counts.
	game.look()
	check("wherever it has been lured to", not DungeonMap.puzzle_doors.has("gate_1"))
	party.fight.in_fight = false
	root.get_node("GameEvents").party_moved.emit(Vector2i(14, 8))
	check("the shut gate says which way it went", get_first_node_in_group("hud").last_message.ends_with("east."))
	last.cell = Vector2i(9, 9)
	_kill(last)
	game.look()
	await _settle(2.0)
	check("then it opens, and the zone has paid what the test above says", DungeonMap.open_doors.has(gate) and party.xp == DungeonMap.tuning.zone_xp(0))
	party.hurt(party.members[2], 999, "monster")
	party.members[0].hp = 5
	var spell: Resource = load("res://data/spells/shield.tres")
	party.members[3].mana = 12.0
	for hand in 2:
		party.cast(3, hand, spell, 0)
	_walk_to_camp(1)
	var thief = party.members[2]
	check("the camp raises the dead, whole", thief.is_alive() and thief.hp == party.stats(thief).max_hp and party.members[0].hp == 5)
	check("and they have missed nothing", party.members.all(func(m): return party.level_up_ready(m)) and party.earned_level() == 3)
	check("the camp has a save of its own", FileAccess.file_exists(Config.camp_file(1)) and SaveGame.has_save() and not FileAccess.file_exists(SaveGame.path))
	var saved: Dictionary = SaveGame.read_file()
	check("made before any level was taken", saved.party.heroes.all(func(h): return int(h.level) == 1) and int(saved.party.xp) == party.xp)
	check("the death is in the report", game.report.deaths.size() == 1 and game.report.deaths[0] == {"hero": "Wren", "zone": 1})
	check("so is a spell cast, and one never cast", game.report.used.get("Fennick", {}).has("Shield") and "Fireball" in game.never_used(party.members[3]) and not "Shield" in game.never_used(party.members[3]))
	check("and the damage, HP really lost and no more", int(game.report.damage[0].get("Brannoc", 0)) > 0 and int(game.report.damage[0].Brannoc) < 400)
	var camp: Node = get_first_node_in_group("camp")
	check("the party can camp there, with no bedroll", party.camp_refusal() == "" and camp.begin())
	camp.level_all()
	camp.skip_levels()
	check("everyone takes the levels, the raised one too", party.members.all(func(m): return m.level == 3 and party.perks_of(m).size() == 1))
	camp.end()


func _check_other_perk() -> void:
	await _begin(2)
	var m = party.members[0]
	var pair: Array = Levelling.perk_options(m.def, 5)
	party.level_up(m)
	party.choose_perk(m, 5, pair[0].id)
	check("at camp 2 a perk of two is picked", pair[0] in party.perks_of(m))
	SaveGame.load_game(self)
	await _settle()
	m = party.members[0]
	check("loading goes back to before the choice", player.cell == Level.CAMPS[1].stand and m.level == 4 and party.level_up_ready(m) and not m.perk_choices.has(5))
	party.level_up(m)
	party.choose_perk(m, 5, pair[1].id)
	check("and the other can be tried", pair[1] in party.perks_of(m) and not pair[0] in party.perks_of(m))


## The biggest slime dead, nothing merges again: not one lured to the camp, not after a reload.
func _check_swarm() -> void:
	await _begin(2)
	var swarm: Node = get_first_node_in_group("slime_swarm")
	var gloop: Node = _living(2).filter(func(m): return m.def.display_name == "Gloopocalypse")[0]
	var slimes: Array = _living(2).filter(func(m): return m.def.swarm_size == 1 and m.def.merge_into != "")
	check("zone 3 has a Gloopocalypse and small slimes", gloop.max_hp() > 100 and slimes.size() >= 3)
	player.restore(Vector2i(54, 14), 3)
	check("beforehand they would merge", swarm.can_join(slimes[0]))
	_kill(gloop)
	check("with him dead none would", slimes.all(func(s): return not swarm.can_join(s)))
	# Two of them side by side in the camp, well outside their hall, the party close by.
	var spots := [Vector2i(38, 9), Vector2i(39, 9)]
	for i in 2:
		slimes[i]._release_tiles()
		slimes[i].cell = spots[i]
		slimes[i].position = DungeonMap.cell_to_world(spots[i])
		DungeonMap.occupied[spots[i]] = slimes[i]
	player.restore(Vector2i(40, 6), 2)
	var before := _living(2).size()
	for i in 6:
		for s in slimes:
			swarm.take_turn(s)
		await process_frame
	check("two lured to the camp stay two", _living(2).size() == before and swarm.merges.is_empty())
	check("they still belong to zone 3, so its gate stays shut", slimes[0].zone == 2 and not game.zone_is_clear(2))
	var file := Config.save_dir + "swarm.json"
	check("saved...", SaveGame.save_to(self, file) == "")
	SaveGame.load_game(self, file)
	await _settle()
	swarm = get_first_node_in_group("slime_swarm")
	slimes = _living(2).filter(func(m): return m.def.swarm_size == 1 and m.def.merge_into != "")
	check("...and loaded, they are where they were and still of zone 3", slimes.size() >= 3 and slimes.any(func(s): return Level.CAMPS[1].rect.has_point(s.cell)))
	for i in 6:
		for s in slimes:
			swarm.take_turn(s)
		await process_frame
	check("and none will merge", swarm.merges.is_empty() and slimes.all(func(s): return is_instance_valid(s) and not swarm.can_join(s)))
	await _begin(2)
	check("a new run begins with the rule unbroken", not DungeonMap.has_flag("swarm.top_dead"))


func _check_ambush() -> void:
	await _begin(3)
	for m in _living(3):
		_kill(m)
	game.look()
	check("zone 4 is not clear while an ambush waits", not DungeonMap.has_flag("gauntlet.clear.4"))
	var xp: int = party.xp
	for i in 3:
		var a: Dictionary = Level.AMBUSHES[i]
		player.restore(a.triggers[0], 1)
		root.get_node("GameEvents").party_moved.emit(a.triggers[0])
		var sprung := _living(3)
		check("ambush %d springs, behind the party" % (i + 1), sprung.size() == a.monsters.size() and sprung.all(func(m): return m.cell != a.triggers[0]))
		root.get_node("GameEvents").party_moved.emit(a.triggers[0])
		check("and only once", _living(3).size() == a.monsters.size())
		for m in sprung:
			_kill(m)
		game.look()
		await process_frame
	check("all three beaten, the gate opens", DungeonMap.has_flag("gauntlet.clear.4") and DungeonMap.puzzle_doors.has("gate_4") and party.xp > xp + roundi(180 * DungeonMap.tuning.xp[3]))


func _check_defeat() -> void:
	await _begin(1)
	player.restore(Vector2i(24, 8), 3)
	game.report.zone_seconds[1] = 75.0
	for m in party.members:
		party.hurt(m, 9999, "monster")
	await create_timer(0.2, true, false, true).timeout
	var button: Button = get_first_node_in_group("game_over").restart_button
	check("defeat offers the last camp", button.text == "BACK TO CAMP 1" and game.report.wipes == 1)
	button.pressed.emit()
	await _settle()
	check("the button goes there", player.cell == Level.CAMPS[0].stand and party.members.all(func(m): return m.is_alive()))
	check("the deaths and the time are not forgotten", game.report.wipes == 1 and game.report.deaths.size() == 4 and game.report.zone_seconds[1] >= 75.0)
	await _begin()
	for m in party.members:
		party.hurt(m, 9999, "monster")
	await create_timer(0.2, true, false, true).timeout
	button = get_first_node_in_group("game_over").restart_button
	check("before any camp it starts again", button.text == "START AGAIN")
	button.pressed.emit()
	await _settle()
	check("from the beginning, the deaths kept", player.cell == Level.START_TILE and party.xp == 0 and game.report.deaths.size() == 4 and game.report.wipes == 1)


func _check_starts() -> void:
	for four in [["fighter", "cleric", "thief", "mage"], ["barbarian", "cleric", "ranger", "necromancer"], ["monk", "cleric", "bard", "mage"]]:
		PartySetup.clear()
		for i in 4:
			PartySetup.classes[i] = four[i]
		Gauntlet.second_perks = four[0] == "barbarian"
		for camp in range(1, 6):
			await _begin(camp)
			var level: int = Config.CAMP_LEVELS[camp - 1]
			var who := "%s, camp %d" % [four[0], camp]
			check("%s: on the camp's tile, level %d with level %d waiting" % [who, level - 1, level], player.cell == Level.CAMPS[camp - 1].stand and party.earned_level() == level
					and party.members.all(func(m): return m.level == level - 1 and m.points == 0 and m.hp == party.stats(m).max_hp))
			var picked := 1 if Gauntlet.second_perks else 0
			check("%s: earlier perks picked, this camp's not" % who, party.members.all(func(m): return range(2, level).all(func(l):
					var o: Array = Levelling.perk_options(m.def, l)
					return o.size() < 2 or m.perk_choices.get(l) == o[picked].id) and not m.perk_choices.has(level)))
			check("%s: the way here is empty and open, the way on is not" % who, range(camp).all(func(z): return _living(z).is_empty() and DungeonMap.puzzle_doors.has("gate_%d" % (z + 1)))
					and not _living(camp).is_empty() and not DungeonMap.puzzle_doors.has("gate_%d" % (camp + 1)))
			check("%s: saved on arrival" % who, int(DungeonMap.flag("gauntlet.camp", 0)) == camp and FileAccess.file_exists(Config.camp_file(camp)))
			check("%s: nobody holds what they may not" % who, party.members.all(func(m): return (m.hands + [m.armour]).all(func(s): return s == null or party.can_equip(m, s.def))))
			for m in party.members:
				party.level_up(m)
			check("%s: one level is this camp's perk" % who, party.members.all(func(m): return m.level == level and not Levelling.perk_options(m.def, level).is_empty()))
			if camp == 5:
				var hands: Array = party.members[0].hands.map(func(s): return s.def.resource_path.get_file().get_basename() if s != null else "")
				check("%s: the front hero has the best the level gave (%s)" % [who, hands], ("azure_brand" in hands) == (four[0] != "monk"))
	Gauntlet.second_perks = false
	PartySetup.clear()


func _check_finish() -> void:
	await _begin(5)
	check("the last gate is shut", not DungeonMap.puzzle_doors.has("gate_6"))
	for m in _living(5):
		_kill(m)
	await process_frame
	game.look()
	await process_frame
	check("clear, it opens", DungeonMap.puzzle_doors.has("gate_6") and party.earned_level() == 20)
	var stairs: Vector2i
	for y in Level.MAP.size():
		if 4 in Level.MAP[y]:
			stairs = Vector2i(Level.MAP[y].find(4), y)
	player.restore(stairs, 1)
	player._arrive()
	await create_timer(0.2, true, false, true).timeout
	check("the stairs show the report", game.page != null and game.page.visible and game.report_file != "" and not game.running)
	var text := FileAccess.get_file_as_string(game.report_file)
	var data = JSON.parse_string(FileAccess.get_file_as_string(game.report_file.replace(".txt", ".json")))
	check("and write it to a file", text.contains("PERKS PICKED") and text.contains("ABILITIES NEVER USED") and text.contains("DAMAGE BY HERO") and text.contains("Started at camp 5."))
	check("as numbers too", data is Dictionary and data.party.size() == 4 and data.party[0].perks.size() == 4 and data.zone_seconds.size() == 6)
	paused = false


func _check_menu() -> void:
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _settle()
	var menu: Node = current_scene
	check("the main menu has its button beside the test room", menu.gauntlet_button.get_index() == menu.menu_box.get_node("TestRoomButton").get_index() + 1)
	var quit_button: Button = menu.quit_button
	check("QUIT is still on the screen", quit_button.get_global_rect().end.y <= 360.0)
	menu.gauntlet_button.pressed.emit()
	await process_frame
	var page: Node = menu.gauntlet_page
	check("camps with a save can be loaded", not page.rows[0].load.disabled and page.rows[0].load.text.begins_with("LOAD SAVE"))
	page.swap_perks()
	check("the earlier perks can be the second ones", Gauntlet.second_perks and page.perks_button.text.contains("SECOND"))
	page.swap_perks()
	page.rows[2].start.pressed.emit()
	await _settle()
	check("a start goes by way of the party screen", current_scene.scene_file_path.ends_with("party_screen.tscn") and Gauntlet.start_camp == 3)
	current_scene.play_button.pressed.emit()
	await _settle(1.0)
	check("and on to the camp", player.cell == Level.CAMPS[2].stand and party.earned_level() == 9)


## Leaving it leaves nothing behind.
func _check_other_levels() -> void:
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _settle()
	check("back at the menu the real save is the one looked for", SaveGame.slot() == SaveGame.path and DungeonMap.tuning == null)
	DungeonMap.use_level("")
	change_scene_to_file(MAIN)
	await _settle()
	check("floor 1 has its own numbers", game == null and get_nodes_in_group("monsters").all(func(m): return m.zone == -1 and m.max_hp() == Levelling.monster_max_hp(m.def)))
	party.add_xp(10, "test")
	check("and its own XP", party.xp == 10)
	check("and saves to the real slot", SaveGame.save(self) == "" and FileAccess.file_exists(SaveGame.path))
	check("a release leaves the level out", FileAccess.get_file_as_string("res://export_presets.cfg").count("levels/gauntlet.gd") == 2)
