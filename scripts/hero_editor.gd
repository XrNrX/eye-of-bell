extends Control
## THE HERO EDITOR (roadmap 8b.3): a window over the party screen for one hero: their name (typed, or RANDOM
## from the class's list; left empty, the hero's own), their portrait (the arrows step through the class's) and their six ability scores.
## Each score has its own ROLL (4d6, the lowest die dropped) and one more, AGAIN, whose result stands. With all six rolled there
## are 5 points to add with - and +, none over 18. RESET puts the ready-made scores back but gives no rolls back; TAKE BACK undoes
## it. DONE (or Escape) closes it. Beside the scores stand the numbers they give, each with its change from the ready-made hero.
## What has been rolled and added is the hero's sheet (Levelling.new_sheet), which the party screen keeps, so closing the window
## or changing class and back gives no new rolls. The class is chosen on the card.
## Rules: docs/combat_design.md "The party screen: rolled scores".

signal closed

const Levelling := preload("res://scripts/levelling.gd")
const HeroStats := preload("res://scripts/hero_stats.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")
const StonePanel := preload("res://scripts/stone_panel.gd")
const UiArt := preload("res://scripts/ui_art.gd")
const PartySetup := preload("res://scripts/party_setup.gd")
const Portraits := preload("res://scripts/portraits.gd")
const Settings := preload("res://scripts/settings.gd")

const INK := Color("0b0a10")
const STONE_700 := Color("31303c")
const STONE_100 := Color("aaa9b4")
const BONE_300 := Color("c9c0a4")
const TORCH_500 := Color("d99a36")
const TORCH_300 := Color("f5cf80")
const BETTER := Color("86a672")  # Palette slime_300, as on the character sheet.
const WORSE := Color("a8673a")   # Palette rust_300.

const WINDOW := Rect2(16, 26, 608, 308)
const LEFT_X := 24.0
const SCORES_X := 168.0
const NUMBERS_X := 442.0
const ROWS_Y := 48.0
const ROW := 26.0
const SAMPLE_DEFENCE := 2       # "To hit" is against a skeleton, as on the points page.
const TUMBLE_SECONDS := 0.5
const TUMBLE_STEP := 0.05

var dice := RandomNumberGenerator.new()  # Its own, so a roll never moves the combat dice.
var def: Resource
var sheet := {}          # Their rolls and added points (Levelling.new_sheet): the party screen's own, changed in place.
var scores := {}         # What this hero has now: score -> value.
var rolling := ""        # The score whose numbers are tumbling...
var landing := 0         # ...and what it is about to land on.
var tumble_left := 0.0
var step_left := 0.0

var window: Panel
var hero_name := ""      # The name given, "" for the hero's own.
var look := 0            # Which portrait.
var portrait: TextureRect
var name_edit: LineEdit
var random_button: Button
var look_buttons: Array[Button] = []
var look_label: Label
var class_label: Label
var score_rows := {}     # score -> {"marker", "value", "change", "roll", "minus", "plus"}
var number_rows := {}    # "hp", "mana"... -> {"name", "value", "change"}
var line_label: Label
var points_label: Label
var reset_button: Button
var done_button: Button


