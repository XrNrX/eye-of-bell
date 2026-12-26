extends Node
## RUNS THE GAUNTLET (levels/gauntlet.gd, a playtest level; debug builds only). game_view.gd adds one while that level is in use. It:
## - opens a zone's gate once nothing in the zone lives and its ambushes have sprung (run flag gauntlet.clear.<zone 1-6>, a PUZZLES entry does the rest)
## - springs the ambushes of zone 4 (the simple stand-in the test room uses: the real ambush system is not built)
## - at a camp raises the fallen (their missed levels wait for them, XP being the whole party's) and, the first time the party walks in, saves the run
##   to its own file, camp_<n>.json, BEFORE any level or perk is taken: load it to try the other perk
## - can start a run at any camp with a party levelled and equipped to match (start_camp, set by gauntlet_menu.gd)
## - keeps the report (time, deaths, damage, perks, abilities never used), shows it at the stairs and writes it to a file
## The report lives in the run flag gauntlet.report (JSON), so it is saved and loaded with the run.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Levelling := preload("res://scripts/levelling.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const Puzzles := preload("res://scripts/puzzles.gd")
const Events := preload("res://scripts/game_events.gd")
const ItemDef := preload("res://scripts/item_def.gd")
const ItemStack := preload("res://scripts/item_stack.gd")
const Config := preload("res://scripts/debug/gauntlet_config.gd")
const MENU_SCENE := "res://scenes/main_menu.tscn"
const LOOK_EVERY := 0.2   # Seconds between looks at who is still alive.

static var start_camp := 0        # 1 to 5: begin the next run there. Used up by the run.
static var second_perks := false  # Its earlier perks: the second of each pair, not the first.
static var carried := {}          # Deaths, wipes and time of a run begun again from the very start.

var party: Node
var player: Node
var dungeon: Node
var report := {}
var ambushed := []    # The monsters of each ambush still being fought.
var look_wait := 0.0
var running := false
var report_file := ""  # Where the last report went.
var page: CanvasLayer


func _ready() -> void:
	add_to_group("gauntlet")
	await get_tree().process_frame   # A save being loaded is put on at the end of the first frame.
	await get_tree().process_frame
	party = get_tree().get_first_node_in_group("party")
	player = get_tree().get_first_node_in_group("player")
	dungeon = get_tree().get_first_node_in_group("dungeon")
	if party == null or player == null or dungeon == null or DungeonMap.level_id != DungeonMap.GAUNTLET_PATH:
		return
	var saved = JSON.parse_string(DungeonMap.flag("gauntlet.report")) if DungeonMap.has_flag("gauntlet.report") else null
	report = saved if saved is Dictionary else _new_report()
	var bus := get_node("/root/GameEvents")
	bus.monster_hurt.connect(_on_monster_hurt)
	bus.hero_died.connect(func(hero): report.deaths.append({"hero": _name_of(hero), "zone": _zone() + 1}))
	bus.ability_used.connect(func(hero, spell): _use(hero, spell.display_name))
	bus.rage_full.connect(func(hero): _use(hero, "Rage"))
	bus.party_moved.connect(_on_party_moved)
	bus.level_completed.connect(_finish)
	party.wiped.connect(_on_wiped)
	if start_camp > 0 and not saved is Dictionary:
		_begin_at(start_camp)
	start_camp = 0
	running = true


func _new_report() -> Dictionary:
	var out := {"began_at_camp": start_camp, "zone_seconds": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "camp_seconds": 0.0, "deaths": [], "wipes": 0,
			"damage": [{}, {}, {}, {}, {}, {}], "used": {}}
	for key in carried:
		out[key] = carried[key]
	carried = {}
	return out


func _zone() -> int:
	return DungeonMap.tuning.zone_of(DungeonMap.player_cell)


## The camp (1 to 5) this tile is in, or 0.
static func camp_at(cell: Vector2i) -> int:
	var camps: Array = load(Config.LEVEL).CAMPS
	for i in camps.size():
		if camps[i].rect.has_point(cell):
			return i + 1
	return 0


func _name_of(hero: int) -> String:
	var m = party.member_by_hero(hero)
	return m.name() if m != null else "Minions and fire"


