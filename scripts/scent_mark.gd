extends CanvasLayer
## The small paw at the top of the 3D view while a tracker (the Ranger) smells a monster: Party.scent says where. One in the middle
## for ahead, and with Keen nose one to each side of it, turned that way. A still picture, on or off: nothing fades or blinks.
## Over the view and under the frame; it sits below the front monster's name strip and a boss's bar (enemy_bars.gd).

const UiLayout := preload("res://scripts/ui_layout.gd")

const PAW := "res://art/ui/paw.png"  # 32x32, shown at 16 units: 1:1 at 1280x720 (tools/art/gen_ui_hd.py).
const SIZE := 16.0
const TOP := 36.0  # Below the top of the view: clear of the wooden frame and the name strip.
const APART := 20.0
const SIDES := {"left": -1, "ahead": 0, "right": 1}

var paws := {}  # side -> TextureRect


func _ready() -> void:
	layer = 2
	add_to_group("scent_mark")
	for side in SIDES:
		var paw := TextureRect.new()
		paw.texture = load(PAW)
		paw.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		paw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		paw.stretch_mode = TextureRect.STRETCH_SCALE
		paw.size = Vector2(SIZE, SIZE)
		paw.pivot_offset = paw.size / 2.0
		paw.rotation = SIDES[side] * PI / 2.0
		paw.position = Vector2(UiLayout.VIEW.get_center().x - SIZE / 2.0 + SIDES[side] * APART, UiLayout.VIEW.position.y + TOP)
		paw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		paw.visible = false
		add_child(paw)
		paws[side] = paw


func _process(_delta: float) -> void:
	var party := get_tree().get_first_node_in_group("party")
	for side in paws:
		paws[side].visible = party != null and party.scent.has(side)
