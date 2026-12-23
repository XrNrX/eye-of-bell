extends Control
## THE LEVEL-UP SCREEN (scenes/level_up_screen.tscn): one template every hero goes through. A parchment page in the rusted iron frame
## over the dimmed camp view: on the left the hero's portrait, lit warm by the fire, with their name, class and "LEVEL 2 -> LEVEL 3";
## on the right the numbers that change, old -> new, each counting up in turn and getting a small gold tick as it lands; at the foot
## the perk a level brings (two side by side when the class offers a choice: click one), then one line from the hero.
## NEXT (Space or Enter) moves on: the first press while the numbers still count finishes them; SKIP ALL gives everyone left their
## levels at once. Settings.reduce_flashing keeps the portrait's warmth steady.
##
## It does nothing to the game itself: the caller levels the hero, then hands over what changed with present(gather(...)).
##     var before := LevelUpScreen.snapshot(party, m)   # before the levels
##     ...party.level_up(m)...
##     screen.present(LevelUpScreen.gather(party, m, before, from_level, line), more_to_come)
## and listens to next_pressed(perk_id) / skip_all_pressed. The camp (camp.gd) and the test room's fake level-up both use it.

signal next_pressed(perk_id: String)  # The perk chosen where there was a choice, else "".
signal skip_all_pressed
signal points_closed(confirmed: bool)  # The "Allocate points" page was confirmed or put off (LATER).

const Settings := preload("res://scripts/settings.gd")
const Levelling := preload("res://scripts/levelling.gd")
const PointsPanel := preload("res://scripts/points_panel.gd")

const PAGE := "res://art/ui/level_up/page.png"
const TICK := "res://art/ui/level_up/tick.png"
## The PixelLab VFX tool's loops (tools/art/gen_level_up.py), drawn additively: an ember or two rising past the portrait, and a
## warm pool of firelight breathing under it. Reduce flashing holds the pool on one frame; the embers drift on (they do not flash).
const EMBERS := "res://art/ui/level_up/embers_sheet"
const WARM_POOL := "res://art/ui/level_up/warm_sheet"
const FRAME := "res://art/ui/map_frame.png"  # The map's rusted iron frame, a nine-patch (4 px border).
const FRAME_BORDER := 4
const UiArt := preload("res://scripts/ui_art.gd")
const PERK_GAP := 12.0  # Between the two perks of a pick.
const PERK_ICON := 64.0  # The perk card's icon box: the 32 px art at twice its size.
const STAT_ICON := 20.0  # A gains row's stat icon: the 20 px art at twice its size.
const STAT_ROW := 22.0  # Between gains rows, room for the icon.
const PAGE_SIZE := Vector2(520, 300)  # Floats over the whole 640x360 screen (it was 360x216 inside the 3D view).

const ROW_SECONDS := 0.45   # Each changed number counts up over this long...
const ROW_GAP := 0.15       # ...then a beat before the next.
const PERK_DELAY := 0.35    # After the last tick, the perk...
const LINE_DELAY := 0.5     # ...then the hero's line.

const INK := Color("0b0a10")
const RUST_700 := Color("4e2a1a")
const RUST_500 := Color("7c4426")
const TORCH_700 := Color("9a5f1c")
const BONE_300 := Color("c9c0a4")
const STONE_900 := Color("14131b")
const STONE_700 := Color("31303c")
const BLOOD_500 := Color("7a2224")
## Text on the parchment: dark enough to read over its stains. Gains and the level in the darkest blood red; the class, arrows,
## the hero's line and the hint in dark wood brown.
const PAPER_RED := Color("4a1418")    # Palette blood_700
const PAPER_BROWN := Color("33261c")  # Palette wood_700
const PAPER_CLEAN := Color("c9c0a4")   # Palette bone_300: clean paper behind a perk and the hero's line.
const PAPER_PICKED := Color("f5cf80")  # Palette torch_300: the picked perk.
const TORCH_300 := Color("f5cf80")
const DIM := Color(0.043, 0.039, 0.063, 0.72)  # ink over the camp view
const WARM := [Color(1.0, 1.0, 1.0), Color(1.15, 1.05, 0.88), Color(1.3, 1.13, 0.82), Color(1.15, 1.05, 0.88)]  # Stepped, never smooth.

