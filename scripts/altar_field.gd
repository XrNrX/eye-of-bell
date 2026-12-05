extends Node3D
## The offering altars on the level (roadmap 7e.5; DungeonMap.ALTARS): a stone altar on a floor tile. It is solid like a brazier
## (DungeonMap.is_altar): nobody walks onto it and no trap is set there, though sight and missiles pass over it.
## This node only SHOWS them. What an altar takes is DungeonMap.altar_takes, what lies on it is the tile's floor pile
## (dungeon_builder.gd, so it is saved with the piles and the `item_on_altar` puzzle condition reads it), and the click is in player.gd.
## A child of the dungeon ("Altars"), made by dungeon_builder.gd. Art: art/altar/ (tools/art/gen_altar.py, a placeholder).

const DungeonMap := preload("res://scripts/dungeon_map.gd")

const ART := "res://art/altar/altar.png"
const PIXEL := 0.016      # World units per art pixel.
const PROP_BACK := 0.09   # Drawn this far behind the tile's middle, so the offering lies in front of it.

var altars := {}  # Cell -> Sprite3D


func _ready() -> void:
	if DungeonMap.ALTARS.is_empty():
		return
	var texture: Texture2D = load(ART)
	for entry in DungeonMap.ALTARS:
		var s := Sprite3D.new()
		s.texture = texture
		s.pixel_size = PIXEL
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.shaded = false  # Tinted by the light that reaches it (sprite_lighting.gd).
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.position = DungeonMap.cell_to_world(entry.cell) + Vector3(0, texture.get_height() * PIXEL / 2.0, 0)
		add_child(s)
		altars[entry.cell] = s


## Keep each altar a little behind its tile's middle, whichever side the camera is on.
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for cell in altars:
		var at := DungeonMap.cell_to_world(cell)
		var away := at - camera.global_position
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3.ZERO
		var s: Sprite3D = altars[cell]
		s.position = Vector3(at.x, s.position.y, at.z) + away * PROP_BACK
