extends RefCounted
## LEVELLING (levels 1 to 20, about four a dungeon floor over five floors; roadmap phase 7i). The numbers and nothing else: Party holds the XP and awards it from the event bus
## (Party.add_xp), and each hero's level is applied when the player asks for it at a camp fire (Party.level_up). The table is
## docs/design/expansion_design.md section 2. Perks are data on the class (7i.4, below). Not built yet: banter (7i.5).

const DungeonMap := preload("res://scripts/dungeon_map.gd")

## Total party XP at levels 1 to 20. A floor holds about 900 XP, so each of five floors gives about four levels: the first
## floor reaches level 5 at 700, and every level after that needs 250 more.
const CURVE := [0, 100, 250, 450, 700,
		950, 1200, 1450, 1700, 1950,
		2200, 2450, 2700, 2950, 3200,
		3450, 3700, 3950, 4200, 4450]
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
const POINTS_PER_LEVEL := 5
## A score can rise this far above the hero's starting value (rolled or the class's): the cap is score_cap(). 23 Dec 2026.
const SCORE_ROOM := 40
## Saves record this; a hero saved before it (the per-5 rules, cap 100) gets every spent point back once (Party.load_state).
const SCORES_VERSION := 2
const SCORES := ["strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma"]
const SCORE_NAMES := {"strength": "Strength", "dexterity": "Dexterity", "constitution": "Constitution",
		"intelligence": "Intelligence", "wisdom": "Wisdom", "charisma": "Charisma"}
## The highest this hero's score may reach: their starting value + SCORE_ROOM. `start` is anything holding the starting scores
## (Party.Member.start, or a CharacterDef for a hero with the class's own).
static func score_cap(start, key: String) -> int:
	return int(start.get(key)) + SCORE_ROOM


## Rolled scores (the party screen, docs/combat_design.md "The party screen: rolled scores").
const SCORE_MIN := 3
const SCORE_MAX := 18
const KEY_SCORE_MIN := 9  # A roll with less than this in the class's first key score is refused.

## The scores a class starts with, as score -> value.
static func class_scores(class_def: Resource) -> Dictionary:
	var out := {}
	for key in SCORES:
		out[key] = int(class_def.get(key))
	return out


## All six at once: 4d6 each, the lowest die dropped. The dice are the caller's, never the combat ones.
static func roll_scores(dice: RandomNumberGenerator) -> Dictionary:
	var out := {}
	for key in SCORES:
		var rolls := [dice.randi_range(1, 6), dice.randi_range(1, 6), dice.randi_range(1, 6), dice.randi_range(1, 6)]
		out[key] = rolls[0] + rolls[1] + rolls[2] + rolls[3] - rolls.min()
	return out


## The score this class cannot do without.
static func needed_score(class_id: String) -> String:
	return KEY_SCORES[class_id][0] if KEY_SCORES.has(class_id) else ""


## "" if this class can use these scores, else the line that refuses them.
static func roll_refusal(class_id: String, scores: Dictionary) -> String:
	var key := needed_score(class_id)
	if key == "" or int(scores.get(key, KEY_SCORE_MIN)) >= KEY_SCORE_MIN:
		return ""
	return "%s came up %d. It must be %d or more." % [SCORE_NAMES[key], int(scores[key]), KEY_SCORE_MIN]


## What `n` points spent on a score give (docs/combat_design.md "Ability scores and points"): every point a small step, in a
## repeating cycle. Strength: +1 max damage, +1 min damage, +1% to hit. Dexterity: +1% to hit, +1% crit. Constitution: +1 HP.
## Intelligence (arcane casters) and Wisdom (divine): +1 mana, +1 mana, +1 spell damage / healing. Charisma: 1% of blows each.
## Keys: max_damage, min_damage, hit, crit, hp, mana, spell, heal, charm.
static func score_gains(key: String, n: int, arcane: bool, divine: bool) -> Dictionary:
	if n < 0:  # Rolled under the class's score: the same steps, taken away.
		var lost := score_gains(key, -n, arcane, divine)
		for gain in lost:
			lost[gain] = -lost[gain]
		return lost
	match key:
		"strength":
			return {"max_damage": (n + 2) / 3, "min_damage": (n + 1) / 3, "hit": n / 3}
		"dexterity":
			return {"hit": (n + 1) / 2, "crit": n / 2}
		"constitution":
			return {"hp": n}
		"intelligence":
			return {"mana": n - n / 3, "spell": n / 3} if arcane else {}
		"wisdom":
			return {"mana": n - n / 3, "heal": n / 3} if divine else {}
		"charisma":
			return {"charm": n}
	return {}


## What the next point in this score would give, for the points panel ("Next: +1 min damage"); at most 21 characters.
static func next_step(key: String, n: int, at_cap: bool, arcane: bool, divine: bool) -> String:
	if at_cap:
		return "At its limit."
	if n < 0:  # Still under the class's score: the point wins back the last step that was lost.
		n = -n - 1
	match key:
		"strength":
			return "Next: " + ["+1 max damage", "+1 min damage", "+1% to hit"][n % 3]
		"dexterity":
			return "Next: " + ["+1% to hit", "+1% crit"][n % 2]
		"constitution":
			return "Next: +1 HP"
		"intelligence":
			return "Next: " + ["+1 mana", "+1 mana", "+1 spell damage"][n % 3] if arcane else "No use: not a mage."
		"wisdom":
			return "Next: " + ["+1 mana", "+1 mana", "+1 healing"][n % 3] if divine else "No use: not a cleric."
		"charisma":
			return "Next: 1% fewer blows"
	return ""