var data := {}
var mode := "level"        # "level": the gains; "points": the hero's "Allocate points" page (open_points).
var points: PanelContainer # The allocation panel (points_panel.gd) on the page's right; its numbers in the left column.
var gains_head: Label
var more := false
var t := 0.0
var done := false          # Every number has landed.
var chosen := ""           # The perk picked where there is a choice.
var rows := []             # [{label, old, arrow, new, tick, from, to, at}]
var perk_boxes := []       # [{root, id}]

var page: Control
var fx := []  # [{rect, atlas, frames, fps, still}] the two loops
var portrait: TextureRect
var name_label: Label
var class_label: Label
var level_label: Label
var stats_box: Control
var perk_box: HBoxContainer
var line_label: Label
var line_strip: Panel      # The strip the hero's line sits on, under the perks.
var perk_head: Label       # "CHOOSE ONE PERK" over a pick of two.
var perk_rule: ColorRect   # The rule between the numbers and the perks.
var points_cards := []     # Clean paper behind the points page's parts.
var next_button: Button
var skip_button: Button


## A hero's numbers as the level-up screen compares them: max HP and mana, attack and defence with gear but no buffs, and the six
## ability scores.
static func snapshot(party: Node, m) -> Dictionary:
	var s = party.stats(m, -1, false)
	var out := {"max_hp": s.max_hp, "max_mana": s.max_mana, "attack": s.attack, "defence": s.defence}
	out.shots = party.shot_growth(m)
	for key in Levelling.SCORES:
		out[key] = int(m.base.get(key))
	return out


## Everything the screen shows for one hero, from their numbers before the levels (snapshot) to now. `line` is the hero's remark.
static func gather(party: Node, m, before: Dictionary, from_level: int, line: String) -> Dictionary:
	var after := snapshot(party, m)
	var stat_rows := [["HP", "max_hp"], ["Mana", "max_mana"], ["Attack", "attack"], ["Defence", "defence"]]
	var out_rows := []
	for r in stat_rows:
		if r[1] == "max_mana" and int(before.max_mana) == 0 and int(after.max_mana) == 0:
			continue  # No mana bar, no mana row.
		out_rows.append({"label": r[0], "old": int(before[r[1]]), "new": int(after[r[1]])})
	if m.def.shot_growth > 0:  # (A Ranger's shots do more every other level.)
		out_rows.append({"label": "Shot dmg", "old": before.shots, "new": after.shots})
	for key in Levelling.SCORES:  # Ability scores only when they change.
		if int(after[key]) != int(before[key]):
			out_rows.append({"label": Levelling.SCORE_NAMES[key], "old": int(before[key]), "new": int(after[key])})
	var perks := []
	for level in range(from_level + 1, m.level + 1):
		var options: Array = Levelling.perk_options(m.def, level)
		if options.is_empty():
			continue
		perks = []  # The newest perk level is the one shown.
		for p in options:
			perks.append({"id": p.id, "name": p.display_name, "text": p.text, "icon": p.icon, "level": level, "quote": p.quote})
	return {"name": m.name(), "class": m.def.display_name, "portrait": m.portrait(), "from": from_level, "to": m.level,
			"rows": out_rows, "perks": perks, "line": line, "speaker": m.name()}


## A level-up that has not happened (the test room's fake): what this hero would see going up to `to_level`, worked out from the
## class's gains without changing the hero. Ability scores never move with a level, so only the four numbers can change.
static func preview(party: Node, m, to_level: int, line: String) -> Dictionary:
	var before := snapshot(party, m)
	var after := before.duplicate()
	for level in range(m.level + 1, to_level + 1):
		var add: Dictionary = Levelling.gains(m.def, level)
		for key in add:
			if after.has(key):
				after[key] = int(after[key]) + int(add[key])
	var out_rows := []
	for r in [["HP", "max_hp"], ["Mana", "max_mana"], ["Attack", "attack"], ["Defence", "defence"]]:
		if r[1] == "max_mana" and int(before.max_mana) == 0 and int(after.max_mana) == 0:
			continue
		out_rows.append({"label": r[0], "old": int(before[r[1]]), "new": int(after[r[1]])})
	if m.def.shot_growth > 0:
		out_rows.append({"label": "Shot dmg", "old": before.shots, "new": to_level / m.def.shot_growth})
	var perks := []
	for level in range(m.level + 1, to_level + 1):
		var options: Array = Levelling.perk_options(m.def, level)
		if not options.is_empty():
			perks = options.map(func(p): return {"id": p.id, "name": p.display_name, "text": p.text, "icon": p.icon, "level": level, "quote": p.quote})
	return {"name": m.name(), "class": m.def.display_name, "portrait": m.portrait(), "from": m.level, "to": to_level,
			"rows": out_rows, "perks": perks, "line": line, "speaker": m.name()}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # Nothing behind it takes a click while it shows.
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("level_up_screen")
	_build()
	visible = false


