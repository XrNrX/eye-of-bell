extends CanvasLayer
## Debug tools: F12 opens or leaves the test room, and inside it the debug keys and a toggleable help overlay (H).
## Debug builds only: game_view.gd adds this node when DungeonMap.test_room_available() says so, and this file (with the whole
## scripts/debug folder and levels/) is left out of release exports (export_presets.cfg exclude_filter).
##
## Keys (only inside the test room, so they never clash with play): H help, G god mode, R refill HP and mana, X +500 XP,
## U level up the party, Z kill all monsters, V spawn a monster in front (a pop-up list), T teleport to a station (a pop-up
## list), B banter, N fog, J screen shake, P spell and torch shadows, ` (backtick) the look (wall, floor and ceiling pictures): classic, estate, slime, round again. Monster pacing: O picks a value (step interval, reaction
## delay, arrival recovery, flank delay), [ and ] lower or raise it by 0.1 s on every monster kind at once (the loaded
## MonsterDefs, so live monsters feel it on their next move; never saved: copy what feels right into data/monsters/*.tres),
## Y puts the values from the files back, ; spawns a pack of three skeletons ahead. \\ lifts the light room's curse zone or puts it back. Camp survival: , wounds, drains and sickens the party, . makes camp without a bedroll (again while resting: something breaks the rest). Hit effects: - plays the next monster kind's
## hit effect (MonsterDef.hit_effect) across the view, from the front, the left, the right and behind in turn, with no damage. Held monster: 9 holds the monster in front
## (Hold Monster's status and time, with no resistance roll and no mana), 0 frees every held monster. X calls Party.add_xp (+500 XP), U Party.grant_level
## (just enough XP for the next level, which waits for the camp fire). A new system gets a station in levels/test_room.gd and, if it needs one, a key here.
##
## On arriving, every item in data/items is put in the heroes' backpacks (one of each, full stacks of stackables, shared round the
## party; their hands are left alone), for quick access. The item table still has one of each on the floor.
##
## The ambush corridor is a real ambush (ambush_field.gd): beaten, it is armed again once the party is well away; F11 springs the nearest.

