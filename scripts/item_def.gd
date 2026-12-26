extends Resource
## An item described as data (see data/items/*.tres). It can lie on a floor tile
## (dungeon_builder.gd owns the sprite there) and be picked up onto the cursor
## (see cursor_item.gd). New items are just new .tres files.
##
## What reads the stats below (see party.gd): an equipped weapon changes its holder's
## attack and damage (Party.stats); a consumable with heal_amount heals, and one
## with spell_damage_max casts at the monster ahead (use_item). defence_bonus is
## still data only -- nothing reads it yet.
##
## In a hand (see Party.act): a weapon with throw_damage_max > 0 can be thrown
## (always, if melee is false, as with darts; from the back row only, if it can also
## melee, as with the dagger). A FOCUS (spellbook, holy symbol) opens its spell list
## for a hero whose CharacterDef.magic matches.

# New values go at the end: .tres files store the number.
enum Type { WEAPON, ARMOUR, CONSUMABLE, KEY, FOCUS, AMMO, TRAP, LIGHT, OFFERING, QUIVER, SHIELD, CHARM, INSTRUMENT, TALISMAN, HELMET, LEGS, BOOTS, GLOVES, CLOAK, AMULET, RING }  # New values go at the end (stored as numbers).
enum Magic { NONE, ARCANE, DIVINE, SONG }  # SONG: the Bard. No FOCUS item has it.

const Quality := preload("res://scripts/quality.gd")

@export var display_name := "Item"
@export var type: Type = Type.KEY
@export var icon: Texture2D          # Inventory slots and the cursor (UI pixel size: art drawn at 2x).
@export var hud_icon: Texture2D      # Small version for the party panel's hand and quick slots (also 2x); falls back to icon.
@export var floor_icon: Texture2D    # Sprite in the 3D world (NOT enlarged: that view is shown at 2x); falls back to icon.
@export var icon_pixel_size := 0.03  # World units per pixel of the floor sprite.
## Art for a stack of exactly one, when the ordinary art draws a bundle (darts): each is used in place of icon / hud_icon / floor_icon.
@export var single_icon: Texture2D
@export var single_hud_icon: Texture2D
@export var single_floor_icon: Texture2D
@export var max_stack := 1          # How many identical items share one backpack or quick slot (1 = never stacks).
@export var enchants := ""         # A jewel: used by a hero, it enchants what they hold with this effect (Quality.WEAPON_EFFECTS; Party._set_jewel).
@export var weight := 1             # What one of them weighs on a pressure plate (DungeonMap.PLATES; Dungeon.plate_held).
@export var tags: PackedStringArray = []  # Words a puzzle can ask for on an altar ("bone", "cursed"): the item_on_altar condition.

## Quality (scripts/quality.gd): set on the run-time copies Quality.make builds, never in a file. "" is Plain and uncursed.
var quality := ""             # "rusted", "fine", "enchanted"
var effect := ""              # An enchanted one's effect: "burning", "keen"...
var curse := ""               # A cursed one's drawback: "baleful", "grasping", "stifling"
var base_def: Resource        # The shared item this is a copy of (null on the shared item itself).
@export var worn_word := "Rusted"  # What a poor one is called: "Worn" for wood, leather and paper.
@export var quality_step := 0      # How far quality moves its damage (Quality.SHARE). In a file only for a legendary, which has no quality of its own.

@export_group("Stats")
@export var attack_bonus := 0        # Weapon: added to the wielder's attack.
@export var damage_min := 0          # Weapon: replaces the wielder's bare-handed damage.
@export var damage_max := 0
@export var defence_bonus := 0       # Armour: added to the wearer's defence.
@export var cant_use: PackedStringArray = []  # Hero class ids (CharacterDef.class_id, lower case) who can't wear or wield it, e.g. ["mage"].
@export var heal_amount := 0         # Consumable: HP restored when used (right-click).
@export var mana_amount := 0         # Consumable: mana restored when used (a mana potion): whole points, up to the hero's maximum; refused by a hero with no mana or a full pool.
@export var spell_damage_min := 0    # Consumable: a scroll. Used once, it hits the monster
@export var spell_damage_max := 0    # ahead for this much, never missing (right-click).

