extends SceneTree
## The party screen (roadmap 8b): New Game opens it, PLAY is lit from the start, dragging swaps places, and the formation
## chosen is the one the game starts in.
## Run:  timeout 120 "$G" --headless --path . -s tests/party_screen_test.gd   (exits non-zero on any failure)

const Settings := preload("res://scripts/settings.gd")
const Levelling := preload("res://scripts/levelling.gd")
const Portraits := preload("res://scripts/portraits.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const PartySetup := preload("res://scripts/party_setup.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const SCREEN := "res://scenes/party_screen.tscn"
var fails := 0


func check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		fails += 1


func _init() -> void:
	Settings.path = "user://party_screen_test.cfg"  # Never the player's own settings.
	Settings.mark_hint("intro_played")
	await process_frame

	change_scene_to_file("res://scenes/main_menu.tscn")
	await _settle()
	current_scene._on_new_game_pressed()
	await _settle()
	var screen: Node = current_scene
	check("New Game opens the party screen", screen.scene_file_path == SCREEN)
	check("it holds the ready-made four in order", screen.formation == [0, 1, 2, 3] and screen.cards.size() == 4)
	check("PLAY is lit from the start", root.gui_get_focus_owner() == screen.play_button)

	var whole := Rect2(0, 0, 640, 360)
	for pos in 4:
		var card: Control = screen.cards[pos]
		check("card %d is on the screen" % pos, whole.encloses(card.get_rect()))
		for child in card.get_children():
			var needed: Rect2 = child.get_rect()
			if child is Label:
				needed.size = needed.size.max(child.get_minimum_size())
			if not Rect2(Vector2.ZERO, card.size).encloses(needed):
				check("card %d: %s fits inside it (%s)" % [pos, child.get("text"), needed], false)
		var summary: String = screen.defs[pos].summary
		check("%s has a summary of two rows or fewer" % screen.defs[pos].display_name, summary != "" and _rows(summary, 25) <= 2)

	# Dragging, through real input routing.
	await _drag(screen, screen.cards[0].get_rect().get_center(), screen.cards[3].get_rect().get_center())
	check("dragging the first hero onto the last swaps them", screen.formation == [3, 1, 2, 0])
	check("nothing is left behind by the drag", screen.ghost == null and not screen.dragging and not screen.drop_edge.visible)
	await _drag(screen, screen.cards[1].get_rect().get_center(), Vector2(320, 5))
	check("dropping a hero nowhere changes nothing", screen.formation == [3, 1, 2, 0])
	await _drag(screen, screen.cards[1].get_rect().get_center(), screen.cards[1].get_rect().get_center() + Vector2(20, 0))
	check("dropping a hero on their own place changes nothing", screen.formation == [3, 1, 2, 0])

	await _check_editor(screen)

	screen.play_button.pressed.emit()
	await _settle()
	var party: Node = get_first_node_in_group("party")
	check("PLAY starts the game", party != null)
	if party != null:
		check("the game starts in the chosen formation", party.formation == [3, 1, 2, 0] and party.member(0).class_id() == "mage")
		var same: bool = party.hero_defs.size() == 4
		for i in party.hero_defs.size():
			same = same and party.hero_defs[i].resource_path == screen_heroes()[i]
		check("the screen's heroes are the game's", same)
		_check_rolled_hero(party)
		reload_current_scene()
		await _settle()
		check("starting the run again keeps the formation and the scores", get_first_node_in_group("party").formation == [3, 1, 2, 0]
				and _hero(get_first_node_in_group("party"), "fighter").base.strength == 9)

	await _check_saved_party()

	# DEMO LEVEL opens it too, and the level chosen on the menu is the one that starts.
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _settle()
	current_scene._on_demo_pressed()
	await _settle()
	check("DEMO LEVEL opens the party screen", current_scene.scene_file_path == SCREEN)
	current_scene.play_button.pressed.emit()
	await _settle()
	check("PLAY then starts the demo", get_first_node_in_group("party") != null and DungeonMap.level_id == DungeonMap.DEMO_1_PATH)
	paused = false  # (Its intro card holds the game.)

	change_scene_to_file("res://scenes/main_menu.tscn")
	await _settle()
	check("the menu forgets the choice", PartySetup.formation.is_empty())
	current_scene._on_new_game_pressed()
	await _settle()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc, true)
	await _settle()
	check("Escape goes back to the menu", current_scene.scene_file_path.ends_with("main_menu.tscn"))

	print("\n%d failed" % fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	quit(fails)


const POOR := {"strength": 9, "dexterity": 8, "constitution": 10, "intelligence": 12, "wisdom": 11, "charisma": 5}


## The hero editor: opened by a click, rolling, refusing, resetting; it leaves Brannoc with the POOR scores.
func _check_editor(screen: Node) -> void:
	var at: Vector2 = screen.cards[3].get_rect().get_center()  # Brannoc, after the swap.
	_button(at, true)
	_button(at, false)
	await process_frame
	var ed: Node = screen.editor
	check("a click on a hero opens their editor", ed.visible and ed.def.class_id == "fighter" and ed.scores == Levelling.class_scores(ed.def))
	check("the keyboard starts on the first ROLL", root.gui_get_focus_owner() == ed.score_rows.strength.roll)
	check("nothing differs from the ready-made hero yet", ed.score_rows.values().all(func(r): return r.change.text == "")
			and ed.number_rows.values().all(func(r): return r.change.text == "" or not r.change.visible))
	for key in ed.number_rows:
		for l in ed.number_rows[key].values():
			check("%s is inside the window" % l.text, Rect2(Vector2.ZERO, ed.window.size).encloses(Rect2(l.position, l.get_minimum_size()))) if l.visible else null

	# The name: typed through the keyboard, cleaned, or picked at random.
	check("the box shows the hero's own name until one is given", ed.name_edit.text == "" and ed.name_edit.placeholder_text == "Brannoc")
	ed.name_edit.grab_focus()
	for c in "Mo2r{ag":
		var key := InputEventKey.new()
		key.unicode = c.unicode_at(0)
		key.pressed = true
		root.push_input(key, true)
	await process_frame
	check("only letters go into a name (%s)" % ed.name_edit.text, ed.name_edit.text == "Morag")
	check("names are cleaned: 14 long, single spaces, no braces", PartySetup.clean_name("  Sir  {name} O'Bell-Smithson") == "Sir name O'Bel" and PartySetup.clean_name("123 %s") == "s"
			and PartySetup.clean_name("---") == "")
	for def in screen.defs:
		var list: Array = Array(def.random_names)
		check("%s has a list of names that fit" % def.display_name, list.size() >= 6 and list.all(func(n): return PartySetup.clean_name(n) == n and n != def.hero_name))
	var last := ""
	var moved := true
	for i in 30:
		ed.random_name()
		moved = moved and ed.name_edit.text != last and ed.name_edit.text in ed.def.random_names
		last = ed.name_edit.text
	check("RANDOM NAME always gives another one", moved)
	ed.name_edit.text = "Greer"
	check("the small buttons keep to the portrait's width", ed.random_button.size == Vector2(128, 18) and ed.look_buttons.all(func(b): return b.size == Vector2(24, 18)))

	# Portraits: every look has its living, hurt and dead picture, the size of the first.
	for def in screen.defs:
		for n in range(1, Portraits.count(def)):
			for state in ["", "hurt", "dead"]:
				var pic: Texture2D = Portraits.texture(def, n, state)
				check("%s portrait %d %s" % [def.display_name, n + 1, state], pic != Portraits.texture(def, 0, state) and pic.get_size() == Vector2(128, 128))
	check("the arrows go round the Fighter's portraits", Portraits.count(ed.def) > 1)
	for i in Portraits.count(ed.def):
		ed.step_look(1)
	check("and come back to the first", ed.look == 0)
	ed.step_look(1)
	check("the picture changes", ed.look == 1 and ed.portrait.texture == Portraits.texture(ed.def, 1))

	# Rolling, one score at a time.
	var fits := true
	for key in ed.score_rows:
		var row: Dictionary = ed.score_rows[key]
		var parts := [row.roll, row.minus, row.plus]
		for i in 3:
			fits = fits and Rect2(Vector2.ZERO, ed.window.size).encloses(parts[i].get_rect()) and parts[i].size.y == 18
			fits = fits and (i == 0 or parts[i - 1].get_rect().end.x <= parts[i].position.x)
		fits = fits and row.change.position.x + 24 <= row.roll.position.x and row.plus.get_rect().end.x <= ed.number_rows.hp.name.position.x
	check("each score's buttons fit between the scores and the numbers", fits)
	check("before all six are rolled there is nothing to add", ed.score_rows.values().all(func(r): return not r.plus.visible and r.roll.text == "ROLL") and Levelling.points_left(ed.sheet) == 0)
	ed.dice.seed = 5
	var ready_made: Dictionary = ed.scores.duplicate()
	ed.score_rows.strength.roll.pressed.emit()
	check("ROLL tumbles first", ed.tumble_left > 0.0 and ed.score_rows.strength.roll.disabled)
	await create_timer(0.8).timeout
	check("then lands, on that score alone", ed.tumble_left == 0.0 and ed.scores.strength == ed.landing and ed.score_rows.strength.roll.text == "AGAIN"
			and Levelling.SCORES.slice(1).all(func(k): return ed.scores[k] == ready_made[k]))
	check("the keyboard goes on to the next score, not to AGAIN", root.gui_get_focus_owner() == ed.score_rows.dexterity.roll)
	ed.roll("strength")
	ed._land()
	var second: int = ed.scores.strength
	check("the second roll stands, whatever it is", second == ed.landing and ed.score_rows.strength.roll.disabled)
	ed.roll("strength")
	check("there is no third", ed.tumble_left == 0.0 and ed.scores.strength == second and ed.sheet.rolls.strength == 2)
	var in_range := true
	var total := 0
	for i in 2000:
		var r: int = Levelling.roll_score(ed.dice)
		total += r
		in_range = in_range and r >= 3 and r <= 18
	check("every roll is 3 to 18, about 12 on average (%.1f)" % (total / 2000.0), in_range and total > 23600 and total < 25400)

	# RESET gives nothing back; neither does closing the window or another class.
	ed.reset()
	check("RESET puts the ready-made scores back, not the rolls", ed.scores == ready_made and ed.rolls_left("strength") == 0 and ed.reset_button.text == "TAKE BACK")
	ed.reset()
	check("TAKE BACK brings the roll back", ed.scores.strength == second and ed.sheet.rolled.has("strength"))
	ed.name_edit.text = "Greer"
	ed.close()
	screen.step_class(0, 1)
	check("another class has its own scores", screen.scores[0] == Levelling.class_scores(screen.defs[0]))
	screen.step_class(0, -1)
	screen.names[0] = "Greer"
	screen.looks[0] = 1
	screen.edit(3)
	check("closing the window and changing class and back give no new rolls", ed.def.class_id == "fighter" and ed.rolls_left("strength") == 0 and ed.scores.strength == second)

	# The five points.
	for key in Levelling.SCORES:
		if ed.rolls_left(key) > 0:
			ed.roll(key)
			ed._land()
	check("all six rolled: 5 points to add", Levelling.points_left(ed.sheet) == 5 and ed.points_label.text == "POINTS 5" and ed.score_rows.charisma.plus.visible)
	ed.sheet.base = {"strength": 7, "dexterity": 8, "constitution": 10, "intelligence": 12, "wisdom": 16, "charisma": 5}
	ed._refresh()
	check("a Fighter with Strength 7 is told so", ed.line_label.text == "Strength is 7. It must be 9 or more.")
	ed.close()
	screen._play()
	check("and PLAY will not start with them", current_scene == screen and screen.hint_label.text == "Greer needs Strength 9 or more.")
	screen._play()
	check("...however often it is pressed", not screen.warned)
	screen.edit(3)
	ed.score_rows.strength.plus.pressed.emit()
	ed.score_rows.strength.plus.pressed.emit()
	check("two points mend it", ed.scores.strength == 9 and Levelling.points_left(ed.sheet) == 3 and ed.line_label.text.begins_with("3 to add"))
	ed.close()
	screen._play()
	check("PLAY says once that points are left", screen.warned and current_scene == screen and screen.hint_label.text == "Greer has 3 points to add. PLAY again to go without.")
	screen.edit(3)
	ed.close()
	check("...and says it again after another look", not screen.warned)
	screen.edit(3)
	for i in 4:
		ed.add_point("wisdom", 1)
	check("no score goes above 18", ed.scores.wisdom == 18 and Levelling.points_left(ed.sheet) == 1 and ed.score_rows.wisdom.plus.disabled)
	ed.add_point("wisdom", -1)
	ed.add_point("wisdom", -1)
	ed.add_point("wisdom", -1)
	check("a point can be taken off again, never one that was rolled", ed.scores.wisdom == 16 and Levelling.points_left(ed.sheet) == 3)
	ed.sheet.base.wisdom = 11
	ed.sheet.base.strength = 4
	for i in 3:
		ed.add_point("strength", 1)
	check("the scores are the rolls and the points together", ed.scores == POOR and Levelling.points_left(ed.sheet) == 0 and ed.line_label.text == "Ready.")
	check("each beside its change from the ready-made hero", ed.score_rows.strength.change.text == "-5" and ed.score_rows.intelligence.change.text == "+4")
	check("the numbers follow: 26 HP, 1-4 damage, 3% to hit lost", ed.number_rows.hp.value.text == "26" and ed.number_rows.hp.change.text == "-4"
			and ed.number_rows.damage.value.text == "1-4" and ed.number_rows.hit.change.text == "-3")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc, true)
	await process_frame
	check("Escape closes the editor, not the screen, and keeps the scores", not ed.visible and current_scene == screen and screen.scores[0] == POOR
			and screen.names[0] == "Greer" and screen.looks[0] == 1)


