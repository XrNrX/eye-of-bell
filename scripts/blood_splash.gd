extends CanvasLayer
## Red splashed over the 3D view when a crushing weapon (ItemDef.blood "crush": the mace, the war hammer, the flail, sling stones)
## lands on a monster that bleeds (MonsterDef.bleeds): four splats thrown onto the edges of the view with drips running down (the
## PixelLab VFX tool's "Blood splash on the view", art/blood/splash_sheet, 208x130 frames shown at 2x). It plays once, holds its
## last frame a moment (longer on a crit or a kill), then blinks off in steps: no alpha fade, like every effect in the game. With
## Settings.reduce_flashing it is the smaller sheet (each splat shrunk toward its corner, covering less of the view) and it goes
## without blinking. A new splash starts over the old one. Sits over the view and under the frame (layer 2, like hit_overlay.gd),
## takes no clicks; game_view.gd adds it, group "blood_splash"; Monster._bleed calls `splash`. Settings: "Blood" group of
## data/combat_feel.tres.

const FeelConfig := preload("res://scripts/combat_feel_config.gd")
const Settings := preload("res://scripts/settings.gd")
const UiLayout := preload("res://scripts/ui_layout.gd")
const SHEET := "res://art/blood/splash_sheet"
const SMALL_SHEET := "res://art/blood/splash_small_sheet"

var cfg: Resource = FeelConfig.get_config()
var canvas: Control
var sprite: Sprite2D
var showing := false     # A splash is on the view (tests read these).
var sheet_used := ""     # Which sheet the last splash played: SHEET or SMALL_SHEET.
var last_big := false
var _frames := 0
var _fps := 12.0
var _t := 0.0
var _hold := 0.0
var _blinks_left := 0
var _blink_t := 0.0
var _sheets := {}        # path -> {texture, frames, fps} or {}


func _ready() -> void:
	layer = 2
	add_to_group("blood_splash")
	canvas = Control.new()
	canvas.position = UiLayout.VIEW.position
	canvas.size = UiLayout.VIEW.size
	canvas.clip_contents = true
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.visible = false
	canvas.add_child(sprite)


## Splash the view. `big`: a crit or a kill (held longer). Returns whether it played.
func splash(big := false) -> bool:
	if not cfg.blood_enabled:
		return false
	var calm: bool = Settings.reduce_flashing
	var path := SMALL_SHEET if calm else SHEET
	var sheet := _sheet(path)
	if sheet.is_empty():
		return false
	sheet_used = path
	last_big = big
	sprite.texture = sheet.texture
	sprite.hframes = sheet.frames
	sprite.frame = 0
	var w: float = sheet.texture.get_width() / float(sheet.frames)
	var s: float = canvas.size.x / w  # The 208-pixel frame fills the 416-unit view: 2x.
	sprite.scale = Vector2(s, s)
	sprite.visible = true
	_frames = sheet.frames
	_fps = sheet.fps
	_t = 0.0
	_hold = cfg.blood_splash_big_hold if big else cfg.blood_splash_hold
	_blinks_left = 0 if calm else maxi(0, int(cfg.blood_splash_blinks))
	_blink_t = 0.0
	showing = true
	return true


func clear() -> void:
	showing = false
	sprite.visible = false


func _process(delta: float) -> void:
	if not showing:
		return
	var real: float = delta / maxf(Engine.time_scale, 0.001)  # Real time, so the hit pause doesn't freeze it.
	_t += real
	var i := int(_t * _fps)
	if i < _frames:
		sprite.frame = i
		return
	sprite.frame = _frames - 1
	if _hold > 0.0:
		_hold -= real
		return
	if _blinks_left <= 0:
		clear()
		return
	_blink_t += real  # Blink off and on, then go: each half a blood_splash_blink_time.
	var half: float = maxf(0.01, cfg.blood_splash_blink_time)
	sprite.visible = int(_blink_t / half) % 2 == 1
	if _blink_t >= half * 2.0:
		_blink_t = 0.0
		_blinks_left -= 1
		sprite.visible = true
		if _blinks_left <= 0:
			clear()


func _sheet(path: String) -> Dictionary:
	if _sheets.has(path):
		return _sheets[path]
	var entry := {}
	if ResourceLoader.exists(path + ".png") and FileAccess.file_exists(path + ".json"):
		var info = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
		if info is Dictionary:
			entry = {"texture": load(path + ".png"), "frames": int(info.frames), "fps": float(info.fps)}
	_sheets[path] = entry
	return entry
