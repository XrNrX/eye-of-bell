extends CanvasLayer
## Making camp (roadmap 7h.2; rules in docs/combat_design.md "Making camp"). A bedroll used where the party may (Party.camp_refusal) calls
## begin(); the 3D view is then covered by a near-black camp screen round a small fire with a bedroll for each hero, and for REST_SECONDS
## every living hero's HP and mana climb evenly to full. The rest ends by itself, by the Stop button, by any movement (Player.command asks
## consumes_move), or when a fight breaks it (interrupted: GameEvents.camp_ended(true)); what was gained is kept.
##
## Begin also: clears the Cleric's "shaken" and sickness, gives the rest of a running meal at once, clears spell recasts and starts
## Party.camping, which pauses every burn timer (Party._tick_lights, light_field.gd) and the slow mana regeneration. The end saves the game
## (not after an interruption; SaveGame refuses the test room and built levels).
##
## **Cooking (7h.3):** while camped, food with a `cooks_into` (raw rat meat, mouldy bread) can be cooked: the COOK button cooks every such stack the
## party carries, one by one (COOK_STEP s apart, each with a sizzle and a log line), or hold the food on the cursor and click the fire. Cooked
## food heals more and faster and carries no sickness (data/items/cooked_rat_meat.tres, toasted_bread.tres). A cook may burn the food
## (BURN_CHANCE): the same result and a line that says so.
##
## **Broken rests (7h.4; the chances, tiles and monsters are scripts/broken_rest.gd):** at 10, 20 and 30 s the dice say whether something has
## found the party. If so the fire spits for SPIT_SECONDS, then the rest ends as interrupted and one or two monsters stand two steps away.
## Stopping or stepping during the spit does not dodge it. Banter is quiet until the fight is over, then somebody grumbles ("rest_broken").
##
## **Campfire chats (7h.5; the lines are data/banter.json "campfire"):** CHAT_AT seconds into a rest the heroes talk, and SECOND_CHANCE of the
## time once more at SECOND_AT. What happened since the last camp is told to banter by _chat_context. A chat stands still while a level-up
## or the points page is open, and breaks off when the rest ends or the fire spits. After a fight that left the party badly hurt, where it
## could camp and has the means, the Fighter may ask for a fire ("camp_hint").
##
## A bedroll is a button: click it and that hero's pack and character sheet open (the inventory pauses the game, and so the camp). A
## hero with a level waiting (Party.level_up_ready) takes it by the fire during the rest, one at a time (see "Level-ups by the fire").
##
## A node made by game_view.gd, group "camp", canvas layer 3 (over the 3D view and its effects, under the frame, so the party panels stay
## usable). Art: art/camp/ (tools/art/gen_camp.py); the camp's numbers are the consts below.

