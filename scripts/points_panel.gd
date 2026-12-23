extends PanelContainer
## "Allocate points" (roadmap 7i.6, docs/combat_design.md "Ability scores and points"): one hero's six scores with - and +, the
## points left, and what they would make of the hero (HP, mana, damage, to hit, crit) as the points move. Nothing changes until
## CONFIRM (Party.allocate); RESET puts the points back; LATER keeps them for another camp. It lives on the level-up screen's
## parchment page (level_up_screen.gd, `paper` true: dark ink, and the derived numbers in `derived_box` for the page's left
## column); the camp (camp.gd) opens it there after a hero's gains, from a bed or from SPEND POINTS.

const UiArt := preload("res://scripts/ui_art.gd")
const Levelling := preload("res://scripts/levelling.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")
const StonePanel := preload("res://scripts/stone_panel.gd")

signal closed(confirmed: bool)

var paper := false  # Set before it joins the tree: drawn on parchment (no panel of its own, ink-dark text).
var TEXT := Color("9c9278")    # Palette bone_500
var MUTED := Color("7b7a88")   # Palette stone_300
var GOLD := Color("f5cf80")    # Palette torch_300
var BETTER := Color("86a672")  # Palette slime_300
var KEY_NAME := Color("f5cf80")  # A key score's name. Palette torch_300
const SAMPLE_DEFENCE := 2        # "To hit" is shown against a skeleton's defence.

var party: Node
var member = null
var pending := {}       # score -> points moved onto it, not yet confirmed
var title: Label
var left_label: Label
var rows := {}          # score -> {marker, name, value, minus, plus}
var derived := {}       # "hp", "mana", "songs", "damage", "hit", "crit" -> Label
var derived_box: VBoxContainer  # Those labels; on paper the screen places it (it is not in this panel then).
var buttons: HBoxContainer
var hint_label: Label  # On paper: the hovered score's hint, on the page (the screen places it). Tooltips still work as well.
const IDLE_HINT := "Gold marks the scores that suit the class."


func _ready() -> void:
	if paper:
		TEXT = Color("0b0a10")      # Palette ink
		MUTED = Color("33261c")     # Palette wood_700
		GOLD = Color("d99a36")      # Palette torch_500 (the key marker)
		BETTER = Color("4a1418")    # Palette blood_700 (what has moved): dark enough for the stains
		KEY_NAME = TEXT             # On paper the gold marker alone says which scores suit the class.
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		add_theme_stylebox_override("panel", StonePanel.make())
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4 if paper else 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	title = _label("", TEXT if paper else GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	left_label = _label("", TEXT)
	head.add_child(left_label)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(body)
	var grid := VBoxContainer.new()  # A score a block: its line, then what the next point gives under it.
	grid.add_theme_constant_override("separation", 2)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(grid)
	for key in Levelling.SCORES:
		var marker := ColorRect.new()  # A small gold square by the class's key scores: a suggestion, nothing more.
		marker.color = GOLD
		marker.custom_minimum_size = Vector2(4, 4)
		marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_label := _label(Levelling.SCORE_NAMES[key].to_upper(), TEXT)
		name_label.custom_minimum_size.x = 96 if paper else 100
		name_label.tooltip_text = Levelling.SCORE_HINTS[key]
		name_label.mouse_filter = Control.MOUSE_FILTER_STOP
		var value := _label("", TEXT)
		value.custom_minimum_size.x = 26
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.tooltip_text = Levelling.SCORE_HINTS[key]
		value.mouse_filter = Control.MOUSE_FILTER_STOP
		var minus := _button("-", _move.bind(key, -1))
		var plus := _button("+", _move.bind(key, 1))
		plus.tooltip_text = "Shift+click: 5 at once."
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation", 0)
		block.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(block)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 4)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		block.add_child(line)
		var parts := [marker, name_label, value, minus, plus]
		var icon: TextureRect = UiArt.stat_icon(key, 20.0) if paper else null  # The score's PixelLab icon (on the level-up page).
		if icon != null:  # Drawn 20x20 but taking only a 14-unit-high slot, so the rows keep their height and fit the card.
			var slot := Control.new()
			slot.custom_minimum_size = Vector2(20, 14)
			slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.position = Vector2(0, -3)
			slot.add_child(icon)
			parts.insert(1, slot)
		for c in parts:
			line.add_child(c)
		var next := _label("", MUTED)  # "Next: +1 min damage": what one more point does.
		next.custom_minimum_size.x = 168 if not paper else 152
		var indent := MarginContainer.new()
		indent.add_theme_constant_override("margin_left", 8 if icon == null else 28)  # Under the name, clear of the icon.
		indent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		indent.add_child(next)
		block.add_child(indent)
		rows[key] = {"marker": marker, "name": name_label, "value": value, "minus": minus, "plus": plus, "next": next}
		for c in [name_label, value, minus, plus]:
			c.mouse_entered.connect(_show_hint.bind(key))
			c.mouse_exited.connect(_show_hint.bind(""))

	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 3)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	derived_box = stats
	hint_label = _label(IDLE_HINT, MUTED)
	if not paper:
		body.add_child(stats)
	for key in ["hp", "mana", "songs", "damage", "hit", "crit"]:
		derived[key] = _label("", TEXT)
		stats.add_child(derived[key])
	derived.hit.tooltip_text = "Against a skeleton, in the light."
	derived.hit.mouse_filter = Control.MOUSE_FILTER_STOP
	derived.damage.tooltip_text = "Fists or the weapon in hand."
	derived.damage.mouse_filter = Control.MOUSE_FILTER_STOP

	buttons = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 4 if paper else 6)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(buttons)
	for b in [["RESET", reset], ["LATER", later], ["CONFIRM", confirm]]:
		var button := _button(b[0], b[1])
		button.custom_minimum_size = Vector2((68 if b[0] == "CONFIRM" else 52) if paper else 72, 16)
		buttons.add_child(button)
	buttons.get_child(1).tooltip_text = "Keep the points for another camp."


