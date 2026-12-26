extends Control
## THE PARTY SCREEN (roadmap 8b.2; docs/design/expansion_design.md section 3 "8b"): New Game and DEMO LEVEL open it (the menu has already put the level in place). The four ready-made
## heroes stand in their 2x2 formation, front row on top, with PLAY already lit, so one click (or Enter) starts the game with
## the party as it is. Dragging one hero onto another swaps their places, as on the party panels; clicking one opens
## the hero editor (hero_editor.gd: their name, portrait and ability scores). BACK or Escape returns to
## the menu. What is chosen goes into PartySetup, which Party._ready reads.
##
## A card shows who the hero is and what they bring, read from their CharacterDef and scores. The arrows either side of the class
## step through that role's classes (class_list.gd; C.1): a new class brings its own name, portrait and scores.

const MAIN_SCENE := "res://scenes/main.tscn"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const TITLE_ART := "res://art/ui/title.png"
const PartySetup := preload("res://scripts/party_setup.gd")
const Portraits := preload("res://scripts/portraits.gd")
const ClassList := preload("res://scripts/class_list.gd")
const HeroEditor := preload("res://scripts/hero_editor.gd")
const Levelling := preload("res://scripts/levelling.gd")
const StonePanel := preload("res://scripts/stone_panel.gd")
const StackCount := preload("res://scripts/stack_count.gd")
const UiArt := preload("res://scripts/ui_art.gd")

const INK := Color("0b0a10")
const STONE_900 := Color("14131b")
const STONE_100 := Color("aaa9b4")
const STONE_300 := Color("7b7a88")
const BONE_300 := Color("c9c0a4")
const TORCH_500 := Color("d99a36")
const TORCH_300 := Color("f5cf80")
const RUST_700 := Color("4e2a1a")

## The ready-made party, by hero_index: the same files, in the same order, as Party.hero_defs in main.tscn (a test checks).
const HEROES := ["res://data/party/fighter.tres", "res://data/party/cleric.tres",
		"res://data/party/thief.tres", "res://data/party/mage.tres"]

const CARD_SIZE := Vector2(302, 114)
const CARD_X := [12.0, 326.0]
const CARD_Y := [46.0, 178.0]
const PORTRAIT := Rect2(12, 25, 64, 64)  # The 128 px art, 1:1 at 1280x720.
const TEXT_X := 86.0
const ARROW_SIZE := Vector2(18, 14)
const CLASS_WIDTH := 92.0
const KIT_SIZE := 24.0
const HINT := "Click a hero to change them. Drag one onto another to swap places."
const DRAG_THRESHOLD := 4.0
const UNFINISHED := Color(0.32, 0.32, 0.36)  # The portrait of a class that cannot be played yet.
const HOVER := Color(1.15, 1.13, 1.08)

var defs: Array[Resource] = []
var scores: Array[Dictionary] = []  # By hero_index: their six ability scores (the class's, or rolled).
var sheets := {}                 # "hero_index/class id" -> their rolls and points (Levelling.new_sheet), kept while the screen is open.
var hint_label: Label
var warned := false              # PLAY has said that points are left to add: the next press goes.
var names: Array[String] = []    # By hero_index: the name given, "" for their own.
var looks: Array[int] = []       # By hero_index: which portrait (portraits.gd).
var editor: Control              # The hero editor, hidden until a card is clicked.
var editing := -1                # The hero_index in it, or -1.
var formation: Array[int] = []   # The hero_index in each position, as Party.formation.
var cards: Array[Control] = []   # By position. Rebuilt when the formation changes.
var play_button: Button
var back_button: Button
var press_pos := -1              # The position pressed on, or -1.
var press_at := Vector2.ZERO
var dragging := false
var drag_over := -1
var ghost: TextureRect
var drop_edge: Panel             # The gold outline round the card a drag would swap with.


