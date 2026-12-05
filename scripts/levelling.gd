extends RefCounted
## LEVELLING (levels 1 to 5, roadmap phase 7i). The numbers and nothing else: Party holds the XP and awards it from the event bus
## (Party.add_xp), and each hero's level is applied at a camp or the stairs (Party.level_up). The table is
## docs/design/expansion_design.md section 2. Not built yet: the perks (7i.4), banter (7i.5).

const DungeonMap := preload("res://scripts/dungeon_map.gd")

const CURVE := [0, 150, 400, 800, 1400]  # Total party XP at levels 1 to 5, the agreed design.
## The Demo Level and test room use a lower curve, so level 5 can be reached there (the demo's monsters are worth 970 XP).
const SHORT_CURVE := [0, 100, 250, 450, 700]
const KILL_XP := {1: 10, 2: 25, 3: 150, 4: 400}  # By MonsterDef.tier.
const AMBUSH_XP := 60     # An ambush survived: all its monsters dead.
const PUZZLE_XP := 50
const SECRET_XP := 40     # A wall in the level's SECRETS broken or purified.
const LEGENDARY_XP := 30
const REMAINS_XP := 5

## By class id: "each" at every level gained, then what a particular level adds on top. Keys are HeroStats' fields.
const GAINS := {
	"fighter": {"each": {"max_hp": 6}, 2: {"attack": 1}, 4: {"defence": 1}},
	"cleric": {"each": {"max_hp": 5, "max_mana": 2}, 4: {"defence": 1}},
	"thief": {"each": {"max_hp": 4}, 2: {"attack": 1}, 4: {"attack": 1}},
	"mage": {"each": {"max_hp": 3, "max_mana": 3}, 4: {"defence": 1}},
}

## Ability scores and points (7i.6; docs/combat_design.md "Ability scores and points").
const POINTS_PER_LEVEL := 3
const SCORE_CAP := 18
const SCORES := ["strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma"]
const SCORE_NAMES := {"strength": "Strength", "dexterity": "Dexterity", "constitution": "Constitution",
		"intelligence": "Intelligence", "wisdom": "Wisdom", "charisma": "Charisma"}
## One line each, the narrator's voice: what a point does.
const SCORE_HINTS := {
	"strength": "Hits harder up close. Every second point is +1 damage.",
	"dexterity": "+2% to hit with any weapon, +1% crit.",
	"constitution": "+2 HP. Harder to kill, slower to bury.",
	"intelligence": "Mage only: +1 mana. Every second point, +1 spell damage.",
	"wisdom": "Cleric only: +1 mana. Every second point, +1 healing.",
	"charisma": "Monsters would rather hit someone else.",
}
const KEY_SCORES := {"fighter": ["strength", "constitution"], "cleric": ["wisdom", "constitution"],
		"thief": ["dexterity", "strength"], "mage": ["intelligence", "constitution"]}
## Scores a class has no use for: a point there gets a remark (banter event "odd_score").
const ODD_SCORES := {"fighter": ["intelligence", "wisdom"], "cleric": ["intelligence"],
		"thief": ["intelligence", "wisdom"], "mage": ["strength"]}


## Monsters grow with the party (docs/combat_design.md "Monsters and the party's level"): the level is the highest any hero has
## taken (Party sets it), so a waiting level makes nothing harder. Per level above 1: +15% HP; +1 attack and +1 damage every second
## level; +1 defence from level 4.
static var monster_level := 1
const MONSTER_HP_PER_LEVEL := 0.15


class Scaled:
	var attack := 0
	var defence := 0
	var damage_min := 0
	var damage_max := 0


static func monster_max_hp(def: Resource) -> int:
	return ceili(def.max_hp * (1.0 + MONSTER_HP_PER_LEVEL * (monster_level - 1)))


## A monster's fighting numbers at the party's level, in the shape CombatRules.resolve_attack reads.
static func monster_stats(def: Resource) -> Scaled:
	var k := monster_level - 1
	var s := Scaled.new()
	s.attack = def.attack + k / 2
	s.defence = def.defence + (1 if monster_level >= 4 else 0)
	s.damage_min = def.damage_min + k / 2
	s.damage_max = def.damage_max + k / 2
	return s


## Perks a level unlocks, by class id: {"level": 3, "name": ..., "text": ...}. Empty until 7i.4 adds the four, so the camp's
## perk panel never shows one that does nothing.
static var PERKS := {}


## The perk this class unlocks at `level`, or nothing.
static func perk_at(class_id: String, level: int) -> Dictionary:
	var perk: Dictionary = PERKS.get(class_id, {})
	return perk if int(perk.get("level", 0)) == level else {}


## Does a run that starts in the level in use now take the short curve? (Party keeps the answer, and saves it, so a trip to
## the camp zone does not change it.)
static func short_curve_here() -> bool:
	return DungeonMap.level_id == DungeonMap.DEMO_1_PATH or DungeonMap.level_id == DungeonMap.TEST_ROOM_PATH


static func level_for(xp: int, curve: Array) -> int:
	var level := 1
	while level < curve.size() and xp >= curve[level]:
		level += 1
	return level


## What reaching `level` adds to a hero of this class: field -> amount.
static func gains(class_id: String, level: int) -> Dictionary:
	var table: Dictionary = GAINS.get(class_id, {})
	var out: Dictionary = table.get("each", {}).duplicate()
	for key in table.get(level, {}):
		out[key] = out.get(key, 0) + table[level][key]
	return out