func _process(delta: float) -> void:
	if not running:
		return
	if party.camping or camp_at(DungeonMap.player_cell) > 0:
		report.camp_seconds += delta
	else:
		report.zone_seconds[_zone()] += delta
	look_wait -= delta
	if look_wait <= 0.0:
		look_wait = LOOK_EVERY
		look()


## Whatever is due: an ambush beaten, a zone cleared, a camp reached.
func look() -> void:
	for group in ambushed.duplicate():
		if not group.any(_lives):
			ambushed.erase(group)
			get_tree().call_group("banter", "set_quiet", "ambush", false)
			get_tree().call_group("banter", "event", "ambush_over", {})
			Events.send(get_tree(), "ambush_survived", ["gauntlet"])
	for zone in 6:
		if not DungeonMap.has_flag("gauntlet.clear.%d" % (zone + 1)) and zone_is_clear(zone):
			DungeonMap.set_flag("gauntlet.clear.%d" % (zone + 1))
			Puzzles.check(dungeon)
	var camp := camp_at(DungeonMap.player_cell)
	if camp > 0 and not party.fight.in_fight and not party.is_wiped():
		_raise_the_fallen()
		if camp > int(DungeonMap.flag("gauntlet.camp", 0)):
			_reach_camp(camp)


func _lives(monster) -> bool:
	return is_instance_valid(monster) and not monster.dying and monster.hp > 0


## Nothing that belongs to the zone lives, wherever it has wandered or been lured to, and nothing is still to come.
func zone_is_clear(zone: int) -> bool:
	for i in DungeonMap.AMBUSHES.size():
		if DungeonMap.tuning.zone_of(DungeonMap.AMBUSHES[i].trigger) == zone and not DungeonMap.has_flag("gauntlet.ambush.%d" % i):
			return false
	return not get_tree().get_nodes_in_group("monsters").any(func(m): return _lives(m) and m.zone == zone)


# --- Ambushes ----------------------------------------------------------------------------------------------------------------------

func _on_party_moved(cell: Vector2i) -> void:
	for i in DungeonMap.AMBUSHES.size():
		if DungeonMap.AMBUSHES[i].trigger == cell and not DungeonMap.has_flag("gauntlet.ambush.%d" % i):
			_spring(i)
	_gate_hint(cell)


## Beside a gate that is still shut: which way what is left of its zone lies (one may have wandered off, or been lured).
func _gate_hint(cell: Vector2i) -> void:
	var zone := int(DungeonMap.flag("gauntlet.camp", 0))
	if zone > 5 or zone_is_clear(zone) or party.fight.in_fight:
		return
	var gate = DungeonMap.DOOR_IDS.find_key("gate_%d" % (zone + 1))
	if gate == null or absi(gate.x - cell.x) + absi(gate.y - cell.y) != 1:
		return
	var left := get_tree().get_nodes_in_group("monsters").filter(func(m): return _lives(m) and m.zone == zone)
	if left.is_empty():
		get_tree().call_group("hud", "show_message", "The gate holds. Not every path is walked.")
		return
	left.sort_custom(func(a, b): return (a.cell - cell).length_squared() < (b.cell - cell).length_squared())
	var way: Vector2i = left[0].cell - cell
	var side: String = ("east" if way.x > 0 else "west") if absi(way.x) >= absi(way.y) else ("south" if way.y > 0 else "north")
	get_tree().call_group("hud", "show_message", "The gate holds. Something lives, %s." % side)


func _spring(i: int) -> void:
	var group := []
	for entry in DungeonMap.AMBUSHES[i].monsters:
		group.append(dungeon.spawn_monster(load(entry.def), _free_tile(entry.cell)))
	DungeonMap.set_flag("gauntlet.ambush.%d" % i)
	ambushed.append(group)
	get_tree().call_group("hud", "show_message", DungeonMap.AMBUSHES[i].text)
	get_tree().call_group("banter", "set_quiet", "ambush", true)
	get_tree().call_group("banter", "event", "ambush_started", {"warned": false})


## This tile, or the nearest one nobody stands on.
func _free_tile(cell: Vector2i) -> Vector2i:
	var queue := [cell]
	var seen := {cell: true}
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if not DungeonMap.is_occupied(c) and c != DungeonMap.player_cell:
			return c
		for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]:
			if not seen.has(c + d) and not DungeonMap.is_blocked(c + d):
				seen[c + d] = true
				queue.append(c + d)
	return cell


