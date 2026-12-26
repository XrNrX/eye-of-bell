extends RefCounted
## Weapon quality (docs/combat_design.md "Weapon quality"; the numbers were agreed on the combat design page). Called quality because
## monsters already have tiers. A quality belongs to one item lying in the world, not to a file: `make(def, "fine")` gives a run-time
## copy of the shared ItemDef with its quality, effect and curse on it (one copy per combination, kept in `_made`), and an ItemStack holds
## that like any other def. So names, icons, tooltips, stacking and every blow follow by themselves. Saves store the base item's file and
## the three words (save_data.gd); a save without them is Plain.
##
## Quality moves DAMAGE only (`scale`), worked out on the whole blow, Strength included: never attack speed, to hit or who may use it.
## An enchanted item does a Fine one's damage and has one effect; a cursed one does a step more and has one drawback.
## Nothing here preloads item_def.gd (which preloads this), so its types are compared by number.

const WEAPON := 0   # ItemDef.Type.WEAPON
const FOCUS := 4    # ItemDef.Type.FOCUS
const CHARM := 11   # ItemDef.Type.CHARM

const QUALITIES := ["rusted", "", "fine", "enchanted"]  # "" is Plain, which is never named.
const STEP := {"rusted": -1, "": 0, "fine": 1, "enchanted": 1}
const SHARE := {-1: -0.15, 0: 0.0, 1: 0.10, 2: 0.20}    # Step -> the share of the average blow.

const WEAPON_EFFECTS := ["burning", "keen", "chilling", "thirsty"]
const CURSES := ["baleful", "grasping", "stifling"]

const BURN_CHANCE := 0.2      # Burning: this share of landed blows...
const BURN_MORE := 0.5        # ...does this much more, as fire.
const KEEN_CRIT := 10         # Keen: points of crit chance...
const KEEN_CAP := 50          # ...and the cap while it is in hand (CombatRules.CRIT_CAP is 40).
const CHILL_CHANCE := 0.2
const CHILL_SECONDS := 3.0
const THIRST_CHANCE := 1.0 / 3.0
const THIRST_SHARE := 0.1     # Thirsty: this share of the blow comes back as HP, at least 1.
const THRIFT_CHANCE := 0.2    # Thrifty (books and symbols): this share of casts cost no mana.
const BALEFUL_DEFENCE := 2
const GRASP_SHARE := 0.05     # Grasping: this share of the holder's full HP for each kill, never the last point.
const STIFLE_SHARE := 0.25    # Stifling: healing on the holder is this much less (not a rest, nor being raised).

const EFFECT_TEXT := {
	"burning": "One blow in five flares: half as much again, as fire.",
	"keen": "+10% crit, up to 50%.",
	"chilling": "One blow in five slows for 3 s.",
	"thirsty": "One blow in three heals a tenth of it.",
	"thrifty": "One cast in five costs no mana.",
}
const CURSE_TEXT := {
	"baleful": "-2 defence while held.",
	"grasping": "Each kill costs the holder a little HP.",
	"stifling": "Healing on the holder does a quarter less.",
}

static var _made := {}  # "file|quality|effect|curse" -> the copy.


## Can this kind of item have a quality at all? Not legendaries (each is made by hand), nor what comes in stacks (darts, arrows, stones).
static func takes(def: Resource) -> bool:
	return def != null and not def.legendary and def.max_stack <= 1 and def.type in [WEAPON, FOCUS, CHARM]


static func effects_for(def: Resource) -> Array:
	return WEAPON_EFFECTS if def.type == WEAPON else ["thrifty"] if def.type == FOCUS else ["keen"]


## `def` with this quality: the shared item itself when it is Plain and uncursed, or when it can't have one (an unknown word counts as
## Plain; an enchanted item with no fitting effect gets its kind's first).
static func make(def: Resource, quality := "", effect := "", curse := "") -> Resource:
	if def == null:
		return null
	var base: Resource = def.base_def if def.base_def != null else def
	if not takes(base):
		return base
	if not quality in QUALITIES or (quality == "rusted" and base.type == CHARM):  # (A worn charm would be worse than an empty hand.)
		quality = ""
	if quality != "enchanted":
		effect = ""
	elif not effect in effects_for(base):
		effect = effects_for(base)[0]
	if not curse in CURSES:
		curse = ""
	if quality == "" and curse == "":
		return base
	var key := "%s|%s|%s|%s" % [base.resource_path if base.resource_path != "" else str(base.get_instance_id()), quality, effect, curse]
	if _made.has(key):
		return _made[key]
	var out: Resource = base.duplicate()
	out.base_def = base
	out.quality = quality
	out.effect = effect
	out.curse = curse
	out.quality_step = STEP[quality] + (1 if curse != "" else 0)
	out.display_name = name_for(base, quality, effect, curse)
	_made[key] = out
	return out


## The item a level entry, a puzzle's reward or a saved stack describes: its `def` file with the optional quality, effect and curse.
static func from_data(data: Dictionary) -> Resource:
	return make(load(data.def), str(data.get("quality", "")), str(data.get("effect", "")), str(data.get("curse", "")))