@export_group("Throwing")
@export var throw_damage_min := 0    # Damage when thrown; 0 max means it can't be thrown.
@export var throw_damage_max := 0
@export var melee := true            # False for thrown-only weapons (darts).
@export var crit_bonus := 0          # Points added to the wielder's crit chance.
@export var two_handed := false      # A melee weapon that needs both hands: nothing goes in the other (Party.grip_refusal), and either hand's button swings it.
@export var reach := false           # A melee weapon long enough to strike from the middle row (the spear, the quarterstaff).
@export var sweep := 0.0             # A landed blow also hits a monster beside the one struck for this share of it (the great axe).
@export var finesse := false         # A light weapon: the wielder's finesse_crit counts (daggers).
@export var never_slips := false     # A critical fail can't knock it out of the hand (Grudge refuses to let go).
## What its landed blow on a monster that bleeds (MonsterDef.bleeds) draws: "cut" (blades, arrows, darts: blood on the floor and the
## nearest wall, blood_marks.gd), "crush" (the mace, the war hammer, sling stones: red splashed over the view, blood_splash.gd) or ""
## (none). A launcher's shot uses its ammo's kind. Spells draw none.
@export var blood := ""  # "", "cut" or "crush".

@export_group("Ammo")
## A weapon with `ammo` set (the slingshot) is fired, not swung or thrown: a click on its hand takes one `ammo` item (type AMMO, e.g. a
## stone) from that hero's backpack, spends it and shoots the first monster in line within MISSILE_RANGE for shot_damage_min..max plus
## the usual hit roll (the weapon's attack_bonus counts). No ammo, no shot, no cooldown. The stone is lost, hit or miss. See Party._fire.
## A QUIVER holds up to ammo_capacity of holds_ammo (ItemStack.loaded). It goes in a hand (beside the bow) or the pack, and a
## launcher whose ammo it is draws from it first (Party._fire). Click it with that ammo on the cursor to fill it.
@export var holds_ammo: Resource
@export var ammo_capacity := 0
@export var ammo: Resource                # The ItemDef this weapon shoots (null: not a launcher).
@export var shot_damage_min := 0
@export var shot_damage_max := 0

@export_group("Food")
## Food heals slowly: `food_heal` HP in total, spread evenly over `food_seconds` (potions heal at once, so they stay the
## emergency option). Eating again while a food heal is running replaces it, never stacks. Bad food has a
## `food_sick_chance` (0..1) of making the eater sick: `food_sick_damage` HP in total over `food_sick_seconds`
## (a short damage over time that never kills: it stops at 1 HP). See Party.eat.
@export var food_heal := 0
@export var food_seconds := 0.0
@export var food_sick_chance := 0.0
@export var food_sick_damage := 0
@export var food_sick_seconds := 0.0

@export_group("Class items")
## What it gives whoever holds or wears it, if their class may (cant_use): the same effect keys as a perk's (scripts/perk_def.gd), added
## to theirs by Party.perk_value, plus a few only gear has: "fist_damage" (points on a bare-handed blow), "block" (chance that a blow which
## landed is stopped whole), "unseen" (share off the chance that a monster with two heroes to choose from picks this one), "heal_second"
## (share of a Heal the most hurt other hero gets too), "vow_judgement" (points on Judgement while the Vow holds) "spell_more" (share
## added to a spell's damage), "dark_aim" (points off the penalty for fighting in the dark), "web_free" (share off a web's hold on the party)
## and "burn_soak" (share off fire, acid and gas). Two of the same item count once. A TALISMAN is held only for what it gives: the hand still strikes.
@export var gives := {}
@export var does := ""  # The same in words, for its tooltip.
## An INSTRUMENT (the Bard's lutes): strumming it hurts the monster in front, from either row, for this much, never missing and for no
## mana (Party._strum): grown by the player's level and the strength of their songs. With `strum_reach` above 1 it is a wizard's staff: a
## bolt at the first monster within that many tiles.
@export var strum_min := 0
@export var strum_max := 0
@export var strum_reach := 1
@export var wait_more := 0.0  # Share added to a wait: after its shot or swing for a weapon (the long bow, the greatsword), after everything its wearer does for armour (chainmail, plate; Party.burden).

@export_group("Behaviour and legend")
## Foundations step 11: an optional script (extends item_behaviour.gd) with on_equip / on_unequip / on_hit / on_kill / on_tick / on_stowed
## hooks that Party calls. Ordinary items leave it empty.
@export var behaviour: Script
## Phase 7g: a legendary item. It gets the worn-gold slot frame and shimmer (legendary_mark.gd), its text in the tooltip and on the
## character sheet, and GameEvents.legendary_found the first time the party holds it in a run. Its limits are `cant_use`, like the spellbook's.
@export var legendary := false
@export_multiline var legend_blurb := ""  # What it is, a line or two (narrator voice: docs/tone.md).
@export var legend_power := ""             # What it does for its owner.
@export var legend_price := ""             # What it costs them.
## A glow made at run time, never in the art ("legendaries never add colours", docs/art_style.md; spells get theirs the same way). The art is
## plain palette greys; `glow_tint` multiplies its colours wherever the item is drawn (white: none; a channel above 1 brightens, up to the
## pixel's maximum), and a soft real light of `glow_light_color` shines from the item while it lies on the floor (`glow_light_energy` 0: none;
## the light joins the group "sprite_lights", so it also lights the sprites near it).
@export var glow_tint := Color(1, 1, 1)
## A scroll that casts this spell when read, by anyone, for no mana (the Scroll of Holy Light: a SpellDef with light_seconds). Used up.
@export var scroll_spell: Resource
@export var glow_light_color := Color(0.6, 0.8, 1.0)
@export var glow_light_energy := 0.0
@export var glow_light_range := 3.5

