extends Control
## THE HERO EDITOR (roadmap 8b.3): a window over the party screen for one hero: their name (typed, or RANDOM
## from the class's list; left empty, the hero's own), their portrait (the arrows step through the class's) and their six ability scores.
## ROLL throws all six again (4d6,
## the lowest die dropped) as often as the player likes; RESET puts the ready-made scores back; DONE (or Escape) closes it. Beside
## the scores stand the numbers they give, each with its change from the ready-made hero. A roll the class cannot use is refused
## with a line and the scores stay as they were. The class is chosen on the card.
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

const WINDOW := Rect2(44, 26, 552, 308)
const LEFT_X := 24.0
const SCORES_X := 176.0
const NUMBERS_X := 384.0
const ROWS_Y := 48.0
const ROW := 26.0
const SAMPLE_DEFENCE := 2       # "To hit" is against a skeleton, as on the points page.
const TUMBLE_SECONDS := 0.5
const TUMBLE_STEP := 0.05

var dice := RandomNumberGenerator.new()  # Its own, so a roll never moves the combat dice.
var def: Resource
var scores := {}         # What this hero has now: score -> value.
var rolled := {}         # The roll the tumble is about to land on.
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
var score_rows := {}     # score -> {"marker", "value", "change"}
var number_rows := {}    # "hp", "mana"... -> {"name", "value", "change"}
var line_label: Label
var roll_button: Button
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
		var value := _label("", Vector2(SCORES_X + 126, y + 6), 20, BONE_300)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var change := _label("", Vector2(SCORES_X + 152, y + 6), 32, BONE_300)
		var hover := Control.new()  # The whole row tells what the score does.
		hover.position = Vector2(SCORES_X, y)
		hover.size = Vector2(184, ROW)
		window.add_child(hover)
		score_rows[key] = {"marker": marker, "hover": hover, "value": value, "change": change}
	for key in ["hp", "mana", "damage", "hit", "crit", "magic"]:
		number_rows[key] = {"name": _label("", Vector2(NUMBERS_X, 0), 72, BONE_300), "value": _label("", Vector2(NUMBERS_X + 74, 0), 40, BONE_300),
				"change": _label("", Vector2(NUMBERS_X + 114, 0), 40, BONE_300)}

	line_label = _label("", Vector2(SCORES_X, 222), WINDOW.size.x - SCORES_X - LEFT_X, STONE_100)
	line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	roll_button = _button("ROLL", Rect2(24, 252, 160, 34), roll)
	reset_button = _button("RESET", Rect2(196, 252, 160, 34), reset)
	done_button = _button("DONE", Rect2(368, 252, 160, 34), close)
	visible = false
	set_process(false)


## Show this hero, with the scores they have now.
func open(class_def: Resource, now: Dictionary, own_name := "", own_look := 0) -> void:
	def = class_def
	scores = now.duplicate()
	hero_name = own_name
	name_edit.text = own_name
	name_edit.placeholder_text = def.hero_name
	look = own_look
	step_look(0)
	class_label.text = def.display_name
	_say("")
	_show(scores)
	visible = true
	roll_button.grab_focus()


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


func reset() -> void:
	tumble_left = 0.0
	set_process(false)
	roll_button.disabled = false
	scores = Levelling.class_scores(def)
	_sound("ui_click")
	_say("")
	_show(scores)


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


## Throw all six. The numbers tumble for a moment (not with Reduce flashing) and then land.
func roll() -> void:
	if tumble_left > 0.0:
		return
	rolled = Levelling.roll_scores(dice)
	_sound("ui_click")
	if Settings.reduce_flashing:
		_land()
		return
	_say("")
	tumble_left = TUMBLE_SECONDS
	step_left = 0.0
	roll_button.disabled = true
	set_process(true)


func _process(delta: float) -> void:
	tumble_left -= delta
	step_left -= delta
	if tumble_left <= 0.0:
		_land()
	elif step_left <= 0.0:
		step_left = TUMBLE_STEP
		for key in Levelling.SCORES:
			score_rows[key].value.text = str(randi_range(Levelling.SCORE_MIN, Levelling.SCORE_MAX))
			score_rows[key].value.add_theme_color_override("font_color", STONE_100)
			score_rows[key].change.text = ""


func _land() -> void:
	tumble_left = 0.0
	set_process(false)
	roll_button.disabled = false
	if visible:
		roll_button.grab_focus()  # (A disabled button had let go of it: Enter rolls again.)
	var why := Levelling.roll_refusal(def, rolled)
	if why == "":
		scores = rolled.duplicate()
	_say(why)
	_show(scores)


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


## The line under the numbers: why a roll was refused, else what the class must have.
func _say(refusal: String) -> void:
	line_label.text = refusal if refusal != "" else "A %s needs %d or more in %s." % [def.display_name.to_lower(), Levelling.KEY_SCORE_MIN,
			Levelling.SCORE_NAMES[Levelling.needed_score(def)]]
	line_label.add_theme_color_override("font_color", WORSE if refusal != "" else STONE_100)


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
