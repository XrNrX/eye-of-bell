extends MeshInstance3D
## VOX PROTO: a monster drawn as cubes instead of its flat picture. Each frame of its PixelLab sheet is turned into a chunky
## voxel model once (every few pixels become one cube; cubes deeper inside the outline are thicker, so it looks rounded, not
## cut from card) and the monster's own animation picks the frame, as it picks the sprite's. The sprite stays (hidden) and
## keeps doing everything it did: this node copies its frame, scale and tint every frame, and turns to face the camera.
## Which monsters get it: VoxelBuilder.VOXEL_MONSTERS.

const VoxelBuilder := preload("res://scripts/voxel_builder.gd")

const BLOCK := 4          # Picture pixels per cube (a 128 px frame is 32 cubes tall).
const MAX_DEPTH := 4      # Cubes thick at the middle of the body.

static var _cache := {}   # sheet path -> Array of ArrayMesh, one per frame

var sprite: Sprite3D
var def: Resource
var frames: Array = []
var mat: StandardMaterial3D


func setup(a_sprite: Sprite3D, a_def: Resource) -> void:
	sprite = a_sprite
	def = a_def
	frames = frames_for(def)
	mat = VoxelBuilder.material()
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.visible = false


func _process(_delta: float) -> void:
	if sprite == null or not is_instance_valid(sprite):
		return
	var f: int = clampi(sprite.frame, 0, frames.size() - 1)
	mesh = frames[f]
	scale = sprite.scale   # (A death squashes it, as it squashes the sprite.)
	mat.albedo_color = _tint()
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var d := cam.global_position - global_position
		global_rotation.y = atan2(d.x, d.z)


## The status tint (a held monster's blue) without the fake light sprite_lighting adds: the cubes are lit by the real lights.
func _tint() -> Color:
	var parent := get_parent()
	var t: Color = parent.get("_status_tint") if parent != null and parent.get("_status_tint") != null else Color.WHITE
	return Color(t.r, t.g, t.b)


## Every frame of this monster's sheet as a voxel mesh (made once per sheet and shared). Each mesh stands with its lowest cube on
## y = 0 at the frame's own foot, so it stands on the floor like the sprite does.
static func frames_for(a_def: Resource) -> Array:
	var key: String = a_def.sheet.resource_path
	if _cache.has(key):
		return _cache[key]
	var image: Image = a_def.sheet.get_image()
	if image.is_compressed():
		image.decompress()
	var fw: int = image.get_width() / maxi(1, a_def.hframes)
	var fh: int = image.get_height()
	var size: float = a_def.pixel_size * BLOCK
	var out := []
	for f in a_def.hframes:
		out.append(_frame_mesh(image, f * fw, fw, fh, size))
	_cache[key] = out
	return out


static func _frame_mesh(image: Image, x0: int, fw: int, fh: int, size: float) -> ArrayMesh:
	var w := fw / BLOCK
	var h := fh / BLOCK
	var colours := []
	var solid := []
	for gy in h:
		for gx in w:
			var c := _sample(image, x0 + gx * BLOCK, gy * BLOCK)
			colours.append(c)
			solid.append(c.a > 0.5)
	# Depth: how far each cube is from the outline (a few rounds of erosion), so the body is thicker than its edges.
	var depth := []
	for k in solid.size():
		depth.append(1 if solid[k] else 0)
	for round in MAX_DEPTH - 1:
		var next := depth.duplicate()
		for gy in h:
			for gx in w:
				var k := gy * w + gx
				if depth[k] <= round:
					continue
				var inside := true
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = gx + d.x
					var ny: int = gy + d.y
					if nx < 0 or ny < 0 or nx >= w or ny >= h or depth[ny * w + nx] <= round:
						inside = false
				if inside:
					next[k] = round + 2
		depth = next
	var bottom := 0
	for gy in h:
		for gx in w:
			if solid[gy * w + gx]:
				bottom = gy
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for gy in h:
		for gx in w:
			var k := gy * w + gx
			if not solid[k]:
				continue
			any = true
			var half := float(depth[k]) * size * 0.5
			var x := (gx - w * 0.5) * size
			var y := (bottom - gy) * size
			var colour: Color = colours[k]
			_box_faces(st, x, y, size, half, colour, depth, w, h, gx, gy)
	if not any:
		return ArrayMesh.new()
	var mesh := st.commit()
	return mesh


## The faces of one cube that can be seen: front and back always, a side where the neighbour is thinner (only the part that
## stands out).
static func _box_faces(st: SurfaceTool, x: float, y: float, s: float, half: float, colour: Color, depth: Array, w: int, h: int, gx: int, gy: int) -> void:
	var lit := VoxelBuilder._lift(colour)
	var side := VoxelBuilder._lift(colour.darkened(0.2))
	_quad(st, Vector3(x, y, half), Vector3(x + s, y, half), Vector3(x + s, y + s, half), Vector3(x, y + s, half), Vector3.BACK, lit)
	_quad(st, Vector3(x + s, y, -half), Vector3(x, y, -half), Vector3(x, y + s, -half), Vector3(x + s, y + s, -half), Vector3.FORWARD, lit)
	var around := [[gx - 1, gy, Vector3.LEFT], [gx + 1, gy, Vector3.RIGHT], [gx, gy + 1, Vector3.DOWN], [gx, gy - 1, Vector3.UP]]
	for a in around:
		var other := 0.0
		if a[0] >= 0 and a[1] >= 0 and a[0] < w and a[1] < h:
			other = float(depth[a[1] * w + a[0]]) * s * 0.5
		if other >= half:
			continue
		var n: Vector3 = a[2]
		for zs in [[other, half], [-half, -other]]:
			var z0: float = zs[0]
			var z1: float = zs[1]
			if n == Vector3.LEFT:
				_quad(st, Vector3(x, y, z0), Vector3(x, y, z1), Vector3(x, y + s, z1), Vector3(x, y + s, z0), n, side)
			elif n == Vector3.RIGHT:
				_quad(st, Vector3(x + s, y, z1), Vector3(x + s, y, z0), Vector3(x + s, y + s, z0), Vector3(x + s, y + s, z1), n, side)
			elif n == Vector3.DOWN:
				_quad(st, Vector3(x, y, z1), Vector3(x, y, z0), Vector3(x + s, y, z0), Vector3(x + s, y, z1), n, side)
			else:
				_quad(st, Vector3(x, y + s, z0), Vector3(x, y + s, z1), Vector3(x + s, y + s, z1), Vector3(x + s, y + s, z0), n, side)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, colour: Color) -> void:
	for p in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_color(colour)
		st.add_vertex(p)


## The colour a cube takes from its block of pixels: the most solid one (so thin outlines are not lost).
static func _sample(image: Image, x: int, y: int) -> Color:
	var best := Color(0, 0, 0, 0)
	var count := 0
	for dy in BLOCK:
		for dx in BLOCK:
			var c := image.get_pixel(x + dx, y + dy)
			if c.a > 0.5:
				count += 1
				if best.a < 0.5 or (dx == BLOCK / 2 and dy == BLOCK / 2):
					best = c
	return best if count * 3 >= BLOCK * BLOCK else Color(0, 0, 0, 0)