const SlimeSwarm := preload("res://scripts/slime_swarm.gd")
const ClassList := preload("res://scripts/class_list.gd")
const Puzzles := preload("res://scripts/puzzles.gd")
const ItemDef := preload("res://scripts/item_def.gd")
const UiLayout := preload("res://scripts/ui_layout.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Levelling := preload("res://scripts/levelling.gd")
const Events := preload("res://scripts/game_events.gd")
const Settings := preload("res://scripts/settings.gd")
const SpellEffectsConfigScript := preload("res://scripts/spell_effects_config.gd")
const FONT := preload("res://art/fonts/PressStart2P-Regular.ttf")
const MONSTER_DIR := "res://data/monsters"
const ITEM_DIR := "res://data/items"
const ItemStack := preload("res://scripts/item_stack.gd")
const PACING_FIELDS := [["step_interval", "STEP"], ["reaction_delay", "REACTION"], ["arrival_recovery", "RECOVERY"], ["flank_after", "FLANK DELAY"]]
const PACING_STEP := 0.1
const PACK_MONSTER := "res://data/monsters/skeleton.tres"
const FAKES := ["skull", "bat", "wall"]  # The double tap's fake-out goes round these.
const REARM_DISTANCE := 8  # A beaten ambush is armed again once the party is this far from its trigger.
const HOLD_SPELL := "res://data/spells/hold_monster.tres"
const Rewind := preload("res://scripts/debug/rewind.gd")  # PROTOTYPE: hold Backspace to turn time back.
var rewind: Node
## Polymorph All (data/debug/polymorph_all.tres): every monster in sight turns into a chicken for a while. A test room spell only:
## added to the spellbook while the room's tools live, as Rewind is, and the book given back as it was when they go.
## A stand-in class ability (C.2): the Fighter can hobble the monster in front while the room's tools live.
const TEST_ABILITY := "res://data/debug/test_ability.tres"
const TEST_ABILITY_CLASS := "res://data/party/fighter.tres"
var _class_abilities: Array[Resource] = []
const POLYMORPH_SPELL := "res://data/debug/polymorph_all.tres"
const SPELLBOOK := "res://data/items/spellbook.tres"
var _book_spells: Array[Resource] = []
var _book_changed := false

const INK := Color("0b0a10")
const STONE_900 := Color("14131b")
const STONE_700 := Color("2a2937")
const RUST_500 := Color("7c4426")
const BONE_300 := Color("c9c0a4")
const BONE_500 := Color("9b9278")
const TORCH_300 := Color("f5cf80")

var in_room := false
var help: PanelContainer
var help_label: Label
var puzzle_panel: PanelContainer
var puzzle_label: Label
var menu: Control
var god := false
var help_clock := 0.0
var banter_on := true
var fog_on := true
var shake_on := true
var last_cell := Vector2i(-99, -99)
var tune_index := 0       # Which of PACING_FIELDS [ and ] change.
var hit_fx_turn := 0      # Which monster kind's hit effect (and which side) - plays next.


func _ready() -> void:
	layer = 14  # Help overlay only (pop-ups go through the pop-up layer, 16, which must stay above every HUD layer).
	process_mode = Node.PROCESS_MODE_ALWAYS
	in_room = DungeonMap.level_path == DungeonMap.TEST_ROOM_PATH
	if not in_room:
		return
	fog_on = Settings.fog
	shake_on = _feel().screen_shake_enabled
	_build_help()
	var book: Resource = load(SPELLBOOK)
	_book_spells = book.spells
	_book_changed = true
	rewind = Rewind.new()
	add_child(rewind)
	var with_polymorph: Array[Resource] = book.spells.duplicate()
	with_polymorph.append(load(POLYMORPH_SPELL))
	book.spells = with_polymorph  # (Every spellbook is this one resource.)
	var able: Resource = load(TEST_ABILITY_CLASS)
	_class_abilities = able.abilities
	var with_test: Array[Resource] = able.abilities.duplicate()
	with_test.append(load(TEST_ABILITY))
	able.abilities = with_test  # (Every Fighter is this one resource.)
	_stock_backpacks.call_deferred()  # (Deferred: the party gives out its starting kit in its own _ready.)
	_say("Test room. H shows the debug keys.")


func _exit_tree() -> void:
	if _book_changed:
		load(TEST_ABILITY_CLASS).abilities = _class_abilities
		load(SPELLBOOK).spells = _book_spells  # Polymorph All (and Rewind) leave the book with the room.


func _process(delta: float) -> void:
	if help != null and help.visible:  # The fight line changes by itself: redraw the overlay a few times a second.
		help_clock -= delta
		if help_clock <= 0.0:
			help_clock = 0.2
			_refresh_help()
	if not in_room or DungeonMap.player_cell == last_cell:
		return
	last_cell = DungeonMap.player_cell
	var field: Node = _ambushes()
	for a in DungeonMap.AMBUSHES:
		if field != null and DungeonMap.ambush_state(a) == "done" and _steps_from(a, last_cell) > REARM_DISTANCE:
			if a.has("fake"):  # The next kind of bang.
				a.fake = FAKES[(FAKES.find(a.fake) + 1) % FAKES.size()]
			field.rearm(a.id)


func _ambushes() -> Node:
	return get_tree().get_first_node_in_group("ambushes")


## Tiles from here to an ambush's nearest trigger.
func _steps_from(a: Dictionary, cell: Vector2i) -> int:
	return a.triggers.map(func(t): return absi(t.x - cell.x) + absi(t.y - cell.y)).min()


## F11: the party is put on the nearest ambush's trigger tile and it springs, armed or not.
func _spring_nearest() -> void:
	var field := _ambushes()
	if field == null or field.pending() or DungeonMap.AMBUSHES.is_empty():
		_say("No ambush to spring.")
		return
	var here: Vector2i = DungeonMap.player_cell
	var near: Array = DungeonMap.AMBUSHES.duplicate()
	near.sort_custom(func(x, y): return _steps_from(x, here) < _steps_from(y, here))
	var a: Dictionary = near[0]
	var free: Array = a.triggers.filter(func(t): return not DungeonMap.is_occupied(t))
	if free.is_empty() or not field.living(a.id).is_empty():
		_say("That ambush is still being fought.")
		return
	field.rearm(a.id)
	get_tree().get_first_node_in_group("player").restore(free[0], get_tree().get_first_node_in_group("player").facing)
	field.spring(a.id)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F12:
		get_viewport().set_input_as_handled()
		DungeonMap.use_level("" if in_room and not DungeonMap.test_room_only() else DungeonMap.TEST_ROOM_PATH)
		get_tree().paused = false
		get_tree().reload_current_scene()
		return
	if not in_room:
		return
	if event.keycode == KEY_ESCAPE and is_instance_valid(menu):
		_close_menu()
		get_viewport().set_input_as_handled()
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or get_tree().paused:
		return
	var handled := true
	match event.keycode:
		KEY_H:
			help.visible = not help.visible
		KEY_G:
			god = not god
			_party().god_mode = god
			_say("God mode %s." % ("on: nothing can hurt the party" if god else "off"))
		KEY_R:
			_refill()
		KEY_X:
			_party().add_xp(500, "test")
		KEY_U:
			_party().grant_level()
		KEY_APOSTROPHE:
			_open_fake_level_list()
		KEY_K:
			_open_perk_jump_list()
		KEY_Z:
			_kill_all()
		KEY_F2:
			_raise_minion()
		KEY_F3:
			_open_class_list()
		KEY_F7:
			DungeonMap.remains_searched.clear()
			get_tree().get_first_node_in_group("dungeon").remains.sync()
			_say("Every body is whole again.")
		KEY_F4:
			_fill_rage()
		KEY_INSERT:
			_ranger_target()
		KEY_PAGEUP:
			_lay_corpse()
		KEY_PAGEDOWN:
			_sure_dodge()
		KEY_END:
			_next_enchantment()
		KEY_F1:
			_judgement_or_vow()
		KEY_DELETE:
			_next_shape()
		KEY_HOME:
			_next_song()
		KEY_V:
			_open_spawn_list()
		KEY_T:
			_open_teleport_list()
		KEY_B:
			banter_on = not banter_on
			var b := get_tree().get_first_node_in_group("banter")
			if b:
				b.enabled = banter_on
			_say("Banter %s." % ("on" if banter_on else "off"))
		KEY_N:
			fog_on = not fog_on
			var env_node := get_parent().get_node_or_null("WorldEnvironment")
			if env_node:
				SpellEffectsConfigScript.apply_environment(env_node.environment, fog_on)  # (Not saved: Settings.fog is untouched.)
			_say("Fog %s." % ("on" if fog_on else "off"))
		KEY_QUOTELEFT:  # Backtick: the wall, floor and ceiling pictures go round the looks: the classic dungeon, the damp estate, the slime level.
			var dungeon := get_tree().get_first_node_in_group("dungeon")
			if dungeon != null:
				var looks := ["", "estate", "slime"]
				dungeon.set_theme(looks[(looks.find(DungeonMap.theme) + 1) % looks.size()])
				_say({"": "Classic dungeon look.", "estate": "Estate look.", "slime": "Slime look."}[DungeonMap.theme])
		KEY_J:
			shake_on = not shake_on
			_feel().screen_shake_enabled = shake_on
			_say("Screen shake %s." % ("on" if shake_on else "off"))
		KEY_P:
			Settings.spell_shadows = not Settings.spell_shadows  # (Not saved.)
			SpellEffectsConfigScript.refresh_shadows(get_tree())
			_say("Shadows %s." % ("on" if Settings.spell_shadows else "off"))
		KEY_O:
			tune_index = (tune_index + 1) % PACING_FIELDS.size()
			_say("Tuning %s." % str(PACING_FIELDS[tune_index][1]).to_lower())
		KEY_BRACKETLEFT:
			_tune(-1.0)
		KEY_BRACKETRIGHT:
			_tune(1.0)
		KEY_Y:
			_reset_pacing()
		KEY_SEMICOLON:  # (I opens the inventory in play, so the pack moved here.)
			_spawn_pack()
		KEY_MINUS:
			_next_hit_effect()
		KEY_EQUAL:
			_burn_lights_down()
		KEY_F11:
			_spring_nearest()
		KEY_BACKSLASH:
			_toggle_zone()
		KEY_COMMA:
			_camp_prep()
		KEY_PERIOD:
			_camp_now()
		KEY_SLASH:
			SlimeSwarm.debug_log = not SlimeSwarm.debug_log
			_say("Slime debug log %s." % ("on: every swarm slime's turn prints to the output" if SlimeSwarm.debug_log else "off"))
		KEY_9:
			_hold_ahead()
		KEY_0:
			_free_all()
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()
		_refresh_help()


# --- Actions -------------------------------------------------------------------------------------

## Every item in data/items into the backpacks, one of each (a full stack of a stackable), so each hero has a pack of things to try in
## random play: an item goes to a hero who can use it (Party.can_equip), the one carrying the fewest so far, so every hero ends with a
## near-equal share; if that pack is full, the next hero who can use it, then anyone. Returns how many items found a place.
func _stock_backpacks() -> int:
	var party := _party()
	var dir := DirAccess.open(ITEM_DIR)
	if party == null or dir == null:
		return 0
	var names := Array(dir.get_files()).filter(func(f): return f.ends_with(".tres") or f.ends_with(".tres.remap"))
	names.sort()
	var gear := func(f) -> bool: return party.is_equippable(load("%s/%s" % [ITEM_DIR, f.trim_suffix(".remap")]))
	var refused := func(f) -> int: return load("%s/%s" % [ITEM_DIR, f.trim_suffix(".remap")]).cant_use.size()
	names.sort_custom(func(a, b): return refused.call(a) > refused.call(b) if refused.call(a) != refused.call(b) else a < b)  # What the fewest can use goes in while their packs have room.
	names = names.filter(gear) + names.filter(func(f): return not gear.call(f))  # Gear first: there is more than four packs hold, and the item table has the rest.
	var placed := 0
	for f in names:
		var def: Resource = load("%s/%s" % [ITEM_DIR, f.trim_suffix(".remap")])
		if def == null or (not def.gives.is_empty() and not party.members.any(func(m): return party.can_equip(m, def))):
			continue  # (A class item for nobody here: F3 brings it with its class.)
		var stack: RefCounted = ItemStack.of(def, maxi(1, def.max_stack))
		var order := range(party.members.size())
		order.sort_custom(func(a, b):
			var ua: bool = party.can_equip(party.members[a], def)
			var ub: bool = party.can_equip(party.members[b], def)
			if ua != ub:
				return ua   # Heroes who can use it first,
			var na: int = _pack_items(party.members[a])
			var nb: int = _pack_items(party.members[b])
			return na < nb if na != nb else a < b)   # then the one with the lightest pack.
		for slot in order:
			if party.add_to_backpack(slot, stack):
				placed += 1
				break
	party.formation_changed.emit()  # (The party panels and an open inventory redraw.)
	return placed


## How many stacks a hero's backpack holds.
func _pack_items(m) -> int:
	return m.backpack.filter(func(s): return s != null).size()


func _refill() -> void:
	var party := _party()
	for m in party.members:
		var was_dead: bool = m.hp <= 0
		m.hp = party.stats(m).max_hp
		m.mana = float(party.stats(m).max_mana)
		m.shaken_left = 0.0
		party.hp_changed.emit(m.slot)
		if was_dead:
			party.revived.emit(m.slot, false)
	_say("HP and mana refilled.")


## Camp survival: hurt everyone to half, drain the mana, make them sick, start a meal, shake the Cleric and put the spells on recast, so a
## rest has plenty to clear. (Dead heroes stay dead: a camp does not raise them.)
func _camp_prep() -> void:
	var party := _party()
	for m in party.members:
		if not m.is_alive():
			continue
		m.hp = maxi(1, party.stats(m).max_hp / 2)
		m.mana = 0.0
		m.sick_left = 8.0
		m.sick_rate = 0.5
		m.food_left = 20.0
		m.food_rate = 0.3
		if m.def.magic == ItemDef.Magic.DIVINE and not m.def.of_the_land:
			m.shaken_left = 20.0
		party.hp_changed.emit(m.slot)
	_say("The party is hurt, sick and drained: make camp.")


## Make camp without a bedroll (the same refusals apply); again while resting: something breaks the rest.
func _camp_now() -> void:
	var party := _party()
	if party.camping:
		if not get_tree().get_first_node_in_group("camp").disturb():
			_say("Nothing can reach the party here.")
		return
	var why: String = party.camp_refusal()
	if why != "":
		_say(why)
		return
	var camp := get_tree().get_first_node_in_group("camp")
	if camp == null or not camp.begin():
		_say("Nowhere to rest.")


## The corpse in front gets up as a minion, or a skeleton out of nowhere if there is none.
func _raise_minion() -> void:
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	var player := get_tree().get_first_node_in_group("player")
	if _party().minions.size() >= 2:
		_say("No room for another minion.")
		return
	var was: Resource = dungeon.corpses.take(player.cell + player.DIRS[player.facing])
	_party().raise_minion(was if was != null else load(PACK_MONSTER))


## Any class, in the slot of its role, at the level the hero had (their gear stays).
func _open_class_list() -> void:
	var rows := []
	for role in ClassList.ROLES:
		for def in ClassList.offered(role, true):
			rows.append(["%s (%s)" % [def.display_name.to_upper(), role.to_upper()], change_class.bind(def)])
	_open_menu("CHANGE CLASS", rows)


func change_class(def: Resource) -> void:
	_close_menu()
	var party := _party()
	for m in party.members:
		if m.def.role != def.role or m.def == def:
			continue
		var level: int = m.level
		m.def = def
		party.fit_pack(m)  # (A Monk hands most of it to the others.)
		m.own_name = ""
		m.look = 0
		m.start = Levelling.class_scores(def)
		m.perk_choices.clear()
		m.rage = 0.0
		m.songs.clear()
		m.enchants.clear()
		m.shape = null
		m.poultice_left = 0.0
		m.vow_broken = false
		m.vow_mends_in = 0.0
		m.judge = null
		m.raging_left = 0.0
		for h in 2:  # What the class starts with, in its hands.
			var item = def.start_hands[h] if h < def.start_hands.size() else null
			m.hands[h] = ItemStack.of_kit(item, def.start_hand_counts[h] if h < def.start_hand_counts.size() else 1) if item != null else null
		for f in Array(DirAccess.get_files_at(ITEM_DIR)):  # ...and its class item (ItemDef.gives) in the pack, to try.
			var own: Resource = load("%s/%s" % [ITEM_DIR, f.trim_suffix(".remap")]) if f.trim_suffix(".remap").ends_with(".tres") else null
			if own != null and not own.gives.is_empty() and own.cant_use.size() == 11 and party.can_equip(m, own) and not m.backpack.any(func(st): return st != null and st.def == own):
				if not party.add_to_backpack(m.slot, ItemStack.of(own, 1)):
					m.backpack[-1] = ItemStack.of(own, 1)  # (A full pack: in place of the last thing in it.)
		party._set_level(m, level)
		m.hp = party.stats(m).max_hp
		m.mana = party.stats(m).max_mana
		party.hp_changed.emit(m.slot)
		_say("%s the %s steps in." % [m.name(), def.display_name])
		return


## F1: the Paladin's Judgement ready, Lay on Hands back and a skeleton in front; with it ready already, his Vow breaks (or mends).
func _judgement_or_vow() -> void:
	var party := _party()
	var player := get_tree().get_first_node_in_group("player")
	for m in party.members:
		if not m.def.keeps_vow or not m.is_alive():
			continue
		if m.judge != null:
			if m.vow_broken:
				party._mend_vow(m, "%s's Vow holds again.")
			else:
				party._break_vow(m)
			return
		m.mana = float(party.stats(m).max_mana)
		m.cooldown_left = 0.0
		for spell in m.def.abilities:
			DungeonMap.flags.erase(party._uses_flag(m, spell))
			if spell.judgement != Vector2i.ZERO:
				party.cast(m.slot, party.ABILITY_HAND, spell)
		var cell: Vector2i = player.cell + player.DIRS[player.facing]
		if not DungeonMap.is_blocked(cell) and not DungeonMap.occupied.has(cell):
			get_tree().get_first_node_in_group("dungeon").spawn_monster(load(PACK_MONSTER), cell).holds_ground = true
		return
	_say("No Paladin here. F3 changes a class.")


## Delete: the Druid's next shape at once, with full mana: bear, wolf, her own.
func _next_shape() -> void:
	var party := _party()
	for m in party.members:
		var all: Array = m.def.abilities.filter(func(s): return s.shape != "")
		if all.is_empty() or not m.is_alive():
			continue
		var at: int = -1 if m.shape == null else all.find(m.shape)
		m.mana = float(party.stats(m).max_mana)
		if m.shape != null:
			m.cooldown_left = 0.0
			party.cast(m.slot, party.ABILITY_HAND, load(party.CHANGE_BACK))
		m.cooldown_left = 0.0
		if at + 1 < all.size():
			party.cast(m.slot, party.ABILITY_HAND, all[at + 1])
		return
	_say("No Druid here. F3 changes a class.")


## Page Down: whoever can dodge always does (the Monk, or a hero with Nimble), and a goblin in front to dodge.
func _sure_dodge() -> void:
	var party := _party()
	party.sure_dodge = not party.sure_dodge
	if not party.sure_dodge:
		_say("Dodging by chance again.")
		return
	var player := get_tree().get_first_node_in_group("player")
	var cell: Vector2i = player.cell + player.DIRS[player.facing]
	if not DungeonMap.is_blocked(cell) and not DungeonMap.is_occupied(cell):
		get_tree().get_first_node_in_group("dungeon").spawn_monster(load("res://data/monsters/goblin.tres"), cell)
	_say("Every blow that can be dodged is.")


func _fill_rage() -> void:
	for m in _party().members:
		if m.def.rages and m.is_alive():
			m.rage = _party().RAGE_FULL
			return
	_say("No Barbarian here. F3 changes a class.")


## Insert: every quiver in the party full, and a skeleton that holds its ground two tiles ahead, for the Ranger to smell and shoot.
func _ranger_target() -> void:
	var party := _party()
	for m in party.members:
		for stack in m.hands + m.backpack:
			if stack != null and stack.def.holds_ammo != null:
				stack.loaded = stack.def.ammo_capacity
		party.hp_changed.emit(m.slot)
	var player := get_tree().get_first_node_in_group("player")
	var cell: Vector2i = player.cell + player.DIRS[player.facing] * 2
	if DungeonMap.is_blocked(cell) or DungeonMap.is_occupied(cell):
		_say("Quivers full. No room two tiles ahead.")
		return
	get_tree().get_first_node_in_group("dungeon").spawn_monster(load(PACK_MONSTER), cell).holds_ground = true
	_say("Quivers full. A skeleton two tiles ahead.")


## Page Up: a corpse on the tile in front (another kind each time) and full mana, for the Necromancer.
func _lay_corpse() -> void:
	var player := get_tree().get_first_node_in_group("player")
	corpse_turn += 1
	var kind: String = ["skeleton", "goblin", "skeleton_guard", "knight"][corpse_turn % 4]
	var party := _party()
	for m in party.members:
		m.mana = float(party.stats(m).max_mana)
		m.cooldown_left = 0.0
	if not get_tree().get_first_node_in_group("dungeon").corpses.leave(load("res://data/monsters/%s.tres" % kind), player.cell + player.DIRS[player.facing]):
		_say("No room for a corpse there.")


var corpse_turn := -1


## Home: the Bard's next song at once, with full mana; silence after the last.
func _next_song() -> void:
	var party := _party()
	for m in party.members:
		if m.def.magic == ItemDef.Magic.SONG and m.is_alive():
			var at := -1
			if not m.songs.is_empty():
				at = m.def.abilities.find(m.songs[-1].spell)
			m.mana = float(party.stats(m).max_mana)
			m.cooldown_left = 0.0
			if at + 1 < m.def.abilities.size():
				party.cast(m.slot, party.ABILITY_HAND, m.def.abilities[at + 1])
			else:
				party.stop_songs(m)
			return
	_say("No Bard here. F3 changes a class.")


## End: the Spellsword's next enchantment at once, with full mana; a bare blade after the last.
func _next_enchantment() -> void:
	var party := _party()
	for m in party.members:
		var all: Array = m.def.abilities.filter(func(s): return s.enchantment != "")
		if all.is_empty() or not m.is_alive():
			continue
		var at: int = -1 if m.enchants.is_empty() else all.find(m.enchants[-1].spell)
		m.mana = float(party.stats(m).max_mana)
		m.cooldown_left = 0.0
		if at + 1 < all.size():
			party.cast(m.slot, party.ABILITY_HAND, all[at + 1])
		else:
			m.enchants.clear()
			_say("%s's blade is bare again." % m.name())
		return
	_say("No Spellsword here. F3 changes a class.")


func _kill_all() -> void:
	var n := get_tree().get_nodes_in_group("monsters").size()
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon:
		for m in get_tree().get_nodes_in_group("monsters"):
			dungeon.corpses.leave(m.def, m.cell)
		dungeon.clear_monsters()
	_say("%d monster%s removed." % [n, "" if n == 1 else "s"])


func _spawn(path: String) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	var cell: Vector2i = player.cell + player.DIRS[player.facing]
	var def: Resource = load(path)
	if def.wall_monster and (not DungeonMap.is_wall(cell) or DungeonMap.is_occupied(cell)):  # (The giant hand comes out of one.)
		_say("Face a wall for that one.")
		return
	if not def.wall_monster and (DungeonMap.is_blocked(cell) or DungeonMap.is_occupied(cell) or DungeonMap.is_stairs(cell)):
		_say("No room in front of the party.")
		return
	dungeon.spawn_monster(def, cell).rise_from_puddle()
	_say("A %s appears." % def.display_name)


## Every MonsterDef in data/monsters as [path, the loaded (shared) resource], sorted by file name.
func _monster_defs() -> Array:
	var out := []
	var dir := DirAccess.open(MONSTER_DIR)
	if dir == null:
		return out
	var names := Array(dir.get_files()).filter(func(f): return f.ends_with(".tres") or f.ends_with(".tres.remap"))
	names.sort()
	for f in names:
		var path := "%s/%s" % [MONSTER_DIR, f.trim_suffix(".remap")]
		var def: Resource = load(path)
		if def != null and def.get("step_interval") != null:
			out.append([path, def])
	return out


## [ and ]: move the chosen pacing value by 0.1 s on every monster kind (each keeps its own value, all move together).
func _tune(direction: float) -> void:
	var field: String = PACING_FIELDS[tune_index][0]
	var lowest := 0.1 if field == "step_interval" else 0.0  # A zero step interval would move every frame.
	for e in _monster_defs():
		e[1].set(field, maxf(lowest, snappedf(float(e[1].get(field)) + direction * PACING_STEP, 0.01)))
	_say("%s %s. Not saved." % [str(PACING_FIELDS[tune_index][1]).capitalize(), "down" if direction < 0.0 else "up"])


## Y: the pacing values from the files on disk again.
func _reset_pacing() -> void:
	for e in _monster_defs():
		var fresh: Resource = ResourceLoader.load(e[0], "", ResourceLoader.CACHE_MODE_IGNORE)
		for f in PACING_FIELDS:
			e[1].set(f[0], fresh.get(f[0]))
	_say("Monster pacing back to the files.")


## ; (semicolon): three skeletons in a line, 3 to 5 tiles ahead (where there is floor), to back away from or be flanked by.
func _spawn_pack() -> void:
	var player := get_tree().get_first_node_in_group("player")
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	var forward: Vector2i = player.DIRS[player.facing]
	var made := 0
	for i in range(3, 6):
		var cell: Vector2i = player.cell + forward * i
		if DungeonMap.is_blocked(cell):
			break
		if not DungeonMap.is_occupied(cell) and not DungeonMap.is_stairs(cell):
			dungeon.spawn_monster(load(PACK_MONSTER), cell)
			made += 1
	_say("A pack of %d appears." % made if made > 0 else "No room ahead for a pack.")


## \: lift the first curse zone for good (as a puzzle effect does) or put it back. Not saved.
func _toggle_zone() -> void:
	if DungeonMap.CURSE_ZONES.is_empty():
		_say("No curse zone in this room.")
		return
	var id: String = DungeonMap.CURSE_ZONES[0].id
	var lifted := not DungeonMap.zone_cleared(id)
	DungeonMap.set_flag("curse_zone.%s.cleared" % id, lifted)
	get_tree().call_group("curse_zones", "zones_changed")
	_say("The curse zone is %s." % ("lifted" if lifted else "back"))


## =: every lit light (in a hand or on the floor) burns down to its last few seconds.
func _burn_lights_down() -> void:
	var party := _party()
	var left := 10.0  # Inside the gutter time: the flame stutters and the hand bar blinks, then it goes out.
	var stacks: Array = party.held_lights() if party != null else []
	var lights := get_tree().get_first_node_in_group("lights")
	if lights != null:
		for e in lights.burning:
			stacks.append(e.stack)
	for stack in stacks:
		stack.burn_left = minf(stack.seconds_left(), left)
	_say("%d lights burn low." % stacks.size() if not stacks.is_empty() else "No light is burning.")


## -: play the next monster kind's hit effect across the view, cycling through the sides, without hurting anyone.
func _next_hit_effect() -> void:
	var defs := _monster_defs().filter(func(e): return str(e[1].get("hit_effect")) != "")
	var overlay := get_tree().get_first_node_in_group("hit_overlay")
	if defs.is_empty() or overlay == null:
		_say("No hit effects to show.")
		return
	var sides := ["front", "left", "right", "behind"]
	var def: Resource = defs[hit_fx_turn % defs.size()][1]
	var side: String = sides[(hit_fx_turn / defs.size()) % sides.size()]
	hit_fx_turn += 1
	overlay.play(def.hit_effect, side)
	_say("%s hit effect, from the %s." % [def.display_name, side])


## 9: put Hold Monster's status on the monster in front, for the spell's time, with no roll (to look at the effect and tune it).
func _hold_ahead() -> void:
	var player := get_tree().get_first_node_in_group("player")
	var m = DungeonMap.occupied.get(player.cell + player.DIRS[player.facing])
	if m == null or not is_instance_valid(m) or m.dying:
		_say("Nothing in front to hold.")
		return
	var spell: Resource = load(HOLD_SPELL)
	m.add_status(spell.applies_status, spell.status_seconds, -1)
	_say("The %s is held for %.1f s." % [str(m.def.display_name).to_lower(), spell.status_seconds])


## 0: every held monster is free again (the shatter plays).
func _free_all() -> void:
	var n := 0
	for m in get_tree().get_nodes_in_group("monsters"):
		if m.has_status("held"):
			m.remove_status("held")
			n += 1
	_say("%d monster%s freed." % [n, "" if n == 1 else "s"])


func _banter(event_name: String, context: Dictionary) -> void:
	get_tree().call_group("banter", "event", event_name, context)


func _teleport(entry: Dictionary) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if DungeonMap.is_occupied(entry.cell):
		_say("Something is standing there.")
		return
	get_tree().call_group("party_hud", "cancel_casting")
	player.restore(entry.cell, int(entry.facing))
	_say("Teleported to %s." % entry.name)


# --- Pop-up lists --------------------------------------------------------------------------------

func _open_spawn_list() -> void:
	var rows := []
	var dir := DirAccess.open(MONSTER_DIR)
	if dir == null:
		return
	var names := Array(dir.get_files()).filter(func(f): return f.ends_with(".tres") or f.ends_with(".tres.remap"))
	names.sort()
	for f in names:
		var path := "%s/%s" % [MONSTER_DIR, f.trim_suffix(".remap")]
		var def: Resource = load(path)
		var label: String = ("%s  T%d" % [str(def.display_name).to_upper(), int(def.get("tier")) if def.get("tier") != null else 1]) if def != null else f
		rows.append([label, _spawn.bind(path)])  # The tier: how likely a status effect lands (data/tiers.tres).
	_open_menu("SPAWN AHEAD", rows)


## ' (apostrophe): the level-up screen for a hero, faked: up to level 3 (the perk) or one level on, changing nothing.
## K: a hero to their next perk level (3, 5, 9, 13, 17). Every level below it is taken at once (a choice on the way takes the
## first perk); the perk level itself waits, so camping (.) shows it on the real level-up screen with its choice of two.
func _open_perk_jump_list() -> void:
	var party := _party()
	if party == null:
		return
	var rows := []
	for m in party.members:
		var next := next_perk_level(m)
		var label := "%s (%s) -> %d" % [m.name().to_upper(), m.def.display_name.to_upper(), next] if next > 0 else "%s: EVERY PERK TAKEN" % m.name().to_upper()
		rows.append([label, jump_to_perk.bind(m)])
	_open_menu("NEXT PERK LEVEL", rows)


## The next level above this hero's where their class has a perk, or 0.
static func next_perk_level(m) -> int:
	var levels: Array = m.def.perks.filter(func(p): return p != null and not p.placeholder and p.level > m.level).map(func(p): return p.level)
	return levels.min() if not levels.is_empty() else 0


func jump_to_perk(m) -> void:
	_close_menu()
	var party := _party()
	var target := next_perk_level(m)
	if party == null or target <= 0:
		_say("%s has every perk there is." % m.name())
		return
	var need: int = party.curve()[target - 1]
	if party.xp < need:
		party.add_xp(need - party.xp, "test")
	while m.level < target - 1 and party.level_up_ready(m):
		party.level_up(m)
		var options: Array = Levelling.perk_options(m.def, m.level)
		if options.size() > 1 and not m.perk_choices.has(m.level):
			party.choose_perk(m, m.level, options[0].id)
	_say("%s waits at level %d. Camp (.) to take level %d." % [m.name(), m.level, target])


func _open_fake_level_list() -> void:
	var rows := []
	var party := _party()
	if party == null:
		return
	for m in party.members:
		rows.append(["%s (%s)" % [m.name().to_upper(), m.def.display_name.to_upper()], _fake_level_up.bind([m])])
	rows.append(["ALL FOUR", _fake_level_up.bind(party.members.duplicate())])
	_open_menu("FAKE LEVEL-UP", rows)


var fake_screen: Control  # The level-up screen the fake uses, over the 3D view (made on first use).
var _fake_queue := []


func _fake_level_up(members: Array) -> void:
	_close_menu()
	if fake_screen == null:
		var layer := CanvasLayer.new()
		layer.layer = 17
		add_child(layer)
		var holder := Control.new()
		holder.position = UiLayout.VIEW.position
		holder.size = UiLayout.VIEW.size
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(holder)
		fake_screen = load("res://scenes/level_up_screen.tscn").instantiate()
		holder.add_child(fake_screen)
		fake_screen.size = holder.size
		fake_screen.next_pressed.connect(func(_perk): _fake_next())
		fake_screen.skip_all_pressed.connect(func(): _fake_queue.clear())
	_fake_queue = members.duplicate()
	_fake_next()


func _fake_next() -> void:
	if _fake_queue.is_empty():
		return
	var m = _fake_queue.pop_front()
	var to_level: int = 3 if m.level < 3 else m.level + 1
	var banter := get_tree().get_first_node_in_group("banter")
	var line: String = banter.pick_line("hero_levelled", {"actor": m.class_id(), "level": to_level, "perk": false, "after": ""}) if banter != null else ""
	fake_screen.present(fake_screen.preview(_party(), m, to_level, line), not _fake_queue.is_empty())


func _open_teleport_list() -> void:
	var rows := []
	for entry in DungeonMap.STATIONS:
		rows.append([str(entry.name).to_upper(), _teleport.bind(entry)])
	_open_menu("TELEPORT", rows)


func _open_menu(title: String, rows: Array) -> void:
	_close_menu()
	var popups := get_tree().get_first_node_in_group("popups")
	if popups == null:
		return
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(STONE_900, RUST_500))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	panel.add_child(box)
	var head := Label.new()
	head.text = title
	head.add_theme_font_override("font", FONT)
	head.add_theme_font_size_override("font_size", 8)
	head.add_theme_color_override("font_color", TORCH_300)
	box.add_child(head)
	rows.append(["CANCEL", Callable()])
	var grid := GridContainer.new()  # A long list (the spawn and teleport lists) goes in two columns so it stays inside the 360-high screen.
	grid.columns = 2 if rows.size() > 12 else 1
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	box.add_child(grid)
	for row in rows:
		var b := Button.new()
		b.text = row[0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", FONT)
		b.add_theme_font_size_override("font_size", 8)
		b.add_theme_color_override("font_color", BONE_300)
		b.add_theme_color_override("font_hover_color", TORCH_300)
		b.add_theme_stylebox_override("normal", _box(STONE_700, STONE_700))
		b.add_theme_stylebox_override("hover", _box(STONE_900, TORCH_300))
		b.add_theme_stylebox_override("pressed", _box(STONE_900, TORCH_300))
		var action: Callable = row[1]
		b.pressed.connect(func():
			_close_menu()
			if action.is_valid():
				action.call())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	menu = panel
	popups.open_popup(panel, func(size: Vector2): return Vector2((640.0 - size.x) / 2.0, (360.0 - size.y) / 2.0))


func _close_menu() -> void:
	if is_instance_valid(menu):
		menu.queue_free()
	menu = null


# --- Help overlay --------------------------------------------------------------------------------

func _build_help() -> void:
	help = PanelContainer.new()
	help.add_theme_stylebox_override("panel", _box(Color(STONE_900, 0.94), RUST_500))
	help.position = Vector2(16, 16)
	help.visible = false
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help_label = Label.new()
	help_label.add_theme_font_override("font", FONT)
	help_label.add_theme_font_size_override("font_size", 8)
	help_label.add_theme_color_override("font_color", BONE_300)
	help_label.add_theme_constant_override("line_spacing", 3)
	help.add_child(help_label)
	add_child(help)
	puzzle_panel = PanelContainer.new()  # The level's puzzles, to the right of the keys, shown with them.
	puzzle_panel.add_theme_stylebox_override("panel", _box(Color(STONE_900, 0.94), RUST_500))
	puzzle_panel.visible = false
	puzzle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	puzzle_label = help_label.duplicate()
	puzzle_panel.add_child(puzzle_label)
	add_child(puzzle_panel)
	_refresh_help()


func _refresh_help() -> void:
	if help_label == null:
		return
	help_label.text = "\n".join([
		"TEST ROOM KEYS",
		"",
		"H   THIS HELP",
		"G   GOD MODE      %s" % _on(god),
		"R   REFILL HP AND MANA",
		"X   +500 XP",
		"U   +1 LEVEL (CAMP: . KEY)",
		"'   FAKE LEVEL-UP SCREEN",
		"K   HERO TO NEXT PERK LEVEL (CAMP . TO TAKE IT)",
		"Z   KILL ALL MONSTERS",
		"F2  RAISE A MINION",
		"F3  CHANGE A HERO'S CLASS",
		"F7  EVERY BODY UNSEARCHED AGAIN",
		"F4  FILL THE RAGE BAR (A BARBARIAN'S)",
		"INS QUIVER FULL, SKELETON 2 AHEAD",
		"PGUP CORPSE IN FRONT, FULL MANA",
		"PGDN SURE DODGE   %s" % _on(_party().sure_dodge),
		"HOME NEXT SONG, FULL MANA (A BARD'S)",
		"END NEXT ENCHANTMENT, FULL MANA (A SPELLSWORD'S)",
		"F1  JUDGEMENT READY, THEN BREAK OR MEND THE VOW",
		"DELETE NEXT SHAPE, FULL MANA (A DRUID'S)",
		"V   SPAWN MONSTER AHEAD",
		"T   TELEPORT TO STATION",
		"B   BANTER        %s" % _banter_status(),
		"N   FOG           %s" % _on(fog_on),
		"J   SCREEN SHAKE  %s" % _on(shake_on),
		"P   SHADOWS       %s" % _on(Settings.spell_shadows),
		"`   LOOK          %s" % {"": "CLASSIC", "estate": "ESTATE", "slime": "SLIME"}.get(DungeonMap.theme, DungeonMap.theme.to_upper()),
		"",
		"MONSTER PACING (NOT SAVED)",
		";   PACK AHEAD    9 HOLD  0 FREE",
		"-   SHOW NEXT MONSTER HIT EFFECT",
		"=   BURN LIGHTS DOWN",
		"BKSP (HOLD)  REWIND (PROTOTYPE)",
		",   WOUND AND DRAIN THE PARTY (CAMP TEST)",
		".   MAKE CAMP WITHOUT A BEDROLL",
		"\\   LIFT / RESTORE CURSE ZONE",
		"F11 SPRING THE NEAREST AMBUSH",
		"/   SLIME DEBUG LOG %s" % _on(SlimeSwarm.debug_log),
		"O   TUNE          %s" % PACING_FIELDS[tune_index][1],
		"[ ] -/+ 0.1S      Y FROM FILES",
		_pacing_table(),
		"",
		"FIGHT  %s" % _fight_status(),
		"CAMP   %s" % _camp_status(),
		"F10 DUNGEON EDITOR",
		"F12 LEAVE (FLOOR 1)",
	])
	help.reset_size()
	puzzle_label.text = _puzzle_list()
	puzzle_panel.visible = help.visible
	puzzle_panel.reset_size()
	puzzle_panel.position = Vector2(624.0 - puzzle_panel.size.x, 16)


# --- Helpers -------------------------------------------------------------------------------------

## Every puzzle of the level, whether it has fired, and which of its conditions hold now (asked with no event, so a condition with
## memory is only read).
func _puzzle_list() -> String:
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	var rows := ["PUZZLES"]
	if dungeon == null or DungeonMap.PUZZLES.is_empty():
		rows.append("NONE")
		return "\n".join(rows)
	for puzzle in DungeonMap.PUZZLES:
		rows.append("")
		rows.append("%s  %s" % [str(puzzle.id).to_upper(), "SOLVED" if DungeonMap.puzzles_done.has(puzzle.id) else "OPEN"])
		for condition in puzzle.when:
			var what := str(condition.get("area", condition.get("group", condition.get("name", condition.get("id", condition.get("cell", ""))))))
			rows.append(" %s %s %s" % ["+" if Puzzles.met(dungeon, condition, puzzle) else "-", str(condition.kind).to_upper(), what.to_upper()])
	return "\n".join(rows)


func _camp_status() -> String:
	var camp := get_tree().get_first_node_in_group("camp")
	if camp != null and camp.active:
		return "RESTING %d / %d S" % [int(camp.elapsed), int(camp.REST_SECONDS)]
	var why: String = _party().camp_refusal()
	return "MAY CAMP" if why == "" else "NO: %s" % why.to_upper()


## One row per monster kind: step interval, reaction delay, arrival recovery and flank delay, in seconds.
func _pacing_table() -> String:
	var rows := ["            STEP REACT RECOV FLANK"]
	for e in _monster_defs():
		var d: Resource = e[1]
		rows.append("%-11s %4.1f %5.1f %5.1f %5.1f" % [str(d.display_name).to_upper().left(11), d.step_interval, d.reaction_delay, d.arrival_recovery, d.flank_after])
	return "
".join(rows)


## What the banter node says: "ON", "OFF" or "ON  QUIET (ambush)" (some system has switched banter quiet).
func _banter_status() -> String:
	var b := get_tree().get_first_node_in_group("banter")
	return b.status() if b != null else _on(banter_on)


## What the fight tracker says: "OFF", or "ON  QUIET 2.1S  AWARE 1".
func _fight_status() -> String:
	var party := _party()
	if party == null or party.get("fight") == null:
		return "NO TRACKER"
	return party.fight.status()


func _on(v: bool) -> String:
	return "ON" if v else "OFF"


func _box(fill: Color, edge: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(2)
	s.content_margin_left = 6
	s.content_margin_right = 6
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


func _party() -> Node:
	return get_tree().get_first_node_in_group("party")


func _feel() -> Resource:
	return load("res://data/combat_feel.tres")


func _say(text: String) -> void:
	get_tree().call_group("hud", "show_message", text)