# --- Camps -------------------------------------------------------------------------------------------------------------------------

## A camp brings the dead back whole (this level only). Levels they missed wait for them like everyone's: XP is the party's.
func _raise_the_fallen() -> void:
	for m in party.fallen():
		party.heal(m, party.stats(m).max_hp, "revive", true)
		party.revived.emit(m.slot, false)
		Events.send(get_tree(), "hero_revived", [m.hero_index, false])
		get_tree().call_group("hud", "show_message", "%s wakes by the fire." % m.name())


func _reach_camp(camp: int) -> void:
	DungeonMap.set_flag("gauntlet.camp", camp)
	report["camp_%d" % camp] = {"xp": party.xp, "level": party.earned_level()}
	DirAccess.make_dir_recursive_absolute(Config.save_dir)
	write_report("latest")
	DungeonMap.set_flag("gauntlet.report", JSON.stringify(report))
	var error := SaveGame.save_to(get_tree(), Config.camp_file(camp))
	get_tree().call_group("audio", "play", "save")
	get_tree().call_group("hud", "show_message", "Camp %d. Game saved." % camp if error == "" else error)


# --- Starting at a camp ------------------------------------------------------------------------------------------------------------

func _begin_at(camp: int) -> void:
	dungeon.settled = false   # No puzzle news while the way here is laid out.
	for m in get_tree().get_nodes_in_group("monsters"):
		if m.zone < camp:
			m.free()
	for i in DungeonMap.AMBUSHES.size():
		if DungeonMap.tuning.zone_of(DungeonMap.AMBUSHES[i].trigger) < camp:
			DungeonMap.set_flag("gauntlet.ambush.%d" % i)
	for zone in camp:
		DungeonMap.set_flag("gauntlet.clear.%d" % (zone + 1))
		DungeonMap.puzzles_done["gauntlet_%d" % (zone + 1)] = true
		DungeonMap.puzzle_doors["gate_%d" % (zone + 1)] = true
		DungeonMap.clear_zone("gauntlet_%d" % (zone + 1))
	get_tree().call_group("curse_zones", "zones_changed")
	dungeon.settled = true
	dungeon.refresh()
	party.xp = DungeonMap.tuning.xp_at_camp(camp)
	for m in party.members:
		_raise_hero(m, Config.CAMP_LEVELS[camp - 1] - 1)
	_outfit(camp)
	for m in party.members:
		m.hp = party.stats(m).max_hp
		m.mana = float(party.stats(m).max_mana)
		party.hp_changed.emit(m.slot)
	DungeonMap.set_flag("gauntlet.camp", camp - 1)   # The look that follows finds the party at the next one, and saves.
	var spot: Dictionary = load(Config.LEVEL).CAMPS[camp - 1]
	player.restore(spot.stand, spot.facing)


## Every level up to this one, earlier perks picked, points spent on what the class is for: three to its first key score, two to its second, and
## Constitution once one of those is full.
func _raise_hero(m, level: int) -> void:
	party._set_level(m, level)
	for l in range(1, level + 1):
		var options: Array = Levelling.perk_options(m.def, l)
		if options.size() > 1:
			party.choose_perk(m, l, options[1 if second_perks else 0].id)
	spend_points(party, m)


static func spend_points(the_party: Node, m) -> void:
	var first: String = m.def.key_scores[0]
	var second: String = m.def.key_scores[1]
	for want in [[first, ceili(m.points * 0.6)], [second, m.points], [first, m.points], ["constitution", m.points], ["dexterity", m.points]]:
		var n: int = mini(mini(want[1], m.points), Levelling.score_cap(m.start, want[0]) - int(m.base.get(want[0])))
		if n > 0:
			the_party.allocate(m, {want[0]: n})


## The gear of the zones behind the party: all the arms, armour and arrows, and half of what gets eaten and drunk.
func _outfit(camp: int) -> void:
	var spare := []
	for cell in dungeon.items.keys():
		if DungeonMap.tuning.zone_of(cell) >= camp:
			continue
		for stack in dungeon.pile_at(cell):
			if stack.def.type in [ItemDef.Type.CONSUMABLE, ItemDef.Type.LIGHT]:
				stack.count = ceili(stack.count / 2.0)
			hand_out(party, stack)
			if stack.count > 0:
				spare.append(stack)
		dungeon.set_pile(cell, [])
	for stack in spare:   # Every pack is full: it waits by the fire.
		dungeon.place_item(load(Config.LEVEL).CAMPS[camp - 1].rect.position, stack)


