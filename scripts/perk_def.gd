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

@export var id := ""
@export var display_name := ""
@export var level := 3
## One line, the narrator's voice (docs/tone.md): what it does. Shown on the level-up screen and the character details.
@export_multiline var text := ""
## A named perk that does nothing yet (the level 5 ones): never unlocked, never shown.
@export var placeholder := false
## 32x32, shown on the level-up screen (art/ui/perks/, tools/art/gen_level_up.py).
@export var icon: Texture2D
@export var effects := {}