const UiLayout := preload("res://scripts/ui_layout.gd")
const StonePanel := preload("res://scripts/stone_panel.gd")
const Settings := preload("res://scripts/settings.gd")
const Events := preload("res://scripts/game_events.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const ItemStack := preload("res://scripts/item_stack.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")
const Levelling := preload("res://scripts/levelling.gd")
const BrokenRest := preload("res://scripts/broken_rest.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")

const REST_SECONDS := 30.0
const COOK_STEP := 0.8          # Seconds between one stack and the next when cooking everything.
const BURN_CHANCE := 0.15       # A cosmetic mishap: the food is cooked all the same, and the line says it was burnt.
const SIZZLE_SCALE := 1.1
const SPIT_SECONDS := 0.6       # The fire spits, then the view cuts back to the dungeon.
const CHAT_AT := 4.0
const SECOND_AT := 14.0
const SECOND_CHANCE := 0.35
const CHAT_LATE := 6.0          # A chat that could not begin within this long of its time is let go.
const HINT_WAIT := 5.0          # Seconds after a fight before the Fighter asks for a fire...
const HINT_HP := 0.5            # ...if the living have no more than this share of their HP between them.
const REVIVED_FLAG := "banter.since.revived"  # Since the last camp: the class id of the hero last raised...
const SWORD_FLAG := "banter.since.sword"      # ...and of the one who found a legendary sword. ("banter.": they go along to the camp zone.)
const MOVE_LOCK := 0.35         # After the rest ends, a held movement key must not walk the party at once.
const DIR := "res://art/camp/"
const FIRE_AT := Vector2(208, 140)   # Where the fire stands in the camp screen (view units, 416x260).
const FIRE_SCALE := 1.5
const FLAME_WIDTH := 0.7
const BED_SIZE := Vector2(112, 84)
const BED_SPOTS := [Vector2(24, 44), Vector2(280, 44), Vector2(24, 138), Vector2(280, 138)]  # Hero positions 0 and 1 (the front pair) behind the fire.
const BG := Color(0.035, 0.028, 0.045)
const TEXT := Color("9c9278")        # bone_500
const GOLD := Color("f5cf80")        # torch_300
const INK := Color("0b0a10")
const GLOW := [Color(0.6, 0.37, 0.11, 0.05), Color(0.6, 0.37, 0.11, 0.07), Color(0.85, 0.6, 0.21, 0.08), Color(0.96, 0.81, 0.5, 0.07)]  # Stepped, never smooth.
const GLOW_RADII := [150.0, 112.0, 76.0, 44.0]

const LEVEL_SCREEN := preload("res://scenes/level_up_screen.tscn")  # One template for every hero (scripts/level_up_screen.gd).
const LevelUpScreen := preload("res://scripts/level_up_screen.gd")
const SCREEN_LAYER := 13  # Over the party panels (6) and the inventory (11), under the held item (15) and pop-ups (16).

var level_queue := []   # Members with a level still to take in this rest, in party order.
var level_member = null  # The hero the level-up screen is showing (their perk choice lands on them).
var screen: Control      # The level-up screen (scenes/level_up_screen.tscn), over the dimmed camp.
var points_panel: PanelContainer  # Allocate points (points_panel.gd): the level-up screen's points page (screen.points).
var points_offered := {}  # Members already offered the panel this rest (LATER means not again unasked).
var spend_button: Button
var hint: Label  # The line under the beds: what a click does now.

static var undisturbed := false  # Tests: no rest is ever broken (and no dice are rolled for it), and nobody hints at a fire after a fight.

var active := false
var elapsed := 0.0
var breaking := 0.0      # Seconds of the fire's spit left: something has found the party.
var watched := false     # A minion was standing when the party lay down.
var sheltered := false   # The last rest was broken, so this one is not.
var chats: Array = []    # The times of this rest's chats still to come.
var cooked := false      # Something was cooked in this rest.
var hint_wait := 0.0     # Seconds until the Fighter may ask for a fire (0: nothing waiting).
var move_lock := 0.0
var party: Node
var start_hp := {}      # Member -> HP when the rest began
var start_mana := {}
var anim_t := 0.0
var _hidden := []       # Nodes in "popup_avoid" (the corner map) hidden while camping: it would sit over a bedroll.

var root: Control
var picture: Control
var status: Label
var beds := []          # [{root, bed, portrait, name, hp_fill, mana_fill, note}] by hero position
var stop_button: Button
var cook_button: Button
var fire_hit: Control   # The fire as a click target (food held on the cursor).
var _cook_queue := []   # Entries still to cook ({stack, member, where, index}), a stack every COOK_STEP.
var _cook_wait := 0.0
var sizzles := []       # [{t}] sizzle animations playing over the fire
var sizzle_sheet: Texture2D
var sizzle_info := {"frames": 12, "fps": 14.0, "frame_w": 74, "frame_h": 69}
var textures := {}
var flame_sheet: Texture2D
var flame_info := {"frames": 8, "fps": 10.0, "frame_w": 48, "frame_h": 76}


func _ready() -> void:
	layer = 3
	add_to_group("camp")
	var bus := get_node_or_null("/root/GameEvents")
	if bus != null:
		bus.fight_ended.connect(_on_fight_ended)
		bus.hero_revived.connect(func(hero: int, _by_scroll: bool): _remember(REVIVED_FLAG, hero))
		bus.legendary_found.connect(func(item: Resource, hero: int):
			if str(item.get("blood")) == "cut" and not item.can_throw():
				_remember(SWORD_FLAG, hero))
		bus.food_cooked.connect(func(_def: Resource, _hero: int): cooked = true)


## Make camp. False if nobody is alive to rest. The caller has checked Party.camp_refusal().
func begin() -> bool:
	party = get_tree().get_first_node_in_group("party")
	if party == null or active:
		return false
	var living: Array = party.members.filter(func(m): return m.is_alive())
	if living.is_empty():
		return false
	active = true
	elapsed = 0.0
	breaking = 0.0
	sheltered = false
	cooked = false
	hint_wait = 0.0
	chats = [CHAT_AT]
	if randf() < SECOND_CHANCE:
		chats.append(SECOND_AT)
	watched = party.minions.any(func(m): return m.is_alive())
	party.camping = true
	for m in living:
		m.shaken_left = 0.0      # A camp clears "shaken", sickness...
		m.sick_left = 0.0
		m.sick_acc = 0.0
		if m.food_left > 0.0:     # ...gives the rest of a running meal at once...
			party.heal(m, int(ceil(m.food_left * m.food_rate - 0.001)), "food")
		m.food_left = 0.0
		m.food_acc = 0.0
		party.settle_poultice(m)  # ...and of a poultice...
		m.spell_wait.clear()      # ...and clears the spell recasts.
		start_hp[m] = m.hp        # The rest climbs from here (the meal's last healing is already in).
		start_mana[m] = m.mana
	_build_screen()
	screen.visible = false
	points_panel.visible = false
	points_offered.clear()
	level_member = null
	level_queue = []  # Nobody levels by themselves: the player clicks a bed (that hero) or the fire (everyone waiting).
	for m in party.members:
		if m.points > 0:
			points_offered[m] = true  # Old unspent points wait for a click too (their bed, or SPEND POINTS).
	_refresh_beds()
	root.visible = true
	for node in get_tree().get_nodes_in_group("popup_avoid"):
		if node is CanvasItem and node.visible:
			node.visible = false
			_hidden.append(node)
	Events.send(get_tree(), "camp_made", [])
	get_tree().call_group("hud", "show_message", "The party makes camp.")
	return true


func _process(delta: float) -> void:
	move_lock = maxf(0.0, move_lock - delta)
	if not active:
		_tick_hint(delta)
		return
	anim_t += delta
	var living: Array = party.members.filter(func(m): return m.is_alive())
	if living.is_empty():
		end(true)
		return
	if party.fight != null and party.fight.in_fight:
		end(true)
		return
	if breaking > 0.0:  # Nobody heals or levels now.
		breaking -= delta
		_tick_cooking(delta)
		picture.queue_redraw()
		if breaking <= 0.0:
			_break()
		return
	var found := false
	if not points_panel.visible and not screen.visible:  # The rest waits while points are spent or a level-up is read.
		var before := elapsed
		elapsed += delta
		found = _something_comes(before)
	_tick_levels(delta)
	_tick_chat()
	rest_to(minf(1.0, elapsed / REST_SECONDS))
	_tick_cooking(delta)
	_refresh_beds()
	_refresh_cook_button()
	picture.queue_redraw()
	if found:
		_spit()
		return
	if elapsed >= REST_SECONDS:
		get_tree().call_group("corpses", "clear")  # A whole rest: the corpses are gone by morning.
		end(false)


## Did the rest pass one of its rolls since `before`, and did something come? Then `elapsed` is put back to that roll, so the healing stops there.
func _something_comes(before: float) -> bool:
	if undisturbed:
		return false
	for at in BrokenRest.ROLLS:
		if before >= at or elapsed < at:
			continue
		if DungeonMap.flag(BrokenRest.BROKEN_FLAG, false):  # Never two rests running.
			DungeonMap.flags.erase(BrokenRest.BROKEN_FLAG)
			sheltered = true
		if sheltered:
			return false
		var odds := BrokenRest.chance(DungeonMap.player_cell, watched)
		if odds <= 0.0 or CombatRules.rng().randf() >= odds or _tiles().is_empty():
			continue
		elapsed = at
		return true
	return false


func _tiles() -> Array:
	return BrokenRest.tiles(DungeonMap.player_cell, party.player.facing)


## Something has found the party: the fire spits, and a moment later the rest is over.
func _spit() -> void:
	breaking = SPIT_SECONDS
	get_tree().call_group("banter", "drop", "campfire")
	sizzles.append({"t": 0.0})
	get_tree().call_group("audio", "play", "sizzle")


## The view cuts back to the dungeon and the fight is on.
func _break() -> void:
	breaking = 0.0
	end(true)
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	var came: Array = BrokenRest.come(dungeon, DungeonMap.player_cell, party.player.facing) if dungeon != null else []
	if came.is_empty():
		return
	DungeonMap.set_flag(BrokenRest.BROKEN_FLAG, true)
	DungeonMap.set_flag(BrokenRest.WOKEN_FLAG, true)
	get_tree().call_group("banter", "set_quiet", "rest", true)
	get_tree().call_group("audio", "play", "rest_sting")
	get_tree().call_group("combat_feel", "shake_by", 0.1, 0.3)
	for monster in came:
		party.fight.noticed(monster)


## The test room's second press of the camp key: something comes now, if there is a tile for it.
func disturb() -> bool:
	if not active or breaking > 0.0 or _tiles().is_empty():
		return false
	_spit()
	return true


## The fight that woke the party is over: one groggy line, unless something of it is still about.
func _on_fight_ended() -> void:
	get_tree().call_group("banter", "set_quiet", "rest", false)
	if DungeonMap.flag(BrokenRest.WOKEN_FLAG, false) and not BrokenRest.any_left(get_tree()):
		DungeonMap.flags.erase(BrokenRest.WOKEN_FLAG)
		get_tree().call_group("banter", "event", "rest_broken", {})
	else:
		hint_wait = HINT_WAIT


# --------------------------------------------------------------------------
# Campfire chats (7h.5)
# --------------------------------------------------------------------------

func _remember(flag_name: String, hero: int) -> void:
	var who = get_tree().get_first_node_in_group("party")
	var m = who.member_by_hero(hero) if who != null else null
	if m != null:
		DungeonMap.set_flag(flag_name, m.class_id())


## Begin a chat when its time has come and banter is free; hold a running one while a level-up or the points page is open.
func _tick_chat() -> void:
	var busy: bool = screen.visible or points_panel.visible
	get_tree().call_group("banter", "hold", "campfire", busy)
	if busy or chats.is_empty() or elapsed < chats[0]:
		return
	var banter := get_tree().get_first_node_in_group("banter")
	if banter != null and not banter.is_free() and elapsed < chats[0] + CHAT_LATE:
		return
	chats.pop_front()
	if banter != null and banter.is_free():
		banter.event("campfire", _chat_context())


## What a chat may be about: what happened since the last camp, and two of the living to say the lines that belong to no class.
func _chat_context() -> Dictionary:
	var revived := str(DungeonMap.flag(REVIVED_FLAG, ""))
	var finder := str(DungeonMap.flag(SWORD_FLAG, ""))
	var out := {"revived": revived != "", "sword": finder != "", "cooked": cooked, "fallen": false,
			"broken": sheltered or bool(DungeonMap.flag(BrokenRest.BROKEN_FLAG, false))}
	if revived != "":
		out["actor"] = revived
	var fallen: Array = party.members.filter(func(m): return not m.is_alive())
	if not fallen.is_empty():
		out.fallen = true
		out["target"] = fallen.pick_random().class_id()
	var living: Array = party.members.filter(func(m): return m.is_alive()).map(func(m): return m.class_id())
	living.shuffle()
	for who in living:  # The one raised answers for themselves, and whoever holds the sword does not ask.
		if not out.has("asker") and who != revived and who != finder:
			out["asker"] = who
		elif not out.has("answerer"):
			out["answerer"] = who
	return out


## After a fight: if the party is badly hurt and could camp here and now, the Fighter may say so.
func _tick_hint(delta: float) -> void:
	if hint_wait <= 0.0:
		return
	hint_wait -= delta
	if hint_wait > 0.0:
		return
	hint_wait = 0.0
	var banter := get_tree().get_first_node_in_group("banter")
	if undisturbed or banter == null or not wants_fire():
		return
	if not banter.is_free():
		hint_wait = 1.0  # Somebody is talking: a moment more.
		return
	banter.event("camp_hint", {})


## Badly hurt, allowed to camp on this tile, and a bedroll to do it with or a fire beside them.
func wants_fire() -> bool:
	var who := get_tree().get_first_node_in_group("party")
	if who == null or who.camp_refusal() != "":
		return false
	var hp := 0
	var full := 0
	var bedroll := false
	for m in who.members:
		for list in [m.hands, m.quick, m.backpack]:
			bedroll = bedroll or list.any(func(stack): return stack != null and stack.def.makes_camp)
		if m.is_alive():
			hp += m.hp
			full += who.stats(m).max_hp
	return full > 0 and hp <= full * HINT_HP and (bedroll or who.at_campfire())


## Bring every living hero to this share (0..1) of the way from where they started to full HP and mana: whole HP, evenly. Never lowers
## anything (a hero hurt by something else while resting keeps the lower value only if the rest is already ahead of it).
func rest_to(fraction: float) -> void:
	for m in start_hp:
		if not m.is_alive():
			continue
		var want: int = start_hp[m] + int(round((party.stats(m).max_hp - start_hp[m]) * fraction))
		if want > m.hp:
			party.heal(m, want - m.hp, "rest")
		if party.stats(m).max_mana > 0:
			m.mana = maxf(m.mana, start_mana[m] + (party.stats(m).max_mana - start_mana[m]) * fraction)


## The rest is over: it ran out, the player stopped it (interrupted false), or a fight broke it (true). Keeps what was gained.
func end(interrupted := false) -> void:
	if not active:
		return
	if breaking > 0.0 and not interrupted:  # Too late to get up quietly.
		_break()
		return
	breaking = 0.0
	chats.clear()
	get_tree().call_group("banter", "drop", "campfire")
	if elapsed >= CHAT_AT:  # (A rest stopped before anybody spoke forgets nothing.)
		for flag_name in [REVIVED_FLAG, SWORD_FLAG]:
			DungeonMap.flags.erase(flag_name)
	# A level the player chose but the show had not reached is still taken; one never chosen keeps waiting.
	for m in level_queue:
		_take_levels(m)
	level_queue.clear()
	_settle_choice(level_member, "")
	level_member = null
	if screen != null:
		screen.visible = false
	if screen != null and screen.mode == "points":
		screen.visible = false
		screen._set_mode("level")  # Unconfirmed points stay unspent.
	active = false
	party.camping = false
	start_hp.clear()
	start_mana.clear()
	_cook_queue.clear()
	sizzles.clear()
	if root != null:
		root.visible = false
	for node in _hidden:
		if is_instance_valid(node):
			node.visible = true
	_hidden.clear()
	move_lock = MOVE_LOCK
	Events.send(get_tree(), "camp_ended", [interrupted])
	get_tree().call_group("hud", "show_message", "The rest is broken." if interrupted else "The party breaks camp.")
	if not interrupted:
		SaveGame.save(get_tree())  # "Camping saves the game." (Refused quietly in the test room.)


func stop() -> void:
	end(false)


## Player.command asks this before any step or turn: true means the key was spent ending the rest (or came just after it), so the party
## stays where it is.
func consumes_move() -> bool:
	if active:
		end(false)
		return true
	return move_lock > 0.0


# --------------------------------------------------------------------------
# The camp screen
# --------------------------------------------------------------------------

func _tex(file: String) -> Texture2D:
	if not textures.has(file):
		textures[file] = load(DIR + file) if ResourceLoader.exists(DIR + file) else null
	return textures[file]


func _build_screen() -> void:
	if root != null:
		return
	root = Control.new()
	root.name = "CampScreen"
	root.position = UiLayout.VIEW.position
	root.size = UiLayout.VIEW.size
	root.clip_contents = true
	root.mouse_filter = Control.MOUSE_FILTER_STOP   # The camp takes the view's clicks: nothing is picked up from the floor while resting.
	root.visible = false
	add_child(root)
	var bg := ColorRect.new()
	bg.color = BG
	bg.size = root.size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	picture = Control.new()
	picture.size = root.size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.draw.connect(_draw_fire)
	root.add_child(picture)
	var sheet := _tex("flame_sheet.png")
	flame_sheet = sheet
	if FileAccess.file_exists(DIR + "flame_sheet.json"):
		var info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "flame_sheet.json"))
		if info is Dictionary:
			flame_info = info
	for i in 4:
		beds.append(_make_bed(i))
	root.gui_input.connect(_background_input)
	var title := _label("CAMP", GOLD)
	title.position = Vector2(0, 14)
	title.size = Vector2(root.size.x, 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)
	status = _label("", TEXT)
	status.position = Vector2(0, 28)
	status.size = Vector2(root.size.x, 10)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(status)
	cook_button = Button.new()
	cook_button.text = "COOK"
	cook_button.size = Vector2(100, 16)
	cook_button.position = Vector2(root.size.x * 0.5 - 104.0, root.size.y - 32.0)
	cook_button.focus_mode = Control.FOCUS_NONE
	cook_button.add_theme_font_size_override("font_size", 8)
	cook_button.tooltip_text = "Cook every raw food the party carries."
	cook_button.pressed.connect(func(): cook_all())
	root.add_child(cook_button)
	fire_hit = Control.new()
	fire_hit.position = FIRE_AT + Vector2(-54, -78)
	fire_hit.size = Vector2(108, 104)
	fire_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	fire_hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	fire_hit.tooltip_text = "Click food on the fire to cook it."
	fire_hit.gui_input.connect(_fire_input)
	root.add_child(fire_hit)
	if ResourceLoader.exists("res://art/spells/cooking/sizzle_sheet.png"):
		sizzle_sheet = load("res://art/spells/cooking/sizzle_sheet.png")
	if sizzle_sheet != null and FileAccess.file_exists("res://art/spells/cooking/sizzle_sheet.json"):
		var info = JSON.parse_string(FileAccess.get_file_as_string("res://art/spells/cooking/sizzle_sheet.json"))
		if info is Dictionary:
			sizzle_info = info
	stop_button = Button.new()
	stop_button.text = "STOP RESTING"
	stop_button.size = Vector2(112, 16)
	stop_button.position = Vector2(root.size.x * 0.5 + 4.0, root.size.y - 32.0)
	stop_button.add_theme_font_size_override("font_size", 8)
	stop_button.focus_mode = Control.FOCUS_NONE
	stop_button.pressed.connect(stop)
	root.add_child(stop_button)
	hint = _label("CLICK A BEDROLL: PACK AND SHEET", Color(TEXT, 0.6))
	hint.position = Vector2(0, root.size.y - 46.0)
	hint.size = Vector2(root.size.x, 10)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hint)
	spend_button = Button.new()
	spend_button.text = "SPEND POINTS"
	spend_button.size = Vector2(104, 16)
	spend_button.position = Vector2(root.size.x - 112.0, 8.0)
	spend_button.focus_mode = Control.FOCUS_NONE
	spend_button.add_theme_font_size_override("font_size", 8)
	spend_button.tooltip_text = "Spend ability points."
	spend_button.pressed.connect(func(): points_offered.clear(); _offer_points())
	root.add_child(spend_button)
	screen = LEVEL_SCREEN.instantiate()
	var float_layer := CanvasLayer.new()  # The level-up window floats over the whole screen, party panels and all, as the map does.
	float_layer.layer = SCREEN_LAYER
	add_child(float_layer)
	float_layer.add_child(screen)
	screen.size = Vector2(640, 360)
	screen.next_pressed.connect(_on_level_next)
	screen.skip_all_pressed.connect(skip_levels)
	screen.points_closed.connect(_on_points_closed)
	points_panel = screen.points