## Give this to whoever makes best use of it: worn or wielded if it beats what they have, else into a pack.
static func hand_out(the_party: Node, stack: RefCounted) -> void:
	var def: Resource = stack.def
	var order: Array = the_party.members.duplicate()
	if def.type == ItemDef.Type.AMMO or def.ammo != null or def.holds_ammo != null:
		order.sort_custom(func(a, _b): return a.def.role == "sneak")
	for m in order:
		if not the_party.can_equip(m, def):
			continue
		var old = null
		if def.type == ItemDef.Type.ARMOUR and (m.armour == null or def.defence_bonus > m.armour.def.defence_bonus):
			old = m.armour
			m.armour = stack.take_one()
		elif def.type == ItemDef.Type.SHIELD and m.def.role == "front" and (m.hands[1] == null or m.hands[1].def.type != ItemDef.Type.SHIELD):
			old = m.hands[1]
			m.hands[1] = stack.take_one()
		elif def.type == ItemDef.Type.WEAPON and def.melee and def.ammo == null and m.def.role == "front" and _worth(def) > (_worth(m.hands[0].def) if m.hands[0] != null else (m.def.damage_min + m.def.damage_max) / 2.0) + 0.2:
			old = m.hands[0]
			m.hands[0] = stack.take_one()
		elif def.type == ItemDef.Type.WEAPON and def.ammo != null and m.def.role == "sneak" and def.shot_damage_max > (m.hands[0].def.shot_damage_max if m.hands[0] != null else 0):
			old = m.hands[0]
			m.hands[0] = stack.take_one()
		else:
			continue
		if old != null:
			hand_out(the_party, old)
		if stack.count <= 0:
			return
	for m in order:
		the_party.pack_into(m, stack)
		if stack.count <= 0:
			return


static func _worth(def: Resource) -> float:
	var blow: Vector2i = load("res://scripts/quality.gd").scale(def.damage_min, def.damage_max, def)
	return (blow.x + blow.y) / 2.0 * (1.0 + 0.08 * def.attack_bonus)


# --- Defeat ------------------------------------------------------------------------------------------------------------------------

func _on_wiped() -> void:
	report.wipes += 1
	var screen := get_tree().get_first_node_in_group("game_over")
	if screen == null:
		return
	var camp := int(DungeonMap.flag("gauntlet.camp", 0))
	var button: Button = screen.restart_button
	button.text = "BACK TO CAMP %d" % camp if camp > 0 else "START AGAIN"
	for link in button.pressed.get_connections():
		button.pressed.disconnect(link.callable)
	button.pressed.connect(retry)


## Back to the last camp's save (or the very start), with the deaths and the time of this try kept in the report.
func retry() -> void:
	var kept := {}
	for key in ["zone_seconds", "camp_seconds", "deaths", "wipes", "damage", "used"]:
		kept[key] = report[key]
	var camp := int(DungeonMap.flag("gauntlet.camp", 0))
	get_tree().paused = false
	if camp == 0:
		carried = kept
		get_tree().reload_current_scene()
		return
	var file := Config.camp_file(camp)
	var data = JSON.parse_string(FileAccess.get_file_as_string(file))
	if data is Dictionary and data.get("flags") is Dictionary:
		var old = JSON.parse_string(str(data.flags.get("gauntlet.report", "")))
		if old is Dictionary:
			old.merge(kept, true)
			data.flags["gauntlet.report"] = JSON.stringify(old)
			var f := FileAccess.open(file, FileAccess.WRITE)
			f.store_string(JSON.stringify(data, "\t"))
			f.close()
	var error := SaveGame.load_game(get_tree(), file)
	if error != "":
		get_tree().change_scene_to_file(MENU_SCENE)


# --- The report --------------------------------------------------------------------------------------------------------------------

func _on_monster_hurt(_monster: Node, amount: int, by: int) -> void:
	var row: Dictionary = report.damage[_zone()]
	var who := _name_of(by)
	row[who] = int(row.get(who, 0)) + amount


