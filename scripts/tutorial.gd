extends CanvasLayer
## First-playthrough tips in New Game and the Demo Level (built on request): the first time something comes up (a door, a monster, a wounded
## hero, loot, a campfire...), the game is paused and a box says which key or click deals with it, with a gold outline round the
## button on the screen to press. A click, Space, Enter or Esc closes it. Each tip shows once on this machine (remembered with the
## other hints, as "tutorial.<id>"); SKIP ALL TIPS or Options "HINTS: OFF" stops them, and switching HINTS back on starts
## them again. game_view.gd adds this node when the level in use wants it (wanted()).
##
## The situations are checked in due(), in order of urgency; the words are TIPS. A tip is the game talking to the player, not a
## hero, so it names keys (the narrator's plain voice, docs/tone.md). Hero names come from the party, never typed.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Settings := preload("res://scripts/settings.gd")
const StonePanel := preload("res://scripts/stone_panel.gd")
const ItemDef := preload("res://scripts/item_def.gd")

const PREFIX := "tutorial."
const OFF := "tutorial.off"       # SKIP ALL TIPS was pressed.
const HEAL := "res://data/spells/heal.tres"
const WIDTH := 340.0               # The box, kept inside the 3D view so the party panels it points at stay clear.
const GAP := 1.2                  # Seconds of play between one tip closing and the next.
const READ_TIME := 0.4            # A press this soon after a tip opens is ignored, so a click already on its way doesn't eat it.
const SIGHT := 2                  # A monster this many tiles ahead brings up the fighting tip.
const HURT_BELOW := 0.75          # A hero under this share of their HP brings up the healing tip.
const MAP_AFTER := 14             # Steps before the map tip...
const SAVE_AFTER := 30            # ...and the saving tip.
const TEXT := Color("c9c0a4")     # Palette bone_300.
const GOLD := Color("f5cf80")     # Palette torch_300.
const MUTED := Color("9c9278")    # Palette bone_500.

## id -> [title, body]. {name}, {target} are filled in with heroes' names.
const TIPS := {
	"move": ["MOVING", "W and S walk forward and back.\nA and D step sideways.\nQ and E turn.\n\nThe arrow buttons under the view do the same."],
	"door": ["A DOOR", "Face the door and left-click it to open it.\nF does the same."],
	"locked": ["A LOCKED DOOR", "This one needs a key. Find one, then face the door and left-click it."],
	"portcullis": ["AN IRON GATE", "Gates won't open by hand. Look for a lever on a wall, or a plate in the floor."],
	"cracked": ["A CRACKED WALL", "Something heavy could break it. Swing the war hammer at it, or cast Fireball."],
	"corrupted": ["A LIVING WALL", "Weapons won't harm it. Click the holy symbol in {name}'s hand and cast Bless while facing it."],
	"plate": ["A PRESSURE PLATE", "Stand on it, or leave something heavy on it, to hold it down."],
	"lever": ["A LEVER", "Face it and left-click to pull it, or press F. It raises a gate somewhere close."],
	"item": ["SOMETHING ON THE FLOOR", "Left-click the view to pick it up.\nRight-click to choose who carries it.\nShift+click to send it straight to a pack."],
	"holding": ["IN YOUR HAND", "Click a hero's portrait to put it in their pack.\nShift+click the portrait to wear or wield it.\nOr click one of their hand or quick slots."],
	"key": ["A KEY", "The party keeps it. Face a locked door and left-click it."],
	"inventory": ["PACKS AND STATS", "Click a portrait, or press I, to open a hero's pack.\nPress C for their character sheet."],
	"enemy": ["A MONSTER!", "Left-click a hero's weapon (the box beside their portrait) to attack.\nThe top two heroes fight up close. The two behind throw, shoot or cast.\nEach must recover before striking again."],
	"spells": ["MAGIC", "Click the spellbook in {name}'s hand, then pick a spell. It strikes whatever is ahead. Spells use mana (the lower bar)."],
	"ability": ["WHAT {name} CAN DO", "Click the round mark beside {name}'s name for the things only they can do."],
	"hurt": ["{target} IS HURT", "Click the holy symbol in {name}'s hand, choose Heal, then click {target}'s portrait."],
	"potion": ["{target} IS HURT", "Press the number key of a quick slot holding food or a potion, or Shift+right-click one in the pack to use it."],
	"dead": ["{target} HAS FALLEN", "A Scroll of Resurrection brings them back. Pick one up and click their portrait with it."],
	"campfire": ["A CAMPFIRE", "Left-click the fire to rest, cook and level up."],
	"remains": ["A BODY", "Left-click the body, or press F, to search it. Some have something useful. Some have something worse."],
	"level": ["A LEVEL IS WAITING", "The gold mark on a portrait means that hero can level up.\nClick a campfire and choose LEVEL UP, or use a bedroll and then click their bed."],
	"map": ["THE MAP", "Press M to see the whole map. Tab hides the small one."],
	"save": ["SAVING", "Press F5 to save and L to load.\nEsc opens the menu."],
}