func _ready() -> void:
	dice.randomize()
	position = Vector2.ZERO
	size = Vector2(640, 360)
	mouse_filter = Control.MOUSE_FILTER_STOP  # Nothing under it can be clicked.
	var dark := ColorRect.new()
	dark.color = Color(INK, 0.7)
	dark.size = size
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	window = Panel.new()
	window.add_theme_stylebox_override("panel", StonePanel.make())
	window.position = WINDOW.position
	window.size = WINDOW.size
	add_child(window)

	portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.position = Vector2(LEFT_X, 20)
	portrait.size = Vector2(128, 128)
	window.add_child(portrait)
	look_buttons = [_small_button("<", Rect2(LEFT_X, 152, 24, 18), step_look.bind(-1)), _small_button(">", Rect2(LEFT_X + 104, 152, 24, 18), step_look.bind(1))]
	look_label = _label("", Vector2(LEFT_X + 24, 157), 80, BONE_300)
	look_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit = _name_box(Rect2(LEFT_X, 174, 128, 20))
	random_button = _small_button("RANDOM NAME", Rect2(LEFT_X, 198, 128, 18), random_name)
	class_label = _label("", Vector2(LEFT_X, 222), 128, STONE_100)
	class_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_label("ABILITY SCORES", Vector2(SCORES_X, 22), 180, TORCH_300)
	points_label = _label("", Vector2(SCORES_X + 170, 22), 94, TORCH_500)
	points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label("WHAT THEY GIVE", Vector2(NUMBERS_X, 22), 150, TORCH_300)
	for i in Levelling.SCORES.size():
		var key: String = Levelling.SCORES[i]
		var y := ROWS_Y + i * ROW
		var marker := ColorRect.new()  # Gold: the scores that suit the class, as on the points page.
		marker.color = TORCH_500
		marker.position = Vector2(SCORES_X - 8, y + 8)
		marker.size = Vector2(4, 4)
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		window.add_child(marker)
		var icon := UiArt.stat_icon(key, 20.0)
		if icon != null:
			icon.position = Vector2(SCORES_X, y)
			window.add_child(icon)
		_label(Levelling.SCORE_NAMES[key], Vector2(SCORES_X + 26, y + 6), 100, BONE_300)
		var value := _label("", Vector2(SCORES_X + 122, y + 6), 20, BONE_300)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var change := _label("", Vector2(SCORES_X + 145, y + 6), 24, BONE_300)
		var hover := Control.new()  # The whole row tells what the score does.
		hover.position = Vector2(SCORES_X, y)
		hover.size = Vector2(168, ROW)
		window.add_child(hover)
		score_rows[key] = {"marker": marker, "hover": hover, "value": value, "change": change,
				"roll": _small_button("ROLL", Rect2(SCORES_X + 170, y + 1, 50, 18), roll.bind(key)),
				"minus": _small_button("-", Rect2(SCORES_X + 222, y + 1, 20, 18), add_point.bind(key, -1)),
				"plus": _small_button("+", Rect2(SCORES_X + 244, y + 1, 20, 18), add_point.bind(key, 1))}
	for key in ["hp", "mana", "damage", "hit", "crit", "magic"]:
		number_rows[key] = {"name": _label("", Vector2(NUMBERS_X, 0), 72, BONE_300), "value": _label("", Vector2(NUMBERS_X + 74, 0), 40, BONE_300),
				"change": _label("", Vector2(NUMBERS_X + 114, 0), 40, BONE_300)}

	line_label = _label("", Vector2(SCORES_X, 222), WINDOW.size.x - SCORES_X - LEFT_X, STONE_100)
	line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reset_button = _button("RESET", Rect2(136, 252, 160, 34), reset)
	done_button = _button("DONE", Rect2(312, 252, 160, 34), close)
	visible = false
	set_process(false)


## Show this hero, with the rolls and points they have so far.
func open(class_def: Resource, their_sheet: Dictionary, own_name := "", own_look := 0) -> void:
	def = class_def
	sheet = their_sheet
	hero_name = own_name
	name_edit.text = own_name
	name_edit.placeholder_text = def.hero_name
	look = own_look
	step_look(0)
	class_label.text = def.display_name
	visible = true
	_refresh()
	_focus_next()


func close() -> void:
	if tumble_left > 0.0:
		_land()  # Leaving mid-roll keeps the roll.
	hero_name = PartySetup.clean_name(name_edit.text)
	if hero_name == def.hero_name:
		hero_name = ""
	name_edit.release_focus()
	_sound("ui_click")
	visible = false
	closed.emit()