func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 2)
	l.add_theme_font_size_override("font_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## One hero's bedroll: the picture (the pillow toward the edge of the screen), their portrait on the pillow, their name, small HP and mana
## bars and a note. A press opens their pack and sheet.
func _make_bed(i: int) -> Dictionary:
	var spot: Vector2 = BED_SPOTS[i]
	var bed := Control.new()
	bed.position = spot
	bed.size = BED_SIZE
	bed.mouse_filter = Control.MOUSE_FILTER_STOP
	bed.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	root.add_child(bed)
	var picture_rect := TextureRect.new()
	picture_rect.texture = _tex("bedroll.png")
	picture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture_rect.stretch_mode = TextureRect.STRETCH_SCALE
	picture_rect.flip_h = (i % 2 == 0)   # The art's pillow is on the right: the left-hand beds turn it outward.
	picture_rect.position = Vector2(8, 4)
	picture_rect.size = Vector2(96, 60)
	picture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bed.add_child(picture_rect)
	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	portrait.size = Vector2(26, 26)
	portrait.position = Vector2(8 + 4, 4 + 2) if i % 2 == 0 else Vector2(8 + 96 - 30, 4 + 2)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bed.add_child(portrait)
	var name_label := _label("", TEXT)
	name_label.position = Vector2(0, 62)
	name_label.size = Vector2(BED_SIZE.x, 10)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bed.add_child(name_label)
	var hp_back := ColorRect.new()
	hp_back.color = INK
	hp_back.position = Vector2(20, 74)
	hp_back.size = Vector2(72, 4)
	hp_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bed.add_child(hp_back)
	var hp_fill := ColorRect.new()
	hp_fill.color = Color("c0302c")      # Red for health, as on the party panel.
	hp_fill.position = Vector2(21, 75)
	hp_fill.size = Vector2(70, 2)
	hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bed.add_child(hp_fill)
	var mana_fill := ColorRect.new()
	mana_fill.color = Color("3d74d6")    # Blue for mana.
	mana_fill.position = Vector2(21, 77)
	mana_fill.size = Vector2(70, 1)
	mana_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bed.add_child(mana_fill)
	var note := _label("", GOLD)
	note.position = Vector2(0, 30)   # On the blanket itself, so it is plainly that bedroll's.
	note.size = Vector2(BED_SIZE.x, 10)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bed.add_child(note)
	bed.gui_input.connect(_bed_input.bind(i))
	bed.mouse_entered.connect(func(): bed.modulate = Color(1.25, 1.2, 1.1))
	bed.mouse_exited.connect(func(): bed.modulate = Color.WHITE)
	return {"root": bed, "bed": picture_rect, "portrait": portrait, "name": name_label, "hp_fill": hp_fill, "mana_fill": mana_fill, "note": note}


func _bed_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		click_hero(party.members[i].slot)  # (A minion may stand among them.)


## A hero picked at the camp (their bedroll, or their name before the rest began): a waiting level is taken now, ahead of the
## others; else unspent points open their panel; else their pack and sheet.
func click_hero(slot: int) -> void:
	var m = party.member(slot) if party != null else null
	if m == null:
		return
	if active and party.level_up_ready(m):
		level_queue.erase(m)
		level_queue.push_front(m)
		if not screen.visible and not points_panel.visible:
			_next_level()
	elif active and m.points > 0 and not levelling():
		points_offered[m] = true
		screen.open_points(party, m)
	elif not (active and levelling() and m.points > 0):
		get_tree().call_group("inventory", "show_screen", slot, true)


## Keep each bedroll in step with its hero: portrait, name, bars, and a note ("FALLEN", or that they can level up once that exists).
func _refresh_beds() -> void:
	if party == null:
		return
	for i in beds.size():
		var b: Dictionary = beds[i]
		var m = party.members[i] if i < party.members.size() else null
		b.root.visible = m != null
		if m == null:
			continue
		var alive: bool = m.is_alive()
		b.name.text = m.short_name(12)
		b.portrait.texture = m.portrait()
		b.bed.modulate = Color.WHITE if alive else Color(0.5, 0.5, 0.55)
		b.hp_fill.size.x = 70.0 * float(m.hp) / maxf(1.0, float(party.stats(m).max_hp))
		b.mana_fill.size.x = 70.0 * m.mana / maxf(1.0, float(party.stats(m).max_mana)) if party.stats(m).max_mana > 0 else 0.0
		if not alive:
			b.note.text = "FALLEN"
		elif m.points > 0 and not levelling():
			b.note.text = "%d POINTS" % m.points if m.points > 1 else "1 POINT"
		elif party.level_up_ready(m):
			b.note.text = "READY TO LEVEL"
		else:
			b.note.text = ""
	status.text = "RESTING  %d / %d" % [int(minf(elapsed, REST_SECONDS)), int(REST_SECONDS)]
	var ready := waiting().size() > 0
	hint.text = "CLICK A BED OR THE FIRE TO LEVEL UP" if ready else "CLICK A BEDROLL: PACK AND SHEET"
	hint.add_theme_color_override("font_color", GOLD if ready else Color(TEXT, 0.6))
	fire_hit.tooltip_text = "Click the fire: everyone waiting levels up." if ready else "Click food on the fire to cook it."
	if levelling():
		status.text += "  CLICK TO SKIP"
	spend_button.visible = not levelling() and not points_panel.visible and party.members.any(func(m): return m.points > 0)


## The fire: a stepped glow, the pit, the kindling, the flame, and the front logs over its base (the same layers as the 3D camp).
func _draw_fire() -> void:
	var flicker := 1.0 + 0.04 * sin(anim_t * 9.0) + 0.03 * sin(anim_t * 23.0)
	picture.draw_set_transform(FIRE_AT + Vector2(0, 14), 0.0, Vector2(1.0, 0.6))
	for i in GLOW.size():
		picture.draw_circle(Vector2.ZERO, GLOW_RADII[i] * flicker, GLOW[i])
	picture.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var pit := _tex("pit.png")
	var front := _tex("pit_front.png")
	var kindling := _tex("kindling.png")
	if pit == null:
		return
	var s := FIRE_SCALE
	var pit_size := Vector2(pit.get_width(), pit.get_height()) * s
	var pit_pos := FIRE_AT - Vector2(pit_size.x * 0.5, pit_size.y * 0.5 - 8.0)
	picture.draw_texture_rect(pit, Rect2(pit_pos, pit_size), false)
	if flame_sheet != null:
		var frames := int(flame_info.frames)
		var fw := float(flame_info.frame_w)
		var fh := float(flame_info.frame_h)
		var f := int(anim_t * float(flame_info.fps)) % frames
		var size := Vector2(fw * FLAME_WIDTH, fh) * s * 0.95
		# The frame's anchor is 18 px above its bottom edge: stand it on the middle of the logs.
		var base := FIRE_AT + Vector2(0, 14)
		picture.draw_texture_rect_region(flame_sheet, Rect2(base - Vector2(size.x * 0.5, size.y - 18.0 * s * 0.95), size), Rect2(f * fw, 0, fw, fh))
	if front != null:
		picture.draw_texture_rect(front, Rect2(pit_pos, pit_size), false)
	if kindling != null:
		var ks := Vector2(kindling.get_width(), kindling.get_height()) * s * 0.7
		picture.draw_texture_rect(kindling, Rect2(FIRE_AT + Vector2(-ks.x * 0.5, 12.0 - ks.y * 0.4), ks), false)
	if sizzle_sheet != null:
		var zw := float(sizzle_info.frame_w)
		var zh := float(sizzle_info.frame_h)
		for z in sizzles:
			var frame := int(z.t * float(sizzle_info.fps))
			if frame < int(sizzle_info.frames):
				var anchor := FIRE_AT + Vector2(0, -8)  # The frame's anchor (43, 27) sits just above the logs.
				picture.draw_texture_rect_region(sizzle_sheet, Rect2(anchor - Vector2(43.0, 27.0) * SIZZLE_SCALE, Vector2(zw, zh) * SIZZLE_SCALE), Rect2(frame * zw, 0, zw, zh))


# --------------------------------------------------------------------------
# Level-ups by the fire (7i.3): one hero at a time on the level-up screen (scripts/level_up_screen.gd)
# --------------------------------------------------------------------------

## The heroes with a level waiting that the player has not yet asked for.
func waiting() -> Array:
	if party == null:
		return []
	return party.members.filter(func(m): return party.level_up_ready(m) and not m in level_queue)


## The main fire was clicked: everyone waiting levels up, one after another.
func level_all() -> void:
	if not active:
		return
	level_queue += waiting()
	if not screen.visible and not points_panel.visible and not level_queue.is_empty():
		_next_level()
	_refresh_beds()


## Is a level-up showing, or waiting its turn?
func levelling() -> bool:
	return active and (screen.visible or not level_queue.is_empty())


func _tick_levels(_delta: float) -> void:
	if screen.visible:
		return  # The screen waits for NEXT.
	if not level_queue.is_empty():
		_next_level()
	elif not points_panel.visible:
		_offer_points()


## Give the next hero every level waiting for them and show it on the screen.
func _next_level() -> void:
	if level_queue.is_empty():
		return
	var m = level_queue.pop_front()
	if not party.level_up_ready(m):
		return
	var before := LevelUpScreen.snapshot(party, m)
	var from: int = m.level
	var banter := get_tree().get_first_node_in_group("banter")
	var said_before: int = banter.said.size() if banter != null else 0
	_take_levels(m, false)
	level_member = m
	screen.present(LevelUpScreen.gather(party, m, before, from, _level_line(m, banter, said_before)), not level_queue.is_empty())
	_refresh_beds()


## The hero's remark for the screen: what they just said in the log, else a line that fits (said nowhere else).
func _level_line(m, banter: Node, said_before: int) -> String:
	if banter == null:
		return ""
	var prefix: String = m.name() + ": "
	for i in range(said_before, banter.said.size()):
		if str(banter.said[i]).begins_with(prefix):
			return str(banter.said[i]).substr(prefix.length())
	return banter.pick_line("hero_levelled", {"actor": m.class_id(), "level": m.level, "perk": false, "after": ""})


## Every waiting level of this hero. The rest's climb starts from the raised numbers. `settle` (no screen to choose on): a perk
## choice the levels bring takes the first option.
func _take_levels(m, settle := true) -> void:
	points_offered.erase(m)  # A hero who levels is offered their points afterwards.
	var from: int = m.level
	while party.level_up_ready(m):
		var add: Dictionary = party.level_up(m)
		if start_hp.has(m):
			start_hp[m] += add.get("max_hp", 0)
			start_mana[m] += add.get("max_mana", 0)
	if settle:
		for level in range(from + 1, m.level + 1):
			_settle_choice(m, "", level)


## A perk choice at `level` (all the hero's levels if -1) that was left open takes `perk_id`, or the first option.
func _settle_choice(m, perk_id: String, level := -1) -> void:
	if m == null:
		return
	var levels := [level] if level > 0 else range(1, m.level + 1)
	for l in levels:
		var options: Array = Levelling.perk_options(m.def, l)
		if options.size() > 1 and not m.perk_choices.has(l):
			party.choose_perk(m, l, perk_id if options.any(func(p): return p.id == perk_id) else options[0].id)


## NEXT on the screen: keep the perk picked; then that hero's points, straight after their gains, if they have any; then the
## next hero waiting.
func _on_level_next(perk_id: String) -> void:
	var m = level_member
	_settle_choice(m, perk_id)
	level_member = null
	if m != null and m.points > 0:
		points_offered[m] = true
		screen.open_points(party, m)
	elif not level_queue.is_empty():
		_next_level()
	_refresh_beds()


## The points page closed (CONFIRM or LATER): the next hero's level, else the next hero with points not yet offered.
func _on_points_closed(_confirmed: bool) -> void:
	if not level_queue.is_empty():
		_next_level()
	else:
		_offer_points()
	_refresh_beds()


## Open the points panel for the next hero with points who has not been offered it this rest.
func _offer_points() -> void:
	if not active or levelling():
		return
	for m in party.members:
		if m.points > 0 and not points_offered.has(m):
			points_offered[m] = true
			screen.open_points(party, m)
			return


## SKIP ALL: the screen closes and everyone still waiting takes their levels at once.
func skip_levels() -> void:
	if not active:
		return
	_settle_choice(level_member, screen.chosen if screen != null else "")
	level_member = null
	screen.visible = false
	for m in level_queue:
		_take_levels(m)
	level_queue.clear()
	_refresh_beds()


## A click on the dark round the fire does nothing now (the level-up screen has its own buttons).
func _background_input(_event: InputEvent) -> void:
	pass


# --------------------------------------------------------------------------
# Cooking (7h.3)
# --------------------------------------------------------------------------

## Every stack of food the party carries that can be cooked (hands, packs and quick slots, the fallen's too): [{stack, member, where, index}].
func cookables() -> Array:
	var out := []
	if party == null:
		return out
	for m in party.members:
		for i in m.hands.size():
			if m.hands[i] != null and m.hands[i].def.can_cook():
				out.append({"stack": m.hands[i], "member": m, "where": "hand", "index": i})
		for i in m.backpack.size():
			if m.backpack[i] != null and m.backpack[i].def.can_cook():
				out.append({"stack": m.backpack[i], "member": m, "where": "pack", "index": i})
		for i in m.quick.size():
			if m.quick[i] != null and m.quick[i].def.can_cook():
				out.append({"stack": m.quick[i], "member": m, "where": "quick", "index": i})
	return out


## How many raw items (not stacks) could be cooked now.
func cookable_count() -> int:
	var n := 0
	for e in cookables():
		n += e.stack.count
	return n


## The COOK button: cook everything raw the party carries, a stack at a time. Returns how many stacks are queued (0 outside a camp).
func cook_all() -> int:
	if not active:
		return 0
	_cook_queue = cookables()
	_cook_wait = 0.0   # The first one at once.
	_refresh_cook_button()
	return _cook_queue.size()


func _tick_cooking(delta: float) -> void:
	if not _cook_queue.is_empty():
		_cook_wait -= delta
		if _cook_wait <= 0.0:
			_cook_next()
			_cook_wait = COOK_STEP
	for z in sizzles:
		z.t += delta
	sizzles = sizzles.filter(func(z): return int(z.t * float(sizzle_info.fps)) < int(sizzle_info.frames))


## Cook the next queued stack, if it is still where it was (the player may have moved it meanwhile).
func _cook_next() -> void:
	while not _cook_queue.is_empty():
		var e: Dictionary = _cook_queue.pop_front()
		var m = e.member
		var here = null
		match e.where:
			"hand": here = m.hands[e.index]
			"pack": here = m.backpack[e.index]
			"quick": here = m.quick[e.index]
		if here == e.stack and here.def.can_cook():
			var cooked := ItemStack.of(here.def.cooks_into, here.count)
			match e.where:
				"hand": m.hands[e.index] = cooked
				"pack": m.backpack[e.index] = cooked
				"quick": party.set_quick(m.slot, e.index, cooked)
			_cooked(here.def, m)
			return


## Click on the fire: food held on the cursor is cooked, a held thing that will not cook is refused, an empty hand is told what to do.
func _fire_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var cursor := get_tree().get_first_node_in_group("cursor")
	if cursor == null:
		return
	get_viewport().set_input_as_handled()
	if cursor.held == null and waiting().size() > 0:
		level_all()
	else:
		cook_held(cursor)


## The cursor's held stack goes on the fire. Returns true if it was cooked.
func cook_held(cursor: Node) -> bool:
	if cursor.held == null:
		get_tree().call_group("hud", "show_message", "Hold food to cook it.")
		return false
	if not cursor.held.def.can_cook():
		get_tree().call_group("hud", "show_message", "That will not cook.")
		return false
	var raw: Resource = cursor.held.def
	cursor.hold(ItemStack.of(raw.cooks_into, cursor.held.count))
	var cook = null
	for m in party.members:
		if m.is_alive():
			cook = m
			break
	_cooked(raw, cook, -1)
	return true


## One stack has been cooked: the sizzle (picture and sound), the log line (a cook may burn it), and the news.
func _cooked(raw: Resource, cook, hero_index := -2) -> void:
	sizzles.append({"t": 0.0})
	get_tree().call_group("audio", "play", "sizzle")
	var who: String = cook.short_name() if cook != null else "Someone"
	var food: String = raw.display_name.to_lower().replace("raw ", "")
	var burnt: bool = CombatRules.rng().randf() < BURN_CHANCE
	get_tree().call_group("hud", "show_message", ("%s burns the %s. Nobody mentions it." if burnt else "%s cooks the %s.") % [who, food])
	var hero: int = hero_index
	if hero == -2:
		hero = cook.hero_index if cook != null else -1
	Events.send(get_tree(), "food_cooked", [raw, hero])


func _refresh_cook_button() -> void:
	if cook_button == null:
		return
	var n := cookable_count()
	cook_button.text = "COOK (%d)" % n if n > 0 else "NOTHING TO COOK"
	cook_button.disabled = n == 0 or not _cook_queue.is_empty()
