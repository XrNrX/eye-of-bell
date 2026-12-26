extends PanelContainer
## The rest of a hero's numbers: a second panel on the right of the inventory window (built and positioned by inventory_screen.gd,
## shown with the character sheet). The sheet has the main stats; this has what the ability scores, the class and the hero's
## condition add that the sheet has no room for: to-hit, melee and spell bonuses, charm, speed, trap setting time, mana regeneration
## what is wrong with them right now (eating, sick, shaken) and the perks they have unlocked (7i.4).
## Pure view: it reads Party and writes nothing. refresh() is called by the inventory screen whenever it refreshes the sheet.
## Every value is Party.stats() with buffs counted, since these are the numbers combat really uses.

const StonePanel := preload("res://scripts/stone_panel.gd")

const WIDTH := 150.0
const FONT := 8
const TEXT := Color(0.92, 0.89, 0.82)
const MUTED := Color(0.482, 0.478, 0.533)  # Palette stone_300.
const TITLE := Color(1, 0.85, 0.3)
const BETTER := Color(0.525, 0.651, 0.447)  # Palette slime_300.
const WORSE := Color(0.659, 0.404, 0.227)   # Palette rust_300.
const CHIP_FILL := Color("9c9278")  # Palette bone_500: the light backing behind a perk icon.
const CHIP_EDGE := Color("7c4426")  # Palette rust_500.

var party: Node
var rows := {}  # key -> {"row": HBoxContainer, "value": Label}
var condition_label: Label
var perks_title: Label
var perks_label: Label  # "None yet" until the first perk (level 3).
var perks_list: VBoxContainer  # A row a perk: its PixelLab icon and name, what it does in the row's tooltip.


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP  # A click on the panel must not reach the backdrop (floor drop).
	custom_minimum_size.x = WIDTH
	add_theme_stylebox_override("panel", StonePanel.make())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	col.add_child(_label("Details", TITLE))
	_row(col, "speed", "Speed", "Action speed. Higher is quicker (see Atk spd on the sheet)")
	_row(col, "hit", "To hit", "Percentage points added to every weapon's chance to hit (Dexterity)")
	_row(col, "melee", "Melee", "Damage added to melee blows and throws, low/high end (Strength)")
	_row(col, "spell", "Spell dmg", "Damage added to damage spells (Intelligence)")
	_row(col, "heal", "Heal", "Hit points added to healing spells (Wisdom)")
	_row(col, "songs", "Songs", "How much stronger this hero's songs are (Charisma, Crescendo)")
	_row(col, "charm", "Charm", "Charisma spent: a monster that could hit two heroes picks the other one more often")
	_row(col, "dodge", "Dodge", "Chance that a blow that would have landed finds nobody there")
	_row(col, "helpless", "Vs held", "Extra crit chance against a held or helpless monster")
	_row(col, "trap", "Set trap", "How long a bear trap takes this hero to set, against the usual time")
	_row(col, "regen", "Mana back", "Mana regained over time")
	col.add_child(_label("Condition", MUTED))
	condition_label = _label("", TEXT)
	condition_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	condition_label.custom_minimum_size.x = WIDTH - 16.0
	col.add_child(condition_label)
	perks_title = _label("Perks", MUTED)
	col.add_child(perks_title)
	perks_label = _label("", TEXT)
	perks_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	perks_label.custom_minimum_size.x = WIDTH - 16.0
	col.add_child(perks_label)
	perks_list = VBoxContainer.new()
	perks_list.add_theme_constant_override("separation", 2)
	perks_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(perks_list)


## The perk icon's chip: the level-up page's parchment (bone_500) with a 1-unit rust edge, square corners.
func _chip_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = CHIP_FILL
	box.border_color = CHIP_EDGE
	box.set_border_width_all(1)
	box.set_content_margin_all(1)
	box.anti_aliasing = false
	return box


func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", FONT)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_PASS  # Tooltips work, clicks still fall to the panel.
	return l


