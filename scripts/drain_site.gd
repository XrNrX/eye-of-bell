extends Node3D
## A floor drain, and (if the level says so) a tentacle that pokes up through it: STAGE 1 of the drain tentacles, ambient and harmless.
## A level places one with a STRUCTURES entry {"cell", "kind": "tentacle_drain", "tentacle": true|false} (wall_decor.add_structures calls build).
## The drain is a rusted grate in a stone rim set into the floor, with a faint green curse glow and a slow drip. It never blocks
## movement. The tentacle appears only while the party is 2 to 4 tiles away AND facing it (a cone ahead, with a clear line), after a random
## delay; it emerges, idles for a few seconds (looping, tip tasting the air) and retracts, and retracts at once if the party steps onto a
## tile beside it or a fight breaks out. It rests 8 to 14 s before it will show itself again. It never attacks in Stage 1.
##
## ART IS PLACEHOLDER (tools/art/gen_drain.py, art/drain/, flagged in docs/asset_log.md): replace the PNGs, keep the names and frame counts in
## art/drain/info.json. LATER STAGES reuse this node: state / tentacle / cell are public, `reach_cell()` is the tile a lash would land on
## (Stage 2: lash at a hero on or beside the drain, or grab an ankle, and be hit back), several drains starting at once is a level
## data matter (Stage 3), and Stage 4's Drain Horror is a monster that rises from a bigger drain of the same kind.

const DungeonMap := preload("res://scripts/dungeon_map.gd")

const DIR := "res://art/drain/"
const PIXEL := 0.02            # World units per art pixel (the tentacle is about 0.9 m tall at full height).
const FLOOR_SIZE := 0.84       # The grate's world width.
const MIN_RANGE := 2           # The party must be this far away or more (tiles, the larger of the two distances)...
const MAX_RANGE := 4           # ...and no further.
const WAIT_MIN := 0.6          # A random delay before it emerges so it does not feel scripted.
const WAIT_MAX := 2.6
const IDLE_MIN := 3.0
const IDLE_MAX := 6.0
const REST_MIN := 8.0
const REST_MAX := 14.0
const DRIP_MIN := 5.0
const DRIP_MAX := 9.0
const GLOW_COLOUR := Color(0.40, 0.78, 0.50)

enum State { HIDDEN, WAIT, EMERGE, IDLE, RETRACT, REST }

var cell := Vector2i.ZERO
var tentacle := false
var state: int = State.HIDDEN
var rng := RandomNumberGenerator.new()  # Looks only: never the combat dice.
var timer := 0.0
var clock := 0.0
var emerges := 0       # How many times it has come up (tests).
var _info := {}
var _sprite: Sprite3D
var _splash: Sprite3D
var _splash_left := 0.0
var _light: OmniLight3D
var _drip_wait := 4.0
var _drip_left := 0.0
var _frame_clock := 0.0
var _disturbed := false


## Called by wall_decor.add_structures for a {"kind": "tentacle_drain"} entry.
static func build(builder: Node3D, at: Vector2i, entry: Dictionary) -> Node3D:
	var node: Node3D = (load("res://scripts/drain_site.gd") as GDScript).new()
	node.cell = at
	node.tentacle = bool(entry.get("tentacle", false))
	node.name = "Drain_%d_%d" % [at.x, at.y]
	builder.add_child(node)
	return node


func _ready() -> void:
	add_to_group("drains")
	rng.randomize()
	_info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "info.json"))
	position = DungeonMap.cell_to_world(cell)
	_make_floor()
	_make_light()
	if tentacle:
		_make_tentacle()
	_drip_wait = rng.randf_range(DRIP_MIN, DRIP_MAX)
	var events := get_node_or_null("/root/GameEvents")
	if events != null:
		events.fight_started.connect(_on_fight_started)


func _make_floor() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(FLOOR_SIZE, FLOOR_SIZE)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(DIR + "drain.png")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.roughness = 0.9
	quad.material = mat
	var m := MeshInstance3D.new()
	m.mesh = quad
	m.rotation_degrees = Vector3(-90, 0, 0)
	m.position = Vector3(0, 0.012, 0)  # Just over the floor so it does not fight it.
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


func _make_light() -> void:
	# A faint curse glow from below. Not in "sprite_lights", so it never counts as light for the dark rule.
	_light = OmniLight3D.new()
	_light.light_color = GLOW_COLOUR
	_light.light_energy = 0.8
	_light.omni_range = 3.2
	_light.position = Vector3(0, 0.12, 0)
	_light.shadow_enabled = false
	add_child(_light)


func _make_tentacle() -> void:
	_sprite = Sprite3D.new()
	_sprite.texture = load(DIR + "tentacle_sheet.png")
	_sprite.hframes = int(_info.emerge) + int(_info.idle) + int(_info.retract)
	_sprite.pixel_size = PIXEL
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.shaded = true  # The grate's glow and the torches light it.
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.position = Vector3(0, float(_info.frame_h) * PIXEL / 2.0 - 0.01, 0)  # Its foot at the grate.
	_sprite.visible = false
	add_child(_sprite)
	_splash = Sprite3D.new()
	_splash.texture = load(DIR + "splash_sheet.png")
	_splash.hframes = int(_info.splash_frames)
	_splash.pixel_size = PIXEL
	_splash.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_splash.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_splash.shaded = false
	_splash.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash.position = Vector3(0, float(_info.splash_h) * PIXEL / 2.0 + 0.02, 0.02)
	_splash.visible = false
	add_child(_splash)


