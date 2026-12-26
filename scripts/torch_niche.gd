extends Node3D
## A wall torch in its niche: a tall, narrow hollow in the wall's own stone (scripts/wall_hollow.gd, as the skull arch's), an iron
## bracket on its back and a wooden torch leaning out of it, all solid, with an animated flame (the PixelLab one a torch in the hand has)
## and a light that sits in that flame. dungeon_builder.gd makes one per sconce and calls `show_state` whenever the sconce changes;
## the rules are docs/combat_design.md "Light and darkness".

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Hollow := preload("res://scripts/wall_hollow.gd")
const TorchLight := preload("res://scripts/torch.gd")

const HALF := 0.21                  # Half the opening's width.
const SILL := 0.74
const SPRING := 1.4                 # Where the sides end and the arch begins.
const DEPTH := 0.34
const FOOT := Vector3(0, 0.86, -0.24)   # The torch's lower end, deep in the hollow...
const HEAD := Vector3(0, 1.26, -0.05)   # ...and its burning one, leaning out.
const GRIP := 0.45                  # How far up the torch the bracket's ring holds it (0 to 1).
const LIGHT_OUT := 0.2              # The light stands this far in front of the flame, so that it reaches along the wall too.
const FLAME := "res://art/spells/light/flame_sheet.png"
const FLAME_FRAMES := 8
const FLAME_FPS := 12.0
const FLAME_PIXEL := 0.0155
const SHOWS := 1.5                  # Brighter than the paint: dark wood and iron must still read with no flame (docs/art_style.md).
const ENERGY := 1.14                # Set in the wall it lights the room a little less than it did hung on it: this makes up for it.
const WOOD := [Color("4f3a28"), Color("4f3a28"), Color("74553a"), Color("74553a")]   # wood_500, leather_400
const IRON := [Color("504f5e"), Color("504f5e"), Color("7b7a88"), Color("4e2a1a")]   # stone_500, stone_300, rust_700
const CHAR := [Color("0c0b10"), Color("1c1b24"), Color("33261c"), Color("1c1b24")]   # Burnt rag.

static var _materials := {}

var torch: Node3D            # The wood and its burnt head.
var flame: Sprite3D
var light: OmniLight3D
var time := randf() * 10.0


func setup(stone: Material, grime: Material, block: Material, seed_value: int) -> void:
	Hollow.build(self, Hollow.Shape.new(HALF, SILL, SPRING, DEPTH, 0.11), stone, grime, block, seed_value)
	var along := (HEAD - FOOT).normalized()
	var hold := FOOT.lerp(HEAD, GRIP)
	# The bracket: a plate on the back wall, an arm and the ring round the torch.
	_box(Vector3(0.14, 0.24, 0.025), Vector3(0, hold.y - 0.03, -DEPTH + 0.01), "iron", IRON)
	var arm := hold.z + DEPTH
	_box(Vector3(0.045, 0.045, arm), Vector3(0, hold.y, -DEPTH + arm / 2.0), "iron", IRON)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.044
	ring.outer_radius = 0.074
	ring.rings = 10
	ring.ring_segments = 5
	_mesh(self, ring, hold, "iron", IRON).basis = Basis(Quaternion(Vector3.UP, along))
	torch = Node3D.new()
	torch.basis = Basis(Quaternion(Vector3.UP, along))
	torch.position = FOOT
	add_child(torch)
	var length := FOOT.distance_to(HEAD)
	_rod(0.045, 0.031, length - 0.06, (length - 0.06) / 2.0, "wood", WOOD)
	_rod(0.066, 0.056, 0.12, length - 0.055, "char", CHAR)
	flame = Sprite3D.new()
	flame.texture = load(FLAME)
	flame.hframes = FLAME_FRAMES
	flame.pixel_size = FLAME_PIXEL
	flame.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	flame.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	flame.shaded = false
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.offset = Vector2(0, flame.texture.get_height() / 2.0)
	flame.position = HEAD - Vector3(0, 0.05, 0)
	add_child(flame)


## `state` is DungeonMap.SCONCE_*. `make_light` builds the light of a lit one.
func show_state(state: int, make_light: Callable) -> void:
	torch.visible = state != DungeonMap.SCONCE_EMPTY
	flame.visible = state == DungeonMap.SCONCE_LIT
	if light != null:
		light.queue_free()
		light = null
	if state == DungeonMap.SCONCE_LIT:
		light = make_light.call()
		light.base_energy *= ENERGY
		light.position = HEAD + Vector3(0, 0.14, LIGHT_OUT)
		add_child(light)


func _process(delta: float) -> void:
	if not flame.visible:
		return
	time += delta
	flame.frame = int(time * FLAME_FPS) % FLAME_FRAMES
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var to := camera.global_position - flame.global_position
		flame.global_rotation = Vector3(0, atan2(to.x, to.z), 0)


func _rod(top: float, bottom: float, height: float, at: float, key: String, ramp: Array) -> void:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 7
	m.rings = 1
	_mesh(torch, m, Vector3(0, at, 0), key, ramp)


func _box(size: Vector3, at: Vector3, key: String, ramp: Array) -> void:
	var m := BoxMesh.new()
	m.size = size
	_mesh(self, m, at, key, ramp)


func _mesh(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, key: String, ramp: Array) -> MeshInstance3D:
	mesh.material = _material(key, ramp)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	parent.add_child(node)
	return node


## A few palette colours in streaks along the piece, a pixel being about as big as the stone's. Made once a kind.
static func _material(key: String, ramp: Array) -> StandardMaterial3D:
	if not _materials.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		var img := Image.create(16, 32, false, Image.FORMAT_RGB8)
		for x in 16:
			var c: Color = ramp[rng.randi() % ramp.size()]
			for y in 32:
				if rng.randf() < 0.2:
					c = ramp[rng.randi() % ramp.size()]
				img.set_pixel(x, y, c)
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.albedo_color = Color(SHOWS, SHOWS, SHOWS)
		m.roughness = 0.9
		_materials[key] = m
	return _materials[key]
