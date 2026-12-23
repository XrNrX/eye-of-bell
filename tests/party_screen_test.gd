extends SceneTree
## The party screen (roadmap 8b): New Game opens it, PLAY is lit from the start, dragging swaps places, and the formation
## chosen is the one the game starts in.
## Run:  timeout 120 "$G" --headless --path . -s tests/party_screen_test.gd   (exits non-zero on any failure)

const Settings := preload("res://scripts/settings.gd")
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
		reload_current_scene()
		await _settle()
		check("starting the run again keeps the formation", get_first_node_in_group("party").formation == [3, 1, 2, 0])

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


func screen_heroes() -> Array:
	return load("res://scripts/party_screen.gd").HEROES


func _settle() -> void:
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
