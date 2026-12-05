extends RefCounted
## LEVELLING TRIAL (levels 1 to 5), in the Demo Level and the test room only. The numbers and nothing else: Party holds the XP
## (Party.add_xp / apply_xp) and the level is worked out from it. The gains are the agreed design's
## (docs/design/expansion_design.md section 2); the CURVE is the trial's own, lower than the design's (0, 150, 400, 800, 1400)
## so that level 5 can be reached in the demo (its monsters are worth 970 XP). Not built: the perks (levels 3 and 5), levelling at
## camp (a level applies at once here), XP for anything but kills, puzzles and legendaries.

const DungeonMap := preload("res://scripts/dungeon_map.gd")

const CURVE := [0, 100, 250, 450, 700]  # Total party XP at levels 1 to 5.
const KILL_XP := {1: 10, 2: 25, 3: 150, 4: 400}  # By MonsterDef.tier.

## By class id: "each" at every level gained, then what a particular level adds on top. Keys are CharacterDef's fields.
const GAINS := {
	"fighter": {"each": {"max_hp": 6}, 2: {"attack": 1}, 4: {"defence": 1}},
	"cleric": {"each": {"max_hp": 5, "max_mana": 2}, 4: {"defence": 1}},
	"thief": {"each": {"max_hp": 4}, 2: {"attack": 1}, 4: {"attack": 1}},
	"mage": {"each": {"max_hp": 3, "max_mana": 3}, 4: {"defence": 1}},
}


## Is XP earned in the level being played? (Levels already gained stay with the party wherever it goes: the camp, a save.)
static func active() -> bool:
	return DungeonMap.level_id == DungeonMap.DEMO_1_PATH or DungeonMap.level_id == DungeonMap.TEST_ROOM_PATH


static func level_for(xp: int) -> int:
	var level := 1
	while level < CURVE.size() and xp >= CURVE[level]:
		level += 1
	return level


## What reaching `level` adds to a hero of this class: field -> amount.
static func gains(class_id: String, level: int) -> Dictionary:
	var table: Dictionary = GAINS.get(class_id, {})
	var out: Dictionary = table.get("each", {}).duplicate()
	for key in table.get(level, {}):
		out[key] = out.get(key, 0) + table[level][key]
	return out
