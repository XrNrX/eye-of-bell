extends PanelContainer
## The character sheet: a panel beside the inventory window (built and positioned by
## inventory_screen.gd, which owns it) showing the focused hero's portrait, class,
## HP and mana, combat stats and equipped items. Opened by clicking a hero's name on
## the party HUD or the name in the inventory header (a second click on that closes it).
##
## Stat values come from Party.stats() with buffs left out, so they show what
## the *gear* does: the total is plain and what gear adds follows it in brackets, "(+n)" in green when
## it raises the stat and "(-n)" in red when it lowers it (the base value is in the row's tooltip). Active buffs (Shield, Bless) are
## listed below the equipment, one per line. Plain colours alone would fail a colour-blind player, hence
## the signed numbers. The palette has no red or green: better = slime_300, worse =
## rust_300, the nearest it has.
##
## Pure view: it reads Party and writes nothing. refresh() is called by the inventory
## screen after every change, so equipping a sword updates it live.

const LEGEND := Color("f5cf80")  # torch_300: gold, the legendary items' colour.
const CombatRules := preload("res://scripts/combat_rules.gd")
const Levelling := preload("res://scripts/levelling.gd")
const StonePanel := preload("res://scripts/stone_panel.gd")
const ItemDef := preload("res://scripts/item_def.gd")
const XP_FILL := Color("d99a36")  # Palette torch_500
const XP_BACK := Color("31303c")  # Palette stone_700

const WIDTH := 150.0
const XP_BAR_WIDTH := 96.0
const TEXT := Color(0.92, 0.89, 0.82)
const MUTED := Color(0.482, 0.478, 0.533)         # Palette stone_300.
const TITLE := Color(1, 0.85, 0.3)
const BETTER := Color(0.525, 0.651, 0.447)          # Palette slime_300.
const WORSE := Color(0.659, 0.404, 0.227)         # Palette rust_300.
const FONT := 8

var party: Node
var portrait: TextureRect
var title: Label
var class_label: Label
var row_label: Label
var rows := {}          # stat key -> {name, value, delta} labels
var buff_label: Label
var legend_label: Label
var gear_labels := []   # One per hand slot, then armour and head.
var score_labels := {}  # Ability score -> its label ("STR 14").
var points_label: Label
var mana_row: Control
var spell_crit_row: Control
var xp_bar: ColorRect   # Under the XP row: how far the party is toward the next level.
var xp_fill: ColorRect
var perk_label: Label  # Under the XP bar: the perks the hero has unlocked (7i.4), each line's text in the tooltip.


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP  # Clicks on the sheet must not reach the backdrop (floor drop).
	custom_minimum_size.x = WIDTH
	add_theme_stylebox_override("panel", StonePanel.make())

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(48, 48)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(portrait)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(names)
	title = _label("", TITLE)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # "Brother Felix" is wider than the space beside the portrait.
	title.custom_minimum_size.x = WIDTH - 16.0 - 48.0 - 8.0  # As wide as the gear lines below allow the head to be: the sheet stays the width it was.
	names.add_child(title)
	class_label = _label("", MUTED)  # The class, under the hero's name.
	names.add_child(class_label)
	row_label = _label("", MUTED)
	names.add_child(row_label)

	_stat_row(col, "level", "Level")
	_stat_row(col, "xp", "XP")
	xp_bar = ColorRect.new()
	xp_bar.color = XP_BACK
	xp_bar.custom_minimum_size = Vector2(XP_BAR_WIDTH, 2)
	xp_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_fill = ColorRect.new()
	xp_fill.color = XP_FILL
	xp_fill.size = Vector2(0, 2)
	xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_bar.add_child(xp_fill)
	col.add_child(xp_bar)
	perk_label = _label("", LEGEND)
	perk_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	perk_label.custom_minimum_size.x = WIDTH - 16.0
	perk_label.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(perk_label)
	_stat_row(col, "hp", "HP")
	mana_row = _stat_row(col, "mana", "Mana")

	_stat_row(col, "attack", "Attack")
	_stat_row(col, "defence", "Defence")
	_stat_row(col, "damage", "Damage")
	_stat_row(col, "swing", "Atk spd")
	_stat_row(col, "crit", "Crit")
	spell_crit_row = _stat_row(col, "spell_crit", "Sp. crit")

	var scores := GridContainer.new()  # The six ability scores, two to a line; what was spent shows in green.
	scores.columns = 2
	scores.add_theme_constant_override("h_separation", 16)
	scores.add_theme_constant_override("v_separation", 3)
	scores.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(scores)
	for key in ["strength", "intelligence", "dexterity", "wisdom", "constitution", "charisma"]:
		var l := _label("", TEXT)
		l.custom_minimum_size.x = 48
		score_labels[key] = l
		scores.add_child(l)
	points_label = _label("", BETTER)
	col.add_child(points_label)

	col.add_child(_heading("Equipped"))
	for i in 4:
		var l := _label("", TEXT)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.x = WIDTH - 16
		col.add_child(l)
		gear_labels.append(l)

	buff_label = _label("", BETTER)  # Buffs are good news.
	col.add_child(buff_label)

	legend_label = _label("", LEGEND)  # Every legendary item the hero holds, by name; its blurb, power and price are the tooltip (7g.1).
	legend_label.mouse_filter = Control.MOUSE_FILTER_STOP
	legend_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend_label.custom_minimum_size.x = WIDTH - 16.0
	col.add_child(legend_label)


