extends CanvasLayer
## Speed lines rushing out from the middle of the 3D view toward the camera for as long as a monster's SHOUT lasts (walker.gd `_shout` calls `play(seconds)`
## through the group "shout_overlay"; the screen shake comes from CombatFeel.shake_by beside it, for the same time). Drawn in code at logical view
## pixels, in whole steps (no smooth alpha): a fresh set of tapered lines every STEP_TIME, each cycle of CYCLE steps rushing from the middle out to the
## edges and then starting over, bright for most of the roar and stepping down the bone colours as it ends.
## Reduce flashing: nothing is drawn. The lines are a code-drawn stand-in, not a PixelLab VFX sheet (listed in docs/asset_log.md placeholders).

const UiLayout := preload("res://scripts/ui_layout.gd")
const Settings := preload("res://scripts/settings.gd")

const STEP_TIME := 0.08
const CYCLE := 6          # Steps for the lines to rush from the middle out to the edges.
const MIN_STEPS := 6
const LINES := 22
const BONE_300 := Color(0.788, 0.753, 0.643)
const BONE_500 := Color(0.612, 0.573, 0.471)
const BONE_700 := Color(0.4, 0.37, 0.3)

var canvas: Control
var step := -1  # -1 = nothing showing.
var steps := 0  # How many steps the current shout has.
var _lines: Array = []  # Per step: [[from, to], ...] in canvas pixels.
var _tween: Tween
var _rng := RandomNumberGenerator.new()


class Lines extends Control:
	var owner_layer: Node
	func _draw() -> void:
		var s: int = owner_layer.step
		if s < 0:
			return
		var left: float = 1.0 - float(s) / float(maxi(1, owner_layer.steps))  # 1 at the start of the roar, 0 at the end.
		var colour: Color = owner_layer.BONE_300 if left > 0.3 else (owner_layer.BONE_500 if left > 0.12 else owner_layer.BONE_700)
		var wide: float = 5.0 if left > 0.3 else (3.0 if left > 0.12 else 2.0)
		for l in owner_layer._lines[s]:  # Each line is a thin sliver, widest at its outer end: it widens as it rushes at the lens.
			var dir: Vector2 = (l[1] - l[0]).normalized()
			var side: Vector2 = dir.orthogonal() * wide * 0.5
			draw_colored_polygon(PackedVector2Array([l[0], l[1] + side, l[1] - side]), colour)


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


## Rush the lines out for `seconds` (at least MIN_STEPS x STEP_TIME): the whole roar.
func play(seconds := 0.6) -> void:
	if Settings.reduce_flashing or canvas == null:
		return
	var centre := canvas.size * 0.5
	steps = maxi(MIN_STEPS, roundi(seconds / STEP_TIME))
	_lines.clear()
	for s in steps:
		var phase := s % CYCLE
		var out := []
		for i in LINES:
			var a := _rng.randf() * TAU
			var dir := Vector2.from_angle(a)
			var squash := Vector2(1.5, 1.0)  # The view is wider than tall: spread the lines over an ellipse.
			var r0 := 22.0 + phase * 24.0 + _rng.randf() * 16.0  # Close to the middle at first, then out toward the edges, then again.
			var len := 40.0 + phase * 14.0 + _rng.randf() * 30.0
			out.append([(centre + dir * r0 * squash).round(), (centre + dir * (r0 + len) * squash).round()])
		_lines.append(out)
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	for s in steps:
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