## Back to the ready-made scores, with what was rolled put by; pressed again, that is taken back. No roll is ever given back.
func reset() -> void:
	if tumble_left > 0.0:
		_land()
	if not sheet.aside.is_empty():
		for part in ["base", "rolled", "added"]:
			sheet[part] = sheet.aside[part]
		sheet.aside = {}
	elif not sheet.rolled.is_empty():
		sheet.aside = {"base": sheet.base, "rolled": sheet.rolled, "added": sheet.added}
		sheet.base = Levelling.class_scores(def)
		sheet.rolled = {}
		sheet.added = {}
	_sound("ui_click")
	_refresh()


## The next or the last portrait, round and round.
func step_look(by: int) -> void:
	var n := Portraits.count(def)
	look = posmod(look + by, n)
	portrait.texture = Portraits.texture(def, look)
	look_label.text = "%d of %d" % [look + 1, n]
	for c in [look_label] + look_buttons:
		c.visible = n > 1
	if by != 0:
		_sound("ui_click")


## A name from the class's list, never the one already there.
func random_name() -> void:
	var others := Array(def.random_names).filter(func(n): return n != name_edit.text)  # for n in random_names: keep it unless it is the one shown
	if others.is_empty():
		return
	name_edit.text = others[dice.randi_range(0, others.size() - 1)]
	_sound("ui_click")


## Only what a name may hold can be typed or pasted.
func _on_name_typed(text: String) -> void:
	var fit := PartySetup.clean_name(text, false)
	if fit != text:
		var at := name_edit.caret_column
		name_edit.text = fit
		name_edit.caret_column = mini(maxi(0, at - (text.length() - fit.length())), fit.length())


func rolls_left(key: String) -> int:
	return Levelling.ROLLS_PER_SCORE - int(sheet.rolls.get(key, 0))


## Throw one score. Its number tumbles for a moment (not with Reduce flashing) and then lands.
func roll(key: String) -> void:
	if tumble_left > 0.0:
		_land()
	if rolls_left(key) <= 0:
		return
	sheet.rolls[key] = int(sheet.rolls.get(key, 0)) + 1  # Spent now: closing the window in mid-roll does not save it.
	sheet.aside = {}
	rolling = key
	landing = Levelling.roll_score(dice)
	_sound("ui_click")
	if Settings.reduce_flashing:
		_land()
		return
	tumble_left = TUMBLE_SECONDS
	step_left = 0.0
	score_rows[key].roll.disabled = true
	set_process(true)


func _process(delta: float) -> void:
	tumble_left -= delta
	step_left -= delta
	if tumble_left <= 0.0:
		_land()
	elif step_left <= 0.0:
		step_left = TUMBLE_STEP
		var row: Dictionary = score_rows[rolling]
		row.value.text = str(randi_range(Levelling.SCORE_MIN, Levelling.SCORE_MAX))
		row.value.add_theme_color_override("font_color", STONE_100)
		row.change.text = ""


func _land() -> void:
	tumble_left = 0.0
	set_process(false)
	sheet.base[rolling] = landing
	sheet.rolled[rolling] = true
	sheet.added[rolling] = mini(int(sheet.added.get(rolling, 0)), Levelling.SCORE_MAX - landing)  # What no longer fits is there to add again.
	rolling = ""
	_refresh()
	_focus_next()


## Add one of the points to a score, or take one off again.
func add_point(key: String, by: int) -> void:
	if tumble_left > 0.0:
		_land()
	if _can_add(key, by):
		sheet.added[key] = int(sheet.added.get(key, 0)) + by
		_sound("ui_click")
		_refresh()


func _can_add(key: String, by: int) -> bool:
	if by < 0:
		return int(sheet.added.get(key, 0)) > 0
	return Levelling.points_left(sheet) > 0 and int(scores[key]) < Levelling.SCORE_MAX