func _row(parent: Control, key: String, text: String, tip: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = tip
	var n := _label(text, MUTED)
	n.custom_minimum_size.x = 72
	var v := _label("", TEXT)
	row.add_child(n)
	row.add_child(v)
	parent.add_child(row)
	rows[key] = {"row": row, "value": v}


func _set_row(key: String, value: String, visible_row := true, colour := TEXT) -> void:
	var r: Dictionary = rows[key]
	r.row.visible = visible_row
	r.value.text = value
	r.value.add_theme_color_override("font_color", colour)


func _signed(n: int, suffix := "") -> String:
	return ("+%d%s" % [n, suffix]) if n > 0 else ("%d%s" % [n, suffix])


func refresh(a_party: Node, slot: int) -> void:
	party = a_party
	var m = party.member(slot)
	if m == null:
		return
	var s = party.stats(m)
	var caster: bool = s.max_mana > 0
	_set_row("speed", str(s.speed))
	_set_row("hit", _signed(s.hit_bonus, "%"), true, BETTER if s.hit_bonus > 0 else (WORSE if s.hit_bonus < 0 else TEXT))
	var melee := _signed(s.melee_bonus) if s.melee_bonus == s.melee_max_bonus else "%s/%s" % [_signed(s.melee_bonus), _signed(s.melee_max_bonus)]
	_set_row("melee", melee, true, BETTER if s.melee_max_bonus > 0 else (WORSE if s.melee_max_bonus < 0 else TEXT))
	_set_row("spell", _signed(s.spell_damage_bonus), m.def.magic == 1, BETTER if s.spell_damage_bonus > 0 else (WORSE if s.spell_damage_bonus < 0 else TEXT))
	_set_row("heal", _signed(s.heal_bonus), caster and (s.heal_bonus != 0 or m.def.magic == 2), BETTER if s.heal_bonus > 0 else (WORSE if s.heal_bonus < 0 else TEXT))
	_set_row("songs", "%+d%%" % roundi((party.song_power(m) - 1.0) * 100.0), m.def.magic == 3, BETTER if party.song_power(m) > 1.0 else TEXT)
	_set_row("charm", "%d%%" % s.charm, s.charm != 0)
	_set_row("dodge", "%d%%" % roundi(party.dodge_chance(m) * 100.0), party.dodge_chance(m) > 0.0)
	_set_row("helpless", "%d%%" % s.helpless_crit)
	_set_row("trap", "x%.1f" % s.trap_set_time, true, BETTER if s.trap_set_time < 1.0 else TEXT)
	var regen_scale: float = 1.0 + (party.perk_value(m, "mana_faster") if party.has_method("perk_value") else 0.0)  # Deep breath
	var regen_text := "1 per %ds" % int(party.MANA_REGEN_TIME) if regen_scale == 1.0 else "1 per %.1fs" % (party.MANA_REGEN_TIME / regen_scale)
	_set_row("regen", regen_text, caster, BETTER if regen_scale > 1.0 else TEXT)

	var lines := []
	if not m.is_alive():
		lines.append("Fallen.")
	if m.food_left > 0.0:
		lines.append("Eating: %ds left" % ceili(m.food_left))
	if m.shape != null:
		lines.append("%s: %ds left" % [str(m.shape.shape).capitalize(), ceili(m.shape_left)])
	if m.def.keeps_vow and m.is_alive():
		lines.append("Vow holds: +%d def" % party.aura() if not m.vow_broken else ("Vow broken" if m.vow_mends_in <= 0.0 else "Vow broken: %ds" % ceili(m.vow_mends_in)))
	if m.judge != null:
		lines.append("Judgement: %ds left" % ceili(m.judge_left))
	if m.poultice_left > 0.0:
		lines.append("Poultice: %ds left" % ceili(m.poultice_left))
	if m.sick_left > 0.0:
		lines.append("Sick: %ds left" % ceili(m.sick_left))
	if m.shaken_left > 0.0:
		lines.append("Shaken: %ds left" % ceili(m.shaken_left))
	if lines.is_empty():
		lines.append("Well")
	condition_label.text = "\n".join(lines)
	condition_label.add_theme_color_override("font_color", WORSE if not m.is_alive() or m.sick_left > 0.0 or m.shaken_left > 0.0 or m.vow_broken else TEXT)

	var perks: Array = party.perks_of(m) if party.has_method("perks_of") else []
	perks_label.text = "None yet"
	perks_label.visible = perks.is_empty()
	perks_label.add_theme_color_override("font_color", MUTED)
	for c in perks_list.get_children():
		perks_list.remove_child(c)
		c.queue_free()
	for perk in perks:  # Five at most (level 17): icon and name, the rule in the tooltip.
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.tooltip_text = "%s: %s" % [perk.display_name, perk.text]
		var icon := TextureRect.new()
		icon.texture = perk.icon
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE  # The 32 px art in a 16-unit box: 1:1 at 1280x720.
		icon.stretch_mode = TextureRect.STRETCH_SCALE
		icon.custom_minimum_size = Vector2(16, 16)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chip := PanelContainer.new()  # A small parchment chip behind the icon, so the dark ones read on the stone.
		chip.add_theme_stylebox_override("panel", _chip_style())
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.add_child(icon)
		row.add_child(chip)
		var name_label := _label(perk.display_name, TITLE)
		name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.custom_minimum_size.x = WIDTH - 36.0  # Room for "Follow-through" on one line beside the 18-unit chip.
		row.add_child(name_label)
		perks_list.add_child(row)
