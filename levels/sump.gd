extends RefCounted
## THE SUMP: the slime level (THEME "slime": the dungeon's own stone, floor and ceiling smothered in slime; tools/art/gen_slime_tiles.py), the home of the
## giant slug. The start corridor (a sewer tunnel behind the party) -> the outflow chamber (A) -> a long passage east into the slug hall (C, with a
## drain a tentacle rises from) -> the stairs room (E) north of it. Side rooms: the north cistern (B, door (8,5)) and the south sump (D, door (9,13)).
## A look prototype reached from the main menu (THE SUMP, debug builds only): it cannot be saved.

const THEME := "slime"

const MAP := [
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 4, 1],
	[1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	[1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
]

const START_TILE := Vector2i(1, 8)
const START_FACING := 3   # East, out of the tunnel.
const MENU_VIEW_CELL := Vector2i(1, 8)

# Wall sconces (x, z, side, state: 0 lit, 1 unlit with a torch, 2 an empty bracket).
const TORCHES := [
	Vector4i(2, 8, 0, 0),
	Vector4i(6, 7, 1, 0),
	Vector4i(11, 11, 2, 1),
	Vector4i(5, 1, 0, 0),
	Vector4i(15, 6, 1, 0),
	Vector4i(22, 9, 3, 0),
	Vector4i(18, 13, 2, 2),
	Vector4i(20, 1, 0, 0),
	Vector4i(8, 16, 2, 0),
	Vector4i(4, 15, 1, 1),
]

const CORRUPTION := {}
const PUZZLES := []
const DOOR_IDS := {}
const PLATES := []
const LEVERS := []
const STRUCTURES := [
	{"cell": Vector2i(1, 8), "kind": "tunnel", "side": 1},   # The sewer the party came up out of.
	{"cell": Vector2i(3, 2), "kind": "tunnel", "side": 1},
	{"cell": Vector2i(22, 12), "kind": "tunnel", "side": 3},
	{"cell": Vector2i(9, 8), "kind": "drain"},
	{"cell": Vector2i(16, 7), "kind": "drain"},
	{"cell": Vector2i(7, 15), "kind": "drain"},
	{"cell": Vector2i(19, 10), "kind": "tentacle_drain", "tentacle": true},
]
const ITEMS := [
	{"cell": Vector2i(4, 8), "def": "res://data/items/healing_potion.tres"},
	{"cell": Vector2i(7, 10), "def": "res://data/items/oil_flask.tres"},
	{"cell": Vector2i(11, 6), "def": "res://data/items/healing_potion.tres"},
	{"cell": Vector2i(3, 1), "def": "res://data/items/dried_meat.tres"},
	{"cell": Vector2i(9, 1), "def": "res://data/items/healing_potion.tres"},
	{"cell": Vector2i(4, 16), "def": "res://data/items/oil_flask.tres"},
	{"cell": Vector2i(12, 16), "def": "res://data/items/stale_bread.tres"},
	{"cell": Vector2i(10, 14), "def": "res://data/items/bear_trap.tres"},
	{"cell": Vector2i(15, 13), "def": "res://data/items/healing_potion.tres"},
	{"cell": Vector2i(22, 5), "def": "res://data/items/mana_potion.tres"},
	{"cell": Vector2i(13, 9), "def": "res://data/items/torch.tres"},
]
const MONSTERS := [
	{"cell": Vector2i(10, 7), "def": "res://data/monsters/slime.tres"},
	{"cell": Vector2i(6, 2), "def": "res://data/monsters/slug.tres"},
	{"cell": Vector2i(4, 3), "def": "res://data/monsters/plague_rat.tres"},
	{"cell": Vector2i(8, 1), "def": "res://data/monsters/plague_rat.tres"},
	{"cell": Vector2i(18, 7), "def": "res://data/monsters/slug.tres"},
	{"cell": Vector2i(20, 12), "def": "res://data/monsters/slug.tres"},
	{"cell": Vector2i(21, 6), "def": "res://data/monsters/slime_acid.tres"},
	{"cell": Vector2i(11, 15), "def": "res://data/monsters/slug.tres"},
	{"cell": Vector2i(6, 15), "def": "res://data/monsters/slime.tres"},
	{"cell": Vector2i(5, 14), "def": "res://data/monsters/plague_rat.tres"},
	{"cell": Vector2i(20, 2), "def": "res://data/monsters/slug.tres"},
]
const SIGNS := []
const ARMED_TRAPS := []
const AMBUSHES := []
const STATIONS := []
const CURSE_ZONES := []
const AREAS := []
const BRAZIERS := []
const RUNES := []
const ALTARS := []
const SECRETS := []
