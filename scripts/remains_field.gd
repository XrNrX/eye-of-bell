extends Node3D
## The fallen adventurers on the level (roadmap 7j; DungeonMap.REMAINS): a body slumped against a wall of a floor tile. It blocks nothing.
## F facing its tile, or a click, searches it, once (Player._search_remains -> search). Rules: docs/combat_design.md "Fallen adventurers".
##   {"cell": the floor tile, "side": the wall it leans on (0 north, 1 west, 2 south, 3 east), "look": 1 to 4, "kind": what it holds}
## `kind`, with what it needs:
##   ""          (or no kind) chance decides when it is searched: CHANCES, then FINDS
##   "items"     "items": [{"def": item file, "count": 1}], laid on its tile; without "items", one thing out of FINDS
## Any other kind may have "items" too: they are laid on its tile as well.
##   "note"      "text": what is written. Never by chance. It can be read again.
##   "nothing"   somebody was here first
##   "bite"      a bear trap shuts on the searcher (BITE damage) and is theirs to take
##   "sits_up"   the body is a skeleton, and gets up. Never put one within AMBUSH_CLEAR tiles of an ambush (chance never does).
## What came of it is DungeonMap.remains_searched (cell -> kind), saved with the dungeon.
## A child of the dungeon ("Remains"), made by dungeon_builder.gd; lit by sprite_lighting.gd. Art: tools/art/gen_remains.py.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")
const Events := preload("res://scripts/game_events.gd")
const ItemStack := preload("res://scripts/item_stack.gd")
const SaveData := preload("res://scripts/save_data.gd")

const ART := "res://art/remains/body_%d%s.png"
const PIXEL := 0.0058       # World units per art pixel: a sitting body comes to about 0.9, as finely drawn as the monsters.
const TO_WALL := 0.48       # How far from the tile's middle towards its wall: its back is to it, and no edge goes into the stone.
const DIRS: Array[Vector3] = [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)]

const KINDS := ["items", "note", "nothing", "bite", "sits_up"]
const CHANCES := {"items": 55, "nothing": 25, "bite": 12, "sits_up": 8}  # Out of 100, for a body whose kind is left to chance.
## What chance finds: [weight, item file name, fewest, most].
const FINDS := [
	[16, "stale_bread", 1, 2],
	[10, "dried_meat", 1, 1],
	[12, "candle", 1, 2],
	[12, "arrow", 4, 8],
	[10, "stone", 4, 8],
	[10, "healing_potion", 1, 1],
	[7, "mana_potion", 1, 1],
	[7, "oil_flask", 1, 1],
	[6, "dagger", 1, 1],
	[4, "leather_cap", 1, 1],
	[3, "bedroll", 1, 1],
	[3, "copper_ring", 1, 1],
]
const BITE := Vector2i(1, 3)
const AMBUSH_CLEAR := 4
const TRAP := "res://data/items/bear_trap.tres"
const SKELETON := "res://data/monsters/skeleton.tres"

var bodies := []   # {"cell", "sprite", "entry"}


func _ready() -> void:
	for entry in DungeonMap.REMAINS:
		var s := Sprite3D.new()
		s.pixel_size = PIXEL
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		s.shaded = false
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s)
		bodies.append({"cell": entry.cell, "sprite": s, "entry": entry})
	sync()


## Every body as the run state has it: whole, turned over, or gone.
func sync() -> void:
	for b in bodies:
		var s: Sprite3D = b.sprite
		s.texture = load(ART % [b.entry.get("look", 1), "_searched" if DungeonMap.remains_searched.has(b.cell) else ""])
		s.position = DungeonMap.cell_to_world(b.cell) + DIRS[b.entry.side] * TO_WALL + Vector3(0, s.texture.get_height() * PIXEL / 2.0, 0)


## Not drawn under the party's own feet, nor once it has got up.
func _process(_delta: float) -> void:
	for b in bodies:
		b.sprite.visible = DungeonMap.player_cell != b.cell and DungeonMap.remains_searched.get(b.cell, "") != "sits_up"