## Show one hero's level-up. `more`: another hero waits after this one (NEXT says so).
func present(d: Dictionary, more_after := false) -> void:
	_set_mode("level")
	data = d
	more = more_after
	t = 0.0
	done = false
	chosen = ""
	portrait.texture = d.get("portrait")
	name_label.text = str(d.get("name", ""))
	class_label.text = str(d.get("class", ""))
	level_label.text = "LEVEL %d -> LEVEL %d" % [int(d.get("from", 1)), int(d.get("to", 2))]
	_fill_rows(d.get("rows", []))
	_fill_perks(d.get("perks", []))
	var said := str(d.get("line", ""))
	var perks: Array = d.get("perks", [])
	if perks.size() == 1 and str(perks[0].get("quote", "")) != "":
		said = str(perks[0].quote)  # A new perk: the hero says its line (PerkDef.quote) instead of banter.
	line_label.text = ("%s: %s" % [d.get("speaker", ""), said]) if said != "" else ""
	line_label.visible = false
	visible = true
	_refresh()


## The same page for spending a hero's points: their portrait on the left with what the points make of them (HP, mana, damage,
## to hit, crit, changing as they move), the six scores on the right with - and +, the key scores marked in gold, a hint on
## hover. Nothing is spent until CONFIRM (Enter); RESET puts them back; LATER keeps them.
func open_points(party: Node, m) -> void:
	data = {}
	t = 0.0
	done = true
	portrait.texture = m.portrait()
	name_label.text = m.name()
	class_label.text = m.def.display_name
	level_label.text = "LEVEL %d" % m.level
	_set_mode("points")
	visible = true
	points.open(party, m)
	points.derived_box.reset_size()
	points_cards[1].size.y = points.derived_box.get_combined_minimum_size().y + 10.0  # (A caster has more numbers.)
	_refresh()


func _set_mode(which: String) -> void:
	mode = which
	var on := which == "points"
	points.visible = on
	points.derived_box.visible = on
	points.hint_label.visible = on
	for c in points_cards:
		c.visible = on
	for n in [stats_box, gains_head, next_button, skip_button]:
		n.visible = not on
	if on:
		perk_box.visible = false
		line_label.visible = false
		line_strip.visible = false
		perk_head.visible = false
		perk_rule.visible = false


func _on_points_closed(confirmed: bool) -> void:
	visible = false
	_set_mode("level")
	points_closed.emit(confirmed)


## Jump to the end: every number landed, the perk and the line shown.
func finish() -> void:
	if rows.is_empty():
		t = maxf(t, PERK_DELAY + LINE_DELAY)
	else:
		t = maxf(t, float(rows[-1].at) + ROW_SECONDS + PERK_DELAY + LINE_DELAY)
	_refresh()


func needs_choice() -> bool:
	return perk_boxes.size() > 1 and chosen == ""


## NEXT, Space or Enter: finish the count first; then move on (once a perk is picked, where there is a choice).
func press_next() -> void:
	if not visible:
		return
	if mode == "points":
		points.confirm()
		return
	if not done:
		finish()
		return
	if needs_choice():
		return
	visible = false
	next_pressed.emit(chosen)


func press_skip() -> void:
	if not visible or mode == "points":
		return
	visible = false
	skip_all_pressed.emit()


func choose(perk_id: String) -> void:
	chosen = perk_id
	for p in data.get("perks", []):  # The picked perk's own line.
		if p.id == perk_id and str(p.get("quote", "")) != "":
			line_label.text = "%s: %s" % [data.get("speaker", ""), p.quote]
	_refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] or (event.physical_keycode == KEY_SPACE and mode == "level"):
			get_viewport().set_input_as_handled()
			press_next()  # On the points page only Enter confirms: a stray Space spends nothing.


# --------------------------------------------------------------------------
# Drawing the state at time t
# --------------------------------------------------------------------------

