extends Resource
## A spell as data (data/spells/*.tres), cast from a FOCUS item in a hero's hand
## (ItemDef.spells) through the party HUD's pop-up list. See Party.cast for what the
## fields do. Costs mana only if it takes effect.

enum Target { AHEAD, HERO, PARTY }  # First monster ahead / one hero you pick / everyone alive.

@export var display_name := "Spell"
@export var sound := ""          # The effect played when it is cast (see audio.gd); "" for none.
@export var effect := ""         # The lighting played with it (spell_effects.gd): "missile", "heal", "bless", "shield"; "" for none.
@export var mana_cost := 3
@export var target: Target = Target.AHEAD
@export var damage_min := 0      # AHEAD: never misses, like the scroll.
@export var damage_max := 0
@export var fire := false  # Its blast is fire: it lights oil, and a doused monster it hits takes the bonus and burns (Fireball).
@export var light_seconds := 0.0  # PARTY: Holy Light. For this long `light` (a LIGHT ItemDef) shines from the party as a held light would, and
@export var light: Resource       # undead (MonsterDef.undead) will not step next to the party. Recasting refreshes it.
@export var pocket_seconds := 0.0  # Bless: for this long the tile the party stands on and the ones beside it are free of any curse zone (flames live there).
@export var purifies_corruption := false  # A divine caster's cast also sends its light into a corrupted wall in front (one tile): Bless.
@export var breaks_walls := false  # AHEAD: can also be cast at a cracked wall, and its blast breaks cracked walls beside a target.
@export var splash_radius := 0   # AHEAD: other monsters within this many tiles (8 around, so 1 = the ring) of the target also burn...
@export var splash_percent := 0  # ...for this percent of the same roll (rounded up, at least 1); no second roll, never hits the party.
@export var heal_min := 0        # HERO: restore this much HP.
@export var heal_max := 0
@export var buff_attack := 0     # HERO or PARTY: added to attack while it lasts.
@export var buff_defence := 0    # Added to defence while it lasts.
@export var buff_group := ""    # Buffs of one group never add their defence: the larger counts ("shell": Shield and Bone Armour).
@export var holy := false        # The Light's own: refused by, or passing over, a hero with CharacterDef.no_holy_healing.
@export var duration := 0.0      # Seconds a buff lasts; recasting refreshes it.
@export var rewinds_time := false  # PROTOTYPE (data/debug/rewind.tres, test room only): turns time back (scripts/debug/rewind.gd), which charges mana for every step itself.
@export var chain_targets := 0   # AHEAD: after the first monster the strike leaps on to this many more, each from the last one struck...
@export var chain_range := 0     # ...to the nearest within this many tiles (diagonals count one) with a clear line to it...
@export var chain_percent := 0   # ...each leap doing this percent of the one before (of the plain roll: rounded up, at least 1). Never the party.
@export var reach := 0           # AHEAD: how many tiles ahead it can reach (0: Party.MISSILE_RANGE; 1: only the tile in front).
@export var recast_seconds := 0.0  # After a cast that took effect, this hero can't cast this spell again for this long.
@export var applies_status: Resource  # AHEAD: a StatusDef put on the target for status_seconds (Hold Monster), rolled against
@export var status_seconds := 0.0     # the tier table (data/tiers.tres) for the monster's tier. No damage unless damage_max is set.
@export var status_radius := 0  # Above 0: the status goes on EVERY monster the party can see within this many tiles (Polymorph All), not one ahead.

@export_group("Class abilities")
## An ability is a spell listed on the class (CharacterDef.abilities) instead of on a FOCUS item. See docs/design/new_classes_plan.md.
@export var uses_per_rest := 0   # Above 0: this many times between camps, whatever its mana (Party.uses_left).
## The Bard's: a song, played until it is stopped or his mana runs out (Party "Songs"): "marching", "supper" or "patience". Never on himself.
@export var song := ""
@export var song_strength := 0.0  # What it does to the others at full strength 1: share off the wait / added to food's speed / added to mana regeneration.
## The Necromancer's (Party "The dead"): needs a corpse on the tile in front, and uses it up...
@export var uses_corpse := false
@export var raises_dead := false # ...to raise it as a minion.
@export var drain_share := 0.0   # AHEAD: the caster is healed this share of the damage (nothing from the undead).
## The Druid's (Party "Shapes and poultices"): the shape it changes the caster into: "bear", "wolf", or "own" to change back...
@export var shape := ""
@export var shape_seconds := 0.0 # ...for this long, with these numbers in place of the caster's own at level 1 (they grow with the level).
@export var shape_attack := 0
@export var shape_defence := 0
@export var shape_damage_min := 0
@export var shape_damage_max := 0
@export var shape_speed := 0
@export var shape_tracks := 0    # Smells monsters this many tiles off (as CharacterDef.tracks).
@export var shape_sees_dark := false  # No penalty to hit in the dark.
## HERO: this much HP over poultice_seconds, on its own track beside a meal.
@export var poultice_heal := 0
@export var poultice_seconds := 0.0
## The Paladin's (Party "The Vow, Judgement and the aura"): HERO: +this many HP for every level of the caster's above the first (Lay on Hands).
@export var heal_per_level := 0
## His next landed melee blow within judgement_seconds: this much more against the undead and the cursed, judgement_plain against
## anything else. A corrupted wall in front, or a curse zone and no monster in front: that instead, for judgement_ground_cost mana.
@export var judgement := Vector2i.ZERO
@export var judgement_plain := Vector2i.ZERO
@export var judgement_seconds := 0.0
@export var judgement_ground_cost := 0
## The Spellsword's (Party "The enchanted blade"): what it puts on the weapon in hand: "fire", "frost" or "shock".
@export var enchantment := ""
