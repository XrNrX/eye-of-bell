extends Node3D
## The clues an ambush leaves for a party that looks (7d.5; rules in docs/combat_design.md "Ambushes", "Being fair"): the node "Clues",
## a child of the Ambushes node. An AMBUSHES entry's "clues" is a list:
##   {"kind": "claws", "cell", "side"}   claw scratches on the wall on that side of the floor tile (0 N, 1 W, 2 S, 3 E)
##   {"kind": "bones", "cell", "side"}   a heap of gnawed bones at the foot of that wall
##   {"kind": "drag", "cell", "axis"}    drag marks across the floor, along "x" or "z"
##   {"kind": "mortar", "cell", "side"}  a faint green glow in the mortar of that wall: it needs no light, and dies when the ambush springs
##   {"kind": "scrape"}                  something moves in the stone while the party is near (ambush_field.gd plays it): no light needed
## The first three are shaded like the wall itself, so they need a light, and they stay for good. Every ambush needs two clues, one of
## them for the dark (`problem`); "anytime" ones (the Gauntlet's) are let off. Art: tools/art/gen_clues.py and the seal's own mortar.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const FakeOuts := preload("res://scripts/fake_outs.gd")
const Settings := preload("res://scripts/settings.gd")
const DIRS := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]
const NEEDS_NO_LIGHT := ["mortar", "scrape"]
const KINDS := ["claws", "bones", "drag", "mortar", "scrape"]
const PICTURE := "res://art/decals/clue_%s.png"
const PIXEL := 2.0 / 256.0         # The wall's own pixel density.
const CLAWS_HEIGHT := 1.05         # The scratches' middle above the floor.
const MORTAR_SHOW := Color(0.5, 0.5, 0.5)   # The seal's glow at half its strength: a hint, not a sign.
const MORTAR_FPS := 2.0

var shown := []        # {"node", "clue", "id"}
var clock := 0.0


## What is wrong with this ambush's clues, "" if they are fair.
static func problem(a: Dictionary) -> String:
	if a.get("anytime", false):
		return ""
	if a.has("fake"):  # A harmless one gives nothing away.
		if not a.fake in FakeOuts.KINDS or not a.has("at"):
			return "ambush '%s': a fake-out is a skull, a bat or a wall, with an 'at'" % a.id
		if not DungeonMap.is_wall(FakeOuts.wall_of(a)) and not DungeonMap.broken_walls.has(FakeOuts.wall_of(a)):
			return "ambush '%s': there is no wall at %s for its fake-out" % [a.id, str(FakeOuts.wall_of(a))]
		return "" if a.get("monsters", []).is_empty() else "ambush '%s' is a fake-out with monsters" % a.id
	if a.has("after") and not DungeonMap.AMBUSHES.any(func(b): return b.id == a.after and b.has("fake")):
		return "ambush '%s' waits for the fake-out '%s', which is not there" % [a.id, a.after]
	var clues: Array = a.get("clues", [])
	for c in clues:
		if not c.kind in KINDS:
			return "ambush '%s': no such clue as '%s'" % [a.id, c.kind]
		if c.has("side") and not DungeonMap.is_wall(c.cell + DIRS[c.side]) and not DungeonMap.broken_walls.has(c.cell + DIRS[c.side]):
			return "ambush '%s': its %s clue at %s has no wall behind it" % [a.id, c.kind, str(c.cell)]
	if clues.size() < 2:
		return "ambush '%s' has %d of the 2 clues it needs" % [a.id, clues.size()]
	if not clues.any(func(c): return c.kind in NEEDS_NO_LIGHT):
		return "ambush '%s' has no clue that shows in the dark (mortar or scrape)" % a.id
	return ""


func build() -> void:
	for a in DungeonMap.AMBUSHES:
		for clue in a.get("clues", []):
			var node := _make(clue)
			if node != null:
				add_child(node)
				shown.append({"node": node, "clue": clue, "id": a.id})
	sync()


func _make(clue: Dictionary) -> Node3D:
	if clue.kind == "scrape" or not clue.kind in KINDS:
		return null
	var at := DungeonMap.cell_to_world(clue.cell)
	if clue.kind == "mortar":
		var seals: Node3D = get_parent().get_parent().seal_show
		var glow: Sprite3D = seals._sprite("mortar", seals.MORTAR_PIXEL)
		glow.modulate = MORTAR_SHOW
		_on_wall(glow, at, clue.side, DungeonMap.WALL_HEIGHT / 2.0, 0.03)
		return glow
	var texture: Texture2D = load(PICTURE % clue.kind)
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = texture.get_size() * PIXEL
	quad.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.roughness = 1.0
	quad.material_override = mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match clue.kind:
		"claws":
			_on_wall(quad, at, clue.side, CLAWS_HEIGHT, 0.028)
		"bones":
			_on_wall(quad, at, clue.side, mesh.size.y / 2.0, 0.14)
		"drag":
			quad.rotation = Vector3(-PI / 2.0, PI / 2.0 if clue.get("axis", "z") == "x" else 0.0, 0.0)
			quad.position = at + Vector3(0, 0.014, 0)
	return quad


## Flat against the wall on this side of the tile, `out` in front of it, facing the tile.
func _on_wall(node: Node3D, at: Vector3, side: int, height: float, out: float) -> void:
	var d: Vector2i = DIRS[side]
	var half: float = DungeonMap.TILE_SIZE / 2.0 - out
	node.position = at + Vector3(d.x * half, height, d.y * half)
	node.rotation.y = atan2(-float(d.x), -float(d.y))


## Which show now: a mark goes with the wall it is on, and the glow with the ambush (called by AmbushField.look).
func sync() -> void:
	for s in shown:
		var on_wall: bool = not s.clue.has("side") or DungeonMap.is_wall(s.clue.cell + DIRS[s.clue.side])
		var waiting: bool = not str(DungeonMap.flag("ambush." + s.id, "")) in ["sprung", "done"]
		s.node.visible = on_wall and (s.clue.kind != "mortar" or waiting)


func _process(delta: float) -> void:
	if Settings.reduce_flashing:  # (The glow holds still.)
		return
	clock += delta
	for s in shown:
		if s.clue.kind == "mortar":
			s.node.frame = (int(clock * MORTAR_FPS) + s.clue.cell.x + s.clue.cell.y) % s.node.hframes