func _refresh() -> void:
	var still: bool = Settings.reduce_flashing
	for f in fx:
		var i := 0 if still and f.still else int(t * float(f.fps)) % int(f.frames)
		f.atlas.region = Rect2(i * f.size.x, 0, f.size.x, f.size.y)
	if mode == "points":
		portrait.self_modulate = WARM[1] if still else WARM[int(t * 4.0) % WARM.size()]
		return
	portrait.self_modulate = WARM[1] if still else WARM[int(t * 4.0) % WARM.size()]
	var end_of_rows := 0.0
	for r in rows:
		var p := clampf((t - float(r.at)) / ROW_SECONDS, 0.0, 1.0) if int(r.to) != int(r.from) else 1.0
		var shown := int(r.from) + int(floor((int(r.to) - int(r.from)) * p + 0.0001))
		r.new.text = str(shown)
		var landed: bool = int(r.to) != int(r.from) and t >= float(r.at) + ROW_SECONDS
		if landed and not r.tick.visible:
			get_tree().call_group("audio", "play", "level_tick")
		r.tick.visible = landed
		r.new.add_theme_color_override("font_color", PAPER_RED if int(r.to) != int(r.from) else INK)
		end_of_rows = maxf(end_of_rows, float(r.at) + ROW_SECONDS)
	var perk_at := end_of_rows + PERK_DELAY
	var was_done := done
	perk_box.visible = not perk_boxes.is_empty() and t >= perk_at
	perk_head.visible = perk_box.visible and perk_boxes.size() > 1
	perk_rule.visible = not perk_boxes.is_empty()
	line_label.visible = line_label.text != "" and t >= perk_at + (LINE_DELAY if not perk_boxes.is_empty() else 0.0)
	line_strip.visible = line_label.visible
	done = t >= perk_at + LINE_DELAY
	if done and not was_done:
		get_tree().call_group("audio", "play", "level_chime")
	for b in perk_boxes:
		var picked: bool = perk_boxes.size() > 1 and chosen == b.id
		b.root.add_theme_stylebox_override("panel", _perk_style(picked, perk_boxes.size() > 1, b.root.get_global_rect().has_point(b.root.get_global_mouse_position())))
	next_button.text = ("NEXT" if more else "DONE") if not needs_choice() or not done else "PICK A PERK"
	next_button.disabled = done and needs_choice()


func _fill_rows(list: Array) -> void:
	for c in stats_box.get_children():
		c.queue_free()
	rows.clear()
	var at := 0.25
	for i in list.size():
		var r: Dictionary = list[i]
		var y := float(i) * STAT_ROW
		var icon := UiArt.stat_icon(str(r.label), STAT_ICON)  # The stat's PixelLab icon in front of its name.
		if icon != null:
			icon.position = Vector2(0, y - (STAT_ICON - 8.0) / 2.0)  # Centred on the 8-unit text.
			stats_box.add_child(icon)
		var lab := _label(str(r.label).to_upper(), INK)
		lab.position = Vector2(STAT_ICON + 4.0, y)
		var old := _label(str(r.old), INK)
		old.position = Vector2(96, y)
		old.size = Vector2(32, 10)
		old.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var arrow := _label("->", PAPER_BROWN)
		arrow.position = Vector2(132, y)
		var new := _label(str(r.old), INK)
		new.position = Vector2(148, y)
		new.size = Vector2(32, 10)
		new.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var tick := TextureRect.new()
		tick.texture = load(TICK) if ResourceLoader.exists(TICK) else null
		tick.position = Vector2(184, y)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.visible = false
		for n in [lab, old, arrow, new, tick]:
			stats_box.add_child(n)
		var changed: bool = int(r.new) != int(r.old)
		rows.append({"label": lab, "old": old, "arrow": arrow, "new": new, "tick": tick, "from": int(r.old), "to": int(r.new), "at": at})
		if changed:
			at += ROW_SECONDS + ROW_GAP


