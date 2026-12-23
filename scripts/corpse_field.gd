extends Node3D
## What slain monsters leave behind: a node in the dungeon ("Corpses", made by dungeon_builder.gd, group "corpses", `Dungeon.corpses`).
## Called corpses, never remains (those are the fallen adventurers of roadmap 7j).
##
## A monster whose MonsterDef has `leaves_corpse` leaves one on its tile when it dies (Monster._die calls `leave`), a low heap
## (`corpse_picture`: art/monsters/corpses/<name>.png) that lies there `SECONDS` and crumbles. Tier CRUMBLE_TIER and above crumble at
## once and leave nothing. A corpse never blocks, is on no map, and is not saved: a loaded game has none, and a full rest clears them (Camp calls `clear`).
## Several may lie on one tile (the newest on top), each with its own time.
## The Necromancer uses them up with `take` (Raise Dead, Bone Armour: Party "The dead").
## News: GameEvents.corpse_left(def, cell) and corpse_gone(def, cell, used).

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Events := preload("res://scripts/game_events.gd")

const SECONDS := 45.0
const CRUMBLE_TIER := 3
const PICTURE := "res://art/monsters/corpses/%s.png"
const PIXEL := 0.008        # World units an art pixel: the 128 px heap is about half a tile wide.
const SHOW_AFTER := 0.5     # The monster is still going down until then.
const SINK_TIME := 0.9      # Its last moments: it sinks away in SINK_STEPS hard steps, never a fade.
const SINK_STEPS := 3
const BEHIND := 0.12        # Pushed this far from the eye, so a floor item is always drawn in front...
const BESIDE := 0.38         # ...and this far aside when one lies there.

var piles := {}   # Vector2i -> [{"def", "left", "age"}], the newest last. No empty lists.
var sprites := {} # Vector2i -> Sprite3D (sprite_lighting.gd tints them)
var seconds := SECONDS  # How long a corpse lies.


func _ready() -> void:
	add_to_group("corpses")


## This kind of monster died here. Returns whether it left a corpse.
func leave(def: Resource, cell: Vector2i) -> bool:
	if not def.leaves_corpse or def.tier >= CRUMBLE_TIER or DungeonMap.is_wall(cell):
		return false
	if not piles.has(cell):
		piles[cell] = []
	var party := get_tree().get_first_node_in_group("party")
	var longer: float = party.party_perk_value("corpse_longer") if party != null else 0.0  # Keepsakes.
	piles[cell].append({"def": def, "left": seconds * (1.0 + longer), "age": 0.0})
	_show(cell)
	Events.send(get_tree(), "corpse_left", [def, cell])
	return true


## The MonsterDef of the newest corpse on this tile, or null.
func corpse_at(cell: Vector2i) -> Resource:
	return piles[cell].back().def if piles.has(cell) else null


## Use up the newest corpse on this tile. Returns its MonsterDef, or null if there is none.
func take(cell: Vector2i) -> Resource:
	if not piles.has(cell):
		return null
	var def: Resource = piles[cell].back().def
	_remove(cell, piles[cell].size() - 1, true)
	return def


## Every corpse crumbles now.
func clear() -> void:
	for cell in piles.keys():
		while piles.has(cell):
			_remove(cell, 0, false)


func _process(delta: float) -> void:
	for cell in piles.keys():
		for i in range(piles[cell].size() - 1, -1, -1):
			var c: Dictionary = piles[cell][i]
			c.left -= delta
			c.age += delta
			if c.left <= 0.0:
				_remove(cell, i, false)
		if piles.has(cell):
			_place(cell)


func _remove(cell: Vector2i, index: int, used: bool) -> void:
	var def: Resource = piles[cell][index].def
	piles[cell].remove_at(index)
	if piles[cell].is_empty():
		piles.erase(cell)
		sprites[cell].queue_free()
		sprites.erase(cell)
	else:
		_show(cell)
	Events.send(get_tree(), "corpse_gone", [def, cell, used])


## The heap for the newest corpse on this tile.
func _show(cell: Vector2i) -> void:
	if not sprites.has(cell):
		var sprite := Sprite3D.new()
		sprite.pixel_size = PIXEL
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sprite.shaded = false  # Tinted by the light that reaches it (sprite_lighting.gd).
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sprite)
		sprites[cell] = sprite
	var path: String = PICTURE % piles[cell].back().def.corpse_picture
	sprites[cell].texture = load(path) if ResourceLoader.exists(path) else null
	_place(cell)


## Standing on the floor, behind and beside any floor item; hidden under the party's own feet and while its monster is still falling.
func _place(cell: Vector2i) -> void:
	var sprite: Sprite3D = sprites[cell]
	var top: Dictionary = piles[cell].back()
	sprite.visible = DungeonMap.player_cell != cell and (top.age >= SHOW_AFTER or piles[cell].size() > 1)
	if sprite.texture == null:
		return
	var share := 1.0 if top.left >= SINK_TIME or piles[cell].size() > 1 else ceilf(top.left / SINK_TIME * SINK_STEPS) / (SINK_STEPS + 1)
	sprite.scale.y = maxf(share, 0.05)
	var at := DungeonMap.cell_to_world(cell)
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var away := at - camera.global_position
		away.y = 0.0
		if away.length() > 0.01:
			away = away.normalized()
			var dungeon := get_parent()
			var item: bool = dungeon != null and dungeon.has_method("item_at") and dungeon.item_at(cell) != null
			at += away * BEHIND + (away.cross(Vector3.UP) * BESIDE if item else Vector3.ZERO)
	sprite.position = at + Vector3(0, sprite.texture.get_height() * PIXEL * 0.5 * sprite.scale.y, 0)
