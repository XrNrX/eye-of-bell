extends CanvasLayer
## Speed lines rushing out from the middle of the 3D view toward the camera: a monster's SHOUT (Monster._shout calls `play` through the group
## "shout_overlay"; the screen shake comes from CombatFeel.shake_by beside it). Drawn in code with draw_line at logical view pixels, in whole
## steps (no smooth alpha): STEPS pictures of fresh lines, each further out and longer than the last, stepping down the bone colours as it dies.
## Reduce flashing: nothing is drawn. The lines are a code-drawn stand-in, not a PixelLab VFX sheet (listed in docs/asset_log.md placeholders).

const UiLayout := preload("res://scripts/ui_layout.gd")
const Settings := preload("res://scripts/settings.gd")

const STEPS := 7
const STEP_TIME := 0.1
const LINES := 22
const COLOURS := [Color(0.788, 0.753, 0.643), Color(0.788, 0.753, 0.643), Color(0.788, 0.753, 0.643), Color(0.788, 0.753, 0.643), Color(0.612, 0.573, 0.471), Color(0.612, 0.573, 0.471), Color(0.4, 0.37, 0.3)]  # bone_300, bone_500, then a darker bone

var canvas: Control
var step := -1  # -1 = nothing showing.
var _lines: Array = []  # Per step: [[from, to], ...] in canvas pixels.
var _tween: Tween
var _rng := RandomNumberGenerator.new()


class Lines extends Control:
	var owner_layer: Node
	func _draw() -> void:
		var s: int = owner_layer.step
		if s < 0:
			return
		var wide: float = 5.0 if s < 3 else (3.0 if s < 5 else 2.0)
		for l in owner_layer._lines[s]:  # Each line is a thin sliver, widest at its outer end: it widens as it rushes at the lens.
			var dir: Vector2 = (l[1] - l[0]).normalized()
			var side: Vector2 = dir.orthogonal() * wide * 0.5
			draw_colored_polygon(PackedVector2Array([l[0], l[1] + side, l[1] - side]), owner_layer.COLOURS[s])


func _ready() -> void:
	layer = 2
	add_to_group("shout_overlay")
	canvas = Lines.new()
	canvas.owner_layer = self
	canvas.position = UiLayout.VIEW.position
	canvas.size = UiLayout.VIEW.size
	canvas.clip_contents = true
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)


## Rush the lines out for the shout (about STEPS x STEP_TIME seconds).
func play() -> void:
	if Settings.reduce_flashing or canvas == null:
		return
	var centre := canvas.size * 0.5
	_lines.clear()
	for s in STEPS:
		var out := []
		for i in LINES:
			var a := _rng.randf() * TAU
			var dir := Vector2.from_angle(a)
			var squash := Vector2(1.5, 1.0)  # The view is wider than tall: spread the lines over an ellipse.
			var r0 := 22.0 + s * 22.0 + _rng.randf() * 16.0  # Close to the middle at first, then out toward the edges.
			var len := 40.0 + s * 14.0 + _rng.randf() * 30.0
			out.append([(centre + dir * r0 * squash).round(), (centre + dir * (r0 + len) * squash).round()])
		_lines.append(out)
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	for s in STEPS:
		_tween.tween_callback(_show_step.bind(s))
		_tween.tween_interval(STEP_TIME)
	_tween.tween_callback(_show_step.bind(-1))


func _show_step(s: int) -> void:
	step = s
	canvas.queue_redraw()


func clear() -> void:
	if _tween != null:
		_tween.kill()
	_show_step(-1)