func _fill_perks(list: Array) -> void:
	for c in perk_box.get_children():
		c.queue_free()
	perk_boxes.clear()
	var width := 488.0 if list.size() <= 1 else (488.0 - PERK_GAP) / 2.0
	perk_head.text = "CHOOSE ONE PERK" if list.size() > 1 else ""
	for p in list:
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(width, 72)
		box.mouse_filter = Control.MOUSE_FILTER_STOP if list.size() > 1 else Control.MOUSE_FILTER_IGNORE
		if list.size() > 1:
			box.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: choose(p.id))
			box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(row)
		var icon := TextureRect.new()
		icon.texture = p.get("icon")
		icon.visible = icon.texture != null  # Every perk has one; a perk without would let the words take the room.
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE  # The 32 px art doubled: 64 units, a 4x4 block an art pixel at 1280x720.
		icon.stretch_mode = TextureRect.STRETCH_SCALE
		icon.custom_minimum_size = Vector2(PERK_ICON, PERK_ICON)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(col)
		var head := _label(("NEW PERK: " if list.size() == 1 else "") + str(p.name).to_upper(), PAPER_RED)
		head.add_theme_constant_override("outline_size", 0)
		col.add_child(head)
		var text := _label(str(p.text), INK)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = width - (PERK_ICON + 24.0 if p.get("icon") != null else 18.0)
		col.add_child(text)
		perk_box.add_child(box)
		perk_boxes.append({"root": box, "id": str(p.id)})


# --------------------------------------------------------------------------
# Building
# --------------------------------------------------------------------------

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	page = Control.new()
	page.size = PAGE_SIZE
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(page)
	resized.connect(_place_page)
	var paper := TextureRect.new()
	paper.texture = load(PAGE) if ResourceLoader.exists(PAGE) else null
	paper.size = PAGE_SIZE
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(paper)
	var frame := Panel.new()
	var box := StyleBoxTexture.new()
	if ResourceLoader.exists(FRAME):
		box.texture = load(FRAME)
	box.set_texture_margin_all(FRAME_BORDER)
	box.draw_center = false
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	frame.add_theme_stylebox_override("panel", box)
	frame.position = Vector2(-FRAME_BORDER, -FRAME_BORDER)
	frame.size = PAGE_SIZE + Vector2(FRAME_BORDER, FRAME_BORDER) * 2.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(frame)

	# Left: the hero.
	var well := ColorRect.new()  # A dark well behind the portrait, so the fire's warmth reads on the paper.
	well.color = STONE_900
	well.position = Vector2(66, 20)
	well.size = Vector2(68, 68)
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(well)
	portrait = TextureRect.new()
	portrait.position = Vector2(68, 22)
	portrait.size = Vector2(64, 64)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(portrait)
	var lit := Control.new()  # The fire's light on the portrait's foot, kept inside the picture.
	lit.position = portrait.position
	lit.size = portrait.size
	lit.clip_contents = true
	lit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(lit)
	_add_fx(WARM_POOL, Vector2(32, 79), 1.6, true, lit)
	fx[-1].rect.modulate = Color(0.6, 0.5, 0.35)  # Softer, and toward torch gold: added straight it reads pink.
	_add_fx(EMBERS, Vector2(100, 86), 1.0, false)  # Rising from the portrait's foot.
	name_label = _centred(INK, 96)
	class_label = _centred(PAPER_BROWN, 108)
	level_label = _centred(PAPER_RED, 124)

	# Right: the numbers.
	stats_box = Control.new()
	stats_box.position = Vector2(266, 38)
	stats_box.size = Vector2(230, 96)
	stats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(stats_box)
	gains_head = _label("GAINS", INK)
	gains_head.position = Vector2(266, 22)
	page.add_child(gains_head)

	# Foot: the perk, the line, the buttons.
	perk_rule = ColorRect.new()  # A rule across the page between the numbers and the perks.
	perk_rule.color = RUST_500
	perk_rule.position = Vector2(16, 142)
	perk_rule.size = Vector2(488, 1)
	perk_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(perk_rule)
	perk_head = _label("", PAPER_RED)
	perk_head.position = Vector2(16, 148)
	perk_head.size = Vector2(488, 10)
	perk_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(perk_head)
	perk_box = HBoxContainer.new()
	perk_box.position = Vector2(16, 162)
	perk_box.add_theme_constant_override("separation", PERK_GAP)
	perk_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(perk_box)
	line_strip = Panel.new()  # The hero's line on a strip of its own, under the perks: never over them.
	line_strip.add_theme_stylebox_override("panel", _box(PAPER_CLEAN, RUST_500, 1))
	line_strip.position = Vector2(16, 244)
	line_strip.size = Vector2(488, 18)
	line_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(line_strip)
	line_label = _label("", PAPER_BROWN)
	line_label.position = Vector2(20, 248)
	line_label.size = Vector2(480, 10)
	line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line_label.clip_text = true
	page.add_child(line_label)
	skip_button = _button("SKIP ALL", Vector2(300, 272), Vector2(92, 18))
	skip_button.pressed.connect(press_skip)
	next_button = _button("NEXT", Vector2(398, 272), Vector2(106, 18))
	next_button.pressed.connect(press_next)

	# The points page: the panel on the right, its numbers in the left column under the hero.
	for r in [Rect2(238, 10, 268, 196), Rect2(56, 140, 156, 52), Rect2(16, 268, 488, 18)]:  # Clean paper under the scores, numbers, hint.
		var card := Panel.new()
		card.add_theme_stylebox_override("panel", _box(PAPER_CLEAN, RUST_500, 2 if r.size.y > 20 else 1))
		card.position = r.position
		card.size = r.size
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(card)
		points_cards.append(card)
	points = PointsPanel.new()
	points.paper = true
	points.position = Vector2(248, 16)
	points.custom_minimum_size = Vector2(240, 0)
	page.add_child(points)
	points.closed.connect(_on_points_closed)
	page.add_child(points.derived_box)
	points.derived_box.position = Vector2(64, 146)
	page.add_child(points.hint_label)  # The hovered score's hint, across the foot of the page.
	points.hint_label.position = Vector2(16, 272)
	points.hint_label.size = Vector2(488, 10)
	points.hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	points.hint_label.add_theme_color_override("font_color", PAPER_BROWN)
	for b in points.find_children("*", "Button", true, false):
		_style(b)
	_set_mode("level")
	_place_page()


