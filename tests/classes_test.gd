extends SceneTree
## The classes (roadmap Phase C): every class in data/classes.tres is whole, the party screen's arrows step through a role's
## classes, and a party of each new class plays, levels, saves, loads and restarts as itself.
## Run:  timeout 200 "$G" --headless --path . -s tests/classes_test.gd   (exits non-zero on any failure)

const Settings := preload("res://scripts/settings.gd")
const Levelling := preload("res://scripts/levelling.gd")
const ClassList := preload("res://scripts/class_list.gd")
const PartySetup := preload("res://scripts/party_setup.gd")
const PartyScreen := preload("res://scripts/party_screen.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const LevelUpScreen := preload("res://scripts/level_up_screen.gd")
const MAIN := "res://scenes/main.tscn"
const READY_MADE := ["fighter", "cleric", "thief", "mage"]
const NEW := [["barbarian", "druid", "ranger", "necromancer"], ["monk", "paladin", "bard", "spellsword"]]
## docs/design/new_classes_plan.md section 3: HP, attack, defence, speed, fists, mana, crit, held crit.
const LEVEL_1 := {
	"fighter": [30, 4, 4, 3, 1, 6, 0, 5, 10], "barbarian": [40, 4, 2, 3, 2, 7, 0, 5, 10], "monk": [24, 4, 5, 4, 2, 7, 0, 10, 15],
	"cleric": [24, 3, 3, 2, 2, 6, 10, 3, 8], "druid": [22, 2, 2, 2, 1, 6, 10, 3, 8], "paladin": [28, 4, 4, 2, 1, 6, 6, 4, 10],
	"thief": [18, 3, 2, 4, 1, 6, 0, 14, 25], "ranger": [20, 3, 2, 3, 1, 6, 0, 11, 15], "bard": [18, 2, 2, 3, 1, 4, 10, 4, 8],
	"mage": [14, 1, 1, 2, 1, 4, 12, 3, 8], "necromancer": [16, 1, 1, 2, 1, 4, 12, 3, 8], "spellsword": [22, 3, 3, 3, 2, 6, 6, 5, 10]}
## Who can't use what, of the items a class is refused.
const REFUSED := {
	"spellbook": ["fighter", "barbarian", "monk", "cleric", "druid", "paladin", "thief", "ranger", "bard", "necromancer", "spellsword"],
	"holy_symbol": ["fighter", "barbarian", "monk", "druid", "paladin", "thief", "ranger", "bard", "mage", "necromancer", "spellsword"],
	"shield": ["barbarian", "monk", "cleric", "druid", "thief", "ranger", "bard", "mage", "necromancer", "spellsword"],
	"buckler": ["fighter", "barbarian", "paladin", "monk", "cleric", "druid", "mage", "necromancer", "spellsword"],
	"tower_shield": ["barbarian", "monk", "cleric", "druid", "thief", "ranger", "bard", "mage", "necromancer", "spellsword"],
	"leather_armour": ["monk", "mage", "necromancer"],
	"spear": ["monk", "mage", "necromancer"],
	"greatsword": ["cleric", "druid", "monk", "thief", "ranger", "bard", "mage", "necromancer"],
	"great_axe": ["paladin", "cleric", "druid", "monk", "thief", "ranger", "bard", "mage", "necromancer", "spellsword"],
	"rapier": ["barbarian", "paladin", "cleric", "druid", "monk", "mage", "necromancer"],
	"throwing_axe": ["cleric", "druid", "monk", "bard", "mage", "necromancer", "spellsword"],
	"crossbow": ["barbarian", "druid", "monk", "mage", "necromancer"],
	"quarterstaff": ["fighter", "barbarian", "paladin", "cleric", "monk", "thief", "ranger", "bard", "spellsword"],
	"leather_cap": ["monk", "mage", "necromancer"],
	"iron_helm": ["monk", "cleric", "druid", "thief", "ranger", "bard", "mage", "necromancer", "spellsword"],
	"hood": [],
	"studded_leather": ["monk", "mage", "necromancer"],
	"chainmail": ["druid", "monk", "thief", "ranger", "bard", "mage", "necromancer", "spellsword"],
	"plate_armour": ["barbarian", "cleric", "druid", "monk", "thief", "ranger", "bard", "mage", "necromancer", "spellsword"],
	"warded_robes": ["fighter", "barbarian", "monk", "paladin", "thief", "ranger", "bard", "spellsword"],
	"threadbare_robes": ["fighter", "barbarian", "monk", "paladin", "thief", "ranger", "bard", "spellsword"],
	"azure_brand": ["monk", "cleric", "druid", "mage", "necromancer"]}
var fails := 0


func check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		fails += 1


func _init() -> void:
	Settings.path = "user://classes_test.cfg"  # Never the player's own settings or save.
	SaveGame.path = "user://classes_test_save.json"
	Settings.mark_hint("intro_played")
	await process_frame
	_check_data()
	await _check_screen()
	for four in NEW:
		await _check_party(four)
	await _check_older_save()
	_check_rules()
	print("\n%d failed" % fails)
	for path in [Settings.path, SaveGame.path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(fails)


func _check_data() -> void:
	var classes: Array = load(ClassList.PATH).classes
	check("twelve classes, three to a role", classes.size() == 12 and ClassList.ROLES.all(func(r): return ClassList.offered(r, true).size() == 3))
	check("the first of each role is the ready-made hero", ClassList.ROLES.map(func(r): return ClassList.offered(r, true)[0].class_id) == READY_MADE)
	check("a release export offers only finished classes", ClassList.ROLES.all(func(r): return ClassList.offered(r, false).all(func(d): return not d.unfinished))
			and ClassList.ROLES.all(func(r): return ClassList.offered(r, false).size() >= 1))
	for def in classes:
		var s = load("res://scripts/hero_editor.gd").numbers(def, Levelling.class_scores(def))
		var crit: int = load("res://scripts/combat_rules.gd").crit_chance(s)
		check("%s: level 1 as planned" % def.class_id, LEVEL_1[def.class_id] == [s.max_hp, s.attack, s.defence, s.speed, s.damage_min, s.damage_max, s.max_mana, crit, s.helpless_crit])
		check("%s: a portrait of its own" % def.class_id, ["", "_hurt", "_dead"].all(func(s): return load("res://art/portraits/%s/portrait%s.png" % [def.class_id, s]) == def.get("portrait" + s)))
		check("%s: portraits, a line and names" % def.class_id, def.portrait != null and def.portrait_hurt != null and def.portrait_dead != null and def.summary != ""
				and def.random_names.size() == 8 and Array(def.random_names).all(func(n): return PartySetup.clean_name(n) == n and n != def.hero_name))
		check("%s: key and odd scores" % def.class_id, def.key_scores.size() == 2 and not def.odd_scores.is_empty()
				and Array(def.key_scores).all(func(k): return k in Levelling.SCORES and not k in def.odd_scores)
				and Array(def.odd_scores).all(func(k): return k in Levelling.SCORES) and int(def.get(def.key_scores[0])) >= Levelling.KEY_SCORE_MIN)
		if def.role == "healer":
			var kit := PartyScreen.starting_kit(def).map(func(k): return [k.def.resource_path.get_file(), k.count])
			check("%s: a torch and two candles, like any healer" % def.class_id, ["torch.tres", 1] in kit and ["candle.tres", 2] in kit)
	check("a Bard's Charisma is mana and music", Levelling.score_gains("charisma", 3, Levelling.SONG) == {"mana": 2, "song": 1}
			and Levelling.next_step("charisma", 2, false, Levelling.SONG) == "Next: +5% song power" and Levelling.score_gains("charisma", 3, 0) == {"charm": 3})
	check("nobody else gets anything from a Bard's scores", Levelling.score_gains("wisdom", 3, Levelling.SONG).is_empty() and Levelling.score_gains("intelligence", 3, Levelling.SONG).is_empty())


func _check_screen() -> void:
	change_scene_to_file("res://scenes/party_screen.tscn")
	await _settle()
	var screen: Node = current_scene
	screen.scores[0] = {"strength": 12, "dexterity": 12, "constitution": 12, "intelligence": 12, "wisdom": 12, "charisma": 12}
	screen.names[0] = "Greer"
	screen.looks[0] = 1
	await _click(_arrow(screen, 0, ">"))
	check("an arrow changes the class and opens nothing", screen.defs[0].class_id == "barbarian" and not screen.editor.visible and screen.press_pos == -1)
	check("the new class brings its own name, portrait and scores", screen.names[0] == "" and screen.looks[0] == 0 and screen.scores[0] == Levelling.class_scores(screen.defs[0]))
	check("PLAY stays lit", root.gui_get_focus_owner() == screen.play_button)
	await _click(_arrow(screen, 0, "<"))
	await _click(_arrow(screen, 0, "<"))
	check("they go round the other way too", screen.defs[0].class_id == "monk")
	await _click(_arrow(screen, 0, ">"))
	check("and come back to the first", screen.defs[0].class_id == "fighter")
	for role in 4:
		for i in 3:
			screen.step_class(role, 1)
			var card: Control = screen.cards[role]
			await process_frame
			var arrows := card.get_children().filter(func(c): return c is Button)
			check("%s: the arrows are small, with the class between them" % screen.defs[role].class_id, arrows.size() == 2
					and arrows.all(func(b): return b.size == Vector2(18, 14)))
			for l in card.get_children():
				if l is Label and l.text == screen.defs[role].display_name:
					check("%s: its name fits between them" % l.text, l.position.x >= arrows[0].get_rect().end.x and l.get_rect().end.x <= arrows[1].position.x)
			for child in card.get_children():
				var needed: Rect2 = child.get_rect()
				if child is Label:
					needed.size = needed.size.max(child.get_minimum_size())
				if not Rect2(Vector2.ZERO, card.size).encloses(needed) or (child is Label and child.get_minimum_size().y > 20.0):
					check("%s: %s fits its card" % [screen.defs[role].class_id, child.get("text")], false)
	check("every class's card was looked at", true)
	# The hero editor on a class that sings, and one standing in with another's picture.
	screen.step_class(2, 2)
	screen.edit(2)
	check("the editor shows the Bard's songs and only their one picture", screen.editor.number_rows.magic.name.text == "Songs" and not screen.editor.look_buttons[0].visible)
	screen.editor.close()
	for hero in 4:
		while screen.defs[hero].class_id != NEW[0][hero]:
			screen.step_class(hero, 1)
	var last: Resource = load("res://data/party/paladin.tres")  # (Every class is built now: one plays the unfinished for a moment.)
	last.unfinished = true
	screen.step_class(1, 1)
	check("an unfinished class is greyed and says so", screen.cards[1].get_children().any(func(c): return c is TextureRect and c.modulate == PartyScreen.UNFINISHED)
			and screen.cards[1].get_children().any(func(c): return c is Label and c.text.begins_with("Not finished yet")))
	check("nobody can start with one", screen.play_button.disabled)
	screen._play()
	await _settle()
	check("not even with a stray press", current_scene == screen)
	last.unfinished = false
	screen.step_class(1, 1)
	check("back to a finished class, PLAY lights again", screen.defs[1].class_id == "cleric" and not screen.play_button.disabled)
	screen.swap(0, 1)
	screen.play_button.pressed.emit()
	await _settle()
	var party := get_first_node_in_group("party")
	check("PLAY starts with the classes chosen, in the chosen order", _ids(party) == ["cleric", "barbarian", "ranger", "necromancer"])
	check("the choice waits for a restart", PartySetup.classes == {0: "barbarian", 2: "ranger", 3: "necromancer"})


func _check_party(four: Array) -> void:
	PartySetup.clear()
	for i in 4:
		PartySetup.classes[i] = four[i]
	change_scene_to_file(MAIN)
	await _settle()
	var party := get_first_node_in_group("party")
	check("%s start the run" % ", ".join(four), _ids(party) == four and party.members.all(func(m): return m.hp == m.def.max_hp and int(m.mana) == m.def.max_mana and m.name() == m.def.hero_name))
	for m in party.members:
		for item in REFUSED:
			var def: Resource = load("res://data/items/%s.tres" % item)
			check("%s and the %s" % [m.class_id(), item], party.can_equip(m, def) == (not m.class_id() in REFUSED[item]))
		for stack in m.hands:
			if stack != null:
				check("%s can use what they start with (%s)" % [m.class_id(), stack.def.display_name], party.can_equip(m, stack.def))
	for m in party.members:
		if m.class_id() == "ranger":
			check("the Ranger's quiver holds 12 arrows, and the bow finds them", m.hands[1].loaded == 12 and m.hands[1].count == 1 and party.ammo_left(m, load("res://data/items/arrow.tres")) == 12)
	# Twenty levels, each shown on the level-up page; no perks until each class is built.
	var before: Array = party.members.map(func(m): return LevelUpScreen.snapshot(party, m))
	party.add_xp(Levelling.CURVE[-1], "test")
	party.apply_waiting_levels()
	for i in 4:
		var m = party.members[i]
		var shown: Dictionary = LevelUpScreen.gather(party, m, before[i], 1, "")
		var hp: int = m.def.max_hp + 19 * m.def.gains_each.max_hp
		check("%s at level 20: %d HP" % [m.class_id(), hp], m.level == 20 and party.stats(m).max_hp == hp and shown.rows[0].new == hp)
	for m in party.members:
		if m.class_id() == "monk":
			check("a level 20 Monk's fists do 7 to 17", m.base.damage_min == 7 and m.base.damage_max == 17)
		if m.class_id() == "bard":
			m.points = 6
			var mana: int = party.stats(m).max_mana
			party.allocate(m, {"charisma": 6})
			var s = party.stats(m)
			check("a Bard's Charisma: 4 mana, 10% stronger songs, no charm", s.max_mana == mana + 4 and s.song_bonus == 10 and s.charm == 0)
	# Every panel and sheet copes with them.
	var inventory := get_first_node_in_group("inventory")
	var page: Node = load("res://scenes/level_up_screen.tscn").instantiate()
	party.get_parent().add_child(page)
	await process_frame
	for i in 4:
		inventory.show_screen(i, true)
		await process_frame
		if party.members[i].class_id() == "bard":
			check("the Bard's details show his songs", inventory.details.rows.songs.value.text == "+10%")
		page.open_points(party, party.members[i])
		await process_frame
		check("%s: the numbers fit their paper on the points page" % party.members[i].class_id(), page.points_cards[1].get_global_rect().encloses(page.points.derived_box.get_global_rect()))
		page.visible = false
	page.queue_free()
	inventory.hide_screen()
	# Saved, loaded over the ready-made four, and started again.
	check("the game saves", SaveGame.save(self) == "")
	PartySetup.clear()
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _settle()
	check("the save loads", SaveGame.load_game(self) == "")
	await _settle()
	party = get_first_node_in_group("party")
	check("the save brings back its classes", _ids(party) == four and party.members.all(func(m): return m.level == 20 and m.portrait() == m.def.portrait))
	reload_current_scene()
	await _settle()
	party = get_first_node_in_group("party")
	check("Restart starts with them again, fresh", _ids(party) == four and party.members.all(func(m): return m.level == 1 and m.hp == m.def.max_hp))


## A save with no classes is the ready-made four, even over another party; one with a class nobody knows is refused.
## The Barbarian's refusals and the Monk's bare hands, called with a party that has them in positions 0 (rules, not looks).
func _check_rules() -> void:
	var party := get_first_node_in_group("party")
	var m = party.members[0]
	var was: Resource = m.def
	m.def = load("res://data/party/barbarian.tres")
	m.hp = 5
	for file in ["healing_potion", "scroll_holy_light"]:
		var r: Dictionary = party.use_item(0, load("res://data/items/%s.tres" % file))
		check("the Barbarian refuses the %s: %s" % [file, r.message], not r.used and "won't" in r.message and r.message.length() <= 55 and m.hp == 5)
	m.hp = 5
	var banter := get_first_node_in_group("banter")
	var caster = party.members[3]
	var caster_was: Resource = caster.def
	for reader in ["mage", "bard", "spellsword"]:
		caster.def = ClassList.find(reader)
		banter.reset_timers()
		var said := {}
		for i in 40:
			banter.reset_timers()
			for line in banter.event("scroll_read", {"actor": reader}):
				said[line] = true
		check("he has two things to say to a %s with a scroll %s" % [reader, said.keys()], said.size() == 2 and said.keys().all(func(l): return l.begins_with("Hrolf: ")))
	caster.def = caster_was
	check("but eats", party.use_item(0, load("res://data/items/stale_bread.tres")).used)
	# The Bard's pairs: one half never speaks without the other.
	var others := {"cleric": party.members[1], "bard": party.members[2]}
	var were := [others.cleric.def, others.bard.def]
	for foil in ["cleric", "paladin"]:
		others.cleric.def = ClassList.find(foil)
		var heard := {}
		for with_bard in [false, true]:
			others.bard.def = ClassList.find("bard" if with_bard else "thief")
			heard[with_bard] = {}
			for i in 80:
				banter.reset_timers()
				for line in banter.event("song_started", {"actor": "bard", "song": "marching"}):
					heard[with_bard][line] = true
		check("%s and Bard: %s" % [foil, heard[true].keys()], heard[false].is_empty() and heard[true].size() == 2)
	# The Monk and the Thief: the takings, and neither half without the other.
	for front in ["fighter", "monk"]:
		m.def = ClassList.find(front)
		others.bard.def = ClassList.find("thief")
		var heard := {}
		for i in 200:
			for e in ["loot_refused", "item_picked_up", "fight_ended"]:
				banter.reset_timers()
				for line in banter.event(e, {"actor": "monk", "fallen": false} if e != "item_picked_up" else {"item": "Key", "food": false}):
					heard[line] = true
		var pair := heard.keys().filter(func(l): return "Carry this." in l or "Possessions own" in l or "pack's empty" in l)
		check("Monk and Thief with a %s: %s" % [front, pair], pair.size() == (3 if front == "monk" else 0))
	others.cleric.def = were[0]
	others.bard.def = were[1]
	banter.reset_timers()
	m.def = load("res://data/party/ranger.tres")
	for food in ["raw_rat_meat", "mouldy_bread"]:
		var ill := 0
		for i in 30:
			m.hp = 5
			m.sick_left = 0.0
			party.eat(0, load("res://data/items/%s.tres" % food))
			ill += int(m.sick_left > 0.0)
		check("the Ranger eats %s and is never sick" % food, ill == 0)
	var remarks := {}
	for i in 40:
		for item in ["Mouldy Bread", "Stale Bread"]:
			banter.reset_timers()
			for line in banter.event("eat", {"actor": "ranger", "item": item}):
				remarks[item + ": " + line] = true
	check("...and has a word for the mould only %s" % [remarks.keys()], remarks.size() == 1 and remarks.keys()[0].begins_with("Mouldy"))
	banter.reset_timers()
	m.def = load("res://data/party/monk.tres")
	var blocked := ["long_sword", "dagger", "bow", "slingshot", "darts", "leather_armour", "threadbare_robes", "shield"]
	check("the Monk takes no weapon, armour or shield", blocked.all(func(f): return not party.can_equip(m, load("res://data/items/%s.tres" % f))))
	check("but holds a torch", party.can_equip(m, load("res://data/items/torch.tres")))
	check("the Monk dodges 15%, nobody else by class", ClassList.find("monk").dodge == 0.15 and READY_MADE.all(func(id): return ClassList.find(id).dodge == 0.0))
	m.def = was
	m.food_left = 0.0
	m.hp = party.stats(m).max_hp


func _check_older_save() -> void:
	var party := get_first_node_in_group("party")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	var broken := saved.duplicate(true)
	broken.heroes[0]["class"] = "accountant"
	check("an unknown class is refused", party.validate_state(broken, 4) != "")
	for h in saved.heroes:
		h.erase("class")
		h.erase("base")
		h.erase("start")
	check("an older save is good", party.validate_state(saved, 4) == "")
	party.load_state(saved)
	check("and is the ready-made four", _ids(party) == READY_MADE and party.members[0].name() == "Brannoc")


func _ids(party: Node) -> Array:
	return party.members.map(func(m): return m.class_id())


func _arrow(screen: Node, pos: int, text: String) -> Vector2:
	for child in screen.cards[pos].get_children():
		if child is Button and child.text == text:
			return child.get_global_rect().get_center()
	return Vector2.ZERO


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		root.push_input(event, true)
	await process_frame
	await process_frame


## The new scene is there and any waiting save is on it (however slow the machine), then half a second more.
func _settle() -> void:
	await process_frame
	await process_frame
	for i in 600:
		if current_scene != null and current_scene.is_node_ready() and SaveGame.pending.is_empty():
			break
		await process_frame
	await create_timer(0.5, true, false, true).timeout
