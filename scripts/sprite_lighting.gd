extends Node
## Monsters and floor items are lit by the light that really reaches them (the dark: docs/combat_design.md "Light and darkness").
## They stay unshaded sprites, because Godot lights a billboard sprite from behind (its normal faces away from the camera), so a
## skeleton in front of a torch-bearing party came out a silhouette lit by the wall torch beyond it. Instead this node tints each
## sprite every frame: a cold floor of light (LightConfig.sprite_min_light, the eyes adjusted to the dark, so a silhouette always
## reads), plus each light in range whose tile can see the sprite's tile (walls and closed doors block it, as the real shadows do):
## light_color x light_energy x (1 - distance / range) ^ omni_attenuation, times sprite_light_gain. A light counts if it is in the
## group "sprite_lights": the party's light, the wall torches, lights burning on the floor and the spells' flipbook lights.
## A child of the dungeon, made by dungeon_builder.gd ("SpriteLighting"). Monsters get it through Monster.set_light (their status
## tint, e.g. held blue, is kept on top); floor piles, armed traps and levers directly.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const LightConfig := preload("res://scripts/light_config.gd")

var cfg: Resource = LightConfig.get_config()


func _process(_delta: float) -> void:
	var dungeon := get_parent()
	var lights := gather_lights()
	for m in get_tree().get_nodes_in_group("monsters"):
		if m.sprite != null:
			m.set_light(light_at(m.sprite.global_position, m.cell, lights))
	for cell in dungeon.items:
		var sprite: Node3D = dungeon.items[cell].sprite
		var top_def: Resource = dungeon.items[cell].pile.back().def
		var picture: Texture2D = top_def.floor_texture(dungeon.items[cell].pile.back().count)  # Part of a stack may have been taken: one left looks like one.
		if sprite.texture != picture:
			sprite.texture = picture
		sprite.modulate = light_at(sprite.global_position, cell, lights) * top_def.glow_tint  # (A glowing item's tint: ItemDef.glow_tint.)
	if dungeon.get("braziers") != null:
		for cell in dungeon.braziers.braziers:
			var bowl: Node3D = dungeon.braziers.braziers[cell].prop
			bowl.modulate = light_at(bowl.global_position, cell, lights)
	if dungeon.get("altars") != null:
		for cell in dungeon.altars.altars:
			var altar: Node3D = dungeon.altars.altars[cell]
			altar.modulate = light_at(altar.global_position, cell, lights)
	if dungeon.get("remains") != null:
		for b in dungeon.remains.bodies:
			b.sprite.modulate = light_at(b.sprite.global_position, b.cell, lights)
	if dungeon.get("seal_show") != null:
		for cell in dungeon.seal_show.chests:
			var chest: Node3D = dungeon.seal_show.chests[cell].sprite
			chest.modulate = light_at(chest.global_position + Vector3(0, 0.3, 0), cell, lights)
	if dungeon.get("traps") != null:
		for cell in dungeon.traps.armed:
			var s: Node3D = dungeon.traps.armed[cell].sprite
			s.modulate = light_at(s.global_position, cell, lights)
	if dungeon.get("corpses") != null:
		for cell in dungeon.corpses.sprites:
			var heap: Node3D = dungeon.corpses.sprites[cell]
			heap.modulate = light_at(heap.global_position, cell, lights)
	if dungeon.get("ambushes") != null and dungeon.ambushes.fakes != null:
		for s in dungeon.ambushes.fakes.sprites:  # A fake-out's skull and bat.
			s.node.modulate = light_at(s.node.global_position, s.cell, lights)
	for key in dungeon.levers:
		var lever: Node3D = dungeon.levers[key]
		lever.modulate = light_at(lever.global_position, Vector2i(key.x, key.y), lights)


## Every light that is shining now, as light_at wants them.
func gather_lights() -> Array:
	var lights := []
	for l in get_tree().get_nodes_in_group("sprite_lights"):
		if l is OmniLight3D and l.is_visible_in_tree() and l.light_energy > 0.0:
			var at: Vector3 = l.global_position
			lights.append({"pos": at, "cell": cell_of(at), "range": l.omni_range, "att": l.omni_attenuation, "colour": l.light_color * l.light_energy})
	return lights


## The tint for a sprite at `pos` standing on `cell`: the cold floor plus every light that reaches it, each channel at most 1.
func light_at(pos: Vector3, cell: Vector2i, lights: Array) -> Color:
	var c: Color = cfg.ambient_color.lerp(Color.WHITE, 0.5) * cfg.sprite_min_light  # Cold, but not as blue as the ambient itself.
	for l in lights:
		var d := pos.distance_to(l.pos)
		if d >= l.range:
			continue
		if l.cell != cell and not DungeonMap.has_line_of_sight(l.cell, cell):
			continue
		c += l.colour * pow(1.0 - d / l.range, l.att) * cfg.sprite_light_gain
	return Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0))


## The tile a world position is on.
static func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / DungeonMap.TILE_SIZE), roundi(pos.z / DungeonMap.TILE_SIZE))
