extends Resource
## A monster described as data. Make a new monster by saving a new .tres of this
## resource (see data/monsters/skeleton.tres) and listing it in DungeonMap.MONSTERS.

@export var display_name := "Monster"
@export var max_hp := 10
@export var attack := 2          # Accuracy: raises the chance to hit (see combat_rules.gd).
@export var defence := 1         # Lowers the heroes' chance to hit it.
@export var damage_min := 1
@export var damage_max := 4
@export var attack_interval := 2.0  # Seconds between attacks while next to the party.
## How many tiles away (steps along the grid) it notices the player.
@export var sight_range := 4

## What it does, as a small script extending scripts/monster_behaviour.gd. None: the walker (scripts/monster_behaviours/walker.gd), which chases,
## wanders and attacks what it reaches; the groups below are the walker's rules.
@export var behaviour: GDScript

@export_group("Movement and pacing")
## Seconds between its moves, on its own clock: a party move never resets or speeds it up. The party
## walks a tile in about 0.2 s, so a monster at 1.2 s falls behind a party that keeps moving.
## (The step itself animates in monster_ai.tres step_seconds.)
@export var step_interval := 1.2
## When the party steps out of its reach, it waits at least this long before following (only ever
## pushes its next move later, never earlier).
@export var reaction_delay := 0.5
## After it steps next to the party, it can't start its attack until this many seconds after the step
## animation ends; the wind-up below then runs on top of it.
@export var arrival_recovery := 0.5
## Fraction of attack_interval it waits before its first blow after coming within reach (the wind-up).
@export var wind_up := 0.5
## Seconds it must be held back (another monster already at the party, no way to the party) before it
## may try to get round to another side of the party. Only monster_ai.tres max_flankers do so at once.
@export var flank_after := 3.0

@export_group("Combat extras")
## 1 fodder, 2 tough, 3 elite or mini-boss, 4 boss. Decides how likely a status effect (Hold Monster, a trap...) is to land and for
## how much of its time: the tier table, data/tiers.tres (monster_tiers.gd). A wall monster is immune to them all.
@export_range(1, 4) var tier := 1
## Special cases, per status id, over the tier table: {"held": {"chance": 90, "duration": 0.75, "message": "The {monster} ..."}}.
## Any key may be left out. chance 0 = immune. message is added to the log line when the status lands ({monster}: its name).
@export var status_overrides := {}

## Percent of its landed hits that are crits (x1.5, and never enough to kill a hero at half HP or more).
@export var crit_chance := 0

## A boss, or a monster that is part of a wall (giant hand, tentacles): it gets the wide named bar
## across the top of the view, not a small bar over its sprite (enemy_bars.gd). Needs no other change.
@export var undead := false  # Skeletons, the zombie: Holy Light keeps it from the party's side (not a boss).
## Made by the curse: slimes, the slug, the horror, the Warden. (The Paladin's Judgement will hurt these and the undead more: roadmap C.15.)
@export var cursed := false
@export var leaves_corpse := false     # Slain, it leaves a corpse on its tile for a while (corpse_field.gd). Never at tier 3 or above.
@export var corpse_picture := "body"   # Which heap: art/monsters/corpses/<name>.png ("bones", "body").
@export var fears_fire := false  # A torch's fire makes it recoil: it backs off a tile if it can and its next blow comes later (slimes).
@export var boss := false
@export var wall_monster := false

## What its landed blow leaves across the 3D view with the red flash (hit_overlay.gd): a sheet in art/spells/hit_fx/, e.g.
## "skeleton_claws". "" for none (the red flash alone).
@export var hit_effect := ""
## A cut or crushing weapon draws blood from it (ItemDef.blood: blood_marks.gd, blood_splash.gd). False for the bloodless: skeletons,
## slimes, the zombie.
@export var bleeds := false
## A crit of its landed blow also splashes blood over the view (blood_splash.gd, the crushing-blow splash), on top of its
## hit_effect: the tentacled horror.
@export var crit_splash := false

@export_group("Ranged attack")
## A caster: 0 for a monster that only strikes from the next tile. Above 1, it casts at the party from up to this many tiles away along
## a straight, clear line (the same row or column, nothing in the way) and stops coming closer once it can. Its attack animation is the
## cast, `attack_hit_frame` the frame its bolt leaves; the bolt flies `ranged_seconds_per_tile` per tile and the damage lands when it
## arrives (walker.gd `_cast`). It still casts at point blank. Damage, accuracy and `attack_interval` are the monster's usual.
@export var ranged_range := 0
@export var ranged_seconds_per_tile := 0.07
## The flying bolt's art: a folder in art/spells/ holding bolt_sheet.png and bolt_sheet.json ("" for no picture). `cast_sound` is played at
## the cast (a name in audio/sfx, "" for none).
@export var bolt_effect := ""
@export var cast_sound := ""

