extends RefCounted
## VOX PROTO (a look prototype, built on request): the level's walls, floor, ceiling and doors as small coloured cubes instead of
## textured quads. The main menu's VOX PROTO button plays floor 1 this way (DungeonMap.voxel_look); dungeon_builder.gd asks
## this script for the meshes and builds everything else (monsters, items, torches, cracked and corrupted walls) as usual.
##
## Nothing is drawn by hand: every cube's colour comes from the palette (tools/art/palette.json) and is picked by a hash of where
## it is, so the dungeon looks the same each time. Walls are courses of stone blocks with recessed mortar, a few stones standing
## proud and a little moss low down; the floor is uneven flagstones; the ceiling flat dark slabs; doors vertical planks with iron
## bands. Each wall face, floor tile or door face is a "relief": a grid of voxels, each pushed out or in, with the front of every
## voxel drawn and a side wherever it stands higher than its neighbour. Plain walls, floors and ceilings go into ONE mesh for the
## whole level (level_mesh); a door or a cell opened later gets its own.

const DungeonMap := preload("res://scripts/dungeon_map.gd")

const WALL_CELLS := 12      # Voxels across a wall face and up it (a 2-unit wall: each voxel is 1/6 of a unit).
const FLOOR_CELLS := 12     # Voxels across a floor tile each way.
const CEILING_CELLS := 4    # Slabs across a ceiling tile each way.
const BRICK_W := 4          # A stone is 3 voxels wide plus a mortar column...
const BRICK_H := 3          # ...and 2 tall plus a mortar row.
const SLAB := 6             # A flagstone is 5 voxels square plus a mortar line.
const MORTAR_DEPTH := -0.05
const PROUD := 0.06         # How far a proud stone stands out.
const JITTER_DEPTH := 0.014  # Every cube stands a little in or out of its neighbours, so each one reads as a cube...
const JITTER_SHADE := 0.10   # ...and is a shade lighter or darker.
const BRIGHTNESS := 1.55    # The palette is very dark for lit 3D faces: lift the vertex colours (the torches do the rest).

const STONE := [Color("31303c"), Color("504f5e"), Color("7b7a88")]  # stone_700, stone_500, stone_300
const STONE_DARK := Color("1f1e28")   # stone_800
const MORTAR := Color("14131b")       # stone_900
const MOSS := [Color("26382c"), Color("44624a")]  # moss_700, moss_500
const FLOOR := [Color("1f1e28"), Color("31303c"), Color("504f5e")]
const CEILING := [Color("1f1e28"), Color("31303c")]
const WOOD := [Color("33261c"), Color("4f3a28"), Color("74553a")]  # wood_700, wood_500, leather_400
const WOOD_GAP := Color("1c1511")     # soil_900
const IRON := [Color("4e2a1a"), Color("7c4426")]  # rust_700, rust_500
const LOCK := Color("a8673a")         # rust_300

## The monsters drawn as cubes in VOX PROTO (by file name): one, to begin with.
const VOXEL_MONSTERS := ["skeleton"]

const SIDE_DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]


static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED   # Faces are drawn from whichever side they are seen.
	return m


static func _hash(a: int, b: int, c := 0, d := 0) -> int:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (d * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))


static func _lift(colour: Color) -> Color:
	return Color(minf(1.0, colour.r * BRIGHTNESS), minf(1.0, colour.g * BRIGHTNESS), minf(1.0, colour.b * BRIGHTNESS))


## Is this monster drawn as cubes here?
static func voxel_monster(def: Resource) -> bool:
	return DungeonMap.voxel_look and def != null and def.resource_path.get_file().get_basename() in VOXEL_MONSTERS


## A wall that hides the face of its neighbour: any wall standing now, except a corrupted or rune wall (they open on their own
## show). Every wall can break in VOX PROTO, and the faces beside it are made again when it does (wall_cell_mesh).
static func _plain_wall(cell: Vector2i) -> bool:
	return DungeonMap.is_wall(cell) and not DungeonMap.is_corrupted(cell) and not DungeonMap.is_rune_wall(cell)


static func _start() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _finish(st: SurfaceTool) -> ArrayMesh:
	var mesh := st.commit()
	if mesh != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, material())
	return mesh


## The floors and ceilings of the whole level, as one mesh in world space. (Each wall has its own mesh, so it can break.)
static func level_mesh() -> ArrayMesh:
	var st := _start()
	for z in DungeonMap.MAP.size():
		for x in DungeonMap.MAP[z].size():
			var cell := Vector2i(x, z)
			if not DungeonMap.is_wall(cell):
				_floor(st, cell)
				_ceiling(st, cell)
	return _finish(st)


