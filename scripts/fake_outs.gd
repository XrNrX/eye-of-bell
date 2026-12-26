extends Node3D
## The harmless bangs of the double tap (7d.5b; rules in docs/combat_design.md "Ambushes"): the node "FakeOuts", a child of the Ambushes
## node, which runs the build-up, the sting, the shake and the relief; this is only what the party sees. An AMBUSHES entry with "fake":
##   "skull"  a skull leaps out of a wall niche at the party, and lies there for good (the niche is built here: no STRUCTURES entry)
##   "bat"    the stone cracks and a shrieking bat bursts out, over the party's heads and away
##   "wall"   a section of wall comes down with nothing behind it: a cracked wall (tile 6) opens for good, any other only throws stones
## and "at": {"cell": the open tile, "side": the wall it comes out of, 0 N, 1 W, 2 S, 3 E}.
## What is left behind is worked out from the ambush's run flag (`sync`), so a load needs nothing more.
## Art: tools/art/gen_fake_outs.py. sprite_lighting.gd lights `sprites`.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const DIRS := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]
const WallDecor := preload("res://scripts/wall_decor.gd")
const KINDS := ["skull", "bat", "wall"]
## Said by the log with the relief, unless the entry has its own "text".
const TEXTS := {"skull": "A skull has fallen from its niche.", "bat": "A bat. It is gone.", "wall": "The wall gives way. Nothing behind it."}

const SKULL := "res://art/sprites/niche_skull.png"
const BARE := "res://art/decals/niche_bare.png"
const BARE_OUT := "res://art/decals/niche_bare_out.png"
const SKULL_PIXEL := 0.01171875              # The niche's own pixel.
const SKULL_START := Vector2(0.09, 0.575)    # Where it sits in the niche: along the wall, and above the floor.
const SKULL_LEAP := Vector2(1.5, 2.6)        # Out of the wall and up, units a second.
const SKULL_RADIUS := 0.2
const GRAVITY := 9.0
const BOUNCE := 0.35
const BAT := "res://art/sprites/bat_sheet.png"
const BAT_FRAMES := 8
const BAT_FPS := 20.0
const BAT_PIXEL := 0.0085
const BAT_HOVER := 0.35                      # Seconds it hangs there shrieking...
const BAT_SECONDS := 0.95                    # ...and until it is past the party.

var niches := {}     # ambush id -> {"alcove", "lit", "out", "bare_lit", "bare_out"}
var skulls := {}     # ambush id -> Sprite3D
var flying := {}     # ambush id -> {"at", "out", "speed", "bounces"}: a skull still falling
var bat: Sprite3D
var _bat := {}       # {"from", "to", "time"}
var sprites := []    # [{"node", "cell"}] for sprite_lighting.gd


static func wall_of(a: Dictionary) -> Vector2i:
	return a.at.cell + DIRS[a.at.side]


func build() -> void:
	for a in DungeonMap.AMBUSHES:
		if a.get("fake", "") == "skull":
			_build_niche(a)
	sync()


func _build_niche(a: Dictionary) -> void:
	var builder: Node3D = get_parent().get_parent()
	var decor := WallDecor.new()
	if decor.active():
		decor.add_alcove(builder, a.at.cell, a.at.side)
		var alcove: Dictionary = builder.alcoves.back()
		var size: Vector2 = alcove.lit_mesh.size
		niches[a.id] = {"alcove": alcove, "lit": alcove.lit_mesh, "out": alcove.out_mesh,
				"bare_lit": decor._quad(size, BARE, true), "bare_out": decor._quad(size, BARE_OUT, true)}
	var skull := _sprite(load(SKULL), SKULL_PIXEL)
	skull.visible = false
	skulls[a.id] = skull
	sprites.append({"node": skull, "cell": a.at.cell})


