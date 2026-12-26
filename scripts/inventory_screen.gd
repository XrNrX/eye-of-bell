extends CanvasLayer
## The inventory screen: opened by clicking a character portrait (on the main party
## HUD, or the character strip inside here) via the "inventory" group's show_screen.
## A paper doll: one "focused" member's figure (art/figures/<class>.png; their portrait until the class has one) with everything they
## wear and hold round it, their two quick slots, what lies on the tile in front (FLOOR), the backpack under it, and every member's portrait.
##
## Eye-of-the-Beholder click-to-click, one system: the cursor (cursor_item.gd) is the
## hand. Click a slot to pick its item up, click a slot to put it down (swapping if
## occupied), click a portrait to put it in that member's backpack (or, empty-handed,
## to switch to them), click outside the window to drop it on the floor in front.
## The clicks live in inventory_slot.gd and inventory_floor_drop.gd; this script
## builds the slots once and owns "which member is focused" and the status line.
##
## DISCARD (under the backpack): click it with an item on the cursor to drop that item on the floor in front of the party (the same as clicking
## outside the window), so a full pack is never a trap and nothing is lost: it can be picked up again.
##
const InventorySlotScript := preload("res://scripts/inventory_slot.gd")
const PartyScript := preload("res://scripts/party.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const CharacterSheet := preload("res://scripts/character_sheet.gd")
const CharacterDetails := preload("res://scripts/character_details.gd")
const ItemMenu := preload("res://scripts/item_menu.gd")
const Events := preload("res://scripts/game_events.gd")
const NAME_MAX_WIDTH := 114.0  # A header name wider than this at 16 px is shown at 8 (see refresh).
const FIGURE := "res://art/figures/%s.png"
const FIGURE_BOX := Rect2(36, 1, 102, 140)  # In the doll; a figure stands on its foot, two of its pixels to a unit.
const PITCH := 36.0  # From one slot to the next.
## Where each slot stands round the figure, in pitches from the doll's top left (the columns: beside the figure, then two to its right).
const DOLL_COLUMNS := [0.0, 140.0, 176.0, 252.0]
const WORN_AT := {"head": Vector2i(0, 0), "armour": Vector2i(0, 1), "legs": Vector2i(0, 2), "boots": Vector2i(0, 3),
		"neck": Vector2i(1, 0), "cloak": Vector2i(1, 1), "gloves": Vector2i(1, 2), "ring_0": Vector2i(1, 3), "ring_1": Vector2i(2, 3)}

@onready var backdrop: ColorRect = %Backdrop
@onready var name_label: Label = %NameLabel
@onready var hp_label: Label = %HpLabel
@onready var strip_box: HBoxContainer = %Strip
@onready var doll: Control = %Doll
@onready var backpack_grid: GridContainer = %Backpack
@onready var close_button: Button = %CloseButton
@onready var status_label: Label = %StatusLabel

var party: Node
var cursor: Node
var dungeon: Node
var player: Node3D

var focused_slot := 0
var strip_slots := []     # CHARACTER-kind InventorySlot, one per party member.
var hand_slots := []      # HAND-kind InventorySlot, re-pointed to whoever's focused.
var armour_slot: Panel
var head_slot: Panel
var worn_slots := []      # WORN-kind InventorySlot: the rest of the body, in InventorySlot.WORN_PLACES order.
var floor_slot: Panel      # What lies on the tile in front, the top of the pile.
var floor_label: Label
var figure: TextureRect
var quick_slots := []     # QUICK-kind InventorySlot: the member's two quick slots (the ones under their portrait on the party panel).
var backpack_slots := []  # BACKPACK-kind InventorySlot, likewise re-pointed.
var sheet: PanelContainer  # The character sheet beside the window (character_sheet.gd).
var details: PanelContainer  # The rest of the hero's numbers, right of the window, shown with the sheet (character_details.gd).
var last_pick_slot: Control    # The slot the cursor last picked an item up from, and what it picked (for a double-click: inventory_slot._open_menu).
var last_pick_stack: RefCounted
var discard_button: Button  # Under the backpack: drops the item on the cursor on the floor in front.
@onready var window: Control = $Center/Window
const StonePanel := preload("res://scripts/stone_panel.gd")


func _ready() -> void:
	window.add_theme_stylebox_override("panel", StonePanel.make())
	add_to_group("inventory")
	process_mode = Node.PROCESS_MODE_ALWAYS  # Clicks keep working while paused.
	visible = false
	backdrop.screen = self
	close_button.pressed.connect(hide_screen)
	# The name in the header opens/closes the character sheet.
	name_label.mouse_filter = Control.MOUSE_FILTER_STOP
	name_label.tooltip_text = "Character sheet"
	name_label.gui_input.connect(_on_name_input)
	sheet = CharacterSheet.new()
	sheet.visible = false
	add_child(sheet)
	details = CharacterDetails.new()
	details.visible = false
	add_child(details)
	# Deferred: siblings declared after us (e.g. Party) haven't necessarily run their
	# own _ready() yet -- call_deferred waits until this frame's ready pass is done,
	# correct regardless of node order (see player.gd for the bug this avoided).
	call_deferred("_find_singletons")


func _find_singletons() -> void:
	party = get_tree().get_first_node_in_group("party")
	cursor = get_tree().get_first_node_in_group("cursor")
	dungeon = get_tree().get_first_node_in_group("dungeon")
	player = get_tree().get_first_node_in_group("player")
	_build_slots()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		hide_screen()
		get_viewport().set_input_as_handled()  # So the pause menu doesn't also open.
		return
	# I opens the inventory (for the hero whose panel the mouse is over, else the one you last looked at, with the sheet beside
	# it like a portrait click; closes it when it is showing). C opens the character sheet (for the hero whose panel the mouse is over, else the one you last
	# looked at; closes it when it is showing). Shift+1 to Shift+4 open each hero's sheet directly, by
	# position on the party panel. Not while another screen (pause menu, Level complete, Game over)
	# owns the paused game.
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if get_tree().paused and not visible:
		return
	var slot := -1
	if event.physical_keycode == KEY_I and not event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed:
		if visible:
			hide_screen()
			get_viewport().set_input_as_handled()
			return
		slot = focused_slot
		var ihud := get_tree().get_first_node_in_group("party_hud")
		if ihud != null:
			var over_i: int = ihud.slot_under_mouse()
			if over_i >= 0:
				slot = over_i
	elif event.physical_keycode == KEY_C and not event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed:
		if visible and sheet.visible:
			sheet.visible = false
			refresh()
			get_viewport().set_input_as_handled()
			return
		slot = focused_slot
		var hud := get_tree().get_first_node_in_group("party_hud")
		if hud != null and not visible:
			var over: int = hud.slot_under_mouse()
			if over >= 0:
				slot = over
	elif event.shift_pressed and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
		slot = party.members[event.physical_keycode - KEY_1].slot  # (The heroes in order, minions left out.)
	if party.member(slot) != null:
		show_screen(slot, true)
		get_viewport().set_input_as_handled()


## Open the screen focused on this party member. Called by party_hud.gd's portrait
## buttons (group "inventory"), and by this screen's own strip when switching.
func show_screen(member_slot: int, with_sheet := false) -> void:
	var who = party.member(member_slot)
	focused_slot = member_slot if who != null and not who.is_minion() else party.members[0].slot  # A minion has no pack to look in.
	sheet.visible = with_sheet
	if not visible:
		get_tree().call_group("audio", "play", "ui_click")
	visible = true
	get_tree().paused = true
	say("")
	refresh()


## One line of feedback inside the window ("" clears it). The HUD's message line
## can't be used here: it sits under the dimmed backdrop and its fade is paused.
func say(text: String) -> void:
	status_label.text = text


func hide_screen() -> void:
	if visible:
		get_tree().call_group("audio", "play", "ui_click")
	visible = false
	sheet.visible = false
	get_tree().paused = false


func _on_name_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		name_label.accept_event()
		sheet.visible = not sheet.visible
		refresh()


## Keep the sheet just left of the inventory window (it follows the window's real
## rect, so it stays put whatever the window's size).
func _process(_delta: float) -> void:
	details.visible = sheet.visible
	if sheet.visible:
		var r := window.get_global_rect()
		sheet.position = Vector2(maxf(2.0, r.position.x - sheet.size.x - 2.0), r.position.y)
		details.position = Vector2(minf(r.end.x + 2.0, 638.0 - details.size.x), r.position.y)


func focus(member_slot: int) -> void:
	focused_slot = member_slot
	refresh()


## Create every slot once. Each is told what it is before it enters the tree, so it
## starts at the right size; refresh() later re-points hands/armour/backpack at
## whichever member is focused.
func _build_slots() -> void:
	var Kind = InventorySlotScript.Kind
	for i in party.members.size():
		strip_slots.append(_add_slot(strip_box, i, Kind.CHARACTER))
	figure = TextureRect.new()
	figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	doll.add_child(figure)
	for i in PartyScript.HAND_SLOTS:
		hand_slots.append(_doll_slot(Vector2i(2, i), Kind.HAND, i))
	armour_slot = _doll_slot(WORN_AT.armour, Kind.ARMOUR)
	head_slot = _doll_slot(WORN_AT.head, Kind.HEAD)
	for i in InventorySlotScript.WORN_PLACES.size():
		worn_slots.append(_doll_slot(WORN_AT[InventorySlotScript.WORN_PLACES[i]], Kind.WORN, i))
	# The right-hand column: the quick slots, and the floor in front.
	_doll_label("QUICK", 0.0)
	for i in PartyScript.QUICK_SLOTS:
		quick_slots.append(_doll_slot(Vector2i(3, 0), Kind.QUICK, i))
		quick_slots[i].position.y = 10.0 + i * PITCH
	floor_label = _doll_label("FLOOR", 98.0)
	floor_slot = _doll_slot(Vector2i(3, 3), Kind.FLOOR)
	for i in PartyScript.BACKPACK_SIZE:
		backpack_slots.append(_add_slot(backpack_grid, focused_slot, Kind.BACKPACK, i))
	discard_button = Button.new()
	discard_button.text = "DISCARD"
	discard_button.focus_mode = Control.FOCUS_NONE
	discard_button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS  # Acts on the press, like every other click here.
	discard_button.add_theme_font_size_override("font_size", 8)
	discard_button.custom_minimum_size = Vector2(0, 20)
	discard_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	discard_button.tooltip_text = "Click with an item on the cursor to drop it on the floor in front"
	discard_button.pressed.connect(discard_held)
	%Foot.add_child(discard_button)
	%Foot.move_child(discard_button, 0)
	refresh()


func _doll_slot(at: Vector2i, slot_kind: int, slot_index: int = 0) -> Panel:
	var s := _add_slot(doll, focused_slot, slot_kind, slot_index)
	s.size = InventorySlotScript.ITEM_SLOT
	s.position = Vector2(DOLL_COLUMNS[at.x], at.y * PITCH)
	return s


func _doll_label(text: String, y: float) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	doll.add_child(l)
	l.position = Vector2(DOLL_COLUMNS[3] + InventorySlotScript.ITEM_SLOT.x - 64.0, y)
	l.set_deferred("size", Vector2(64, 8))  # (Before it has its font it asks for more.)
	return l


## The focused hero, full length: the class's figure at half its pixels (1:1 on a 2x screen), or their portrait. A shape shows its own face.
func _show_figure(m) -> void:
	var path := FIGURE % m.class_id()
	var full: bool = m.shape == null and ResourceLoader.exists(path)
	figure.texture = load(path) if full else m.portrait()
	var size: Vector2 = figure.texture.get_size() / 2.0 if full else Vector2(64, 64)
	figure.size = size
	figure.position = Vector2(FIGURE_BOX.position.x + floorf((FIGURE_BOX.size.x - size.x) / 2.0), FIGURE_BOX.end.y - size.y if full else 39.0)
	figure.modulate = Color(1, 1, 1) if m.is_alive() else Color(0.4, 0.4, 0.45)


func _add_slot(parent: Control, member_slot: int, slot_kind: int, slot_index: int = 0) -> Panel:
	var s: Panel = InventorySlotScript.new()
	s.setup(self, member_slot, slot_kind, slot_index)
	parent.add_child(s)
	return s


## Redraw everything for whichever member is focused. Called after any move (by the
## slots themselves) and whenever focus changes.
func refresh() -> void:
	if party == null:
		return  # Not built yet.
	var m = party.member(focused_slot)
	name_label.text = m.name()
	# A long name ("Brother Felix" at 16 px) would make the window wider than its pack grid and push it under the sheet.
	var wide: bool = name_label.get_theme_font("font").get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > NAME_MAX_WIDTH
	name_label.add_theme_font_size_override("font_size", 8 if wide else 16)
	_show_figure(m)
	hp_label.text = "%d/%d HP" % [m.hp, party.stats(m).max_hp]
	for i in hand_slots.size():
		hand_slots[i].setup(self, focused_slot, InventorySlotScript.Kind.HAND, i)
		hand_slots[i].refresh()
	armour_slot.setup(self, focused_slot, InventorySlotScript.Kind.ARMOUR)
	armour_slot.refresh()
	head_slot.setup(self, focused_slot, InventorySlotScript.Kind.HEAD)
	head_slot.refresh()
	for i in worn_slots.size():
		worn_slots[i].setup(self, focused_slot, InventorySlotScript.Kind.WORN, i)
		worn_slots[i].refresh()
	floor_slot.refresh()
	var lying: int = dungeon.items[_front_cell()].pile.size() if floor_item() != null else 0
	floor_label.text = "FLOOR" if lying < 2 else "FLOOR %d" % lying
	for i in quick_slots.size():
		quick_slots[i].setup(self, focused_slot, InventorySlotScript.Kind.QUICK, i)
		quick_slots[i].refresh()
	for i in backpack_slots.size():
		backpack_slots[i].setup(self, focused_slot, InventorySlotScript.Kind.BACKPACK, i)
		backpack_slots[i].refresh()
		var there: bool = i < m.backpack.size()  # A light pack (the Monk's 8): the rest of the grid is blank, so the window keeps its size.
		backpack_slots[i].modulate.a = 1.0 if there else 0.0
		backpack_slots[i].mouse_filter = Control.MOUSE_FILTER_STOP if there else Control.MOUSE_FILTER_IGNORE
	for i in strip_slots.size():
		strip_slots[i].member_slot = party.members[i].slot
		strip_slots[i].refresh()
	if sheet.visible:
		sheet.refresh(party, focused_slot)
		details.refresh(party, focused_slot)


## The item pop-up (item_menu.gd: DROP, COMBINE) for the item in `slot`, beside it. Returns the menu (null if the slot is empty).
func open_item_menu(slot: Control) -> Node:
	if slot.get_item() == null:
		return null
	for old in get_tree().get_nodes_in_group("item_menu"):
		old.close()
	var menu := ItemMenu.new()
	menu.setup(self, slot)
	var popups := get_tree().get_first_node_in_group("popups")
	var rect := slot.get_global_rect()
	var preferred := func(size: Vector2) -> Vector2:
		return Vector2(rect.end.x + 4.0, rect.position.y)
	if popups:
		popups.open_popup(menu, preferred)
	else:  # No pop-up layer (a bare test scene).
		var layer := CanvasLayer.new()
		layer.layer = 16
		add_child(layer)
		layer.add_child(menu)
		menu.position = preferred.call(menu.get_combined_minimum_size())
	return menu


## The DISCARD button: drop the item on the cursor (the whole stack) on the tile in front of the party, where it can be picked up again. Says so
## and keeps it on the cursor if there is nowhere to drop it (a wall, a closed door or a monster in front). Returns whether it was dropped.
func discard_held() -> bool:
	if cursor == null or not cursor.is_holding():
		say("Pick something up to discard it.")
		return false
	if not can_drop_on_floor():
		say("There is nowhere to drop it here.")
		return false
	var held: RefCounted = cursor.held
	var name_text: String = held.def.display_name.to_lower()
	var what: String = name_text if held.count <= 1 else "%d %s" % [held.count, name_text]
	var who: String = party.member(focused_slot).name()
	drop_on_floor(cursor.release())
	get_tree().call_group("audio", "play", "drop")
	say("%s drops the %s." % [who, what] if held.count <= 1 else "%s drops %s." % [who, what])
	return true


func _front_cell() -> Vector2i:
	return player.cell + player.DIRS[player.facing]


## True if the tile in front of the party could currently take a dropped item (an
## item already there is fine: the tile holds a pile).
func can_drop_on_floor() -> bool:
	var front := _front_cell()
	return not (DungeonMap.is_blocked(front) or DungeonMap.is_occupied(front) or DungeonMap.is_altar(front))


## The top of what lies in front, if the party could pick it up from here (the same rule as a click on the world), or null.
func floor_item() -> RefCounted:
	var front := _front_cell()
	return dungeon.item_at(front) if can_drop_on_floor() and not dungeon.reliquary_rising(front) else null


## Take that whole stack onto the cursor. Returns it, or null.
func take_from_floor() -> RefCounted:
	var stack := floor_item()
	if stack == null:
		return null
	dungeon.take_item(_front_cell())
	stack.origin = {}
	cursor.hold(stack)
	Events.send(get_tree(), "item_picked_up", [stack.def, stack.count])
	refresh()
	return stack


func drop_on_floor(item) -> void:
	dungeon.place_item(_front_cell(), item)
	refresh()