func _use(hero: int, ability: String) -> void:
	var name := _name_of(hero)
	if not report.used.has(name):
		report.used[name] = {}
	report.used[name][ability] = int(report.used[name].get(ability, 0)) + 1


## Everything this hero could have cast: their class's abilities and the spells of the books and symbols they carry.
func abilities_of(m) -> Array:
	var out: Array = party.abilities_of(m).map(func(s): return s.display_name)
	for stack in m.hands + m.quick + m.backpack:
		if stack != null and stack.def.type == ItemDef.Type.FOCUS and stack.def.magic == m.def.magic and m.base.max_mana > 0:
			for s in stack.def.spell_list():
				if not s.display_name in out:
					out.append(s.display_name)
	if m.def.rages:
		out.append("Rage")
	return out


func never_used(m) -> Array:
	return abilities_of(m).filter(func(a): return not report.used.get(m.name(), {}).has(a))


static func _clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func report_text() -> String:
	var zones: Array = load(Config.LEVEL).ZONES
	var lines := ["Party: " + ", ".join(party.members.map(func(m): return "%s (%s %d)" % [m.name(), m.def.display_name, m.level]))]
	if int(report.began_at_camp) > 0:
		lines.append("Started at camp %d." % int(report.began_at_camp))
	lines.append("\nTIME, DEATHS AND DAMAGE BY ZONE")
	var totals := {}
	for z in 6:
		var row: Dictionary = report.damage[z]
		var dead: Array = report.deaths.filter(func(d): return int(d.zone) == z + 1).map(func(d): return d.hero)
		if report.zone_seconds[z] <= 0.0:
			continue
		lines.append("%d %s: %s, %d %s%s" % [z + 1, zones[z].name.capitalize(), _clock(report.zone_seconds[z]), dead.size(), "death" if dead.size() == 1 else "deaths",
				" (%s)" % ", ".join(dead) if not dead.is_empty() else ""])
		lines.append("   " + _shares(row))
		for who in row:
			totals[who] = int(totals.get(who, 0)) + int(row[who])
	lines.append("Camps: %s. Times the whole party fell: %d." % [_clock(report.camp_seconds), int(report.wipes)])
	lines.append("\nDAMAGE BY HERO, ALL ZONES")
	lines.append("   " + _shares(totals))
	lines.append("\nPERKS PICKED")
	for m in party.members:
		lines.append("%s: %s" % [m.name(), ", ".join(party.perks_of(m).map(func(p): return "%s (%d)" % [p.display_name, p.level])) if not party.perks_of(m).is_empty() else "none yet"])
	lines.append("\nABILITIES NEVER USED")
	for m in party.members:
		var idle := never_used(m)
		if not abilities_of(m).is_empty():
			lines.append("%s: %s" % [m.name(), ", ".join(idle) if not idle.is_empty() else "used them all"])
	return "\n".join(lines)


static func _shares(row: Dictionary) -> String:
	var every: int = maxi(1, row.values().reduce(func(a, b): return a + int(b), 0))
	var names: Array = row.keys()
	names.sort_custom(func(a, b): return row[a] > row[b])
	return ", ".join(names.map(func(n): return "%s %d (%d%%)" % [n, int(row[n]), roundi(100.0 * int(row[n]) / every)])) if not names.is_empty() else "no damage done"


## Write the report as text, and the same numbers as JSON beside it. Returns the text file's full path.
func write_report(name: String) -> String:
	DirAccess.make_dir_recursive_absolute(Config.save_dir)
	var file := Config.save_dir + "report_%s" % name
	var f := FileAccess.open(file + ".txt", FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string("THE GAUNTLET, %s\n\n%s\n" % [Time.get_datetime_string_from_system(false, true), report_text()])
	f.close()
	var data := report.duplicate(true)
	data["party"] = party.members.map(func(m): return {"name": m.name(), "class": m.class_id(), "level": m.level,
			"perks": party.perks_of(m).map(func(p): return p.id), "never_used": never_used(m)})
	f = FileAccess.open(file + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return ProjectSettings.globalize_path(file + ".txt")


## The stairs: the report over the usual end screen, and into a file of its own.
func _finish() -> void:
	running = false
	report_file = write_report(Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_"))
	page = load("res://scripts/debug/gauntlet_menu.gd").report_page(report_text(), report_file)
	add_child(page)
