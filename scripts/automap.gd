extends CanvasLayer
## The full-screen map (M): what the party has seen of the level (the rest under fog), inked on stained parchment inside the rusted iron frame, with a legend.
## Same art and symbols as the corner map (minimap.gd): art/ui/map_parchment.png and map_frame.png, the PixelLab icons.
## Here floors are an ink wash (a checker of dark paper pixels), walls are inked only where they border floor (so solid
## rock stays blank paper, like a hand-drawn dungeon), doors, stairs, levers and found secrets are the 16x16 symbols and
## the party is the arrow, turned to face the way it faces. Monsters, traps and ambushes are never drawn.
## M or Escape closes it. It pauses the game while open, and will not open over another screen that owns the pause
## (inventory, pause menu, end screens).

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const MapSymbols := preload("res://scripts/map_symbols.gd")
const PARCHMENT := preload("res://art/ui/map_parchment.png")
const FRAME := preload("res://art/ui/map_frame.png")

const CELL := 11                       # One map cell, in screen pixels (symbols are 16x16 and overhang 2 px); a bigger level shrinks it (cell_px).
const SHEET := preload("res://art/ui/map_sheet.png")  # 474x298: legend paper on the left, map paper on the right.
const LEGEND_W := 180                  # The left part of the sheet (the legend); the map is the rest.
const PANEL := Rect2(79, 27, 482, 306) # The framed sheet: the sheet plus the iron frame.
const BORDER := 4                      # The iron frame's thickness (as in map_frame.png).

const INK := Color("0b0a10")
const BONE_700 := Color("6b6250")
const RUST_700 := Color("4e2a1a")
const BLOOD_700 := Color("4a1418")

var icons := {}
var wash: Texture2D    # One cell of floor wash.
var cell_px := CELL    # This level's cell size: CELL, or smaller when the level would not fit the sheet (the test room).
var canvas: Control
var frame_box := StyleBoxTexture.new()  # The iron frame stretched round the whole sheet (a nine-patch of map_frame.png).
var player: Node


func _ready() -> void:
	layer = 18  # Under the pause menu (19), over the inventory and everything else.
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	icons = MapSymbols.load_icons(false)
	_fit_cells()
	frame_box.texture = FRAME
	frame_box.set_texture_margin_all(BORDER)
	frame_box.draw_center = false
	frame_box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	frame_box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	canvas = Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP  # A click on the map does nothing, not a click on the dungeon behind it.
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	canvas.draw.connect(_draw_map)
	add_child(canvas)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_M and not event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed:
		if visible:
			close()
		elif not get_tree().paused:  # Another screen owns the pause: leave it be.
			open()
		else:
			return
		get_viewport().set_input_as_handled()
	elif visible and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	get_tree().call_group("party_hud", "cancel_casting")  # No pop-up or target mode left open under the map.
	player = get_tree().get_first_node_in_group("player")
	_fit_cells()
	visible = true
	get_tree().paused = true
	get_tree().call_group("audio", "play", "ui_click")
	canvas.queue_redraw()


func close() -> void:
	visible = false
	get_tree().paused = false
	get_tree().call_group("audio", "play", "ui_click")


func _fit_cells() -> void:
	var inner := PANEL.grow(-BORDER)
	var rows: int = DungeonMap.MAP.size()
	var cols: int = DungeonMap.MAP[0].size()
	var fit := mini(int((inner.size.x - LEGEND_W - 8.0) / cols), int((inner.size.y - 8.0) / rows))
	var want := clampi(fit, 4, CELL)
	if want != cell_px or wash == null:
		cell_px = want
		wash = MapSymbols.make_wash(cell_px)


func _origin() -> Vector2:
	var rows: int = DungeonMap.MAP.size()
	var cols: int = DungeonMap.MAP[0].size()
	var inner := PANEL.grow(-BORDER)
	return Vector2(inner.position.x + LEGEND_W + (inner.size.x - LEGEND_W - cols * cell_px) / 2.0,
			inner.position.y + (inner.size.y - rows * cell_px) / 2.0)