@export_group("Camp")
@export var cooks_into: Resource  # Raw food: the ItemDef it becomes when cooked at a camp fire (camp.gd: the Cook button or clicking it on the fire). Cooking keeps the count.
@export var opens_camp_zone := false  # A Hearth Coal: using it (from a hand, a quick slot or the pack) takes the party to the safe campfire zone (camp_zone.gd), if they may (Party.camp_refusal), and is spent only then.
@export var makes_camp := false  # A bedroll: using it (from a hand, a quick slot or the pack) makes camp if the party may (Party.camp_refusal), and is spent only then.

@export_group("Resurrection")
## A Scroll of Resurrection: read on a fallen hero's portrait. revive_percent is the share of max HP
## they return with (a divine caster, the Cleric, returns with full HP but is shaken: no mana and no
## prayer for shaken_seconds). 0 means it is not one. See Party.revive.
@export var revive_percent := 0
@export var shaken_seconds := 0.0

@export_group("Breaking")
@export var breaks_walls := false     # A heavy weapon: one swing at a cracked wall breaks it (the war hammer).

@export_group("Trap")
## A trap (type TRAP: the rusty bear trap). Clicking it in a hand or quick slot sets it, armed, on the empty floor tile in front
## (trap_field.gd); setting takes set_seconds (times the hero's CharacterDef.trap_set_time). The first monster to step on it takes
## trap_damage and gets trap_status for trap_seconds, rolled on the tier table's trap_row (data/tiers.tres) through
## Monster.try_status. Then it lies closed on the tile (its floor_icon) to be picked up again, unless its spring snaps (break_chance).
## armed_icon is the open trap on the floor.
@export var armed_icon: Texture2D
@export var trap_status: Resource
@export var trap_seconds := 3.0
@export var trap_row := "trap"
@export var trap_damage_min := 0
@export var trap_damage_max := 0
@export var set_seconds := 1.5
@export var break_chance := 0.0

@export_group("Light")
## A light (type LIGHT: the torch and the candle). It shines only while held in a living hero's hand, taking that hand; the party's
## light is the brightest one held (Party.light_level, party_light.gd). It burns burn_seconds in all, only while lit (in a hand, or
## dropped burning on the floor by a slip: light_field.gd); the time left is on the ItemStack (burn_left), so stowing it puts it out
## and keeps it. Its hand action is a weak swing (damage_min/max in Stats) that adds fire_damage on a hit; a monster that
## fears_fire recoils from it. Rules: docs/combat_design.md "Light and darkness".
@export var light_energy := 0.0
@export var light_range := 0.0
@export var light_attenuation := 1.5
@export var light_color := Color(0.78, 0.74, 0.70)
@export var burn_seconds := 0.0
@export var is_oil := false     # A Flask of oil: thrown at the floor (a slick) or at a monster (doused), or used on a weapon (oil_field.gd, docs/combat_design.md "Oil and fire").
@export var curse_proof := false  # A flame a curse zone cannot put out (the Unquenchable).
@export var everlasting := false  # It never burns down (the Skull Lamp). A curse zone still puts it out.
@export var fits_sconce := false  # A torch: it can be hung in an empty wall bracket, where it lights that stretch for good.
@export var fire_damage_min := 0
@export var fire_damage_max := 0

@export_group("Magic")
@export var magic: Magic = Magic.NONE  # A FOCUS: which kind of caster can use it.
@export var spells: Array[Resource] = []  # SpellDef, in the order the pop-up lists them.


## Which item types a hand slot / the armour slot will accept (see inventory_slot.gd).
## A backpack slot takes anything, so it has no such check.
static func allowed_in_hand(item_type: Type) -> bool:
	return item_type in [Type.WEAPON, Type.CONSUMABLE, Type.FOCUS, Type.TRAP, Type.LIGHT, Type.QUIVER, Type.SHIELD, Type.CHARM, Type.INSTRUMENT, Type.TALISMAN]


