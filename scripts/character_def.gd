extends Resource
## A hero described as data (see data/party/*.tres). Shares its combat fields with
## MonsterDef, so CombatRules.resolve_attack works for either side.

@export var display_name := "Hero"  # The CLASS as the player reads it ("Cleric"): the sheet's subtitle.
@export var class_id := ""     # The class as a key, never shown ("cleric"): banter speakers, ItemDef.cant_use. Empty: display_name in lower case.
@export var hero_name := ""    # The hero's own name ("Brother Felix"), what every message and panel shows. Empty: display_name.
@export var role := "front"    # Which of the four slots it fills, a key never shown: front, healer, sneak or caster (class_list.gd).
@export var unfinished := false  # Its abilities are not built yet: a release export leaves it off the party screen (ClassList.offered).
@export var random_names := PackedStringArray()  # What RANDOM offers on the party screen: at most 14 letters each (PartySetup.NAME_MAX).
@export var summary := ""      # One plain line on what the class does, for the party screen: at most two rows of 25 characters.
@export var max_hp := 20
@export var attack := 3       # Accuracy: raises the chance to hit.
@export var defence := 3      # Lowers enemies' chance to hit this hero.
@export var speed := 2        # Shortens the attack cooldown.
@export var damage_min := 1
@export var damage_max := 6
@export var hand_icon: Texture2D  # An empty hand's button on the party HUD.
@export var max_mana := 0         # 0: no mana bar, no spells.
@export var magic := 0            # ItemDef.Magic: which FOCUS items this hero can cast from, and which score is their mana (Levelling.score_gains).
@export var start_hands: Array[Resource] = []  # ItemDef per hand (null for empty), at the start of a run.
@export var start_hand_counts: Array[int] = []  # Stack size per hand (missing or 0 means 1), e.g. 6 darts; for a quiver, the arrows in it.
@export var start_quick: Array[Resource] = []  # ItemDef per quick slot (null for empty), at the start of a run (the Cleric's candles).
@export var start_quick_counts: Array[int] = []  # Stack size per quick slot (missing or 0 means 1).
@export var start_backpack: Array[Resource] = []  # ItemDefs in the backpack at the start of a run, one each (Wren's empty quiver).
## The class's perks (PerkDef, data/perks/), each unlocked at its own level (roadmap 7i.4; Party.perk_value reads them).
@export var perks: Array[Resource] = []

## What the class can do by itself (SpellDef files): the round button beside the hero's name lists them (Party.ABILITY_HAND).
@export var abilities: Array[Resource] = []
## Kinds of item this hero will not use on themselves (ItemDef.use_kind): "potion", "scroll". The Barbarian.
@export var refuses := PackedStringArray()
@export var rages := false       # The Barbarian: a rage bar where a caster's mana is (Party "Rage").
@export var no_weapons := false  # The Monk: no weapon ever goes in a hand (a torch may)...
@export var no_armour := false   # ...nor armour or a shield on them.
@export var tracks := 0          # The Ranger: smells a monster this many open tiles ahead (Party "Tracking").
@export var launcher_attack := 0 # ...attack added to every shot from a bow or slingshot...
@export var shot_growth := 0     # ...+1 shot damage every this many levels (0: never)...
@export var ammo_back := 0.0     # ...and the share of missed arrows and stones left on the floor to pick up.
@export var iron_stomach := false  # Raw and mouldy food never makes them sick (a bite still can).
@export var no_holy_healing := false  # The Necromancer: a holy spell (SpellDef.holy) neither heals nor blesses them. A resurrection still works.
@export var of_the_land := false # The Druid: divine magic that is not the Light's: no holy symbol, no praying, no Turn Undead, never shaken.
@export var aura_defence := 0     # The Paladin: while he lives and his Vow holds, every hero has this much more defence...
@export var keeps_vow := false   # ...and the Vow breaks when a fight ends with a monster that fought in it still alive (Party._judge_vow).
@export var counters := false    # The Monk: strikes back at once at the monster in front whose blow he dodged (Party._counter).
@export var pack_size := 24      # Backpack slots. Under 24 (the Monk: 8) is a light pack: Take all passes them by, and nothing is stowed on them while others have room.
@export var dodge := 0.0         # Chance (0 to 1) that a monster's landed blow finds nobody there. The dodge perks add to it.

@export_group("Levelling")
## What a level gives (Levelling.gains), as HeroStats field -> amount: at every level, and on top at levels 2, 6, 10... and 4, 8, 12...
@export var gains_each := {}
@export var gains_second := {}
@export var gains_fourth := {}
## The scores that suit the class, marked in gold; a roll must have 9 or more in the first. Points put in an odd one get a remark.
@export var key_scores := PackedStringArray()
@export var odd_scores := PackedStringArray()

@export_group("Ability scores")
## The character generator's six scores (8b), 3 to 18. Each effect counts from these starting values (docs/combat_design.md
## "Ability scores and points"), so a hero with them plays as the class always has. Dexterity is in "Crits" below.
@export var strength := 10
@export var constitution := 10
@export var intelligence := 10
@export var wisdom := 10
@export var charisma := 10

@export_group("Crits")
## Crit chance (CombatRules.crit_chance) = crit_base + (dexterity - 10) + weapon bonus + finesse_crit with a finesse
## weapon. Dexterity does nothing else yet. spell_crit is the chance for damage spells instead (0: their spells never crit).
@export var dexterity := 10
@export var crit_base := 0
@export var finesse_crit := 0
@export var spell_crit := 0
## Added to the crit chance against a helpless monster (a held one: StatusDef.helpless), up to CombatRules.HELPLESS_CRIT_CAP:
## a stab in the back. The Thief's is the biggest.
@export var helpless_crit := 10
## How long this hero takes to set a trap, as a share of the trap's set_seconds (the Thief: 0.5, half the time).
@export var trap_set_time := 1.0

@export_group("Portrait")
@export var portrait: Texture2D        # Shown while alive.
@export var portrait_hurt: Texture2D   # Briefly shown (red tint) when hit.
@export var portrait_dead: Texture2D   # Shown once hp reaches 0 (greyed out).