func _ready() -> void:
	theme = _make_theme()
	for path in HEROES:
		defs.append(PartySetup.class_for(formation.size(), load(path)))
		scores.append(PartySetup.scores_for(formation.size(), defs[-1]))
		names.append(str(PartySetup.names.get(formation.size(), "")))
		looks.append(int(PartySetup.looks.get(formation.size(), 0)))
		formation.append(formation.size())
	if PartySetup.formation.size() == formation.size():
		formation.assign(PartySetup.formation)
	_build_backdrop()
	_label("THE PARTY", Vector2(0, 10), 640, TORCH_300, 16, HORIZONTAL_ALIGNMENT_CENTER, self)
	_label("FRONT ROW", Vector2(0, 34), 640, STONE_100, 8, HORIZONTAL_ALIGNMENT_CENTER, self)
	_label("BACK ROW", Vector2(0, 166), 640, STONE_100, 8, HORIZONTAL_ALIGNMENT_CENTER, self)
	hint_label = _label(HINT, Vector2(0, 298), 640, BONE_300, 8, HORIZONTAL_ALIGNMENT_CENTER, self)
	back_button = _button("BACK", Rect2(12, 314, 120, 34), _back)
	play_button = _button("PLAY", Rect2(220, 314, 200, 34), _play)
	_rebuild_cards()
	drop_edge = Panel.new()
	var edge := StyleBoxFlat.new()
	edge.draw_center = false
	edge.border_color = TORCH_500
	edge.set_border_width_all(2)
	drop_edge.add_theme_stylebox_override("panel", edge)
	drop_edge.size = CARD_SIZE
	drop_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drop_edge.visible = false
	add_child(drop_edge)
	editor = HeroEditor.new()
	add_child(editor)
	editor.closed.connect(_on_editor_closed)
	play_button.grab_focus()


# --------------------------------------------------------------------------
# Choices
# --------------------------------------------------------------------------

## Swap who stands in two positions.
func swap(a: int, b: int) -> void:
	if a == b or a < 0 or b < 0 or a >= formation.size() or b >= formation.size():
		return
	var hero := formation[a]
	formation[a] = formation[b]
	formation[b] = hero
	_rebuild_cards()
	_sound("ui_swap")


## The next or last class of this hero's role, with its own name, portrait and scores.
func step_class(hero: int, by: int) -> void:
	defs[hero] = ClassList.step(defs[hero], by)
	scores[hero] = Levelling.sheet_scores(sheet_of(hero)) if sheets.has(_sheet_key(hero)) else Levelling.class_scores(defs[hero])
	names[hero] = ""
	looks[hero] = 0
	_rebuild_cards()
	_sound("ui_click")


func _sheet_key(hero: int) -> String:
	return "%d/%s" % [hero, defs[hero].class_id]


## This hero's rolls and points as the class they have now. Another class has its own, and coming back finds the old ones.
func sheet_of(hero: int) -> Dictionary:
	if not sheets.has(_sheet_key(hero)):
		sheets[_sheet_key(hero)] = Levelling.new_sheet(scores[hero])
	return sheets[_sheet_key(hero)]


func _name_of(hero: int) -> String:
	return names[hero] if names[hero] != "" else defs[hero].hero_name


## What stands in PLAY's way: [the line, whether a second press goes anyway], or [] for nothing.
func _not_ready() -> Array:
	for hero in formation:
		if Levelling.roll_refusal(defs[hero], scores[hero]) != "":
			return ["%s needs %s %d or more." % [_name_of(hero), Levelling.SCORE_NAMES[Levelling.needed_score(defs[hero])], Levelling.KEY_SCORE_MIN], false]
	for hero in formation:
		var left := Levelling.points_left(sheet_of(hero))
		if left > 0:
			return ["%s has %d %s to add. PLAY again to go without." % [_name_of(hero), left, "point" if left == 1 else "points"], true]
	return []


func _hint(text: String, warning := false) -> void:
	hint_label.text = text
	hint_label.add_theme_color_override("font_color", TORCH_300 if warning else BONE_300)


## Open the hero standing in this position in the editor.
func edit(pos: int) -> void:
	editing = formation[pos]
	_sound("ui_click")
	for b in [play_button, back_button]:
		b.focus_mode = Control.FOCUS_NONE  # The keyboard belongs to the window.
	editor.open(defs[editing], sheet_of(editing), names[editing], looks[editing])


func _on_editor_closed() -> void:
	scores[editing] = editor.scores.duplicate()
	names[editing] = editor.hero_name
	looks[editing] = editor.look
	editing = -1
	_rebuild_cards()
	for b in [play_button, back_button]:
		b.focus_mode = Control.FOCUS_ALL
	play_button.grab_focus()


## A class still being built is shown greyed: nobody can start with it yet.
func _unfinished() -> bool:
	return defs.any(func(def): return def.unfinished)


func _play() -> void:
	if _unfinished():
		return
	var why := _not_ready()
	if not why.is_empty() and not (why[1] and warned):
		_hint(why[0], true)
		warned = why[1]
		_sound("ui_click")
		return
	PartySetup.clear()
	PartySetup.formation = formation.duplicate()
	for i in scores.size():
		if defs[i].resource_path != HEROES[i]:
			PartySetup.classes[i] = defs[i].class_id
		if scores[i] != Levelling.class_scores(defs[i]):
			PartySetup.scores[i] = scores[i].duplicate()
		if names[i] != "":
			PartySetup.names[i] = names[i]
		if looks[i] != 0:
			PartySetup.looks[i] = looks[i]
	_sound("ui_click")
	get_tree().change_scene_to_file(MAIN_SCENE)