## The tile a lash would land on (Stage 2 uses it): the drain's own tile.
func reach_cell() -> Vector2i:
	return cell


## Is the party where the tentacle wants it: 2 to 4 tiles away, facing the drain (inside a quarter-turn cone ahead), a clear line?
func watching(from: Vector2i, facing: int) -> bool:
	var d := cell - from
	var dist := maxi(absi(d.x), absi(d.y))
	if dist < MIN_RANGE or dist > MAX_RANGE:
		return false
	var fwd := Vector2i([0, -1, 0, 1][facing], [-1, 0, 1, 0][facing])
	var ahead := d.x * fwd.x + d.y * fwd.y
	var side := absi(d.x * fwd.y - d.y * fwd.x)
	if ahead < 1 or side > ahead:
		return false
	return DungeonMap.has_line_of_sight(from, cell)


## Close enough to scare it back down: on the drain or on a tile beside it.
func too_close(from: Vector2i) -> bool:
	return maxi(absi(cell.x - from.x), absi(cell.y - from.y)) <= 1


func _party_facing() -> int:
	var p := get_tree().get_first_node_in_group("player")
	return int(p.facing) if p != null else 0


func _process(delta: float) -> void:
	clock += delta
	_light.light_energy = 0.72 + 0.12 * sin(clock * 1.3 + cell.x)
	_tick_drip(delta)
	if _splash != null and _splash_left > 0.0:
		_splash_left -= delta
		var k: int = clampi(int((1.0 - _splash_left / _splash_total) * float(_info.splash_frames)), 0, int(_info.splash_frames) - 1)
		_splash.frame = k
		_splash.visible = _splash_left > 0.0
	if tentacle:
		step(delta, DungeonMap.player_cell, _party_facing())


var _splash_total := 0.4


func _tick_drip(delta: float) -> void:
	_drip_wait -= delta
	if _drip_wait <= 0.0:
		_drip_wait = rng.randf_range(DRIP_MIN, DRIP_MAX)
		if maxi(absi(cell.x - DungeonMap.player_cell.x), absi(cell.y - DungeonMap.player_cell.y)) <= 6:
			get_tree().call_group("audio", "play", "drain_drip")


## The state machine, one step (public so a test can drive it with a made-up party position and no real time).
func step(delta: float, from: Vector2i, facing: int) -> void:
	var near := too_close(from)
	match state:
		State.HIDDEN:
			if watching(from, facing) and not near:
				state = State.WAIT
				timer = rng.randf_range(WAIT_MIN, WAIT_MAX)
		State.WAIT:
			if near or not watching(from, facing):
				state = State.HIDDEN
			else:
				timer -= delta
				if timer <= 0.0:
					_begin_emerge()
		State.EMERGE:
			if near or _disturbed:
				_begin_retract()
			else:
				_play(delta, 0, int(_info.emerge), float(_info.emerge_fps), false)
				if _frame_clock >= int(_info.emerge):
					state = State.IDLE
					get_tree().call_group("audio", "play", "drain_slither")
					timer = rng.randf_range(IDLE_MIN, IDLE_MAX)
					_frame_clock = 0.0
		State.IDLE:
			timer -= delta
			if near or _disturbed or timer <= 0.0:
				_begin_retract()
			else:
				_play(delta, int(_info.emerge), int(_info.idle), float(_info.idle_fps), true)
		State.RETRACT:
			_play(delta, int(_info.emerge) + int(_info.idle), int(_info.retract), float(_info.retract_fps), false)
			if _frame_clock >= int(_info.retract):
				state = State.REST
				timer = rng.randf_range(REST_MIN, REST_MAX)
				_sprite.visible = false
				_disturbed = false
		State.REST:
			timer -= delta
			if timer <= 0.0:
				state = State.HIDDEN


func _play(delta: float, first: int, count: int, fps: float, looping: bool) -> void:
	_frame_clock += delta * fps
	var k := int(_frame_clock)
	if looping:
		k %= count
	_sprite.frame = first + clampi(k, 0, count - 1)
	_sprite.visible = true


func _begin_emerge() -> void:
	state = State.EMERGE
	_frame_clock = 0.0
	_disturbed = false
	emerges += 1
	_sprite.frame = 0
	_sprite.visible = true
	_do_splash()
	get_tree().call_group("audio", "play", "drain_gurgle")
	get_tree().call_group("banter", "event", "drain_tentacle", {})


func _begin_retract() -> void:
	state = State.RETRACT
	_frame_clock = 0.0
	_do_splash()
	get_tree().call_group("audio", "play", "drain_slurp")


func _do_splash() -> void:
	_splash_total = float(_info.splash_frames) / float(_info.splash_fps)
	_splash_left = _splash_total


func _on_fight_started() -> void:
	if state == State.EMERGE or state == State.IDLE:
		_disturbed = true
