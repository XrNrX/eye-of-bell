extends Node3D
## Grid-based first-person movement.
## W/S = forward/back, A/D = strafe, Q/E = turn 90 degrees, F = open door / pull lever,
## 1-8 = use that quick slot (hero 1 = keys 1-2, hero 2 = 3-4...; see party.gd), left click = pick up/put down the
## item on the tile in front, onto the cursor (see cursor_item.gd).
## Every move/turn is tweened; movement input is ignored while a tween is running.

const LootMenu := preload("res://scripts/loot_menu.gd")
const CampfireMenu := preload("res://scripts/campfire_menu.gd")
const NotePanel := preload("res://scripts/note_panel.gd")
const SaveData := preload("res://scripts/save_data.gd")
const Events := preload("res://scripts/game_events.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const ItemDef := preload("res://scripts/item_def.gd")
const ItemStack := preload("res://scripts/item_stack.gd")
const TORCH := "res://data/items/torch.tres"  # What a wall sconce gives back (with the time left on it).

const MOVE_TIME := 0.2  # Seconds per step or turn.

# Grid directions (x, z) indexed by facing. Facing increases when turning left,
# which matches positive rotation around Y.
const DIRS: Array[Vector2i] = [
	Vector2i(0, -1),  # 0: north (-Z)
	Vector2i(-1, 0),  # 1: west
	Vector2i(0, 1),   # 2: south
	Vector2i(1, 0),   # 3: east
]

var cell: Vector2i = DungeonMap.START_TILE
var facing: int = DungeonMap.START_FACING
var yaw_degrees: float  # Accumulated (unwrapped) yaw so turn tweens take the short way.
var tween: Tween
var interact_was_down := false  # So holding F triggers once, not every frame.
var quick_was_down := [false, false, false, false, false, false, false, false]  # Same for the 1-8 quick-slot keys.

# The dungeon (for item_at/take_item/place_item, which need return values, so we
# call them directly) and the cursor overlay (what's currently "held"). Both are
# optional: if either scene is removed, items just stop being interactive.
var dungeon: Node
var held := false  # An ambush is building up or turning the party round (ambush_field.gd): every command is ignored.
var cursor: Node
var party: Node  # Where keys in backpacks are looked for (see _take_key).


func _ready() -> void:
	add_to_group("player")  # Lets other singletons (e.g. inventory_screen.gd) find us.
	yaw_degrees = facing * 90.0
	rotation_degrees.y = yaw_degrees
	position = DungeonMap.cell_to_world(cell)
	# Deferred: CursorItem is declared after us in main.tscn, so its _ready() (which
	# adds it to the group) hasn't run yet at this point -- call_deferred waits until
	# every sibling's _ready() this frame has finished, regardless of node order.
	call_deferred("_find_singletons")
	_report_position()


func _find_singletons() -> void:
	dungeon = get_tree().get_first_node_in_group("dungeon")
	cursor = get_tree().get_first_node_in_group("cursor")
	party = get_tree().get_first_node_in_group("party")


## Left click: pick up the item on the tile in front of us onto the cursor, or (if
## already holding one) put it down there -- Eye-of-the-Beholder style. Whether the
## click actually landed on the item's sprite doesn't matter, only that it's there;
## see the summary for why (headless-testable determinism over pixel-precise picking).
## Shift+click (empty-handed) sends the item straight to the party instead: see Party.stow.
## A left click on the 3D view (game_view.gd passes it on; the frame and panels never reach
## it). Shift+click sends a floor item to the party instead of the cursor.
func world_click(shift := false) -> void:
	if held:
		return
	var front := cell + DIRS[facing]
	# A click (or a tap on a phone) on a lever does what F does, and before anything else, as F does: a lever and a wall sconce can share
	# a wall face (the Demo Level has one), and the sconce must not swallow the click.
	if not DungeonMap.lever_at(cell, facing).is_empty():
		_interact()
		return
	if _touch_runes():
		return
	if _click_sconce():
		return
	if _touch_skull() or _search_remains(true):
		return
	# A click on a closed door opens (or unlocks) it, as F does.
	if DungeonMap.is_door(front) and not DungeonMap.open_doors.has(front) and not DungeonMap.is_portcullis(front) and not DungeonMap.is_sealed(front):
		_interact()
		return
	if DungeonMap.is_sealed(front) and not DungeonMap.open_doors.has(front):
		_say("The seal holds the door.")
		return
	if DungeonMap.is_portcullis(front) and not DungeonMap.open_doors.has(front):
		_say("The portcullis won't budge.")  # Clicking the grate: it only answers to its switch.
		return
	if DungeonMap.is_destructible(front):
		_say("The wall is cracked.")  # A hint: something heavy, or a blast, might break it.
		return
	if DungeonMap.is_corrupted(front):
		_say("The stone is alive with pulsing green veins.")
		return
	if _click_trap(front):
		return
	if _click_campfire(front):
		return
	if _click_brazier(front):
		return
	if _click_altar(front):
		return
	_click_item(shift)


## A hero's name over a bedroll was clicked: if they have a level waiting (or points to spend), the party makes camp and they
## go first; otherwise their pack and sheet open.
func click_camper(slot: int) -> void:
	if party == null or party.member(slot) == null:
		return
	var m = party.member(slot)
	var camp := get_tree().get_first_node_in_group("camp")
	if camp != null and (party.level_up_ready(m) or m.points > 0):
		var why: String = party.camp_refusal()
		if why != "":
			_say(why)
		elif camp.begin():
			camp.click_hero(slot)
		return
	get_tree().call_group("inventory", "show_screen", slot, true)


## A left click on the campfire on the tile in front opens its pop-up (campfire_menu.gd: make camp, cook). Returns whether there was
## a fire to answer, and the pop-up through `last_campfire_menu` (tests read it). The pop-up sits in the middle of the 3D view.
func _click_campfire(front: Vector2i) -> bool:
	if not DungeonMap.is_campfire(front) or party == null:
		return false
	for old in get_tree().get_nodes_in_group("campfire_menu"):
		old.close()
	var menu := CampfireMenu.new()
	menu.setup(party, self)
	last_campfire_menu = menu
	var popups := get_tree().get_first_node_in_group("popups")
	var preferred := func(size: Vector2) -> Vector2:
		return Vector2(320, 140) - size / 2.0
	if popups:
		popups.open_popup(menu, preferred)
	else:  # No pop-up layer (a bare test scene).
		var layer := CanvasLayer.new()
		layer.layer = 16
		add_child(layer)
		layer.add_child(menu)
		menu.position = preferred.call(menu.get_combined_minimum_size())
	return true


## The wall sconce on the wall in front (docs/design/expansion_design.md 7l.2), clicked on the 3D view. An empty hand takes the torch
## out of a lit or unlit one (a torch with the time it has left, 120 s for one the level started with) and leaves a bare bracket; a
## torch on the cursor goes into an empty bracket and lights it for good, keeping its time. Returns whether there was a sconce
## to answer. (Lighting one is the right click: `_light_sconce`.)
func _click_sconce() -> bool:
	if dungeon == null or cursor == null:
		return false
	var key := Vector3i(cell.x, cell.y, facing)
	var state: int = dungeon.sconce_at(key)
	if state < 0:
		return false
	if cursor.is_holding():
		var held: RefCounted = cursor.held
		if state != DungeonMap.SCONCE_EMPTY:
			_say("The bracket is taken.")
		elif not held.def.fits_sconce:
			_say("That won't hang there.")
		elif dungeon.hang_sconce_torch(key, held):
			if held.count <= 0:
				cursor.release()
			else:
				cursor.refresh()
			_cue("drop")
			_say("You hang the torch in the bracket." if dungeon.sconce_at(key) == DungeonMap.SCONCE_LIT else "You hang the torch. It will not catch here.")
		return true
	if state == DungeonMap.SCONCE_EMPTY:
		_say("The bracket is empty.")
		return true
	cursor.hold(dungeon.take_sconce_torch(key, load(TORCH)))
	_cue("pickup")
	_say("You lift the torch from its bracket.")
	return true


## Right click on the sconce in front: light an unlit one from a lit torch or candle a hero holds. It stays lit. Returns whether
## there was a sconce to answer.
func _light_sconce() -> bool:
	if dungeon == null or party == null:
		return false
	var key := Vector3i(cell.x, cell.y, facing)
	var state: int = dungeon.sconce_at(key)
	if state < 0:
		return false
	if state == DungeonMap.SCONCE_LIT:
		_say("It is already burning.")
	elif state == DungeonMap.SCONCE_EMPTY:
		_say("The bracket is empty.")
	else:
		var holder = null
		for m in party.members:
			if m.is_alive() and m.held().any(func(h): return h != null and h.def.is_light()):
				holder = m
				break
		if holder == null:
			_say("You have nothing lit to light it with.")
		elif dungeon.sconce_blocked(Vector2i(key.x, key.y)):
			_say("The air here hates fire.")
		elif dungeon.light_sconce(key):
			_say("%s lights the sconce." % holder.name())
	return true


## Runes showing in the dark on the wall in front: touching them (a click or F) opens it. Returns whether there were any.
func _touch_runes() -> bool:
	if dungeon == null or not dungeon.read_runes(cell, facing):
		return false
	_say("The stone gives way.")
	return true


## The skull in the arch in front, touched (F, or a click with nothing on the cursor). Returns whether there was one.
func _touch_skull() -> bool:
	if dungeon == null or (cursor != null and cursor.is_holding()):
		return false
	match dungeon.touch_skull(cell, facing):
		"open":
			_say("The skull turns. The wall sinks.")
		"old":
			_say("An old skull. It does not move.")
		"empty":
			_say("The niche is empty.")
		"fuse":
			_say("The skull rattles. Something hisses.")
		"jewel", "dud":
			_take_from_skull("A stone comes loose from its eye.")
		"lamp":
			_take_from_skull("The skull comes away, still alight.")
		_:
			return false
	return true


## The body slumped on the tile in front (remains_field.gd), searched with F or a click with nothing on the cursor. One already gone
## through lets a click reach whatever lies on its tile; a note can be read again. Returns whether there was a body to answer.
func _search_remains(clicked := false) -> bool:
	var front := cell + DIRS[facing]
	if dungeon == null or party == null or (clicked and cursor != null and cursor.is_holding()) or DungeonMap.is_occupied(front) or DungeonMap.is_blocked(front):
		return false
	var body: Dictionary = dungeon.remains.body_at(front)
	if body.is_empty():
		return false
	if DungeonMap.remains_searched.has(front):
		if clicked and dungeon.item_at(front) != null:
			return false
		if DungeonMap.remains_searched[front] == "note":
			_read_note(body.entry.get("text", ""))
		else:
			_say("There is nothing left here.")
		return true
	if party.fight.in_fight:
		_say("Not in the middle of a fight.")
		return true
	var m = party.searcher()
	if m == null:
		return false
	var found: Dictionary = dungeon.remains.search(front, party, m)
	if found.kind == "note":
		_read_note(found.text)
	return true


## A note's panel, in the middle of the 3D view.
func _read_note(text: String) -> void:
	for old in get_tree().get_nodes_in_group("note_panel"):
		old.close()
	var panel := NotePanel.new()
	panel.setup(self, text)
	var popups := get_tree().get_first_node_in_group("popups")
	if popups:
		popups.open_popup(panel, func(size: Vector2) -> Vector2: return Vector2(320, 140) - size / 2.0)
	else:
		add_child(panel)


## What a skull gives goes into the first pack with room, else on the floor at the party's feet.
func _take_from_skull(line: String) -> void:
	var stack: RefCounted = dungeon.take_skull_loot(cell, facing)
	_say(line)
	_cue("pickup")
	Events.send(get_tree(), "item_picked_up", [stack.def, 1])
	var stowed: String = party.stow_in_backpack(stack) if party != null else ""
	if stowed != "":
		_say(stowed)
	if stack.count > 0:
		dungeon.place_item(cell, stack)


## A brazier on the tile in front, clicked with an empty hand (and nothing lying there to pick up): a burning one is snuffed; a dark
## one is lit only by a torch taken from a wall, burning in a living hero's hand. Returns whether there was a brazier to answer.
func _click_brazier(front: Vector2i) -> bool:
	if dungeon == null or party == null or cursor == null or cursor.is_holding() or not DungeonMap.brazier_lit.has(front):
		return false
	if DungeonMap.is_blocked(front) or DungeonMap.is_occupied(front) or dungeon.item_at(front) != null:
		return false
	if DungeonMap.brazier_lit[front]:
		dungeon.set_brazier(front, false)
		_cue("sizzle")
		_say("You snuff the brazier.")
		return true
	var holder = null
	for m in party.members:
		if holder == null and m.is_alive() and m.held().any(func(h): return h != null and h.def.is_light() and h.from_wall and not party.snuffed(h)):
			holder = m
	if dungeon.flame_blocked(front):
		_say("The air here hates fire.")
	elif holder == null:
		_say("It needs a torch from the wall.")
	elif dungeon.ignite_brazier(front):
		_say("%s lights the brazier." % holder.name())
	return true


## An offering altar on the tile in front. A held item it asks for goes on it (one of a stack) and stays there for good; anything else
## is refused and stays on the cursor. Returns whether there was an altar to answer.
func _click_altar(front: Vector2i) -> bool:
	if dungeon == null or not DungeonMap.is_altar(front):
		return false
	var fed: bool = dungeon.item_at(front) != null
	if cursor == null or not cursor.is_holding():
		_say("The altar keeps what it was given." if fed else "A bare stone altar. It waits.")
	elif fed:
		_say("The altar will take no more.")
	elif not DungeonMap.altar_takes(front, cursor.held.def):
		_cue("bump")
		_say("The altar ignores your offering.")
	else:
		var piece: RefCounted = cursor.held.take_one()
		if cursor.held.count <= 0:
			cursor.release()
		else:
			cursor.refresh()
		_cue("drop")
		_say("The altar takes the offering.")
		dungeon.place_item(front, piece)  # Last: the pile's news may solve a puzzle, whose message follows ours.
	return true


## An armed trap in front, clicked with an empty hand: pick it up, disarmed. Returns whether it did.
func _click_trap(front: Vector2i) -> bool:
	var traps := get_tree().get_first_node_in_group("traps")
	if traps == null or cursor == null or cursor.is_holding() or traps.armed_at(front) == null or DungeonMap.is_occupied(front):
		return false
	var def: Resource = traps.disarm(front)
	cursor.hold(ItemStack.of(def, 1))
	_cue("pickup")
	_say("You disarm the %s and pick it up." % str(def.display_name).to_lower())
	return true


func _click_item(shift := false) -> void:
	if dungeon == null or cursor == null:
		return
	var front := cell + DIRS[facing]
	if DungeonMap.is_blocked(front) or DungeonMap.is_occupied(front) or dungeon.reliquary_rising(front):
		return
	if cursor.is_holding() and cursor.held.def.type == ItemDef.Type.TRAP and not DungeonMap.PLATES.any(func(p): return p.cell == front):  # A trap put down in front is set there (the Thief, fastest); on a plate it is only a weight.
		var party_node := get_tree().get_first_node_in_group("party")
		if party_node != null:
			party_node.set_trap_from_cursor(cursor)
		return
	if cursor.is_holding():  # Goes on top of anything already there (a tile holds a pile).
		var stack: RefCounted = cursor.release()
		dungeon.place_item(front, stack)
		_cue("drop")
		_say("You put down the %s." % stack.label())
	else:
		var stack: RefCounted = dungeon.item_at(front)
		if stack == null:
			return
		if shift and party:
			_stow(front, stack)
			return
		dungeon.take_item(front)
		Events.send(get_tree(), "item_picked_up", [stack.def, stack.count])
		# A thrown item goes home to the hand or quick slot it was thrown from, if that
		# slot is free (or holds the same stack); otherwise it comes onto the cursor.
		var home: String = party.return_to_origin(stack) if party else ""
		_cue("pickup")
		if home != "":
			_say(home)
			return
		stack.origin = {}  # On the cursor it has no home any more.
		# A key goes straight into a party member's backpack (the first with room), and only stays on the
		# cursor if every pack is full.
		if party and stack.def.type == ItemDef.Type.KEY:
			get_tree().call_group("hud", "show_banner", "Key picked up!")
			var packed: String = party.stow_in_backpack(stack)
			if packed != "" and stack.count <= 0:
				_say("Key picked up! %s" % packed)  # "Fighter stows the key."
				return
		cursor.hold(stack)
		_say("You pick up the %s." % stack.label())


## Right click on the 3D view: if an item lies on the tile in front, open the loot pop-up next to the mouse (screen position `at`), to
## choose who carries it (loot_menu.gd). Returns the pop-up, or null if there was nothing to take.
func world_right_click(at := Vector2(320, 140)) -> Node:
	if held or dungeon == null or party == null:
		return null
	if _light_sconce():
		return null
	var front := cell + DIRS[facing]
	if DungeonMap.is_blocked(front) or DungeonMap.is_occupied(front) or dungeon.item_at(front) == null or dungeon.reliquary_rising(front) or DungeonMap.is_altar(front):
		return null
	for old in get_tree().get_nodes_in_group("loot_menu"):
		old.close()
	var menu := LootMenu.new()
	menu.setup(party, dungeon, self, front)
	var popups := get_tree().get_first_node_in_group("popups")
	var preferred := func(size: Vector2) -> Vector2:
		return at + Vector2(8, -size.y / 2.0)  # Just right of the mouse, level with it.
	if popups:
		popups.open_popup(menu, preferred)
	else:  # No pop-up layer (a bare test scene).
		var layer := CanvasLayer.new()
		layer.layer = 16
		add_child(layer)
		layer.add_child(menu)
		menu.position = preferred.call(menu.get_combined_minimum_size())
	return menu


## Shift+click: the party takes the item without it passing through the cursor. What
## doesn't fit anywhere stays on the floor.
func _stow(front: Vector2i, stack: RefCounted) -> void:
	var had: int = stack.count
	var worn: String = party.equip_best(stack)  # Armour goes on whoever gains the most defence...
	if worn != "":
		if stack.count <= 0:
			dungeon.take_item(front)
		Events.send(get_tree(), "item_picked_up", [stack.def, had - stack.count])
		_say(worn)
		return
	var message: String = party.stow(stack)  # ...otherwise into a backpack, as any item.
	if message != "":
		_cue("pickup")
	if stack.count < had:
		Events.send(get_tree(), "item_picked_up", [stack.def, had - stack.count])
	if stack.count <= 0:
		dungeon.take_item(front)  # All of it went; remove the empty stack from the pile.
	if message == "":
		message = "There's no room for the %s." % stack.def.display_name.to_lower()
	elif stack.count > 0:
		message += " (Some won't fit.)"
	_say(message)


func _process(_delta: float) -> void:
	# F is edge-triggered: track it even while busy so a held key doesn't repeat.
	var interact_down := Input.is_physical_key_pressed(KEY_F)
	var interact_pressed := interact_down and not interact_was_down
	interact_was_down = interact_down

	# 1-8: use that quick slot (two per hero, in party order). Real time, so this works mid-move too.
	var loot_open := get_tree().get_first_node_in_group("loot_menu") != null or get_tree().get_first_node_in_group("campfire_menu") != null  # Their number keys choose rows instead (loot_menu.gd, campfire_menu.gd).
	for i in 8:
		var down := Input.is_physical_key_pressed(KEY_1 + i) and not Input.is_physical_key_pressed(KEY_SHIFT)  # (Shift+1..4 open the character sheets.)
		if down and not quick_was_down[i] and not loot_open and not held:
			if party != null and (i >> 1) < party.members.size():
				party.use_quick(party.members[i >> 1].slot, i & 1)  # (The heroes in order: a minion among them has no keys.)
		quick_was_down[i] = down
	if held:
		return

	# Busy animating: ignore input.
	if tween and tween.is_running():
		return

	if interact_pressed:
		_interact()
		return

	# Polling (instead of key events) lets you hold a key to keep walking.
	if Input.is_physical_key_pressed(KEY_W):
		command("forward")
	elif Input.is_physical_key_pressed(KEY_S):
		command("back")
	elif Input.is_physical_key_pressed(KEY_A):
		command("strafe_left")
	elif Input.is_physical_key_pressed(KEY_D):
		command("strafe_right")
	elif Input.is_physical_key_pressed(KEY_Q):
		command("turn_left")
	elif Input.is_physical_key_pressed(KEY_E):
		command("turn_right")


## One step or turn, ignored while another is still animating. The keys above and the
## on-screen arrows (move_arrows.gd) both come through here.
## kind: forward, back, strafe_left, strafe_right, turn_left, turn_right.
func command(kind: String) -> void:
	if held or (tween and tween.is_running()):
		return
	var camp = get_tree().get_first_node_in_group("camp")
	if camp != null and camp.consumes_move():  # Any step or turn ends a rest (and the key that did it goes no further).
		return
	match kind:
		"forward": _try_move(DIRS[facing])
		"back": _try_move(DIRS[(facing + 2) % 4])
		"strafe_left": _try_move(DIRS[(facing + 1) % 4])  # Left of facing.
		"strafe_right": _try_move(DIRS[(facing + 3) % 4])
		"turn_left": _turn(1)
		"turn_right": _turn(-1)


var last_campfire_menu: Node   # The campfire pop-up opened last (a test reads it).
var _fire_msg_at := -10000   # When "The fire is in the way." was last said.
var _web_msg_at := -10000   # When "stuck in the web" was last said (so held keys do not fill the log).


## Does a monster keep the party where it stands (Party.held_fast)? Says so if it does.
func _held_fast(turning: bool) -> bool:
	var party := get_tree().get_first_node_in_group("party")
	var why: String = party.held_fast(turning) if party != null else ""
	if why == "":
		return false
	_cue("bump")
	if Time.get_ticks_msec() - _web_msg_at > 1500:
		_web_msg_at = Time.get_ticks_msec()
		_say(why)
	return true


## Step one tile in grid direction `dir`, unless a wall is in the way.
func _try_move(dir: Vector2i) -> void:
	var party_node := get_tree().get_first_node_in_group("party")
	if party_node != null and party_node.has_method("is_webbed") and party_node.is_webbed():  # Stuck in a spider's web: no stepping (turning is free).
		_cue("bump")
		if Time.get_ticks_msec() - _web_msg_at > 1500:
			_web_msg_at = Time.get_ticks_msec()
			_say("You are stuck fast in the web.")
		return
	if party_node != null and party_node.has_method("is_grabbed") and party_node.is_grabbed():  # Held by a monster's tentacles: the same, no stepping.
		_cue("bump")
		if Time.get_ticks_msec() - _web_msg_at > 1500:
			_web_msg_at = Time.get_ticks_msec()
			_say("The tentacles hold you fast.")
		return
	if _held_fast(false):
		return
	var target := cell + dir
	if DungeonMap.is_blocked(target) or DungeonMap.is_occupied(target):  # Walls, closed doors, monsters.
		_cue("bump")  # (audio.gd limits how often, so holding W against a wall isn't a drum roll.)
		return
	if DungeonMap.is_sealed(target):  # A sealed door still open for whoever stood in it: nobody new steps in.
		_cue("bump")
		_say("The seal holds the door.")
		return
	if DungeonMap.is_brazier(target):
		_cue("bump")
		if Time.get_ticks_msec() - _fire_msg_at > 1500:
			_fire_msg_at = Time.get_ticks_msec()
			_say("The brazier is in the way.")
		return
	if DungeonMap.is_altar(target):
		_cue("bump")
		if Time.get_ticks_msec() - _fire_msg_at > 1500:
			_fire_msg_at = Time.get_ticks_msec()
			_say("The altar is in the way.")
		return
	if DungeonMap.is_campfire(target):
		_cue("bump")
		if Time.get_ticks_msec() - _fire_msg_at > 1500:
			_fire_msg_at = Time.get_ticks_msec()
			_say("The fire is in the way.")
		return
	cell = target
	_cue("step")
	_report_position()
	Events.send(get_tree(), "party_moved", [cell])
	get_tree().call_group("traps", "party_entered", cell)  # The party steps over its own armed traps (trap_field.gd).
	tween = create_tween()
	tween.tween_property(self, "position", DungeonMap.cell_to_world(cell), MOVE_TIME)
	tween.tween_callback(_arrive)


## A monster's tentacles haul the party in a straight line to `target` (Party.grab_party), `per_tile` seconds a tile. Each tile counts as a step
## taken (plates, traps, the map, `party_moved`), without the step sound. A step or turn under way is cut short; commands wait until it ends.
func drag_to(target: Vector2i, per_tile: float) -> void:
	var d := target - cell
	if d == Vector2i.ZERO or (d.x != 0 and d.y != 0):
		return
	if tween and tween.is_running():
		tween.kill()
	rotation_degrees.y = yaw_degrees  # (A turn cut short lands where it was going.)
	position = DungeonMap.cell_to_world(cell)
	var step := Vector2i(signi(d.x), signi(d.y))
	tween = create_tween()
	for i in absi(d.x) + absi(d.y):
		var next := cell + step * (i + 1)
		tween.tween_callback(func():
			cell = next
			_report_position()
			Events.send(get_tree(), "party_moved", [cell])
			get_tree().call_group("traps", "party_entered", cell))
		tween.tween_property(self, "position", DungeonMap.cell_to_world(next), per_tile).set_ease(Tween.EASE_IN)
	tween.tween_callback(_arrive)


## Where the party stands: the tile and the way it faces.
func save_state() -> Dictionary:
	return {"cell": [cell.x, cell.y], "facing": facing}


static func validate_state(d) -> String:
	if not d is Dictionary:
		return "The save has no player."
	var problem: String = SaveData.need(d, "cell", "cell", "saved player")
	if problem == "":
		problem = SaveData.need(d, "facing", "number", "saved player")
	if problem == "" and (int(d.facing) < 0 or int(d.facing) > 3):
		problem = "The saved player faces nowhere."
	return problem


func load_state(d: Dictionary) -> void:
	restore(SaveData.data_to_cell(d.cell), int(d.facing))


## Put the party at a cell and facing at once (loading a save).
func restore(new_cell: Vector2i, new_facing: int) -> void:
	if tween and tween.is_running():
		tween.kill()
	cell = new_cell
	facing = new_facing
	yaw_degrees = facing * 90.0
	rotation_degrees.y = yaw_degrees
	position = DungeonMap.cell_to_world(cell)
	_report_position()


## Tell the world which tile we're on, so pressure plates and switch doors react.
## Done when a step STARTS: we already count as standing on the new tile.
func _report_position() -> void:
	DungeonMap.player_cell = cell
	DungeonMap.mark_seen(cell, facing)  # The maps lift their fog over what the party can see.
	get_tree().call_group("dungeon", "refresh")


## Called when a step finishes: take the stairs if we're on them.
func _arrive() -> void:
	if DungeonMap.is_stairs(cell):
		Events.send(get_tree(), "level_completed")
		get_tree().call_group("level_complete", "show_screen")


## F: pull a lever on the wall in front of us, or open the door in front of us.
## Locked doors need (and use up) a key. The dungeon (group "dungeon") owns the
## door and lever nodes, so we just ask it.
func _interact() -> void:
	if not DungeonMap.lever_at(cell, facing).is_empty():
		get_tree().call_group("dungeon", "pull_lever", cell, facing)
		_say("You pull the lever.")
		return
	if _touch_runes() or _touch_skull() or _search_remains():
		return

	var front := cell + DIRS[facing]
	if DungeonMap.is_destructible(front):
		_say("The wall is cracked.")
		return
	if DungeonMap.is_corrupted(front):
		_say("The stone is alive with pulsing green veins.")
		return
	if not DungeonMap.is_door(front) or DungeonMap.open_doors.has(front):
		return
	if DungeonMap.is_sealed(front):
		_say("The seal holds the door.")  # Before anything else: no key is spent on it.
		return
	if DungeonMap.is_portcullis(front):
		_say("The portcullis won't budge.")  # Never by hand: only its linked lever or plate.
		return
	if DungeonMap.door_id(front) != "":
		_say("It won't budge.")  # Only its switches can open it.
		return
	if DungeonMap.is_locked(front):
		if _take_key() == null:
			_cue("door_locked")
			_say("The door is locked.")
			return
		DungeonMap.unlocked_doors[front] = true
		Events.send(get_tree(), "door_unlocked", [front])
		_cue("unlock")
		_say("You unlock the door.")
	get_tree().call_group("dungeon", "open_door", front)


## Use up a key to unlock a door: the one on the cursor if there is one, otherwise
## one from any party member's backpack. Returns it, or null if there is no key.
func _take_key() -> Resource:
	if cursor and cursor.holding_type(ItemDef.Type.KEY):
		return cursor.release().def
	if party:
		return party.take_key()
	return null


## Play a sound through the audio node (group "audio"), if the scene has one.
func _cue(sound: String) -> void:
	get_tree().call_group("audio", "play", sound)


## Show a message on the HUD (group "hud"), if there is one.
func _say(text: String) -> void:
	get_tree().call_group("hud", "show_message", text)


## Turn 90 degrees: +1 = left (counter-clockwise), -1 = right.
## An ambush takes the controls away, and gives them back.
func hold_input(on: bool) -> void:
	held = on


## Turned to face this tile (the nearer way of the two if it lies off a straight line), in this many seconds. The step under way goes on.
func face_cell(target: Vector2i, seconds: float) -> void:
	var d := target - cell
	if d == Vector2i.ZERO:
		return
	var dir := Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
	var turn := posmod(DIRS.find(dir) - facing + 1, 4) - 1  # -1 right, 0, 1 left, 2 about.
	if turn == 0:
		return
	facing = posmod(facing + turn, 4)
	yaw_degrees += 90.0 * turn
	DungeonMap.mark_seen(cell, facing)
	create_tween().tween_property(self, "rotation_degrees:y", yaw_degrees, seconds)


func _turn(direction: int) -> void:
	if _held_fast(true):
		return
	_cue("turn")
	facing = posmod(facing + direction, 4)
	DungeonMap.mark_seen(cell, facing)
	yaw_degrees += 90.0 * direction
	tween = create_tween()
	tween.tween_property(self, "rotation_degrees:y", yaw_degrees, MOVE_TIME)
