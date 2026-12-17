extends CanvasLayer
## Three small icon buttons at the right end of the message log, beside the movement arrows: quick save, quick load and the campfire.
##
##     [save]   F5 / K     Game saved.
##     [load]   L          loads the save (the same path the key and the menu use)
##     [camp]   a Hearth Coal from anywhere in the party's packs, as using the item does; greyed while the party carries none
##
## Each does exactly what the key or the item does, through the same functions (SaveManager, Party.use_hearth_coal), so every refusal
## ("Can't save right now.", "The party is already at camp.", a monster too close) comes from the one place that owns the rule.
## Talks to the rest through groups, so deleting this node just removes the buttons.

const UiLayout := preload("res://scripts/ui_layout.gd")

const BUTTON := 22.0
const GAP := 2.0
const DIM := Color(0.45, 0.45, 0.45, 1.0)   # A campfire button with no Hearth Coal to use.
# [id, art name, tooltip]
const LAYOUT := [
	["save", "save", "Quick save (F5)"],
	["load", "load", "Quick load (L)"],
	["camp", "camp", "Make camp: uses a Hearth Coal"],
]

var buttons := {}  # id -> TextureButton


func _ready() -> void:
	layer = 6
	var well := UiLayout.LOG
	var column_height := LAYOUT.size() * BUTTON + (LAYOUT.size() - 1) * GAP
	var origin := Vector2(well.end.x - BUTTON - 4.0, well.position.y + floorf((well.size.y - column_height) / 2.0))
	for i in LAYOUT.size():
		var id: String = LAYOUT[i][0]
		var b := TextureButton.new()
		b.texture_normal = _art(LAYOUT[i][1], "")
		b.texture_pressed = _art(LAYOUT[i][1], "_pressed")
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_SCALE
		b.custom_minimum_size = Vector2(BUTTON, BUTTON)
		b.size = Vector2(BUTTON, BUTTON)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		b.focus_mode = Control.FOCUS_NONE
		b.position = origin + Vector2(0.0, i * (BUTTON + GAP))
		b.tooltip_text = LAYOUT[i][2]
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(press.bind(id))
		add_child(b)
		buttons[id] = b


func _art(name: String, suffix: String) -> Texture2D:
	var path := "res://art/ui/quick_%s%s.png" % [name, suffix]
	return load(path) if ResourceLoader.exists(path) else null


## What a button does. Public so tests can press one.
func press(id: String) -> void:
	match id:
		"save":
			get_tree().call_group("save_manager", "save_game")
		"load":
			get_tree().call_group("save_manager", "load_game")
		"camp":
			var party := get_tree().get_first_node_in_group("party")
			if party != null:
				party.use_hearth_coal()


func _process(_delta: float) -> void:
	# The campfire is grey while the party has no Hearth Coal (a click then just says so).
	var party := get_tree().get_first_node_in_group("party")
	var have: bool = party != null and party.hearth_coal_count() > 0
	buttons["camp"].self_modulate = Color.WHITE if have else DIM
