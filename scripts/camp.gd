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
## A bedroll is a button: click it and that hero's pack and character sheet open (the inventory pauses the game, and so the camp). A
## hero with a level waiting (Party.level_up_ready) takes it by the fire during the rest, one at a time (see "Level-ups by the fire").
##
## A node made by game_view.gd, group "camp", canvas layer 3 (over the 3D view and its effects, under the frame, so the party panels stay
## usable). Art: art/camp/ (tools/art/gen_camp.py); the camp's numbers are the consts below.

const UiLayout := preload("res://scripts/ui_layout.gd")
const StonePanel := preload("res://scripts/stone_panel.gd")
const PointsPanel := preload("res://scripts/points_panel.gd")
const Settings := preload("res://scripts/settings.gd")
const Events := preload("res://scripts/game_events.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const ItemStack := preload("res://scripts/item_stack.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")

const REST_SECONDS := 30.0
const COOK_STEP := 0.8          # Seconds between one stack and the next when cooking everything.
const BURN_CHANCE := 0.15       # A cosmetic mishap: the food is cooked all the same, and the line says it was burnt.
const SIZZLE_SCALE := 1.1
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

const LEVEL_DELAY := 0.8   # Seconds before the first level-up, and between one hero and the next.
const LEVEL_ROLL := 1.2    # The gains count up over this long...
const LEVEL_HOLD := 0.5    # ...and rest a moment before the next hero.
const GLINT := "res://art/ui/legend_shimmer_sheet.png"  # STAND-IN pulse: the legendary glint (PixelLab) until one is made for this.
const GLINT_FRAMES := 16
const GLINT_FPS := 12.0
const WARM := [Color(1.0, 1.0, 1.0), Color(1.2, 1.1, 0.9), Color(1.4, 1.2, 0.85), Color(1.2, 1.1, 0.9)]  # Stepped, never smooth.

var level_queue := []   # Members with a level still to take in this rest, in party order.
var level_show := {}    # {"member", "bed", "gains", "t"}: the one whose gains are counting up.
var level_wait := 0.0
var cards := []         # Per bedroll: {root, title, hp, mana, other, glint, atlas}.
var perk_panel: Control
var points_panel: PanelContainer  # Allocate points (points_panel.gd), after the level-ups.
var points_offered := {}  # Members already offered the panel this rest (LATER means not again unasked).
var spend_button: Button
var hint: Label  # The line under the beds: what a click does now.
var perk_title: Label
var perk_text: Label

var active := false
var elapsed := 0.0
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
	party.camping = true
	for m in living:
		m.shaken_left = 0.0      # A camp clears "shaken", sickness...
		m.sick_left = 0.0
		m.sick_acc = 0.0
		if m.food_left > 0.0:     # ...gives the rest of a running meal at once...
			party.heal(m, int(ceil(m.food_left * m.food_rate - 0.001)), "food")
		m.food_left = 0.0
		m.food_acc = 0.0
		m.spell_wait.clear()      # ...and clears the spell recasts.
		start_hp[m] = m.hp        # The rest climbs from here (the meal's last healing is already in).
		start_mana[m] = m.mana
	_build_screen()
	for card in cards:
		card.root.visible = false
		card.glint.visible = false
	perk_panel.visible = false
	points_panel.visible = false
	points_offered.clear()
	level_show = {}
	level_queue = []  # Nobody levels by themselves: the player clicks a bed (that hero) or the fire (everyone waiting).
	for m in party.members:
		if m.points > 0:
			points_offered[m] = true  # Old unspent points wait for a click too (their bed, or SPEND POINTS).
	level_wait = LEVEL_DELAY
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
		return
	anim_t += delta
	var living: Array = party.members.filter(func(m): return m.is_alive())
	if living.is_empty():
		end(true)
		return
	if party.fight != null and party.fight.in_fight:
		end(true)
		return
	if not points_panel.visible:  # The rest waits while points are being spent.
		elapsed += delta
	_tick_levels(delta)
	rest_to(minf(1.0, elapsed / REST_SECONDS))
	_tick_cooking(delta)
	_refresh_beds()
	_refresh_cook_button()
	picture.queue_redraw()
	if elapsed >= REST_SECONDS:
		end(false)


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
	# A level the player chose but the show had not reached is still taken; one never chosen keeps waiting.
	for m in level_queue:
		while party.level_up_ready(m):
			party.level_up(m)
	level_queue.clear()
	level_show = {}
	if points_panel != null:
		points_panel.visible = false  # Unconfirmed points stay unspent.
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
		cards.append(_make_card(i))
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
	_make_perk_panel()
	spend_button = Button.new()
	spend_button.text = "SPEND POINTS"
	spend_button.size = Vector2(104, 16)
	spend_button.position = Vector2(root.size.x - 112.0, 8.0)
	spend_button.focus_mode = Control.FOCUS_NONE
	spend_button.add_theme_font_size_override("font_size", 8)
	spend_button.tooltip_text = "Spend ability points."
	spend_button.pressed.connect(func(): points_offered.clear(); _offer_points())
	root.add_child(spend_button)
	points_panel = PointsPanel.new()
	points_panel.position = Vector2(36, 24)
	points_panel.custom_minimum_size = Vector2(344, 0)
	points_panel.visible = false
	points_panel.closed.connect(func(_confirmed): _offer_points())
	root.add_child(points_panel)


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
		click_hero(i)


## A hero picked at the camp (their bedroll, or their name before the rest began): a waiting level is taken now, ahead of the
## others; else unspent points open their panel; else their pack and sheet.
func click_hero(slot: int) -> void:
	var m = party.member(slot) if party != null else null
	if m == null:
		return
	if active and party.level_up_ready(m):
		level_queue.erase(m)
		level_queue.push_front(m)
		if level_show.is_empty() and not perk_panel.visible and not points_panel.visible:
			_next_level()
	elif active and m.points > 0 and not levelling():
		points_offered[m] = true
		points_panel.open(party, m)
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
		b.portrait.texture = m.def.portrait if alive else m.def.portrait_dead
		b.bed.modulate = Color.WHITE if alive else Color(0.5, 0.5, 0.55)
		b.hp_fill.size.x = 70.0 * float(m.hp) / maxf(1.0, float(party.stats(m).max_hp))
		b.mana_fill.size.x = 70.0 * m.mana / maxf(1.0, float(party.stats(m).max_mana)) if party.stats(m).max_mana > 0 else 0.0
		if i < cards.size() and cards[i].root.visible:
			b.note.text = ""
		elif not alive:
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
# Level-ups by the fire (7i.3): one hero at a time, a warm glint on the portrait, the new level and the gains counting up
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
	if level_show.is_empty() and not perk_panel.visible and not points_panel.visible and not level_queue.is_empty():
		_next_level()
	_refresh_beds()


## Is a level-up still being shown, or waiting its turn?
func levelling() -> bool:
	return active and (not level_show.is_empty() or not level_queue.is_empty() or perk_panel.visible)


func _tick_levels(delta: float) -> void:
	if perk_panel.visible:
		return  # The next hero waits until the panel is read (a click closes it).
	if not level_show.is_empty():
		level_show.t += delta
		_draw_card(level_show.bed, level_show.gains, minf(1.0, level_show.t / LEVEL_ROLL), level_show.t)
		if level_show.t >= LEVEL_ROLL + LEVEL_HOLD:
			cards[level_show.bed].glint.visible = false
			beds[level_show.bed].portrait.self_modulate = Color.WHITE
			level_show = {}
			level_wait = LEVEL_DELAY
		return
	if level_queue.is_empty():
		if not points_panel.visible:
			_offer_points()
		return
	level_wait -= delta
	if level_wait <= 0.0:
		_next_level()


## Give the next hero every level waiting for them and start showing it.
func _next_level() -> void:
	var m = level_queue.pop_front()
	var gains := _take_levels(m)
	if gains.is_empty():
		return
	var bed: int = party.members.find(m)
	level_show = {"member": m, "bed": bed, "gains": gains, "t": 0.0}
	cards[bed].root.visible = true
	_draw_card(bed, gains, 0.0, 0.0)
	if not gains.perk.is_empty():
		perk_title.text = "%s: %s" % [m.name(), gains.perk.name]
		perk_text.text = gains.perk.text
		perk_panel.visible = true


## Every waiting level of this hero, added up: {"level", "max_hp", "max_mana", "attack", "defence", "perk"}. The rest's climb
## starts from the raised numbers.
func _take_levels(m) -> Dictionary:
	var total := {}
	points_offered.erase(m)  # A hero who levels is offered their points afterwards.
	while party.level_up_ready(m):
		var add: Dictionary = party.level_up(m)
		if total.is_empty():
			total = {"max_hp": 0, "max_mana": 0, "attack": 0, "defence": 0, "perk": {}}
		for key in ["max_hp", "max_mana", "attack", "defence"]:
			total[key] += add.get(key, 0)
		total.level = add.level
		if not add.perk.is_empty():
			total.perk = add.perk
		if start_hp.has(m):
			start_hp[m] += add.get("max_hp", 0)
			start_mana[m] += add.get("max_mana", 0)
	return total


## `part` (0..1) of the way through the count; `t` drives the glint and the warm steps (steady with Reduce flashing).
func _draw_card(bed: int, gains: Dictionary, part: float, t: float) -> void:
	var card: Dictionary = cards[bed]
	card.title.text = "LEVEL %d" % gains.level
	card.hp.text = "HP +%d" % roundi(gains.max_hp * part)
	card.mana.visible = gains.max_mana > 0
	card.other.position.y = 32 if gains.max_mana > 0 else 22  # No gap where there is no mana line.
	card.mana.text = "MP +%d" % roundi(gains.max_mana * part)
	var other := []
	if gains.attack > 0:
		other.append("ATK +%d" % gains.attack)
	if gains.defence > 0:
		other.append("DEF +%d" % gains.defence)
	card.other.text = " ".join(other) if part >= 1.0 else ""
	var showing: bool = part < 1.0 or t < LEVEL_ROLL + LEVEL_HOLD
	card.glint.visible = showing and card.atlas.atlas != null
	var still: bool = Settings.reduce_flashing
	var frame := 4 if still else int(t * GLINT_FPS) % GLINT_FRAMES
	if card.atlas.atlas != null:
		var w: float = card.atlas.atlas.get_width() / float(GLINT_FRAMES)
		card.atlas.region = Rect2(frame * w, 0, w, card.atlas.atlas.get_height())
	beds[bed].portrait.self_modulate = WARM[1] if still else WARM[int(t * 5.0) % WARM.size()]


## Open the points panel for the next hero with points who has not been offered it this rest.
func _offer_points() -> void:
	if not active or levelling():
		return
	for m in party.members:
		if m.points > 0 and not points_offered.has(m):
			points_offered[m] = true
			points_panel.open(party, m)
			return


## Click: finish the card that is counting and give everyone still waiting their levels at once.
func skip_levels() -> void:
	if not levelling():
		return
	perk_panel.visible = false
	while true:
		if not level_show.is_empty():
			_draw_card(level_show.bed, level_show.gains, 1.0, LEVEL_ROLL + LEVEL_HOLD)
			beds[level_show.bed].portrait.self_modulate = Color.WHITE
			level_show = {}
		if level_queue.is_empty():
			break
		_next_level()
		perk_panel.visible = false
	_refresh_beds()


## A click on the dark round the fire: close the perk panel, else skip the show.
func _background_input(event: InputEvent) -> void:
	if points_panel.visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and levelling():
		if perk_panel.visible:
			perk_panel.visible = false
		else:
			skip_levels()


## The small card on a bedroll, on the side away from the portrait, and the glint over the portrait.
func _make_card(i: int) -> Dictionary:
	var bed: Dictionary = beds[i]
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = Vector2(40, 6) if i % 2 == 0 else Vector2(6, 6)
	holder.size = Vector2(66, 44)
	holder.visible = false
	var back := ColorRect.new()
	back.color = Color(INK, 0.85)
	back.size = holder.size
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(back)
	var lines := []
	for n in 4:
		var l := _label("", GOLD if n == 0 else TEXT)
		l.position = Vector2(2, 2 + n * 10)
		holder.add_child(l)
		lines.append(l)
	bed.root.add_child(holder)
	var glint := TextureRect.new()
	var atlas := AtlasTexture.new()
	if ResourceLoader.exists(GLINT):
		atlas.atlas = load(GLINT)
	glint.texture = atlas
	glint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glint.stretch_mode = TextureRect.STRETCH_SCALE
	glint.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	glint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glint.position = bed.portrait.position
	glint.size = bed.portrait.size
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glint.material = add
	glint.visible = false
	bed.root.add_child(glint)
	return {"root": holder, "title": lines[0], "hp": lines[1], "mana": lines[2], "other": lines[3], "glint": glint, "atlas": atlas}


## The short panel for a new perk (Levelling.PERKS; none exist until 7i.4).
func _make_perk_panel() -> void:
	perk_panel = PanelContainer.new()
	perk_panel.position = Vector2(108, 56)
	perk_panel.custom_minimum_size = Vector2(200, 0)
	perk_panel.add_theme_stylebox_override("panel", StonePanel.make())
	perk_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	perk_panel.gui_input.connect(_background_input)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	perk_panel.add_child(col)
	perk_title = _label("", GOLD)
	perk_text = _label("", TEXT)
	for l in [perk_title, perk_text]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 184
		col.add_child(l)
	perk_panel.visible = false
	root.add_child(perk_panel)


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