func _sprite(texture: Texture2D, pixel: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = texture
	s.pixel_size = pixel
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(s)
	return s


## The niches and their skulls as the run flags say (AmbushField.look, so a loaded game is right too).
func sync() -> void:
	for a in DungeonMap.AMBUSHES:
		if not skulls.has(a.id) or flying.has(a.id):
			continue
		var fallen: bool = DungeonMap.ambush_state(a) == "done" and a.get("fake", "") == "skull"
		if skulls[a.id].visible == fallen:
			continue
		_empty(a.id, fallen)
		skulls[a.id].visible = fallen
		if fallen:
			skulls[a.id].position = DungeonMap.cell_to_world(a.at.cell) + _out(a) * -0.35 + Vector3(0, SKULL_RADIUS, 0)


func _empty(id: String, bare: bool) -> void:
	if not niches.has(id):
		return
	var n: Dictionary = niches[id]
	n.alcove.lit_mesh = n.bare_lit if bare else n.lit
	n.alcove.out_mesh = n.bare_out if bare else n.out
	get_parent().get_parent().set_alcove_lit(n.alcove, n.alcove.lit)


## Out of the wall, toward the tile.
func _out(a: Dictionary) -> Vector3:
	var d: Vector2i = DIRS[a.at.side]
	return -Vector3(d.x, 0, d.y)


func _wall_point(a: Dictionary) -> Vector3:
	return DungeonMap.cell_to_world(a.at.cell) - _out(a) * (DungeonMap.TILE_SIZE / 2.0)


## The bang.
func play(a: Dictionary) -> void:
	match a.fake:
		"skull":
			if not skulls.has(a.id):
				return
			_empty(a.id, true)
			var out := _out(a)
			var along := Vector3(out.z, 0, -out.x)
			var skull: Sprite3D = skulls[a.id]
			skull.position = _wall_point(a) + out * 0.12 + along * SKULL_START.x + Vector3(0, SKULL_START.y, 0)
			skull.visible = true
			flying[a.id] = {"speed": out * SKULL_LEAP.x + Vector3(0, SKULL_LEAP.y, 0), "bounces": 0}
		"bat":
			get_parent()._throw_stones(wall_of(a))
			_loose_bat(a)
		"wall":
			if not get_parent().get_parent().break_wall(wall_of(a)):
				get_parent()._throw_stones(wall_of(a))


func _loose_bat(a: Dictionary) -> void:
	if bat != null:
		_bat_gone()
	bat = _sprite(load(BAT), BAT_PIXEL)
	bat.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bat.hframes = BAT_FRAMES
	var out := _out(a)
	var from := _wall_point(a) + out * 0.15 + Vector3(0, 1.15, 0)
	bat.position = from
	_bat = {"from": from, "to": DungeonMap.cell_to_world(DungeonMap.player_cell) + out * 0.9 + Vector3(0, 1.75, 0), "time": 0.0}
	sprites.append({"node": bat, "cell": a.at.cell})
	get_tree().call_group("audio", "play", "bat_shriek")


func _bat_gone() -> void:
	sprites = sprites.filter(func(s): return s.node != bat)
	bat.queue_free()
	bat = null


func _process(delta: float) -> void:
	for id in flying.keys():
		_fall(id, delta)
	if bat == null:
		return
	_bat.time += delta
	bat.frame = int(_bat.time * BAT_FPS) % BAT_FRAMES
	var t := clampf((_bat.time - BAT_HOVER) / (BAT_SECONDS - BAT_HOVER), 0.0, 1.0)
	bat.position = _bat.from.lerp(_bat.to, t * t) + Vector3(0, 0.05 * sin(_bat.time * 25.0), 0)
	if t >= 1.0:
		_bat_gone()
		get_tree().call_group("audio", "play_from", "bat_shriek", "behind", -12.0)


func _fall(id: String, delta: float) -> void:
	var f: Dictionary = flying[id]
	var skull: Sprite3D = skulls[id]
	f.speed.y -= GRAVITY * delta
	skull.position += f.speed * delta
	if skull.position.y > SKULL_RADIUS or f.speed.y > 0.0:
		return
	skull.position.y = SKULL_RADIUS
	f.bounces += 1
	if f.bounces == 1:
		get_tree().call_group("audio", "play", "skull_drop")
	f.speed = Vector3(f.speed.x * 0.4, -f.speed.y * BOUNCE, f.speed.z * 0.4)
	if f.bounces >= 3:
		flying.erase(id)