## One line each, the narrator's voice: what a point does. At most 42 characters: it fits across the level-up page.
const SCORE_HINTS := {
	"strength": "Hits harder up close, and lands more.",
	"dexterity": "Better aim, nastier hits. Any weapon.",
	"constitution": "+1 HP. Harder to kill, slower to bury.",
	"intelligence": "Mage only. More mana, harder spells.",
	"wisdom": "Cleric only. More mana, better healing.",
	"charisma": "Monsters would rather hit someone else.",
}
const KEY_SCORES := {"fighter": ["strength", "constitution"], "cleric": ["wisdom", "constitution"],
		"thief": ["dexterity", "strength"], "mage": ["intelligence", "constitution"]}
## Scores a class has no use for: a point there gets a remark (banter event "odd_score").
const ODD_SCORES := {"fighter": ["intelligence", "wisdom"], "cleric": ["intelligence"],
		"thief": ["intelligence", "wisdom"], "mage": ["strength"]}


## Monsters grow with the party (docs/combat_design.md "Monsters and the party's level"): the level is the highest any hero has
## taken (Party sets it), so a waiting level makes nothing harder. Up to level 5: +15% HP a level, +1 attack and damage every
## second level, +1 defence from level 4. Past 5, gently, so the heroes pull slightly ahead: +10% HP a level, +1 attack every
## fourth, +1 damage every third, +1 defence every sixth.
static var monster_level := 1
const MONSTER_HP_PER_LEVEL := 0.15       # Levels 2 to 5.
const MONSTER_HP_PER_LATE_LEVEL := 0.10  # Levels 6 to 20.


class Scaled:
	var attack := 0
	var defence := 0
	var damage_min := 0
	var damage_max := 0


static func monster_max_hp(def: Resource) -> int:
	var early := mini(monster_level, 5) - 1
	var late := maxi(0, monster_level - 5)
	return ceili(def.max_hp * (1.0 + MONSTER_HP_PER_LEVEL * early + MONSTER_HP_PER_LATE_LEVEL * late) - 0.001)


## A monster's fighting numbers at the party's level, in the shape CombatRules.resolve_attack reads.
static func monster_stats(def: Resource) -> Scaled:
	var early := mini(monster_level, 5) - 1
	var late := maxi(0, monster_level - 5)
	var s := Scaled.new()
	s.attack = def.attack + early / 2 + late / 4
	s.defence = def.defence + (1 if monster_level >= 4 else 0) + late / 6
	s.damage_min = def.damage_min + early / 2 + late / 3
	s.damage_max = def.damage_max + early / 2 + late / 3
	return s


## Perks (7i.4) are data on the class: CharacterDef.perks, PerkDef files in data/perks/. A placeholder (the level 5 ones,
## named only) is never unlocked or shown.

## The perk this class unlocks at exactly `level` as {"id", "name", "text"} (the character sheet), or nothing.
static func perk_at(class_def: Resource, level: int) -> Dictionary:
	for perk in _perks_of(class_def):
		if perk.level == level:
			return {"id": perk.id, "name": perk.display_name, "text": perk.text}
	return {}


## Every perk a hero of this class has at `level` (PerkDefs, lowest level first). Where the class offers a choice at a level (two
## perks there), only the one in `choices` (level -> perk id) counts, and none until one is picked.
static func perks_at(class_def: Resource, level: int, choices := {}) -> Array:
	var out := []
	for p in _perks_of(class_def):
		if p.level > level:
			continue
		if perk_options(class_def, p.level).size() > 1 and str(choices.get(p.level, "")) != p.id:
			continue  # A choice not taken (or not yet made).
		out.append(p)
	return out


## The perks this class offers at exactly `level`: none, one, or two to choose from.
static func perk_options(class_def: Resource, level: int) -> Array:
	return _perks_of(class_def).filter(func(p): return p.level == level)  # for p in perks: if p.level == level: keep it


static func _perks_of(class_def: Resource) -> Array:
	if class_def == null or class_def.get("perks") == null:
		return []
	return class_def.perks.filter(func(p): return p != null and not p.placeholder)  # for p in perks: skip nulls and placeholders


static func level_for(xp: int, curve: Array) -> int:
	var level := 1
	while level < curve.size() and xp >= curve[level]:
		level += 1
	return level


## What reaching `level` adds to a hero of this class: field -> amount.
static func gains(class_id: String, level: int) -> Dictionary:
	var table: Dictionary = GAINS.get(class_id, {})
	var out: Dictionary = table.get("each", {}).duplicate()
	# The level 2 and level 4 extras come round again every four levels (6, 10, 14, 18 and 8, 12, 16, 20).
	var extra := 2 if level % 4 == 2 else (4 if level % 4 == 0 else 0)
	for key in table.get(extra, {}):
		out[key] = out.get(key, 0) + table[extra][key]
	return out