## The keyboard goes to the next score not yet rolled, never to AGAIN: Enter must not gamble a good roll away.
func _focus_next() -> void:
	if not visible:
		return
	for key in Levelling.SCORES:
		if not sheet.rolled.has(key) and rolls_left(key) > 0:
			score_rows[key].roll.grab_focus()
			return
	done_button.grab_focus()


# --------------------------------------------------------------------------
# Showing
# --------------------------------------------------------------------------

## The numbers these scores give a hero of this class: bare hands, no gear.
static func numbers(class_def: Resource, with_scores: Dictionary) -> HeroStats:
	var s := HeroStats.new()
	s.take(class_def)
	for key in with_scores:
		s.set(key, int(with_scores[key]))
	s.apply_scores(class_def)
	s.add_melee_bonus()
	return s


func _refresh() -> void:
	scores = Levelling.sheet_scores(sheet)
	_show(scores)
	var left := Levelling.points_left(sheet)
	var all_rolled: bool = sheet.rolled.size() == Levelling.SCORES.size()
	points_label.text = "POINTS %d" % left if all_rolled else ""
	for key in Levelling.SCORES:
		var row: Dictionary = score_rows[key]
		var rolls := rolls_left(key)
		row.roll.text = "ROLL" if rolls == Levelling.ROLLS_PER_SCORE else "AGAIN"
		row.roll.disabled = rolls <= 0
		row.roll.tooltip_text = ["Both rolls are used.", "One more roll. It stands, better or worse."][rolls] if rolls < 2 else "Four dice, the lowest dropped."
		row.minus.visible = all_rolled
		row.plus.visible = all_rolled
		row.minus.disabled = not _can_add(key, -1)
		row.plus.disabled = not _can_add(key, 1)
	reset_button.text = "TAKE BACK" if not sheet.aside.is_empty() else "RESET"
	reset_button.tooltip_text = "Your rolls and points again." if not sheet.aside.is_empty() else "The ready-made scores. No rolls are given back."
	reset_button.disabled = sheet.aside.is_empty() and sheet.rolled.is_empty()
	_say(left)


func _show(shown: Dictionary) -> void:
	var ready_made := Levelling.class_scores(def)
	for key in Levelling.SCORES:
		var row: Dictionary = score_rows[key]
		row.marker.visible = key in def.key_scores
		row.hover.tooltip_text = Levelling.score_hint(key, def.magic)
		row.value.text = str(shown[key])
		row.value.add_theme_color_override("font_color", BONE_300)
		_change(row.change, int(shown[key]) - int(ready_made[key]))
	var now := numbers(def, shown)
	var was := numbers(def, ready_made)
	var lines := [["hp", "HP", str(now.max_hp), now.max_hp - was.max_hp, ""]]
	if was.max_mana > 0:
		lines.append(["mana", "Mana", str(now.max_mana), now.max_mana - was.max_mana, ""])
	lines.append(["damage", "Damage", "%d-%d" % [now.damage_min, now.damage_max],
			(now.damage_min + now.damage_max) - (was.damage_min + was.damage_max), "%d-%d" % [was.damage_min, was.damage_max]])
	lines.append(["hit", "To hit", "%d%%" % _to_hit(now), _to_hit(now) - _to_hit(was), ""])
	lines.append(["crit", "Crit", "%d%%" % CombatRules.crit_chance(now), CombatRules.crit_chance(now) - CombatRules.crit_chance(was), ""])
	if def.magic == 1:
		lines.append(["magic", "Spells", "%+d" % now.spell_damage_bonus, now.spell_damage_bonus, " "])
	elif def.magic == 2:
		lines.append(["magic", "Healing", "%+d" % now.heal_bonus, now.heal_bonus, " "])
	elif def.magic == Levelling.SONG:
		lines.append(["magic", "Songs", "%+d%%" % now.song_bonus, now.song_bonus, " "])
	for key in number_rows:
		for l in number_rows[key].values():
			l.visible = false
	for i in lines.size():
		var row: Dictionary = number_rows[lines[i][0]]
		for l in row.values():
			l.visible = true
			l.position.y = ROWS_Y + i * ROW + 6
		row.name.text = lines[i][1]
		row.value.text = lines[i][2]
		_change(row.change, lines[i][3], lines[i][4])
		if lines[i][4] != "":
			row.value.add_theme_color_override("font_color", _colour(lines[i][3]))


