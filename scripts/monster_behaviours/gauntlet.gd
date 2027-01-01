extends "res://scripts/monster_behaviours/hand.gd"
## The Iron Gauntlet: a giant hand (hand.gd: the grab, the squeeze, the letting go) that lives in a tunnel. It adds:
##   - It waits in the dark, unseen, until the party stands in a clear straight line from its tunnel within `burrow_range` tiles (or it is
##     hurt); then it reaches out (`form_frames`). Left alone for WITHDRAW_AFTER seconds it pulls back in.
##   - Out of reach, it beckons (`shout_frames`) as it comes out and every `shout_interval` after.
##   - Made to open its fist it smashes the floor next (`lash_frames`, landing on LASH_HIT): everybody in the front row, each with a
##     roll of their own, for `lash_share` of its damage. Then it grabs again.
## Its tunnel is the level's own (a STRUCTURES "tunnel" on the face it comes out of); where there is none it brings its own picture.
## Nothing of this is saved: a loaded one is back in the dark and reaches out again.

const GLOW := "res://art/monsters/gauntlet/gauntlet_glow.png"
const GLOW_FAR := "res://art/monsters/gauntlet/gauntlet_glow_far.png"
const TUNNEL := "res://art/tiles/tunnel_arch.png"
const LOW := -0.05            # The frame's lower edge: the hand then fills the view from the next tile.
const HEAP_DROP := 0.22       # Its empty plates lie this far above the floor: they sink to it, seen from further off...
const HEAP_RISE := 0.2        # ...and from the next tile come up into the view instead.
const FAR_GLOW := 2.6         # Seen from further off its own light shows it up this much more.
const LASH_HIT := 9
const LASH_FPS := 12.0
const WITHDRAW_AFTER := 4.0
const LIGHT := Color(0.55, 0.9, 0.5)
const LIGHT_LURKING := 0.25   # The faint green at the back of its tunnel is all that gives it away.
const LIGHT_OUT := 0.6

var lurking := true
var rising := 0.0         # Seconds until it is all the way out (or, `leaving`, all the way in).
var leaving := false
var slam_next := false
var slamming := -1.0      # Seconds since it reared up (below 0: it is not slamming).
var _landed := false
var _beckon := 0.0
var _alone := 0.0
var _glow: Sprite3D
var _light: OmniLight3D


func entered() -> void:
	_face()
	mon.sprite.visible = false
	var toward := Vector3(out.x, 0.0, out.y)
	if ResourceLoader.exists(GLOW):
		_glow = Sprite3D.new()  # Its greens again, unlit by anything, so they shine in the dark. A hair nearer, or the two would fight.
		_glow.texture = load(GLOW)
		for what in ["hframes", "vframes", "pixel_size", "texture_filter", "billboard", "alpha_cut", "cast_shadow"]:
			_glow.set(what, mon.sprite.get(what))
		_glow.position = toward * 0.03
		mon.sprite.add_child(_glow)
		mon.sprite.frame_changed.connect(func(): _glow.frame = mon.sprite.frame)
	_light = OmniLight3D.new()
	_light.light_color = LIGHT
	_light.light_energy = LIGHT_LURKING
	_light.omni_range = 3.5
	_light.position = toward * 0.25 + Vector3(0.0, 0.9, 0.0)
	mon.add_child(_light)
	if Map.is_wall(cell) and not _has_tunnel():
		var hole := Sprite3D.new()
		hole.texture = load(TUNNEL)
		hole.pixel_size = Map.TILE_SIZE / hole.texture.get_width()
		hole.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		hole.shaded = true
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hole.rotation.y = atan2(out.x, out.y)
		hole.position = -toward * (REACH - 1.03) + Vector3(0.0, Map.WALL_HEIGHT / 2.0 - LOW, 0.0)
		mon.add_child(hole)


func _has_tunnel() -> bool:
	return Map.STRUCTURES.any(func(s): return s.get("kind", "") == "tunnel" and s.cell == cell + out)


func stand_at() -> Vector3:
	return super() + Vector3(0.0, LOW - FOOT, 0.0)


## Is the party straight out from the tunnel, near enough, with nothing between?
func _party_near() -> bool:
	var d: Vector2i = Map.player_cell - floor_cell()
	var steps := d.x * out.x + d.y * out.y
	return d == out * steps and steps >= 0 and steps < def.burrow_range and Map.has_line_of_sight(floor_cell(), Map.player_cell)


func unseen() -> bool:
	return lurking


func holds(turning: bool) -> String:
	return "" if lurking else super(turning)


