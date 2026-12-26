extends Node3D
## A skull arch: a real hollow in a wall face, a ring of dressed stone round it, and a skull and a lit candle on its ledge. Everything is
## solid and shaded, so torches and the candle throw real shadows into it. wall_decor.add_alcove puts one in place of a wall face; it
## stands at the foot of the wall, turned so that +Z is out into the tile, x runs along the wall and y is height above the floor.
##
## `kind` is what touching the skull does (Dungeon.touch_skull), each with its own tell:
##   ""       nothing: it looks at you, its flame is steady
##   "door"   STRUCTURES "skull_door", see below
##   "jewel"  "skull_jewel": stones gleam in its eyes, and one comes out (`loot`)
##   "lamp"   "skull_lamp": no candle, its own eyes glow; the skull comes away as a light that never burns out (`loot`)
##   "bomb"   "skull_bomb": stones in its eyes too, but the skull is cracked, the stone round it black with soot and its candle hisses and
##            spits. Touched, it rattles for FUSE seconds and blows up; the stone is left on the floor. With its candle out (a curse zone)
##            there is nothing to light it.
## Whether it has given is a run flag, "skull.<x>.<y>.<side>", read every frame, so a save needs nothing more.
##
## A "door" ("secret") is a door: the skull looks aside, the flame leans in a draught, and there is grit on
## the floor below (wall_decor). Touch the skull (Dungeon.touch_skull) and the whole slab sinks into the floor.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Hollow := preload("res://scripts/wall_hollow.gd")
const TorchLight := preload("res://scripts/torch.gd")
const Settings := preload("res://scripts/settings.gd")

const SKULL := "res://art/sprites/arch_skull.png"
const CRACKED := "res://art/sprites/arch_skull_cracked.png"
const FLAME := "res://art/spells/light/flame_sheet.png"
const FLAME_FRAMES := 8
const FLAME_FPS := 12.0
const PIXEL := 2.0 / 256.0          # The wall's own pixel.
const FLAME_PIXEL := 0.006
const HALF := 0.36                  # Half the opening's width: also the arch's radius.
const SILL := 0.55                  # The ledge's height.
const SPRING := 1.05                # Where the arch begins to curve.
const DEPTH := 0.46
const SKULL_AT := Vector3(0.07, 0.0, -0.2)
const CANDLE_AT := Vector3(-0.23, 0.0, 0.04)   # At the lip, so it lights the skull's face and throws its shadow on the back.
const CANDLE_HEIGHT := 0.11
const SECRET_TURN := 0.55           # Radians a secret's skull looks aside...
const SECRET_LEAN := 0.38           # ...and its flame leans.
const TURN_SECONDS := 0.5
const EYES := [Vector3(-0.074, -0.01, 0.1), Vector3(0.07, -0.01, 0.1)]  # In the skull's own space.
const EYE_SIZE := 0.026
const STONES := {"thirsty": Color("7a2224"), "burning": Color("d99a36"), "chilling": Color("aaa9b4")}  # blood_500, torch_500, stone_100
const LAMP_EYES := Color("f5cf80")  # torch_300
const SOOT := Color(0.4, 0.38, 0.4)
const FUSE := 1.3                   # Seconds from the touch to the bang: time for one step back.
const HISS_EVERY := 5.0
const SINK_SECONDS := 2.6

static var _skull_mesh: ArrayMesh

var kind := ""
var secret: bool:
	get:
		return kind == "door"
var loot := ""                       # Item file.
var flag := ""
var eyes: Array[MeshInstance3D] = []
var fuse := -1.0                     # Seconds left once it is touched, or -1.
var lit := true
var _spent := false
var _hiss := 1.0
var _blown := Callable()
var skull: MeshInstance3D
var flame: Sprite3D
var light: OmniLight3D
var cell := Vector2i(-1, -1)         # The open tile in front.
var _rest := Vector3.ZERO
var time := randf() * 10.0


## `stone` and `grime` are the wall face's own materials (grime may be null); `block` is the ring's.
func setup(stone: Material, grime: Material, block: Material, what: String, seed_value: int) -> void:
	kind = what
	if kind == "bomb":
		block = block.duplicate()
		block.albedo_color = SOOT
	Hollow.build(self, Hollow.Shape.new(HALF, SILL, SPRING, DEPTH), stone, grime, block, seed_value)
	skull = MeshInstance3D.new()
	skull.mesh = skull_mesh()
	skull.position = SKULL_AT + Vector3(0, SILL + skull_height() / 2.0, 0)
	skull.rotation.y = SECRET_TURN if secret else -0.12
	_rest = skull.position
	add_child(skull)
	if kind == "bomb":
		var burnt: StandardMaterial3D = skull.mesh.surface_get_material(0).duplicate()
		burnt.albedo_texture = load(CRACKED)
		skull.material_override = burnt
	_candle()
	if kind == "lamp":  # No candle: the light is behind its own eyes.
		for node in _wax:
			node.visible = false
		flame.visible = false
		light.position = skull.position + Vector3(0, 0, 0.3)
		_eyes(LAMP_EYES, 1.6)


