extends RefCounted
## The basic demo: a first taste of the game in about five minutes, for heroes of levels 1 and 2 only (DungeonMap.DEMO_BASIC_PATH; the main menu's
## BASIC DEMO). The same shape as levels/floor_1.gd.
##
## The way through: the start corridor -> the first room (two rats) -> the larder north of it, whose lever raises the gate -> the hall -> the crypt
## south of it, where the key lies -> back to the hall, and the camp north of it -> the locked door -> the last room and the stairs. A skull in
## the passage between the gate and the hall is a secret door.
##
## XP IS THE BALANCE. The ten monsters before the camp are worth 115 and level 2 needs 100, so everybody levels at the fire before the last room. The
## whole level is worth 225 with its secret, short of the 250 that level 3 needs. Add a monster and tests/demo_level_test.gd says whether that still holds.

const MAP := [
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 0
	[1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 1
	[1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 2
	[1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 3
	[1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 4
	[1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1],  # 5
	[1, 1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 0, 1, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1],  # 6
	[1, 1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1],  # 7
	[1, 0, 0, 0, 2, 0, 0, 0, 0, 5, 0, 0, 0, 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 4, 1],  # 8
	[1, 1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1],  # 9
	[1, 1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 1],  # 10
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1],  # 11
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 12
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 13
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 14
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 15
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 16
]

const START_TILE := Vector2i(1, 8)
const START_FACING := 3   # East, at the first door.
const MENU_VIEW_CELL := Vector2i(1, 8)

# Wall sconces (x, z, side, state: 0 lit, 1 unlit with a torch, 2 an empty bracket).
const TORCHES := [
	Vector4i(2, 8, 0, 0),
	Vector4i(5, 7, 1, 0),
	Vector4i(8, 10, 3, 0),
	Vector4i(5, 3, 1, 0),
	Vector4i(8, 1, 0, 1),
	Vector4i(10, 8, 2, 0),
	Vector4i(13, 6, 1, 0),
	Vector4i(17, 10, 3, 0),
	Vector4i(17, 3, 3, 0),
	Vector4i(12, 14, 1, 0),
	Vector4i(17, 13, 3, 1),
	Vector4i(20, 6, 1, 0),
	Vector4i(22, 5, 0, 0),
	Vector4i(24, 10, 3, 0),
]

const DOOR_IDS := {
	Vector2i(9, 8): "gate",
}
const LEVERS := [
	{"cell": Vector2i(9, 2), "side": 3, "target": "gate"},  # The larder.
]
const STRUCTURES := [
	{"cell": Vector2i(1, 8), "kind": "tunnel", "side": 1},  # Where the party came in.
	{"cell": Vector2i(15, 2), "kind": "campfire"},
	{"cell": Vector2i(11, 8), "kind": "skull_door", "side": 0},  # The closet (11,6).
	{"cell": Vector2i(14, 13), "kind": "drain"},
]
const SECRETS := [Vector2i(11, 7)]

const ITEMS := [
	{"cell": Vector2i(3, 8), "def": "res://data/items/healing_potion.tres"},  # The start corridor.
	{"cell": Vector2i(5, 10), "def": "res://data/items/leather_cap.tres"},  # The first room.
	{"cell": Vector2i(8, 6), "def": "res://data/items/stale_bread.tres", "count": 2},
	{"cell": Vector2i(5, 1), "def": "res://data/items/spear.tres", "suits": ["spear", "quarterstaff"]},  # The larder: a weapon for the second row.
	{"cell": Vector2i(7, 1), "def": "res://data/items/dried_meat.tres", "count": 2},
	{"cell": Vector2i(9, 4), "def": "res://data/items/healing_potion.tres"},
	{"cell": Vector2i(8, 4), "def": "res://data/items/darts.tres", "count": 4},
	{"cell": Vector2i(11, 6), "def": "res://data/items/scroll_resurrection.tres"},  # Behind the skull.
	{"cell": Vector2i(11, 6), "def": "res://data/items/healing_potion.tres"},
	{"cell": Vector2i(11, 6), "def": "res://data/items/copper_ring.tres"},
	{"cell": Vector2i(13, 10), "def": "res://data/items/bow.tres"},  # The hall.
	{"cell": Vector2i(13, 9), "def": "res://data/items/arrow.tres", "count": 12},
	{"cell": Vector2i(17, 6), "def": "res://data/items/mana_potion.tres"},
	{"cell": Vector2i(13, 4), "def": "res://data/items/withered_apple.tres", "count": 2},  # The camp.
	{"cell": Vector2i(17, 1), "def": "res://data/items/torch.tres"},
	{"cell": Vector2i(17, 15), "def": "res://data/items/key.tres"},  # The crypt: the only key, for the only lock.
	{"cell": Vector2i(12, 15), "def": "res://data/items/leather_leggings.tres"},
	{"cell": Vector2i(12, 12), "def": "res://data/items/scroll.tres"},
	{"cell": Vector2i(17, 12), "def": "res://data/items/healing_potion.tres"},
	{"cell": Vector2i(20, 11), "def": "res://data/items/healing_potion.tres"},  # The last room.
	{"cell": Vector2i(24, 5), "def": "res://data/items/mana_potion.tres"},
	{"cell": Vector2i(24, 11), "def": "res://data/items/scroll.tres"},
]

# Tier 1 but for three: the zombie on the key, and the guard and the shaman before the stairs. Ten before the camp (115 XP), four after it (70).
const MONSTERS := [
	{"cell": Vector2i(7, 7), "def": "res://data/monsters/plague_rat.tres"},  # The first room.
	{"cell": Vector2i(7, 9), "def": "res://data/monsters/plague_rat.tres"},
	{"cell": Vector2i(8, 3), "def": "res://data/monsters/slime.tres"},  # The larder.
	{"cell": Vector2i(6, 2), "def": "res://data/monsters/goblin.tres"},
	{"cell": Vector2i(16, 7), "def": "res://data/monsters/skeleton.tres"},  # The hall.
	{"cell": Vector2i(16, 9), "def": "res://data/monsters/goblin.tres"},
	{"cell": Vector2i(13, 14), "def": "res://data/monsters/slime_acid.tres"},  # The crypt.
	{"cell": Vector2i(17, 14), "def": "res://data/monsters/zombie.tres", "holds": true},  # Over the key.
	{"cell": Vector2i(12, 13), "def": "res://data/monsters/plague_rat.tres"},
	{"cell": Vector2i(15, 14), "def": "res://data/monsters/skeleton.tres"},
	{"cell": Vector2i(22, 6), "def": "res://data/monsters/skeleton.tres"},  # The last room, past the camp and the locked door.
	{"cell": Vector2i(24, 8), "def": "res://data/monsters/red_shaman.tres", "holds": true},  # He throws down the line of the door from behind the guard.
	{"cell": Vector2i(22, 10), "def": "res://data/monsters/slime_acid.tres"},
	{"cell": Vector2i(22, 8), "def": "res://data/monsters/skeleton_guard.tres", "holds": true},  # He stands before the stairs.
]

const CORRUPTION := {}
const PUZZLES := []
const PLATES := []
const SIGNS := []
const ARMED_TRAPS := []
const AMBUSHES := []
const STATIONS := []
const CURSE_ZONES := []
const AREAS := []
const BRAZIERS := []
const RUNES := []
const ALTARS := []