func _label(text: String, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", FONT)
	l.add_theme_color_override("font_color", colour)
	l.mouse_filter = Control.MOUSE_FILTER_PASS  # Tooltips work, clicks still fall to the panel.
	return l


func _heading(text: String) -> Label:
	var l := _label(text, MUTED)
	l.add_theme_constant_override("line_spacing", 0)
	return l


## One stat row: "Attack   4 (+1)". The bracket (what gear adds) is a separate label so only it takes the colour.
func _stat_row(parent: Control, key: String, text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var n := _label(text, MUTED)
	n.custom_minimum_size.x = 64
	var v := _label("", TEXT)
	var d := _label("", TEXT)
	for l in [n, v, d]:
		row.add_child(l)
	parent.add_child(row)
	rows[key] = {"name": n, "value": v, "delta": d, "row": row}
	return row


## Redraw for this hero.
func refresh(a_party: Node, slot: int) -> void:
	party = a_party
	var m = party.member(slot)
	portrait.texture = m.portrait()
	title.text = m.name()
	class_label.text = m.def.display_name  # The class: "Fighter", "Mage"...
	row_label.text = "Front row" if slot < 2 else "Back row"
	if not m.is_alive():
		row_label.text = "Dead"

	var gear = party.stats(m, -1, false)  # Weapon and armour, no buffs.
	var base = m.def

	var curve: Array = party.curve()
	var earned: int = party.earned_level()
	var top: bool = earned >= curve.size()
	_show(rows.level, "%d (top)" % m.level if m.level >= curve.size() else str(m.level), "+%d" % (earned - m.level) if earned > m.level else "", BETTER,
			"A level waits for the camp fire" if earned > m.level else "Levels are taken at a camp fire")
	_show(rows.xp, str(party.xp) if top else "%d/%d" % [party.xp, curve[earned]], "", TEXT, "The party's shared XP, and what the next level needs")
	var part := 1.0 if top else float(party.xp - curve[earned - 1]) / float(curve[earned] - curve[earned - 1])
	xp_fill.size.x = floorf(XP_BAR_WIDTH * clampf(part, 0.0, 1.0))
	var perks: Array = party.perks_of(m) if party.has_method("perks_of") else []
	perk_label.visible = not perks.is_empty()
	# One line: the newest perk, and how many more (up to five by level 17); the tooltip and the Details panel list them all.
	perk_label.text = ("Perk: " + perks[-1].display_name) if perks.size() == 1 else ("Perks: %s +%d" % [perks[-1].display_name, perks.size() - 1]) if not perks.is_empty() else ""
	perk_label.tooltip_text = "\n".join(perks.map(func(p): return "%s: %s" % [p.display_name, p.text]))
	_show(rows.hp, "%d/%d" % [m.hp, party.stats(m).max_hp], "", TEXT, "")
	mana_row.visible = party.stats(m).max_mana > 0 or m.def.rages
	rows.mana.name.text = "Rage" if m.def.rages else "Mana"
	if m.def.rages:
		_show(rows.mana, "%ds left" % ceili(m.raging_left) if m.raging_left > 0.0 else "%d/100" % int(m.rage), "", TEXT,
				"Wounds and kills fill it. Full: %d s of half as much damage again" % int(party.rage_seconds(m)))
	else:
		_show(rows.mana, "%d/%d" % [int(m.mana), party.stats(m).max_mana], "", TEXT, "")

	_numeric("attack", gear.attack, base.attack)
	_numeric("defence", gear.defence, base.defence)

	var avg_gear: float = (gear.damage_min + gear.damage_max) / 2.0
	var avg_base: float = (base.damage_min + base.damage_max) / 2.0
	var dmg := "%d-%d" % [gear.damage_min, gear.damage_max]
	var dmg_diff := int(round(avg_gear - avg_base))
	var dmg_tip := "Bare hands %d-%d. Average damage %s from gear" % [base.damage_min, base.damage_max, "%+d" % dmg_diff]
	var bonus := _bonus_text(dmg_diff)
	if dmg.length() + bonus.length() > 9:
		bonus = ""  # High levels: "19-25 (+17)" is too wide for the sheet; the tooltip still says it.
	var bow: Resource = party.launcher_of(m)
	if bow != null:  # A bow or slingshot and no blade: what its shots do.
		var shot: Vector2i = party.shot_damage(m, bow)
		dmg = "%d-%d" % [shot.x, shot.y]
		bonus = ""
		avg_gear = (shot.x + shot.y) / 2.0
		dmg_tip = "A shot from the %s. Bare hands %d-%d" % [bow.display_name.to_lower(), base.damage_min, base.damage_max]
	_show(rows.damage, dmg, bonus, _colour_for(avg_gear - avg_base), dmg_tip)

	var slow: Resource = bow if bow != null else party.equipped_weapon(m)
	var swing: float = CombatRules.hero_cooldown(party.stats(m).speed) * party.burden(m) * (1.0 + (slow.wait_more if slow != null else 0.0))
	_show(rows.swing, "%.2fs" % swing, "", TEXT,
			"Attack speed. Speed %d: one action every %.2f s (swing, throw or cast)" % [party.stats(m).speed, swing])

	# Crit: the better of the two hands, as a share of landed hits; the tooltip gives each hand.
	var base_crit := CombatRules.crit_chance(party.stats(m))
	var left: int = party.crit_in_hand(m, 0)
	var right: int = party.crit_in_hand(m, 1)
	var crit := maxi(left, right)
	var crit_diff := crit - base_crit
	_show(rows.crit, "%d%%" % crit, _bonus_text(crit_diff), _colour_for(crit_diff),
			"Chance a landed hit is critical. Left hand %d%%, right hand %d%%" % [left, right])
	spell_crit_row.visible = party.stats(m).spell_crit > 0
	_show(rows.spell_crit, "%d%%" % party.stats(m).spell_crit, "", TEXT, "Chance a damage spell is critical")

	var spent_total := 0
	for key in Levelling.SCORES:
		var l: Label = score_labels[key]
		var spent: int = int(m.base.get(key)) - int(m.start[key])
		spent_total += maxi(0, spent)
		l.text = "%s %d" % [key.substr(0, 3).to_upper(), int(m.base.get(key))]
		l.add_theme_color_override("font_color", BETTER if spent > 0 else TEXT)
		l.tooltip_text = "%s. %s%s" % [Levelling.SCORE_NAMES[key], Levelling.score_hint(key, m.def.magic), " (+%d spent)" % spent if spent > 0 else ""]
	points_label.visible = m.points > 0 or spent_total > 0  # The allocated total, and what waits.
	points_label.text = "Spent %d Left %d" % [spent_total, m.points] if m.points > 0 else "Spent %d" % spent_total
	points_label.tooltip_text = "Points put into scores, and those still to spend at a camp fire."

	var hands: Array = m.hands
	gear_labels[0].text = "L " + _item_name(hands[0])
	gear_labels[1].text = "R " + _item_name(hands[1])
	gear_labels[2].text = "A " + _item_name(m.armour)
	gear_labels[3].text = "H " + _item_name(m.head)
	for l in gear_labels:
		l.add_theme_color_override("font_color", MUTED if l.text.ends_with("-") else TEXT)
	for i in 2:
		gear_labels[i].mouse_filter = Control.MOUSE_FILTER_STOP  # (A label shows no tooltip otherwise.)
		gear_labels[i].tooltip_text = "%s\n%s" % [hands[i].def.display_name, hands[i].def.extra_text()] if hands[i] != null and hands[i].def.extra_text() != "" else ""

	var parts := []  # One line per buff, so a few of them can't push the sheet off the screen.
	for b in m.buffs:
		parts.append("%s %ds" % [b.spell.display_name, ceili(b.left)])
	buff_label.text = "
".join(parts)
	buff_label.visible = not parts.is_empty()

	var legends := []  # The legendary items this hero holds, anywhere: worn, ready or packed.
	for stack in m.hands + party.body_gear(m) + m.quick + m.backpack:
		if stack != null and stack.def.legendary:
			legends.append(stack.def)
	legend_label.text = "\n".join(legends.map(func(d): return d.display_name.to_upper()))
	legend_label.tooltip_text = "\n\n".join(legends.map(func(d): return "%s\n%s" % [d.display_name.to_upper(), d.legend_text().trim_prefix("LEGENDARY\n")]))  # (Here and not on the sheet: it ran off the screen.)
	legend_label.visible = not legends.is_empty()


func _item_name(stack) -> String:
	return "-" if stack == null else stack.label()


func _numeric(key: String, gear_value: int, base_value: int) -> void:
	var diff := gear_value - base_value
	_show(rows[key], str(gear_value), _bonus_text(diff), _colour_for(diff),
			"Base %d, %s from gear" % [base_value, "%+d" % diff] if diff != 0 else "Base %d" % base_value)


## What gear adds or takes away, in brackets after the total ("3 (+2)"): the number before it is already the total, the bracket only says how much
## of it is the gear's. Empty when the gear changes nothing.
func _bonus_text(diff: int) -> String:
	return "(%+d)" % diff if diff != 0 else ""


func _colour_for(diff: float) -> Color:
	if diff > 0.0:
		return BETTER
	if diff < 0.0:
		return WORSE
	return TEXT


func _show(row: Dictionary, value: String, delta: String, colour: Color, tip: String) -> void:
	row.value.text = value
	row.delta.text = delta
	row.value.add_theme_color_override("font_color", TEXT)   # The total stays plain: only the bracket takes the colour.
	row.delta.add_theme_color_override("font_color", colour)
	row.row.tooltip_text = tip
