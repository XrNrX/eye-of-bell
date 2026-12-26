extends RefCounted
## An arched hollow in a wall face, built in code out of the wall's own stone: the face with an opening cut in it, the hollow behind, and
## a ring of blocks round it. A skull arch (skull_arch.gd) and a wall torch's niche (torch_niche.gd) stand in one.

const DungeonMap := preload("res://scripts/dungeon_map.gd")

const PROUD := 0.05                 # How far the ring's stones stand off the wall.
const STEPS := 8                    # Facets of the curve.
const BACK_SHADE := 0.45            # The hollow's stone darkens towards the back.


class Shape:
	var half: float      # Half the opening's width: also the arch's radius.
	var sill: float      # The ledge's height.
	var spring: float    # Where the arch begins to curve.
	var depth: float
	var ring: float      # Width of the ring of stones.

	func _init(half_width: float, ledge: float, curve_from: float, how_deep: float, ring_width := 0.16) -> void:
		half = half_width
		sill = ledge
		spring = curve_from
		depth = how_deep
		ring = ring_width


## Puts the whole hollow under `parent`, whose origin is at the foot of the wall face and whose +Z looks into the room. `stone` and `grime`
## are the face's own materials (grime may be null); `block` is the ring's and the hollow's.
static func build(parent: Node3D, shape: Shape, stone: Material, grime: Material, block: Material, seed_value: int) -> void:
	_piece(parent, _panel(shape, 0.0), stone)
	if grime != null:
		_piece(parent, _panel(shape, 0.006), grime).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_piece(parent, _hollow(shape), block)
	_piece(parent, _ring(shape, seed_value), block)


