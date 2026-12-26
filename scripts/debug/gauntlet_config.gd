extends Resource
## HOW TOUGH EACH ZONE OF THE GAUNTLET IS (levels/gauntlet.gd): the file to edit is data/debug/gauntlet.tres. One number a zone, 1.0 = as in the game.
## It is DungeonMap.tuning while that level is in use and nothing else reads it, so floor 1 never changes.
##
## HP and damage come on top of the game's own growth with the party's level. XP is set so that the party passes levels 3, 5, 9, 13 and 17 at camps
## 1 to 5 whoever is in it (a gate opens only once its zone is cleared, so everybody earns the same): tests/gauntlet_test.gd adds it up.

const Levelling := preload("res://scripts/levelling.gd")
const LEVEL := "res://levels/gauntlet.gd"
const CAMP_LEVELS := [3, 5, 9, 13, 17]   # The level waiting at each camp.

@export var hp: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
@export var damage: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
@export var xp: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]

static var save_dir := "user://gauntlet/"   # A var so tests use their own.


## The zone (0 to 5) this tile belongs to, its camp included. The corridor between zones 3 and 4 is zone 4's.
func zone_of(cell: Vector2i) -> int:
	var zones: Array = load(LEVEL).ZONES
	for i in zones.size():
		if zones[i].rect.has_point(cell):
			return i
	return 3


func scale_hp(most: int, zone: int) -> int:
	return maxi(1, roundi(most * hp[zone]))


## `numbers` is a Levelling.Scaled: changed in place.
func scale_damage(numbers: Object, zone: int) -> void:
	numbers.damage_min = maxi(1, roundi(numbers.damage_min * damage[zone]))
	numbers.damage_max = maxi(numbers.damage_min, roundi(numbers.damage_max * damage[zone]))


func scale_xp(amount: int, cell: Vector2i) -> int:
	return maxi(1, roundi(amount * xp[zone_of(cell)]))


## The save of the last camp this run reached. Before the first camp there is none (the file never exists).
func save_slot() -> String:
	return camp_file(int(load("res://scripts/dungeon_map.gd").flag("gauntlet.camp", 0)))


static func camp_file(camp: int) -> String:
	return save_dir + "camp_%d.json" % camp


## The XP a cleared zone pays: its monsters, its ambushes and the opening of its gate.
func zone_xp(zone: int) -> int:
	var level: GDScript = load(LEVEL)
	var total := roundi(Levelling.PUZZLE_XP * xp[zone])
	var monsters: Array = level.MONSTERS.filter(func(e): return zone_of(e.cell) == zone)
	for a in level.AMBUSHES:
		if zone_of(a.triggers[0]) == zone:
			total += roundi(Levelling.AMBUSH_XP * xp[zone])
			monsters += a.monsters
	for e in monsters:
		total += roundi(int(Levelling.KILL_XP[load(e.def).tier]) * xp[zone])
	return total


## All the XP earned by the time the party stands in camp 1 to 5.
func xp_at_camp(camp: int) -> int:
	return range(camp).reduce(func(sum, zone): return sum + zone_xp(zone), 0)