## One wall cell on its own, in world space: the faces it shows to open ground now. null if it shows none (deep in the rock).
static func wall_cell_mesh(cell: Vector2i) -> ArrayMesh:
	var open := false
	for d in SIDE_DIRS:
		open = open or not _plain_wall(cell + d)
	if not open:
		return null
	var st := _start()
	_wall_faces(st, cell)
	return _finish(st)


## The floor and ceiling of one cell (a wall that broke or burned away), in world space.
static func open_cell_mesh(cell: Vector2i) -> ArrayMesh:
	var st := _start()
	_floor(st, cell)
	_ceiling(st, cell)
	return _finish(st)


## A wall face on every side that is not plain wall too (floor, a door, or a cracked or corrupted wall that may open one day).
static func _wall_faces(st: SurfaceTool, cell: Vector2i) -> void:
	var s := DungeonMap.TILE_SIZE
	var centre := DungeonMap.cell_to_world(cell)
	for side in 4:
		var d: Vector2i = SIDE_DIRS[side]
		if _plain_wall(cell + d):
			continue
		var n := Vector3(d.x, 0, d.y)
		var across := Vector3(-n.z, 0, n.x)
		var origin := centre + n * (s / 2.0) - across * (s / 2.0)
		var cells := WALL_CELLS
		var depths := []
		var colours := []
		var seed := _hash(cell.x, cell.y, side)
		for r in cells:
			for c in cells:
				var row := r / BRICK_H
				var col := c + (2 if row % 2 == 1 else 0) + seed % BRICK_W
				var mortar := r % BRICK_H == BRICK_H - 1 or col % BRICK_W == BRICK_W - 1
				if mortar:
					depths.append(MORTAR_DEPTH)
					colours.append(MORTAR)
					continue
				var stone := _hash(cell.x * 7 + side, cell.y, row, col / BRICK_W)
				depths.append(PROUD if stone % 7 == 0 else (PROUD * 0.4 if stone % 3 == 0 else 0.0))
				var colour: Color = STONE[stone % 2] if stone % 5 != 0 else STONE[2]
				var grain := _hash(c, r, seed)
				if grain % 6 == 0:
					colour = STONE_DARK
				if r < 3 and grain % 11 == 0:
					colour = MOSS[grain % 2]
				colours.append(colour)
		_relief(st, origin, across, Vector3.UP, n, cells, cells, s / cells, DungeonMap.WALL_HEIGHT / cells, depths, colours)


static func _floor(st: SurfaceTool, cell: Vector2i) -> void:
	var s := DungeonMap.TILE_SIZE
	var origin := DungeonMap.cell_to_world(cell) - Vector3(s / 2.0, 0, s / 2.0)
	var depths := []
	var colours := []
	for j in FLOOR_CELLS:
		for i in FLOOR_CELLS:
			var gx := cell.x * FLOOR_CELLS + i
			var gz := cell.y * FLOOR_CELLS + j
			if gx % SLAB == SLAB - 1 or gz % SLAB == SLAB - 1:
				depths.append(-0.03)
				colours.append(MORTAR)
				continue
			var slab := _hash(gx / SLAB, gz / SLAB, 3)
			depths.append(float(slab % 4) * 0.012)
			var colour: Color = FLOOR[slab % 2]
			var grain := _hash(gx, gz, 9)
			if grain % 9 == 0:
				colour = FLOOR[2]
			elif grain % 7 == 0:
				colour = MORTAR
			colours.append(colour)
	_relief(st, origin, Vector3.RIGHT, Vector3.BACK, Vector3.UP, FLOOR_CELLS, FLOOR_CELLS, s / FLOOR_CELLS, s / FLOOR_CELLS, depths, colours)


static func _ceiling(st: SurfaceTool, cell: Vector2i) -> void:
	var s := DungeonMap.TILE_SIZE
	var n := CEILING_CELLS * 2
	var origin := DungeonMap.cell_to_world(cell) + Vector3(-s / 2.0, DungeonMap.WALL_HEIGHT, -s / 2.0)
	var depths := []
	var colours := []
	for j in n:
		for i in n:
			var gx := cell.x * n + i
			var gz := cell.y * n + j
			var seam := gx % 4 == 3 or gz % 4 == 3
			depths.append(-0.04 if seam else float(_hash(gx / 4, gz / 4, 8) % 3) * 0.015)
			colours.append(MORTAR if seam else CEILING[_hash(gx / 4, gz / 4, 5) % 2])
	_relief(st, origin, Vector3.RIGHT, Vector3.BACK, Vector3.DOWN, n, n, s / n, s / n, depths, colours)