## What it gives, and the colour of it in its eyes. Call after setup.
func give(item: String) -> void:
	loot = item
	if kind in ["jewel", "bomb"]:
		_eyes(STONES.get(load(item).enchants, STONES.chilling), 0.35)


func _eyes(colour: Color, glow: float) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = glow  # Enough to catch the eye in the dark.
	m.roughness = 0.2
	var gem := SphereMesh.new()  # Eight sides: a cut stone.
	gem.radius = EYE_SIZE
	gem.height = EYE_SIZE * 2.0
	gem.radial_segments = 4
	gem.rings = 1
	gem.material = m
	for at in EYES:
		var eye := MeshInstance3D.new()
		eye.mesh = gem
		eye.position = at
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		skull.add_child(eye)
		eyes.append(eye)


var _wax: Array[MeshInstance3D] = []


func _candle() -> void:
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color("c9c0a4")  # Bone 300
	for part in [[0.03, CANDLE_HEIGHT], [0.055, 0.018]]:  # The stub and the wax it has run into.
		var node := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = part[0] * 0.85
		mesh.bottom_radius = part[0]
		mesh.height = part[1]
		mesh.radial_segments = 8
		mesh.material = wax
		node.mesh = mesh
		node.position = CANDLE_AT + Vector3(0, SILL + part[1] / 2.0, 0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # The flame is right above it.
		add_child(node)
		_wax.append(node)
	flame = Sprite3D.new()
	flame.texture = load(FLAME)
	flame.hframes = FLAME_FRAMES
	flame.pixel_size = FLAME_PIXEL
	flame.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	flame.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	flame.shaded = false
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.offset = Vector2(0, flame.texture.get_height() / 2.0)  # It leans from its foot.
	flame.position = CANDLE_AT + Vector3(0, SILL + CANDLE_HEIGHT - 0.01, 0)
	add_child(flame)
	light = OmniLight3D.new()
	light.set_script(TorchLight)
	light.shadow_kind = "torches"
	light.light_color = Color(1.0, 0.72, 0.42)
	light.position = flame.position + Vector3(0, 0.07, 0)
	add_child(light)


func set_lit(on: bool) -> void:
	lit = on
	_look()


## Everything that depends on whether it burns and whether it has given.
func _look() -> void:
	var burning := lit and not (_spent and kind in ["lamp", "bomb"])
	flame.visible = burning and kind != "lamp"
	light.visible = burning
	if kind in ["lamp", "bomb"]:
		skull.visible = not _spent
	for eye in eyes:
		eye.visible = not _spent and (kind != "lamp" or lit)


## Touched: it rattles, and `blown` is called when it goes off.
func light_fuse(blown: Callable) -> void:
	fuse = FUSE
	_blown = blown
	get_tree().call_group("audio", "play", "sizzle", 2.0, 1.4)


func _tick_fuse(delta: float) -> void:
	var before := int(fuse * 8.0)
	fuse -= delta
	skull.position = _rest + Vector3(randf_range(-0.012, 0.012), absf(sin(fuse * 30.0)) * 0.02, 0)
	skull.rotation.z = randf_range(-0.08, 0.08)
	if int(fuse * 8.0) != before:
		get_tree().call_group("audio", "play", "skull_drop", -8.0, 1.6)
	if fuse <= 0.0:
		fuse = -1.0
		skull.position = _rest
		skull.rotation.z = 0.0
		_blown.call()


func _process(delta: float) -> void:
	if flag != "" and DungeonMap.has_flag(flag) != _spent:
		_spent = not _spent
		_look()
	if fuse >= 0.0:
		_tick_fuse(delta)
	if kind == "bomb" and flame.visible:  # It spits: heard from close by, now and then.
		_hiss -= delta
		if _hiss <= 0.0 and DungeonMap.player_cell == cell:
			_hiss = HISS_EVERY
			get_tree().call_group("audio", "play", "sizzle", -10.0, 1.5)
		flame.scale = Vector3.ONE * (1.35 + (0.0 if Settings.reduce_flashing else 0.35 * sin(time * 31.0) * sin(time * 13.0)))
		time += delta  # Twice as quick.
	if not flame.visible:
		return
	time += delta
	flame.frame = int(time * FLAME_FPS) % FLAME_FRAMES
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var to := camera.global_position - flame.global_position
	var lean := 0.0
	if secret:  # A draught out of the stone. It gusts.
		lean = SECRET_LEAN if Settings.reduce_flashing else SECRET_LEAN * (1.0 + 0.35 * sin(time * 5.0) * sin(time * 1.7))
	flame.global_rotation = Vector3(0, atan2(to.x, to.z), -lean)


## The secret door opens: the skull turns, then the slab grinds down into the floor. `finish` is called when the way is clear.
func open(finish: Callable) -> void:
	var tween := create_tween()
	tween.tween_property(skull, "rotation:y", -SECRET_TURN, TURN_SECONDS).set_trans(Tween.TRANS_BACK)
	tween.tween_callback(func():
		get_tree().call_group("audio", "play", "rumble")
		get_tree().call_group("audio", "play", "ambush_scrape", -4.0, 0.8)
		get_tree().call_group("combat_feel", "shake_by", 0.03, SINK_SECONDS))
	tween.tween_property(self, "position:y", position.y - DungeonMap.WALL_HEIGHT - 0.05, SINK_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(finish)


# --- The skull ---------------------------------------------------------------

static func skull_height() -> float:
	return load(SKULL).get_height() * PIXEL


## The skull's picture rounded into a solid, facing +Z and centred on its middle: each pixel stands off by how far it is from the edge, the
## eyes and nose are sunk, and the back is a plainer dome. Made once.
static func skull_mesh() -> ArrayMesh:
	if _skull_mesh != null:
		return _skull_mesh
	var image: Image = load(SKULL).get_image()
	var w := image.get_width()
	var h := image.get_height()
	var solid := func(x: int, y: int) -> bool: return x >= 0 and y >= 0 and x < w and y < h and image.get_pixel(x, y).a > 0.5
	var far := PackedFloat32Array()  # Pixels to the edge (a two-pass chamfer).
	far.resize(w * h)
	for y in h:
		for x in w:
			far[y * w + x] = 0.0
			if solid.call(x, y):
				far[y * w + x] = 1.0 + minf(minf(far[y * w + x - 1], far[(y - 1) * w + x]), minf(far[(y - 1) * w + x - 1], far[(y - 1) * w + x + 1]) + 0.4) if x > 0 and y > 0 and x < w - 1 else 1.0
	for y in range(h - 2, -1, -1):
		for x in range(w - 2, 0, -1):
			if far[y * w + x] > 0.0:
				far[y * w + x] = minf(far[y * w + x], 1.0 + minf(minf(far[y * w + x + 1], far[(y + 1) * w + x]), minf(far[(y + 1) * w + x - 1], far[(y + 1) * w + x + 1]) + 0.4))
	var dome := PackedFloat32Array()
	var face := PackedFloat32Array()
	dome.resize(w * h)
	face.resize(w * h)
	const R := 20.0
	for i in w * h:
		var d := R - minf(far[i], R)
		dome[i] = sqrt(R * R - d * d)
		var dark: bool = image.get_pixel(i % w, i / w).get_luminance() < 0.08
		face[i] = dome[i] - (minf(7.0, dome[i] * 0.6) if dark and far[i] > 2.0 else 0.0)
	var corner := func(map: PackedFloat32Array, x: int, y: int) -> float:  # The mean of the four pixels round a corner; 0 on the edge.
		var sum := 0.0
		for c in [[x - 1, y - 1], [x, y - 1], [x - 1, y], [x, y]]:
			if not solid.call(c[0], c[1]):
				return 0.0
			sum += map[c[1] * w + c[0]]
		return sum / 4.0
	var st := Hollow.begin()
	for y in h:
		for x in w:
			if not solid.call(x, y):
				continue
			for half in [[face, 1.0], [dome, -0.8]]:
				var p := []
				var uv := []
				for c in [[x, y + 1], [x + 1, y + 1], [x + 1, y], [x, y]]:
					p.append(Vector3(c[0] - w / 2.0, h / 2.0 - c[1], corner.call(half[0], c[0], c[1]) * half[1]) * PIXEL)
					uv.append(Vector2((x + 0.5) / w, (y + 0.5) / h))  # One flat pixel each.
				for order in ([[0, 2, 1], [0, 3, 2]] if half[1] > 0.0 else [[0, 1, 2], [0, 2, 3]]):
					for i in order:
						st.set_smooth_group(0)
						st.set_uv(uv[i])
						st.add_vertex(p[i])
	st.generate_normals()
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(SKULL)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.roughness = 1.0
	st.set_material(material)
	_skull_mesh = st.commit()
	return _skull_mesh
