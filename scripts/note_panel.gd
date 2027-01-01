extends PanelContainer
## A note found on a body (remains_field.gd): a torn piece of parchment in the middle of the view, through the pop-up layer.
## Esc or any click puts it away; it goes by itself if the party moves or turns. The game does not wait for the reader.

const PAPER := preload("res://art/ui/note.png")  # tools/art/gen_remains.py
const EDGE := 14                   # The torn rim of the picture, which never tiles.
const WIDTH := 316.0              # Room for 33 letters a line.
const INK := Color("0b0a10")

var player: Node
var from_cell: Vector2i
var from_facing := 0
var label: Label


func setup(a_player: Node, text: String) -> void:
	player = a_player
	from_cell = player.cell
	from_facing = player.facing
	add_to_group("note_panel")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var box := StyleBoxTexture.new()
	box.texture = PAPER
	box.set_texture_margin_all(EDGE)
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.set_content_margin_all(EDGE + 4)
	add_theme_stylebox_override("panel", box)
	custom_minimum_size.x = WIDTH
	label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WIDTH - 2 * (EDGE + 4)
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_color", INK)
	label.add_theme_constant_override("line_spacing", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)


func close() -> void:
	if not is_queued_for_deletion():
		queue_free()


func _process(_delta: float) -> void:
	if player.cell != from_cell or int(player.facing) != from_facing:
		close()


## Used up here, so the pause menu and the world click do not act too.
func _input(event: InputEvent) -> void:
	if is_queued_for_deletion():
		return
	if (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE) or (event is InputEventMouseButton and event.pressed):
		close()
		get_viewport().set_input_as_handled()
