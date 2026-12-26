extends CanvasLayer
## The two parts of an ambush that belong to the screen, not the dungeon (ambush_field.gd): it swallows every key and click while the
## build-up runs, and shows the burst's flash over the 3D view. Above every HUD layer for the input's sake; game_view.gd adds it.
## The flash is a PLACEHOLDER (drawn in code, not a PixelLab effect; docs/asset_log.md). It steps, it never fades smoothly.

const Settings := preload("res://scripts/settings.gd")
const UiLayout := preload("res://scripts/ui_layout.gd")
const STEPS := [0.85, 0.5, 0.2]

var flash_rect: ColorRect
var left := 0.0
var total := 0.0


func _ready() -> void:
	layer = 2  # Over the view, under the frame.
	add_to_group("ambush_overlay")
	flash_rect = ColorRect.new()
	flash_rect.position = UiLayout.VIEW.position
	flash_rect.size = UiLayout.VIEW.size
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.visible = false
	add_child(flash_rect)


func flash(seconds: float) -> void:
	if Settings.reduce_flashing or seconds <= 0.0:
		return
	total = seconds
	left = seconds
	flash_rect.visible = true
	_step()


func _process(delta: float) -> void:
	if left > 0.0:
		left -= delta
		flash_rect.visible = left > 0.0
		_step()


func _step() -> void:
	flash_rect.color = Color(0.78, 0.76, 0.69, STEPS[clampi(int((1.0 - left / total) * STEPS.size()), 0, STEPS.size() - 1)])


## Presses only: a button already down must still see its release. Alt+Enter (the display mode) gets through.
func _input(event: InputEvent) -> void:
	var press: bool = (event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed and not event.alt_pressed)
	if press and get_tree().get_nodes_in_group("ambushes").any(func(a): return a.pending()):
		get_viewport().set_input_as_handled()