static func _piece(parent: Node3D, mesh: ArrayMesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	mesh.surface_set_material(0, material)
	node.mesh = mesh
	parent.add_child(node)
	return node


## The opening's outline from the foot of the left side, over the arch, to the foot of the right.
static func _outline(o: Shape) -> Array:
	var points := [Vector2(-o.half, o.sill)]
	for i in STEPS + 1:
		var a := PI - PI * i / STEPS
		points.append(Vector2(cos(a) * o.half, o.spring + sin(a) * o.half))
	points.append(Vector2(o.half, o.sill))
	return points


## The wall face with the opening cut out of it: the face's own picture, placed as on a whole one.
static func _panel(o: Shape, z: float) -> ArrayMesh:
	var st := begin()
	var s := DungeonMap.TILE_SIZE / 2.0
	var h := DungeonMap.WALL_HEIGHT
	var quads := [[Vector2(-s, 0), Vector2(-o.half, 0), Vector2(-o.half, h), Vector2(-s, h)], [Vector2(o.half, 0), Vector2(s, 0), Vector2(s, h), Vector2(o.half, h)],
			[Vector2(-o.half, 0), Vector2(o.half, 0), Vector2(o.half, o.sill), Vector2(-o.half, o.sill)]]
	var curve := _outline(o)
	for i in range(1, STEPS + 1):
		quads.append([curve[i], curve[i + 1], Vector2(curve[i + 1].x, h), Vector2(curve[i].x, h)])
	for q in quads:
		var p := []
		var uv := []
		for v in q:
			p.append(Vector3(v.x, v.y, z))
			uv.append(Vector2((v.x + s) / (2.0 * s), 1.0 - v.y / h))
		quad(st, p, uv, Vector3(0, 0, 1))
	return finish(st)


## The hollow behind it: sides, vault, ledge and back, and a top for the slab, seen as a secret door sinks.
static func _hollow(o: Shape) -> ArrayMesh:
	var st := begin()
	var front := Color.WHITE
	var back := Color(BACK_SHADE, BACK_SHADE, BACK_SHADE)
	var line := _outline(o)
	var run := 0.0
	for i in line.size() - 1:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		var next := run + a.distance_to(b)
		var inward := Vector2(0, (o.sill + o.spring) / 2.0) - (a + b) / 2.0 if absf(a.x - b.x) < 0.001 else Vector2(0, o.spring) - (a + b) / 2.0
		inward = Vector2(signf(inward.x), 0) if absf(a.x - b.x) < 0.001 else inward.normalized()
		quad(st, [Vector3(a.x, a.y, 0), Vector3(a.x, a.y, -o.depth), Vector3(b.x, b.y, -o.depth), Vector3(b.x, b.y, 0)],
				[Vector2(0, run / 2.0), Vector2(o.depth / 2.0, run / 2.0), Vector2(o.depth / 2.0, next / 2.0), Vector2(0, next / 2.0)],
				Vector3(inward.x, inward.y, 0), [front, back, back, front])
		run = next
	quad(st, [Vector3(-o.half, o.sill, 0), Vector3(o.half, o.sill, 0), Vector3(o.half, o.sill, -o.depth), Vector3(-o.half, o.sill, -o.depth)],
			[Vector2(0, 0.5), Vector2(o.half, 0.5), Vector2(o.half, 0.5 - o.depth / 2.0), Vector2(0, 0.5 - o.depth / 2.0)], Vector3.UP, [front, front, back, back])
	for i in range(0, line.size() - 1):  # The back, in strips down to the ledge.
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		if absf(a.x - b.x) < 0.001:
			continue
		var p := [Vector3(a.x, o.sill, -o.depth), Vector3(b.x, o.sill, -o.depth), Vector3(b.x, b.y, -o.depth), Vector3(a.x, a.y, -o.depth)]
		quad(st, p, p.map(func(v): return Vector2(v.x / 2.0 + 0.25, 1.0 - v.y / 2.0)), Vector3(0, 0, 1), [back, back, back, back])
	var s := DungeonMap.TILE_SIZE / 2.0
	var h := DungeonMap.WALL_HEIGHT
	quad(st, [Vector3(-s, h, 0), Vector3(s, h, 0), Vector3(s, h, -o.depth - 0.04), Vector3(-s, h, -o.depth - 0.04)],
			[Vector2(0, 0.25), Vector2(1, 0.25), Vector2(1, 0), Vector2(0, 0)], Vector3.UP)
	return finish(st)


## The dressed stones round the opening, each its own block, a little uneven, and the slab under them.
static func _ring(o: Shape, seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := begin()
	var inner := o.half - 0.012
	var outer := o.half + o.ring
	var gap := 0.006
	var mid := (o.sill + o.spring) / 2.0
	for side in [-1.0, 1.0]:
		for span in [[o.sill, mid], [mid, o.spring]]:
			var x0 := minf(side * inner, side * outer)
			var x1 := maxf(side * inner, side * outer)
			_block(st, [Vector2(x0, span[0] + gap), Vector2(x1, span[0] + gap), Vector2(x1, span[1] - gap), Vector2(x0, span[1] - gap)], PROUD, rng)
	var stones := 7
	for i in stones:
		var a := PI * i / stones + gap / o.half
		var b := PI * (i + 1) / stones - gap / o.half
		var key := i == stones / 2  # The keystone stands proud and tall.
		var r := outer + (0.05 if key else rng.randf_range(-0.012, 0.012))
		var at := Vector2(0, o.spring)
		var m := (a + b) / 2.0  # Two facets a stone, so the inside of the ring follows the curve.
		_block(st, [at + Vector2.from_angle(a) * inner, at + Vector2.from_angle(a) * r, at + Vector2.from_angle(m) * r * 1.01, at + Vector2.from_angle(b) * r,
				at + Vector2.from_angle(b) * inner, at + Vector2.from_angle(m) * inner], PROUD + (0.03 if key else 0.0), rng)
	_block(st, [Vector2(-outer - 0.03, o.sill - 0.1), Vector2(outer + 0.03, o.sill - 0.1), Vector2(outer + 0.03, o.sill), Vector2(-outer - 0.03, o.sill)], PROUD + 0.025, rng)
	return finish(st)


## A block standing off the wall: `points` is its face, counter-clockwise seen from the tile (convex, or an arch stone's six corners).
static func _block(st: SurfaceTool, points: Array, proud: float, rng: RandomNumberGenerator) -> void:
	var z := proud + rng.randf_range(-0.008, 0.012)
	var shade := rng.randf_range(0.8, 1.0)
	var tint := Color(shade, shade, shade)
	var shift := Vector2(rng.randf(), rng.randf())  # Each is cut from its own bit of stone.
	var uv := func(v: Vector2) -> Vector2: return shift + Vector2(v.x, -v.y) / 2.0
	var faces := [points] if points.size() == 4 else [[points[0], points[1], points[2], points[5]], [points[5], points[2], points[3], points[4]]]
	for f in faces:
		quad(st, f.map(func(v): return Vector3(v.x, v.y, z)), f.map(uv), Vector3(0, 0, 1), [tint, tint, tint, tint])
	for i in points.size():
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % points.size()]
		var n := Vector3(b.y - a.y, a.x - b.x, 0).normalized()
		quad(st, [Vector3(a.x, a.y, z), Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(b.x, b.y, z)],
				[uv.call(a), uv.call(a) + Vector2(0, z / 2.0), uv.call(b) + Vector2(0, z / 2.0), uv.call(b)], n, [tint, tint, tint, tint])


static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func finish(st: SurfaceTool) -> ArrayMesh:
	st.generate_tangents()
	return st.commit()


## Four corners in order round the quad; the winding is put right for the normal.
static func quad(st: SurfaceTool, p: Array, uv: Array, n: Vector3, colours := [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]) -> void:
	var order := [0, 2, 1, 0, 3, 2] if (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0 else [0, 1, 2, 0, 2, 3]
	for i in order:
		st.set_normal(n)
		st.set_uv(uv[i])
		st.set_color(colours[i])
		st.add_vertex(p[i])
