extends Control
## The main menu's GAUNTLET page (debug builds only): a new run, a camp's own save loaded again, or a fresh party already levelled for a camp.
## A new run and a fresh start go through the party screen, so any party can be tried. Also makes the report page the stairs show.

signal closed

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const StonePanel := preload("res://scripts/stone_panel.gd")
const Gauntlet := preload("res://scripts/debug/gauntlet.gd")
const Config := preload("res://scripts/debug/gauntlet_config.gd")
const PARTY_SCENE := "res://scenes/party_screen.tscn"
const MENU_SCENE := "res://scenes/main_menu.tscn"
const TORCH_300 := Color("f5cf80")
const BONE_300 := Color("c9c0a4")
const INK := Color("0b0a10")

var perks_button: Button
var status: Label
var rows := []    # [{"start": Button, "load": Button}] by camp


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", StonePanel.make())
	panel.position = Vector2(80, 40)
	panel.size = Vector2(480, 288)
	add_child(panel)
	_text(panel, "THE GAUNTLET", Vector2(0, 14), 480, TORCH_300, 16)
	_text(panel, "Six zones, with a camp between each.", Vector2(0, 38), 480, BONE_300)
	var first := _button(panel, "NEW RUN, LEVEL 1", Rect2(20, 56, 440, 24), start.bind(0))
	for camp in range(1, 6):
		var y := 58 + camp * 28
		var row := {"start": _button(panel, "CAMP %d, LEVEL %d" % [camp, Config.CAMP_LEVELS[camp - 1]], Rect2(20, y, 216, 24), start.bind(camp)),
				"load": _button(panel, _saved(camp), Rect2(244, y, 216, 24), load_camp.bind(camp))}
		row.start.tooltip_text = "A party already levelled and equipped."
		row.load.tooltip_text = "The save made on arrival, before any level was taken."
		row.load.disabled = not SaveGame.has_save(Config.camp_file(camp))
		rows.append(row)
	perks_button = _button(panel, "", Rect2(20, 228, 440, 24), swap_perks)
	perks_button.tooltip_text = "Which perks a party started at a camp already has."
	_button(panel, "BACK", Rect2(20, 256, 440, 22), func(): closed.emit())
	status = _text(panel, "", Vector2(0, 276), 480, TORCH_300)
	_show_perks()
	first.grab_focus()


func _saved(camp: int) -> String:
	var file := Config.camp_file(camp)
	if not FileAccess.file_exists(file):
		return "NO SAVE YET"
	var when := Time.get_datetime_dict_from_unix_time(int(FileAccess.get_modified_time(file)) + int(Time.get_time_zone_from_system().bias) * 60)
	return "LOAD SAVE %02d/%02d %02d:%02d" % [when.day, when.month, when.hour, when.minute]


func swap_perks() -> void:
	Gauntlet.second_perks = not Gauntlet.second_perks
	_show_perks()


func _show_perks() -> void:
	perks_button.text = "EARLIER PERKS: %s OF EACH PAIR" % ("SECOND" if Gauntlet.second_perks else "FIRST")


func start(camp: int) -> void:
	Gauntlet.start_camp = camp
	Gauntlet.carried = {}
	DungeonMap.use_level(DungeonMap.GAUNTLET_PATH)
	get_tree().change_scene_to_file(PARTY_SCENE)


func load_camp(camp: int) -> void:
	Gauntlet.start_camp = 0
	var error := SaveGame.load_game(get_tree(), Config.camp_file(camp))
	if error != "":
		status.text = error


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


static func _text(parent: Node, text: String, at: Vector2, width: float, colour: Color, font_size := 8) -> Label:
	var out := Label.new()
	out.text = text
	out.position = at
	out.add_theme_font_size_override("font_size", font_size)
	out.add_theme_color_override("font_color", colour)
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(out)
	out.size = Vector2(width, font_size)
	return out


static func _button(parent: Node, text: String, rect: Rect2, action: Callable) -> Button:
	var out := Button.new()
	out.text = text
	out.add_theme_font_size_override("font_size", 8)
	parent.add_child(out)
	out.position = rect.position
	out.size = rect.size
	out.pressed.connect(action)
	return out


## The report, over the end screen (layers 20 and 21), scrolled with the wheel.
static func report_page(text: String, file: String) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 22
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var dark := ColorRect.new()
	dark.color = INK
	dark.size = Vector2(640, 360)
	layer.add_child(dark)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", StonePanel.make())
	panel.position = Vector2(8, 8)
	panel.size = Vector2(624, 344)
	layer.add_child(panel)
	_text(panel, "THE GAUNTLET: REPORT", Vector2(0, 14), 624, TORCH_300, 16)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(16, 38)
	scroll.size = Vector2(592, 250)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var words := Label.new()
	words.text = text
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_font_size_override("font_size", 8)
	words.add_theme_constant_override("line_spacing", 3)
	words.add_theme_color_override("font_color", BONE_300)
	scroll.add_child(words)
	var where := _text(panel, "Saved as " + file.get_file(), Vector2(16, 294), 592, BONE_300)
	where.tooltip_text = file
	where.mouse_filter = Control.MOUSE_FILTER_PASS
	_button(panel, "OPEN FOLDER", Rect2(100, 310, 200, 24), func(): OS.shell_show_in_file_manager(file))
	_button(panel, "MAIN MENU", Rect2(324, 310, 200, 24), func():
		layer.get_tree().paused = false
		layer.get_tree().change_scene_to_file(MENU_SCENE))
	return layer