func _draw_map() -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(640, 360)), Color(INK, 0.78))  # Dims the dungeon behind.
	canvas.draw_rect(PANEL, INK)
	canvas.draw_texture(SHEET, PANEL.position + Vector2(BORDER, BORDER))
	var rows: int = DungeonMap.MAP.size()
	var origin := _origin()
	for y in rows:
		for x in DungeonMap.MAP[y].size():
			var c := Vector2i(x, y)
			var at := origin + Vector2(x, y) * cell_px
			MapSymbols.draw_cell(canvas, c, at, cell_px, wash)
	for y in rows:
		for x in DungeonMap.MAP[y].size():
			var poi := MapSymbols.poi_for(Vector2i(x, y))
			if poi != "" and DungeonMap.explored.has(Vector2i(x, y)):
				MapSymbols.draw_poi(canvas, icons[poi], origin + Vector2(x, y) * cell_px, cell_px, false)
	for lever in DungeonMap.LEVERS:
		if not DungeonMap.explored.has(lever.cell):
			continue
		MapSymbols.draw_poi(canvas, icons["lever"], origin + Vector2(lever.cell) * cell_px, cell_px, false)
	for spot in MapSymbols.seen_camp_spots():
		MapSymbols.draw_camp_spot(canvas, origin + Vector2(spot) * cell_px, cell_px)
	for spot in DungeonMap.remains_searched:
		MapSymbols.draw_searched(canvas, origin + Vector2(spot) * cell_px, cell_px)
	for key in DungeonMap.sconce_seen:  # Wall sconces the party has seen, lit or dark.
		if DungeonMap.explored.has(Vector2i(key.x, key.y)):
			MapSymbols.draw_sconce(canvas, origin + Vector2(key.x, key.y) * cell_px, cell_px, key.z, DungeonMap.sconce_state.get(key, DungeonMap.SCONCE_LIT))
	if player != null:  # The party: a small arrow in its cell, turned to face the way it faces.
		MapSymbols.draw_arrow(canvas, origin + Vector2(player.cell) * cell_px, cell_px, player.facing)
	canvas.draw_style_box(frame_box, PANEL)
	_draw_legend()


func _draw_legend() -> void:
	var font := canvas.get_theme_default_font()
	var x := PANEL.position.x + BORDER + 24.0
	var y := PANEL.position.y + BORDER + 26.0
	_text(font, "LEGEND", Vector2(x, y), BLOOD_700)
	y += 12.0
	canvas.draw_rect(Rect2(x, y, 132, 1), INK)
	y += 10.0
	var rows := [
		["arrow", "YOU"], ["door_closed", "DOOR"], ["door_open", "OPEN DOOR"], ["door_locked", "LOCKED"],
		["portcullis_closed", "GATE"], ["stairs", "STAIRS"], ["lever", "LEVER"], ["secret", "SECRET FOUND"], ["camp", "CAMP SPOT"], ["searched", "SEARCHED"],
	]
	for row in rows:
		var kind: String = row[0]
		if kind.begins_with("door_") or kind.begins_with("portcullis"):
			# Doors are drawn in code: a 16 px sample, a passage running up the page with a wall line each side.
			canvas.draw_rect(Rect2(x, y, 2, 16), INK)
			canvas.draw_rect(Rect2(x + 14, y, 2, 16), INK)
			MapSymbols.draw_door(canvas, Vector2(x, y), 16, kind, false)
		elif kind == "arrow":
			MapSymbols.draw_arrow(canvas, Vector2(x, y), 16, 0)
		elif kind == "camp":
			MapSymbols.draw_camp_spot(canvas, Vector2(x, y), 16)
		elif kind == "searched":
			MapSymbols.draw_searched(canvas, Vector2(x, y), 16)
		else:
			canvas.draw_texture(icons[kind], Vector2(x, y))
		_text(font, row[1], Vector2(x + 24, y + 12), INK)
		y += 18.0
	canvas.draw_rect(Rect2(x + 6, y + 2, 2, 12), INK)
	_text(font, "WALL", Vector2(x + 24, y + 12), INK)
	y += 18.0
	canvas.draw_texture(wash, Vector2(x + 2, y + 2))
	_text(font, "EXPLORED", Vector2(x + 24, y + 12), INK)
	y += 26.0
	_text(font, "M OR ESC", Vector2(x, y), BLOOD_700)
	_text(font, "CLOSES", Vector2(x, y + 12), BLOOD_700)


func _text(font: Font, s: String, at: Vector2, colour: Color) -> void:
	canvas.draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, colour)
