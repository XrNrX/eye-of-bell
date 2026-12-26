extends "res://scripts/monster_behaviour.gd"
## The giant hand (7d.3; rules in docs/combat_design.md "Ambushes"): it lives in a wall tile and never moves. While the party stands on the
## tile in front of its wall it closes on one living front-row hero, who cannot act (Party.seize) and is squeezed for its damage as it
## closes and every `attack_interval` after. Hurt by `grab_break_damage` since the grab it lets go, and grabs again `grab_interval` later,
## another hero if there is one. A hero with half their HP or more when it closed cannot be squeezed below 1.
##
## Its one clock is the body's `attack_cooldown` (saved): the time to the next grab, or to the next squeeze. Whom it holds is not saved: a
## loaded hand opens its fist and grabs again. Its frames: idle (the open hand), `grab_frames` (it closes; the hero is caught on
## `grab_hit_frame`), `attack_frames` (the shut fist, looped while it holds), `form_frames` (it reaches out of the wall).

const CombatRules := preload("res://scripts/combat_rules.gd")

const HOLE := "res://art/monsters/giant_hand/hole.png"
const REACH := 1.12          # World units from the middle of its wall tile to the hand: just clear of the wall's face.
const FOOT := 0.3            # Its picture's lower edge above the floor: the palm is level with the eyes.
const HOLE_SIZE := 0.95
const HOLE_AT := Vector2(-0.3, 0.72)   # Across (to the left as you face it) and up, on the wall behind the wrist.
const NOTICE_EVERY := 0.5

var out := Vector2i.ZERO     # The way it faces, out of its wall.
var prey: RefCounted         # The Party.Member in its fist, or null.
var last_prey: RefCounted    # ...and the one before: it takes another if it can.
var can_kill := false        # They had less than half their HP when it closed.
var grip_damage := 0         # What it has taken since it closed.
var closing := -1.0          # Seconds until the closing hand has them (below 0: it is not closing).
var _notice := 0.0


func entered() -> void:
	_face()
	if not Map.is_wall(cell) or not ResourceLoader.exists(HOLE):
		return
	var hole := Sprite3D.new()  # The broken stone it came through, flat on the wall. It goes when the hand has gone.
	hole.texture = load(HOLE)
	hole.pixel_size = HOLE_SIZE / hole.texture.get_width()
	hole.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	hole.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hole.rotation.y = atan2(out.x, out.y)
	var across := Vector3(out.y, 0.0, -out.x) * HOLE_AT.x
	hole.position = across + Vector3(-out.x, 0.0, -out.y) * (REACH - 1.02) + Vector3(0.0, HOLE_AT.y - FOOT, 0.0)
	mon.add_child(hole)


## Out of the wall towards the party if it is beside it, else towards the first open tile.
func _face() -> void:
	var open: Array = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)].filter(func(d): return not Map.is_wall(cell + d))
	var beside: Array = open.filter(func(d): return cell + d == Map.player_cell)
	out = beside[0] if not beside.is_empty() else (open[0] if not open.is_empty() else Vector2i(0, 1))


func stand_at() -> Vector3:
	_face()
	return Map.cell_to_world(cell) + Vector3(out.x, 0.0, out.y) * REACH + Vector3(0.0, FOOT, 0.0)


func floor_cell() -> Vector2i:
	return cell + out


func moves() -> bool:
	return false


func can_strike() -> bool:
	return Map.player_cell == floor_cell()


func holds(_turning: bool) -> String:
	return "You are held fast!" if prey != null or (_locks() and can_strike()) else ""


## Is it an ambush's, with "lock": "grab"? Then the party in front of it is held for as long as it lives, even between two grabs.
func _locks() -> bool:
	var field := mon.get_tree().get_first_node_in_group("ambushes")
	return field != null and mon.ambush != "" and field.entry(mon.ambush).get("lock", "") == "grab"


func tick(delta: float) -> void:
	if can_strike():
		_notice -= delta
		if _notice <= 0.0:
			_notice = NOTICE_EVERY
			mon.get_tree().call_group("fight_tracker", "noticed", mon)
	var party := mon.get_tree().get_first_node_in_group("party")
	if party == null:
		return
	if prey != null:
		if not prey.is_alive() or prey.seized_by != mon or not can_strike():  # Dead in its fist, torn free, or carried off (a load, a debug key).
			_open("gone")
			return
		if mon._one_shot != def.attack_frames:
			mon._play(def.attack_frames, def.attack_fps)
		mon.attack_cooldown -= delta
		if mon.attack_cooldown <= 0.0:
			_squeeze(party, false)
		return
	if not can_strike() or party.camping:
		closing = -1.0
		mon.attack_cooldown = maxf(mon.attack_cooldown, def.attack_interval * def.wind_up)
		return
	if closing >= 0.0:
		closing -= delta
		if closing <= 0.0:
			_close(party)
		return
	mon.attack_cooldown -= delta
	if mon.attack_cooldown <= 0.0 and _choose(party) != null:
		closing = float(def.grab_hit_frame) / maxf(def.grab_fps, 0.01)
		mon._play(def.grab_frames, def.grab_fps)
		mon.get_tree().call_group("party", "_cue", def.grab_sound)


## Whom it can take: the living of the front row (a hero before a minion, and not the last one again if there is another), or anybody
## left standing if the front row has fallen.
func _choose(party: Node) -> RefCounted:
	var living: Array = party.bodies().filter(func(m): return m.is_alive())
	for wanted in [func(m): return m.slot < 2, func(m): return not m.is_minion(), func(m): return m != last_prey]:
		var fewer: Array = living.filter(wanted)
		if not fewer.is_empty():
			living = fewer
	return living[CombatRules.rng().randi_range(0, living.size() - 1)] if not living.is_empty() else null


func _close(party: Node) -> void:
	closing = -1.0
	prey = _choose(party)
	if prey == null:
		return
	last_prey = prey
	grip_damage = 0
	can_kill = prey.hp * 2 < party.stats(prey).max_hp
	mon.gripping = true
	party.seize(mon, prey)
	_squeeze(party, true)


func _squeeze(party: Node, first: bool) -> void:
	mon.attack_cooldown = def.attack_interval
	mon.blows_struck += 1
	var numbers: Object = mon.scaled()
	party.squeeze(mon, prey, CombatRules.roll_damage(numbers.damage_min, numbers.damage_max), can_kill, first)


func _open(why: String) -> void:
	var who := prey
	prey = null
	mon.gripping = false
	mon.attack_cooldown = def.grab_interval
	if not mon.dying:
		var opening: PackedInt32Array = def.grab_frames.duplicate()
		opening.reverse()
		mon._play(opening, def.grab_fps)
	mon.get_tree().call_group("party", "let_go", mon, who, why)


func struck(damage: int) -> void:
	if prey == null:
		return
	grip_damage += damage
	if grip_damage >= def.grab_break_damage:
		_open("broken")


func died() -> void:
	if prey != null:
		_open("dead")


func left() -> void:
	if prey != null and prey.seized_by == mon:
		prey.seized_by = null
	prey = null