## The icon for the party panel's hand and quick slots (with the item's glow tint, if it has one).
func hud_texture(count := 0) -> Texture2D:
	if count == 1 and single_hud_icon != null:
		return _tinted(single_hud_icon)
	return _tinted(hud_icon if hud_icon else icon)


## The inventory icon (with the item's glow tint, if it has one): what the slots, the cursor and the loot pop-up draw.
func shown_icon(count := 0) -> Texture2D:
	return _tinted(single_icon if count == 1 and single_icon != null else icon)


## The sprite in the 3D world for a stack of `count` (not tinted here: sprite_lighting.gd does that).
func floor_texture(count := 0) -> Texture2D:
	var tex: Texture2D = single_floor_icon if count == 1 and single_floor_icon != null else floor_icon if floor_icon else icon
	return tex if base_def == null else _tinted(tex)  # (Its quality shows on the floor too.)


## Does this item glow (a tint or a floor light)?
func glows() -> bool:
	return glow_tint != Color(1, 1, 1) or glow_light_energy > 0.0


var _tint_cache := {}  # Texture -> its tinted copy, made once.


## `tex` with every opaque pixel multiplied by `glow_tint`, or `tex` itself when the item has no tint. Run-time only: nothing is saved.
func _tinted(tex: Texture2D) -> Texture2D:
	if tex == null or (glow_tint == Color(1, 1, 1) and base_def == null):
		return tex
	if _tint_cache.has(tex):
		return _tint_cache[tex]
	if base_def != null:  # A quality item: a coloured edge, and wear or glow (a legendary's tint never meets a quality).
		_tint_cache[tex] = Quality.paint(tex, self)
		return _tint_cache[tex]
	var source: Image = tex.get_image()
	if source == null:
		return tex
	var img: Image = source.duplicate()  # (Never edit the texture's own image: that would tint the art itself.)
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.0:
				img.set_pixel(x, y, Color(minf(c.r * glow_tint.r, 1.0), minf(c.g * glow_tint.g, 1.0), minf(c.b * glow_tint.b, 1.0), c.a))
	var out := ImageTexture.create_from_image(img)
	_tint_cache[tex] = out
	return out


## The legendary text for a tooltip or the character sheet ("" for an ordinary item): its blurb, then what it gives and what it costs.
func legend_text() -> String:
	if not legendary:
		return ""
	var lines := ["LEGENDARY"]
	if legend_blurb != "":
		lines.append(legend_blurb)
	if legend_power != "":
		lines.append("Power: " + legend_power)
	if legend_price != "":
		lines.append("Price: " + legend_price)
	return "\n".join(lines)


## What a tooltip adds under the name: a legendary's text, or what a class item gives and a quality does ("" for an ordinary one).
func extra_text() -> String:
	if legendary:
		return legend_text()
	return "\n".join([does, Quality.describe(self)].filter(func(t): return t != ""))


## The spells in it: always the shared item's own list, whatever its quality (the test room adds to that one).
func spell_list() -> Array:
	return (base_def if base_def != null else self).spells


## The file this item comes from, whatever its quality.
func source_path() -> String:
	return base_def.resource_path if base_def != null else resource_path


## Its name without any quality word (banter's conditions ask for "mace", not "Rusted Mace").
func plain_name() -> String:
	return base_def.display_name if base_def != null else display_name


## Can this be cooked at a camp fire (has a cooks_into)?
func can_cook() -> bool:
	return cooks_into != null


## A food (see the Food group): eaten, it heals over time.
func is_food() -> bool:
	return food_seconds > 0.0


## A torch or candle (the Light group).
func is_light() -> bool:
	return type == Type.LIGHT


func can_throw() -> bool:
	return throw_damage_max > 0 or is_oil


## Where on the body a worn thing goes: "" for what is not worn. A ring has two places, "ring_0" and "ring_1" (Party.worn_place).
static func body_place(item_type: Type) -> String:
	return {Type.ARMOUR: "armour", Type.HELMET: "head", Type.LEGS: "legs", Type.BOOTS: "boots", Type.GLOVES: "gloves", Type.CLOAK: "cloak", Type.AMULET: "neck", Type.RING: "ring"}.get(item_type, "")


static func allowed_in_armour(item_type: Type) -> bool:
	return item_type == Type.ARMOUR


static func allowed_on_head(item_type: Type) -> bool:
	return item_type == Type.HELMET


## What kind of thing using it on yourself is, for a hero who refuses some (CharacterDef.refuses): "potion", "scroll" or "".
func use_kind() -> String:
	if type != Type.CONSUMABLE or is_food():
		return ""
	if heal_amount > 0 or mana_amount > 0:
		return "potion"
	return "scroll" if spell_damage_max > 0 or scroll_spell != null or revive_percent > 0 else ""