static var disabled := false        # Tests switch the tips off.
static var allow_headless := false  # A headless run (the tests) gets no tips unless its own check asks: a tip pauses the game.

var party: Node
var player: Node
var gap_left := 0.8
var current := ""              # The tip on screen, or "".
var shown_for := 0.0
var steps := 0
var last_cell := Vector2i(-999, -999)
var met_enemy := false
var picked_up := false

var root: Control
var box: PanelContainer
var title: Label
var body: Label
var outlines: Array = []       # The gold rectangles round what to click.


## Should this level run the tips? (New Game's floor or the Demo Level, hints on, not skipped.)
static func wanted() -> bool:
	if disabled or DungeonMap.level_id != DungeonMap.FLOOR_1_ID and DungeonMap.level_id not in DungeonMap.DEMO_LEVELS:
		return false
	if DisplayServer.get_name() == "headless" and not allow_headless:
		return false
	return not Settings.hint_seen(OFF) and Settings.show_hints


func _ready() -> void:
	layer = 17   # Over the HUD and pop-ups, under the map, the pause menu and the level's intro card.
	add_to_group("tutorial")
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP   # Nothing under the tip takes a click.
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.05, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	box = PanelContainer.new()
	box.add_theme_stylebox_override("panel", StonePanel.make())
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(col)
	title = _label(GOLD)
	col.add_child(title)
	body = _label(TEXT)
	body.add_theme_constant_override("line_spacing", 5)
	col.add_child(body)
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(foot)
	var go_on := _label(MUTED)
	go_on.autowrap_mode = TextServer.AUTOWRAP_OFF
	go_on.custom_minimum_size.x = 0
	go_on.text = "CLICK OR SPACE"
	go_on.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go_on.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(go_on)
	var skip := Button.new()
	skip.name = "Skip"
	skip.text = "SKIP ALL TIPS"
	skip.focus_mode = Control.FOCUS_NONE
	skip.add_theme_font_size_override("font_size", 8)
	skip.pressed.connect(skip_all)
	foot.add_child(skip)