## The change from the ready-made hero, in the sheet's better and worse colours. `was` is shown instead of a number for a range.
func _change(label: Label, by: int, was := "") -> void:
	label.text = "" if by == 0 else ("%+d" % by if was == "" else ("" if was == " " else "(%s)" % was))
	label.add_theme_color_override("font_color", _colour(by) if was == "" else STONE_100)


func _colour(by: int) -> Color:
	return BETTER if by > 0 else (WORSE if by < 0 else BONE_300)


static func _to_hit(s: HeroStats) -> int:
	return clampi(CombatRules.hit_chance(s.attack, SAMPLE_DEFENCE) + s.hit_bonus, CombatRules.MIN_HIT, CombatRules.MAX_HIT)


## The line under the numbers: what is wrong, else what to do next.
func _say(left: int) -> void:
	var wrong := Levelling.roll_refusal(def, scores)
	if wrong != "":
		line_label.text = wrong
	elif left > 0:
		line_label.text = "%d to add. No score can start above %d." % [left, Levelling.SCORE_MAX]
	elif sheet.rolled.is_empty():
		line_label.text = "Two rolls each. The second one stands."
	elif sheet.rolled.size() < Levelling.SCORES.size():
		line_label.text = "Roll all six for %d points to add." % Levelling.START_POINTS
	else:
		line_label.text = "Ready."
	line_label.add_theme_color_override("font_color", WORSE if wrong != "" else STONE_100)


func _label(text: String, at: Vector2, width: float, colour: Color) -> Label:
	var out := Label.new()
	out.text = text
	out.position = at
	out.add_theme_font_size_override("font_size", 8)
	out.add_theme_color_override("font_color", colour)
	out.add_theme_color_override("font_shadow_color", INK)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(out)
	out.size = Vector2(width, 8)
	return out


func _small_button(text: String, rect: Rect2, action: Callable) -> Button:
	var out := _button(text, rect, action)
	out.add_theme_font_size_override("font_size", 8)
	out.size = rect.size  # Again: the big font had stretched it.
	return out


func _name_box(rect: Rect2) -> LineEdit:
	var out := LineEdit.new()
	out.max_length = PartySetup.NAME_MAX
	out.context_menu_enabled = false
	out.alignment = HORIZONTAL_ALIGNMENT_CENTER
	out.add_theme_font_size_override("font_size", 8)
	out.add_theme_color_override("font_color", TORCH_300)
	out.add_theme_color_override("font_placeholder_color", TORCH_300)  # Their own name is a name, not a prompt.
	out.add_theme_color_override("caret_color", TORCH_300)
	for state in ["normal", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = INK
		box.border_color = TORCH_500 if state == "focus" else STONE_700
		box.set_border_width_all(2)
		box.content_margin_left = 4
		box.content_margin_right = 4
		out.add_theme_stylebox_override(state, box)
	out.position = rect.position
	out.size = rect.size
	out.tooltip_text = "Click to change the name."
	out.text_changed.connect(_on_name_typed)
	out.text_submitted.connect(func(_text): done_button.grab_focus())
	window.add_child(out)
	return out


func _button(text: String, rect: Rect2, action: Callable) -> Button:
	var out := Button.new()
	out.text = text
	out.position = rect.position
	out.size = rect.size
	out.pressed.connect(action)
	window.add_child(out)
	return out


func _sound(sound: String) -> void:
	get_tree().call_group("audio", "play", sound)