@export_group("Web attack")
## A spider's web: with `web_range` above 1, while this monster has a clear straight line to the party from 2 to `web_range` tiles away and its web is
## ready, it spits a web instead of coming closer (its attack animation, then the web flies `web_seconds_per_tile` per tile and lands). A web that
## lands pins the party in place for `web_seconds`: they can turn, fight and cast but not step (Party.web_party). One web at a time; the next is
## ready `web_interval` seconds after the last was spat (the first at once). A monster that dies first takes its web with it.
@export var web_range := 0
@export var web_interval := 10.0
@export var web_seconds := 3.0
@export var web_seconds_per_tile := 0.09
## The flying web's art (a folder in art/spells/ holding bolt_sheet.png and .json) and the sound as it is spat (a name in audio/sfx).
@export var web_effect := ""
@export var web_sound := ""

@export_group("Tentacle grab")
## A tentacle grab: with `grab_range` above 1, while this monster has a clear straight line to the party from 2 to `grab_range` tiles away, every tile
## between free to be dragged over, and its grab is ready, it grabs instead of coming closer: its grab animation (`grab_frames` at `grab_fps`, else
## the attack's) plays and on `grab_hit_frame` the party is dragged along the line to the tile in front of it (`grab_pull_seconds` a tile) and held
## there for `grab_seconds`: they can turn, fight and cast but not step (Party.grab_party). `grab_damage_min`-`grab_damage_max` crushes one
## front-row hero (0 = none). The grip lets go when its time is up, when the monster dies or is held, or once the party has done `grab_break_damage`
## to it (0 = never). The next grab is ready `grab_interval` seconds after the last (the first at once).
@export var grab_range := 0
@export var grab_interval := 12.0
@export var grab_seconds := 3.0
@export var grab_pull_seconds := 0.16
@export var grab_damage_min := 0
@export var grab_damage_max := 0
@export var grab_break_damage := 0
@export var grab_frames := PackedInt32Array()
@export var grab_fps := 8.0
@export var grab_hit_frame := -1
## Sounds (names in audio/sfx, "" for none): as the tentacles lash out, and as they take hold.
@export var grab_sound := ""
@export var grab_hold_sound := ""
## What lies over the portrait of a hero in its fist (party_hud.gd; "" for the Giant Hand's), shown at half its size.
@export var seized_picture := ""

@export_group("Bite")
## A landed blow may leave the hero sick (the food sickness: Member.sick_*: `sick_damage` HP over `sick_seconds`, never kills): the
## chance is 0..1. 0 for most monsters. The plague rat's is 0.2.
@export var sick_chance := 0.0
@export var sick_damage := 6
@export var sick_seconds := 6.0

@export_group("Death gas")
## When it dies it may let off a cloud of toxic gas (gas_field.gd): the chance is 0..1 (the zombie's is 0.2), the cloud covers every
## open tile within `death_gas_radius` tiles of the body.
@export var death_gas_chance := 0.0
@export var death_gas_radius := 1

@export_group("Shout")
## With `shout_range` above 0, while this monster is squarely in line with the party (the same row or column, a clear line, never a diagonal) 2 to `shout_range` tiles away and
## its shout is ready, it stops and bellows instead of stepping: after `shout_seconds` the view shakes (`shout_shake`) and speed lines rush toward
## the camera (shout_overlay.gd). No damage. The next is ready `shout_interval` seconds later (the first at once). A monster that dies first shouts nothing.
@export var shout_range := 0
@export var shout_interval := 14.0
@export var shout_seconds := 0.7
@export var shout_shake := 0.09
@export var shout_sound := "rumble"
## The shout animation (frames of the sheet played in order, `shout_fps`): `shout_hit_frame` (an index into the list) is the moment the roar starts, when the
## sound, shake and speed lines arrive; with no frames the pause is `shout_seconds` and the monster just stands.
@export var shout_frames := PackedInt32Array()
@export var shout_fps := 8.0
@export var shout_hit_frame := -1
## How many frames of the list, from `shout_hit_frame` on, are the roar itself: the shake and speed lines last that long (0 = 0.9 s).
@export var shout_roar_frames := 0

@export_group("Belly burst")
## When its HP first falls to this share of its maximum (1..99; 0 = never) it bursts and sprays acid once: every living hero when the party is
## within `burst_radius` tiles takes `burst_damage_min`..`burst_damage_max` (source "acid"), and a cloud of gas is left on the tiles around it
## (gas_field.gd). The Troll's is 25. A blow that kills it outright does not burst it.
@export var burst_hp_percent := 0
@export var burst_damage_min := 2
@export var burst_damage_max := 4
@export var burst_radius := 2
@export var burst_sound := "slime_gloop"

@export_group("Hard skull")
## Bone or plate that turns weapons: a landed weapon blow (a swing, a throw, a shot, a fist) does this much less, never under 1, unless the
## weapon crushes (ItemDef.blood "crush": the mace, the hammer, the flail, sling stones). Spells, fire and poison don't care. The skull slug's is 2.
@export var armour := 0

