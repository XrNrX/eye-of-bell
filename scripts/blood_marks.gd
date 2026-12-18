extends Node3D
## Blood a cutting weapon leaves (ItemDef.blood "cut") when it lands on a monster that bleeds (MonsterDef.bleeds): a splat on the
## floor under the monster and one on the nearest wall (the wall behind it, away from the party, first; then the walls beside it),
## like the Fireball's scorch marks (spell_effects._aftermath). A crit or a kill leaves a bigger splat and a pool. Each mark is a
## Decal with nearest filtering, solid for most of its time, then it dissolves in whole steps (a Bayer pattern takes its pixels
## away), so every pixel left is a full palette colour. The oldest go first beyond blood_max_marks. Not saved: a loaded game starts
## clean. A child of the dungeon (dungeon_builder.gd), group "blood_marks"; Monster._bleed calls `cut`. Settings: "Blood" group of
## data/combat_feel.tres. Art: tools/art/gen_blood.py.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const FeelConfig := preload("res://scripts/combat_feel_config.gd")
const SPLATS := ["res://art/blood/splat_1.png", "res://art/blood/splat_2.png", "res://art/blood/splat_3.png"]
const POOL := "res://art/blood/pool.png"
const BAYER4 := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
const SIDES := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]

var cfg: Resource = FeelConfig.get_config()
var marks: Array = []          # [{decal, kind: "floor"|"wall"|"pool", cell}], oldest first (tests read it)
var rng := RandomNumberGenerator.new()  # Where a splat lands and which picture: its own dice, never the combat dice.
var _textures := {}            # path -> Texture2D
var _variants := {}            # "path:sixteenths" -> the picture with that share of its pixels left


func _ready() -> void:
	add_to_group("blood_marks")
	rng.randomize()


## A cut landed on the monster at `cell`; the party stands at `from_cell`. `big`: a crit or a kill.
func cut(cell: Vector2i, from_cell: Vector2i, big: bool) -> void:
	if not cfg.blood_enabled:
		return
	var centre := DungeonMap.cell_to_world(cell)
	var jitter := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
	if big:
		_mark("pool", POOL, cell, centre + Vector3(0, 0.02, 0) + jitter * 0.5, Basis.IDENTITY.rotated(Vector3.UP, rng.randf() * TAU),
				Vector3(cfg.blood_pool_size, 0.8, cfg.blood_pool_size), cfg.blood_floor_strength)
	var size: float = cfg.blood_big_size if big else cfg.blood_splat_size
	_mark("floor", _splat(), cell, centre + Vector3(0, 0.025, 0) + jitter, Basis.IDENTITY.rotated(Vector3.UP, rng.randf() * TAU),
			Vector3(size, 0.8, size), cfg.blood_floor_strength)
	var side := wall_side(cell, from_cell)
	if side != Vector2i.ZERO:
		var dir := Vector3(side.x, 0, side.y)
		var along := Vector3(-side.y, 0, side.x) * rng.randf_range(-0.35, 0.35)  # Somewhere along the wall, not always the middle.
		var surface := centre + dir * (DungeonMap.TILE_SIZE / 2.0) + Vector3(0, cfg.blood_wall_height, 0) + along
		var wall_size: float = cfg.blood_wall_size * (1.3 if big else 1.0)
		_mark("wall", _splat(), cell + side, surface, Basis(Quaternion(Vector3.DOWN, dir)), Vector3(wall_size, 0.6, wall_size),
				cfg.blood_wall_strength)


## Which wall of `cell` the blood flies onto: the one straight behind the monster, away from the party, if there is one; else the
## nearest of the walls beside it. Vector2i.ZERO: no wall touches the tile (open floor all round), so only the floor is marked.
static func wall_side(cell: Vector2i, from_cell: Vector2i) -> Vector2i:
	var away := cell - from_cell
	away = Vector2i(signi(away.x), signi(away.y))
	var order: Array = []
	if absi(away.x) + absi(away.y) == 1:
		order.append(away)
		order.append(Vector2i(-away.y, away.x))
		order.append(Vector2i(away.y, -away.x))
	else:  # Diagonal or the same tile: any wall but the one facing the party.
		order = SIDES.duplicate()
	for d in order:
		if DungeonMap.is_wall(cell + d):
			return d
	return Vector2i.ZERO


func _splat() -> String:
	return SPLATS[rng.randi() % SPLATS.size()]


func _mark(kind: String, path: String, cell: Vector2i, at: Vector3, basis: Basis, size: Vector3, strength: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var decal := Decal.new()
	decal.texture_albedo = _variant(path, strength)
	decal.size = size
	decal.position = at  # Centred on the surface: a decal fades out toward the edges of its box.
	decal.basis = basis
	decal.normal_fade = 0.15
	decal.upper_fade = 0.05
	decal.lower_fade = 0.05
	add_child(decal)
	var entry := {"decal": decal, "kind": kind, "cell": cell}
	marks.append(entry)
	while marks.size() > maxi(1, int(cfg.blood_max_marks)):
		var old: Dictionary = marks.pop_front()
		if is_instance_valid(old.decal):
			old.decal.queue_free()
	var tween := decal.create_tween()
	tween.tween_interval(cfg.blood_seconds * cfg.blood_hold)
	var steps := maxi(1, int(cfg.blood_steps))
	for i in steps:
		tween.tween_callback(func(): decal.texture_albedo = _variant(path, strength * (1.0 - float(i + 1) / steps)))
		tween.tween_interval(cfg.blood_seconds * (1.0 - cfg.blood_hold) / steps)
	tween.tween_callback(func():
		marks.erase(entry)
		decal.queue_free())


## The picture with `keep` (0..1) of its pixels left, chosen by a 4x4 Bayer pattern (alpha only ever 0 or 1). Cached in sixteenths.
func _variant(path: String, keep: float) -> Texture2D:
	var sixteenths := clampi(roundi(keep * 16.0), 0, 16)
	var key := "%s:%d" % [path, sixteenths]
	if _variants.has(key):
		return _variants[key]
	if not _textures.has(path):
		_textures[path] = load(path)
	var img: Image = _textures[path].get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var px := img.get_pixel(x, y)
			var on: bool = px.a > 0.5 and BAYER4[(y & 3) * 4 + (x & 3)] < sixteenths
			img.set_pixel(x, y, Color(px.r, px.g, px.b, 1.0) if on else Color(0, 0, 0, 0))
	var tex := ImageTexture.create_from_image(img)
	_variants[key] = tex
	return tex
