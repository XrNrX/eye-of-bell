extends RefCounted
## THE LEVEL-UP WINDOW'S PIXELLAB PIECES (art from tools/art/gen_level_up.py, logged in docs/asset_log.md): the small stat icons,
## the stone + and - tiles and the stone plate the text buttons stretch. Shared by the level-up page and the points page.
## The art is drawn at twice the UI's pixel density (a 20 px icon in a 10-unit box), so it lands 1:1 at 1280x720.

const STATS := "res://art/ui/level_up/stats/%s.png"  # hp, mana, attack, defence and the six scores, by lower-case name.
const PLUS := "res://art/ui/level_up/plus.png"
const MINUS := "res://art/ui/level_up/minus.png"
const PLATE := "res://art/ui/level_up/plate.png"
const PLATE_MARGIN := 8    # The plate's rim, in art pixels, kept whole when it stretches.
const HOVER := Color(1.25, 1.15, 0.95)   # A step brighter and warmer under the mouse (torchlight), never a new colour.
const PRESSED := Color(0.8, 0.75, 0.7)
const DISABLED := Color(0.55, 0.55, 0.6)


## A 10x10 icon for a stat ("HP", "Attack", "Strength"...), or null when there is no art for it.
static func stat_icon(stat_name: String, box := 10.0) -> TextureRect:  # box 20: the 20 px art doubled.
	var path := STATS % stat_name.to_lower().replace(" ", "_")
	if not ResourceLoader.exists(path):
		return null
	var icon := TextureRect.new()
	icon.texture = load(path)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_SCALE
	icon.custom_minimum_size = Vector2(box, box)
	icon.size = Vector2(box, box)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


## Dress a button in the PixelLab art: "+" and "-" become the stone tiles (12x12), anything else sits on the stone plate.
## The art is a child drawn behind the text and tinted from the button's state, so the button keeps working as before.
static func dress(b: Button) -> void:
	var tile := b.text == "+" or b.text == "-"
	var path := (PLUS if b.text == "+" else MINUS) if tile else PLATE
	if not ResourceLoader.exists(path):
		return
	var art: Control
	if tile:
		var rect := TextureRect.new()
		rect.texture = load(path)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		art = rect
		b.text = ""
		b.custom_minimum_size = Vector2(12, 12)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	else:
		var patch := NinePatchRect.new()  # Drawn at twice the size and scaled by half, so the rim stays crisp and 1:1.
		patch.texture = load(path)
		patch.patch_margin_left = PLATE_MARGIN
		patch.patch_margin_right = PLATE_MARGIN
		patch.patch_margin_top = PLATE_MARGIN
		patch.patch_margin_bottom = PLATE_MARGIN
		patch.scale = Vector2(0.5, 0.5)
		art = patch
	art.name = "Art"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.show_behind_parent = true
	b.add_child(art)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var fit := func() -> void:
		art.size = b.size if tile else b.size * 2.0
		art.modulate = DISABLED if b.disabled else (PRESSED if b.is_pressed() else (HOVER if b.is_hovered() else Color.WHITE))
	b.resized.connect(fit)
	b.draw.connect(fit)  # A button redraws whenever it is hovered, pressed or disabled.
	fit.call()