func _show_hint(key: String) -> void:
	hint_label.text = Levelling.score_hint(key, member.def.magic if member != null else 0) if key != "" else IDLE_HINT


func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, call: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 8)
	b.custom_minimum_size = Vector2(16, 14)
	b.pressed.connect(call)
	return b


## Show this hero's scores, nothing moved yet.
func open(a_party: Node, m) -> void:
	party = a_party
	member = m
	pending.clear()
	_show_hint("")
	visible = true
	refresh()


func spent() -> int:
	var n := 0
	for key in pending:
		n += pending[key]
	return n


func _move(key: String, by: int) -> void:
	var had: int = pending.get(key, 0)
	if Input.is_key_pressed(KEY_SHIFT):
		by *= 5  # Shift+click moves five at once.
	by = clampi(by, -had, mini(member.points - spent(), Levelling.score_cap(member.start, key) - int(member.base.get(key)) - had))
	if by == 0:
		return
	pending[key] = had + by
	get_tree().call_group("audio", "play", "ui_click")
	refresh()


func reset() -> void:
	pending.clear()
	refresh()


## Keep every point for later: nothing is spent.
func later() -> void:
	pending.clear()
	visible = false
	closed.emit(false)


func confirm() -> void:
	var why: String = party.allocate(member, pending)
	if why != "":
		get_tree().call_group("hud", "show_message", why)
		return
	pending.clear()
	visible = false
	closed.emit(true)


func refresh() -> void:
	if member == null:
		return
	title.text = "ALLOCATE POINTS" if paper else member.name()
	var left: int = member.points - spent()
	left_label.text = "LEFT %d" % left if paper else "POINTS %d" % left
	left_label.add_theme_color_override("font_color", (BETTER if paper else GOLD) if left > 0 else MUTED)
	var keys: Array = Array(member.def.key_scores)
	for key in Levelling.SCORES:
		var r: Dictionary = rows[key]
		var moved: int = pending.get(key, 0)
		var score: int = int(member.base.get(key)) + moved
		r.marker.modulate.a = 1.0 if key in keys else 0.0
		r.name.add_theme_color_override("font_color", KEY_NAME if key in keys else TEXT)
		r.value.text = str(score)
		r.value.add_theme_color_override("font_color", BETTER if moved > 0 else TEXT)
		r.minus.disabled = moved <= 0
		var cap: int = Levelling.score_cap(member.start, key)
		r.plus.disabled = left <= 0 or score >= cap
		r.next.text = Levelling.next_step(key, score - int(member.def.get(key)), score >= cap, member.def.magic)
		r.name.tooltip_text = Levelling.score_hint(key, member.def.magic)
		r.value.tooltip_text = "%s Limit %d." % [r.name.tooltip_text, cap]
	var now = party.stats(member, -1, false)
	var then = party.stats(member, -1, false, pending)
	_derived("hp", "HP %d" % then.max_hp, then.max_hp != now.max_hp)
	derived.mana.visible = now.max_mana > 0
	_derived("mana", "MANA %d" % then.max_mana, then.max_mana != now.max_mana)
	derived.songs.visible = member.def.magic == Levelling.SONG
	_derived("songs", "SONGS %+d%%" % then.song_bonus, then.song_bonus != now.song_bonus)
	var bow: Resource = party.launcher_of(member)
	if bow != null:  # An archer: what the shots do (no score adds to them).
		var shot: Vector2i = party.shot_damage(member, bow)
		_derived("damage", "SHOTS %d-%d" % [shot.x, shot.y], false)
		for s in [now, then]:
			s.attack += bow.attack_bonus + member.def.launcher_attack
	else:
		_derived("damage", "DAMAGE %d-%d" % [then.damage_min, then.damage_max], then.damage_max != now.damage_max)
	var hit_now := clampi(CombatRules.hit_chance(now.attack, SAMPLE_DEFENCE) + now.hit_bonus, CombatRules.MIN_HIT, CombatRules.MAX_HIT)
	var hit := clampi(CombatRules.hit_chance(then.attack, SAMPLE_DEFENCE) + then.hit_bonus, CombatRules.MIN_HIT, CombatRules.MAX_HIT)
	_derived("hit", "TO HIT %d%%" % hit, hit != hit_now)
	var crit := CombatRules.crit_chance(then)
	_derived("crit", "CRIT %d%%" % crit, crit != CombatRules.crit_chance(now))


func _derived(key: String, text: String, changed: bool) -> void:
	derived[key].text = text
	derived[key].add_theme_color_override("font_color", BETTER if changed else TEXT)