## Brannoc in the game, with the POOR scores: weaker, levelled and capped from what he rolled, saved and loaded.
func _check_rolled_hero(party: Node) -> void:
	var f = _hero(party, "fighter")
	var s = party.stats(f, -1, false)
	check("the rolled hero starts the game with their numbers", f.start == POOR and f.hp == 26 and s.max_hp == 26 and s.damage_min == 1 and s.damage_max == 4
			and s.hit_bonus == -3 and s.charm == -5)
	check("under the name and portrait they were given", f.name() == "Greer" and f.short_name() == "Greer" and f.portrait() == Portraits.texture(f.def, 1)
			and f.portrait("hurt") == Portraits.texture(f.def, 1, "hurt"))
	check("the others are untouched", _hero(party, "mage").name() == "Fennick" and _hero(party, "mage").look == 0 and _hero(party, "mage").start == Levelling.class_scores(_hero(party, "mage").def) and _hero(party, "mage").hp == 14)
	check("the cap counts from the roll", Levelling.score_cap(f.start, "strength") == 49)
	check("the first point wins back what the roll lost", Levelling.next_step("strength", 9 - 14, false, 0) == "Next: +1 min damage"
			and Levelling.next_step("constitution", -4, false, 0) == "Next: +1 HP")
	var every := true  # From -15 up to +40, each point is still exactly one step.
	for key in ["strength", "dexterity", "constitution", "charisma"]:
		for n in range(-15, 41):
			var a: Dictionary = Levelling.score_gains(key, n - 1, 0)
			var b: Dictionary = Levelling.score_gains(key, n, 0)
			var grew := 0
			for g in b:
				grew += int(b[g]) - int(a.get(g, 0))
			every = every and grew == 1
	check("every point is one step, below the class's score as above it", every)
	f.points = 10
	check("points go on top", party.allocate(f, {"strength": 5}) == "" and f.base.strength == 14 and party.stats(f, -1, false).damage_max == 6)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	f.start = Levelling.class_scores(f.def)
	f.own_name = ""
	f.look = 0
	party._set_level(f, 1)
	check("the save is good", party.validate_state(saved, 4) == "")
	party.load_state(saved)
	check("the name and portrait are saved", f.name() == "Greer" and f.look == 1)
	check("the roll and the points are both saved", f.start == POOR and f.base.strength == 14 and f.points == 5 and party.stats(f).max_hp == 26)
	var older: Dictionary = saved.duplicate(true)
	for h in older.heroes:
		h.erase("start")
		h.erase("name")
		h.erase("look")
		h.erase("base")
	party.load_state(older)
	check("and the ready-made name and portrait", f.name() == "Brannoc" and f.look == 0)
	check("an older save has the ready-made scores", f.start == Levelling.class_scores(f.def) and party.stats(f, -1, false).max_hp == 30)
	var broken: Dictionary = saved.duplicate(true)
	broken.heroes[0].start.strength = "strong"
	check("a damaged one is refused", party.validate_state(broken, 4) != "")