func _back() -> void:
	_sound("ui_click")
	get_tree().change_scene_to_file(MENU_SCENE)


# --------------------------------------------------------------------------
# Dragging (the drop is read from the mouse position, as in party_hud.gd: Godot sends a release to the control that was pressed)
# --------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and press_pos >= 0:
		if not dragging and event.position.distance_to(press_at) >= DRAG_THRESHOLD:
			_begin_drag()
		if dragging:
			_move_drag(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and press_pos >= 0:
		var from := press_pos
		var was_dragging := dragging
		_end_drag()
		if was_dragging:
			swap(from, position_at(event.position))
		else:
			edit(from)
	elif dragging and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_end_drag()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if dragging:
			_end_drag()
		elif editing >= 0:
			editor.close()
		else:
			_back()


## The formation position whose card is under this point, or -1.
func position_at(at: Vector2) -> int:
	for pos in cards.size():
		if cards[pos].get_rect().has_point(at):
			return pos
	return -1


func _on_card_input(event: InputEvent, pos: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		press_pos = pos
		press_at = event.global_position


func _begin_drag() -> void:
	dragging = true
	ghost = _picture(Portraits.texture(defs[formation[press_pos]], looks[formation[press_pos]]), Rect2(Vector2.ZERO, PORTRAIT.size), self)
	ghost.modulate.a = 0.6
	cards[press_pos].modulate = Color(0.5, 0.5, 0.55)  # The place looks vacated.


func _move_drag(at: Vector2) -> void:
	ghost.position = (at - PORTRAIT.size / 2.0).round()
	drag_over = position_at(at)
	drop_edge.visible = drag_over >= 0 and drag_over != press_pos
	if drop_edge.visible:
		drop_edge.position = cards[drag_over].position


func _end_drag() -> void:
	if ghost != null:
		ghost.queue_free()
		ghost = null
	if press_pos >= 0:
		cards[press_pos].modulate = Color.WHITE
	drop_edge.visible = false
	press_pos = -1
	drag_over = -1
	dragging = false


# --------------------------------------------------------------------------
# Building
# --------------------------------------------------------------------------

func _rebuild_cards() -> void:
	for card in cards:
		remove_child(card)
		card.queue_free()
	cards.clear()
	for pos in formation.size():
		var card := _make_card(pos, formation[pos], HeroEditor.numbers(defs[formation[pos]], scores[formation[pos]]))
		add_child(card)
		move_child(card, back_button.get_index())  # Under the drag's outline and picture.
		cards.append(card)
	warned = false
	_hint(HINT)
	play_button.disabled = _unfinished()
	play_button.tooltip_text = "A hero of an unfinished class is in the party." if play_button.disabled else ""


func _make_card(pos: int, hero: int, numbers: RefCounted) -> Control:
	var def := defs[hero]
	var card := Panel.new()
	card.add_theme_stylebox_override("panel", StonePanel.make())
	card.position = Vector2(CARD_X[pos % 2], CARD_Y[pos / 2])
	card.size = CARD_SIZE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.gui_input.connect(_on_card_input.bind(pos))
	card.mouse_entered.connect(func(): card.self_modulate = HOVER)
	card.mouse_exited.connect(func(): card.self_modulate = Color.WHITE)

	var face := _picture(Portraits.texture(def, looks[hero]), PORTRAIT, card)
	if def.unfinished:
		face.modulate = UNFINISHED
	var width := CARD_SIZE.x - TEXT_X - 12.0
	_label(names[hero] if names[hero] != "" else def.hero_name, Vector2(TEXT_X, 11), width, TORCH_300, 8, HORIZONTAL_ALIGNMENT_LEFT, card)
	_arrow("<", Vector2(TEXT_X, 20), step_class.bind(hero, -1), card)
	_label(def.display_name, Vector2(TEXT_X + ARROW_SIZE.x, 23), CLASS_WIDTH, STONE_100, 8, HORIZONTAL_ALIGNMENT_CENTER, card)
	_arrow(">", Vector2(TEXT_X + ARROW_SIZE.x + CLASS_WIDTH, 20), step_class.bind(hero, 1), card)
	_label(ClassList.ROLE_NAMES[def.role], Vector2(TEXT_X, 23), width, STONE_300, 8, HORIZONTAL_ALIGNMENT_RIGHT, card)
	_label(def.summary if not def.unfinished else "Not finished yet. Choose another class.", Vector2(TEXT_X, 37), width, BONE_300, 8, HORIZONTAL_ALIGNMENT_LEFT, card, 2)

	var x := TEXT_X
	for stat in [["HP", numbers.max_hp], ["Mana", numbers.max_mana], ["Attack", numbers.attack], ["Defence", numbers.defence]]:
		if stat[0] == "Mana" and stat[1] <= 0:
			continue
		var icon := UiArt.stat_icon(stat[0], 20.0)
		if icon != null:
			icon.position = Vector2(x, 58)
			icon.mouse_filter = Control.MOUSE_FILTER_PASS  # For the tooltip; the press still reaches the card.
			icon.tooltip_text = stat[0]
			card.add_child(icon)
		_label(str(stat[1]), Vector2(x + 24, 65), 24, BONE_300, 8, HORIZONTAL_ALIGNMENT_LEFT, card)
		x += 50.0

	x = TEXT_X
	for piece in starting_kit(def):
		var icon := _picture(piece.def.hud_texture(piece.count), Rect2(x, 81, KIT_SIZE, KIT_SIZE), card)
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		icon.tooltip_text = piece.def.display_name
		var count := StackCount.new()
		icon.add_child(count)
		count.set_count(piece.count)
		x += KIT_SIZE + 6.0
	return card


## What this class starts with, as [{"def", "count"}]: hands, quick slots, then backpack.
static func starting_kit(def: Resource) -> Array:
	var out := []
	for group in [[def.start_hands, def.start_hand_counts], [def.start_quick, def.start_quick_counts], [def.start_backpack, []]]:
		for i in group[0].size():
			if group[0][i] != null:
				out.append({"def": group[0][i], "count": maxi(1, group[1][i]) if i < group[1].size() else 1})
	return out


func _build_backdrop() -> void:
	if ResourceLoader.exists(TITLE_ART):
		_picture(load(TITLE_ART), Rect2(0, 0, 640, 360), self)
	var dark := ColorRect.new()  # The title picture, darkened so the text reads.
	dark.color = Color(INK, 0.8)
	dark.size = Vector2(640, 360)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)


func _picture(texture: Texture2D, rect: Rect2, parent: Node) -> TextureRect:
	var out := TextureRect.new()
	out.texture = texture
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = TextureRect.STRETCH_SCALE
	out.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	out.position = rect.position
	out.size = rect.size
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(out)
	return out


func _label(text: String, at: Vector2, width: float, colour: Color, font_size: int, align: int, parent: Node, rows := 1) -> Label:
	var out := Label.new()
	if rows > 1:  # Before the text and the size, or the label keeps the width of one long line.
		out.autowrap_mode = TextServer.AUTOWRAP_WORD
		out.add_theme_constant_override("line_spacing", 2)
	out.text = text
	out.position = at
	out.add_theme_font_size_override("font_size", font_size)
	out.add_theme_color_override("font_color", colour)
	out.add_theme_color_override("font_shadow_color", INK)
	out.horizontal_alignment = align
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(out)
	out.size = Vector2(width, font_size * rows + 2 * (rows - 1))
	out.set_deferred("size", out.size if rows > 1 else Vector2(width, font_size))  # (A card's label is measured in the big font until the card is on the screen.)
	return out


func _button(text: String, rect: Rect2, action: Callable) -> Button:
	var out := Button.new()
	out.text = text
	out.position = rect.position
	out.size = rect.size
	out.pressed.connect(action)
	add_child(out)
	return out


## A small button on a card. It takes the press, so the card neither opens nor drags; PLAY keeps the keyboard.
func _arrow(text: String, at: Vector2, action: Callable, card: Control) -> void:
	var out := Button.new()
	out.text = text
	out.focus_mode = Control.FOCUS_NONE
	out.add_theme_font_size_override("font_size", 8)
	out.position = at
	out.pressed.connect(action, CONNECT_DEFERRED)  # The cards are built again, this button with them.
	card.add_child(out)
	out.set_deferred("size", ARROW_SIZE)  # Once it is on the screen: before that it is measured with the big font.


## The main menu's slabs: the focused or hovered button lights up like torchlight.
func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_font_size("font_size", "Button", 16)
	t.set_color("font_color", "Button", BONE_300)
	t.set_color("font_hover_color", "Button", TORCH_300)
	t.set_color("font_focus_color", "Button", TORCH_300)
	t.set_color("font_pressed_color", "Button", TORCH_500)
	t.set_color("font_disabled_color", "Button", STONE_300)
	for state in ["normal", "hover", "focus", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = STONE_900
		box.border_color = RUST_700 if state in ["normal", "disabled"] else TORCH_500
		box.set_border_width_all(2)
		t.set_stylebox(state, "Button", box)
	return t


func _sound(sound: String) -> void:
	get_tree().call_group("audio", "play", sound)