@export_group("Burrower")
## For scripts/monster_behaviours/burrower.gd: it waits under the floor and bursts out (`form_frames`) when the party is within `burrow_range`
## tiles; every `lash_every`th blow (0 = none) is `lash_frames`, which sweeps everyone it can reach for `lash_share` of its damage.
@export var burrow_range := 0
@export var burrow_sound := "rumble"
@export var lash_every := 0
@export var lash_share := 0.6
@export var lash_frames := PackedInt32Array()

@export_group("Drops")
## What it leaves on its tile when it dies, and how often (0..1): a skeleton guard may leave its rations.
@export var drop_item: Resource
@export var drop_chance := 0.0

@export_group("Swarm")
## A swarm slime (slime_swarm.gd): touching slimes merge and the family's next kinds are `merge_into` (a MonsterDef path; "" for
## the top tier, which never merges), and on death it splits into `split_count` of `split_into` (the tier below).
## Paths, not resources, because the tiers point at each other both ways.
@export var merge_into := ""
## How many small slimes one of this kind is made of (Slime 1, Ooze 2, Megaslimezoid 3, Gloopocalypse 6). A merge adds the
## sizes up and becomes the biggest kind of the family whose swarm_size fits.
@export var swarm_size := 1
@export var split_into := ""
@export var split_count := 0
## HP is never made out of nothing: the pieces share only this percentage of the dying slime's MAXIMUM HP between them (split evenly, at least 1 each,
## never above a piece's own kind maximum), and each piece's maximum is the HP it starts with. A merge adds up current HP and sets its maximum to
## that sum. So the swarm's total HP at least halves every generation (at 50) and it always runs out, however fast it re-merges.
@export var split_hp_percent := 50

@export_group("Sprite")
## A colour laid over the whole sprite (multiplied in; 1,1,1 = none): the swarm tiers share one slime sheet in different tints.
@export var tint := Color(1, 1, 1)
## Sprite sheet: one row of equally sized frames, side by side. Nothing in the code assumes how
## many: the frame count is `hframes`, and each animation is the list of frame numbers below,
## so art with more (or fewer) frames just needs these numbers changed (the importer,
## tools/art/import_pixellab.py, can do it from a layout file).
@export var sheet: Texture2D
@export var hframes := 1
## Frames in one row of the sheet, when they are laid out as a grid instead (left to right, then the next row): the Iron Gauntlet's are
## too many and too big for one row. 0: one row. `hframes` is the number of frames either way.
@export var sheet_columns := 0
## Played once when a merged swarm slime appears (slime_swarm.gd `_show_merge`): it rises out of a puddle. Empty: it just appears.
@export var form_frames := PackedInt32Array()
@export var form_fps := 12.0
@export var idle_frames := PackedInt32Array([0])    # Looped.
@export var attack_frames := PackedInt32Array()     # Played in order when it attacks.
## Played when it is hit. Exactly two frames means [hurt, hurt flash]: they alternate
## flash, hurt, flash, hurt. Any other count (1, or 3 and more) plays in order, once.
@export var hurt_frames := PackedInt32Array()
## Looped while it is stepping from tile to tile (about 0.3 s a step). Empty: it keeps its idle
## frames while it moves. The frames are extra frames at the end of the sheet (walk_0, walk_1, ...).
@export var walk_frames := PackedInt32Array()
@export var idle_fps := 2.0
@export var walk_fps := 13.0  # Four frames in one 0.3 s step: one stride per step.
@export var attack_fps := 8.0
## Which frame of attack_frames is the moment the blow lands (0 = the first): the fist at full reach, the axe coming down, the slam.
## The attack animation starts early enough that this frame appears just as the damage is dealt, so the swing, the red flash and
## the screen shake are one beat (walker.gd: _begin_swing). -1: the middle frame. Set it for every new or redone attack animation.
@export var attack_hit_frame := -1
@export var hurt_fps := 14.0
## Played once when it dies (monster.gd `_die`), then the last frame (the body) lies there `death_linger` seconds before it goes. Empty: the
## old way, the hurt flash and then the sprite squashed flat in code.
@export var death_frames := PackedInt32Array()
@export var death_fps := 10.0
@export var death_linger := 1.2
## The position in `death_frames` at which it hits the floor: the view shakes and `death_sound` plays (-1: neither).
@export var death_hit_frame := -1
@export var death_sound := "rumble"
## A light its death gives off (the skull slug's acid): it shines on the floor round it, and the dying sprite is fully lit. Black: none.
@export var death_glow := Color(0, 0, 0)
## World units per sprite pixel (48x64 frame at 0.028 is about 1.3 x 1.8 units).
@export var pixel_size := 0.028


func columns() -> int:
	return sheet_columns if sheet_columns > 0 else maxi(1, hframes)


func rows() -> int:
	return ceili(maxi(1, hframes) / float(columns()))


## Where frame `i` is on the sheet.
func frame_rect(i: int) -> Rect2i:
	var size := Vector2i(sheet.get_width() / columns(), sheet.get_height() / rows())
	return Rect2i(Vector2i(i % columns(), i / columns()) * size, size)