func _label(colour: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH - 20.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _exit_tree() -> void:
	if current != "" and get_tree() != null:
		get_tree().paused = false


func _process(delta: float) -> void:
	if current != "":
		shown_for += delta
		return
	if get_tree().paused:   # The inventory, a menu, the intro card: wait for the game itself.
		return
	party = get_tree().get_first_node_in_group("party")
	player = get_tree().get_first_node_in_group("player")
	if party == null or player == null or player.held:  # (Never over an ambush's build-up.)
		return
	if player.cell != last_cell:
		last_cell = player.cell
		steps += 1
	gap_left -= delta
	if gap_left > 0.0 or party.camping or not get_tree().get_nodes_in_group("loot_menu").is_empty():
		return
	var next := due()
	if not next.is_empty():
		show_tip(next.id, next.get("names", {}), next.get("outline", []))


static func seen(id: String) -> bool:
	return Settings.hint_seen(PREFIX + id)


## The tip the moment calls for, or {}: {"id", "names": {name, target}, "outline": [Rect2]}. Only tips not yet seen.
func due() -> Dictionary:
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	var cursor := get_tree().get_first_node_in_group("cursor")
	var holding: bool = cursor != null and cursor.is_holding()
	if not seen("move"):
		return {"id": "move"}
	# A hero down, then a monster, then a wound.
	for m in party.members:
		if not m.is_alive() and not seen("dead"):
			return {"id": "dead", "names": {"target": m.name()}, "outline": _portrait(m)}
	var enemy := _monster_ahead()
	if enemy:
		met_enemy = true
		if not seen("enemy"):
			return {"id": "enemy", "outline": _front_hands()}
	var hurt := _hurt_tip()
	if not hurt.is_empty():
		return hurt
	if met_enemy and not enemy and not seen("spells"):
		for m in party.members:
			for h in m.hands.size():
				if m.is_alive() and m.hands[h] != null and m.hands[h].def.source_path().ends_with("spellbook.tres"):
					return {"id": "spells", "names": {"name": m.name()}, "outline": _hand(m, h)}
	if met_enemy and not enemy and not seen("ability"):
		for m in party.members:
			if m.is_alive() and not m.def.abilities.is_empty() and _panel(m.slot).has("ability_button"):
				return {"id": "ability", "names": {"name": m.name()}, "outline": [_panel(m.slot).ability_button.get_global_rect()]}
	if holding:
		picked_up = true
		if cursor.held.def.type != ItemDef.Type.KEY and not seen("holding"):
			return {"id": "holding", "outline": _all_portraits()}
	if not seen("key") and _carries_key():
		return {"id": "key"}
	# What is in front.
	if not DungeonMap.lever_at(player.cell, player.facing).is_empty() and not seen("lever"):
		return {"id": "lever"}
	if DungeonMap.is_door(front) and not DungeonMap.open_doors.has(front):
		var kind := "door"
		if DungeonMap.is_portcullis(front) or DungeonMap.door_id(front) != "":
			kind = "portcullis"
		elif DungeonMap.is_locked(front):
			kind = "locked"
		if not seen(kind):
			return {"id": kind}
	if DungeonMap.is_destructible(front) and not seen("cracked"):
		return {"id": "cracked"}
	if DungeonMap.is_corrupted(front) and not seen("corrupted"):
		for m in party.members:
			for h in m.hands.size():
				if m.is_alive() and m.def.magic == ItemDef.Magic.DIVINE and m.hands[h] != null and m.hands[h].def.type == ItemDef.Type.FOCUS:
					return {"id": "corrupted", "names": {"name": m.name()}, "outline": _hand(m, h)}
	if DungeonMap.PLATES.any(func(p): return p.cell == front) and not seen("plate"):
		return {"id": "plate"}
	if DungeonMap.is_campfire(front) and not seen("campfire"):
		return {"id": "campfire"}
	if dungeon != null and not enemy and not seen("remains") and not DungeonMap.remains_searched.has(front) and not dungeon.remains.body_at(front).is_empty():
		return {"id": "remains"}
	if dungeon != null and not holding and not DungeonMap.is_blocked(front) and dungeon.item_at(front) != null and not seen("item"):
		return {"id": "item"}
	for m in party.members:
		if party.level_up_ready(m) and not enemy and not seen("level"):
			return {"id": "level", "outline": _portrait(m)}
	if picked_up and not holding and not seen("inventory"):
		return {"id": "inventory", "outline": _all_portraits()}
	if steps > MAP_AFTER and not enemy and not seen("map"):
		return {"id": "map"}
	if steps > SAVE_AFTER and not enemy and not seen("save"):
		return {"id": "save"}
	return {}


## A living monster up to SIGHT tiles straight ahead, or right beside the party.
func _monster_ahead() -> bool:
	for i in range(1, SIGHT + 1):
		var cell: Vector2i = player.cell + player.DIRS[player.facing] * i
		if DungeonMap.is_blocked(cell):
			break
		if _monster_at(cell):
			return true
	for dir in player.DIRS:
		if _monster_at(player.cell + dir):
			return true
	return false


func _monster_at(cell: Vector2i) -> bool:
	var m = DungeonMap.occupied.get(cell)
	return m != null and is_instance_valid(m) and not m.dying


## The healing tip for the first badly hurt hero: the Cleric's Heal if it can be cast now, else food or a potion.
func _hurt_tip() -> Dictionary:
	for m in party.members:
		if not m.is_alive() or m.hp >= party.stats(m).max_hp * HURT_BELOW:
			continue
		for healer in party.members:
			for h in healer.hands.size():
				if not healer.is_alive() or healer.hands[h] == null or not (load(HEAL) in party.spells_in(healer.slot, h)):
					continue
				if party.can_afford(healer.slot, load(HEAL)) and not seen("hurt"):
					return {"id": "hurt", "names": {"name": healer.name(), "target": m.name()}, "outline": _hand(healer, h) + _portrait(m)}
		if not seen("hurt") and not seen("potion"):
			return {"id": "potion", "names": {"target": m.name()}, "outline": _portrait(m)}
	return {}


func _carries_key() -> bool:
	for m in party.members:
		for stack in m.backpack:
			if stack != null and stack.def.type == ItemDef.Type.KEY:
				return true
	return false


# --------------------------------------------------------------------------
# Where the things to click are on the screen (the party panels)
# --------------------------------------------------------------------------

func _panel(slot: int) -> Dictionary:
	var hud := get_parent().find_child("PartyHud", true, false) if get_parent() != null else null
	if hud == null:
		hud = get_tree().root.find_child("PartyHud", true, false)
	return hud.panels.get(slot, {}) if hud != null else {}


func _portrait(m) -> Array:
	var p := _panel(m.slot)
	return [p.portrait.get_global_rect()] if p.has("portrait") else []


func _hand(m, hand: int) -> Array:
	var p := _panel(m.slot)
	return [p.hands[hand].get_global_rect()] if p.has("hands") else []


func _all_portraits() -> Array:
	var out := []
	for m in party.members:
		out += _portrait(m)
	return out


## The weapon hands of the two front heroes (what to click to attack).
func _front_hands() -> Array:
	var out := []
	for m in party.members:
		if m.slot < 2 and m.is_alive():
			out += _hand(m, 0)
	return out


# --------------------------------------------------------------------------
# Showing and closing
# --------------------------------------------------------------------------

func show_tip(id: String, names := {}, outline := []) -> void:
	current = id
	shown_for = 0.0
	Settings.mark_hint(PREFIX + id)
	title.text = String(TIPS[id][0]).format(names).to_upper()
	body.text = String(TIPS[id][1]).format(names)
	for o in outlines:
		o.queue_free()
	outlines.clear()
	for rect in outline:
		var mark := ReferenceRect.new()
		mark.editor_only = false
		mark.border_color = GOLD
		mark.border_width = 2.0
		mark.position = rect.position - Vector2(2, 2)
		mark.size = rect.size + Vector2(4, 4)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(mark)
		outlines.append(mark)
	root.visible = true
	box.size = Vector2(WIDTH, 0)
	box.position = Vector2(320.0 - WIDTH / 2.0, 60)  # Centred over the 3D view.
	get_tree().paused = true


func close() -> void:
	if current == "":
		return
	current = ""
	root.visible = false
	gap_left = GAP
	get_tree().paused = false


func skip_all() -> void:
	Settings.mark_hint(OFF)
	close()
	queue_free()


func _input(event: InputEvent) -> void:
	if current == "":
		return
	if event is InputEventKey:
		if event.alt_pressed or event.keycode == KEY_ALT:   # Alt+Enter still switches the screen.
			return
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE] and shown_for >= READ_TIME:
			close()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var skip: Button = box.find_child("Skip", true, false)
		if skip.get_global_rect().has_point(event.position):
			return   # The button handles it.
		get_viewport().set_input_as_handled()
		if shown_for >= READ_TIME:
			close()
