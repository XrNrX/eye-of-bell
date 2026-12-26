extends "res://tools/playtest/play_floor_1.gd"
## The player made of code (play_floor_1.gd) on THE GAUNTLET: all six zones, resting and levelling at every camp, a perk of each pair, and back to the
## last camp when the party falls (up to `tries` times). Prints one line of JSON.
##   "$G" --headless --fixed-fps 30 --path . -s tools/playtest/play_gauntlet.gd -- front=monk seed=3 [counters=0] [perks=1] [hp=1:1:1:1:1:1] [damage=...] [start=4] [to=6] [tries=5] [quality=rusted|fine|enchanted] [effect=keen]
## counters=0 takes away the Monk's answering blow; perks=1 picks the second perk of each pair; start=N begins at camp N.
## quality=fine puts that quality on every weapon, book and symbol the party holds, all the way (scripts/quality.gd).

const Gauntlet := preload("res://scripts/debug/gauntlet.gd")
const Config := preload("res://scripts/debug/gauntlet_config.gd")
const Level := preload("res://levels/gauntlet.gd")
const Levelling := preload("res://scripts/levelling.gd")

var game: Node
var falls := []      # The zone of each time the whole party fell.
var by_zone := []    # What each zone's report says when it is done.
var tag := ""
var last_xp := -1
var logged := -1


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	tag = "%s_%s" % [args.get("seed", "0"), OS.get_process_id()]
	var Settings: GDScript = load("res://scripts/settings.gd")
	Settings.path = "user://playtest_%s.cfg" % tag
	Settings.loaded = true
	var SaveGame: GDScript = load("res://scripts/save_game.gd")
	SaveGame.path = "user://playtest_%s.json" % tag
	Config.save_dir = "user://playtest_%s/" % tag
	load("res://scripts/combat_feel_config.gd").get_config().hit_pause_enabled = false
	var PartySetup: GDScript = load("res://scripts/party_setup.gd")
	PartySetup.clear()
	var roles := ["front", "healer", "sneak", "caster"]   # hero_index order, as the ready-made party.
	for i in 4:
		if args.has(roles[i]):
			PartySetup.classes[i] = args[roles[i]]
	await process_frame
	seed(int(args.get("seed", "1")) * 7919)
	CombatRules.seed_rng(int(args.get("seed", "1")) * 104729)
	Gauntlet.start_camp = int(args.get("start", "0"))
	Gauntlet.second_perks = args.get("perks", "0") == "1"
	DungeonMap.use_level(DungeonMap.GAUNTLET_PATH)
	for key in ["hp", "damage"]:   # hp=1:1.2:1.4:1.4:1.5:1.8 tries other numbers than the file's.
		if args.has(key):
			var row := []
			for n in args[key].split(":"):
				row.append(float(n))
			DungeonMap.tuning.set(key, Array(row, TYPE_FLOAT, "", null))
	change_scene_to_file("res://scenes/main.tscn")
	await _hook()
	await _run()
	if over == "":
		over = "stuck: " + place
	var out := {"party": party.members.map(func(m): return m.class_id()), "seed": int(args.get("seed", "1")), "end": over, "place": place,
		"minutes": snappedf(clock / 60.0, 0.1), "fought": int(fought), "level": party.members.map(func(m): return m.level).max(), "xp": party.xp, "potions": potions,
		"said": spoken, "said_by": said_by, "silence": int(quietest), "vow_out": int(vow_out), "falls": falls, "zones": by_zone, "taken": taken,
		"left": _living_in(DungeonMap.tuning.zone_of(player.cell)).map(func(m): return "%s %s" % [m.def.display_name, m.cell]) if over != "stairs" else []}
	print("RUN " + JSON.stringify(out))
	for f in DirAccess.get_files_at(Config.save_dir):
		DirAccess.remove_absolute(Config.save_dir + f)
	DirAccess.remove_absolute(Config.save_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	quit()


## Take hold of the scene now running (again after every reload).
func _hook() -> void:
	for i in 8:
		await process_frame
	party = get_first_node_in_group("party")
	player = get_first_node_in_group("player")
	dungeon = get_first_node_in_group("dungeon")
	camp = get_first_node_in_group("camp")
	game = get_first_node_in_group("gauntlet")
	next_click = clock
	last_hp.clear()
	if int(DungeonMap.flag("gauntlet.camp", 0)) == 0 and clock == 0.0:  # (Later the save keeps the places.)
		for m in party.members:
			if m.class_id() == "spellsword" and m.slot != 1:  # He fights, as on floor 1.
				party.swap_positions(m.slot, 1)
				break
	party.wiped.connect(func(): over = "wiped")
	var events := root.get_node("GameEvents")
	if not events.level_completed.is_connected(_won):
		events.level_completed.connect(_won)
		events.hero_hurt.connect(func(h, amount, _source): _add(taken, _class_of(h), amount))
	if args.get("counters", "1") == "0":
		for m in party.members:
			m.def.counters = false


## A run nothing has died in for ten minutes is stuck.
func _tick() -> void:
	await super()
	if party.xp != last_xp:
		last_xp = party.xp
		longest = clock + 600.0
	if args.has("log") and int(clock) % 30 == 0 and int(clock) != logged:
		logged = int(clock)
		print("%d %s at %s facing %d, HP %.2f, sees %s, doing %s" % [logged, place, player.cell, player.facing, _share(), _seen().map(func(m): return "%s %s %d" % [m.def.display_name, m.cell, m.hp]), over])


func _open(cell: Vector2i) -> bool:
	return super(cell) and not DungeonMap.is_campfire(cell)


func _won() -> void:
	over = "stairs"


func _living_in(zone: int) -> Array:
	return get_nodes_in_group("monsters").filter(func(m): return is_instance_valid(m) and not m.dying and m.hp > 0 and m.zone == zone)


func _run() -> void:
	var tries := int(args.get("tries", "5"))
	var last := int(args.get("to", "6"))
	while true:
		var done := int(DungeonMap.flag("gauntlet.camp", 0))   # Camps behind the party.
		if done > 0 and over == "":
			await _camp(done)
		while over == "" and done < last:
			await _zone(done)
			done += 1
			if over == "" and done < 6:
				await _camp(done)
		if over == "stairs" or (over == "" and done >= last):
			over = "stairs" if last < 6 or over == "stairs" else "stuck: no way to the stairs"
			return
		if over != "wiped":
			return
		falls.append(DungeonMap.tuning.zone_of(player.cell) + 1)
		if falls.size() > tries:
			return
		await create_timer(0.1, true, false, true).timeout
		get_first_node_in_group("game_over").restart_button.pressed.emit()
		over = ""
		await _hook()


## Fight through a zone: everything in it, then everything lying in it, then out by the gate.
## Everything the party holds or carries that can have a quality gets the one asked for (what a zone gave is Plain until the next).
func _sharpen() -> void:
	if not args.has("quality"):
		return
	var Q: GDScript = load("res://scripts/quality.gd")
	for m in party.members:
		for stack in m.hands + m.quick + m.backpack:
			if stack != null:
				stack.def = Q.make(stack.def, args.quality, args.get("effect", ""))


func _zone(z: int) -> void:
	_sharpen()
	var rect: Rect2i = Level.ZONES[z].rect
	var began := clock
	low = 1.0
	var drunk := potions
	place = "zone %d" % (z + 1)
	var rounds := 0
	while over == "" and rounds < 12 and not DungeonMap.has_flag("gauntlet.clear.%d" % (z + 1)):
		rounds += 1
		await _sweep(place, rect)
		for m in _living_in(z):   # One that has wandered out of its zone.
			if over == "" and is_instance_valid(m) and not rect.has_point(m.cell):
				await _go(m.cell, true)
				await _breathe()
		for i in DungeonMap.AMBUSHES.size():
			var a: Dictionary = DungeonMap.AMBUSHES[i]
			if over == "" and DungeonMap.tuning.zone_of(a.trigger) == z and not DungeonMap.has_flag("gauntlet.ambush.%d" % i):
				await _go(a.trigger)
				await _breathe()
		await _wait(1.0)
	if over == "" and not DungeonMap.has_flag("gauntlet.clear.%d" % (z + 1)):
		over = "stuck: %s not cleared" % place
	if over == "":
		await _wait(2.0)   # The gate rises.
		await _sweep(place, rect)
		by_zone.append({"zone": z + 1, "level": party.members[0].level, "seconds": int(clock - began), "deaths": game.report.deaths.filter(func(d): return int(d.zone) == z + 1).size(),
				"dealt": _by_class(game.report.damage[z]), "low": snappedf(low, 0.01), "potions": potions - drunk, "xp": party.xp})
		if args.has("log"):
			print("XP ", party.xp_awards.slice(-14))
	if z == 5 and over == "":
		for y in Level.MAP.size():
			if 4 in Level.MAP[y]:
				await _go(Vector2i(Level.MAP[y].rfind(4), y))
		await _wait(1.0)


func _by_class(row: Dictionary) -> Dictionary:
	var out := {}
	for name in row:
		var who: Array = party.members.filter(func(m): return m.name() == name)
		out[who[0].class_id() if not who.is_empty() else "minions, fire"] = int(row[name])
	return out


## Into the camp: take the level, a perk of the pair, spend the points, rest.
func _camp(n: int) -> void:
	place = "camp %d" % n
	if not await _go(Level.CAMPS[n - 1].stand):
		return
	await _wait(1.0)
	await _rest_here()


func _rest_here() -> void:
	for i in 20:
		if party.camp_refusal() == "" or over != "":
			break
		await _wait(1.0)
	if over != "" or not camp.begin():
		return
	rests += 1
	for m in party.members:
		while party.level_up_ready(m):
			party.level_up(m)
			var options: Array = Levelling.perk_options(m.def, m.level)
			if options.size() > 1:
				party.choose_perk(m, m.level, options[1 if Gauntlet.second_perks else 0].id)
		Gauntlet.spend_points(party, m)
	camp.start_hp.clear()   # The rest climbs from the new numbers.
	for m in party.members:
		camp.start_hp[m] = m.hp
		camp.start_mana[m] = m.mana
	var until := clock + 60.0
	while camp.active and clock < until and over == "":
		camp.screen.visible = false
		camp.points_panel.visible = false
		await _tick()


## A bedroll it does not have: a level this long is walked back to the last camp instead.
func _rest() -> bool:
	var n := int(DungeonMap.flag("gauntlet.camp", 0))
	if n == 0 or over != "" or place.begins_with("camp") or not _seen().is_empty():
		return false
	var was := place
	place = "camp %d" % n    # (So that a fight on the way does not send it back again.)
	if await _go(Level.CAMPS[n - 1].stand):
		await _rest_here()
	place = was
	return true