## A door: a box `s` wide, `h` tall and `thickness` deep, centred, planks running up both faces, iron bands across, and a lock
## plate if it is locked. In the door's own space (dungeon_builder turns and moves it).
static func door_mesh(s: float, h: float, thickness: float, locked: bool) -> ArrayMesh:
	var st := _start()
	var cells := WALL_CELLS
	for face in [1, -1]:
		var n := Vector3(0, 0, face)
		var across := Vector3(face, 0, 0)
		var origin := Vector3(-face * s / 2.0, -h / 2.0, face * thickness / 2.0)
		var depths := []
		var colours := []
		for r in cells:
			for c in cells:
				var cc := c if face == 1 else cells - 1 - c   # The same planks seen from either side.
				var band := r == 2 or r == cells - 3
				var lock := locked and r >= 5 and r <= 6 and cc >= 8 and cc <= 9
				if lock:
					depths.append(0.05)
					colours.append(LOCK)
				elif band:
					depths.append(0.025)
					colours.append(IRON[_hash(cc, r, 1) % 2])
				elif cc % 3 == 2:
					depths.append(-0.02)
					colours.append(WOOD_GAP)
				else:
					depths.append(0.0)
					var plank := _hash(cc / 3, 77)
					colours.append(WOOD[plank % 3] if _hash(cc, r, 4) % 8 != 0 else WOOD[0])
		_relief(st, origin, across, Vector3.UP, n, cells, cells, s / cells, h / cells, depths, colours)
	var edge: Color = WOOD[0]
	var x := s / 2.0
	var y := h / 2.0
	var z := thickness / 2.0
	_quad(st, Vector3(-x, y, -z), Vector3(x, y, -z), Vector3(x, y, z), Vector3(-x, y, z), Vector3.UP, edge)
	_quad(st, Vector3(-x, -y, -z), Vector3(x, -y, -z), Vector3(x, -y, z), Vector3(-x, -y, z), Vector3.DOWN, edge)
	_quad(st, Vector3(-x, -y, -z), Vector3(-x, y, -z), Vector3(-x, y, z), Vector3(-x, -y, z), Vector3.LEFT, edge)
	_quad(st, Vector3(x, -y, -z), Vector3(x, y, -z), Vector3(x, y, z), Vector3(x, -y, z), Vector3.RIGHT, edge)
	return _finish(st)


## A grid of `nu` by `nv` voxels on a surface: `origin` is its corner, `u` and `v` its two directions, `n` the way it faces. Each voxel
## is pushed along `n` by depths[j * nu + i] and coloured colours[...]: its front is drawn, and a side wherever it stands out from
## its neighbour (or from the edge of the grid, which counts as deep).
static func _relief(st: SurfaceTool, origin: Vector3, u: Vector3, v: Vector3, n: Vector3, nu: int, nv: int, su: float, sv: float, depths: Array, colours: Array) -> void:
	var edge_depth := -0.15
	var jitter := []
	for k in depths.size():  # Each cube a touch in or out, and a shade lighter or darker, than the next.
		var h := _hash(int(origin.x * 97.0) + k, int(origin.z * 89.0) - k, int(origin.y * 13.0) + int(n.x * 3.0 + n.z * 5.0 + n.y * 7.0))
		jitter.append(h)
		depths[k] = float(depths[k]) + float(h % 3) * JITTER_DEPTH * 0.5
	for j in nv:
		for i in nu:
			var k := j * nu + i
			var dep: float = depths[k]
			var shade := (float(jitter[k] / 3 % 5) - 2.0) / 2.0 * JITTER_SHADE
			var colour: Color = colours[k].lightened(shade) if shade > 0.0 else colours[k].darkened(-shade)
			var a := origin + u * (i * su) + v * (j * sv) + n * dep
			_quad(st, a, a + u * su, a + u * su + v * sv, a + v * sv, n, colour)
			var side_colour := colour.darkened(0.25)
			var around := [
				[i - 1 >= 0, k - 1, -u, Vector3.ZERO, v * sv],
				[i + 1 < nu, k + 1, u, u * su, v * sv],
				[j - 1 >= 0, k - nu, -v, Vector3.ZERO, u * su],
				[j + 1 < nv, k + nu, v, v * sv, u * su],
			]
			for side in around:
				var other: float = depths[side[1]] if side[0] else edge_depth
				if other >= dep:
					continue
				var corner: Vector3 = origin + u * (i * su) + v * (j * sv) + side[3]
				var along: Vector3 = side[4]
				_quad(st, corner + n * other, corner + n * other + along, corner + n * dep + along, corner + n * dep, side[2], side_colour)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, colour: Color) -> void:
	var lit := _lift(colour)
	for p in [a, b, c, a, c, d]:
		st.set_normal(normal)
		st.set_color(lit)
		st.add_vertex(p)