## One looping sheet (a row of frames + its .json), centred on x at `foot`, its bottom edge there, drawn additively.
func _add_fx(path: String, foot: Vector2, scale_x: float, still: bool, parent: Control = null) -> void:
	if not ResourceLoader.exists(path + ".png") or not FileAccess.file_exists(path + ".json"):
		return
	var info = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	var tex: Texture2D = load(path + ".png")
	var frames: int = int(info.get("frames", 1)) if info is Dictionary else 1
	var frame_size := Vector2(tex.get_width() / frames, tex.get_height())
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = Rect2(Vector2.ZERO, frame_size)
	var rect := TextureRect.new()
	rect.texture = atlas
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.size = Vector2(round(frame_size.x * scale_x), frame_size.y)
	rect.position = (foot - Vector2(rect.size.x * 0.5, rect.size.y)).floor()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	rect.material = mat
	(parent if parent != null else page).add_child(rect)
	fx.append({"rect": rect, "atlas": atlas, "frames": frames, "fps": float(info.get("fps", 10)), "size": frame_size, "still": still})


func _place_page() -> void:
	if page != null:
		page.position = ((size - PAGE_SIZE) * 0.5).floor()


func _centred(colour: Color, y: float) -> Label:
	var l := _label("", colour)
	l.position = Vector2(10, y)
	l.size = Vector2(196, 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(l)
	return l


func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, at: Vector2, button_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.position = at
	_style(b)
	page.add_child(b)
	b.size = button_size
	return b


## The page's dark stone buttons.
func _style(b: Button) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 8)
	b.add_theme_color_override("font_color", BONE_300)
	b.add_theme_color_override("font_hover_color", TORCH_300)
	b.add_theme_color_override("font_disabled_color", Color(BONE_300, 0.45))
	b.add_theme_stylebox_override("normal", _box(STONE_700, RUST_500, 1))
	b.add_theme_stylebox_override("hover", _box(STONE_900, TORCH_700, 1))
	b.add_theme_stylebox_override("pressed", _box(STONE_900, TORCH_700, 1))
	b.add_theme_stylebox_override("disabled", _box(STONE_700, STONE_700, 1))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.clip_text = true
	UiArt.dress(b)  # The PixelLab stone plate, or the stone + and - tiles.


## A perk's panel: a 2 px rusted edge and a faint wash; the picked one torch gold with a deeper wash; the hovered one a step brighter.
func _perk_style(picked: bool, pick_of_two: bool, hovered: bool) -> StyleBoxFlat:
	var edge := TORCH_700 if picked or (hovered and pick_of_two) else RUST_500
	var fill := PAPER_PICKED if picked else PAPER_CLEAN  # Solid: no stain under the words. Hover shows in the edge.
	var s := _box(fill, edge, 2)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


func _box(fill: Color, edge: Color, width := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	s.anti_aliasing = false
	return s