## "Rusted Mace", "Worn Bow", "Fine Mace", "Keen Mace", "Cursed Keen Mace".
static func name_for(base: Resource, quality: String, effect: String, curse: String) -> String:
	var words := []
	if curse != "":
		words.append("Cursed")
	match quality:
		"rusted": words.append(base.worn_word)
		"fine": words.append("Fine")
		"enchanted": words.append(effect.capitalize())
	words.append(base.display_name)
	return " ".join(words)


## What a quality item says about itself in a tooltip ("" for a plain one).
static func describe(def: Resource) -> String:
	if def.base_def == null:
		return ""
	var lines := []
	var harder := "Hits" if def.type != FOCUS else "Its spells work"
	match int(def.quality_step):
		-1: lines.append("%s about 15%% less." % harder)
		1: lines.append("%s about 10%% more." % harder)
		2: lines.append("%s about 20%% more." % harder)
	if def.effect != "":
		lines.append("ENCHANTED: " + EFFECT_TEXT[def.effect])
	if def.curse != "":
		lines.append("CURSED: " + CURSE_TEXT[def.curse])
	return "\n".join(lines)


## A damage (or healing) range with an item's quality on it, in whole points. The share of the average is rounded to the nearest half and is
## never less than half; half a point is one on the maximum, a whole one is one on each end. A higher step always beats a lower one.
static func scale(low: int, high: int, def: Resource) -> Vector2i:
	var step: int = def.quality_step if def != null else 0
	if step == 0:
		return Vector2i(low, high)
	var halves := _halves(low, high, step)
	if step < 0:
		var least := maxi(1, low - halves / 2)
		return Vector2i(least, maxi(least, high - (halves + 1) / 2))
	return Vector2i(low + halves / 2, high + (halves + 1) / 2)


static func _halves(low: int, high: int, step: int) -> int:
	var n := maxi(1, floori(absf(SHARE[step]) * (low + high) + 0.5))  # (The average in halves is low + high.)
	return maxi(n, _halves(low, high, 1) + 1) if step == 2 else n


# --------------------------------------------------------------------------
# The look: the item's own picture with a coloured edge and a little wear or glow. Made at run time, in palette colours.
# --------------------------------------------------------------------------

const RUST := [Color("4e2a1a"), Color("7c4426"), Color("a8673a")]     # rust_700, _500, _300
const WORN := [Color("33261c"), Color("4f3a28"), Color("74553a")]     # wood_700, wood_500, leather_400
const EDGE := {"rusted": Color("7c4426"), "": Color("504f5e"), "fine": Color("c9c0a4"), "enchanted": Color("6a4a86")}  # rust_500, stone_500, bone_300, bruise_500
const GLOW := Color("3b2850")          # bruise_700
const CURSE_EDGE := Color("7fb88a")    # curse_500
const CURSE_GLOW := Color("3a6b4c")    # curse_700
const BRIGHT := Color("c9c0a4")        # bone_300: a clean blade's glint


static func paint(tex: Texture2D, def: Resource) -> Texture2D:
	var source: Image = tex.get_image() if tex != null else null
	if source == null:
		return tex
	var img: Image = source.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var before: Image = img.duplicate()
	var size := img.get_size()
	var solid := func(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < size.x and y < size.y and before.get_pixel(x, y).a > 0.5
	var ramp: Array = RUST if def.worn_word == "Rusted" else WORN
	var edge: Color = CURSE_EDGE if def.curse != "" else EDGE[def.quality]
	var glows: bool = def.quality == "enchanted" or def.curse != ""
	var glow: Color = (GLOW if def.curse == "" else EDGE["enchanted"]) if def.quality == "enchanted" else CURSE_GLOW
	for y in size.y:
		for x in size.x:
			if solid.call(x, y):
				var c := before.get_pixel(x, y)
				var light := c.get_luminance()
				if def.quality == "rusted" and light > 0.12 and _speck(x / 2, y / 2) < 0.34:
					img.set_pixel(x, y, ramp[0 if light < 0.25 else 1 if light < 0.5 else 2])
				elif def.quality == "fine" and light > 0.5 and _speck(x, y) < 0.5:
					img.set_pixel(x, y, BRIGHT)
				elif def.quality == "enchanted" and light > 0.2 and _speck(x, y) < 0.14:
					img.set_pixel(x, y, EDGE["enchanted"])
			elif solid.call(x - 1, y) or solid.call(x + 1, y) or solid.call(x, y - 1) or solid.call(x, y + 1):
				img.set_pixel(x, y, edge)
			elif glows and (x + y) % 2 == 0 and (solid.call(x - 2, y) or solid.call(x + 2, y) or solid.call(x, y - 2) or solid.call(x, y + 2)
					or solid.call(x - 1, y - 1) or solid.call(x + 1, y - 1) or solid.call(x - 1, y + 1) or solid.call(x + 1, y + 1)):
				img.set_pixel(x, y, glow)
	return ImageTexture.create_from_image(img)


## The same number in 0..1 for the same pixel every time.
static func _speck(x: int, y: int) -> float:
	return float(hash(Vector2i(x, y)) % 1000) / 1000.0