func tick(delta: float) -> void:
	_shine(delta)
	if rising > 0.0:
		rising -= delta
		if rising <= 0.0 and leaving:
			leaving = false
			lurking = true
			mon.sprite.visible = false
		elif rising <= 0.0 and not can_strike():
			_beckon = 0.0
		return
	var near := _party_near()
	if lurking:
		if near or mon.hp < mon.max_hp() and _alone <= 0.0:
			_reach_out()
		elif near == false:
			_alone = maxf(_alone - delta, 0.0)
		return
	if slamming >= 0.0:
		_slam(delta)
		return
	if prey == null and closing < 0.0 and not can_strike():
		if not near:
			_alone += delta
			if _alone >= WITHDRAW_AFTER:
				_withdraw()
			return
		_alone = 0.0
		_call(delta)
	if slam_next and prey == null and can_strike() and not _camping() and mon.attack_cooldown <= delta:
		_rear_up()
		return
	super(delta)


func _camping() -> bool:
	var party := mon.get_tree().get_first_node_in_group("party")
	return party == null or party.camping


func _reach_out() -> void:
	lurking = false
	_alone = 0.0
	mon.rise_from_puddle()
	mon._animate(0.0)
	mon.sprite.visible = true
	rising = def.form_frames.size() / maxf(1.0, def.form_fps)
	mon.get_tree().call_group("audio", "play", def.burrow_sound)
	mon.get_tree().call_group("audio", "play", "portcullis")
	mon.get_tree().call_group("combat_feel", "shake_by", 0.09, 0.5)
	mon.get_tree().call_group("fight_tracker", "noticed", mon)


func _withdraw() -> void:
	leaving = true
	slam_next = false
	var back: PackedInt32Array = def.form_frames.duplicate()
	back.reverse()
	mon._play(back, def.form_fps)
	rising = back.size() / maxf(1.0, def.form_fps) - 0.02  # (Hidden before the open hand could show again.)
	_alone = 2.0  # A hurt one does not come straight out again.


func _call(delta: float) -> void:
	_beckon -= delta
	if _beckon <= 0.0 and mon._one_shot.is_empty() and not _camping():
		_beckon = def.shout_interval
		mon._play(def.shout_frames, def.shout_fps)
		mon.get_tree().call_group("fight_tracker", "noticed", mon)


func _open(why: String) -> void:
	super(why)
	slam_next = true


func _rear_up() -> void:
	slam_next = false
	slamming = 0.0
	_landed = false
	mon._play(def.lash_frames, LASH_FPS)


func _slam(delta: float) -> void:
	slamming += delta
	if mon._one_shot != def.lash_frames and slamming < def.lash_frames.size() / LASH_FPS:  # Hurt on the way up: it comes down all the same.
		mon._play(def.lash_frames, LASH_FPS)
		mon._one_shot_time = slamming
	if not _landed and slamming >= LASH_HIT / LASH_FPS:
		_landed = true
		mon.blows_struck += 1
		mon.get_tree().call_group("audio", "play", "rumble")
		mon.get_tree().call_group("combat_feel", "shake_by", 0.14, 0.45)
		if can_strike():  # Stepped back in time: it hits the floor.
			mon.get_tree().call_group("party", "take_sweep_from", mon, def.lash_share)
	if slamming >= def.lash_frames.size() / LASH_FPS:
		slamming = -1.0
		mon.attack_cooldown = def.grab_interval


## The green light swells as it comes out, and with every squeeze.
func _shine(delta: float) -> void:
	if _light == null:
		return
	var want := LIGHT_LURKING if lurking or leaving else LIGHT_OUT
	if prey != null:
		want += 1.2 * clampf(1.0 - mon.attack_cooldown / maxf(def.attack_interval, 0.01), 0.0, 1.0)
	mon._status_tint = def.tint * (1.0 if can_strike() else FAR_GLOW)
	if _glow != null:
		_glow.texture = load(GLOW if can_strike() else GLOW_FAR)
	_light.light_energy = move_toward(_light.light_energy, want, delta * 4.0)


## The light bursts out of it, and the empty plates crash down.
func died() -> void:
	super()
	mon.sprite.visible = true
	var tween := mon.create_tween()
	tween.tween_interval(7.0 / def.death_fps)
	tween.tween_property(_light, "light_energy", 3.5, 2.0 / def.death_fps)
	tween.tween_property(_light, "light_energy", 0.0, 3.0 / def.death_fps)
	var heap := HEAP_RISE if Map.player_cell == floor_cell() else -HEAP_DROP
	tween.tween_property(mon.sprite, "position:y", mon.sprite.position.y + heap, 4.0 / def.death_fps)
