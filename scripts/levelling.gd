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

## What each level gives a class is data on the class (CharacterDef "Levelling"): see gains().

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
const KEY_SCORE_MIN := 9  # Nobody can start with less than this in the class's first key score.
const ROLLS_PER_SCORE := 2  # One roll and one more; the second stands, better or worse.
const START_POINTS := 5     # To add once all six are rolled; none may take a score over SCORE_MAX.

## The scores a class starts with, as score -> value.
static func class_scores(class_def: Resource) -> Dictionary:
	var out := {}
	for key in SCORES:
		out[key] = int(class_def.get(key))
	return out


## One score: 4d6, the lowest die dropped. The dice are the caller's, never the combat ones.
static func roll_score(dice: RandomNumberGenerator) -> int:
	var rolls := [dice.randi_range(1, 6), dice.randi_range(1, 6), dice.randi_range(1, 6), dice.randi_range(1, 6)]
	return rolls[0] + rolls[1] + rolls[2] + rolls[3] - rolls.min()


## What a hero has done with the dice on the party screen, before anything is rolled. "base" is each score without the points
## added, "rolls" how often each has been thrown (never given back), "rolled" which of them stand as rolled, "added" the points,
## "aside" what RESET put by.
static func new_sheet(scores: Dictionary) -> Dictionary:
	return {"base": scores.duplicate(), "rolls": {}, "rolled": {}, "added": {}, "aside": {}}


static func sheet_scores(sheet: Dictionary) -> Dictionary:
	var out := {}
	for key in SCORES:
		out[key] = int(sheet.base[key]) + int(sheet.added.get(key, 0))
	return out


## The points still to add: none until all six scores have been rolled.
static func points_left(sheet: Dictionary) -> int:
	if sheet.rolled.size() < SCORES.size():
		return 0
	return START_POINTS - sheet.added.values().reduce(func(sum, n): return sum + n, 0)


## The score this class cannot do without.
static func needed_score(class_def: Resource) -> String:
	return class_def.key_scores[0] if not class_def.key_scores.is_empty() else ""


## "" if this class can use these scores, else the line that refuses them.
static func roll_refusal(class_def: Resource, scores: Dictionary) -> String:
	var key := needed_score(class_def)
	if key == "" or int(scores.get(key, KEY_SCORE_MIN)) >= KEY_SCORE_MIN:
		return ""
	return "%s is %d. It must be %d or more." % [SCORE_NAMES[key], int(scores[key]), KEY_SCORE_MIN]


## The kinds of magic (ItemDef.Magic), and how much stronger one step of Charisma makes a Bard's songs (percent).
const ARCANE := 1
const DIVINE := 2
const SONG := 3
const SONG_STEP := 5


## What `n` points spent on a score give (docs/combat_design.md "Ability scores and points"): every point a small step, in a
## repeating cycle. Strength: +1 max damage, +1 min damage, +1% to hit. Dexterity: +1% to hit, +1% crit. Constitution: +1 HP.
## Intelligence (arcane casters) and Wisdom (divine): +1 mana, +1 mana, +1 spell damage / healing. Charisma: 1% of blows each, or
## for a Bard, whose magic is song: +1 mana, +1 mana, songs SONG_STEP % stronger. `magic` is ItemDef.Magic.
## Keys: max_damage, min_damage, hit, crit, hp, mana, spell, heal, charm, song.
static func score_gains(key: String, n: int, magic: int) -> Dictionary:
	if n < 0:  # Rolled under the class's score: the same steps, taken away.
		var lost := score_gains(key, -n, magic)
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
			return {"mana": n - n / 3, "spell": n / 3} if magic == ARCANE else {}
		"wisdom":
			return {"mana": n - n / 3, "heal": n / 3} if magic == DIVINE else {}
		"charisma":
			return {"mana": n - n / 3, "song": n / 3} if magic == SONG else {"charm": n}
	return {}


## What the next point in this score would give, for the points panel ("Next: +1 min damage"); at most 21 characters.
static func next_step(key: String, n: int, at_cap: bool, magic: int) -> String:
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
			return "Next: " + ["+1 mana", "+1 mana", "+1 spell damage"][n % 3] if magic == ARCANE else "No use to this hero."
		"wisdom":
			return "Next: " + ["+1 mana", "+1 mana", "+1 healing"][n % 3] if magic == DIVINE else "No use to this hero."
		"charisma":
			return "Next: " + ["+1 mana", "+1 mana", "+%d%% song power" % SONG_STEP][n % 3] if magic == SONG else "Next: 1% fewer blows"
	return ""


## One line each, the narrator's voice: what a point does. At most 42 characters: it fits across the level-up page.
const SCORE_HINTS := {
	"strength": "Hits harder up close, and lands more.",
	"dexterity": "Better aim, nastier hits. Any weapon.",
	"constitution": "+1 HP. Harder to kill, slower to bury.",
	"intelligence": "Arcane magic: more mana, harder spells.",
	"wisdom": "Divine magic: more mana, better healing.",
	"charisma": "Monsters would rather hit someone else.",
}


## The hint for this score to a hero with this magic: a Bard's Charisma is their music.
static func score_hint(key: String, magic: int) -> String:
	return "Song magic: more mana, stronger songs." if key == "charisma" and magic == SONG else SCORE_HINTS[key]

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
static func gains(class_def: Resource, level: int) -> Dictionary:
	var out: Dictionary = class_def.gains_each.duplicate()
	# The level 2 and level 4 extras come round again every four levels (6, 10, 14, 18 and 8, 12, 16, 20).
	var extra: Dictionary = class_def.gains_second if level % 4 == 2 else (class_def.gains_fourth if level % 4 == 0 else {})
	for key in extra:
		out[key] = out.get(key, 0) + extra[key]
	return out
