extends RefCounted
## ESTATE: a short walkway in the "damp estate" look (THEME "estate": breeze-block walls, brick pavers, a concrete ceiling; tools/art/gen_estate_tiles.py from the
## user's photo collage). West corridor -> a small plaza with a drain grate -> east corridor that ends in an underpass going on into the dark; stairs north of the plaza.
## A look prototype reached from the main menu (ESTATE): it cannot be saved.

const THEME := "estate"

const MAP := [
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 4, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
]

const START_TILE := Vector2i(1, 6)
const START_FACING := 3   # East, down the walkway.
const MENU_VIEW_CELL := Vector2i(1, 6)

# Lit wall sconces (x, z, side, state): along both corridors and over the plaza.
const TORCHES := [
	Vector4i(4, 6, 0, 0),
	Vector4i(7, 6, 2, 0),
	Vector4i(10, 3, 0, 0),
	Vector4i(14, 9, 2, 0),
	Vector4i(12, 2, 1, 0),
	Vector4i(18, 6, 0, 0),
	Vector4i(21, 6, 2, 0),
	Vector4i(24, 6, 0, 0),
]

const CORRUPTION := {}
const PUZZLES := []
const DOOR_IDS := {}
const PLATES := []
const LEVERS := []
const STRUCTURES := [
	{"cell": Vector2i(12, 6), "kind": "drain"},
	{"cell": Vector2i(24, 6), "kind": "tunnel", "side": 3},
]
const ITEMS := [
	{"cell": Vector2i(6, 6), "def": "res://data/items/healing_potion.tres"},
	{"cell": Vector2i(11, 8), "def": "res://data/items/torch.tres"},
]
const MONSTERS := [
	{"cell": Vector2i(13, 4), "def": "res://data/monsters/slime.tres"},
	{"cell": Vector2i(20, 6), "def": "res://data/monsters/skeleton.tres"},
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