## The body on this tile (a `bodies` entry), or {}. One that got up is not there any more.
func body_at(cell: Vector2i) -> Dictionary:
	for b in bodies:
		if b.cell == cell and DungeonMap.remains_searched.get(cell, "") != "sits_up":
			return b
	return {}


## `m` searches the unsearched body on this tile. Returns {"kind", "stacks" (what was laid on the tile), "text" (a note's)}, or {}.
## Everything is done and said here but a note, which the player opens (Player._search_remains).
func search(cell: Vector2i, party: Node, m) -> Dictionary:
	var b := body_at(cell)
	if b.is_empty() or DungeonMap.remains_searched.has(cell):
		return {}
	var dungeon := get_parent()
	var kind: String = b.entry.get("kind", "")
	if kind == "":
		kind = roll_kind(cell)
	var found := {"kind": kind, "stacks": [], "text": b.entry.get("text", "")}
	DungeonMap.remains_searched[cell] = kind
	for i in b.entry.get("items", [roll_find()] if kind == "items" else []):
		found.stacks.append(ItemStack.of(load(i.def), i.get("count", 1)))
	match kind:
		"note":
			_say("%s goes through the satchel." % m.name())
		"nothing":
			_say("The pockets are empty. Somebody was here first.")
		"items":
			_say("%s goes through the satchel." % m.name())
		"bite":
			found.stacks.append(ItemStack.of(load(TRAP), 1))
			_say("Iron jaws close on %s's hand." % m.name())
			get_tree().call_group("audio", "play", "trap_snap")
			get_tree().call_group("spell_effects", "trap_snap", cell)
		"sits_up":
			var risen: Node = dungeon.spawn_monster(load(SKELETON), cell)
			risen.attack_cooldown = risen.def.attack_interval  # It has to get up first: a full wait before its first blow.
			_say("The dead one sits up.")
	if not b.entry.get("items", []).is_empty() or kind == "items":
		_say("Inside: %s." % ", ".join(found.stacks.filter(func(s): return kind != "bite" or s.def.resource_path != TRAP).map(func(s): return s.label())))
		get_tree().call_group("audio", "play", "pickup")
	sync()
	for stack in found.stacks:
		dungeon.place_item(cell, stack)
	Events.send(get_tree(), "remains_searched", [kind, m.hero_index])
	if kind == "bite":  # Last: it may kill.
		party.hurt(m, CombatRules.rng().randi_range(BITE.x, BITE.y), "trap")
	return found


func _say(text: String) -> void:
	get_tree().call_group("hud", "show_message", text)


## Chance decides what a body holds. Nothing gets up beside an ambush: one scare at a time.
static func roll_kind(cell: Vector2i) -> String:
	var at := CombatRules.rng().randi_range(1, 100)
	for kind in CHANCES:
		at -= CHANCES[kind]
		if at <= 0:
			return "nothing" if kind == "sits_up" and DungeonMap.ambush_trigger_near(cell, AMBUSH_CLEAR) else kind
	return "nothing"


## One thing out of FINDS, as an `items` entry.
static func roll_find() -> Dictionary:
	var total := 0
	for f in FINDS:
		total += f[0]
	var at := CombatRules.rng().randi_range(1, total)
	for f in FINDS:
		at -= f[0]
		if at <= 0:
			return {"def": "res://data/items/%s.tres" % f[1], "count": CombatRules.rng().randi_range(f[2], f[3])}
	return {}


func save_state() -> Array:
	return DungeonMap.remains_searched.keys().map(func(c): return {"cell": SaveData.cell_to_data(c), "kind": DungeonMap.remains_searched[c]})


static func validate_state(list) -> String:
	return SaveData.each(list, func(e): return "" if e is Dictionary and SaveData.is_cell(e.get("cell")) and e.get("kind") in KINDS else "The saved remains are damaged.")


func load_state(list: Array) -> void:
	DungeonMap.remains_searched.clear()
	for e in list:
		DungeonMap.remains_searched[SaveData.data_to_cell(e.cell)] = e.kind
	sync()
