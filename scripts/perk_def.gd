extends Resource
## A class perk (roadmap 7i.4; docs/combat_design.md "Levelling"): unlocked when a hero of the class takes `level`. It is data
## only: `effects` holds plain keys, and each system that a perk touches asks Party.perk_value(member, key) for the sum over the
## hero's unlocked perks, so no code anywhere checks a class name. Listed on the class (CharacterDef.perks).
## Two perks of one class at the same level are a CHOICE: the level-up screen shows both and the hero keeps the one picked
## (Party.choose_perk, Member.perk_choices, saved).
##
## Effect keys and their hooks:
##   follow_through  chance (0..1) that a landed melee blow halves the hero's wait (Party._melee)
##   heal_more       share added to the hero's healing spells, 0.5 = half as much again (Party.cast)
##   drop_more       share added to every monster's drop chance while the hero lives (Monster._drop_loot)
##   traps_hold      above 0: a trap the hero set never breaks its spring (TrapField)
##   mana_faster     share added to the hero's mana regeneration, 0.25 = a quarter faster (Party._process)
##   (the perk ladder, levels 5 to 17; docs/combat_design.md "The perk ladder")
##   low_hp_defence  defence added below half HP (Party.stats)            no_drag        the tentacle cannot drag the party (Party.grab_party)
##   cleave          a kill carries its leftover damage on (Party._cleave) draw_blows     share of a two-way monster's blows he takes (_pick_target)
##   crit_mult       added to the weapon crit multiplier (_attack_mods)   second_wind    share of max HP back, once a fight (Party.hurt)
##   food_faster     food heals this much faster (Party.eat)              no_sickness    no sickness from food or bites
##   unbroken        once between camps a killing blow leaves 1 HP        execute        damage share added on a monster under a quarter HP (perk_damage)
##   turn_undead     reach of the hold a holy spell puts on undead        heal_share     share of a Heal given to every other hero
##   buff_longer     share added to Bless and Shield (Party._add_buff)    cast_faster    share off the wait after a spell
##   revive_full     Resurrection raises at full HP, nobody shaken        holy_light_longer  share added to Holy Light's time
##   miracle         share of HP a fallen hero rises with, once between camps    smite  damage share added against undead
##   backstab        a sure crit on a monster with no blows struck yet    ranged_faster  share off the wait after a throw or shot
##   trap_longer     seconds added to a trap's hold (TrapField)           trap_damage    damage added to a trap's bite
##   ranged_hit      to-hit added to throws and shots                     ranged_damage  damage added to throws and shots
##   double_drop     extra drop rolls on the hero's kills (Monster._drop_loot)   dodge  chance a monster's landed blow misses
##   helpless_crit   crit added against a held monster (Party.stats)      dark_ok / dark_crit  no dark penalty / crit added in the dark
##   splash_more     share added to Fireball's splash                     cheap_missile  mana off Magic Missile (Party.spell_cost)
##   status_longer   share added to Hold Monster's time                   chain_more     extra Chain Lightning leaps
##   mana_shield     share of a monster's blow taken from mana            spell_crit     crit added to the hero's spells
##   surge           a spell kill makes the next spell free                recast_faster  share off a spell's recast wait
##   (the Barbarian's, C.7; docs/combat_design.md "The Barbarian")
##   rage_start      share of the rage bar he has when a fight starts     rage_longer    share added to a rage's time
##   rage_fill       share added to everything that fills the bar         rage_damage    damage share added to a raging blow
##   rage_splash     share of a raging blow a monster beside takes too    rage_flinch    igniting makes monsters beside the party flinch
##   rage_undying    raging, nothing takes the last hit point             blow_soak      share off every monster's blow (take_hit_from)
##   kill_heal       share of full HP healed by each of the hero's kills
##   (the Bard's, C.8; docs/combat_design.md "The Bard")
##   song_cheaper    share off a song's mana drain                        song_power     share added to every song's strength
##   song_hit        to-hit added to the party while a song plays         song_flinch    once a fight, starting a song makes monsters beside the party flinch
##   song_heal       the supper song: share of full HP healed every 5 s   songs          more songs at once
##   finale          crit added to the party for 8 s when a song of 20 s or more ends
##   (the Ranger's, C.9; docs/combat_design.md "The Ranger")
##   track_more      tiles added to tracking, and it reaches to each side  free_shot      every this many shots, one costs nothing
##   shot_range      tiles added to a shot's reach                        crit_slows     seconds a critical shot slows the monster
##   opening_shot    damage share added to a shot at an unhurt monster    food_more      share added to all the party's food
##   ammo_back       share of shots left to pick up, hit or miss          ignore_defence_shot  defence a shot ignores
##   double_shot     chance that a second shot follows a shot
##   (the Necromancer's, C.10; docs/combat_design.md "The Necromancer")
##   minion_hp       share of its old HP added to a raised minion         minion_longer  share added to a minion's time
##   minion_damage   share added to a minion's damage                     minion_burst   damage a falling minion does to each monster beside the
##   minion_again    a minion struck down gets up once, at this share                    party (+1 a level above the perk's)
##   corpse_longer   share added to how long corpses lie                  cheap_raise    mana off Raise Dead
##   drain_more      share of Life Drain's damage healed on top           drain_second   monsters it takes half as much from as well
##   bone_longer     share added to Bone Armour's time
##   (the Monk's, C.12; docs/combat_design.md "The Monk")
##   counter_flinch  a landed counter makes the monster flinch           counter_more   damage share added to his counters
##   calm_heal       share of full HP healed every 5 s out of a fight     ignore_defence  defence a bare fist ignores (Party._striker)
##   double_strike   chance that a landed melee blow is followed by a     crit_holds     seconds a critical blow with a bare hand holds the monster
##                   second, bare-handed, with its own hit roll                          (by its tier, as Hold Monster)
##   (the Spellsword's, C.13; docs/combat_design.md "The Spellsword")
##   learns          a spell file added to his abilities (a path, not a number: Party.abilities_of)
##   enchant_longer  share added to an enchantment's blows and time       free_enchant   enchanting starts no wait
##   cheap_enchant   mana off an enchantment (Party.spell_cost)           shock_jump     share of a shocked blow a monster beside takes too
##   slowed_crit     crit added against a slowed monster (_attack_mods)   fire_burns     seconds a burning blade leaves the monster burning
##   enchant_defence defence added while the blade is enchanted           enchants       more enchantments at once
##   mana_on_hit     mana given back by each landed enchanted blow
##   (the Druid's, C.14; docs/combat_design.md "The Druid". heal_more also works on her poultices)
##   shape_longer    share added to a shape's time                        poultice_now   HP a poultice gives at once, on top
##   poultice_cure   seconds a poultice keeps sickness away               bear_soak      share off every monster's blow as a bear
##   wolf_crit       crit added as a wolf (_attack_mods)                  thorns         damage to whoever strikes a hero wearing her poultice
##   free_shape      changing shape costs no mana and starts no wait                     (+1 for every fourth level above the perk's)
##   poultice_second a poultice also goes on the most hurt other hero     shape_drain    share of the damage dealt in a shape that heals her
##   (the Paladin's, C.15; docs/combat_design.md "The Paladin". heal_more also works on Lay on Hands)
##   lay_more        extra uses of Lay on Hands between camps             aura_more      defence added to his aura
##   judgement_blows extra landed blows one Judgement lasts for           guard_weak     share he takes of a blow on a hero under a quarter HP
##   vow_hit         to hit while his Vow holds (_attack_mods)            vow_mends      seconds after which a broken Vow mends itself
##   take_death      once between camps, a killing blow on another        judgement_burst  1: Judgement's bonus also strikes every undead or
##                   hero lands on him instead (Party.hurt)                               cursed monster within 2 tiles

@export var id := ""
@export var display_name := ""
@export var level := 3
## One line, the narrator's voice (docs/tone.md): what it does. Shown on the level-up screen and the character details.
@export_multiline var text := ""
## What the hero says when they learn it, in their own voice (docs/tone.md, at most 40 characters): the level-up screen's line.
@export var quote := ""
## A named perk that does nothing yet: never unlocked, never shown. (None is left: every perk on the ladder is built.)
@export var placeholder := false
## 32x32, shown on the level-up screen (art/ui/perks/, tools/art/gen_level_up.py).
@export var icon: Texture2D
@export var effects := {}