## The rolled party saved to a file, loaded from the menu, and the run started again: the same people every time.
func _check_saved_party() -> void:
	SaveGame.path = "user://party_screen_test_save.json"  # Never the player's own save.
	var party := get_first_node_in_group("party")
	party.swap_positions(0, 1)
	party.hurt(_hero(party, "fighter"), 5, "monster")
	check("each hero starts with their class's own gear", party.members.all(func(m):
		return range(m.def.start_hands.size()).all(func(h): return m.def.start_hands[h] == null or (m.hands[h] != null and m.hands[h].def == m.def.start_hands[h]))))
	check("the game saves", SaveGame.save(self) == "")
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _settle()
	check("back at the menu nothing is chosen", PartySetup.names.is_empty() and PartySetup.scores.is_empty())
	check("the save loads", SaveGame.load_game(self) == "")
	await _settle()
	_check_same_people("loading the save", 21)
	reload_current_scene()  # What Restart does (end_screen.gd).
	await _settle()
	_check_same_people("Restart after loading it", 26)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path))


func _check_same_people(when: String, hp: int) -> void:
	var party := get_first_node_in_group("party")
	var f = _hero(party, "fighter")
	check("%s keeps the formation (%s)" % [when, party.formation], party.formation == [1, 3, 2, 0])
	check("%s keeps the name, portrait and scores" % when, f.name() == "Greer" and f.look == 1 and f.start == POOR and f.base.strength == 9)
	check("%s: %d HP (%d)" % [when, hp, f.hp], f.hp == hp)
	check("%s leaves the others as they were" % when, _hero(party, "mage").name() == "Fennick" and _hero(party, "mage").look == 0)


func _hero(party: Node, class_id: String):
	for m in party.members:
		if m.class_id() == class_id:
			return m
	return null


func screen_heroes() -> Array:
	return load("res://scripts/party_screen.gd").HEROES


## The new scene is there and any waiting save is on it (however slow the machine), then a little more.
func _settle() -> void:
	await process_frame
	await process_frame
	for i in 600:
		if current_scene != null and current_scene.is_node_ready() and SaveGame.pending.is_empty():
			break
		await process_frame
	await create_timer(0.5, true, false, true).timeout


## How many rows of `width` characters a line wraps to.
func _rows(text: String, width: int) -> int:
	var rows := 1
	var used := 0
	for word in text.split(" "):
		if used > 0 and used + 1 + word.length() > width:
			rows += 1
			used = 0
		used += word.length() + (1 if used > 0 else 0)
	return rows


func _drag(_screen: Node, from: Vector2, to: Vector2) -> void:
	_button(from, true)
	for i in 4:
		var move := InputEventMouseMotion.new()
		move.position = from.lerp(to, (i + 1) / 4.0)
		move.global_position = move.position
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(move, true)
		await process_frame
	_button(to, false)
	await process_frame


func _button(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	event.global_position = at
	root.push_input(event, true)
