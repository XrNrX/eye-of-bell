extends SceneTree
## Smoke test of floor 1: the things every refactor must keep working (docs/code_review.md, step 0).
## Run: timeout 120 "$G" --headless --path . -s tests/smoke_test.gd      (exit code = number of failed checks)
##
## Combat, the five spells, food, resurrection, a save and load round trip, and the GameEvents signals (each fires once
## when its thing happens, and not at all while a save is loaded). The combat dice are seeded. It uses its
## own settings and save files, so a real save is never touched. It changes run state directly (hp, mana, cooldowns,
## where monsters stand) to set each check up; it never changes game code or data.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const SpellEffectsConfig := preload("res://scripts/spell_effects_config.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")
const Settings := preload("res://scripts/settings.gd")
const LightConfig := preload("res://scripts/light_config.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const ItemStack := preload("res://scripts/item_stack.gd")
const ItemDef := preload("res://scripts/item_def.gd")
const Camp := preload("res://scripts/camp.gd")
const BrokenRest := preload("res://scripts/broken_rest.gd")

const SAVE_PATH := "user://smoke_test_save.json"
const SPOT := Vector2i(6, 13)   # West end of the long corridor; facing east (3) there are six open tiles ahead.
const EAST := 3
const AHEAD_1 := Vector2i(7, 13)
const AHEAD_2 := Vector2i(8, 13)
const CLOSETS: Array[Vector2i] = [Vector2i(18, 1), Vector2i(20, 1)]  # One-tile rooms behind shut doors: a monster there cannot move.
const PLAIN_DOOR := Vector2i(16, 6)
const LEVER := Vector3i(19, 7, 0)  # The north lever of gate_n: cell (19,7), side 0.

const EVENTS := ["monster_killed", "monster_held", "monster_released", "trap_triggered", "light_out", "light_changed", "hero_hurt", "mana_low", "hero_died", "hero_revived", "item_picked_up", "door_unlocked", "lever_pulled", "wall_broken",
		"wall_purified", "puzzle_solved", "level_completed", "entered_curse_zone", "left_curse_zone", "oil_ignited", "camp_made", "camp_ended", "food_cooked", "legendary_found", "hero_levelled"]
const CRACKED_WALL := Vector2i(2, 6)
const THICK_CORRUPTION := Vector2i(16, 4)  # Purifying it fires the puzzle "nook_blessing".
const SWORD_TILE := Vector2i(6, 10)        # The short sword in front of the start.

var fails := 0
var events := {}  # GameEvents signal name -> the argument lists it was sent with, in order.
var fight_log := []  # "started" / "ended", in order (GameEvents.fight_started and fight_ended).
var party: Node
var player: Node
var dungeon: Node


func check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		fails += 1


func _init() -> void:
	Settings.path = "user://smoke_test_settings.cfg"
	Settings.loaded = true
	SaveGame.path = SAVE_PATH
	DungeonMap.use_level("")
	CombatRules.seed_rng(12345)
	Camp.undisturbed = true  # No rest is broken by chance (_check_broken_rests turns it on).
	DungeonMap.set_flag("smoke.left_over", true)
	DungeonMap.use_level("")  # Starting a level starts a run: it clears the run flags.
	check("starting a run clears the run flags", DungeonMap.flags.is_empty())
	_check_level_data()
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene  # So loading can reload it, as in the real game.
	await create_timer(0.8).timeout
	_find_nodes()
	if party == null or player == null or dungeon == null:
		check("the game scene has a party, a player and a dungeon", false)
		_finish()
		return
	check("floor 1 is built with its four heroes", party.members.size() == 4 and get_nodes_in_group("monsters").size() == DungeonMap.MONSTERS.size())
	check("the GameEvents autoload is there", _listen())
	DungeonMap.puzzles_done["cave_cleansed"] = true  # Set aside: the older checks clear the monsters by hand, which must not lift the cave's zone. _check_floor_light puts it back.

	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	_check_light()
	_check_focus_hands()
	_check_kill()
	_check_monster_hit()
	await _check_attack_timing()
	await _check_pacing()
	_check_hero_death()
	_check_spells()
	_check_hold()
	await _check_trap()
	await _check_warden()
	await _check_rat()
	await _check_shockwave()
	await _check_sconces()
	await _check_curse_zones()
	await _check_floor_light()
	await _check_camp()
	await _check_cooking()
	await _check_broken_rests()
	await _check_floor_camps()
	await _check_floor_remains()
	await _check_campfire_chats()
	await _check_legendary()
	await _check_azure_brand()
	await _check_item_glow()
	await _check_red_shaman()
	await _check_goblin()
	await _check_behaviours()
	await _check_gauntlet()
	await _check_limbs()
	await _check_clues()
	await _check_skullslug()
	await _check_ambushes()
	await _check_double_tap()
	await _check_floor_ambushes()
	await _check_floor_puzzles()
	await _check_corpses()
	await _check_minions()
	await _check_knight()
	await _check_spider()
	await _check_horror_grab()
	await _check_blood()
	_check_robes()
	await _check_halberdier()
	await _check_troll()
	await _check_troll_shout()
	await _check_log_scroll()
	_check_tooltip_theme()
	await _check_music()
	await _check_curse_look()
	_check_death_gas()
	_check_inventory_quick()
	_check_run_state()
	_check_food_to_portrait()
	_check_mana_potion()
	await _check_oil()
	await _check_torch_throw()
	await _check_food()
	_check_resurrection()
	await _check_world_events()
	_check_puzzles()
	await _check_save_load()
	_check_stairs()
	await _check_hurt_and_heal()
	await _check_fight()
	_check_names()
	_check_hero_stats()
	await _check_xp()
	await _check_points()
	_check_perks()
	await _check_perk_ladder()
	await _check_barbarian()
	await _check_bard()
	_check_class_items()
	_check_armour()
	await _check_head()
	await _check_worn()
	await _check_shared_weapons()
	_check_placed_gear()
	await _check_ranger()
	await _check_necromancer()
	await _check_monk()
	await _check_spellsword()
	await _check_druid()
	await _check_paladin()
	_check_quality()
	_check_quiver()
	_check_shield()
	await _check_holy_light()
	_check_floor_tips()
	_check_torch_fuse()
	_check_map_fog()
	_check_campfire_recharge()
	await _check_click_doors()
	await _check_quick_buttons()
	_check_vox_proto()
	await _check_seals()   # (Last: it reloads the scene with made-up areas and puzzles.)
	_finish()


## A click on the view (a tap on a phone, which has no F key) on a lever or a closed door does what F does.
func _check_click_doors() -> void:
	dungeon.clear_monsters()
	var door := Vector2i(-1, -1)
	for y in DungeonMap.MAP.size():
		for x in DungeonMap.MAP[y].size():
			var c := Vector2i(x, y)
			if door.x < 0 and DungeonMap.MAP[y][x] == 2 and DungeonMap.door_id(c) == "" and not DungeonMap.open_doors.has(c) \
					and not DungeonMap.is_wall(c + Vector2i(-1, 0)) and not DungeonMap.is_door(c + Vector2i(-1, 0)):
				door = c
	check("floor 1 has a closed plain door to click", door.x >= 0)
	if door.x < 0:
		return
	player.restore(door + Vector2i(-1, 0), EAST)
	player.world_click()
	await create_timer(0.9).timeout
	check("a click on a closed door opens it, as F does", DungeonMap.open_doors.has(door))
	var lever: Dictionary = DungeonMap.LEVERS[0]
	var key := Vector3i(lever.cell.x, lever.cell.y, lever.side)
	var was: bool = dungeon.lever_on.get(key, false)
	player.restore(lever.cell, lever.side)
	player.world_click()
	check("a click on a lever pulls it, as F does", dungeon.lever_on.get(key, false) != was)
	player.world_click()  # And back, so nothing after this finds a gate moved.
	await create_timer(1.8).timeout


## The save, load and campfire buttons beside the arrows: they do what the keys and the Hearth Coal do, and the campfire greys out with no coal.
func _check_quick_buttons() -> void:
	var quick: Node = current_scene.get_node_or_null("QuickButtons")
	check("the quick buttons exist: save, load and campfire", quick != null and quick.buttons.size() == 3)
	if quick == null:
		return
	var cleric = party.members[0]
	var coal_def: Resource = load("res://data/items/hearth_coal.tres")
	var before_pack: Array = cleric.backpack.duplicate()
	for m in party.members:
		for list in [m.hands, m.quick, m.backpack]:
			for i in list.size():
				if list[i] != null and list[i].def.opens_camp_zone:
					list[i] = null
	quick._process(0.0)
	check("no Hearth Coal: the campfire button is greyed and a press only says so", party.hearth_coal_count() == 0 and quick.buttons.camp.self_modulate != Color.WHITE and party.use_hearth_coal() == "You carry no Hearth Coal.")
	var slot: int = cleric.backpack.find(null)
	cleric.backpack[slot] = ItemStack.wrap(coal_def)
	quick._process(0.0)
	check("a coal in any pack lights the campfire button", party.hearth_coal_count() == 1 and quick.buttons.camp.self_modulate == Color.WHITE and not party._find_hearth_coal().is_empty())
	cleric.backpack[slot] = null
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	quick.press("save")
	check("the save button saves, as F5 does", FileAccess.file_exists(SAVE_PATH))


func _finish() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("DONE fails=", fails)
	quit(fails)


## Record every GameEvents signal. False if the autoload is missing.
func _listen() -> bool:
	var bus := root.get_node_or_null("GameEvents")
	if bus == null:
		return false
	bus.fight_started.connect(func(): fight_log.append("started"))
	bus.fight_ended.connect(func(): fight_log.append("ended"))
	for event in EVENTS:
		events[event] = []
		if not bus.has_signal(event):
			return false
		bus.connect(event, func(a = null, b = null, c = null): events[event].append([a, b, c]))
	return true


## True if the signal has been sent exactly once so far, with these arguments (fewer than three are padded with null).
func _sent_once(event: String, args: Array) -> bool:
	var padded := args.duplicate()
	while padded.size() < 3:
		padded.append(null)
	return events.get(event, []).size() == 1 and events[event][0] == padded


func _event_counts() -> Dictionary:
	var counts := {}
	for event in EVENTS:
		counts[event] = events.get(event, []).size()
	return counts


func _find_nodes() -> void:
	party = get_first_node_in_group("party")
	player = get_first_node_in_group("player")
	dungeon = get_first_node_in_group("dungeon")


func _monster(file: String, cell: Vector2i, hp := -1) -> Node:
	return dungeon.spawn_monster(load("res://data/monsters/%s.tres" % file), cell, hp)


func _rest_everyone() -> void:
	for m in party.members:
		m.hp = m.base.max_hp
		m.mana = float(m.base.max_mana)
		m.cooldown_left = 0.0
		m.buffs.clear()
		m.food_left = 0.0
		m.sick_left = 0.0
		m.shaken_left = 0.0
		party.hp_changed.emit(m.slot)


func _total_hp() -> int:
	var total := 0
	for m in party.members:
		total += m.hp
	return total


# --------------------------------------------------------------------------
# Light and darkness (torches and candles)
# --------------------------------------------------------------------------

## The party's light is what it holds: the start (a lit torch, two candles), burning only while held, stowing keeps the time, the
## brightest counts with a capped bonus, a quick-slot candle swaps in, burning out (light_out, the stub gone), light_changed only
## when the light really changes, the torch's fire and a slime recoiling, a slipped torch burning on the floor and going home lit,
## and a light's burn time and floor flame surviving a save.
func _check_light() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	var torch: Resource = load("res://data/items/torch.tres")
	var candle: Resource = load("res://data/items/candle.tres")
	var holy: Resource = load("res://data/items/holy_symbol.tres")
	var cleric = party.members.filter(func(m): return m.class_id() == "cleric")[0]
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var hud: Node = get_first_node_in_group("hud")
	var light_node: Node = get_first_node_in_group("party_light")
	check("light: the cleric starts with a lit torch in hand and two candles in a quick slot", cleric.hands[0] != null and cleric.hands[0].def == torch
			and cleric.quick[0] != null and cleric.quick[0].def == candle and cleric.quick[0].count == 2)
	check("light: the party's light is the torch (level %.2f)" % party.light_level(), is_equal_approx(party.light_level(), torch.light_energy)
			and party.brightest_light() == cleric.hands[0])
	light_node._process(0.0)
	check("light: the party light node shines with it", light_node != null and light_node.visible and is_equal_approx(light_node.omni_range, torch.light_range))
	check("light: a torch is a weak swing from the front row", party.action_for(cleric.slot, 0) == (party.Act.MELEE if party.can_melee(cleric.slot) else party.Act.CANT_REACH))
	var lit = cleric.hands[0]
	lit.burn_left = -1.0
	party._process(10.0)
	check("light: it burns while held (%.1f s left)" % lit.seconds_left(), is_equal_approx(lit.seconds_left(), torch.burn_seconds - 10.0))
	# Stowed: out, its time kept; the light goes with it.
	var changed_before: int = events.light_changed.size()
	cleric.hands[0] = null
	cleric.backpack[11] = lit
	party._process(5.0)
	check("light: stowed, it stops burning and keeps its time", is_equal_approx(lit.seconds_left(), torch.burn_seconds - 10.0) and lit.burn_left > 0.0)
	check("light: the party is dark, and light_changed said so once", party.light_level() == 0.0 and events.light_changed.size() == changed_before + 1
			and is_zero_approx(float(events.light_changed[-1][0])))
	light_node._process(0.0)
	check("light: the party light node is off in the dark", not light_node.visible)
	party._process(1.0)
	check("light: no light_changed while nothing changes", events.light_changed.size() == changed_before + 1)
	check("light: a used torch does not stack with a fresh one", not lit.can_stack_with(ItemStack.of(torch, 1)) and ItemStack.of(torch, 1).can_stack_with(ItemStack.of(torch, 1)))
	# A candle from the quick slot: one comes off the stack into the free hand, lit.
	cleric.cooldown_left = 0.0
	var r: Dictionary = party.use_quick(cleric.slot, 0)
	check("light: a quick-slot candle goes lit into the free hand", r.used and cleric.hands[0] != null and cleric.hands[0].def == candle
			and cleric.hands[1].def == holy and cleric.quick[0].count == 1 and is_equal_approx(party.light_level(), candle.light_energy))
	# Two lights: the brightest counts, a little brighter, capped.
	fighter.hands[1] = ItemStack.of(torch, 1)
	var cfg: Resource = load("res://data/light.tres")
	check("light: two lights: the brightest, a little brighter (%.2f)" % party.light_level(),
			is_equal_approx(party.light_level(), snappedf(torch.light_energy * (1.0 + minf(cfg.extra_light_cap, cfg.extra_light_bonus)), 0.01)))
	# Burning out.
	var out_before: int = events.light_out.size()
	fighter.hands[1].burn_left = 0.05
	party._process(0.1)
	check("light: a light that burns out is gone, with a line", fighter.hands[1] == null
			and hud.lines.any(func(l): return str(l.text) == "%s's torch gutters out." % fighter.name()))
	check("light: light_out once, naming the hero", events.light_out.size() == out_before + 1 and events.light_out[-1][0] == fighter.hero_index)
	# A single light in a quick slot swaps with the light in hand, which is put out into the slot.
	cleric.quick[0] = ItemStack.of(torch, 1)
	r = party.use_quick(cleric.slot, 0)
	check("light: a quick-slot torch swaps with the candle in hand, which goes out into the slot", r.used and cleric.hands[0].def == torch
			and cleric.quick[0] != null and cleric.quick[0].def == candle)
	# The torch's fire: a hit on a slime makes it recoil a tile.
	var slime: Node = _monster("slime", AHEAD_1, 50)
	fighter.hands[0] = ItemStack.of(torch, 1)
	var hit := false
	for i in 40:
		fighter.cooldown_left = 0.0
		var hp_before: int = slime.hp
		party._melee(fighter, 0)
		if slime.hp < hp_before:
			hit = true
			check("light: a torch hit adds fire (%d damage, at least %d)" % [hp_before - slime.hp, torch.damage_min + torch.fire_damage_min],
					hp_before - slime.hp >= torch.damage_min + torch.fire_damage_min)
			break
	check("light: the torch hit the slime", hit)
	check("light: the slime fears fire and recoils a tile", hit and slime.cell == AHEAD_2
			and hud.lines.any(func(l): return str(l.text) == "The slime recoils from the flame."))
	dungeon.clear_monsters()
	# A slip: the torch rolls onto the tile in front still burning, and goes home lit.
	var slipped := false
	for i in 60:
		fighter.cooldown_left = 0.0
		if fighter.hands[0] == null:
			break
		party._critical_fail(fighter, 0, torch, false, AHEAD_1)
		slipped = fighter.hands[0] == null
		if slipped:
			break
	var lights: Node = get_first_node_in_group("lights")
	var on_floor = dungeon.item_at(AHEAD_1)
	check("light: a slipped torch lies in front, still burning", slipped and on_floor != null and on_floor.def == torch and on_floor.burning
			and lights != null and lights.burning.size() == 1)
	var floor_left: float = on_floor.seconds_left() if on_floor != null else 0.0
	lights._process(2.0)
	check("light: it burns down on the floor", on_floor != null and is_equal_approx(on_floor.seconds_left(), floor_left - 2.0))
	var data = SaveGame.stack_to_data(on_floor)
	var back: RefCounted = SaveGame.data_to_stack(data)
	check("light: its burn time and floor flame survive a save", back != null and back.burning and is_equal_approx(back.burn_left, on_floor.burn_left))
	lights.restore()
	check("light: after a load the burning lights are lit again", lights.burning.size() == 1)
	var picked: RefCounted = dungeon.take_item(AHEAD_1)
	var home: String = party.return_to_origin(picked)
	lights._process(0.0)
	check("light: picked up, it goes back to the hand it slipped from, lit there", home != "" and fighter.hands[0] == picked
			and not picked.burning and lights.burning.is_empty())
	# Put the party back as it started.
	fighter.hands = [null, null]
	cleric.hands = [ItemStack.of(torch, 1), ItemStack.of(holy, 1)]
	cleric.quick[0] = ItemStack.of(candle, 2)
	cleric.backpack[11] = null
	party._process(0.0)
	_rest_everyone()


## A spellbook or holy symbol only goes in the hand of a hero who casts that magic; anyone may carry one in a backpack.
func _check_focus_hands() -> void:
	var book: Resource = load("res://data/items/spellbook.tres")
	var symbol: Resource = load("res://data/items/holy_symbol.tres")
	var by_class := {}
	for m in party.members:
		by_class[m.class_id()] = m
	check("focus: only the Mage can hold the spellbook, only the Cleric the holy symbol",
			party.can_equip(by_class.mage, book) and not party.can_equip(by_class.fighter, book) and not party.can_equip(by_class.thief, book)
			and not party.can_equip(by_class.cleric, book) and party.can_equip(by_class.cleric, symbol) and not party.can_equip(by_class.mage, symbol))
	var cursor: Node = get_first_node_in_group("cursor")
	var fighter = by_class.fighter
	var before = fighter.hands[1]
	cursor.hold(ItemStack.of(book, 1))
	var why: String = party.place_in_hand(fighter.slot, 1, cursor)
	check("focus: the Fighter's hand refuses the spellbook, and it stays on the cursor (%s)" % why,
			why == "Brannoc can't make use of the spellbook." and fighter.hands[1] == before and cursor.is_holding())
	check("focus: but it fits in his backpack", party.add_to_backpack(fighter.slot, cursor.release()))
	fighter.backpack[fighter.backpack.find(fighter.backpack.filter(func(s): return s != null and s.def == book)[0])] = null


# --------------------------------------------------------------------------
# Combat
# --------------------------------------------------------------------------

func _check_kill() -> void:
	_rest_everyone()
	var slime: Node = _monster("slime", AHEAD_1)
	var swings := 0
	while not slime.dying and swings < 200:
		party.members[0].cooldown_left = 0.0
		party.act(0, 0)  # The front-left hero swings with whatever is in their first hand.
		swings += 1
	check("a hero kills the monster in front (%d swings)" % swings, slime.dying and slime.hp <= 0)
	check("the dead monster's tile is free", not DungeonMap.is_occupied(AHEAD_1))
	check("event: monster_killed once, naming the monster, its tile and the hero",
			_sent_once("monster_killed", [load("res://data/monsters/slime.tres"), AHEAD_1, party.members[0].hero_index]))
	dungeon.clear_monsters()


func _check_monster_hit() -> void:
	_rest_everyone()
	var skeleton: Node = _monster("skeleton", AHEAD_1)
	var before := _total_hp()
	var blows := 0
	while _total_hp() == before and blows < 60:
		party.take_hit_from(skeleton)
		blows += 1
	check("a monster's hit lowers a hero's HP (%d blows)" % blows, _total_hp() < before)
	var hurt_events: Array = events.hero_hurt
	check("event: hero_hurt once, with the HP lost and the source", hurt_events.size() == 1 and hurt_events[0][1] == before - _total_hp()
			and hurt_events[0][2] == "monster" and party.members.any(func(m): return m.hero_index == hurt_events[0][0] and m.hp < m.base.max_hp))
	var front_only := true  # A monster in front reaches the front row (positions 0 and 1) only.
	for m in party.members:
		if m.slot >= 2 and m.hp < m.base.max_hp:
			front_only = false
	check("a monster in front hurts the front row only", front_only)
	var overlay: Node = get_first_node_in_group("hit_overlay")
	check("a landed blow plays the monster's hit effect across the view (%s)" % skeleton.def.hit_effect,
			overlay != null and overlay.playing.size() >= 1 and overlay.playing[-1].sprite.texture.resource_path.ends_with("skeleton_claws_sheet.png"))
	var every_effect := true
	for file in ["skeleton", "skeleton_guard", "slime", "slime_acid"]:
		var effect: String = load("res://data/monsters/%s.tres" % file).hit_effect
		every_effect = every_effect and effect != "" and overlay.play(effect, "left", true)
	check("every monster's hit effect exists and plays (crits and side hits too)", every_effect)
	dungeon.clear_monsters()


## A monster's blow lands on the impact frame of its swing: the damage (and with it the red flash, the shake and the sound) arrives
## as that frame appears, and the monster does not rear back or stretch first (MonsterDef.attack_hit_frame, monster.behaviour._begin_swing).
func _check_attack_timing() -> void:
	for file in ["skeleton", "skeleton_guard", "slime", "slime_acid"]:
		_rest_everyone()
		dungeon.clear_monsters()
		player.restore(SPOT, EAST)
		var monster: Node = _monster(file, AHEAD_1)
		var def: Resource = monster.def
		var impact: int = def.attack_frames[def.attack_hit_frame]
		var seen := {"start": -1.0, "hit": -1.0, "frame": -1, "drift": 0.0}
		var started := Time.get_ticks_msec()
		var on_hit := func(_slot, _damage):
			if seen.hit < 0.0:
				seen.hit = (Time.get_ticks_msec() - started) / 1000.0
				seen.frame = monster.sprite.frame
		party.hero_hit.connect(on_hit)
		while seen.hit < 0.0 and (Time.get_ticks_msec() - started) < 6000:
			await process_frame
			var now := (Time.get_ticks_msec() - started) / 1000.0
			if monster._swinging and seen.start < 0.0:
				seen.start = now
			seen.drift = maxf(seen.drift, maxf((monster.sprite.scale - Vector3.ONE).length(), absf(monster.sprite.position.y - monster._sprite_height() / 2.0)))
		party.hero_hit.disconnect(on_hit)
		var wait: float = seen.hit - seen.start
		var expected: float = def.attack_hit_frame / def.attack_fps
		check("%s: the blow lands (the swing began %.2f s earlier, the impact frame is %.2f s in)" % [file, wait, expected],
				seen.hit >= 0.0 and seen.start >= 0.0 and absf(wait - expected) < 0.12)
		check("%s: the impact frame is on screen as it lands (frame %d, wanted %d)" % [file, seen.frame, impact], absi(seen.frame - impact) <= 1)
		check("%s: no pull-back or stretch before the blow" % file, seen.drift < 0.001)
	dungeon.clear_monsters()
	_rest_everyone()


## Monster pacing (MonsterDef step_interval, reaction_delay, arrival_recovery, wind_up): a monster that steps up to the party
## can't strike in the same moment, waits out its arrival recovery, and a party step away never makes it move sooner.
func _check_pacing() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	var monster: Node = _monster("skeleton", AHEAD_2)
	var def: Resource = monster.def
	await process_frame
	monster.move_wait = 0.0
	monster._process(0.0)  # Its move comes up: it steps next to the party...
	monster._process(10.0)  # ...and even a huge frame in the same moment brings no blow.
	check("pacing: a monster steps up to the party on its own clock", monster.cell == AHEAD_1)
	check("pacing: a monster can't step and attack in the same tick", monster.blows_struck == 0 and not monster._swinging
			and monster.attack_cooldown >= def.attack_interval * def.wind_up - 0.001)
	await create_timer(def.arrival_recovery * 0.5 + 0.35).timeout  # (0.35: the step animation is 0.3 s.)
	check("pacing: after the step it waits out its arrival recovery before the wind-up (%.2f s left)" % monster.recovery_left,
			monster.recovery_left > 0.0 and monster.blows_struck == 0 and not monster._swinging
			and monster.attack_cooldown >= def.attack_interval * def.wind_up - 0.001)
	# The party steps back: a short beat before it follows, and never sooner than its own clock.
	monster.move_wait = 0.05
	player.restore(SPOT + Vector2i(0, -1), EAST)  # (6,12): north, out of its reach.
	monster._process(0.0)
	check("pacing: when the party steps out of reach it waits its reaction delay", monster.move_wait >= def.reaction_delay - 0.001)
	player.restore(SPOT, EAST)
	monster._process(0.0)
	monster.move_wait = def.step_interval
	player.restore(SPOT + Vector2i(0, -1), EAST)  # (6,12): north, out of its reach.
	monster._process(0.0)
	check("pacing: a party move never brings its next move forward", monster.move_wait >= def.step_interval - 0.001)
	check("pacing: normal monsters are much slower than the party (step %.1f s)" % def.step_interval, def.step_interval >= 1.0)
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	_rest_everyone()


func _check_hero_death() -> void:
	_rest_everyone()
	party.members[0].hp = 1
	party.members[1].hp = 1
	var skeleton: Node = _monster("skeleton", AHEAD_1)
	var blows := 0
	while party.members[0].is_alive() and party.members[1].is_alive() and blows < 80:
		party.take_hit_from(skeleton)
		blows += 1
	var dead: Array = party.members.filter(func(m): return not m.is_alive())
	check("a monster can kill a hero (%d blows)" % blows, dead.size() == 1)
	check("event: hero_died once, naming the hero", dead.size() == 1 and _sent_once("hero_died", [dead[0].hero_index]))
	dungeon.clear_monsters()
	_rest_everyone()


# --------------------------------------------------------------------------
# Spells
# --------------------------------------------------------------------------

## Where a hero holds a focus that lists this spell: [position, hand], or [] if nobody can cast it.
func _caster_of(spell: Resource) -> Array:
	for slot in party.members.size():
		for hand in 2:
			if spell in party.spells_in(slot, hand):
				return [slot, hand]
	return []


## Cast with full mana and no cooldown. Returns {"cast": bool, "spent": mana spent, "cost": the spell's cost}.
func _cast(file: String, target_slot := -1) -> Dictionary:
	var spell: Resource = load("res://data/spells/%s.tres" % file)
	var who := _caster_of(spell)
	if who.is_empty():
		return {"cast": false, "spent": 0.0, "cost": spell.mana_cost, "spell": spell, "slot": -1}
	var m = party.members[who[0]]
	m.mana = float(m.base.max_mana)
	m.cooldown_left = 0.0
	var before: float = m.mana
	var ok: bool = party.cast(who[0], who[1], spell, target_slot)
	return {"cast": ok, "spent": before - m.mana, "cost": spell.mana_cost, "spell": spell, "slot": who[0]}


func _spent_right(r: Dictionary) -> bool:
	return r.cast and is_equal_approx(r.spent, float(r.cost))


func _check_spells() -> void:
	_rest_everyone()
	# Magic Missile: the first monster in the line ahead, never missing.
	var target: Node = _monster("skeleton", AHEAD_2, 99)
	var r := _cast("magic_missile")
	check("Magic Missile hurts the monster ahead", r.cast and target.hp < 99)
	check("Magic Missile spends its mana", _spent_right(r))
	dungeon.clear_monsters()

	# Fireball: the target, and half the roll to a monster beside it.
	target = _monster("skeleton", AHEAD_2, 99)
	var beside: Node = _monster("skeleton", AHEAD_2 + Vector2i(1, 0), 99)
	r = _cast("fireball")
	check("Fireball hurts the monster ahead", r.cast and target.hp < 99)
	check("Fireball's blast catches the monster beside it", beside.hp < 99)
	check("Fireball spends its mana", _spent_right(r))
	dungeon.clear_monsters()

	# Chain Lightning: the monster ahead, then two leaps to the nearest, each weaker; a fourth is left alone.
	target = _monster("skeleton", AHEAD_2, 99)
	var second: Node = _monster("skeleton", AHEAD_2 + Vector2i(1, 0), 99)
	var third: Node = _monster("skeleton", AHEAD_2 + Vector2i(2, 0), 99)
	var fourth: Node = _monster("skeleton", AHEAD_2 + Vector2i(3, 0), 99)
	r = _cast("chain_lightning")
	var lost := [99 - target.hp, 99 - second.hp, 99 - third.hp, 99 - fourth.hp]
	check("Chain Lightning leaps twice, weaker each time (%s)" % [lost], r.cast and lost[0] >= 4 and lost[1] > 0
			and lost[1] < lost[0] and lost[2] > 0 and lost[2] <= lost[1] and lost[3] == 0)
	check("Chain Lightning spends its mana", _spent_right(r))
	dungeon.clear_monsters()

	# Heal: one hero.
	_rest_everyone()
	var hurt = party.members[0]
	hurt.hp = hurt.base.max_hp - 12
	r = _cast("heal", 0)
	check("Heal restores HP", r.cast and hurt.hp > hurt.base.max_hp - 12 and hurt.hp <= hurt.base.max_hp)
	check("Heal spends its mana", _spent_right(r))
	hurt.hp = hurt.base.max_hp
	var full := _cast("heal", 0)
	check("Heal on a healthy hero costs nothing", not full.cast and is_zero_approx(full.spent))

	# Bless: everyone alive.
	_rest_everyone()
	r = _cast("bless")
	var all_blessed := true
	for m in party.members:
		all_blessed = all_blessed and m.buffs.any(func(b): return b.spell == r.spell)
	check("Bless is on every living hero", r.cast and all_blessed)
	check("Bless spends its mana", _spent_right(r))

	# Shield: one hero's defence.
	_rest_everyone()
	var guarded = party.members[0]
	var plain: int = party.stats(guarded).defence
	r = _cast("shield", 0)
	check("Shield raises the target's defence", r.cast and party.stats(guarded).defence > plain)
	check("Shield spends its mana", _spent_right(r))
	_rest_everyone()

	# A cast the hero cannot afford costs nothing and says mana_low.
	var who := _caster_of(load("res://data/spells/magic_missile.tres"))
	var caster = party.members[who[0]]
	caster.mana = 0.0
	caster.cooldown_left = 0.0
	var low_before: int = events.mana_low.size()
	var cast_ok: bool = party.cast(who[0], who[1], load("res://data/spells/magic_missile.tres"))
	check("a cast with no mana fails and costs nothing", not cast_ok and is_zero_approx(caster.mana) and is_zero_approx(caster.cooldown_left))
	check("event: mana_low once, naming the hero", events.mana_low.size() == low_before + 1 and events.mana_low[-1][0] == caster.hero_index)
	_rest_everyone()


# --------------------------------------------------------------------------
# Food and resurrection
# --------------------------------------------------------------------------

## Hold Monster and the "held" status: who can be held (the tier table, a slime's shorter hold, wall monsters, tier 4 for half the time),
## what holding does (no moving or attacking, paused clocks, a frozen frame, still hittable, crit bonus), the recast wait, the
## signals, and running out by itself.
func _check_hold() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	var spell: Resource = load("res://data/spells/hold_monster.tres")
	var who := _caster_of(spell)
	check("hold: Hold Monster is in the mage's spellbook", not who.is_empty())
	if who.is_empty():
		return
	var mage = party.members[who[0]]
	var r := _cast("hold_monster")
	check("hold: with nothing in front it costs nothing", not r.cast and is_zero_approx(r.spent))
	var tiers: Resource = load("res://data/tiers.tres")
	check("hold: the tier table's held row (90/65/35/15%, full, full, half, half)", tiers.rows.held.chance == [90, 65, 35, 15]
			and tiers.rows.held.duration == [1.0, 1.0, 0.5, 0.5])
	var tier_ok := true
	for file in ["skeleton", "slime", "slime_acid"]:
		tier_ok = tier_ok and load("res://data/monsters/%s.tres" % file).tier == 1
	check("hold: skeletons and slimes are tier 1, the guard tier 2", tier_ok and load("res://data/monsters/skeleton_guard.tres").tier == 2)
	var slime: Node = _monster("slime", AHEAD_1)
	var slime_casts := 0
	while not slime.has_status("held") and slime_casts < 20:
		mage.spell_wait.clear()
		r = _cast("hold_monster")
		slime_casts += 1
	var hud: Node = get_first_node_in_group("hud")
	check("hold: a slime can be held, for less time, and quivers (%.2f s)" % slime.status_left("held"), slime.has_status("held")
			and absf(slime.status_left("held") - spell.status_seconds * 0.75) < 0.01
			and hud.lines.any(func(l): return str(l.text).contains("The slime quivers against the runes.")))
	dungeon.clear_monsters()
	var skel: Node = _monster("skeleton", AHEAD_1)
	var held_before: int = events.monster_held.size()
	var released_before: int = events.monster_released.size()
	var casts := 0
	var resisted := 0
	while not skel.has_status("held") and casts < 40:
		mage.spell_wait.clear()
		r = _cast("hold_monster")
		casts += 1
		if r.cast and not skel.has_status("held"):
			resisted += 1
	check("hold: it holds a skeleton (%d casts, %d resisted; every cast spent its mana)" % [casts, resisted], skel.has_status("held") and _spent_right(r)
			and absf(skel.status_left("held") - spell.status_seconds) < 0.01)
	var guard_odds: Dictionary = tiers.odds("held", load("res://data/monsters/skeleton_guard.tres"))
	var skel_odds: Dictionary = tiers.odds("held", skel.def)
	var slime_odds: Dictionary = tiers.odds("held", load("res://data/monsters/slime.tres"))
	check("hold: the odds come from the tier, with the slime's own override on top", skel_odds.chance == 90 and is_equal_approx(skel_odds.duration, 1.0)
			and guard_odds.chance == 65 and slime_odds.chance == 90 and is_equal_approx(slime_odds.duration, 0.75) and not slime_odds.immune
			and tiers.odds("no such status", skel.def).chance == 100)
	check("hold: its recast wait has started", party.spell_wait_left(who[0], spell) > 0.0)
	mage.cooldown_left = 0.0
	mage.mana = float(mage.base.max_mana)
	check("hold: it can't be cast again until the wait is over", not party.cast(who[0], who[1], spell) and is_equal_approx(mage.mana, float(mage.base.max_mana)))
	check("hold: event monster_held once, naming the monster and the mage", events.monster_held.size() == held_before + 1
			and events.monster_held[-1][0] == skel and events.monster_held[-1][1] == mage.hero_index)
	var cooldown: float = skel.attack_cooldown
	var wait: float = skel.move_wait
	var blows: int = skel.blows_struck
	var frame: int = skel.sprite.frame
	skel._process(1.0)
	skel._process(1.0)
	check("hold: a held monster doesn't move or attack, its clocks pause and its frame freezes", skel.blows_struck == blows and skel.cell == AHEAD_1
			and is_equal_approx(skel.attack_cooldown, cooldown) and is_equal_approx(skel.move_wait, wait) and skel.sprite.frame == frame)
	var thief: Resource = load("res://data/party/thief.tres")
	var fighter: Resource = load("res://data/party/fighter.tres")
	var dagger: Resource = load("res://data/items/dagger.tres")
	var thief_gain: int = CombatRules.crit_chance(thief, dagger, 0, true) - CombatRules.crit_chance(thief, dagger)
	var fighter_gain: int = CombatRules.crit_chance(fighter, null, 0, true) - CombatRules.crit_chance(fighter)
	check("hold: blows on a held monster crit more often, the thief's most (+%d, fighter +%d)" % [thief_gain, fighter_gain],
			skel.is_helpless() and thief_gain > fighter_gain and fighter_gain > 0)
	var hp_before: int = skel.hp
	for i in 30:
		party.members[0].cooldown_left = 0.0
		party.act(0, 0)
		if skel.hp < hp_before or skel.dying:
			break
	check("hold: a held monster can still be hit", skel.hp < hp_before or skel.dying)
	if not skel.dying:
		skel._process(10.0)
		check("hold: it runs out by itself", not skel.has_status("held") and not skel.is_helpless())
		check("hold: event monster_released once", events.monster_released.size() == released_before + 1 and events.monster_released[-1][0] == skel)
	dungeon.clear_monsters()
	var boss_def: Resource = load("res://data/monsters/skeleton.tres").duplicate()
	boss_def.tier = 4
	var boss: Node = dungeon.spawn_monster(boss_def, AHEAD_1)
	var boss_casts := 0
	while not boss.has_status("held") and boss_casts < 60:
		mage.spell_wait.clear()
		r = _cast("hold_monster")
		boss_casts += 1
	check("hold: a tier 4 monster is held for half the time (%.1f s after %d casts)" % [boss.status_left("held"), boss_casts],
			boss.has_status("held") and absf(boss.status_left("held") - spell.status_seconds * 0.5) < 0.01)
	dungeon.clear_monsters()
	var stubborn_def: Resource = load("res://data/monsters/skeleton.tres").duplicate()
	stubborn_def.status_overrides = {"held": {"chance": 1}}  # A per-monster override beats the tier table.
	var stubborn: Node = dungeon.spawn_monster(stubborn_def, AHEAD_1)
	var shrugs := 0
	for i in 5:
		mage.spell_wait.clear()
		r = _cast("hold_monster")
		if r.cast and not stubborn.has_status("held") and _spent_right(r) and str(get_first_node_in_group("hud").last_message).ends_with("The skeleton shrugs off the spell."):
			shrugs += 1
	check("hold: a resisted cast still costs its mana and says so (%d of 5)" % shrugs, shrugs >= 4)
	dungeon.clear_monsters()
	var wall_def: Resource = boss_def.duplicate()
	wall_def.tier = 1
	wall_def.wall_monster = true
	var wall: Node = dungeon.spawn_monster(wall_def, AHEAD_1)
	mage.spell_wait.clear()
	r = _cast("hold_monster")
	check("hold: a wall monster can't be held", not r.cast and not wall.has_status("held"))
	dungeon.clear_monsters()
	mage.spell_wait.clear()
	_rest_everyone()


## The rusty bear trap: setting it (only on a free tile; the Thief in half the time), stepping over it, disarming it by a click, a
## monster snapped (damage, held through the tier table's trap row, the trap closed on the tile, trap_triggered), the spring snapping,
## and the slime oozing through.
func _check_trap() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	var trap_def: Resource = load("res://data/items/bear_trap.tres")
	var traps: Node = get_first_node_in_group("traps")
	var hud: Node = get_first_node_in_group("hud")
	var cursor: Node = get_first_node_in_group("cursor")
	check("trap: the dungeon has a trap field", traps != null)
	if traps == null:
		return
	var thief = party.members.filter(func(m): return m.class_id() == "thief")[0]
	thief.quick[0] = ItemStack.of(trap_def, 2)
	var blocker: Node = _monster("skeleton", AHEAD_1)
	thief.cooldown_left = 0.0
	var r: Dictionary = party.use_quick(thief.slot, 0)
	check("trap: it can't be set on a monster, and nothing is spent", not r.used and thief.quick[0].count == 2)
	dungeon.clear_monsters()
	thief.cooldown_left = 0.0
	r = party.use_quick(thief.slot, 0)
	check("trap: setting it takes one from the stack and the thief half the time (%.2f s)" % thief.cooldown_left,
			r.used and thief.quick[0].count == 1 and is_equal_approx(thief.cooldown_left, trap_def.set_seconds * 0.5)
			and traps.armed_at(AHEAD_1) == null)
	traps._process(1.0)
	check("trap: once the time is up it lies armed in front", traps.armed_at(AHEAD_1) == trap_def)
	thief.cooldown_left = 0.0
	r = party.use_quick(thief.slot, 0)
	check("trap: not on a tile that already has one", not r.used and thief.quick[0].count == 1)
	thief.quick[0] = null
	player._try_move(Vector2i(1, 0))
	check("trap: the party steps over its own trap safely", traps.armed_at(AHEAD_1) == trap_def and str(hud.last_message).ends_with("steps carefully over the trap."))
	await create_timer(0.3).timeout
	player.restore(SPOT, EAST)
	player.world_click()
	check("trap: clicking it picks it back up, disarmed", traps.armed_at(AHEAD_1) == null and cursor.is_holding() and cursor.held.def == trap_def)
	cursor.release()
	var saved_break: float = trap_def.break_chance
	trap_def.break_chance = 0.0
	traps.arm(AHEAD_1, trap_def, thief.hero_index)
	var triggered_before: int = events.trap_triggered.size()
	var skel: Node = _monster("skeleton", AHEAD_2, 50)
	skel.move_wait = 999.0
	skel._step(Vector2i(-1, 0))
	await create_timer(0.45).timeout
	check("trap: a monster stepping on it is snapped: hurt and held for %.1f s" % skel.status_left("held"),
			skel.hp < 50 and absf(skel.status_left("held") - trap_def.trap_seconds) < 0.3 and traps.armed_at(AHEAD_1) == null)
	check("trap: it lies closed on the tile, to be picked up again", dungeon.item_at(AHEAD_1) != null and dungeon.item_at(AHEAD_1).def == trap_def)
	check("trap: event trap_triggered once, naming the trap and the monster", events.trap_triggered.size() == triggered_before + 1
			and events.trap_triggered[-1][0] == trap_def and events.trap_triggered[-1][1] == skel)
	dungeon.clear_monsters()
	dungeon.set_pile(AHEAD_1, [])
	trap_def.break_chance = 1.0
	traps.arm(AHEAD_1, trap_def, thief.hero_index)
	skel = _monster("skeleton", AHEAD_2, 50)
	skel.move_wait = 999.0
	skel._step(Vector2i(-1, 0))
	await create_timer(0.45).timeout
	check("trap: sometimes its spring snaps and nothing is left", dungeon.item_at(AHEAD_1) == null and hud.lines.any(func(l): return str(l.text).contains("The trap's spring snaps.")))
	trap_def.break_chance = saved_break
	dungeon.clear_monsters()
	traps.arm(AHEAD_1, trap_def, thief.hero_index)
	var slime: Node = _monster("slime", AHEAD_2)
	slime.move_wait = 999.0
	var slime_hp: int = slime.hp
	slime._step(Vector2i(-1, 0))
	await create_timer(0.45).timeout
	check("trap: the slime oozes through it and it stays armed", traps.armed_at(AHEAD_1) == trap_def and slime.hp == slime_hp
			and not slime.has_status("held") and hud.lines.any(func(l): return str(l.text).contains("The slime oozes through the trap.")))
	traps.disarm(AHEAD_1)
	dungeon.clear_monsters()
	dungeon.set_pile(AHEAD_1, [])
	# Nothing gets past it: a tougher monster (the guard, tier 2) is held every time.
	trap_def.break_chance = 0.0
	var held_every_time := true
	for i in 6:
		traps.arm(AHEAD_1, trap_def, thief.hero_index)
		var guard: Node = _monster("skeleton_guard", AHEAD_2, 99)
		guard.move_wait = 999.0
		guard._step(Vector2i(-1, 0))
		await create_timer(0.45).timeout
		held_every_time = held_every_time and guard.has_status("held")
		dungeon.clear_monsters()
		dungeon.set_pile(AHEAD_1, [])
	trap_def.break_chance = saved_break
	check("trap: nothing gets past it: a skeleton guard is held every time (6 of 6)", held_every_time)
	# Dropped from the cursor onto the tile in front, it is set there, by the Thief (fastest).
	_rest_everyone()
	cursor.hold(ItemStack.of(trap_def, 2))
	player.world_click()
	check("trap: dropped in front, it is being set by the Thief and one stays on the cursor", traps.setting.size() == 1
			and traps.setting[0].setter == thief.hero_index and thief.cooldown_left > 0.0 and cursor.is_holding() and cursor.held.count == 1)
	traps._process(2.0)
	check("trap: ...and then lies armed", traps.armed_at(AHEAD_1) == trap_def)
	player.world_click()  # Onto a tile that has a trap already: refused, kept on the cursor.
	check("trap: dropped where it can't be set, it stays on the cursor", cursor.is_holding() and cursor.held.count == 1 and traps.armed_at(AHEAD_1) == trap_def)
	cursor.release()
	traps.disarm(AHEAD_1)
	# A snap the party can neither see nor hear is not news (a monster wandering onto a trap across the level): the trap still works.
	trap_def.break_chance = 0.0
	check("trap: a snap right in front is seen", traps.witness(AHEAD_2) == "seen")
	player.restore(Vector2i(9, 13), EAST)
	check("trap: three tiles away round a wall it is only heard", traps.witness(Vector2i(9, 10)) == "heard")
	check("trap: across the level, nobody knows", traps.witness(Vector2i(40, 40)) == "")
	player.restore(SPOT, EAST)
	DungeonMap.player_cell = Vector2i(40, 40)  # (The party "is" far away.)
	traps.arm(AHEAD_1, trap_def, thief.hero_index)
	var lines_before: int = hud.lines.size()
	var events_before: int = events.trap_triggered.size()
	skel = _monster("skeleton", AHEAD_2, 50)
	skel.move_wait = 999.0
	skel._step(Vector2i(-1, 0))
	await create_timer(0.45).timeout
	check("trap: out of sight and hearing it still snaps shut on the monster (hurt, held, spent)...", skel.hp < 50 and skel.has_status("held") and traps.armed_at(AHEAD_1) == null)
	check("trap: ...but says nothing: no log line, no news", hud.lines.size() == lines_before and events.trap_triggered.size() == events_before)
	trap_def.break_chance = saved_break
	dungeon.clear_monsters()
	dungeon.set_pile(AHEAD_1, [])
	player.restore(SPOT, EAST)
	_rest_everyone()


## The mini-boss (the Cursed Warden, tier 3) and the mana rate that goes with him: he guards the stairs, a bear trap holds him
## for half the time and only once a fight, and mana comes back at 1 point per 6 s.
func _check_warden() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	var warden_def: Resource = load("res://data/monsters/warden.tres")
	var placed: Array = DungeonMap.MONSTERS.filter(func(e): return e.def == "res://data/monsters/warden.tres")
	check("warden: floor 1 has one, in the corridor before the stairs", placed.size() == 1 and placed[0].cell == Vector2i(20, 22))
	check("warden: tier 3, a boss bar, 80 HP", warden_def.tier == 3 and warden_def.boss and warden_def.max_hp == 80)
	var odds: Dictionary = load("res://data/tiers.tres").odds("held", warden_def)
	check("warden: Hold Monster lands 35% of the time, for half as long", odds.chance == 35 and is_equal_approx(odds.duration, 0.5))
	var trap_def: Resource = load("res://data/items/bear_trap.tres")
	var traps: Node = get_first_node_in_group("traps")
	var saved_break: float = trap_def.break_chance
	trap_def.break_chance = 0.0
	traps.caught.clear()
	traps.arm(AHEAD_1, trap_def, -1)
	var warden: Node = _monster("warden", AHEAD_2)
	warden.move_wait = 999.0
	warden.attack_cooldown = 999.0
	warden._step(Vector2i(-1, 0))
	await create_timer(0.45).timeout
	check("warden: a trap holds him for %.1f s (half of %.1f)" % [warden.status_left("held"), trap_def.trap_seconds],
			absf(warden.status_left("held") - trap_def.trap_seconds * 0.5) < 0.3)
	warden.remove_status("held", false)
	dungeon.set_pile(AHEAD_1, [])
	traps.arm(AHEAD_2, trap_def, -1)
	warden._step(Vector2i(1, 0))
	await create_timer(0.45).timeout
	var hud: Node = get_first_node_in_group("hud")
	check("warden: a second trap in the same fight bites but does not hold him", not warden.has_status("held") and traps.armed_at(AHEAD_2) == null
			and hud.lines.any(func(l): return str(l.text).contains("tears free")))
	dungeon.set_pile(AHEAD_2, [])
	root.get_node("GameEvents").fight_ended.emit()
	traps.arm(AHEAD_1, trap_def, -1)
	warden._step(Vector2i(-1, 0))
	await create_timer(0.45).timeout
	check("warden: in a new fight a trap holds him again", warden.has_status("held"))
	trap_def.break_chance = saved_break
	dungeon.clear_monsters()
	dungeon.set_pile(AHEAD_1, [])
	traps.caught.clear()
	# Mana: 1 point per 6 s.
	var mage = party.members.filter(func(m): return m.class_id() == "mage")[0]
	mage.mana = 0.0
	party._process(6.0)
	check("mana: one point comes back in 6 s (%.2f)" % mage.mana, is_equal_approx(mage.mana, 1.0))
	var fight: Node = party.fight
	var waited := 0.0
	while fight.in_fight and waited < 8.0:  # Let the fight the traps started end, so later checks start calm.
		await create_timer(0.25).timeout
		waited += 0.25
	_rest_everyone()


## The plague rat (tier 1, fast, fears fire): its numbers, its nest, a bite that may make a hero sick, and the raw meat it leaves.
## Every torch-second in the game: in hands, backpacks, quick slots, the cursor, on the floor, and in the sconces that hold a torch.
## Torches are never created, so this stays the same through any lighting, taking and hanging (it only falls as a torch burns in a hand).
func _torch_seconds() -> float:
	var total := 0.0
	for stack in _all_torch_stacks():
		total += stack.seconds_left() * stack.count
	for key in dungeon.sconces:
		if dungeon.sconce_at(key) != DungeonMap.SCONCE_EMPTY:
			total += dungeon.sconce_time(key)
	return total


## How many torches there are: stacks of them anywhere, and the ones hanging in sconces.
func _torches_in_the_game() -> int:
	var n := 0
	for stack in _all_torch_stacks():
		n += stack.count
	for key in dungeon.sconces:
		if dungeon.sconce_at(key) != DungeonMap.SCONCE_EMPTY:
			n += 1
	return n


func _all_torch_stacks() -> Array:
	var cursor: Node = get_first_node_in_group("cursor")
	var stacks: Array = [cursor.held]
	for m in party.members:
		stacks += m.hands + m.backpack + m.quick
	for cell in dungeon.items:
		stacks += dungeon.items[cell].pile
	return stacks.filter(func(s): return s != null and s.def.fits_sconce)


## A lit torch can be thrown (7l.4): shift+click on its hand; it flies up to 4 tiles with its light, does 1-3 fire to a monster it hits (a monster that
## fears fire recoils, a doused one catches), burns where it lands, lights a slick there, keeps the time it had, and goes home to its hand when picked
## up. A candle cannot be thrown.
func _check_torch_throw() -> void:
	var torch: Resource = load("res://data/items/torch.tres")
	var candle: Resource = load("res://data/items/candle.tres")
	var fighter = null
	for m in party.members:
		if m.class_id() == "fighter":
			fighter = m
	var held_before := []
	for m in party.members:
		held_before.append(m.hands.duplicate())
	dungeon.clear_monsters()
	dungeon.oil.load_state({"slicks": [], "burning": []})
	check("torch throw: a torch can be thrown (1-3), a candle cannot", torch.can_throw() and torch.throw_damage_min == 1 and torch.throw_damage_max == 3 and not candle.can_throw())
	player.restore(SPOT, EAST)
	var torch_stack: RefCounted = ItemStack.of(torch, 1)
	torch_stack.burn_left = 90.0
	fighter.hands = [torch_stack, null]
	check("torch throw: a plain click on the hand still swings it (the front row), only shift+click throws", party.action_for(fighter.slot, 0) == party.Act.MELEE)

	# A candle: shift+click swings, nothing is thrown.
	var candle_stack: RefCounted = ItemStack.of(candle, 1)
	fighter.hands = [candle_stack, null]
	fighter.cooldown_left = 0.0
	party.act(fighter.slot, 0, true)
	check("torch throw: shift+click on a candle throws nothing", fighter.hands[0] == candle_stack and dungeon.item_at(Vector2i(10, 13)) == null and dungeon.lights.burning.is_empty())

	# Thrown with no monster: it flies the whole 4 tiles, with its light, and burns where it lands, keeping its time.
	fighter.hands = [torch_stack, null]
	fighter.cooldown_left = 0.0
	var lights_before := _count_omni(dungeon)
	party.act(fighter.slot, 0, true)
	var land := Vector2i(10, 13)  # Four tiles from the party's tile.
	check("torch throw: with the hand shift-clicked it flies 4 tiles (its light flies with it), the hand is empty and it lies burning there",
			fighter.hands[0] == null and _count_omni(dungeon) > lights_before and dungeon.fire_at(land) and dungeon.lights.burning.any(func(e): return e.cell == land))
	var lying: RefCounted = dungeon.item_at(land)
	check("torch throw: it keeps the time it had (90 s, less a moment), and remembers the hand it left", lying != null and lying.def == torch and lying.burning and lying.burn_left > 80.0 and lying.burn_left <= 90.0
			and lying.origin.has("hero") and lying.origin.hero == fighter.hero_index)

	# Picking it up sends it home to the hand.
	var taken: RefCounted = dungeon.take_item(land)
	var home: String = party.return_to_origin(taken)
	check("torch throw: picked up it goes home to the hand it left", home != "" and fighter.hands[0] == taken and fighter.hands[0].def == torch)
	await create_timer(0.2).timeout
	check("torch throw: and the floor flame is out", dungeon.lights.burning.is_empty())

	# At a monster: a landed hit does 1-3 fire (a crit may double it), a monster that fears fire recoils; the torch lies burning on its tile.
	var hit := false
	var tries := 0
	var slime: Node = null
	while not hit and tries < 12:
		tries += 1
		dungeon.clear_monsters()
		slime = _monster("slime", AHEAD_2, 40)
		slime.move_wait = 999.0
		slime.attack_cooldown = 0.0
		fighter.hands = [ItemStack.of(torch, 1), null]
		fighter.cooldown_left = 0.0
		party.act(fighter.slot, 0, true)
		hit = slime.hp < 40
	check("torch throw: a landed hit does 1-3 fire (a crit up to 6), the slime recoils from it, and the torch lies burning on its tile (%d throws)" % tries,
			hit and 40 - slime.hp >= 1 and 40 - slime.hp <= 6 and slime.attack_cooldown >= LightConfig.get_config().recoil_delay and dungeon.fire_at(AHEAD_2))
	while dungeon.take_item(AHEAD_2) != null:
		pass  # (Every throw that missed also left a burning torch on that tile: take them all, however many the dice gave.)
	dungeon.clear_monsters()

	# A doused monster hit by a thrown torch takes +6 and burns.
	hit = false
	tries = 0
	var doused: Node = null
	while not hit and tries < 12:
		tries += 1
		dungeon.clear_monsters()
		doused = _monster("skeleton", AHEAD_2, 99)
		doused.add_status(load("res://data/statuses/held.tres"), 30.0, 1)
		doused.add_status(load("res://data/statuses/doused.tres"), 30.0, 1)
		fighter.hands = [ItemStack.of(torch, 1), null]
		fighter.cooldown_left = 0.0
		party.act(fighter.slot, 0, true)
		hit = doused.hp < 99
	check("torch throw: a doused monster hit by a thrown torch takes the +6 and burns (%d throws)" % tries, hit and doused.has_status("burning") and not doused.has_status("doused") and 99 - doused.hp >= 7)
	while dungeon.take_item(AHEAD_2) != null:
		pass
	dungeon.clear_monsters()
	dungeon.lights.restore()

	# It lights a slick where it lands.
	dungeon.oil.add_slick(land)
	fighter.hands = [ItemStack.of(torch, 1), null]
	fighter.cooldown_left = 0.0
	party.act(fighter.slot, 0, true)
	await create_timer(0.3).timeout
	check("torch throw: landing on a slick lights it", dungeon.oil.is_burning(land))
	dungeon.take_item(land)

	# In a curse zone it fizzles where it lands.
	dungeon.oil.load_state({"slicks": [], "burning": []})
	var real_zones: Array = DungeonMap.CURSE_ZONES
	DungeonMap.CURSE_ZONES = [{"id": "smoke_throw", "tiles": [Vector2i(9, 13), Vector2i(10, 13)]}]
	dungeon.curse.pocket_left = 0.0
	fighter.hands = [ItemStack.of(torch, 1), null]
	fighter.cooldown_left = 0.0
	party.act(fighter.slot, 0, true)
	var cold: RefCounted = dungeon.item_at(land)
	check("torch throw: thrown into a curse zone it fizzles where it lands and can be picked up cold", cold != null and not cold.burning and not dungeon.lights.burning.any(func(e): return e.stack == cold))
	dungeon.take_item(land)
	DungeonMap.CURSE_ZONES = real_zones

	for i in party.members.size():
		party.members[i].hands = held_before[i]
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)


func _count_omni(node: Node) -> int:
	var n := 0
	for child in node.get_children():
		if child is OmniLight3D:
			n += 1
		n += _count_omni(child)
	return n


## The Flask of oil (7l.5): thrown at the floor it lands on the tile in front and leaves a slick; thrown at a monster it is doused; fire (a
## Fireball, a torch swing, a burning torch lying there) lights a slick, which burns 6 s and hurts what stands on it; a doused monster hit by
## fire takes +6 and burns; oil on a weapon; refused in a curse zone; monsters that fear fire will not cross it; saved (see _check_save_load).
func _check_oil() -> void:
	var flask: Resource = load("res://data/items/oil_flask.tres")
	var doused_def: Resource = load("res://data/statuses/doused.tres")
	var fighter = null
	for m in party.members:
		if m.class_id() == "fighter":
			fighter = m
	var held_before := []
	for m in party.members:
		held_before.append(m.hands.duplicate())
	dungeon.clear_monsters()
	dungeon.oil.load_state({"slicks": [], "burning": []})
	fighter.hands = [ItemStack.of(load("res://data/items/short_sword.tres"), 1), ItemStack.of(flask, 3)]
	check("oil: a flask stacks to 3, can be thrown, and a hand click throws it", flask.max_stack == 3 and flask.is_oil and flask.can_throw() and party.action_for(fighter.slot, 1) == party.Act.THROW
			and party.quick_accepts(ItemStack.of(flask, 1)))
	player.restore(SPOT, EAST)
	var ignited_before: int = events.get("oil_ignited", []).size()

	# Thrown at the floor: it always lands on the tile in front, never under the party.
	fighter.cooldown_left = 0.0
	party.act(fighter.slot, 1)
	check("oil: thrown at the floor it leaves a slick on the tile in front, not under the party, and the flask is spent",
			dungeon.oil.has_slick(AHEAD_1) and not dungeon.oil.has_slick(SPOT) and fighter.hands[1].count == 2 and dungeon.oil.slicks[AHEAD_1].left > 119.0
			and get_first_node_in_group("hud").lines.any(func(l): return str(l.text).contains("Oil spreads")))

	# Thrown at a monster: doused for 30 s (a tier table row of its own; slimes too).
	var skeleton: Node = _monster("skeleton", AHEAD_2, 99)
	skeleton.add_status(load("res://data/statuses/held.tres"), 30.0, 1)  # (Held, so it stays on its tile.)
	fighter.cooldown_left = 0.0
	party.act(fighter.slot, 1)
	check("oil: thrown at a monster it is doused for 30 s, and the flask is spent", skeleton.has_status("doused") and skeleton.status_left("doused") > 29.0 and skeleton.status_left("doused") <= 30.0
			and fighter.hands[1].count == 1 and not dungeon.oil.has_slick(AHEAD_2))
	var odds_slime: Dictionary = load("res://data/tiers.tres").odds("doused", load("res://data/monsters/slime.tres"))
	var odds_warden: Dictionary = load("res://data/tiers.tres").odds("doused", load("res://data/monsters/warden.tres"))
	check("oil: doused has its own row in the tier table: slimes and the Warden can be doused", odds_slime.chance == 100 and not odds_slime.immune and odds_warden.chance == 100 and not odds_warden.immune)

	# Fire: a Fireball at the doused monster does +6 and sets it burning, and its blast lights the slick a tile away.
	var hp_before: int = skeleton.hp
	var r := _cast("fireball")
	await create_timer(1.2).timeout
	var after_blast: int = skeleton.hp
	check("oil: a Fireball on a doused monster does +6 (at least 11 in all) and sets it burning; it is no longer doused",
			r.cast and hp_before - after_blast >= 11 and skeleton.has_status("burning") and not skeleton.has_status("doused"))
	check("oil: the blast lit the slick beside it: it burns now, as a light in sprite_lights, and oil_ignited was sent once for that tile",
			dungeon.oil.is_burning(AHEAD_1) and not dungeon.oil.has_slick(AHEAD_1) and dungeon.oil.burning[AHEAD_1].light.is_in_group("sprite_lights")
			and events.get("oil_ignited", []).size() == ignited_before + 1 and events["oil_ignited"][-1][0] == AHEAD_1)
	await create_timer(3.2).timeout
	check("oil: burning does 2 a second for 3 s (about 6 in all, some of it before the blast was measured) and then stops", skeleton.hp <= after_blast - 3 and skeleton.hp >= after_blast - 8 and not skeleton.has_status("burning"))
	dungeon.clear_monsters()

	# A burning tile hurts a monster on it (a held one on a slick can be lit), lasts 6 s and then it is out.
	dungeon.oil.load_state({"slicks": [], "burning": []})
	var trapped: Node = _monster("skeleton", Vector2i(10, 13), 50)
	trapped.add_status(load("res://data/statuses/held.tres"), 30.0, 1)
	dungeon.oil.add_slick(Vector2i(10, 13))
	check("oil: fire on a tile with no oil does nothing, and a slick catches when fire touches it", not dungeon.oil.ignite(Vector2i(9, 13)) and dungeon.oil.has_slick(Vector2i(10, 13)))
	dungeon.oil.ignite(Vector2i(10, 13))
	await create_timer(2.3).timeout
	check("oil: a monster held on the slick takes 2 a second while it burns (the trap combo)", trapped.hp <= 46 and trapped.hp >= 44 and dungeon.oil.is_burning(Vector2i(10, 13)))
	dungeon.oil.burning[Vector2i(10, 13)].left = 1.4
	await create_timer(1.8).timeout
	check("oil: and then it is out", not dungeon.oil.is_burning(Vector2i(10, 13)) and not dungeon.fire_at(Vector2i(10, 13)))
	dungeon.clear_monsters()

	# Monsters that fear fire will not step onto it: burning oil, or a burning torch lying there.
	var slime: Node = _monster("slime", Vector2i(11, 13), 20)
	var plain: Node = _monster("skeleton", Vector2i(12, 13), 20)
	dungeon.oil.add_slick(Vector2i(10, 13))
	dungeon.oil.ignite(Vector2i(10, 13))
	var torch_def: Resource = load("res://data/items/torch.tres")
	var lying: RefCounted = ItemStack.of(torch_def, 1)
	dungeon.place_item(Vector2i(9, 13), lying)
	dungeon.lights.drop(Vector2i(9, 13), lying)
	check("oil: a slime will not step onto burning oil or onto a burning torch lying there", dungeon.fire_at(Vector2i(10, 13)) and dungeon.fire_at(Vector2i(9, 13))
			and not slime._can_enter(Vector2i(10, 13)) and not slime._can_enter(Vector2i(9, 13)))
	check("oil: a monster that does not fear fire may enter a burning tile", plain._can_enter(Vector2i(10, 13)) and not plain.def.fears_fire)
	dungeon.take_item(Vector2i(9, 13))
	dungeon.clear_monsters()

	# A burning torch lying on a slick lights it (a thrown torch landing there).
	dungeon.oil.load_state({"slicks": [], "burning": []})
	dungeon.oil.add_slick(Vector2i(8, 13))
	var dropped: RefCounted = ItemStack.of(torch_def, 1)
	dungeon.place_item(Vector2i(8, 13), dropped)
	dungeon.lights.drop(Vector2i(8, 13), dropped)
	await create_timer(0.3).timeout
	check("oil: a burning torch lying on a slick lights it", dungeon.oil.is_burning(Vector2i(8, 13)))
	dungeon.take_item(Vector2i(8, 13))
	dungeon.oil.load_state({"slicks": [], "burning": []})

	# The party standing in burning oil: each hero loses 1 a second.
	var hp_total_before := _total_hp()
	dungeon.oil.add_slick(SPOT)
	dungeon.oil.ignite(SPOT)
	await create_timer(1.3).timeout
	var alive: int = party.members.filter(func(m): return m.is_alive()).size()
	check("oil: the party standing on burning oil loses 1 HP a second each (%d lost, %d heroes)" % [hp_total_before - _total_hp(), alive], hp_total_before - _total_hp() == alive)
	dungeon.oil.load_state({"slicks": [], "burning": []})
	_rest_everyone()

	# Oil on a weapon: the next 3 landed hits do +2 fire; fire on a doused monster burns it.
	var blade: Dictionary = party.use_item(fighter.slot, flask)
	check("oil: used on a weapon (the inventory's use) it oils the next 3 hits, and a second flask is refused", blade.used and fighter.oiled_hits == 3 and not party.use_item(fighter.slot, flask).used)
	var target: Node = _monster("skeleton", AHEAD_1, 99)
	target.add_status(load("res://data/statuses/held.tres"), 60.0, 1)
	target.add_status(doused_def, 30.0, 1)
	var swings := 0
	while fighter.oiled_hits == 3 and swings < 60:
		fighter.cooldown_left = 0.0
		party.act(fighter.slot, 0)
		swings += 1
	check("oil: the first landed hit on a doused monster burns it (+6 and burning) and uses one of the three", fighter.oiled_hits == 2 and target.has_status("burning") and not target.has_status("doused"))
	while fighter.oiled_hits > 0 and swings < 200:
		fighter.cooldown_left = 0.0
		party.act(fighter.slot, 0)
		swings += 1
	check("oil: each landed hit used one (never a miss), and then the blade is plain", fighter.oiled_hits == 0)
	dungeon.clear_monsters()

	# Refused in a curse zone, and nothing spent; a slick will not catch there.
	var real_zones: Array = DungeonMap.CURSE_ZONES
	DungeonMap.CURSE_ZONES = [{"id": "smoke_oil", "tiles": [SPOT, AHEAD_1, AHEAD_2]}]
	dungeon.curse.pocket_left = 0.0
	fighter.hands[1] = ItemStack.of(flask, 3)
	fighter.cooldown_left = 0.0
	party.act(fighter.slot, 1)
	check("oil: the throw is refused with a line while the party stands in a curse zone, and nothing is spent",
			fighter.hands[1].count == 3 and not dungeon.oil.has_slick(AHEAD_1) and get_first_node_in_group("hud").lines.any(func(l): return str(l.text).begins_with("The air here hates fire.")))
	dungeon.oil.add_slick(AHEAD_2)
	check("oil: a slick will not catch in a zone", not dungeon.oil.ignite(AHEAD_2) and dungeon.oil.has_slick(AHEAD_2))
	DungeonMap.CURSE_ZONES = real_zones
	dungeon.oil.load_state({"slicks": [], "burning": []})

	for i in party.members.size():
		party.members[i].hands = held_before[i]
	_rest_everyone()
	player.restore(SPOT, EAST)


## Curse zones (7l.3): flames die inside one. A made-up zone along the long corridor (x 8-12, row 13) and the sconce at (12,14): held flames
## sputter and go out after a second and light again outside; a Bless's pocket lets them live for 20 s; sconces will not light and a lit one
## goes out; a torch dropped there fizzles; the Unquenchable's kind is untouched; a puzzle effect lifts the zone; entered / left news; nothing
## above tier 1 may be placed in one.
func _check_curse_zones() -> void:
	var torch: Resource = load("res://data/items/torch.tres")
	dungeon.clear_monsters()
	var held_before := []
	for m in party.members:
		held_before.append(m.hands.duplicate())
	var cleric = null
	var fighter = null
	for m in party.members:
		if m.class_id() == "cleric":
			cleric = m
		elif m.class_id() == "fighter":
			fighter = m
	cleric.hands = [null, ItemStack.of(load("res://data/items/holy_symbol.tres"), 1)]
	var flame: RefCounted = ItemStack.of(torch, 1)
	fighter.hands = [null, flame]
	for m in party.members:
		if m != cleric and m != fighter:
			m.hands = [null, null]
	var real_zones: Array = DungeonMap.CURSE_ZONES
	var zone_tiles := [Vector2i(8, 13), Vector2i(9, 13), Vector2i(10, 13), Vector2i(11, 13), Vector2i(12, 13), Vector2i(12, 14)]
	DungeonMap.CURSE_ZONES = [{"id": "smoke_zone", "tiles": zone_tiles}]
	var curse: Node = dungeon.curse
	curse.pocket_left = 0.0  # (An earlier Bless in these tests opened a pocket where the party stood.)
	var was_lit := []  # Sconces the zone puts out (here and within 2 tiles of it): lit again at the end, so floor 1 is as it was.
	for key in dungeon.sconces:
		if dungeon.sconce_at(key) == DungeonMap.SCONCE_LIT:
			was_lit.append(key)
	curse.zones_changed()
	player.restore(Vector2i(6, 13), 3)
	var entered_before: int = events.get("entered_curse_zone", []).size()
	var left_before: int = events.get("left_curse_zone", []).size()
	await create_timer(0.3).timeout
	check("zones: outside it the party's flame burns", not party.flames_out and party.held_lights().size() == 1 and party.light_level() > 0.0)
	check("zones: a zone has haze on every tile (two patches each) and a sconce in it was put out", curse._haze.size() == zone_tiles.size() * 2
			and dungeon.sconce_at(Vector3i(9, 13, 2)) == DungeonMap.SCONCE_UNLIT and dungeon.sconce_at(Vector3i(12, 14, 1)) == DungeonMap.SCONCE_UNLIT
			and is_equal_approx(dungeon.sconce_time(Vector3i(9, 13, 2)), 120.0))

	# The wall torches within 2 tiles of the haze AND in sight of it go out too: (6,12) is 2 tiles from the zone's west end with a clear line,
	# (6,11) is just as near but a wall hides the zone (the haze does not creep round corners, as the cave's corridor sconce needs), (3,7) is far.
	check("zones: a wall torch within 2 tiles and in sight went out too, one behind a wall and a far one did not, and it will not light again there",
			dungeon.sconce_at(Vector3i(6, 12, 3)) == DungeonMap.SCONCE_UNLIT and dungeon.sconce_at(Vector3i(6, 11, 1)) == DungeonMap.SCONCE_LIT
			and dungeon.sconce_at(Vector3i(3, 7, 0)) == DungeonMap.SCONCE_LIT and dungeon.sconces[Vector3i(6, 12, 3)].light == null
			and not dungeon.light_sconce(Vector3i(6, 12, 3)) and dungeon.sconce_blocked(Vector2i(6, 12)) and not dungeon.sconce_blocked(Vector2i(3, 7)))

	# Every light fixed in the world within 2 tiles goes out: the niche's candle at (8,13) (in the zone), and a torch dropped 2 tiles away fizzles.
	var niche = dungeon.alcoves.filter(func(a): return a.cell == Vector2i(8, 13))
	var far_niches: Array = dungeon.alcoves.filter(func(a): return DungeonMap.curse_zone_near(a.cell, 2) == "")
	check("zones: the candle in a wall niche in the zone is out (its flame picture and light gone), the niches far away still burn",
			niche.size() == 1 and not niche[0].lit and not niche[0].light.visible and not niche[0].node.flame.visible
			and far_niches.all(func(a): return a.lit and a.light.visible))
	var near_torch: RefCounted = ItemStack.of(torch, 1)
	dungeon.place_item(Vector2i(6, 13), near_torch)
	dungeon.lights.drop(Vector2i(6, 13), near_torch)
	check("zones: a burning torch dropped 2 tiles from the zone fizzles too", not near_torch.burning and dungeon.light_blocked(Vector2i(6, 13)) and not dungeon.flame_blocked(Vector2i(6, 13)))
	dungeon.take_item(Vector2i(6, 13))

	# Walking in: the flame sputters for a second, then it is out, and not a word until then.
	var lines_before: int = get_first_node_in_group("hud").lines.size()
	player.restore(Vector2i(10, 13), 3)
	await create_timer(0.4).timeout
	var left_s: float = flame.seconds_left()
	check("zones: entering sends the news once, and the flame is still lit but sputtering", events.get("entered_curse_zone", []).size() == entered_before + 1
			and events["entered_curse_zone"][-1][0] == "smoke_zone" and not party.flames_out and party.sputter_left > 0.0 and party.held_lights().size() == 1)
	check("zones: nothing is said until a flame dies", get_first_node_in_group("hud").lines.size() == lines_before)
	await create_timer(1.1).timeout
	check("zones: after a second the held flame is out (no light) and the air says so", party.flames_out and party.held_lights().is_empty() and is_equal_approx(party.light_level(), 0.0)
			and get_first_node_in_group("hud").lines.any(func(l): return str(l.text) == "The air here hates fire."))
	var out_left: float = flame.seconds_left()
	await create_timer(0.3).timeout
	check("zones: a flame that is out burns no time", is_equal_approx(flame.seconds_left(), out_left) and out_left < left_s)

	# The Unquenchable's kind stays lit.
	var proof_def: Resource = torch.duplicate()
	proof_def.curse_proof = true
	fighter.hands = [null, ItemStack.of(proof_def, 1)]
	await create_timer(0.2).timeout
	check("zones: a curse-proof light is never put out", not party.carries_flame() and party.held_lights().size() == 1 and not party.snuffed(fighter.hands[1]))
	fighter.hands = [null, flame]

	# Sconces and the floor: they will not light, and a torch dropped there fizzles.
	check("zones: a sconce in a zone will not light (right click: the air hates fire)", not dungeon.light_sconce(Vector3i(12, 14, 1)) and dungeon.flame_blocked(Vector2i(12, 14))
			and dungeon.sconce_at(Vector3i(12, 14, 1)) == DungeonMap.SCONCE_UNLIT)
	var cold: RefCounted = ItemStack.of(torch, 1)
	cold.burn_left = 90.0
	dungeon.place_item(Vector2i(11, 13), cold)
	dungeon.lights.drop(Vector2i(11, 13), cold)
	check("zones: a burning torch dropped in a zone fizzles where it lands, cold, and keeps its time", not cold.burning and dungeon.lights.burning.is_empty() and is_equal_approx(cold.burn_left, 90.0))
	dungeon.take_item(Vector2i(11, 13))
	var stub: RefCounted = dungeon.take_sconce_torch(Vector3i(12, 14, 1), torch)
	var hung_ok: bool = dungeon.hang_sconce_torch(Vector3i(12, 14, 1), stub)
	check("zones: a torch hung in a bare bracket in a zone stays unlit, keeping its time", hung_ok and dungeon.sconce_at(Vector3i(12, 14, 1)) == DungeonMap.SCONCE_UNLIT
			and is_equal_approx(dungeon.sconce_time(Vector3i(12, 14, 1)), 120.0) and dungeon.sconces[Vector3i(12, 14, 1)].light == null)

	# Leaving: the flame lights again at once.
	player.restore(Vector2i(6, 13), 3)
	await create_timer(0.3).timeout
	check("zones: leaving it the flame burns again, and the left news is sent", not party.flames_out and party.held_lights().size() == 1
			and events.get("left_curse_zone", []).size() == left_before + 1 and events["left_curse_zone"][-1][0] == "smoke_zone")

	# A Bless makes a pocket.
	player.restore(Vector2i(10, 13), 3)
	cleric.shaken_left = 0.0
	cleric.spell_wait.clear()
	var r := _cast("bless")
	await create_timer(0.3).timeout
	check("zones: a Bless opens a pocket of about 20 s here and the air steadies", r.cast and curse.pocket_left > 19.0 and curse.pocketed(Vector2i(10, 13)) and curse.pocketed(Vector2i(11, 14))
			and not curse.pocketed(Vector2i(13, 13)) and not dungeon.flame_blocked(Vector2i(10, 13)))
	await create_timer(1.5).timeout
	check("zones: in the pocket the flame lives (no sputter, no going out)", not party.flames_out and party.held_lights().size() == 1)
	check("zones: a torch dropped in the pocket burns there", (func():
		var t: RefCounted = ItemStack.of(torch, 1)
		dungeon.place_item(Vector2i(11, 13), t)
		dungeon.lights.drop(Vector2i(11, 13), t)
		var burns: bool = t.burning and dungeon.lights.burning.size() == 1
		return burns).call())
	curse.pocket_left = 0.2
	await create_timer(0.6).timeout
	check("zones: when the pocket ends the burning torch on the floor goes out", dungeon.lights.burning.is_empty())
	await create_timer(1.3).timeout
	check("zones: and the held flame sputters and goes out again", party.flames_out and party.held_lights().is_empty())
	dungeon.take_item(Vector2i(11, 13))

	# A puzzle effect lifts the zone for good.
	var Puzzles := preload("res://scripts/puzzles.gd")
	Puzzles.run(dungeon, {"kind": "clear_curse_zone", "id": "smoke_zone"})
	await create_timer(0.3).timeout
	check("zones: a puzzle effect lifts it: the flame burns again, the haze is gone, the run flag is set and a sconce lights",
			DungeonMap.zone_cleared("smoke_zone") and DungeonMap.flag("curse_zone.smoke_zone.cleared", false) == true and curse._haze.is_empty()
			and not party.flames_out and party.held_lights().size() == 1 and dungeon.light_sconce(Vector3i(12, 14, 1)) and DungeonMap.curse_zone_at(Vector2i(10, 13)) == "")

	# Nothing above tier 1 may be placed in a zone.
	DungeonMap.flags.erase("curse_zone.smoke_zone.cleared")
	var real_monsters: Array = DungeonMap.MONSTERS
	DungeonMap.MONSTERS = [{"def": "res://data/monsters/skeleton.tres", "cell": Vector2i(9, 13)}, {"def": "res://data/monsters/warden.tres", "cell": Vector2i(10, 13)},
			{"def": "res://data/monsters/skeleton_guard.tres", "cell": Vector2i(20, 1)}]
	var bad: Array = DungeonMap.zone_tier_violations()
	check("zones: a tier 1 monster may stand in a zone, the Warden (tier 3) is reported, a guard outside it is not", bad.size() == 1 and bad[0].def.ends_with("warden.tres") and bad[0].tier == 3)
	DungeonMap.MONSTERS = real_monsters

	# Back to floor 1.
	DungeonMap.CURSE_ZONES = real_zones
	curse.zones_changed()
	await create_timer(0.1).timeout  # (The niches light again by themselves once the zone is gone.)
	for key in was_lit:
		dungeon.light_sconce(key)
	for i in party.members.size():
		party.members[i].hands = held_before[i]
	party.set_flames_out(false)
	player.restore(Vector2i(6, 13), 3)
	await create_timer(0.2).timeout
	check("zones: floor 1 has only the cave's, and nothing is left over", DungeonMap.CURSE_ZONES.size() == 1 and DungeonMap.CURSE_ZONES[0].id == "cave" and not party.flames_out and dungeon.alcoves.all(func(a): return a.lit))


## How a curse zone looks (the fog and the edge glow): the fog creeps in from the zone's edges, a Bless pushes it back and the edge glow
## with it, both creep back over the pocket's last seconds, the glow thickens the longer the party stays dark, Reduce flashing holds it
## steady, and a flame that dies leaves a wisp. Driven by calling the curse node's own ticks, so it does not depend on real time.
## The inventory screen shows a hero's two quick slots beside the hands and armour, and they work like every other slot there.
func _check_inventory_quick() -> void:
	_rest_everyone()
	var inv: Node = get_first_node_in_group("inventory")
	var cursor: Node = get_first_node_in_group("cursor")
	var hero = party.member(0)
	hero.quick[0] = null
	hero.quick[1] = null
	inv.show_screen(0)
	check("inventory: the quick slots are on the screen, two of them", inv.quick_slots.size() == 2 and inv.quick_slots[0].kind == inv.InventorySlotScript.Kind.QUICK)
	var potion: Resource = load("res://data/items/healing_potion.tres")
	var sword: Resource = load("res://data/items/short_sword.tres")
	cursor.hold(ItemStack.wrap(potion))
	inv.quick_slots[1]._click_slot()
	check("inventory: a potion on the cursor goes into the second quick slot (and the cursor is empty)", hero.quick[1] != null and hero.quick[1].def == potion and not cursor.is_holding())
	var changed := [0]
	var on_changed := func(_slot): changed[0] += 1
	party.quick_changed.connect(on_changed)
	inv.quick_slots[1]._click_slot()
	check("inventory: clicking it empty-handed lifts it back onto the cursor, and the party panel is told", hero.quick[1] == null and cursor.is_holding() and cursor.held.def == potion and changed[0] > 0)
	cursor.release()
	cursor.hold(ItemStack.wrap(sword))
	inv.quick_slots[0]._click_slot()
	check("inventory: a sword does not go in a quick slot", hero.quick[0] == null and cursor.is_holding())
	cursor.release()
	var two: RefCounted = ItemStack.wrap(potion)
	two.count = 2
	cursor.hold(two)
	inv.quick_slots[0]._click_slot()
	var held_two: RefCounted = ItemStack.wrap(potion)
	cursor.hold(held_two)
	inv.quick_slots[0]._click_slot()
	check("inventory: a stack tops up a matching quick stack", hero.quick[0] != null and hero.quick[0].count == 3 and not cursor.is_holding())
	hero.quick[0].count = 1  # Back to a single one, so the right-click below uses it.
	hero.hp = 1
	inv.quick_slots[0]._use_item()
	check("inventory: right-click uses the potion from a quick slot (heals, empties it)", hero.hp > 1 and hero.quick[0] == null)
	party.quick_changed.disconnect(on_changed)
	hero.hp = 0
	cursor.hold(ItemStack.wrap(potion))
	var why: String = inv.quick_slots[0].refusal(cursor.held)
	check("inventory: a dead hero's quick slot refuses a new item (%s)" % why, why != "")
	cursor.release()
	hero.hp = hero.base.max_hp
	inv.hide_screen()
	var press_i := InputEventKey.new()
	press_i.physical_keycode = KEY_I
	press_i.keycode = KEY_I
	press_i.pressed = true
	inv._unhandled_input(press_i)
	check("inventory: pressing I opens it", inv.visible)
	inv._unhandled_input(press_i)
	check("inventory: pressing I again closes it", not inv.visible)
	_rest_everyone()


## Levels are data (docs/code_review.md S6, Foundations Step 12): floor 1 lives in levels/floor_1.gd, use_level_data takes any
## dictionary, use_level is the thin wrapper. Pure DungeonMap checks, run before the scene is built; ends on floor 1.
func _check_level_data() -> void:
	DungeonMap.use_level("")
	check("floor 1 comes from levels/floor_1.gd with all its data (25 rows, 25 sconces, 24 monsters, start (5,9), the menu camera (6,13))",
			DungeonMap.MAP.size() == 25 and DungeonMap.TORCHES.size() == 25 and DungeonMap.MONSTERS.size() == 24 and DungeonMap.START_TILE == Vector2i(5, 9)
			and DungeonMap.MENU_VIEW_CELL == Vector2i(6, 13) and DungeonMap.level_id == DungeonMap.FLOOR_1_ID and DungeonMap.level_path == "")
	var data := {"MAP": [[1, 1, 1], [1, 0, 1], [1, 1, 1]], "START_TILE": Vector2i(1, 1), "START_FACING": 2,
			"MONSTERS": [{"cell": Vector2i(1, 1), "def": "res://data/monsters/slime.tres"}]}
	var copy: Dictionary = data.duplicate(true)
	DungeonMap.use_level_data(data, "seed:42")
	check("use_level_data puts a level given as a dictionary in place (map, start, facing, monsters)",
			DungeonMap.MAP.size() == 3 and DungeonMap.START_TILE == Vector2i(1, 1) and DungeonMap.START_FACING == 2 and DungeonMap.MONSTERS.size() == 1)
	check("fields the data leaves out are empty, and the menu camera falls back to the start tile",
			DungeonMap.TORCHES.is_empty() and DungeonMap.ITEMS.is_empty() and DungeonMap.PUZZLES.is_empty() and DungeonMap.CORRUPTION.is_empty()
			and DungeonMap.MENU_VIEW_CELL == Vector2i(1, 1))
	check("its id is kept (and a level that is not floor 1 refuses a save through level_path)", DungeonMap.level_id == "seed:42" and DungeonMap.level_path == "seed:42")
	DungeonMap.MAP[1][1] = 7
	check("the caller's dictionary is copied, never changed by the run", data == copy)
	check("use_level_id builds floor 1 and a level script, and says no to an id it cannot build",
			DungeonMap.use_level_id("") and DungeonMap.level_id == DungeonMap.FLOOR_1_ID and DungeonMap.use_level_id(DungeonMap.FLOOR_1_ID)
			and not DungeonMap.use_level_id("seed:42") and not DungeonMap.use_level_id("res://levels/nothing_here.gd"))
	if DungeonMap.test_room_available():
		var consts: Dictionary = load(DungeonMap.TEST_ROOM_PATH).get_script_constant_map()
		DungeonMap.use_level(DungeonMap.TEST_ROOM_PATH)
		check("use_level(path) is the wrapper: the test room's own data, its path as the id", DungeonMap.MAP == consts.MAP and DungeonMap.level_id == DungeonMap.TEST_ROOM_PATH
				and DungeonMap.level_path == DungeonMap.TEST_ROOM_PATH)
		check("a level file with no menu camera gets its start tile for it", DungeonMap.MENU_VIEW_CELL == DungeonMap.START_TILE)
	DungeonMap.use_level("")
	check("and floor 1 comes back whole after any of it", DungeonMap.MAP.size() == 25 and DungeonMap.MAP[4][16] == 7 and DungeonMap.MONSTERS.size() == 24
			and DungeonMap.MENU_VIEW_CELL == Vector2i(6, 13))


## RunState carries the party to the next level (run_state.gd): their HP, gear and food, the cursor's item and the banter flags.
func _check_run_state() -> void:
	_rest_everyone()
	var RunState := preload("res://scripts/run_state.gd")
	var cursor: Node = get_first_node_in_group("cursor")
	var hero = party.member(1)
	var bread: Resource = load("res://data/items/stale_bread.tres")
	hero.hp = 7
	hero.mana = 2.0
	hero.backpack[5] = ItemStack.wrap(bread)
	hero.backpack[5].count = 4
	cursor.hold(ItemStack.wrap(load("res://data/items/dried_meat.tres")))
	DungeonMap.set_flag("banter.once.carried", true)
	DungeonMap.set_flag("puzzle.some.step", 2)
	check("RunState.carry takes the party", RunState.carry(self) and RunState.has())
	# The next level's party starts fresh...
	hero.hp = hero.base.max_hp
	hero.mana = float(hero.base.max_mana)
	hero.backpack[5] = null
	cursor.release()
	DungeonMap.flags.clear()
	# ...and apply puts the carried party on it.
	check("RunState.apply brings it back with no problem", RunState.apply(self) == "" and not RunState.has())
	check("the party's HP, mana and backpack stack are as they were",
			hero.hp == 7 and is_equal_approx(hero.mana, 2.0) and hero.backpack[5] != null and hero.backpack[5].def == bread and hero.backpack[5].count == 4)
	check("the item on the cursor comes along", cursor.is_holding() and cursor.held.def.resource_path == "res://data/items/dried_meat.tres")
	check("banter flags come along, a level's own flags do not", DungeonMap.has_flag("banter.once.carried") and not DungeonMap.has_flag("puzzle.some.step"))
	check("with nothing waiting apply does nothing", RunState.apply(self) == "")
	RunState.pending = {"party": {"heroes": "not a list"}, "cursor": {"held": null}, "flags": {}}
	check("a damaged carry is refused with a message and changes nothing", RunState.apply(self) != "" and hero.hp == 7 and not RunState.has())
	cursor.release()
	DungeonMap.flags.clear()
	hero.backpack[5] = null
	_rest_everyone()


## The mana potion (data/items/mana_potion.tres, ItemDef.mana_amount 5): a caster gets mana back, nobody else wastes one.
func _check_mana_potion() -> void:
	_rest_everyone()
	var potion: Resource = load("res://data/items/mana_potion.tres")
	check("mana potion: restores 5 mana, stacks to 9, is a consumable a quick slot takes", potion.mana_amount == 5 and potion.max_stack == 9 and potion.heal_amount == 0 and party.quick_accepts(potion))
	var mage = party.member(3)
	var fighter = party.member(0)
	mage.mana = 2.0
	var result: Dictionary = party.use_item(3, potion)
	check("mana potion: a mage at 2 mana drinks it and has 7 (%s)" % result.message, result.used and is_equal_approx(mage.mana, 7.0) and "+5 mana" in result.message)
	mage.mana = 10.0
	result = party.use_item(3, potion)
	check("mana potion: near the top it only gives what fits (+%d), never above the maximum" % (mage.base.max_mana - 10), result.used and is_equal_approx(mage.mana, float(mage.base.max_mana)) and ("+%d mana" % (mage.base.max_mana - 10)) in result.message)
	result = party.use_item(3, potion)
	check("mana potion: a full pool keeps the potion (%s)" % result.message, not result.used and is_equal_approx(mage.mana, float(mage.base.max_mana)))
	result = party.use_item(0, potion)
	check("mana potion: a hero with no mana keeps it too (%s)" % result.message, not result.used and fighter.base.max_mana <= 0)
	mage.mana = 0.0
	mage.hp = 0
	result = party.use_item(3, potion)
	check("mana potion: nothing for the dead", not result.used and is_equal_approx(mage.mana, 0.0))
	_rest_everyone()


## Food on the cursor, clicked onto a portrait, goes into that hero's backpack; Shift+click feeds them.
func _check_food_to_portrait() -> void:
	_rest_everyone()
	var hud: Node = get_first_node_in_group("party_hud")
	var cursor: Node = get_first_node_in_group("cursor")
	var hero = party.member(1)
	hero.backpack = hero.backpack.map(func(_x): return null)
	hero.hp = maxi(1, hero.base.max_hp - 5)
	var hp0: int = hero.hp
	var bread: Resource = load("res://data/items/stale_bread.tres")
	cursor.hold(ItemStack.wrap(bread))
	hud._on_portrait(1)
	var in_pack := false
	for st in hero.backpack:
		if st != null and st.def == bread:
			in_pack = true
	check("food: a plain click on a portrait puts it in that hero's backpack (not eaten)", in_pack and not cursor.is_holding() and hero.food_left == 0.0 and hero.hp == hp0)
	cursor.hold(ItemStack.wrap(bread))
	hud.force_feed = true
	hud._on_portrait(1)
	hud.force_feed = false
	check("food: Shift+click feeds them instead", hero.food_left > 0.0 and not cursor.is_holding())
	hero.backpack = hero.backpack.map(func(_x): return null)
	_rest_everyone()


## The zombie's death gas (gas_field.gd): a 1 in 5 chance of a cloud within a tile of the body, which stings a party standing in it.
func _check_death_gas() -> void:
	dungeon.clear_monsters()
	_rest_everyone()
	var zdef: Resource = load("res://data/monsters/zombie.tres")
	check("gas: the zombie lets gas off one time in five, a tile round", is_equal_approx(zdef.death_gas_chance, 0.2) and zdef.death_gas_radius == 1)
	check("gas: the cloud sheet exists", load("res://art/spells/gas/cloud_sheet.png") != null)
	var cloud: Image = load("res://art/spells/gas/cloud_sheet.png").get_image()
	var green := 0
	for y in cloud.get_height():
		for x in cloud.get_width():
			var px: Color = cloud.get_pixel(x, y)
			if px.a > 0.0 and px.g > px.r + 0.03 and px.g >= px.b:
				green += 1
	check("gas: no green anywhere in the cloud (green is the curse's): %d green pixels" % green, green == 0)
	var gt: Color = LightConfig.get_config().gas_tint
	check("gas: its tint is in the config and never leans green", gt.g <= gt.r + 0.001 and gt.g <= 1.0)
	var gas: Node = dungeon.gas
	var spot: Vector2i = AHEAD_1
	var covered: int = gas.release(spot, 1)
	check("gas: a release covers the open tiles within a tile of the body (%d)" % covered, covered >= 3 and covered <= 9 and gas.has_gas(spot))
	var walls_clear := true
	for c in gas.clouds.keys():
		if DungeonMap.is_wall(c) or maxi(absi(c.x - spot.x), absi(c.y - spot.y)) > 1:
			walls_clear = false
	check("gas: never in a wall or further out", walls_clear)
	var before: int = party.members[0].hp
	var was: Vector2i = DungeonMap.player_cell
	DungeonMap.player_cell = spot
	gas._process(1.05)
	check("gas: a party standing in it loses a hit point each (%d to %d)" % [before, party.members[0].hp], party.members[0].hp == before - 1 and gas.stung == 1)
	DungeonMap.player_cell = Vector2i(-5, -5)
	var hp_now: int = party.members[0].hp
	gas._process(1.05)
	check("gas: a party standing out of it loses nothing", party.members[0].hp == hp_now)
	gas._process(LightConfig.get_config().gas_seconds + 1.0)
	check("gas: it thins away, flipbooks and all", gas.clouds.is_empty())
	DungeonMap.player_cell = was
	# The roll: always at a chance of 1, never at 0.
	var def_chance: float = zdef.death_gas_chance
	var released_before: int = gas.released
	zdef.death_gas_chance = 1.0
	var z: Node = _monster("zombie", spot)
	z._die()
	check("gas: a zombie dying with a sure roll lets gas off", gas.released == released_before + 1 and gas.has_gas(spot))
	gas.clouds.clear()
	zdef.death_gas_chance = 0.0
	var z2: Node = _monster("zombie", spot)
	z2._die()
	check("gas: and with no chance, none", gas.released == released_before + 1)
	zdef.death_gas_chance = def_chance
	dungeon.clear_monsters()
	_rest_everyone()

## Roadmap 7l.6: the light placed on floor 1 and the dark's to-hit penalty (weapons only).
func _check_floor_light() -> void:
	var dice_state: int = CombatRules.rng().state  # The dice are put back at the end, so the checks after this one roll what they always did.
	_rest_everyone()
	dungeon.clear_monsters()
	var lit_n := 0
	var unlit_n := 0
	var empty_n := 0
	for e in DungeonMap.TORCHES:
		if e is Vector4i:
			match e.w:
				DungeonMap.SCONCE_LIT: lit_n += 1
				DungeonMap.SCONCE_UNLIT: unlit_n += 1
				DungeonMap.SCONCE_EMPTY: empty_n += 1
	check("floor 1 light: 8 lit sconces, 7 unlit with a torch, 10 empty brackets (%d/%d/%d)" % [lit_n, unlit_n, empty_n], lit_n == 8 and unlit_n == 7 and empty_n == 10)
	var torch_cells := [Vector2i(15, 15), Vector2i(20, 7)]
	var loose_ok := true
	for c in torch_cells:
		var t = dungeon.item_at(c)
		loose_ok = loose_ok and t != null and t.def.resource_path.ends_with("torch.tres")
	var candle_at = dungeon.item_at(Vector2i(16, 8))
	check("floor 1 light: loose torches at (15,15) and in room 2, a candle in room 3", loose_ok and candle_at != null and candle_at.def.resource_path.ends_with("candle.tres"))
	check("floor 1 light: nothing above tier 1 stands in the cave's zone", DungeonMap.zone_tier_violations().is_empty())
	check("floor 1 light: the long corridor's wall torch (9,13) stays lit (a wall stops the haze)", DungeonMap.curse_zone_near(Vector2i(9, 13), 2) == "" and DungeonMap.curse_zone_at(Vector2i(8, 17)) == "cave")
	# The cave's rats: all three dead lifts the zone for good.
	DungeonMap.puzzles_done.erase("cave_cleansed")
	for c in [Vector2i(8, 17), Vector2i(7, 18), Vector2i(8, 18)]:
		_monster("plague_rat", c, 5)
	var Puzzles := preload("res://scripts/puzzles.gd")
	Puzzles.check(dungeon, "")
	check("floor 1 light: three live rats keep the zone", DungeonMap.curse_zone_at(Vector2i(8, 17)) == "cave" and not DungeonMap.puzzles_done.has("cave_cleansed"))
	var live := get_nodes_in_group("monsters").filter(func(m): return m.def.resource_path.ends_with("plague_rat.tres"))
	for i in live.size():
		if i < live.size() - 1:
			live[i].take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	await create_timer(0.1).timeout
	check("floor 1 light: two dead rats of three: still in force", DungeonMap.curse_zone_at(Vector2i(8, 17)) == "cave")
	live[live.size() - 1].take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	await create_timer(0.1).timeout
	check("floor 1 light: the third rat dead lifts the zone for good", DungeonMap.curse_zone_at(Vector2i(8, 17)) == "" and DungeonMap.puzzles_done.has("cave_cleansed"))
	# Put it back for the checks after this one.
	DungeonMap.flags.erase("curse_zone.cave.cleared")
	DungeonMap.puzzles_done["cave_cleansed"] = true
	dungeon.clear_monsters()

	# The dark: -10 to hit with a weapon, never for a spell, never for a monster.
	var cleric = party.members.filter(func(m): return m.class_id() == "cleric")[0]
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var torch: Resource = load("res://data/items/torch.tres")
	var keep: Array = cleric.hands.duplicate()
	player.restore(Vector2i(6, 13), 3)  # Between two wall torches' reach? (6,12) and (6,11) are lit sconces, so this tile is lit by them.
	await create_timer(0.2).timeout
	check("dark: a tile in a lit corridor is lit (no penalty)", party.tile_is_lit() and party.dark_penalty() == 0)
	player.restore(Vector2i(18, 17), 3)  # The south end of the east corridor, sconces unlit and the party's own torch put away.
	cleric.hands = [null, null]
	await create_timer(0.3).timeout
	var waited_dark := 0.0
	while party.tile_is_lit() and waited_dark < 6.0:  # (A spell's last glow from an earlier check may still be fading.)
		await create_timer(0.25).timeout
		waited_dark += 0.25
	check("dark: no light on the tile, the penalty is 10 (%d)" % party.dark_penalty(), not party.tile_is_lit() and party.dark_penalty() == 10)
	var target: Node = _monster("skeleton", Vector2i(17, 15), 20)
	var plain_chance: int = CombatRules.hit_chance(fighter.def.attack, target.def.defence)
	CombatRules.seed_rng(777)
	var hits := 0
	var runs := 400
	for i in runs:
		if CombatRules.resolve_attack(party.stats(fighter, -1), target.def, 0, CombatRules.CRIT_MULT, -party.dark_penalty()).hit:
			hits += 1
	var dark_chance: int = plain_chance - 10
	check("dark: a weapon blow's hit chance drops from %d%% to %d%% (%d of %d hit)" % [plain_chance, dark_chance, hits, runs], absf(hits / float(runs) * 100.0 - dark_chance) < 8.0)
	var mon_stats = target.def
	check("dark: a monster's blow does not read the penalty (CombatRules.hit_chance on its own stats)", CombatRules.hit_chance(mon_stats.attack, party.stats(fighter).defence) == CombatRules.hit_chance(mon_stats.attack, fighter.def.defence + (fighter.armour.def.defence_bonus if fighter.armour != null else 0)))
	dungeon.clear_monsters()
	# Light on the tile: the party's own torch, and then the penalty is gone.
	var held = ItemStack.of(torch, 1)
	cleric.hands = [held, null]
	await create_timer(0.3).timeout
	check("dark: with a torch in a hand the tile is lit again", party.tile_is_lit() and party.dark_penalty() == 0)
	cleric.hands = keep
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	events["puzzle_solved"].clear()  # (The cave's puzzle was solved on purpose above.)
	CombatRules.rng().state = dice_state

## Roadmap 7h.6: floor 1's two camp spots, and two bedrolls and a Hearth Coal: three rests.
## The six fallen adventurers of floor 1 (7j.2).
func _check_floor_remains() -> void:
	var level: Script = load("res://levels/floor_1.gd")
	const STEP := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]
	var kinds: Array = level.REMAINS.map(func(r): return r.get("kind", "chance"))
	check("floor remains: six, one of each kind and one left to chance", kinds == ["items", "nothing", "note", "chance", "bite", "sits_up"])
	for r in level.REMAINS:
		var wall: Vector2i = r.cell + STEP[r.side]
		check("floor remains: %s sits on plain floor against plain wall, no monster or trigger on it" % r.cell, level.MAP[r.cell.y][r.cell.x] == 0 and level.MAP[wall.y][wall.x] == 1
				and not level.MONSTERS.any(func(m): return m.cell == r.cell) and not level.AMBUSHES.any(func(a): return r.cell in a.triggers) and not level.BRAZIERS.any(func(b): return b.cell == r.cell))
	for r in level.REMAINS:
		if r.get("kind", "") != "sits_up":
			continue
		for a in level.AMBUSHES:
			check("floor remains: the one that sits up is far from %s" % a.id, a.triggers.all(func(t): return maxi(absi(t.x - r.cell.x), absi(t.y - r.cell.y)) > 4))
	check("floor remains: no bear trap lies loose in the east corridor now", level.ITEMS.filter(func(i): return i.def.ends_with("/bear_trap.tres")).size() == 1)
	dungeon.clear_monsters()
	dungeon.remains.load_state([])
	party.fight.in_fight = false
	for r in level.REMAINS:  # Each can be reached and searched from a tile beside it.
		var from := -1
		for side in 4:
			var c: Vector2i = r.cell + STEP[side]
			if side != r.side and not DungeonMap.is_blocked(c):
				from = side
		player.restore(r.cell + STEP[from], posmod(from + 2, 4))
		for m in party.members:
			m.hp = party.stats(m).max_hp
		player._interact()
		var pile: Array = dungeon.pile_at(r.cell).map(func(s): return s.def.resource_path.get_file())
		var laid: bool = r.get("items", []).all(func(i): return i.def.get_file() in pile) and (r.get("kind", "") != "bite" or "bear_trap.tres" in pile)
		check("floor remains: %s is searched and gives what it holds (%s)" % [r.cell, DungeonMap.remains_searched.get(r.cell, "?")], DungeonMap.remains_searched.has(r.cell) and laid)
		if r.get("kind", "") == "note":
			await process_frame
			var notes := get_nodes_in_group("note_panel")
			check("floor remains: Bellius's note opens, four lines, on the screen", notes.size() == 1 and notes[0].label.get_line_count() == 4 and Rect2(0, 0, 640, 360).encloses(notes[0].get_global_rect()))
		dungeon.clear_monsters()
		party.fight.in_fight = false
		await process_frame
	dungeon.remains.load_state([])
	for m in party.members:
		m.hp = party.stats(m).max_hp


func _check_floor_camps() -> void:
	const BrokenRest := preload("res://scripts/broken_rest.gd")
	var level: Script = load("res://levels/floor_1.gd")
	var spots: Array = level.STRUCTURES.filter(func(s): return s.kind == "camp_spot").map(func(s): return s.cell)
	check("floor camps: two spots, room 3 and room 6, their ash laid", spots == [Vector2i(14, 11), Vector2i(17, 19)] and get_nodes_in_group("camp_spot_marks").size() == 2)
	check("floor camps: two bedrolls (one on a body) and one Hearth Coal", level.ITEMS.filter(func(i): return i.def.ends_with("/bedroll.tres")).size() == 1 and level.REMAINS.filter(func(r): return str(r.get("items", "")).contains("/bedroll.tres")).size() == 1
			and level.ITEMS.filter(func(i): return i.def.ends_with("/hearth_coal.tres")).size() == 1)
	for spot in spots:
		# Nothing lies on the ash, and every way out of the room is a door or a gate.
		check("floor camps: %s is bare floor" % spot, level.MAP[spot.y][spot.x] == 0 and not level.ITEMS.any(func(i): return i.cell == spot)
				and not level.MONSTERS.any(func(m): return m.cell == spot))
		var room := {spot: true}
		var todo := [spot]
		while not todo.is_empty():
			var c: Vector2i = todo.pop_back()
			for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]:
				if level.MAP[c.y + d.y][c.x + d.x] == 0 and not room.has(c + d):
					room[c + d] = true
					todo.append(c + d)
		check("floor camps: %s is a room with doors on every way in (%d tiles)" % [spot, room.size()], room.size() <= 25)
		dungeon.clear_monsters()
		player.restore(spot, EAST)
		party.fight.in_fight = false
		await process_frame
		check("floor camps: %s takes a camp once the floor round it is dead (%s)" % [spot, party.camp_refusal()], party.camp_refusal() == "")
		check("floor camps: ...rarely broken, but it can be", is_equal_approx(BrokenRest.chance(spot), 0.03) and not BrokenRest.tiles(spot, EAST).is_empty())
		var MapSymbols := load("res://scripts/map_symbols.gd")
		check("floor camps: ...and on the map once seen", MapSymbols.seen_camp_spots().has(spot))
		DungeonMap.explored.erase(spot)
		check("floor camps: ...not before", not MapSymbols.seen_camp_spots().has(spot))
		_monster("skeleton", BrokenRest.tiles(spot, EAST)[0], 20)
		check("floor camps: ...and refused while something lives there", party.camp_refusal() == "Something is too close to rest.")
	dungeon.clear_monsters()
	party.fight.in_fight = false


## Roadmap 7h.2: making camp. A bedroll, the refusals, the rest (even climb, Stop, an interruption, a step), what a camp clears, paused burn
## timers, the bedrolls and the events.
func _check_camp() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	player.restore(Vector2i(6, 13), 3)
	await create_timer(0.2).timeout
	var camp: Node = get_first_node_in_group("camp")
	var wood: Resource = load("res://data/items/bedroll.tres")
	var cleric = party.members.filter(func(m): return m.class_id() == "cleric")[0]
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var mage = party.members.filter(func(m): return m.class_id() == "mage")[0]
	var thief = party.members.filter(func(m): return m.class_id() == "thief")[0]
	check("camp: a bedroll is a consumable that stacks to 3 and makes camp, and the camp node is in the game", wood.type == ItemDef.Type.CONSUMABLE and wood.max_stack == 3 and wood.makes_camp and camp != null)
	if camp == null:
		return
	var ended_before: int = events.camp_ended.size()
	var made_before: int = events.camp_made.size()

	# The refusals. Nothing is spent and nothing starts.
	check("camp: a quiet tile is fine", party.camp_refusal() == "")
	_monster("skeleton", Vector2i(9, 13), 20)
	check("camp: a living monster within 4 tiles refuses it (%s)" % party.camp_refusal(), party.camp_refusal() == "Something is too close to rest.")
	var refused: Dictionary = party.use_item(fighter.slot, wood)
	check("camp: using the bedroll then spends nothing and starts nothing", not refused.used and not party.camping and not camp.active and events.camp_made.size() == made_before and refused.message == "Something is too close to rest.")
	dungeon.clear_monsters()
	_monster("skeleton", Vector2i(12, 13), 20)  # Six tiles down the corridor, in plain sight.
	check("camp: a monster in sight, beyond 4 tiles, refuses it (%s)" % party.camp_refusal(), party.camp_refusal() == "Something is watching.")
	dungeon.clear_monsters()
	_monster("skeleton", Vector2i(14, 9), 20)  # In room 3: eight tiles away and walled off.
	check("camp: a monster beyond 4 tiles and out of sight does not (%s)" % party.camp_refusal(), party.camp_refusal() == "")
	dungeon.clear_monsters()
	party.fight.blow()
	check("camp: not in a fight (%s)" % party.camp_refusal(), party.camp_refusal() == "Not in the middle of a fight.")
	party.fight.in_fight = false
	var real_ambushes: Array = DungeonMap.AMBUSHES
	DungeonMap.AMBUSHES = [{"id": "smoke_camp", "triggers": [Vector2i(14, 13), Vector2i(8, 13)], "monsters": []}]
	check("camp: an ambush trigger within 2 tiles refuses it (%s)" % party.camp_refusal(), party.camp_refusal() == "Something waits close by.")
	DungeonMap.set_flag("ambush.smoke_camp", "done")
	check("camp: ...but not once that ambush is done", party.camp_refusal() == "")
	DungeonMap.flags.erase("ambush.smoke_camp")
	DungeonMap.AMBUSHES[0]["armed_by"] = {"cell": Vector2i(6, 6), "item": "res://data/items/key.tres"}
	check("camp: ...nor while it still sleeps", party.camp_refusal() == "")
	DungeonMap.AMBUSHES = [{"id": "smoke_camp", "triggers": [Vector2i(11, 13)], "monsters": []}]
	check("camp: one 5 tiles away does not", party.camp_refusal() == "")
	DungeonMap.AMBUSHES = real_ambushes

	# Make camp from a hand, with the party hurt, sick, drained and shaken.
	for m in party.members:
		m.hp = maxi(1, m.base.max_hp / 2)
		m.mana = 0.0
		m.sick_left = 8.0
		m.sick_rate = 0.5
		m.food_left = 10.0
		m.food_rate = 0.4
		m.spell_wait[load("res://data/spells/hold_monster.tres")] = 9.0
	cleric.shaken_left = 20.0
	var torch_stack: RefCounted = cleric.hands[0]
	var burn_before: float = torch_stack.seconds_left() if torch_stack != null and torch_stack.def.is_light() else -1.0
	fighter.hands = [ItemStack.of(wood, 2), null]
	fighter.cooldown_left = 0.0
	var meal_hp: int = fighter.hp
	party.act(fighter.slot, 0)
	check("camp: a bedroll in a hand makes camp: one is spent, the camp is on, the party is camping, camp_made once", fighter.hands[0] != null and fighter.hands[0].count == 1 and camp.active and party.camping
			and events.camp_made.size() == made_before + 1)
	check("camp: it cleared the Cleric's shaken, everyone's sickness and recasts, and gave the rest of a running meal at once",
			cleric.shaken_left == 0.0 and party.members.all(func(m): return m.sick_left == 0.0 and m.food_left == 0.0 and m.spell_wait.is_empty()) and fighter.hp >= meal_hp + 3)
	var hp_start := {}
	var mana_start := {}
	for m in party.members:
		hp_start[m] = m.hp  # (the meal's healing is part of where the rest starts)
		mana_start[m] = m.mana
	check("camp: the camp screen shows with a bedroll for each hero", camp.root != null and camp.root.visible and camp.beds.size() == 4 and camp.beds.all(func(b): return b.root.visible))
	party._process(0.1)
	check("camp: while camping the slow mana regeneration waits", cleric.mana == mana_start[cleric])
	camp._process(15.0)
	var half_ok := true
	for m in party.members:
		var want: int = hp_start[m] + int(round((m.base.max_hp - hp_start[m]) * 0.5))
		half_ok = half_ok and m.hp == want
	check("camp: after 15 s HP is half way from where it began to full, for everyone (%d/%d for the fighter)" % [fighter.hp, fighter.base.max_hp], half_ok)
	check("camp: and the casters' mana is half way too (%.1f of %d)" % [cleric.mana, cleric.base.max_mana], is_equal_approx(cleric.mana, cleric.base.max_mana * 0.5) and is_equal_approx(mage.mana, mage.base.max_mana * 0.5) and fighter.mana == 0.0)
	party._process(5.0)
	check("camp: burn timers did not run (a held torch has the same time left)", burn_before < 0.0 or is_equal_approx(torch_stack.seconds_left(), burn_before))
	camp._process(15.1)
	check("camp: after 30 s everyone is at full HP and mana, the rest has ended by itself, and camp_ended(false) went out once",
			party.members.all(func(m): return m.hp == m.base.max_hp and is_equal_approx(m.mana, float(m.base.max_mana))) and not camp.active and not party.camping
			and events.camp_ended.size() == ended_before + 1 and events.camp_ended[-1][0] == false and not camp.root.visible)

	# Stop early: what was gained is kept.
	for m in party.members:
		m.hp = maxi(1, m.base.max_hp / 2)
		m.mana = 0.0
		hp_start[m] = m.hp
	check("camp: it starts again with the stack's last bedroll", party.use_item(fighter.slot, wood).used and camp.active)
	camp._process(10.0)
	var third := true
	for m in party.members:
		third = third and absf(m.hp - (hp_start[m] + (m.base.max_hp - hp_start[m]) / 3.0)) <= 1.0
	check("camp: after 10 s, a third of the way", third)
	var kept: int = fighter.hp
	camp.stop()
	check("camp: Stop ends it and keeps what was gained, and camp_ended(false) went out", fighter.hp == kept and fighter.hp > hp_start[fighter] and not camp.active and not party.camping and events.camp_ended.size() == ended_before + 2)

	# A step or turn ends a rest, and goes no further.
	check("camp: a third camp (no bedroll)", camp.begin() and camp.active)
	var cell_before: Vector2i = player.cell
	player.command("forward")
	check("camp: a step key ends it and the party does not move; a held key stays spent a moment", not camp.active and player.cell == cell_before and camp.consumes_move())
	await create_timer(0.5).timeout
	check("camp: after that moment the party walks again", not camp.consumes_move())

	# A fight breaks it: what was gained is kept, and the event says interrupted.
	for m in party.members:
		m.hp = maxi(1, m.base.max_hp / 2)
	camp.begin()
	camp._process(10.0)
	var gained: int = fighter.hp
	party.fight.blow()
	camp._process(0.1)
	check("camp: a fight ends it as interrupted, keeping what was gained", not camp.active and not party.camping and fighter.hp >= gained and events.camp_ended[-1][0] == true)
	party.fight.in_fight = false

	# The dead are not raised; a bedroll opens its hero's pack and sheet.
	thief.hp = 0
	camp.begin()
	camp._process(30.5)
	check("camp: a fallen hero stays fallen (a camp does not raise the dead) and the others are whole", thief.hp == 0 and fighter.hp == fighter.base.max_hp)
	camp.begin()
	camp._refresh_beds()
	var shown_note: String = camp.beds[thief.slot].note.text
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	camp._bed_input(click, 1)
	var inventory: Node = get_first_node_in_group("inventory")
	check("camp: the bedroll marks a fallen hero, and clicking a bedroll opens that hero's pack and sheet", shown_note == "FALLEN" and inventory != null and inventory.visible and inventory.focused_slot == 1)
	inventory._process(0.0)
	inventory.details.size = inventory.details.get_combined_minimum_size()
	inventory._process(0.0)
	check("sheet: the details panel shows beside it with the to-hit, melee, speed and condition rows, on screen", inventory.details.visible and Rect2(0, 0, 640, 360).encloses(inventory.details.get_global_rect()) and inventory.details.rows.hit.value.text.ends_with("%") and inventory.details.condition_label.text != "")
	inventory.visible = false
	paused = false
	camp.stop()
	thief.hp = thief.base.max_hp
	_rest_everyone()
	player.restore(SPOT, EAST)
	await create_timer(0.1).timeout
	for name in ["camp_made", "camp_ended", "hero_hurt", "hero_revived", "hero_died"]:
		events[name].clear()

## Roadmap 7h.4: broken rests. The chances by place, the three rolls with seeded dice, the spit, what comes and where, no XP or loot, never
## twice running, saving, and the groggy line.
func _check_broken_rests() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	party.fight._aware.clear()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var camp: Node = get_first_node_in_group("camp")
	var banter: Node = get_first_node_in_group("banter")
	DungeonMap.flags.erase(BrokenRest.BROKEN_FLAG)
	DungeonMap.flags.erase(BrokenRest.WOKEN_FLAG)

	# The chances. A shut closet has no way off it, the corridor at least two.
	var structures: Array = DungeonMap.STRUCTURES
	var open_tile := Vector2i(8, 13)
	check("broken rest: 12% in the open, 6% in a dead end, half with a minion on watch", BrokenRest.ways_off(open_tile) >= 2 and is_equal_approx(BrokenRest.chance(open_tile), 0.12)
			and is_equal_approx(BrokenRest.chance(CLOSETS[0]), 0.06) and is_equal_approx(BrokenRest.chance(open_tile, true), 0.06))
	DungeonMap.STRUCTURES = [{"cell": open_tile, "kind": "camp_spot"}, {"cell": Vector2i(10, 13), "kind": "campfire"}]
	check("broken rest: 3% at a camp spot and beside a campfire", is_equal_approx(BrokenRest.chance(open_tile), 0.03) and is_equal_approx(BrokenRest.chance(Vector2i(11, 13)), 0.03))
	DungeonMap.STRUCTURES = structures
	var level_was: String = DungeonMap.level_id
	DungeonMap.level_id = "res://levels/camp_zone.gd"
	var in_zone: float = BrokenRest.chance(open_tile)
	DungeonMap.level_id = level_was
	DungeonMap.tuning = Resource.new()
	var in_gauntlet: float = BrokenRest.chance(open_tile)
	DungeonMap.tuning = null
	check("broken rest: never in the Hearth Coal's room or the Gauntlet", in_zone == 0.0 and in_gauntlet == 0.0)

	# Where they can stand.
	player.restore(open_tile, EAST)
	var spots: Array = BrokenRest.tiles(open_tile, EAST)
	check("broken rest: they come two steps away, in front first (%s)" % [spots], not spots.is_empty() and spots[0] == open_tile + Vector2i(2, 0)
			and spots.all(func(c): return absi(c.x - open_tile.x) + absi(c.y - open_tile.y) == 2 and DungeonMap.has_line_of_sight(c, open_tile)))
	check("broken rest: a shut closet has no tile for them", BrokenRest.tiles(CLOSETS[0], EAST).is_empty())

	# Seeded dice: a seed whose three rolls are all high, and one whose first is low.
	Camp.undisturbed = false
	var quiet_seed := -1
	var loud_seed := -1
	var second_seed := -1
	for s in range(1, 4000):
		CombatRules.seed_rng(s)
		var rolls := [CombatRules.rng().randf(), CombatRules.rng().randf(), CombatRules.rng().randf()]
		if quiet_seed < 0 and rolls.min() >= 0.12:
			quiet_seed = s
		if loud_seed < 0 and rolls[0] < 0.12:
			loud_seed = s
		if second_seed < 0 and rolls[0] >= 0.12 and rolls[1] < 0.12:
			second_seed = s
	CombatRules.seed_rng(quiet_seed)
	camp.begin()
	for i in 31:
		camp._process(1.0)
	check("broken rest: with high rolls the rest runs its course", not camp.active and events.camp_ended[-1][0] == false and not BrokenRest.any_left(self))

	for m in party.members:
		m.hp = maxi(1, m.base.max_hp / 2)
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var half: int = fighter.hp
	CombatRules.seed_rng(loud_seed)
	camp.begin()
	for i in 9:
		camp._process(1.0)
	check("broken rest: nothing comes in the first 10 s", camp.active and camp.breaking == 0.0)
	camp._process(1.5)
	check("broken rest: at 10 s the fire spits first, with the rest's clock at the roll", camp.active and camp.breaking > 0.0 and is_equal_approx(camp.elapsed, 10.0) and not BrokenRest.any_left(self))
	var third: int = half + int(round((fighter.base.max_hp - half) / 3.0))
	var xp_before: int = party.xp
	var said_before: int = banter.said.size()
	camp.stop()  # Stopping now does not dodge it.
	var came: Array = get_nodes_in_group("monsters").filter(func(m): return m.intruder)
	check("broken rest: then the rest is broken and a fight is on, a third healed", not camp.active and not party.camping and events.camp_ended[-1][0] == true and party.fight.in_fight and fighter.hp == third)
	check("broken rest: one or two of the four kinds stand two steps away", came.size() in [1, 2] and came.all(func(m): return m.def.resource_path in BrokenRest.KINDS and m.def.tier == 1 and m.hp == m.max_hp() and absi(m.cell.x - open_tile.x) + absi(m.cell.y - open_tile.y) == 2))
	check("broken rest: banter is quiet until the fight is over", banter.is_quiet())
	var saved: Dictionary = came[0].save_state()
	came[0].intruder = false
	came[0].load_state(saved)
	check("broken rest: what it is survives a save", came[0].intruder and DungeonMap.flag(BrokenRest.BROKEN_FLAG, false))
	var piles_before: int = dungeon.items.size()
	var killed_before: int = events.monster_killed.size()
	for m in came:
		m.take_hit({"hit": true, "damage": 999, "by": 0})
	await process_frame
	await process_frame
	check("broken rest: they pay no XP and leave no loot", events.monster_killed.size() == killed_before + came.size() and party.xp == xp_before and dungeon.items.size() == piles_before)
	party.fight._end()
	check("broken rest: one groggy line when the fight is over, and the quiet lifts", banter.said.size() == said_before + 1 and not banter.is_quiet() and not DungeonMap.flag(BrokenRest.WOKEN_FLAG, false))

	# An ordinary monster still pays.
	var plain: Node = _monster("skeleton", open_tile + Vector2i(3, 0), 1)
	plain.take_hit({"hit": true, "damage": 99, "by": 0})
	await process_frame
	await process_frame
	check("broken rest: an ordinary kill still pays", party.xp == xp_before + 10)
	party.fight._end()
	dungeon.clear_monsters()

	# Never twice running, then it can happen again.
	CombatRules.seed_rng(loud_seed)
	camp.begin()
	camp._process(5.0)
	camp.stop()
	check("broken rest: a rest under 10 s does not use up the quiet one", DungeonMap.flag(BrokenRest.BROKEN_FLAG, false))
	CombatRules.seed_rng(loud_seed)
	camp.begin()
	for i in 31:
		camp._process(1.0)
	check("broken rest: the next whole rest is left alone", not camp.active and events.camp_ended[-1][0] == false and not DungeonMap.flag(BrokenRest.BROKEN_FLAG, false))
	CombatRules.seed_rng(second_seed)
	camp.begin()
	for i in 20:
		camp._process(1.0)
	check("broken rest: the one after that may be broken, here by the second roll", camp.breaking > 0.0 and is_equal_approx(camp.elapsed, 20.0))
	camp._process(0.7)
	check("broken rest: the spit runs out by itself and they are there", not camp.active and BrokenRest.any_left(self))

	Camp.undisturbed = true
	dungeon.clear_monsters()
	party.fight._end()
	DungeonMap.flags.erase(BrokenRest.BROKEN_FLAG)
	DungeonMap.flags.erase(BrokenRest.WOKEN_FLAG)
	_rest_everyone()
	player.restore(SPOT, EAST)
	for name in EVENTS:
		events[name].clear()
	fight_log.clear()
	CombatRules.rng().state = dice_state
	await create_timer(0.1).timeout


## Roadmap 7h.5: the chats by the fire. When they begin, what stops or holds them, what they know about, and the Fighter's hint.
func _check_campfire_chats() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	party.fight._aware.clear()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var camp: Node = get_first_node_in_group("camp")
	var banter: Node = get_first_node_in_group("banter")
	var flags_before: Dictionary = DungeonMap.flags.duplicate()
	camp.set_process(false)
	banter.set_process(false)  # Both clocks by hand.
	var step := func(seconds: float):
		for i in int(round(seconds * 2.0)):
			camp._process(0.5)
			banter._process(0.5)
	for name in DungeonMap.flags.keys():
		if str(name).begins_with("banter.") or str(name).begins_with("camp."):
			DungeonMap.flags.erase(name)
	banter.reset_timers()
	banter.said.clear()

	camp.begin()
	camp.chats = [Camp.CHAT_AT]
	step.call(3.5)
	check("campfire chat: quiet for the first 4 s", camp.active and banter.said.is_empty())
	step.call(1.0)
	check("campfire chat: then somebody speaks", banter.said.size() == 1)
	step.call(25.0)
	check("campfire chat: one exchange, two or three lines, done well before the end %s" % [banter.said], camp.active and banter.said.size() in [2, 3] and banter.pending.is_empty())
	step.call(3.0)
	check("campfire chat: the rest runs its usual 30 s", not camp.active)

	# A second one, later; never the same.
	banter.said.clear()
	camp.begin()
	camp.chats = [Camp.CHAT_AT, Camp.SECOND_AT]
	step.call(29.0)
	var openers := 0
	for name in DungeonMap.flags:
		openers += 1 if str(name).begins_with("banter.told.campfire.") else 0
	check("campfire chat: two in one rest, and no chat told twice (%d told)" % openers, openers == 3)
	camp.stop()

	# It stops with the rest, and when something comes.
	banter.said.clear()
	camp.begin()
	camp.chats = [Camp.CHAT_AT]
	step.call(4.5)
	var running: bool = not banter.pending.is_empty()
	camp.stop()
	step.call(6.0)
	check("campfire chat: getting up breaks it off", running and banter.said.size() == 1 and banter.pending.is_empty())
	DungeonMap.flags.erase("camp.broken")
	banter.said.clear()
	camp.begin()
	camp.chats = [Camp.CHAT_AT]
	step.call(4.5)
	running = not banter.pending.is_empty()
	camp._spit()
	check("campfire chat: so does the fire's spit", running and banter.pending.is_empty())
	camp.breaking = 0.0

	# Held while a level-up is read.
	camp.stop()
	banter.said.clear()
	camp.begin()
	camp.chats = [Camp.CHAT_AT]
	step.call(4.5)
	camp.screen.visible = true
	step.call(20.0)
	var held: bool = banter.said.size() == 1 and not banter.pending.is_empty()
	camp.screen.visible = false
	step.call(6.0)
	check("campfire chat: it stands still behind a level-up and then goes on", held and banter.said.size() in [2, 3])
	camp.stop()

	# What has happened since the last camp.
	var thief = party.members.filter(func(m): return m.class_id() == "thief")[0]
	var mage = party.members.filter(func(m): return m.class_id() == "mage")[0]
	var bus: Node = root.get_node("GameEvents")
	bus.hero_revived.emit(thief.hero_index, true)
	bus.legendary_found.emit(load("res://data/items/azure_brand.tres"), mage.hero_index)
	mage.hp = 0
	DungeonMap.set_flag("camp.broken", true)
	var known: Dictionary = camp._chat_context()
	check("campfire chat: it knows who was raised, who lies dead, the sword and the broken rest %s" % [known], known.revived and known.actor == "thief" and known.fallen and known.target == "mage"
			and known.sword and known.broken and not known.cooked and known.asker in ["fighter", "cleric"] and known.answerer != known.asker and known.answerer != "mage")
	camp.begin()
	step.call(5.0)
	camp.stop()
	mage.hp = mage.base.max_hp
	DungeonMap.flags.erase("camp.broken")
	known = camp._chat_context()
	check("campfire chat: after that camp it is old news", not known.revived and not known.fallen and not known.sword and not known.broken)

	# The hint. A bedroll, half the HP gone, a place to camp, a fight just over.
	Camp.undisturbed = false
	banter.events.camp_hint.chance = 1.0
	banter.reset_timers()
	banter.said.clear()
	step.call(5.0)
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var packs := []  # (Earlier checks left bedrolls about: they are put aside for this.)
	for m in party.members:
		for list in [m.hands, m.quick, m.backpack]:
			for i in list.size():
				if list[i] != null and list[i].def.makes_camp:
					packs.append([list, i, list[i]])
					list[i] = null
	fighter.backpack[23] = ItemStack.of(load("res://data/items/bedroll.tres"))
	check("camp hint: nobody asks while the party is well", not camp.wants_fire())
	for m in party.members:
		m.hp = maxi(1, int(party.stats(m).max_hp * 0.4))
	check("camp hint: badly hurt with a bedroll, somebody would", camp.wants_fire())
	fighter.backpack[23] = null
	var bedless: bool = camp.wants_fire()
	fighter.backpack[23] = ItemStack.of(load("res://data/items/bedroll.tres"))
	check("camp hint: not with nothing to camp with", not bedless)
	camp._on_fight_ended()
	step.call(4.0)
	var early: int = banter.said.size()
	step.call(3.0)
	check("camp hint: a few seconds after the fight the Fighter coughs and asks %s" % [banter.said], early == 0 and banter.said == ["%s: I'm hungry. Someone get a fire on." % fighter.name()])
	camp._on_fight_ended()
	step.call(10.0)
	check("camp hint: and not again for a good while", banter.said.size() == 1)
	banter.events.camp_hint.chance = 0.5
	Camp.undisturbed = true
	fighter.backpack[23] = null
	for kept in packs:
		kept[0][kept[1]] = kept[2]
	_rest_everyone()
	DungeonMap.flags.clear()
	DungeonMap.flags.merge(flags_before)
	banter.reset_timers()
	camp.set_process(true)
	banter.set_process(true)
	for name in EVENTS:
		events[name].clear()
	fight_log.clear()
	player.restore(SPOT, EAST)
	await create_timer(0.1).timeout


## Roadmap 7h.3: cooking at the camp fire. The cooked foods, the COOK button (every raw stack, one by one), food held on the cursor, the
## sizzle, the news, and that a camp is needed.
func _check_cooking() -> void:
	var dice_state: int = CombatRules.rng().state  # (A cook may burn the food: that rolls the dice, which are put back at the end so later checks roll what they always did.)
	_rest_everyone()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var camp: Node = get_first_node_in_group("camp")
	var raw_meat: Resource = load("res://data/items/raw_rat_meat.tres")
	var cooked_meat: Resource = load("res://data/items/cooked_rat_meat.tres")
	var mouldy: Resource = load("res://data/items/mouldy_bread.tres")
	var toast: Resource = load("res://data/items/toasted_bread.tres")
	var dried: Resource = load("res://data/items/dried_meat.tres")
	check("cooking: raw rat meat becomes cooked rat meat (12 HP over 6 s, no sickness), mouldy bread becomes toast with no sickness chance, dried meat is not cookable",
			raw_meat.cooks_into == cooked_meat and cooked_meat.food_heal == 12 and is_equal_approx(cooked_meat.food_seconds, 6.0) and cooked_meat.food_sick_chance == 0.0
			and raw_meat.food_sick_chance > 0.0 and mouldy.cooks_into == toast and toast.food_sick_chance == 0.0 and toast.food_heal > mouldy.food_heal
			and toast.food_seconds < mouldy.food_seconds and not dried.can_cook() and raw_meat.can_cook())
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var mage = party.members.filter(func(m): return m.class_id() == "mage")[0]
	var thief = party.members.filter(func(m): return m.class_id() == "thief")[0]
	check("cooking: outside a camp nothing can be cooked", camp.cook_all() == 0 and not camp.active)

	# What the party carries: raw meat in a pack, mouldy bread in a hand and in a quick slot.
	for m in party.members:
		for i in m.backpack.size():
			if m.backpack[i] != null and m.backpack[i].def.can_cook():
				m.backpack[i] = null
		for i in m.hands.size():
			if m.hands[i] != null and m.hands[i].def.can_cook():
				m.hands[i] = null
		for i in m.quick.size():
			if m.quick[i] != null and m.quick[i].def.can_cook():
				m.quick[i] = null
	fighter.backpack[3] = ItemStack.of(raw_meat, 4)
	mage.hands[1] = ItemStack.of(mouldy, 2)
	thief.quick[0] = ItemStack.of(mouldy, 3)
	var cooked_before: int = events.food_cooked.size()
	check("cooking: a camp starts, the party is ready, and the COOK button counts the raw food (9 items)", camp.begin() and camp.cookable_count() == 9)
	camp._process(0.0)
	check("cooking: the button says how many (%s)" % camp.cook_button.text, camp.cook_button.text == "COOK (9)" and not camp.cook_button.disabled)
	check("cooking: the COOK button queues every raw stack (3)", camp.cook_all() == 3)
	camp._process(0.01)
	check("cooking: one stack is cooked at once, with a sizzle on the fire", events.food_cooked.size() == cooked_before + 1 and camp.sizzles.size() == 1 and camp.cook_button.disabled)
	camp._process(0.8)
	camp._process(0.8)
	check("cooking: all three are cooked one by one, keeping their counts, and nothing raw is left",
			events.food_cooked.size() == cooked_before + 3 and camp.cookable_count() == 0
			and fighter.hands.all(func(h): return h == null or not h.def.can_cook()) and camp.cookables().is_empty())
	var cooked_in_packs := 0
	for m in party.members:
		for stack in m.backpack + m.hands + m.quick:
			if stack != null and stack.def in [cooked_meat, toast]:
				cooked_in_packs += stack.count
	check("cooking: 4 cooked rat meat, 5 slices of toast (%d in all) and the same slots" % cooked_in_packs,
			cooked_in_packs == 9 and fighter.backpack[3].def == cooked_meat and fighter.backpack[3].count == 4 and mage.hands[1].def == toast and mage.hands[1].count == 2 and thief.quick[0].def == toast and thief.quick[0].count == 3)
	check("cooking: the news names the raw food and who carried it", events.food_cooked[cooked_before][0] == raw_meat or events.food_cooked[cooked_before][0] == mouldy)
	var cooks_line := false
	for line in get_first_node_in_group("hud").lines:
		cooks_line = cooks_line or str(line.text if line is Dictionary else line).contains("cooks the") or str(line.text if line is Dictionary else line).contains("burns the")
	check("cooking: the log says it was cooked (or burnt)", cooks_line)
	check("cooking: the button now says there is nothing to cook, and the sizzle plays out", camp.cook_button.text == "NOTHING TO COOK" and camp.cook_button.disabled)
	camp._process(2.0)
	check("cooking: the sizzle ends by itself", camp.sizzles.is_empty())

	# Cooked food heals more and faster and never makes anyone sick.
	fighter.hp = 5
	var healed_ok := true
	for i in 30:
		fighter.sick_left = 0.0
		var result: Dictionary = party.eat(fighter.slot, cooked_meat)
		healed_ok = healed_ok and result.used and fighter.sick_left == 0.0 and is_equal_approx(fighter.food_left, 6.0) and is_equal_approx(fighter.food_rate, 2.0)
	check("cooking: eating cooked rat meat (30 times) heals 12 over 6 s and never makes anyone sick", healed_ok)

	# Food held on the cursor goes on the fire.
	var cursor: Node = get_first_node_in_group("cursor")
	cursor.release()
	check("cooking: an empty cursor on the fire cooks nothing", not camp.cook_held(cursor))
	cursor.hold(ItemStack.of(load("res://data/items/dagger.tres"), 1))
	check("cooking: a dagger on the fire will not cook and stays held", not camp.cook_held(cursor) and cursor.held.def.display_name == "Dagger")
	cursor.hold(ItemStack.of(raw_meat, 3))
	var before: int = events.food_cooked.size()
	check("cooking: raw meat held on the cursor is cooked on the fire, count kept, news sent once", camp.cook_held(cursor) and cursor.held.def == cooked_meat and cursor.held.count == 3
			and events.food_cooked.size() == before + 1 and events.food_cooked[-1][1] == -1 and camp.sizzles.size() == 1)
	cursor.release()

	# A camp that ends drops what was still queued.
	fighter.backpack[4] = ItemStack.of(raw_meat, 2)
	check("cooking: raw food again, queued", camp.cook_all() == 1)
	camp.end(true)
	check("cooking: ending the camp drops the queue, and nothing cooks outside a camp", camp._cook_queue.is_empty() and camp.cook_all() == 0 and fighter.backpack[4].def == raw_meat)
	fighter.backpack[3] = null
	fighter.backpack[4] = null
	mage.hands[1] = null
	thief.quick[0] = null
	party.fight.in_fight = false
	_rest_everyone()
	for name in ["camp_made", "camp_ended", "food_cooked", "hero_hurt"]:
		events[name].clear()
	CombatRules.rng().state = dice_state

## Foundations step 11 (item behaviour hooks) and roadmap 7g.1 (the legendary framework), with the Test Blade in data/debug.
func _check_legendary() -> void:
	var dice_state: int = CombatRules.rng().state  # (Swings below roll the dice: put back at the end, so later checks roll what they always did.)
	_rest_everyone()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var def: Resource = load("res://data/debug/test_legendary.tres")
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var cleric = party.members.filter(func(m): return m.class_id() == "cleric")[0]
	var mage = party.members.filter(func(m): return m.class_id() == "mage")[0]
	var war_hammer: Resource = load("res://data/items/war_hammer.tres")
	check("legendary: ordinary items have no behaviour and are not legendary; the Test Blade is, with its text and class limits",
			war_hammer.behaviour == null and not war_hammer.legendary and war_hammer.legend_text() == "" and def.legendary and def.behaviour != null
			and def.legend_text().begins_with("LEGENDARY") and def.legend_text().contains("Power:") and def.legend_text().contains("Price:")
			and party.can_equip(fighter, def) and not party.can_equip(cleric, def) and not party.can_equip(mage, def) and party.class_refusal(cleric, def) != "")
	var behaviour = party.behaviour_of(def)
	check("legendary: Party makes one behaviour per item kind, and none for an ordinary item", behaviour != null and party.behaviour_of(def) == behaviour and party.behaviour_of(war_hammer) == null)
	var found_before: int = events.legendary_found.size()
	DungeonMap.flags.erase("legendary.found.%s" % def.resource_path)

	# The hooks: equip, tick, unequip, stowed.
	var stack: RefCounted = ItemStack.of(def, 1)
	fighter.hands = [stack, null]
	var equips: int = behaviour.counts.equip
	var ticks: int = behaviour.counts.tick
	party._tick_items(0.1)
	check("hook: on_equip fired when the blade came into the hand, and on_tick runs while it is held", behaviour.counts.equip == equips + 1 and behaviour.counts.tick == ticks + 1)
	party._tick_items(0.1)
	check("hook: ...and on_equip does not fire again for a blade that stays", behaviour.counts.equip == equips + 1 and behaviour.counts.tick == ticks + 2)
	check("legendary: finding it sent GameEvents.legendary_found once, naming the item and the hero holding it, and set the run flag",
			events.legendary_found.size() == found_before + 1 and events.legendary_found[-1][0] == def and events.legendary_found[-1][1] == fighter.hero_index
			and DungeonMap.has_flag("legendary.found.%s" % def.resource_path))
	var unequips: int = behaviour.counts.unequip
	var stowed: int = behaviour.counts.stowed
	fighter.hands = [null, null]
	fighter.backpack[5] = stack
	party._tick_items(0.1)
	check("hook: on_unequip fired when it left the hand, and on_stowed runs while it sits in a pack", behaviour.counts.unequip == unequips + 1 and behaviour.counts.stowed == stowed + 1)
	party._tick_items(25.0)
	check("hook: on_stowed carries the time: 25 s in the pack and the blade sulks", behaviour.sulking)
	check("legendary: it is found once a run: putting it away and taking it out again sends nothing more", events.legendary_found.size() == found_before + 1)
	fighter.backpack[5] = null
	fighter.hands = [stack, null]
	party._tick_items(0.0)
	check("hook: it was equipped again from the pack (on_equip, and the pack time starts over)", behaviour.counts.equip == equips + 2 and behaviour.stowed_for == 0.0)
	var told: float = behaviour.tick_seconds
	party.camping = true
	party._process(5.0)
	party.camping = false
	check("hook: the clocks wait while camped (on_tick is told no time)", is_equal_approx(behaviour.tick_seconds, told))
	party._process(2.0)
	check("hook: ...and are told the time again afterwards", is_equal_approx(behaviour.tick_seconds, told + 2.0))

	# on_hit and on_kill through the real swing.
	var plain := {"hit": true, "damage": 5}
	var kept_sulk: bool = behaviour.sulking
	behaviour.sulking = true
	party._item_hit(fighter, def, 0, null, plain)
	check("hook: on_hit may change the damage (a sulking blade does 2 less, once)", plain.damage == 3 and not behaviour.sulking)
	var better := {"hit": true, "damage": 5}
	var hits_before: int = behaviour.counts.hit
	party._item_hit(fighter, def, 0, null, better)
	var missed := {"hit": false, "damage": 0}
	party._item_hit(fighter, def, 0, null, missed)
	check("hook: ...and does 1 more when it is not sulking; a miss is no hit", better.damage == 6 and behaviour.counts.hit == hits_before + 1 and missed.damage == 0)
	behaviour.sulking = kept_sulk
	_monster("skeleton", AHEAD_1, 80)
	CombatRules.seed_rng(31)
	var swing_hits: int = behaviour.counts.hit
	for i in 40:
		fighter.cooldown_left = 0.0
		party.act(fighter.slot, 0)
		if behaviour.counts.hit > swing_hits:
			break
	check("hook: a real swing with the blade lands and on_hit hears it", behaviour.counts.hit > swing_hits)
	dungeon.clear_monsters()
	var kills: int = behaviour.counts.kill
	_monster("slime", AHEAD_1, 1)
	for i in 60:
		fighter.cooldown_left = 0.0
		party.act(fighter.slot, 0)
		if behaviour.counts.kill > kills:
			break
	check("hook: a swing that kills sends on_kill", behaviour.counts.kill == kills + 1)
	dungeon.clear_monsters()
	fighter.cooldown_left = 0.0

	# A holder who dies lets go of it.
	var before_death: int = behaviour.counts.unequip
	fighter.hp = 0
	party._tick_items(0.0)
	check("hook: a hero who dies holding it counts as letting go (on_unequip)", behaviour.counts.unequip == before_death + 1)
	fighter.hp = fighter.base.max_hp
	party._tick_items(0.0)

	# The framework's look: the gold mark on slots, text on tooltips and the sheet.
	var Mark: GDScript = load("res://scripts/legendary_mark.gd")
	var probe := Control.new()
	root.add_child(probe)
	Mark.sync(probe, stack)
	var mark = probe.get_node_or_null("LegendMark")
	await process_frame
	check("look: a legendary stack gets the gold mark (the frame and the shimmer), an ordinary one none, and it goes when the item does",
			mark != null and mark.get_child_count() == 2 and probe.get_node_or_null("LegendMark") == mark)
	Mark.sync(probe, ItemStack.of(war_hammer, 1))
	check("look: ...the mark is taken away for an ordinary item", probe.get_node_or_null("LegendMark") == null)
	Mark.sync(probe, stack)
	Settings.reduce_flashing = true
	var shown = probe.get_node("LegendMark")
	await process_frame
	await process_frame
	check("look: Reduce flashing keeps the frame and drops the twinkle", shown._shimmer != null and not shown._shimmer.visible and shown._frame.visible)
	Settings.reduce_flashing = false
	probe.queue_free()
	var colours_ok := true
	for file in ["res://art/ui/legend_frame.png", "res://art/ui/legend_shimmer_sheet.png"]:
		var img: Image = (load(file) as Texture2D).get_image()
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.0 and c.g > c.r + 0.06 and c.g > c.b + 0.06:
					colours_ok = false  # Anything greener than it is red and blue: never the curse green.
	check("look: the gold frame and shimmer have no curse green in them", colours_ok)

	fighter.hands = [stack, null]
	var inventory: Node = get_first_node_in_group("inventory")
	inventory.show_screen(fighter.slot, true)
	await process_frame
	await process_frame
	var found_slot: Control = null
	var stack_stack := [inventory]
	while not stack_stack.is_empty():
		var n: Node = stack_stack.pop_back()
		if n is Control and n.has_method("get_item") and n.get_item() == stack and n.get_node_or_null("LegendMark") != null:
			found_slot = n
		for c in n.get_children():
			stack_stack.append(c)
	check("look: the inventory slot holding it has the gold mark and a tooltip with its description, power and price (never on right-click)",
			found_slot != null and found_slot.tooltip_text.contains("Test Blade") and found_slot.tooltip_text.contains("Power:") and found_slot.tooltip_text.contains("Price:"))
	check("look: the character sheet names it, with its power and price in the tooltip", inventory.sheet.legend_label.visible and inventory.sheet.legend_label.text.contains("TEST BLADE") and inventory.sheet.legend_label.tooltip_text.contains("Price:"))
	inventory.visible = false
	paused = false
	var hud: Node = get_first_node_in_group("party_hud")
	await process_frame
	await process_frame
	var hand: TextureButton = hud.panels[fighter.slot].hands[0]
	check("look: the party panel's hand button has the mark and the item's text in its tooltip", hand.get_node_or_null("LegendMark") != null and hand.tooltip_text.contains("Power:") and hand.tooltip_text.begins_with("Test Blade"))
	fighter.hands = [null, null]
	await process_frame
	await process_frame
	check("look: ...and drops the mark when the hand is empty", hand.get_node_or_null("LegendMark") == null)

	# The banter line from the finder.
	var banter: Node = get_first_node_in_group("banter")
	banter.reset_timers()
	var said := ""
	for i in 12:
		var lines: Array = banter.event("legendary_found", {"actor": "fighter", "item": "Test Blade"})
		if not lines.is_empty():
			said = str(lines[0])
			break
		banter.reset_timers()
	check("banter: the finder says a line when they find a legendary (%s)" % said, said != "" and said.begins_with(fighter.name()))
	party._tick_items(0.0)
	fighter.hands = [null, null]
	_rest_everyone()
	DungeonMap.occupied.clear()
	events["legendary_found"].clear()
	events["hero_hurt"].clear()
	events["hero_died"].clear()
	CombatRules.rng().state = dice_state

## The Azure Brand (data/items/azure_brand.tres): a legendary long sword with flame damage, built on the step 11 hooks.
func _check_azure_brand() -> void:
	var dice_state: int = CombatRules.rng().state  # (The swings below roll the dice: put back at the end, so later checks roll what they always did.)
	_rest_everyone()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var def: Resource = load("res://data/items/azure_brand.tres")
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var thief = party.members.filter(func(m): return m.class_id() == "thief")[0]
	var cleric = party.members.filter(func(m): return m.class_id() == "cleric")[0]
	var mage = party.members.filter(func(m): return m.class_id() == "mage")[0]
	var behaviour = party.behaviour_of(def)
	check("azure brand: a legendary long sword (4-9 a fifth stronger: 5-11, never slips) with its text, for a fighter or a thief only",
			def.legendary and behaviour != null and def.type == ItemDef.Type.WEAPON and def.attack_bonus == 1 and load("res://scripts/quality.gd").scale(def.damage_min, def.damage_max, def) == Vector2i(5, 11) and def.never_slips
			and def.legend_text().contains("Power:") and def.legend_text().contains("Price:") and party.can_equip(fighter, def) and party.can_equip(thief, def)
			and not party.can_equip(cleric, def) and not party.can_equip(mage, def))
	check("azure brand: its art is there, in steel greys only: no blue (that glow is a run-time tint) and never curse green",
			def.icon != null and def.hud_icon != null and def.floor_icon != null and _azure_colours_ok(def.icon) and _azure_colours_ok(def.hud_icon))

	# The flame on a landed blow: a tenth more, at least 1, fire, a recoil for fire-fearers; a miss is untouched.
	var lo := 99
	var hi := 0
	var fire_flag := true
	var recoil_flag := true
	fighter.hands = [ItemStack.of(def, 1), null]
	var tgt: Node = _monster("slime", AHEAD_1, 40)
	for i in 200:
		var r := {"hit": true, "damage": 5 if i % 2 == 0 else 20}
		party._item_hit(fighter, def, 0, tgt, r)
		lo = mini(lo, r.damage)
		hi = maxi(hi, r.damage)
		fire_flag = fire_flag and r.get("fire", false)
		recoil_flag = recoil_flag and r.get("recoil", false)
	dungeon.clear_monsters()
	check("azure brand: a landed blow burns for a tenth more, at least 1 (6 from a 5, 22 from a 20), counts as fire and asks for the recoil (%d to %d)" % [lo, hi], lo == 6 and hi == 22 and fire_flag and recoil_flag)
	var miss := {"hit": false, "damage": 0}
	var slime0: Node = _monster("slime", AHEAD_1, 40)
	party._item_hit(fighter, def, 0, slime0, miss)
	check("azure brand: a miss burns nothing", miss.damage == 0 and not miss.has("fire"))
	# Oil under its target catches light.
	dungeon.oil.load_state({"slicks": [], "burning": []})
	dungeon.oil.add_slick(AHEAD_1)
	party._item_hit(fighter, def, 0, slime0, {"hit": true, "damage": 5})
	check("azure brand: a blow sets oil under its target alight", dungeon.oil.is_burning(AHEAD_1))
	dungeon.oil.load_state({"slicks": [], "burning": []})
	dungeon.clear_monsters()

	# A real swing: the slime fears fire and flinches, and the damage is the sword's plus the flame.
	CombatRules.seed_rng(41)
	var hit := false
	var tries := 0
	var slime: Node = null
	while not hit and tries < 30:
		tries += 1
		dungeon.clear_monsters()
		slime = _monster("slime", AHEAD_1, 40)
		slime.move_wait = 999.0
		slime.attack_cooldown = 0.0
		fighter.hands = [ItemStack.of(def, 1), null]
		fighter.cooldown_left = 0.0
		party.act(fighter.slot, 0)
		hit = slime.hp < 40
	check("azure brand: a real swing does at least 6 (5 plus the flame) and the slime recoils from the flame (%d swings)" % tries,
			hit and 40 - slime.hp >= 6 and slime.attack_cooldown >= LightConfig.get_config().recoil_delay)
	# A doused monster hit by the blade takes the fire bonus and burns.
	hit = false
	tries = 0
	var doused: Node = null
	while not hit and tries < 30:
		tries += 1
		dungeon.clear_monsters()
		doused = _monster("skeleton", AHEAD_1, 99)
		doused.add_status(load("res://data/statuses/held.tres"), 30.0, 1)
		doused.add_status(load("res://data/statuses/doused.tres"), 30.0, 1)
		fighter.hands = [ItemStack.of(def, 1), null]
		fighter.cooldown_left = 0.0
		party.act(fighter.slot, 0)
		hit = doused.hp < 99
	check("azure brand: a doused monster struck by it takes the +6 and catches light (%d swings)" % tries, hit and doused.has_status("burning") and not doused.has_status("doused") and 99 - doused.hp >= 12)
	dungeon.clear_monsters()

	# The price: a kill singes the wielder for 1, and never takes them to 0.
	fighter.hp = fighter.base.max_hp
	var before_hp: int = fighter.hp
	var killed := false
	tries = 0
	while not killed and tries < 40:
		tries += 1
		dungeon.clear_monsters()
		_monster("slime", AHEAD_1, 1)
		fighter.cooldown_left = 0.0
		fighter.hands = [ItemStack.of(def, 1), null]
		before_hp = fighter.hp
		party.act(fighter.slot, 0)
		killed = get_nodes_in_group("monsters").is_empty() or get_nodes_in_group("monsters").all(func(m): return m.dying or m.hp <= 0)
	check("azure brand: a kill singes the wielder for 1 HP (%d to %d)" % [before_hp, fighter.hp], killed and fighter.hp == before_hp - 1)
	fighter.hp = 1
	var corpse: Node = _monster("slime", AHEAD_1, 1)
	corpse.hp = 0
	party._item_kill(fighter, fighter.hands[0], corpse)
	check("azure brand: ...and the singe never kills (a hero at 1 HP stays at 1)", fighter.hp == 1 and fighter.is_alive())
	dungeon.clear_monsters()

	# Found: the first time a hero holds it.
	var found_before: int = events.legendary_found.size()
	DungeonMap.flags.erase("legendary.found.%s" % def.resource_path)
	fighter.hands = [ItemStack.of(def, 1), null]
	party._tick_items(0.0)
	check("azure brand: holding it for the first time sends legendary_found once, naming the sword and the fighter",
			events.legendary_found.size() == found_before + 1 and events.legendary_found[-1][0] == def and events.legendary_found[-1][1] == fighter.hero_index)
	party._tick_items(0.0)
	check("azure brand: ...and only once", events.legendary_found.size() == found_before + 1)
	fighter.hands = [null, null]
	_rest_everyone()
	DungeonMap.occupied.clear()
	for name in ["legendary_found", "hero_hurt", "hero_died"]:
		events[name].clear()
	CombatRules.rng().state = dice_state


## True if no pixel of this icon is curse green or bruise purple (a legendary blade is blue and steel only).
func _azure_colours_ok(tex: Texture2D) -> bool:
	var img: Image = tex.get_image()
	var blue := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				if c.g > c.r + 0.06 and c.g > c.b + 0.06:
					return false
				if c.b > c.r + 0.2 and c.b > c.g:
					blue += 1
	return blue == 0  # (The blue is the run-time tint and light, ItemDef.glow_tint: legendaries never add colours.)

## The Red Shaman (data/monsters/red_shaman.tres): a goblin caster with a ranged bolt (MonsterDef.ranged_range), built into the monster code.
func _check_red_shaman() -> void:
	var dice_state: int = CombatRules.rng().state  # (The casts below roll the dice: put back at the end, so later checks roll what they always did.)
	_rest_everyone()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	party.god_mode = false
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var def: Resource = load("res://data/monsters/red_shaman.tres")
	check("shaman: a tier 2 caster with 13 HP that casts from 4 tiles, with a cast animation, a bolt, a sound and a hit effect all present",
			def.tier == 2 and def.max_hp == 13 and def.ranged_range == 4 and def.attack_frames.size() == 7 and def.attack_hit_frame == 3 and def.hframes == 22
			and ResourceLoader.exists("res://art/spells/%s/bolt_sheet.png" % def.bolt_effect) and FileAccess.file_exists("res://art/spells/%s/bolt_sheet.json" % def.bolt_effect)
			and ResourceLoader.exists("res://art/spells/hit_fx/%s_sheet.png" % def.hit_effect) and FileAccess.file_exists("res://audio/sfx/%s.wav" % def.cast_sound))

	# Who can strike from where.
	var shaman: Node = _monster("red_shaman", Vector2i(10, 13))
	var skeleton: Node = _monster("skeleton", Vector2i(9, 13))
	check("shaman: four tiles down the corridor, in line and in sight, it can strike; a skeleton at three tiles cannot", shaman._can_strike() and not skeleton._can_strike())
	dungeon.clear_monsters()
	var far: Node = _monster("red_shaman", Vector2i(11, 13))
	var off: Node = _monster("red_shaman", Vector2i(8, 11))
	check("shaman: five tiles away is out of range, and off the line (two across, two up) is no firing line", not far._can_strike() and not off._can_strike())
	dungeon.clear_monsters()
	player.restore(Vector2i(9, 13), EAST)
	var walled: Node = _monster("red_shaman", Vector2i(9, 10))
	check("shaman: in line and in range, but with a wall between, it cannot strike", not walled._can_strike())
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	var goal_ok := true
	var near_shaman: Node = _monster("red_shaman", Vector2i(8, 11))
	var goals: Dictionary = near_shaman.behaviour._ranged_goals()
	for c in goals:
		var d: Vector2i = c - SPOT
		goal_ok = goal_ok and (d.x == 0 or d.y == 0) and absi(d.x) + absi(d.y) >= 2 and absi(d.x) + absi(d.y) <= 4 and DungeonMap.has_line_of_sight(c, SPOT)
	check("shaman: the tiles it heads for are all in line with the party, two to four away, in sight (%d of them)" % goals.size(), goals.size() >= 3 and goal_ok and goals.has(Vector2i(10, 13)))
	check("shaman: from off the line it walks toward a firing line (west, toward the corridor's end), not at the party", near_shaman.behaviour._chase_dir() == Vector2i(-1, 0))
	dungeon.clear_monsters()

	# Standing in range it stays put and casts: the bolt flies, then the hit lands.
	shaman = _monster("red_shaman", Vector2i(10, 13))
	shaman.move_wait = 0.0
	shaman._on_tick()
	check("shaman: in range it does not close in", shaman.cell == Vector2i(10, 13))
	CombatRules.seed_rng(97)
	var struck := []
	var on_struck := func(monster: Node, side: String, damage: int, crit: bool): struck.append([monster, side, damage])
	party.monster_struck.connect(on_struck)
	var hurt_before: int = events.hero_hurt.size()
	var bolts_seen := 0
	var blows_before: int = shaman.blows_struck
	for i in 25:
		shaman.attack_cooldown = 0.0
		shaman.behaviour._attack()
		bolts_seen = maxi(bolts_seen, get_nodes_in_group("monster_bolts").size())
		await create_timer(0.45).timeout
		if not struck.is_empty():
			break
	party.monster_struck.disconnect(on_struck)
	check("shaman: a cast sends a bolt flying (%d in flight), and when it arrives the party is struck from the front (%d casts)" % [bolts_seen, shaman.blows_struck - blows_before],
			bolts_seen >= 1 and not struck.is_empty() and struck[0][0] == shaman and struck[0][1] == "front" and events.hero_hurt.size() > hurt_before)
	await create_timer(0.5).timeout
	check("shaman: the bolt is gone once it has arrived", get_nodes_in_group("monster_bolts").is_empty())

	# A caster killed while its bolt is in the air takes the bolt with it.
	_rest_everyone()
	var hp_total := 0
	for m in party.members:
		hp_total += m.hp
	shaman.attack_cooldown = 0.0
	shaman.behaviour._attack()
	shaman.dying = true
	await create_timer(0.5).timeout
	var hp_after := 0
	for m in party.members:
		hp_after += m.hp
	check("shaman: if he dies before it arrives, his bolt does no damage", hp_after == hp_total)
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	_rest_everyone()
	for name in ["hero_hurt", "hero_died"]:
		events[name].clear()
	CombatRules.rng().state = dice_state

## Minions and the third row (minion.gd, roadmap C.5).
func _check_minions() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	player.restore(SPOT, EAST)
	var hud: Node = get_first_node_in_group("party_hud")
	var get_def := func(n): return load("res://data/monsters/%s.tres" % n)
	var order: Array = party.formation.duplicate()
	var news := []
	var on_raised := func(n, was): news.append(["raised", n, was.display_name])
	var on_fell := func(n, was): news.append(["fell", n, was.display_name])
	var bus: Node = root.get_node("GameEvents")
	bus.minion_raised.connect(on_raised)
	bus.minion_fell.connect(on_fell)
	var Levelling: GDScript = load("res://scripts/levelling.gd")
	var level: int = Levelling.monster_level
	Levelling.monster_level = 1
	var Minion: GDScript = load("res://scripts/minion.gd")
	check("minions: half the HP they had (skeleton 6, guard 14, knight 16, rat 3)", ["skeleton", "skeleton_guard", "knight", "plague_rat"].map(func(n): return Minion.hp_for(get_def.call(n))) == [6, 14, 16, 3])
	var bones = party.raise_minion(get_def.call("skeleton"))
	var guard = party.raise_minion(get_def.call("skeleton_guard"))
	var s = party.stats(bones)
	var alive = Levelling.monster_stats(bones.was)
	check("minions: a third is refused", party.raise_minion(bones.was) == null and party.minions.size() == 2)
	check("minions: they take the spare positions, under different names", bones.slot == 4 and guard.slot == 5 and party.member(4) == bones and bones.name() != guard.name())
	check("minions: they fight as the monster did", s.attack == alive.attack and s.defence == alive.defence and s.damage_min == alive.damage_min and s.damage_max == alive.damage_max and s.max_hp == 6)
	check("minions: the heroes are still four, in order", party.members.size() == 4 and party.formation == order and not party.members.any(func(m): return m.is_minion()))
	check("minions: raised with news", news == [["raised", bones.name(), "Skeleton"], ["raised", guard.name(), "Skeleton Guard"]])
	await process_frame
	await process_frame
	var panel: Dictionary = hud.panels.get(4, {})
	check("minions: a panel each, with a name, HP and the time left, and no hands", panel.size() > 0 and panel.root.visible and panel.name_label.text == bones.short_name()
			and panel.hp_bar.max_value == 6 and panel.time_label.visible and panel.time_label.text == "90s" and not panel.hands_row.visible and not panel.quick_row.visible)
	check("minions: ...the size of the others", panel.root.size == hud.panels[0].root.size and not hud.empty_panels.any(func(e): return e.visible))

	# The three rows: who a blow finds from each side.
	var slots := func(offset: Vector2i): return party._reachable_from(SPOT + offset).map(func(m): return m.slot)
	check("rows: from the front the front row, from behind the third", slots.call(Vector2i(1, 0)) == [0, 1] and slots.call(Vector2i(-1, 0)) == [4, 5])
	check("rows: from a side the whole column", slots.call(Vector2i(0, -1)) == [0, 2, 4] and slots.call(Vector2i(0, 1)) == [1, 3, 5])
	check("rows: the third row never swings, the middle still waits for the front", not party.can_melee(4) and not party.can_melee(2) and party.can_melee(0) and party.action_for(4, 0) == party.Act.NOTHING)

	# Never healed, carries nothing.
	bones.hp = 2
	var cleric = party.members.filter(func(m): return m.class_id() == "cleric")[0]
	var symbol := -1
	for h in cleric.hands.size():
		if not party.spells_in(cleric.slot, h).is_empty():
			symbol = h
	var mana: float = cleric.mana
	cleric.cooldown_left = 0.0
	check("minions: Heal is refused and costs nothing", symbol >= 0 and not party.cast(cleric.slot, symbol, load("res://data/spells/heal.tres"), 4) and bones.hp == 2 and cleric.mana == mana and cleric.cooldown_left == 0.0)
	hud._on_portrait(4)
	check("minions: a click says what it was, and opens no pack", not get_first_node_in_group("inventory").visible and get_first_node_in_group("hud").last_message.begins_with("%s was a skeleton." % bones.name()))
	bones.hp = 6

	# Dragged like a hero: the hero goes to the spare panel, and still opens and works from there.
	var front = party.member(0)
	check("minions: it swaps with a hero", party.swap_positions(0, 4) and bones.slot == 0 and front.slot == 4 and party.member(4) == front)
	check("minions: the hero sent back is last in line, and cannot reach", party.members[3] == front and not party.can_melee(4))
	await process_frame
	await process_frame
	check("minions: the panels follow", hud.panels[4].hands_row.visible and not hud.panels[0].hands_row.visible and hud.panels[4].name_label.text == front.short_name() and hud.panels[0].time_label.visible)
	var inventory: Node = get_first_node_in_group("inventory")
	inventory.show_screen(4, true)
	check("minions: the hero in the third row opens their own pack", inventory.focused_slot == 4 and inventory.name_label.text == front.name() and inventory.strip_slots.map(func(n): return n.member_slot) == [1, 2, 3, 4])
	inventory.show_screen(0)
	check("minions: a minion has no pack: a hero's opens instead", inventory.focused_slot == 1)
	inventory.hide_screen()

	# It strikes by itself, only from the front, at its own pace.
	var foe: Node = dungeon.spawn_monster(get_def.call("knight"), AHEAD_1)
	foe.set_process(false)
	party.set_process(false)
	bones.cooldown_left = 0.0
	guard.cooldown_left = 0.0
	CombatRules.seed_rng(5)
	var struck := 0
	for i in 40:
		var before: int = foe.hp
		foe.hp = foe.max_hp()
		party._tick_minions(0.05)
		struck += 1 if bones.cooldown_left == bones.was.attack_interval else 0
	check("minions: the one in front strikes once in 2 s, the one at the back never (%d)" % struck, struck == 1 and guard.cooldown_left >= guard.was.attack_interval * guard.was.wind_up)
	var xp: int = party.xp
	var kills := [0]
	var on_kill := func(_d, _c, by): kills[0] = by
	bus.monster_killed.connect(on_kill)
	for i in 60:
		if foe.dying:
			break
		foe.hp = 1
		party._minion_strikes(bones, foe)
	await process_frame
	await process_frame
	bus.monster_killed.disconnect(on_kill)
	check("minions: its kill is nobody's by name and pays the party's XP", foe.dying and kills[0] == -1 and party.xp > xp)
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()

	# Saved, and put back where they stood.
	bones.minion_left = 41.0
	bones.hp = 4
	var data: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	check("minions: the save is sound, and one with a damaged minion is refused", party.validate_state(data, 4) == "" and party.validate_state(data.merged({"minions": [{"kind": 3}]}, true), 4) != "")
	var names: Array = [bones.name(), guard.name()]
	party.dismiss_minions(true)
	check("minions: let go, the hero steps back up", party.minions.is_empty() and front.slot == 0 and party.formation == order)
	party.load_state(data)
	var back = party.member(0)
	check("minions: loaded in place with their name, HP and time", party.minions.size() == 2 and back.is_minion() and [back.name(), party.member(5).name()] == names and back.hp == 4 and back.base.max_hp == 6 and back.minion_left == 41.0
			and party.member(4) == front)
	var older := data.duplicate(true)
	older.erase("minions")
	party.load_state(older)
	check("minions: an older save has none", party.validate_state(older, 4) == "" and party.minions.is_empty() and party.bodies().size() == 4)

	# The four ends: time, HP, a rest, the end of the level.
	party.set_formation(order)
	news.clear()
	var a = party.raise_minion(get_def.call("goblin"))
	var b = party.raise_minion(get_def.call("goblin"))
	party._tick_minions(89.0)
	check("minions: still up after 89 s", party.minions.size() == 2)
	var hurt_news := [0]
	var on_hurt := func(_h, _n, _s): hurt_news[0] += 1
	bus.hero_hurt.connect(on_hurt)
	party.swap_positions(1, 4)
	party.hurt(a, 99, "monster")
	check("minions: at 0 HP it is down...", not a.is_alive() and party.member(1) == a)
	await process_frame
	await process_frame
	bus.hero_hurt.disconnect(on_hurt)
	check("minions: ...and then gone, the hero back in the front row and the other moved up", party.minions == [b] and party.formation == order and party.member(1).slot == 1 and not party.member(1).is_minion() and b.slot == 4)
	check("minions: no hero was hurt or died of it", hurt_news[0] == 0 and not party.is_wiped())
	check("minions: it fell with news", news.back() == ["fell", a.name(), "Goblin"])
	party._tick_minions(2.0)
	check("minions: 90 s and it falls apart", party.minions.is_empty())
	party.raise_minion(get_def.call("goblin"))
	party.camping = true
	party._tick_minions(200.0)
	check("minions: a rest stops the clock", party.minions.size() == 1)
	party.camping = false
	bus.camp_ended.emit(false)
	check("minions: the party wakes and it falls apart", party.minions.is_empty())
	party.raise_minion(get_def.call("goblin"))
	var RunState: GDScript = load("res://scripts/run_state.gd")
	RunState.carry(self)
	RunState.clear()
	check("minions: it does not leave the level", party.minions.is_empty())
	await process_frame
	check("minions: the spare panels are empty again", hud.empty_panels.all(func(e): return e.visible) and not hud.panels[4].root.visible and not hud.panels[5].root.visible)
	bus.minion_raised.disconnect(on_raised)
	bus.minion_fell.disconnect(on_fell)
	party.set_process(true)
	Levelling.monster_level = level
	_rest_everyone()


## The Goblin (data/monsters/goblin.tres): tier 1 fodder, a spear jab from the next tile only.
## What a slain monster leaves (corpse_field.gd, roadmap C.4).
func _check_corpses() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	player.restore(SPOT, EAST)
	var field: Node = dungeon.corpses
	field.clear()
	var leaving := ["skeleton", "skeleton_guard", "zombie", "goblin", "halberdier", "red_shaman", "knight", "spider", "plague_rat"]
	var none := ["slime", "slime_acid", "slug", "horror", "warden", "troll", "swarm_slime", "swarm_ooze", "swarm_megaslimezoid", "swarm_gloopocalypse"]
	var get_def := func(n): return load("res://data/monsters/%s.tres" % n)
	check("corpses: nine kinds leave one, and there is a picture for each", leaving.all(func(n): return get_def.call(n).leaves_corpse and get_def.call(n).tier < 3 and ResourceLoader.exists(field.PICTURE % get_def.call(n).corpse_picture)))
	check("corpses: slimes, the slug, the horror and anything of tier 3 leave none", none.all(func(n): return not field.leave(get_def.call(n), AHEAD_2)) and field.piles.is_empty())
	check("cursed: slimes, the slug, the horror and the Warden, and nothing else", none.all(func(n): return get_def.call(n).cursed == (n != "troll")) and leaving.all(func(n): return not get_def.call(n).cursed))
	var bus: Node = root.get_node("GameEvents")
	var news := []
	var on_left := func(def, cell): news.append(["left", def.display_name, cell])
	var on_gone := func(def, cell, used): news.append(["gone", def.display_name, cell, used])
	bus.corpse_left.connect(on_left)
	bus.corpse_gone.connect(on_gone)
	var skeleton: Node = _monster("skeleton", AHEAD_1)
	skeleton.take_hit({"hit": true, "damage": 999, "by": 0})
	check("corpses: a slain skeleton leaves one on its tile, with news", field.corpse_at(AHEAD_1) == get_def.call("skeleton") and news == [["left", "Skeleton", AHEAD_1]])
	check("corpses: it blocks nothing", not DungeonMap.is_occupied(AHEAD_1) and not DungeonMap.is_blocked(AHEAD_1))
	check("corpses: hidden while the monster is still falling", not field.sprites[AHEAD_1].visible)
	field._process(1.0)
	check("corpses: then a heap standing on the floor", field.sprites[AHEAD_1].visible and field.sprites[AHEAD_1].position.y > 0.05 and field.sprites[AHEAD_1].position.y < 0.3)
	field.leave(get_def.call("goblin"), AHEAD_1)
	check("corpses: two can lie on a tile, the newest is taken first", field.corpse_at(AHEAD_1).display_name == "Goblin" and field.take(AHEAD_1).display_name == "Goblin"
			and news.back() == ["gone", "Goblin", AHEAD_1, true] and field.corpse_at(AHEAD_1).display_name == "Skeleton")
	check("corpses: they are not saved", "corpse" not in JSON.stringify(dungeon.save_state()).to_lower())
	field._process(43.5)
	check("corpses: still there after 44 seconds", field.corpse_at(AHEAD_1) != null)
	field._process(1.0)
	check("corpses: crumbled after 45", field.corpse_at(AHEAD_1) == null and field.sprites.is_empty() and news.back() == ["gone", "Skeleton", AHEAD_1, false])
	check("corpses: nothing to take from an empty tile", field.take(AHEAD_1) == null)
	field.leave(get_def.call("zombie"), AHEAD_2)
	var camp: Node = get_first_node_in_group("camp")
	party.fight.in_fight = false  # (The blow above began one.)
	camp.begin()
	camp.stop()
	check("corpses: a short rest leaves them", field.corpse_at(AHEAD_2) != null)
	camp.begin()
	camp._process(camp.REST_SECONDS + 1.0)
	check("corpses: a whole rest clears them", not camp.active and field.piles.is_empty())
	bus.corpse_left.disconnect(on_left)
	bus.corpse_gone.disconnect(on_gone)
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	await create_timer(0.1).timeout


func _check_goblin() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var def: Resource = load("res://data/monsters/goblin.tres")
	check("goblin: tier 1, 6 HP, a melee spear (no ranged attack), with idle, attack, walk and hurt frames and a hit frame inside the attack",
			def.tier == 1 and def.max_hp == 6 and def.ranged_range == 0 and def.hframes == 23 and def.idle_frames.size() > 0 and def.walk_frames.size() == 8
			and def.hurt_frames.size() == 3 and def.attack_frames.size() == 7 and def.attack_hit_frame >= 0 and def.attack_hit_frame < def.attack_frames.size())
	var goblin: Node = _monster("goblin", Vector2i(8, 13))
	check("goblin: two tiles away it cannot strike; next to the party it can", not goblin._can_strike())
	goblin.cell = AHEAD_1
	check("goblin: ...next to the party it can", goblin._can_strike())
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()


## Foundations step 10: what a monster does is a script named by its MonsterDef. Every kind in the game is a walker, each with its own; and
## one that lives in a wall, takes no floor tile and holds the party fits without touching monster.gd (a stub: the real one is 7d.3).
## 7d.2: an ambush is data and one run flag; build-up, burst, snap, fight; never in another fight; saved without a second scare.
func _check_ambushes() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	party.fight.in_fight = false
	var field: Node = dungeon.ambushes
	var real: Array = DungeonMap.AMBUSHES
	var key_cell := Vector2i(14, 13)
	var wall := Vector2i(9, 12)
	var key: Resource = load("res://data/items/key.tres")
	DungeonMap.AMBUSHES = [{"id": "smoke", "triggers": [Vector2i(9, 13)], "wall": wall, "armed_by": {"cell": key_cell, "item": "res://data/items/key.tres"},
			"text": "x", "monsters": [{"cell": Vector2i(10, 13), "def": "res://data/monsters/goblin.tres"}, {"cell": Vector2i(8, 13), "def": "res://data/monsters/goblin.tres"}]}]
	var a: Dictionary = DungeonMap.AMBUSHES[0]
	dungeon.place_item(key_cell, key)
	dungeon.place_item(key_cell, load("res://data/items/stale_bread.tres"))
	player.restore(Vector2i(8, 13), EAST)
	await create_timer(0.1).timeout
	player._try_move(Vector2i(1, 0))
	check("ambush: asleep until its item is taken, a step on the trigger does nothing", DungeonMap.ambush_state(a) == "" and not field.pending())
	dungeon.take_item(key_cell)
	check("ambush: ...taking something else off the tile does not wake it", DungeonMap.ambush_state(a) == "")
	dungeon.take_item(key_cell)
	check("ambush: ...taking the key arms it", DungeonMap.ambush_state(a) == "armed")

	player.restore(Vector2i(8, 13), EAST)
	party.fight.blow()
	player._try_move(Vector2i(1, 0))
	check("ambush: never in the middle of another fight: it stays armed", not field.pending() and DungeonMap.ambush_state(a) == "armed")
	party.fight.in_fight = false

	# The build-up.
	player.restore(Vector2i(8, 13), EAST)
	var torch = load("res://data/items/torch.tres")
	var hands: Array = party.members.map(func(m): return m.hands.duplicate())
	for m in party.members:
		for i in 2:
			if m.hands[i] != null and m.hands[i].def.is_light():
				m.hands[i] = null
	party.members[0].hands[0] = ItemStack.of(torch, 1)
	await create_timer(0.1).timeout
	var light: Node = get_first_node_in_group("party_light")
	var sconce: Node = dungeon.sconces[Vector3i(9, 13, 0)].light if dungeon.sconces.has(Vector3i(9, 13, 0)) else null
	var banter: Node = get_first_node_in_group("banter")
	var audio: Node = get_first_node_in_group("audio")
	var xp: int = party.xp
	player._try_move(Vector2i(1, 0))
	check("ambush: the trigger starts the build-up: still armed, nothing there yet, banter quiet, a scrape", field.pending() and DungeonMap.ambush_state(a) == "armed"
			and get_nodes_in_group("monsters").is_empty() and banter.is_quiet() and audio.played.has("ambush_scrape"))
	check("ambush: saving is refused during it", SaveGame.save(self) == "Not now.")
	await create_timer(1.3).timeout
	check("ambush: the party's light has sunk to 30%% (%.2f)" % light.dim, is_equal_approx(light.dim, 0.3) and light.visible)
	check("ambush: ...and so has a sconce close by", sconce == null or is_equal_approx(sconce.dim, 0.3))
	player.command("back")
	player.command("turn_left")
	check("ambush: every command is ignored", player.cell == Vector2i(9, 13) and player.facing == EAST)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var got := [0]
	var catcher := Control.new()
	catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	catcher.gui_input.connect(func(_e): got[0] += 1)
	var top := CanvasLayer.new()
	top.layer = 100
	top.add_child(catcher)
	root.add_child(top)
	click.position = Vector2(300, 100)
	root.push_input(click, true)
	check("ambush: ...and every click", got[0] == 0)

	# The burst, the snap, the fight.
	await create_timer(0.6).timeout
	var out: Array = field.living("smoke")
	check("ambush: the burst: sprung, its monsters out, the sting", DungeonMap.ambush_state(a) == "sprung" and out.size() == 2 and audio.played.has("ambush_sting"))
	await create_timer(0.3).timeout
	check("ambush: the party is turned to face the wall that burst", player.facing == 0 and is_equal_approx(fposmod(player.rotation_degrees.y, 360.0), 0.0) and player.cell == Vector2i(9, 13))
	check("ambush: ...a plain wall is still a wall", DungeonMap.is_wall(wall))
	root.push_input(click, true)
	check("ambush: ...and the controls are back", not field.pending() and not player.held and got[0] == 1)
	top.free()
	await create_timer(0.4).timeout
	check("ambush: the light is back", is_equal_approx(light.dim, 1.0) and (sconce == null or is_equal_approx(sconce.dim, 1.0)))
	check("ambush: banter stays quiet through the fight", banter.is_quiet())

	# Saved in the middle.
	out[0].take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	var data: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.serialize(self)))
	check("ambush: a save in the middle loads", SaveGame.apply(self, data) == "")
	await create_timer(0.5).timeout
	out = field.living("smoke")
	check("ambush: ...with the monster still its own, and no second scare", DungeonMap.ambush_state(a) == "sprung" and out.size() == 1 and get_nodes_in_group("monsters").size() == 1 and not field.pending())
	player._try_move(Vector2i(0, 1))
	check("ambush: ...nor by treading on the trigger again", not field.pending())
	check("ambush: not beaten while one lives", party.xp < xp + 60)
	var before: int = party.xp
	var survived := []
	var hear := func(id): survived.append(id)
	root.get_node("GameEvents").ambush_survived.connect(hear)
	out[0].take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	await create_timer(0.5).timeout
	check("ambush: the last one dead, it is done, and pays 60 XP on top of the kill (%d)" % (party.xp - before), DungeonMap.ambush_state(a) == "done" and survived == ["smoke"] and party.xp >= before + 60)
	party.fight._end()
	field.look()
	check("ambush: the fight over, banter may speak", not banter.is_quiet() and not field.quiet)
	root.get_node("GameEvents").ambush_survived.disconnect(hear)
	dungeon.clear_monsters()
	player.restore(Vector2i(8, 13), EAST)
	player._try_move(Vector2i(1, 0))
	check("ambush: once only", not field.pending())

	# In the dark the gloom pulses instead.
	party.members[0].hands[0] = null
	field.rearm("smoke")
	player.restore(Vector2i(8, 13), EAST)
	await create_timer(0.1).timeout
	var env: Environment = dungeon.get_world_3d().environment
	var plain: Color = env.ambient_light_color
	player._try_move(Vector2i(1, 0))
	var greenest := 0.0
	for i in 12:
		await create_timer(0.1).timeout
		greenest = maxf(greenest, env.ambient_light_color.g)
	check("ambush: with no light held the dark itself pulses green (%.2f from %.2f)" % [greenest, plain.g], greenest > plain.g + 0.1)
	await create_timer(1.2).timeout
	check("ambush: ...and goes back", env.ambient_light_color.is_equal_approx(plain))
	dungeon.clear_monsters()
	field.look()
	party.fight.in_fight = false
	field.look()
	for i in party.members.size():
		party.members[i].hands = hands[i]
	DungeonMap.AMBUSHES = real
	DungeonMap.flags.erase("ambush.smoke")
	DungeonMap.occupied.clear()
	player.restore(SPOT, EAST)
	await create_timer(0.3).timeout


## 7d.6: floor 1's own two ambushes and its secret door, where they really are, set off by walking.
func _check_floor_ambushes() -> void:
	var clues: GDScript = load("res://scripts/ambush_clues.gd")
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	party.fight._end()
	var field: Node = dungeon.ambushes
	var hand: Dictionary = field.entry("key_hand")
	var skull: Dictionary = field.entry("corridor_skull")
	var limbs: Dictionary = field.entry("room_2_tentacles")
	var level: Dictionary = load("res://levels/floor_1.gd").get_script_constant_map()
	check("floor 1: its ambushes are fair (two clues, one for the dark)", level.AMBUSHES.size() == 3 and level.AMBUSHES.all(func(a): return clues.problem(a) == ""))
	check("floor 1: no niche was cut into a wall an ambush needs", dungeon.alcoves.filter(func(a): return a.wall in [Vector2i(7, 10), Vector2i(17, 8)]).is_empty()
			and dungeon.skull_arch_at(Vector2i(18, 12), 3) == field.fakes.niches.corridor_skull)
	check("floor 1: nothing else stands in room 2 or lies on the hand's tiles", not level.MONSTERS.any(func(m): return DungeonMap.area_has("room_2", m.cell))
			and not level.ITEMS.any(func(i): return i.cell in hand.triggers))
	# The walk-through: with every door, lever and hidden wall opened, every floor tile can be reached; and nobody crosses room 2 without a trigger.
	var flood := func(from: Vector2i, shut: Array) -> Dictionary:
		var seen := {from: true}
		var queue := [from]
		while not queue.is_empty():
			var c: Vector2i = queue.pop_front()
			for d in player.DIRS:
				var n: Vector2i = c + d
				if not seen.has(n) and not n in shut and (level.MAP[n.y][n.x] != 1 or n in level.SECRETS or n == Vector2i(13, 16)) and not level.BRAZIERS.any(func(b): return b.cell == n):
					seen[n] = true
					queue.append(n)
		return seen
	var all: Dictionary = flood.call(level.START_TILE, [])
	var missed := []
	for z in level.MAP.size():
		for x in level.MAP[z].size():
			if level.MAP[z][x] != 1 and not all.has(Vector2i(x, z)) and not DungeonMap.is_brazier(Vector2i(x, z)):
				missed.append(Vector2i(x, z))
	check("floor 1: every tile can be reached %s" % [missed], missed.is_empty())
	var round_it: Dictionary = flood.call(Vector2i(18, 9), limbs.triggers + [Vector2i(17, 9), Vector2i(18, 10)])
	check("floor 1: past its door, room 2 cannot be crossed without a trigger", round_it.size() == 1)

	# The hand: asleep, then armed by the key, then out of the wall into the way the party takes.
	for a in level.AMBUSHES:
		DungeonMap.flags.erase("ambush." + a.id)
	DungeonMap.flags.erase("ambush.corridor_skull")
	player.restore(Vector2i(8, 11), 1)
	await create_timer(0.1).timeout
	player._try_move(Vector2i(-1, 0))
	check("floor 1: going past before the key is taken, nothing happens", player.cell == Vector2i(7, 11) and not field.pending() and DungeonMap.ambush_state(hand) == "")
	if dungeon.pile_at(Vector2i(10, 10)).is_empty():  # (An earlier check took it.)
		dungeon.place_item(Vector2i(10, 10), load("res://data/items/key.tres"))
	while not dungeon.pile_at(Vector2i(10, 10)).is_empty():
		dungeon.take_item(Vector2i(10, 10))
	check("floor 1: the key in room 5 wakes the hand", DungeonMap.ambush_state(hand) == "armed")
	player.restore(Vector2i(8, 11), 1)
	await create_timer(0.1).timeout
	player._try_move(Vector2i(-1, 0))
	check("floor 1: ...and the way out springs it", field.pending())
	await create_timer(2.2).timeout
	var out: Array = field.living("key_hand")
	check("floor 1: the giant hand, out of the wall the party is turned to", out.size() == 1 and out[0].cell == Vector2i(7, 10) and player.facing == 0 and out[0].behaviour.floor_cell() == Vector2i(7, 11))
	check("floor 1: ...and it holds them", party.held_fast(false) != "")
	for m in out:
		m.free()
	party.fight._end()
	await create_timer(0.3).timeout
	_rest_everyone()

	# The double tap.
	DungeonMap.set_flag("ambush.corridor_skull", "armed")
	field.look()
	player.restore(Vector2i(18, 13), 0)
	await create_timer(0.1).timeout
	player._try_move(Vector2i(0, -1))
	check("floor 1: the skull's build-up in the corridor", field.pending())
	await create_timer(2.4).timeout
	check("floor 1: ...is only a skull, and room 2 is awake", field.living("corridor_skull").is_empty() and DungeonMap.ambush_state(skull) == "done" and DungeonMap.ambush_state(limbs) == "armed" and player.facing == 3)
	for door in [Vector2i(18, 10), Vector2i(17, 9)]:
		dungeon._drive_door(door, true)
	await create_timer(0.9).timeout
	player.restore(Vector2i(18, 9), 0)
	await create_timer(0.1).timeout
	check("floor 1: one step in, nothing", DungeonMap.ambush_state(limbs) == "armed")
	player._try_move(Vector2i(0, -1))
	out = field.living("room_2_tentacles")
	check("floor 1: the next one, three tentacles", out.size() == 3 and DungeonMap.ambush_state(limbs) == "sprung")
	check("floor 1: ...and every way out is sealed", [Vector2i(18, 10), Vector2i(17, 9), Vector2i(20, 6)].all(func(d): return DungeonMap.is_sealed(d) and not DungeonMap.open_doors.has(d)))
	for m in out:
		m.free()
	await create_timer(0.4).timeout
	check("floor 1: ...until they are dead", not DungeonMap.is_sealed(Vector2i(18, 10)) and DungeonMap.ambush_state(limbs) == "done")
	party.fight._end()
	await create_timer(0.3).timeout

	# The skull that is a door.
	player.restore(Vector2i(16, 15), 0)
	var xp: int = party.xp
	check("floor 1: the secret door is a wall until it is touched", DungeonMap.is_wall(Vector2i(16, 14)) and dungeon.touch_skull(Vector2i(16, 15), 0) == "open")
	await create_timer(3.6).timeout
	check("floor 1: then it is the way into a closet, and pays as a secret", not DungeonMap.is_wall(Vector2i(16, 14)) and not dungeon.pile_at(Vector2i(16, 13)).is_empty() and party.xp > xp)
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()


## 7e.7: floor 1's puzzles where they really are, solved with the player's own clicks: room 7's braziers, room 6's purge, room 4's runes.
func _check_floor_puzzles() -> void:
	var cursor: Node = get_first_node_in_group("cursor")
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	party.fight._end()
	if cursor.is_holding():
		cursor.release()
	for id in ["room_7_braziers", "room_6_seal", "room_6_purged", "room_4_runes"]:
		DungeonMap.puzzles_done.erase(id)
	var keep := []
	for m in party.members:
		keep.append(m.hands.duplicate())
		m.hands = [null, null]
	events.puzzle_solved.clear()
	# Everything the puzzles stand on is clear, and a wall torch hangs on the near side of the closet.
	var level: Dictionary = load("res://levels/floor_1.gd").get_script_constant_map()
	check("floor 1: no item or monster starts on a brazier", not level.BRAZIERS.any(func(b): return level.ITEMS.any(func(i): return i.cell == b.cell) or level.MONSTERS.any(func(m): return m.cell == b.cell)))
	check("floor 1: a torch waits in a sconce in room 2, on the way to the braziers", level.TORCHES.has(Vector4i(19, 9, 2, 1)))

	# Room 7.
	var closet := Vector2i(18, 2)
	player.restore(Vector2i(18, 3), 0)
	player._interact()
	await create_timer(0.8).timeout
	check("floor 1: the warded closet does not open by hand", not DungeonMap.open_doors.has(closet))
	player.restore(Vector2i(19, 4), 1)
	player.world_click()
	check("floor 1: a cold brazier wants a torch from the wall", not DungeonMap.brazier_lit[Vector2i(18, 4)])
	var torch: RefCounted = load("res://scripts/item_stack.gd").of(load("res://data/items/torch.tres"), 1)
	torch.from_wall = true
	party.members[0].hands = [torch, null]
	player.world_click()
	await create_timer(0.8).timeout
	check("floor 1: one fire is not enough", DungeonMap.brazier_lit[Vector2i(18, 4)] and not DungeonMap.open_doors.has(closet))
	player.restore(Vector2i(19, 4), 3)
	player.world_click()
	await create_timer(1.0).timeout
	check("floor 1: both burning open the closet, with its potions, oil and bedroll", DungeonMap.puzzles_done.has("room_7_braziers") and DungeonMap.open_doors.has(closet)
			and ["healing_potion", "oil_flask", "bedroll"].all(func(n): return level.ITEMS.any(func(i): return i.cell == Vector2i(18, 1) and i.def.ends_with(n + ".tres"))))

	# Room 6.
	var guard: Node = dungeon.spawn_monster(load("res://data/monsters/skeleton.tres"), Vector2i(18, 21))
	guard.holds_ground = true
	var west := Vector2i(15, 19)
	var gate := Vector2i(19, 21)
	check("floor 1: room 6 has two ways out, both doors", DungeonMap.area_exits("room_6").size() == 2 and DungeonMap.area_openings("room_6").is_empty())
	dungeon._drive_door(west, true)
	await create_timer(0.9).timeout
	player.restore(west, 3)
	await create_timer(0.1).timeout
	player._try_move(Vector2i(1, 0))
	await create_timer(1.8).timeout
	check("floor 1: stepping into room 6 seals it, the plate's gate too", DungeonMap.is_sealed(west) and DungeonMap.is_sealed(gate) and not DungeonMap.open_doors.has(west) and not DungeonMap.open_doors.has(gate))
	check("floor 1: ...until it is empty", not DungeonMap.puzzles_done.has("room_6_purged"))
	guard.take_hit({"hit": true, "damage": 999, "chance": 100, "crit": false, "by": 0})
	await create_timer(3.2).timeout
	check("floor 1: the last one down, the seals go and a chest comes up with its stone", DungeonMap.puzzles_done.has("room_6_purged") and not DungeonMap.is_sealed(west) and not DungeonMap.is_sealed(gate)
			and dungeon.pile_at(Vector2i(17, 20)).any(func(s): return s.def.source_path().ends_with("ember_stone.tres")))
	party.fight._end()

	# Room 4: the torch still burning, then put away.
	var runes: Dictionary = dungeon.rune_field.runes.room_4
	for step in [[Vector2i(12, 18), 2], [Vector2i(14, 18), 0]]:
		player.restore(step[0], step[1])
		player.world_click()
	await create_timer(1.4).timeout
	check("floor 1: room 4's braziers are out, but a held torch still hides the runes", not DungeonMap.brazier_lit[Vector2i(12, 19)] and not DungeonMap.brazier_lit[Vector2i(14, 17)]
			and dungeon.runes_shown(Vector2i(13, 17), 0) == "")
	party.members[0].hands = [null, null]
	player.restore(Vector2i(13, 17), 0)
	await create_timer(1.5).timeout
	check("floor 1: with no light at all the runes show", dungeon.runes_shown(Vector2i(13, 17), 0) == "room_4")
	player.world_click()
	await create_timer(3.8).timeout
	check("floor 1: ...and a touch opens the way to the corridor", DungeonMap.puzzles_done.has("room_4_runes") and not DungeonMap.is_wall(Vector2i(13, 16)))
	check("floor 1: three puzzles solved, and being locked in is not one of them", events.puzzle_solved.map(func(e): return e[0]) == ["room_7_braziers", "room_6_purged", "room_4_runes"])
	events.puzzle_solved.clear()
	for i in party.members.size():
		party.members[i].hands = keep[i]
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()


## 7d.5b: a fake-out has the whole build-up and bang and no monsters, then relief; it wakes the real one, which gives no warning at all.
func _check_double_tap() -> void:
	const Clues := preload("res://scripts/ambush_clues.gd")
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	party.fight.in_fight = false
	var field: Node = dungeon.ambushes
	var real: Array = DungeonMap.AMBUSHES
	var old_clues: Node = field.clues
	var old_fakes: Node = field.fakes
	var limb := "res://data/monsters/tentacle.tres"
	var fake := {"id": "tap_fake", "triggers": [Vector2i(9, 13)], "fake": "skull", "at": {"cell": Vector2i(9, 13), "side": 0}}
	var second := {"id": "tap_real", "after": "tap_fake", "triggers": [Vector2i(12, 13)], "monsters": [{"beside": "front", "def": limb}, {"beside": "left", "def": limb}, {"beside": "right", "def": limb}],
			"clues": [{"kind": "claws", "cell": SPOT, "side": 2}, {"kind": "scrape"}]}
	DungeonMap.AMBUSHES = [fake, second]
	field.build_clues()
	var fakes: Node = field.fakes
	check("double tap: a fake-out needs no clues, the real one still does", Clues.problem(fake) == "" and Clues.problem(second) == "" and Clues.problem(second.merged({"clues": []}, true)).contains("0 of the 2"))
	check("double tap: a level says so if the data is wrong", Clues.problem(fake.merged({"monsters": [{}]}, true)).contains("with monsters") and Clues.problem(fake.merged({"fake": "cat"}, true)) != ""
			and Clues.problem(fake.merged({"at": {"cell": Vector2i(9, 13), "side": 3}}, true)).contains("no wall") and Clues.problem(second.merged({"after": "nobody"}, true)).contains("not there"))
	var skull: Node3D = fakes.skulls.tap_fake
	var alcove: Dictionary = fakes.niches.tap_fake
	check("double tap: a skull sits in its niche", not skull.visible and alcove.node.skull.visible and dungeon.skull_arch_at(Vector2i(9, 13), 0) == alcove)

	player.restore(Vector2i(11, 13), EAST)
	await create_timer(0.1).timeout
	player._try_move(Vector2i(1, 0))
	check("double tap: the real one sleeps until the fake-out has gone off", DungeonMap.ambush_state(second) == "" and not field.pending() and get_nodes_in_group("monsters").is_empty())
	var banter: Node = get_first_node_in_group("banter")
	var audio: Node = get_first_node_in_group("audio")
	banter.reset_timers()
	banter.said.clear()
	audio.played.clear()
	var survived := []
	var hear := func(id): survived.append(id)
	root.get_node("GameEvents").ambush_survived.connect(hear)
	var xp: int = party.xp
	player.restore(Vector2i(8, 13), EAST)
	await create_timer(0.1).timeout
	player._try_move(Vector2i(1, 0))
	check("double tap: the fake-out has the same build-up", field.pending() and is_equal_approx(field.left, field.cfg.build_up) and audio.played.has("ambush_scrape") and banter.is_quiet())
	await create_timer(2.2).timeout
	check("double tap: ...the same sting and turn, and nobody there", audio.played.has("ambush_sting") and player.facing == 0 and get_nodes_in_group("monsters").is_empty() and not party.fight.in_fight)
	check("double tap: ...it is over at once, and the controls are back", DungeonMap.ambush_state(fake) == "done" and not field.pending() and not player.held)
	check("double tap: the skull is out of its niche", skull.visible and not alcove.node.skull.visible and dungeon.touch_skull(Vector2i(9, 13), 0) == "empty")
	check("double tap: the real one is awake", DungeonMap.ambush_state(second) == "armed")
	await create_timer(1.6).timeout
	var hud: Node = get_first_node_in_group("hud")
	check("double tap: relief: the log says what it was, somebody breathes out, banter is free", hud.lines.any(func(l): return str(l).contains("A skull has fallen from its niche."))
			and banter.said.size() >= 1 and not banter.is_quiet())
	check("double tap: the skull lies on the floor by the wall, its clatter heard", fakes.flying.is_empty() and is_equal_approx(skull.position.y, fakes.SKULL_RADIUS) and audio.played.has("skull_drop")
			and Vector2i(roundi(skull.position.x / DungeonMap.TILE_SIZE), roundi(skull.position.z / DungeonMap.TILE_SIZE)) == Vector2i(9, 13))
	check("double tap: no XP for being fooled", survived.is_empty() and party.xp == xp)

	var data: Dictionary = JSON.parse_string(JSON.stringify(SaveGame.serialize(self)))
	fakes._empty("tap_fake", false)
	skull.visible = false
	DungeonMap.flags.erase("ambush.tap_fake")
	DungeonMap.flags.erase("ambush.tap_real")
	check("double tap: a save between the two loads", SaveGame.apply(self, data) == "")
	await create_timer(0.4).timeout
	check("double tap: ...the skull on the floor, the real one still waiting", skull.visible and not alcove.node.skull.visible and DungeonMap.ambush_state(second) == "armed")

	player.restore(Vector2i(11, 13), EAST)
	await create_timer(0.1).timeout
	audio.played.clear()
	banter.said.clear()
	player._try_move(Vector2i(1, 0))
	var limbs: Array = field.living("tap_real")
	check("double tap: the real one springs on the step, no build-up, no scrape (a corridor has room for two)", limbs.size() == 2 and DungeonMap.ambush_state(second) == "sprung" and field.phase != "build"
			and audio.played.has("ambush_sting") and not audio.played.has("ambush_scrape"))
	check("double tap: ...and the battle cry is the told-you-so (%s)" % str(banter.said), banter.said.size() == 1 and banter.said[0].ends_with("I did say!"))
	for l in limbs:
		l.free()
	await create_timer(0.4).timeout
	check("double tap: the real one pays", survived == ["tap_real"])
	party.fight._end()
	field.look()

	# The other two bangs, and a relief the real one cuts short.
	field.rearm("tap_fake")
	field.rearm("tap_real")
	field.look()
	check("double tap: armed again (the test room), the skull is back and the real one asleep", not skull.visible and DungeonMap.ambush_state(second) == "" and DungeonMap.ambush_state(fake) == "armed")
	fake.fake = "bat"
	field.spring("tap_fake")
	field._burst()
	check("double tap: a bat bursts out", fakes.bat != null and audio.played.has("bat_shriek"))
	check("double tap: ...with its relief to come", not field._relief.is_empty())
	field._release()
	field.spring("tap_real")
	check("double tap: ...which the real one cuts off", field._relief.is_empty())
	for l in field.living("tap_real"):
		l.free()
	field._release()
	await create_timer(1.2).timeout
	check("double tap: ...and the bat is gone", fakes.bat == null and fakes.sprites.is_empty())
	fake.fake = "wall"
	field.rearm("tap_fake")
	field.spring("tap_fake")
	field._burst()
	field._release()
	check("double tap: a plain wall only throws stones", DungeonMap.is_wall(Vector2i(9, 12)))

	root.get_node("GameEvents").ambush_survived.disconnect(hear)
	await create_timer(0.3).timeout
	party.fight._end()
	field._relief = {}
	field._ending = false
	field.look()
	dungeon.alcoves.erase(alcove)
	alcove.node.free()
	dungeon._decor.add_face(dungeon, Vector2i(9, 12), 2)  # The plain wall again.
	fakes.free()
	field.clues.free()
	field.clues = old_clues
	field.fakes = old_fakes
	DungeonMap.AMBUSHES = real
	for f in ["tap_fake", "tap_real"]:
		DungeonMap.flags.erase("ambush." + f)
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	banter.reset_timers()
	player.restore(SPOT, EAST)
	_rest_everyone()
	await create_timer(0.3).timeout


func _check_behaviours() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	player.restore(SPOT, 2)
	await create_timer(0.2).timeout
	var files := Array(DirAccess.get_files_at("res://data/monsters")).filter(func(f): return f.ends_with(".tres"))
	var walker: GDScript = load("res://scripts/monster_behaviours/walker.gd")
	var all_walk := files.size() >= 19
	for f in files:
		var one: Node = dungeon.spawn_monster(load("res://data/monsters/" + f), AHEAD_2)
		var own: String = {"giant_hand.tres": "hand", "tentacle.tres": "rooted", "skullslug.tres": "burrower", "gauntlet.tres": "gauntlet"}.get(f, "")  # The ambush's two (7d.3), and the skull slug.
		var way: GDScript = walker if own == "" else load("res://scripts/monster_behaviours/%s.gd" % own)
		all_walk = all_walk and (one.def.behaviour == null) == (own == "") and one.behaviour.get_script() == way and one.behaviour.mon == one
		one.free()
	check("behaviours: every monster in the game is a walker but the giant hand, the tentacle, the skull slug and the gauntlet (%d kinds)" % files.size(), all_walk)
	var a: Node = _monster("goblin", AHEAD_2)
	var b: Node = _monster("goblin", Vector2i(9, 13))
	a.behaviour.held_back = 2.0
	check("behaviours: each monster has its own, not one a kind", a.behaviour != b.behaviour and b.behaviour.held_back == 0.0)
	dungeon.clear_monsters()

	var in_wall := SPOT + Vector2i(0, 1)
	var def: Resource = load("res://data/monsters/goblin.tres").duplicate()
	def.behaviour = load("res://tests/wall_stub_behaviour.gd")
	def.max_hp = 40
	def.leaves_corpse = false
	def.drop_item = load("res://data/items/stale_bread.tres")
	def.drop_chance = 1.0
	var lying: int = dungeon.items[SPOT].pile.size() if dungeon.items.has(SPOT) else 0
	var hand: Node = dungeon.spawn_monster(def, in_wall)
	hand.behaviour.out = Vector2i(0, -1)
	await create_timer(0.3).timeout
	check("behaviours: a monster in a wall holds the party and takes no floor tile", DungeonMap.is_wall(in_wall) and DungeonMap.occupied.get(in_wall) == hand
			and DungeonMap.occupied.size() == 1 and hand.cell == in_wall and party.is_grabbed() and hand.gripping)
	player._try_move(Vector2i(1, 0))
	check("behaviours: ...the party cannot step away", player.cell == SPOT)
	var fighter = party.members[0]
	for i in 60:
		if hand.hp < hand.max_hp():
			break
		fighter.cooldown_left = 0.0
		party.act(0, 0)
	check("behaviours: ...a swing at the wall reaches it", hand.hp < hand.max_hp())
	hand.take_hit({"hit": true, "damage": 10, "chance": 100, "crit": false, "by": 0})
	check("behaviours: ...hurt enough it lets go, by its own rule", not hand.dying and not party.is_grabbed() and not hand.gripping)
	hand.take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	check("behaviours: ...and killed, its loot falls on the floor in front, not in the wall", hand.dying and not DungeonMap.occupied.has(in_wall)
			and not dungeon.items.has(in_wall) and dungeon.items.has(SPOT) and dungeon.items[SPOT].pile.size() > lying)
	dungeon.take_item(SPOT)
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	player.restore(SPOT, EAST)
	_rest_everyone()


## The Iron Gauntlet: hidden in its tunnel until the party is in line and near, its grab, then its smash, and back into the dark.
func _check_gauntlet() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	party.fight.in_fight = false
	player.restore(SPOT, 2)
	await create_timer(0.25).timeout
	var def: Resource = load("res://data/monsters/gauntlet.tres")
	var all: Array = []
	for list in [def.idle_frames, def.attack_frames, def.hurt_frames, def.shout_frames, def.form_frames, def.grab_frames, def.lash_frames, def.death_frames]:
		all.append_array(Array(list))
	check("gauntlet: a grid of frames, every one of them on the sheet", def.columns() == 10 and def.rows() == 10 and all.max() == def.hframes - 1
			and def.frame_rect(23) == Rect2i(768, 512, 256, 256) and load("res://data/monsters/goblin.tres").rows() == 1)
	var in_wall := SPOT + Vector2i(0, 1)
	var g: Node = dungeon.spawn_monster(def, in_wall)
	g.set_process(false)
	var way = g.behaviour
	var bars: Node = get_first_node_in_group("enemy_bars")
	check("gauntlet: unseen in the dark, and no name bar tells of it", way.lurking and not g.sprite.visible and bars.boss_monster() == null and bars.front_monster() == null and way.holds(false) == "")
	way.tick(0.01)
	check("gauntlet: the party in front of its tunnel: it reaches out", not way.lurking and g.sprite.visible and way.rising > 0.0 and g._one_shot == def.form_frames and bars.boss_monster() == g)
	way.tick(1.0)
	g.attack_cooldown = 0.0
	way.tick(0.01)
	way.tick(1.0)
	var held = way.prey
	check("gauntlet: it takes a front-row hero, squeezed for 4 to 6", held != null and held.slot < 2 and party.stats(held).max_hp - held.hp in [4, 5, 6])
	await process_frame
	await process_frame
	check("gauntlet: ...with an iron fist over the portrait", _party_hud().panels[held.slot].seized.visible and _party_hud().panels[held.slot].seized.texture.resource_path == def.seized_picture)
	g.take_hit({"hit": true, "damage": 13, "chance": 100, "crit": false, "by": 0})
	check("gauntlet: 13 damage and it holds on", way.prey == held)
	g.take_hit({"hit": true, "damage": 1, "chance": 100, "crit": false, "by": 0})
	check("gauntlet: ...the fourteenth opens it", way.prey == null and not party.is_seized(held))
	g.attack_cooldown = 0.0
	way.tick(0.01)
	check("gauntlet: then it rears up to smash instead of grabbing", way.slamming == 0.0 and way.closing < 0.0 and g._one_shot == def.lash_frames)
	var blows: int = g.blows_struck
	g.take_hit({"hit": true, "damage": 1, "chance": 100, "crit": false, "by": 0})
	way.tick(0.5)
	check("gauntlet: ...a blow on the way up does not stop it, and nothing has landed", g._one_shot == def.lash_frames and g.blows_struck == blows)
	_rest_everyone()
	var swung := []
	for i in 40:  # (Each of the two has a roll of their own: in this many smashes both are hit, and nobody behind them.)
		way._landed = false
		way.slamming = 0.8
		way._slam(0.01)
		for m in party.members:
			if m.hp < party.stats(m).max_hp and not swung.has(m.slot):
				swung.append(m.slot)
		_rest_everyone()
	swung.sort()
	check("gauntlet: the smash strikes the front row and nobody else (%s)" % str(swung), swung == [0, 1])
	way.tick(2.0)
	check("gauntlet: ...then it will grab again", way.slamming < 0.0 and not way.slam_next and is_equal_approx(g.attack_cooldown, def.grab_interval))
	player.restore(SPOT + Vector2i(1, 0), 2)
	way.tick(0.01)
	g._one_shot = PackedInt32Array()
	way.tick(4.1)
	check("gauntlet: left alone it pulls back into the dark", way.leaving and way.rising > 0.0)
	way.tick(1.0)
	check("gauntlet: ...and is gone from sight", way.lurking and not g.sprite.visible and way.unseen())
	player.restore(SPOT, 2)
	way.tick(0.01)
	way.tick(1.0)
	party.fight.in_fight = false
	g.take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	check("gauntlet: killed, its own death plays and nobody is held", g.dying and g._one_shot == def.death_frames and way.prey == null and party.held_fast(false) == "")
	g.free()
	DungeonMap.occupied.clear()
	_rest_everyone()
	party.fight.in_fight = false


## The ambush's two monsters (7d.3): the giant hand's grab, its limit and its letting go, and tentacles that root the party.
func _check_limbs() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	party.fight.in_fight = false
	player.restore(SPOT, 2)
	await create_timer(0.25).timeout
	var bus: Node = root.get_node("GameEvents")
	var news := []
	var on_seized := func(hero: int, _m: Node): news.append(hero)
	var on_let_go := func(_hero: int, reason: String): news.append(reason)
	bus.hero_seized.connect(on_seized)
	bus.hero_let_go.connect(on_let_go)
	var in_wall := SPOT + Vector2i(0, 1)
	var hand: Node = dungeon.spawn_monster(load("res://data/monsters/giant_hand.tres"), in_wall)
	var way = hand.behaviour
	check("hand: in its wall, facing the party, 36 HP, nothing in its fist yet", DungeonMap.occupied.get(in_wall) == hand and hand.max_hp() == 36
			and way.out == Vector2i(0, -1) and way.prey == null and hand.position.z < DungeonMap.cell_to_world(in_wall).z - 1.0)
	hand.set_process(false)  # (Its clock is run by hand from here.)
	hand.attack_cooldown = 0.01
	way.tick(0.02)
	check("hand: it closes first", way.prey == null and way.closing > 0.0)
	way.tick(1.0)
	var held = way.prey
	check("hand: ...on one living front-row hero, squeezed at once for 3", held != null and held.slot < 2 and party.is_seized(held) and news == [held.hero_index]
			and held.hp == party.stats(held).max_hp - 3 and party.fight.in_fight and is_equal_approx(hand.attack_cooldown, 1.5))
	var other = party.members[1 - held.slot]
	held.cooldown_left = 0.0
	held.hands[1] = null
	party.act(held.slot, 1)
	check("hand: who is held cannot swing, cast, use a potion, eat or change places", held.cooldown_left == 0.0 and party.cast_refusal(held.slot, party.ABILITY_HAND) != ""
			and not party.use_item(held.slot, load("res://data/items/healing_potion.tres")).used and not party.eat(held.slot, load("res://data/items/stale_bread.tres")).used
			and not party.swap_positions(held.slot, 2) and party.dodge_chance(held) == 0.0)
	await process_frame
	await process_frame
	check("hand: ...and the fist lies over that portrait alone", _party_hud().panels[held.slot].seized.visible and not _party_hud().panels[other.slot].seized.visible)
	player._try_move(Vector2i(1, 0))
	player._turn(1)
	check("hand: the party can neither step nor turn while it holds somebody", player.cell == SPOT and player.facing == 2)
	for i in 60:
		if hand.hp < 36:
			break
		other.cooldown_left = 0.0
		party.act(other.slot, 0)
	check("hand: another hero reaches it with a sword", hand.hp < 36)
	var mage = party.members.filter(func(m): return m.class_id() == "mage")[0]
	var book: int = 0 if mage.hands[0] != null and mage.hands[0].def.spells.size() > 0 else 1
	mage.mana = 20.0
	mage.cooldown_left = 0.0
	var before: int = hand.hp
	check("hand: Hold Monster on it costs nothing and says why", not party.cast(mage.slot, book, load("res://data/spells/hold_monster.tres")) and mage.mana >= 20.0
			and mage.cooldown_left == 0.0 and not hand.has_status("held") and hud_text("part of the wall"))
	check("hand: ...a missile does reach it", party.cast(mage.slot, book, load("res://data/spells/magic_missile.tres")) and (hand.hp < before or not party.is_seized(held)))
	check("hand: no flinch, no shock, no trap, no oil", not hand.flinch(SPOT) and not hand.lose_blow() and hand.try_status(load("res://data/statuses/doused.tres"), 5.0).outcome == "immune")

	hand.hp = 36
	if way.prey == null:
		hand.attack_cooldown = 0.0
		way.tick(0.01)
		way.tick(1.0)
	held = way.prey
	way.grip_damage = 0
	hand.take_hit({"hit": true, "damage": 9, "chance": 100, "crit": false, "by": 0})
	check("hand: 9 damage since the grab and it holds on", way.prey == held and party.is_seized(held))
	news.clear()
	hand.take_hit({"hit": true, "damage": 1, "chance": 100, "crit": false, "by": 0})
	check("hand: ...the tenth makes it let go, for 2 seconds", way.prey == null and not party.is_seized(held) and news == ["broken"] and is_equal_approx(hand.attack_cooldown, 2.0))
	player._try_move(Vector2i(1, 0))
	check("hand: ...and the party may step again", player.cell == SPOT + Vector2i(1, 0))
	hand.attack_cooldown = 0.0
	way.tick(0.1)
	check("hand: it reaches only the tile in front of its wall", way.prey == null and way.closing < 0.0)
	await create_timer(0.25).timeout
	player.restore(SPOT, 2)
	hand.attack_cooldown = 0.0
	way.tick(0.01)
	way.tick(1.0)
	check("hand: it takes the other front-row hero next", way.prey != null and way.prey != held)
	var before_alone: Array = party.members.map(func(m): return m.hp)
	for m in party.members:
		if m != way.prey:
			m.hp = 0
	check("hand: the last one standing can still fight in its fist", party.is_seized(way.prey) and not party.is_pinned(way.prey))
	for i in party.members.size():
		party.members[i].hp = before_alone[i]
	check("hand: ...but not while another lives", party.is_pinned(way.prey))

	# "Grab hold" (7d.4): an ambush's hand keeps the party there even with nobody in its fist.
	var true_ambushes: Array = DungeonMap.AMBUSHES
	DungeonMap.AMBUSHES = [{"id": "grip", "triggers": [], "lock": "grab", "monsters": []}]
	hand.ambush = "grip"
	way._open("broken")
	player._try_move(Vector2i(1, 0))
	player._turn(1)
	check("lock: grab hold: no step and no turn between two grabs either", way.prey == null and player.cell == SPOT and player.facing == 2 and party.held_fast(true) == "You are held fast!")
	var fighting: bool = party.fight.in_fight
	party.fight.in_fight = false
	check("lock: ...and no camp, by bedroll, coal or fire (%s)" % party.camp_refusal(), party.camp_refusal() == "Not with that grip on the party."
			and preload("res://scripts/camp_zone.gd").refusal(self) == party.camp_refusal())
	party.fight.in_fight = fighting
	hand.ambush = ""
	DungeonMap.AMBUSHES = true_ambushes
	hand.attack_cooldown = 0.0
	way.tick(0.01)
	way.tick(1.0)

	held = way.prey
	for i in 30:
		way._squeeze(party, false)
	check("hand: a hero with half their HP or more when it closed is never squeezed below 1", held.hp == 1 and held.is_alive())
	way._open("broken")
	for m in party.members:
		m.hp = maxi(1, party.stats(m).max_hp / 2 - 1)
	hand.attack_cooldown = 0.0
	way.tick(0.01)
	way.tick(1.0)
	held = way.prey
	news.clear()
	for i in 30:
		if held.is_alive():
			way._squeeze(party, false)
	way.tick(0.01)
	check("hand: ...one grabbed below half can die in it, and then it opens", not held.is_alive() and way.prey == null and held.seized_by == null and news == ["gone"])
	_rest_everyone()
	held.hp = party.stats(held).max_hp
	hand.attack_cooldown = 0.0
	way.tick(0.01)
	way.tick(1.0)
	held = way.prey
	news.clear()
	party._ignite(held)
	check("hand: a hero who flies into a rage tears free", not party.is_seized(held) and news == ["rage"])
	way.tick(0.01)
	held.raging_left = 0.0
	hand.attack_cooldown = 0.0
	way.tick(0.01)
	way.tick(1.0)
	held = way.prey
	var saved: Dictionary = JSON.parse_string(JSON.stringify(hand.save_state()))
	news.clear()
	hand.take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	check("hand: its death lets go, and its wall tile is a plain wall again", hand.dying and not party.is_seized(held) and news == ["dead"] and not DungeonMap.occupied.has(in_wall))
	dungeon.clear_monsters()
	hand = dungeon.spawn_monster(load(saved.def), Vector2i(int(saved.cell[0]), int(saved.cell[1])), int(saved.hp), float(saved.attack_cooldown))
	hand.load_state(saved)
	check("hand: a save made in its grip loads with the hand in its wall and nobody held", hand.cell == in_wall and hand.behaviour.prey == null and hand.behaviour.out == Vector2i(0, -1))
	hand.behaviour.prey = party.members[0]
	party.members[0].seized_by = hand
	dungeon.clear_monsters()
	await process_frame
	check("hand: cleared away, it holds nobody", not party.is_seized(party.members[0]) and party.members[0].seized_by == null)
	bus.hero_seized.disconnect(on_seized)
	bus.hero_let_go.disconnect(on_let_go)

	# The tentacles, come up by an ambush with no wall and no tiles of its own.
	var open := Vector2i(-1, -1)
	for z in DungeonMap.MAP.size():
		for x in DungeonMap.MAP[z].size():
			var c := Vector2i(x, z)
			if open.x < 0 and [Vector2i.ZERO, Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -2)].all(func(d): return not DungeonMap.is_blocked(c + d) and not DungeonMap.is_door(c + d) and not DungeonMap.is_stairs(c + d)):
				open = c
	DungeonMap.occupied.clear()
	var real: Array = DungeonMap.AMBUSHES
	var t := "res://data/monsters/tentacle.tres"
	DungeonMap.AMBUSHES = [{"id": "limbs", "triggers": [open], "build_up": 0.0, "snap": false, "monsters": [{"beside": "front", "def": t}, {"beside": "left", "def": t}, {"beside": "right", "def": t}]}]
	player.restore(open, EAST)
	party.fight.in_fight = false
	dungeon.ambushes.spring("limbs")
	var limbs: Array = dungeon.ambushes.living("limbs")
	var stand: Array = limbs.map(func(l): return party.side_of(l.cell))
	check("tentacles: three come up, in front, left and right of the party", stand == ["front", "left", "right"] and limbs.all(func(l): return l.max_hp() == 12 and l.def.tier == 1))
	for l in limbs:
		l.set_process(false)
	player._try_move(Vector2i(-1, 0))
	check("tentacles: the party cannot step away", player.cell == open)
	player._turn(1)
	player._turn(-1)
	check("tentacles: ...but it can turn", player.facing == EAST and player.cell == open)
	var home: Array = limbs.map(func(l): return l.cell)
	for i in 5:
		for l in limbs:
			l._on_tick()
			l.flinch(open)
	check("tentacles: nothing moves them, not even a flinch", limbs.map(func(l): return l.cell) == home)
	for l in limbs:
		l.add_status(load("res://data/statuses/held.tres"), 5.0, -1, true)
	player._try_move(Vector2i(-1, 0))
	check("tentacles: with all three held the party can step", player.cell == open + Vector2i(-1, 0))
	await create_timer(0.25).timeout
	player.restore(open, EAST)
	limbs[0].remove_status("held", false)
	player._try_move(Vector2i(-1, 0))
	var one_holds: bool = player.cell == open
	limbs[0].take_hit({"hit": true, "damage": 99, "chance": 100, "crit": false, "by": 0})
	player._try_move(Vector2i(-1, 0))
	check("tentacles: one free one is enough to root the party, until it is dead", one_holds and player.cell == open + Vector2i(-1, 0))
	await create_timer(0.25).timeout
	DungeonMap.AMBUSHES = real
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	party.fight.in_fight = false
	player.restore(SPOT, EAST)
	_rest_everyone()


## An ambush's clues (7d.5): two at least and one for the dark, marks that go with their wall, a glow that dies when it springs, a scrape
## within 2 tiles no more than once in 20 seconds.
func _check_clues() -> void:
	var Clues := preload("res://scripts/ambush_clues.gd")
	var field: Node = dungeon.ambushes
	var real: Array = DungeonMap.AMBUSHES
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	party.fight.in_fight = false
	var north := {"cell": SPOT, "side": 2}
	var claws := {"kind": "claws"}.merged(north)
	var mortar := {"kind": "mortar"}.merged(north)
	var drag := {"kind": "drag", "cell": SPOT, "axis": "x"}
	var one := {"id": "clued", "triggers": [SPOT], "monsters": [], "clues": [claws, drag]}
	check("clues: two that both need a light are not fair", Clues.problem(one).contains("in the dark"))
	one.clues = [mortar]
	check("clues: nor is a single one", Clues.problem(one).contains("1 of the 2"))
	one.clues = [claws, {"kind": "scrape"}]
	check("clues: nor one on a wall that is not there", Clues.problem({"id": "x", "clues": [{"kind": "claws", "cell": SPOT, "side": 3}, mortar]}).contains("no wall"))
	check("clues: a mark and one for the dark are", Clues.problem(one) == "")
	check("clues: the Gauntlet's, which spring at any time, need none", Clues.problem({"id": "x", "anytime": true}) == "")
	one.clues = [claws, mortar, drag, {"kind": "bones"}.merged(north), {"kind": "scrape"}]
	DungeonMap.AMBUSHES = [one]
	var before: Node = field.clues
	var fakes_before: Node = field.fakes
	player.restore(SPOT + Vector2i(4, 0), EAST)
	field.build_clues()
	var marks: Node = field.clues
	check("clues: four marks in the level, all showing while it waits", marks.shown.size() == 4 and marks.shown.all(func(s): return s.node.visible))
	check("clues: the marks take the light, the glow does not need it", marks.shown.all(func(s): return (s.node is Sprite3D and not s.node.shaded) == (s.clue.kind == "mortar")))
	var audio: Node = get_first_node_in_group("audio")
	field._scrape_left = 0.0
	audio.played.clear()
	field._scrape()
	check("clues: nothing is heard 4 tiles away", not audio.played.has("ambush_scrape"))
	player.restore(SPOT + Vector2i(2, 0), EAST)
	field._scrape()
	check("clues: 2 tiles away something scrapes", audio.played.count("ambush_scrape") == 1 and field._scrape_left == 20.0)
	field._scrape()
	field._scrape_left = 0.5
	field._scrape()
	check("clues: ...at most once in 20 seconds", audio.played.count("ambush_scrape") == 1)
	field._scrape_left = 0.0
	DungeonMap.set_flag("ambush.clued", "done")
	field._scrape()
	marks.sync()
	check("clues: once it is over there is no scrape and no glow, but the marks stay", audio.played.count("ambush_scrape") == 1
			and marks.shown.all(func(s): return s.node.visible == (s.clue.kind != "mortar")))
	marks.free()
	field.fakes.free()
	field.fakes = fakes_before
	field.clues = before
	DungeonMap.flags.erase("ambush.clued")
	DungeonMap.AMBUSHES = real
	player.restore(SPOT, EAST)


## The skull slug (data/monsters/skullslug.tres, burrower.gd): it waits in its hole, bursts out at two tiles or when hurt, its skull turns
## weapons that do not crush, and every third blow is its tail, on both heroes in front.
func _check_skullslug() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	party.god_mode = false
	party.fight.in_fight = false
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var def: Resource = load("res://data/monsters/skullslug.tres")
	check("skull slug: tier 3, 46 HP, damage 5-10, slow, its skull worth 2, and all its animations, the tail landing on the bite's position",
			def.tier == 3 and def.max_hp == 46 and def.damage_min == 5 and def.damage_max == 10 and def.step_interval >= 2.0 and def.armour == 2
			and def.form_frames.size() == 17 and def.death_frames.size() == 67 and def.death_hit_frame == 17 and def.shout_frames.size() == 15 and def.walk_frames.size() == 8
			and def.attack_hit_frame < def.attack_frames.size() and def.attack_hit_frame < def.lash_frames.size() and def.sheet.get_width() == def.hframes * 128)
	var s: Node = _monster("skullslug", SPOT + Vector2i(3, 0))
	s._process(0.05)
	s._process(3.0)
	check("skull slug: three tiles away it stays in its hole", s.behaviour.burrowed and s.sprite.frame == def.form_frames[0] and s.cell == SPOT + Vector2i(3, 0)
			and not party.fight.in_fight and not s.behaviour.moves())
	s.take_hit({"hit": true, "damage": 4, "crit": false})
	s._process(0.05)
	check("skull slug: hurt, it bursts out", not s.behaviour.burrowed and s._one_shot == def.form_frames and s.behaviour.moves())
	s.free()
	s = _monster("skullslug", AHEAD_2)
	s._process(0.05)
	var risen: bool = not s.behaviour.burrowed
	check("skull slug: two tiles away it bursts out, and it neither moves nor strikes until it is up", risen and s.move_wait > 1.0 and s.attack_cooldown > 1.0 and party.fight.in_fight)
	s.move_wait = 0.0
	s._on_tick()
	check("skull slug: then it roars down the line", s._one_shot == def.shout_frames and s.behaviour.shout_wait == def.shout_interval)
	var hud_lines: Array = get_first_node_in_group("hud").lines
	var said := func(text: String) -> int: return hud_lines.filter(func(l): return str(l).contains(text)).size()
	s.hp = 46
	s.take_hit({"hit": true, "damage": 8, "crit": false, "blood": "cut"})
	s.take_hit({"hit": true, "damage": 2, "crit": false, "blood": ""})
	check("skull slug: a blade's 8 does 6 and a fist's 2 does 1, told once", s.hp == 39 and said.call("The skull turns some of the blow.") == 1)
	s.take_hit({"hit": true, "damage": 8, "crit": false, "blood": "crush"})
	s.take_hit({"hit": true, "damage": 5, "crit": false})
	check("skull slug: a mace's 8 and a spell's 5 do all of it", s.hp == 26 and said.call("The skull cracks under the blow.") == 1)
	s.free()
	s = _monster("skullslug", AHEAD_1)
	s.behaviour.burrowed = false
	var struck := []
	var on_hit := func(slot, _amount): struck.append(slot)
	party.hero_hit.connect(on_hit)
	CombatRules.seed_rng(5)
	for i in 2:
		s.behaviour._begin_swing()
		s.behaviour._attack()
	var bites: bool = struck.size() == 2 and s._one_shot == def.attack_frames
	struck.clear()
	s.behaviour._begin_swing()
	var tail: bool = s._one_shot == def.lash_frames
	s.behaviour._attack()
	struck.sort()
	check("skull slug: two bites on one hero each, then the tail on both in front", bites and tail and struck == [0, 1] and s.blows_struck == 3)
	_rest_everyone()
	var most := 0
	for i in 40:
		var before: Array = party.members.map(func(m): return m.hp)
		party.take_sweep_from(s, def.lash_share)
		for k in before.size():
			most = maxi(most, before[k] - party.members[k].hp)
		_rest_everyone()
	check("skull slug: the tail does 60%% of its damage (%d at most, a crit)" % most, most > 0 and most <= 9)
	party.hero_hit.disconnect(on_hit)
	var audio: Node = get_first_node_in_group("audio")
	audio.played.clear()
	s.take_hit({"hit": true, "damage": 500, "crit": false})
	await create_timer(1.0).timeout
	var early: bool = audio.played.has("rumble")
	await create_timer(0.8).timeout
	check("skull slug: dying, it spews acid first, then crashes down with a thud, its tile free at once", s.dying and not early and audio.played.has("rumble")
			and not DungeonMap.occupied.has(AHEAD_1) and def.death_frames.has(s.sprite.frame))
	s.set_light(Color(0.1, 0.1, 0.1))
	check("skull slug: its acid glows: a green light, and the dying beast is lit by it in the dark", s._light == Color(1, 1, 1)
			and s.get_children().any(func(n): return n is OmniLight3D and n.light_energy > 1.0 and not n.is_in_group("sprite_lights")))
	s.free()
	party.fight.in_fight = false
	CombatRules.rng().state = dice_state


func _party_hud() -> Node:
	return get_first_node_in_group("party_hud")


func hud_text(part: String) -> bool:
	return get_first_node_in_group("hud").lines.any(func(l): return str(l).contains(part))


## Blood on hits: a cut (ItemDef.blood) on a monster that bleeds (MonsterDef.bleeds) marks the floor and the nearest wall, bigger with a
## pool on a crit or a kill; a crushing blow splashes the view (smaller with Reduce flashing) and blinks off; bloodless monsters, fists,
## torches and spells draw none.
func _check_blood() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var bleeders := ["goblin", "halberdier", "red_shaman", "knight", "troll", "plague_rat", "spider", "horror", "warden"]
	var dry := ["skullslug", "skeleton", "skeleton_guard", "slime", "slime_acid", "swarm_slime", "swarm_ooze", "swarm_megaslimezoid", "swarm_gloopocalypse", "zombie"]
	check("blood: the living bleed, the bones, slimes and the zombie don't",
			bleeders.all(func(n): return load("res://data/monsters/%s.tres" % n).bleeds) and dry.all(func(n): return not load("res://data/monsters/%s.tres" % n).bleeds))
	var cuts := ["short_sword", "long_sword", "azure_brand", "dagger", "darts", "arrow"]
	var crushes := ["mace", "war_hammer", "stone", "flail"]
	check("blood: blades, arrows and darts cut; the mace, hammer, flail and stones crush; a torch, the bow and the sling draw none themselves",
			cuts.all(func(n): return load("res://data/items/%s.tres" % n).blood == "cut") and crushes.all(func(n): return load("res://data/items/%s.tres" % n).blood == "crush")
			and ["torch", "bow", "slingshot", "shield"].all(func(n): return load("res://data/items/%s.tres" % n).blood == ""))
	var marks: Node = get_first_node_in_group("blood_marks")
	var splash: Node = get_first_node_in_group("blood_splash")
	check("blood: the marks node and the view splash are there", marks != null and splash != null)
	if marks == null or splash == null:
		return
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var kept_hand = fighter.hands[0]
	var swing := func(target: Node) -> bool:  # Swing until a blow lands.
		for i in 60:
			fighter.cooldown_left = 0.0
			var before: int = target.hp
			party._melee(fighter, 0)
			if target.hp < before:
				return true
		return false
	# A cut on a goblin in the corridor: the floor under it and a wall beside it (open floor behind it).
	fighter.hands[0] = ItemStack.of(load("res://data/items/long_sword.tres"), 1)
	var goblin: Node = _monster("goblin", AHEAD_1, 500)
	var n0: int = marks.marks.size()
	var hit: bool = swing.call(goblin)
	var fresh: Array = marks.marks.slice(n0)
	check("blood: a sword cut marks the floor under the goblin and the wall beside it (%s)" % [fresh.map(func(e): return e.kind)],
			hit and fresh.any(func(e): return e.kind == "floor" and e.cell == AHEAD_1)
			and fresh.any(func(e): return e.kind == "wall" and DungeonMap.is_wall(e.cell) and (e.cell - AHEAD_1).length() == 1))
	var crit_hit: bool = hit and fresh.any(func(e): return e.kind == "floor" and is_equal_approx(e.decal.size.x, marks.cfg.blood_big_size))
	check("blood: a plain cut leaves no pool", crit_hit or not fresh.any(func(e): return e.kind == "pool"))
	var behind_ok := false  # A floor tile with a wall east and floor west: struck from the west, the blood flies onto the east wall.
	var open_ok := true     # A floor tile with no wall on any side: no wall mark.
	for y in DungeonMap.MAP.size():
		for x in DungeonMap.MAP[y].size():
			var c := Vector2i(x, y)
			if DungeonMap.is_wall(c) or DungeonMap.is_door(c):
				continue
			if not behind_ok and DungeonMap.is_wall(c + Vector2i(1, 0)) and not DungeonMap.is_wall(c - Vector2i(1, 0)):
				behind_ok = marks.wall_side(c, c - Vector2i(1, 0)) == Vector2i(1, 0)
			if [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)].all(func(d): return not DungeonMap.is_wall(c + d)):
				open_ok = open_ok and marks.wall_side(c, c - Vector2i(1, 0)) == Vector2i.ZERO
	check("blood: the wall behind the monster, away from the party, comes first; open floor all round marks no wall", behind_ok and open_ok)
	n0 = marks.marks.size()
	goblin.take_hit({"hit": true, "damage": 2, "chance": 100, "crit": true, "by": fighter.hero_index, "blood": "cut"})
	fresh = marks.marks.slice(n0)
	check("blood: a crit leaves a bigger splat and a pool", fresh.any(func(e): return e.kind == "pool")
			and fresh.any(func(e): return e.kind == "floor" and is_equal_approx(e.decal.size.x, marks.cfg.blood_big_size)))
	n0 = marks.marks.size()
	goblin.take_hit({"hit": true, "damage": 9999, "chance": 100, "by": fighter.hero_index, "blood": "cut"})
	check("blood: a kill leaves a pool", marks.marks.slice(n0).any(func(e): return e.kind == "pool"))
	await create_timer(0.1).timeout
	# Bloodless: a skeleton cut, fists, a torch and a spell draw nothing.
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	var skeleton: Node = _monster("skeleton", AHEAD_1, 500)
	n0 = marks.marks.size()
	hit = swing.call(skeleton)
	check("blood: a cut on a skeleton draws none", hit and marks.marks.size() == n0)
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	goblin = _monster("goblin", AHEAD_1, 500)
	fighter.hands[0] = null
	var shield_kept = fighter.hands[1]
	fighter.hands[1] = null
	n0 = marks.marks.size()
	hit = swing.call(goblin)
	check("blood: fists draw none", hit and marks.marks.size() == n0 and not splash.showing)
	fighter.hands[0] = ItemStack.of(load("res://data/items/torch.tres"), 1)
	hit = swing.call(goblin)
	check("blood: a torch draws none", hit and marks.marks.size() == n0 and not splash.showing)
	goblin.take_hit({"hit": true, "damage": 2, "chance": 100, "crit": true, "by": fighter.hero_index, "fire": true})
	check("blood: a spell's hit (no blood kind) draws none", marks.marks.size() == n0 and not splash.showing)
	# A crushing blow: the view splash, which plays, holds and blinks off; smaller with Reduce flashing.
	var calm: bool = Settings.reduce_flashing
	Settings.reduce_flashing = false
	fighter.hands[0] = ItemStack.of(load("res://data/items/mace.tres"), 1)
	hit = swing.call(goblin)
	check("blood: a mace blow splashes the view with the full sheet and leaves no floor mark",
			hit and splash.showing and splash.sheet_used == splash.SHEET and marks.marks.size() == n0)
	var frames: int = splash._frames
	await create_timer(frames / splash._fps + 0.1).timeout
	check("blood: the splash holds its last frame a moment", splash.showing and splash.sprite.frame == frames - 1)
	var blinked := false
	for i in 40:
		await process_frame
		if splash.showing and not splash.sprite.visible:
			blinked = true
		if not splash.showing:
			break
	await create_timer(1.0).timeout
	check("blood: then it blinks off in steps and is gone", blinked and not splash.showing and not splash.sprite.visible)
	Settings.reduce_flashing = true
	goblin.take_hit({"hit": true, "damage": 1, "chance": 100, "by": fighter.hero_index, "blood": "crush"})
	check("blood: with Reduce flashing the splash is the smaller sheet", splash.showing and splash.sheet_used == splash.SMALL_SHEET)
	Settings.reduce_flashing = calm
	splash.clear()
	var skel2: Node = _monster("skeleton", AHEAD_2, 500)
	skel2.take_hit({"hit": true, "damage": 1, "chance": 100, "by": fighter.hero_index, "blood": "crush"})
	check("blood: a crushing blow on a skeleton splashes nothing", not splash.showing)
	# The marks are capped, oldest first.
	for i in 60:
		marks.cut(AHEAD_1, SPOT, i % 5 == 0)
	check("blood: no more than blood_max_marks marks at once (%d)" % marks.marks.size(), marks.marks.size() <= marks.cfg.blood_max_marks)
	fighter.hands[0] = kept_hand
	fighter.hands[1] = shield_kept
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()


## The message log can be scrolled back through: it takes the mouse, shows a bar once it overflows, keeps 200 lines, and a new line does not
## pull a reader who has scrolled up back down.
func _check_log_scroll() -> void:
	var hud: Node = get_first_node_in_group("hud")
	for i in 230:
		hud.show_message("Scroll test line %d." % i)
	await create_timer(0.3).timeout
	var bar: VScrollBar = hud.log_text.get_v_scroll_bar()
	check("log: it keeps the last 200 lines and takes the mouse so it can be scrolled", hud.lines.size() == 200 and hud.log_text.mouse_filter == Control.MOUSE_FILTER_STOP)
	check("log: its scroll bar shows (not hidden) once the text overflows", bar.visible and bar.modulate.a > 0.9 and bar.max_value > bar.page)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	var before: float = bar.value
	hud.log_text.gui_input.emit(wheel)
	check("log: a wheel tick up scrolls two lines back", is_equal_approx(before - bar.value, hud.WHEEL_STEP))
	var kept: float = bar.value
	hud.show_message("A new line while reading old ones.")
	await create_timer(0.3).timeout
	check("log: a new line does not pull a scrolled-back reader down", is_equal_approx(bar.value, kept))
	bar.value = bar.max_value
	hud.show_message("And one at the bottom.")
	await create_timer(0.3).timeout
	check("log: at the bottom the newest line is followed", bar.value >= bar.max_value - bar.page - 2.0)


## Legendaries never add colours (docs/art_style.md): the Azure Brand's art is plain palette greys, and its blue is a run-time tint on its icons
## and a soft pale light from the item on the floor (ItemDef.glow_tint, glow_light_*).
func _check_item_glow() -> void:
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	var palette = JSON.parse_string(FileAccess.get_file_as_string("res://tools/art/palette.json"))
	var names := []
	var allowed := {}
	for c in palette.colors:
		names.append(str(c.name))
		allowed[Color(str(c.hex)).to_html(false)] = true
	check("glow: the palette has no arcane_* (blue) colours, and mustard stays (%d colours)" % names.size(), not names.any(func(n): return n.begins_with("arcane")) and names.has("mustard_500") and names.size() == 33)
	var def: Resource = load("res://data/items/azure_brand.tres")
	var clean := true
	var bluish := 0
	for tex in [def.icon, def.floor_icon, def.hud_icon]:
		var img: Image = tex.get_image()
		for y in img.get_height():
			for x in img.get_width():
				var c: Color = img.get_pixel(x, y)
				if c.a > 0.5:
					clean = clean and allowed.has(c.to_html(false))
					if c.b8 >= c.r8 + 25 and c.b8 >= c.g8 - 20:
						bluish += 1
	check("glow: the Azure Brand's three pictures use only palette colours and have no blue pixel in them (%d)" % bluish, clean and bluish == 0)
	var tinted: Texture2D = def.hud_texture()
	var timg: Image = tinted.get_image()
	var blue_sum := 0.0
	var red_sum := 0.0
	for y in timg.get_height():
		for x in timg.get_width():
			var c: Color = timg.get_pixel(x, y)
			if c.a > 0.5:
				blue_sum += c.b
				red_sum += c.r
	check("glow: its hand and inventory icons are tinted pale blue at run time (a copy, the file untouched), a plain item's are the art itself",
			tinted != def.hud_icon and blue_sum > red_sum * 1.2 and def.shown_icon() != def.icon and def.shown_icon() == def.shown_icon()
			and load("res://data/items/torch.tres").shown_icon() == load("res://data/items/torch.tres").icon)
	dungeon.set_pile(AHEAD_1, [])
	dungeon.place_item(AHEAD_1, ItemStack.of(def, 1))
	var sprite: Node3D = dungeon.items[AHEAD_1].sprite
	var light: Node = sprite.get_node_or_null("GlowLight")
	check("glow: lying on the floor it carries a soft pale blue light in sprite_lights", light is OmniLight3D and light.is_in_group("sprite_lights") and light.light_energy > 0.0
			and light.light_color.b > light.light_color.r)
	await create_timer(0.3).timeout
	check("glow: its floor sprite is tinted blue (the lighting times its tint)", sprite.modulate.b > sprite.modulate.r)
	dungeon.place_item(AHEAD_1, ItemStack.of(load("res://data/items/bread.tres") if ResourceLoader.exists("res://data/items/bread.tres") else load("res://data/items/stale_bread.tres"), 1))
	check("glow: a plain item on top of it hides the glow", dungeon.items[AHEAD_1].sprite.get_node_or_null("GlowLight") == null)
	dungeon.set_pile(AHEAD_1, [])


## Hover text (Godot's own tooltip) uses the project theme data/ui_theme.tres: 8 px text in the game's font, in a dark box with a rust edge.
func _check_tooltip_theme() -> void:
	var theme: Theme = ThemeDB.get_project_theme()
	var box = theme.get_stylebox("panel", "TooltipPanel") if theme != null else null
	check("tooltip: hover text is 8 px in the game's own palette-coloured box (theme data/ui_theme.tres)",
			theme != null and theme.get_font_size("font_size", "TooltipLabel") == 8 and box is StyleBoxFlat and box.border_width_left == 2
			and box.bg_color.is_equal_approx(Color("14131b")) and box.border_color.is_equal_approx(Color("7c4426"))
			and theme.get_color("font_color", "TooltipLabel").is_equal_approx(Color("c9c0a4")))


## The Horned Knight (data/monsters/knight.tres): a slow, heavily armoured tier 2 melee monster with a greatsword chop.
func _check_knight() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var def: Resource = load("res://data/monsters/knight.tres")
	var guard: Resource = load("res://data/monsters/skeleton_guard.tres")
	check("knight: tier 2, 32 HP, defence 5, slower than the skeleton guard, melee only, with idle, attack, walk and hurt frames and a hit frame inside the attack",
			def.tier == 2 and def.max_hp == 32 and def.defence == 5 and def.step_interval > guard.step_interval and def.attack_interval > guard.attack_interval and def.ranged_range == 0
			and def.hframes == 24 and def.idle_frames.size() > 0 and def.walk_frames.size() == 8 and def.hurt_frames.size() == 4 and def.attack_frames.size() == 7
			and def.attack_hit_frame >= 0 and def.attack_hit_frame < def.attack_frames.size())
	var knight: Node = _monster("knight", AHEAD_1)
	check("knight: next to the party it can strike", knight._can_strike())
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()


## The Bone Spider (data/monsters/spider.tres): a fast tier 2 biter whose venom is the food sickness.
func _check_spider() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var def: Resource = load("res://data/monsters/spider.tres")
	var skeleton: Resource = load("res://data/monsters/skeleton.tres")
	check("spider: tier 2, 14 HP, quicker than a skeleton, a venomous bite (sickness 25%), melee only, with idle, attack, walk and hurt frames and a hit frame inside the attack",
			def.tier == 2 and def.max_hp == 14 and def.step_interval < skeleton.step_interval and def.attack_interval < skeleton.attack_interval and is_equal_approx(def.sick_chance, 0.25)
			and def.ranged_range == 0 and def.hframes == 21 and def.idle_frames.size() > 0 and def.walk_frames.size() == 8 and def.hurt_frames.size() == 2 and def.attack_frames.size() == 6
			and def.attack_hit_frame >= 0 and def.attack_hit_frame < def.attack_frames.size())
	var spider: Node = _monster("spider", AHEAD_1)
	check("spider: next to the party it can strike", spider._can_strike())
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()

	# The web: a clear line 2 to 4 tiles away, a web ready; it pins the party (turning free, stepping not) for 3 seconds.
	check("spider: it has a web (range 4, 3 s) with its flying art, its sound and the overlay picture all present",
			def.web_range == 4 and is_equal_approx(def.web_seconds, 3.0) and ResourceLoader.exists("res://art/spells/%s/bolt_sheet.png" % def.web_effect)
			and FileAccess.file_exists("res://audio/sfx/%s.wav" % def.web_sound) and FileAccess.file_exists("res://audio/sfx/web_stick.wav") and ResourceLoader.exists("res://art/ui/web_net.png"))
	var web_spider: Node = _monster("spider", Vector2i(9, 13))
	var can_at := func(c: Vector2i) -> bool:
		web_spider.cell = c
		return web_spider.behaviour._can_web()
	check("spider: three tiles away on its row it may web; next to the party, off the line or five tiles away it may not",
			can_at.call(Vector2i(9, 13)) and not can_at.call(AHEAD_1) and not can_at.call(Vector2i(8, 11)) and not can_at.call(Vector2i(11, 13)))
	web_spider.cell = Vector2i(9, 13)
	web_spider.behaviour.web_wait = 5.0
	var cooling: bool = not web_spider.behaviour._can_web()
	web_spider.behaviour.web_wait = 0.0
	party.webbed_left = 1.0
	var already: bool = not web_spider.behaviour._can_web()
	party.webbed_left = 0.0
	check("spider: not while its web is cooling, and not on a party already stuck in one", cooling and already and web_spider.behaviour._can_web())
	var bus: Node = root.get_node("GameEvents")
	var webbed_news := []
	var freed_news := []
	var on_webbed := func(m: Node): webbed_news.append(m)
	var on_freed := func(): freed_news.append(1)
	bus.party_webbed.connect(on_webbed)
	bus.web_ended.connect(on_freed)
	web_spider.move_wait = 0.0
	web_spider._on_tick()
	check("spider: seeing the party down the corridor it spits instead of stepping closer, and its next web is 10 s away", web_spider.cell == Vector2i(9, 13)
			and is_equal_approx(web_spider.behaviour.web_wait, 10.0) and not party.is_webbed())
	await create_timer(0.9).timeout
	check("spider: the web lands: the party is stuck for about 3 s, told so once, and the webbing shows over the view",
			party.is_webbed() and party.webbed_left > 2.0 and party.webbed_left <= 3.0 and webbed_news.size() == 1 and webbed_news[0] == web_spider
			and get_first_node_in_group("web_overlay") != null and get_first_node_in_group("web_overlay").rect.visible)
	var stood: Vector2i = player.cell
	player.command("forward")
	player.command("back")
	var faced: int = player.facing
	player.command("turn_left")
	check("spider: stuck in the web nobody can step, forward or back, but they can still turn to face it", player.cell == stood and player.facing != faced)
	player.restore(SPOT, EAST)
	web_spider.behaviour.web_wait = 0.0
	check("spider: a party already in a web is not webbed again", not web_spider.behaviour._can_web())
	party._process(3.5)
	check("spider: the web tears loose after its time, told once, and the party can step again",
			not party.is_webbed() and freed_news.size() == 1)
	player.command("forward")
	check("spider: ...and the party steps forward", player.cell == AHEAD_1)
	player.restore(SPOT, EAST)
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	# A spider killed while its web is in the air takes the web with it.
	var dying_spider: Node = _monster("spider", Vector2i(9, 13))
	dying_spider.behaviour._begin_web()
	dying_spider.dying = true
	await create_timer(0.9).timeout
	check("spider: a spider that dies before its web lands webs nobody", not party.is_webbed() and webbed_news.size() == 1)
	bus.party_webbed.disconnect(on_webbed)
	bus.web_ended.disconnect(on_freed)
	party.webbed_left = 0.0
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()


## The tentacled horror's grab (data/monsters/horror.tres, MonsterDef "Tentacle grab"): from 2 to 3 tiles down a clear line with nothing in the
## way it drags the party to the tile in front of it and holds it (no stepping, turning free); hurting it enough, its death, being held, or time
## lets go.
func _check_horror_grab() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var def: Resource = load("res://data/monsters/horror.tres")
	check("horror: a grab (range 3, 3 s, crush 1-3, torn loose by 8 damage) with its own frames, a grab frame inside them, the overlay picture and both sounds",
			def.grab_range == 3 and is_equal_approx(def.grab_seconds, 3.0) and def.grab_damage_min == 1 and def.grab_damage_max == 3 and def.grab_break_damage == 8
			and def.grab_frames.size() == 8 and def.grab_hit_frame >= 0 and def.grab_hit_frame < def.grab_frames.size() and def.grab_frames[-1] < def.hframes
			and ResourceLoader.exists("res://art/ui/grab_tentacles.png") and FileAccess.file_exists("res://audio/sfx/%s.wav" % def.grab_sound)
			and FileAccess.file_exists("res://audio/sfx/%s.wav" % def.grab_hold_sound))
	# His landed blow: the tentacle lash across the view; a crit also splashes blood over it.
	var lash_mon: Node = _monster("horror", Vector2i(9, 13))
	var overlay: Node = get_first_node_in_group("hit_overlay")
	var splash: Node = get_first_node_in_group("blood_splash")
	splash.clear()
	var lashes: int = overlay.playing.size()
	party.monster_struck.emit(lash_mon, "front", 3, false)
	check("horror: his blow plays the tentacle lash across the view, and a plain blow splashes no blood",
			def.hit_effect == "horror_lash" and ResourceLoader.exists("res://art/spells/hit_fx/horror_lash_sheet.png")
			and overlay.playing.size() == lashes + 1 and not splash.showing)
	party.monster_struck.emit(lash_mon, "front", 6, true)
	check("horror: he crits 6% of the time, and his crit also splashes blood over the view (held as for a big blow)", def.crit_chance == 6 and def.crit_splash and splash.showing and splash.last_big)
	splash.clear()
	var guard_def: Resource = load("res://data/monsters/skeleton_guard.tres")
	var guard: Node = _monster("skeleton_guard", Vector2i(10, 13))
	party.monster_struck.emit(guard, "front", 6, true)
	check("horror: another monster's crit splashes none", not guard_def.crit_splash and not splash.showing)
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	var horror: Node = _monster("horror", Vector2i(9, 13))
	var can_at := func(c: Vector2i) -> bool:
		horror.cell = c
		return horror.behaviour._can_grab()
	check("horror: three tiles away on its row it may grab; next to the party, off the line or four tiles away it may not",
			can_at.call(Vector2i(9, 13)) and not can_at.call(AHEAD_1) and not can_at.call(Vector2i(8, 11)) and not can_at.call(Vector2i(10, 13)))
	horror.cell = Vector2i(9, 13)
	var blocker: Node = _monster("skeleton", AHEAD_1)
	var blocked: bool = not horror.behaviour._can_grab()
	blocker._release_tiles()
	blocker.queue_free()
	await process_frame
	horror.behaviour.grab_wait = 5.0
	var cooling: bool = not horror.behaviour._can_grab()
	horror.behaviour.grab_wait = 0.0
	party.webbed_left = 1.0
	var webbed: bool = not horror.behaviour._can_grab()
	party.webbed_left = 0.0
	check("horror: not with a monster in the way, not while its grab is cooling, not on a webbed party", blocked and cooling and webbed and horror.behaviour._can_grab())
	var bus: Node = root.get_node("GameEvents")
	var grabbed_news := []
	var ended_news := []
	var on_grabbed := func(m: Node): grabbed_news.append(m)
	var on_ended := func(r: String): ended_news.append(r)
	bus.party_grabbed.connect(on_grabbed)
	bus.grab_ended.connect(on_ended)
	var front_hp: int = party.members[0].hp + party.members[1].hp
	horror.move_wait = 0.0
	horror._on_tick()
	check("horror: seeing the party down the corridor it grabs instead of stepping closer, and its next grab is 12 s away",
			horror.cell == Vector2i(9, 13) and is_equal_approx(horror.behaviour.grab_wait, 12.0) and not party.is_grabbed())
	await create_timer(1.0).timeout
	var lost: int = front_hp - (party.members[0].hp + party.members[1].hp)
	check("horror: the tentacles land: the party is hauled to the tile in front of it, a front-row hero crushed for 1-3, told once, the tentacles over the view",
			party.is_grabbed() and player.cell == Vector2i(8, 13) and DungeonMap.player_cell == Vector2i(8, 13) and lost >= 1 and lost <= 3
			and grabbed_news.size() == 1 and grabbed_news[0] == horror and horror.gripping
			and get_first_node_in_group("grab_overlay") != null and get_first_node_in_group("grab_overlay").rect.visible)
	var faced: int = player.facing
	player.command("back")
	player.command("turn_left")
	check("horror: held, nobody can step away, but they can turn", player.cell == Vector2i(8, 13) and player.facing != faced)
	player.restore(Vector2i(8, 13), EAST)
	horror.take_hit({"hit": true, "damage": 5})
	var still: bool = party.is_grabbed()
	horror.take_hit({"hit": true, "damage": 3})
	check("horror: 5 damage is not enough; 8 in all tears the grip loose (news 'broken'), and the overlay goes",
			still and not party.is_grabbed() and not horror.gripping and ended_news == ["broken"] and not get_first_node_in_group("grab_overlay").rect.visible)
	player.command("back")
	check("horror: ...and the party can step back", player.cell == Vector2i(7, 13))
	# Time runs out.
	horror.hp = horror.max_hp()
	player.restore(SPOT, EAST)
	party.grab_party(horror, AHEAD_1)
	party._process(4.0)
	check("horror: the hold lets go by itself once its time is up (news 'time')", not party.is_grabbed() and ended_news.size() == 2 and ended_news[1] == "time")
	# Held by Hold Monster: the grip goes slack.
	await create_timer(0.4).timeout
	party.grab_party(horror, player.cell)
	horror.gripping = true
	horror.add_status(load("res://data/statuses/held.tres"), 5.0, 1)
	horror._process(0.01)
	check("horror: a held horror's grip goes slack (news 'slack') and a held horror does not grab", not party.is_grabbed() and ended_news[-1] == "slack" and not horror.behaviour._can_grab())
	horror.remove_status("held")
	# Its death lets go.
	party.grab_party(horror, player.cell)
	horror.gripping = true
	horror.take_hit({"hit": true, "damage": 100})
	check("horror: its death lets go (news 'dead')", not party.is_grabbed() and ended_news[-1] == "dead")
	await create_timer(0.8).timeout
	# One that dies before its tentacles land grabs nobody.
	player.restore(SPOT, EAST)
	var dying_one: Node = _monster("horror", Vector2i(9, 13))
	dying_one.behaviour._begin_grab()
	dying_one.dying = true
	await create_timer(0.8).timeout
	check("horror: one that dies before the tentacles land grabs nobody", not party.is_grabbed() and player.cell == SPOT and grabbed_news.size() == 4)
	bus.party_grabbed.disconnect(on_grabbed)
	bus.grab_ended.disconnect(on_ended)
	party.release_grab()
	# His death: the clip plays through (tentacles bursting, blood), the body lies there, then it goes.
	check("horror: a death clip of 12 frames on his sheet, and a skeleton still has none (it squashes flat as before)",
			def.death_frames.size() == 12 and def.death_frames[-1] < def.hframes and load("res://data/monsters/skeleton.tres").death_frames.is_empty())
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	var corpse: Node = _monster("horror", Vector2i(9, 13))
	corpse.take_hit({"hit": true, "damage": 999})
	var lasts: float = def.death_frames.size() / def.death_fps + def.death_linger
	await create_timer(0.5).timeout
	var mid: bool = is_instance_valid(corpse) and corpse.sprite.frame in def.death_frames
	await create_timer(lasts - 0.5).timeout
	var lying: bool = is_instance_valid(corpse) and corpse.sprite.frame == def.death_frames[-1]
	await create_timer(0.6).timeout
	check("horror: dying, he plays his death frames, lies there as the last one, then is gone", mid and lying and not is_instance_valid(corpse))
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	player.restore(SPOT, EAST)


## The Wool Robes (data/items/threadbare_robes.tres): the Mage's armour. Dull wool, +1 defence, casters only (Leather Armour is still not for him).
func _check_robes() -> void:
	_rest_everyone()
	var robes: Resource = load("res://data/items/threadbare_robes.tres")
	var leather: Resource = load("res://data/items/leather_armour.tres")
	var cursor: Node = get_first_node_in_group("cursor")
	var mage = party.members.filter(func(m): return m.class_id() == "mage")[0]
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var thief = party.members.filter(func(m): return m.class_id() == "thief")[0]
	var cleric = party.members.filter(func(m): return m.class_id() == "cleric")[0]
	check("robes: armour worth +1 defence (the leather is +3), with all three pictures, and for casters only: the mage and the cleric may wear them, the fighter and the thief may not",
			robes.type == ItemDef.Type.ARMOUR and robes.defence_bonus == 1 and robes.defence_bonus < leather.defence_bonus and robes.icon != null and robes.floor_icon != null and robes.hud_icon != null
			and party.can_equip(mage, robes) and party.can_equip(cleric, robes) and not party.can_equip(fighter, robes) and not party.can_equip(thief, robes)
			and not party.can_equip(mage, leather))
	check("robes: they lie in room 5 on floor 1 and on the test room's item table", DungeonMap.ITEMS.any(func(e): return str(e.def).ends_with("threadbare_robes.tres"))
			and FileAccess.get_file_as_string("res://levels/test_room.gd").contains("threadbare_robes.tres"))
	var before: int = party.stats(mage, -1, false).defence
	mage.armour = null
	cursor.release()
	cursor.hold(ItemStack.of(robes, 1))
	var refused: Dictionary = party.equip_from_cursor(fighter.slot, cursor)
	check("robes: the fighter's portrait refuses them and they stay on the cursor", not refused.done and cursor.is_holding() and fighter.armour == null)
	var worn: Dictionary = party.equip_from_cursor(mage.slot, cursor)
	var after: int = party.stats(mage, -1, false).defence
	check("robes: put on the mage from the cursor they are worn, the cursor is empty and his defence goes from %d to %d" % [before, after],
			worn.done and mage.armour != null and mage.armour.def == robes and not cursor.is_holding() and after == before + 1)
	mage.armour = null
	_rest_everyone()


## The Goblin Halberdier (data/monsters/halberdier.tres): a tier 2 goblin whose halberd reaches two tiles, built on the ranged-attack mechanism with no projectile.
func _check_halberdier() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	party.god_mode = false
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var def: Resource = load("res://data/monsters/halberdier.tres")
	check("halberdier: tier 2, 13 HP, defence 3, a reach of 2 with no projectile and no cast sound, with idle, attack, walk and hurt frames and a hit frame inside the attack",
			def.tier == 2 and def.max_hp == 13 and def.defence == 3 and def.ranged_range == 2 and def.bolt_effect == "" and def.cast_sound == "" and def.hframes == 24
			and def.idle_frames.size() > 0 and def.walk_frames.size() == 8 and def.hurt_frames.size() == 4 and def.attack_frames.size() == 7
			and def.attack_hit_frame >= 0 and def.attack_hit_frame < def.attack_frames.size())
	var h: Node = _monster("halberdier", Vector2i(8, 13))
	var can_at := func(c: Vector2i) -> bool:
		h.cell = c
		return h._can_strike()
	check("halberdier: from exactly two tiles away down a clear line it can strike; next to the party it can too; three tiles away or off the line it cannot",
			can_at.call(Vector2i(8, 13)) and can_at.call(AHEAD_1) and not can_at.call(Vector2i(9, 13)) and not can_at.call(Vector2i(8, 11)))
	h.cell = Vector2i(8, 13)
	CombatRules.seed_rng(97)
	var struck := []
	var on_struck := func(monster: Node, side: String, damage: int, crit: bool): struck.append([monster, side])
	party.monster_struck.connect(on_struck)
	var bolts_seen := 0
	for i in 30:
		h.attack_cooldown = 0.0
		h.behaviour._attack()
		bolts_seen = maxi(bolts_seen, get_nodes_in_group("monster_bolts").size())
		await create_timer(0.2).timeout
		if not struck.is_empty():
			break
	party.monster_struck.disconnect(on_struck)
	check("halberdier: its stab from two tiles hurts the party from the front, with nothing flying", not struck.is_empty() and struck[0][0] == h and struck[0][1] == "front" and bolts_seen == 0)
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	_rest_everyone()
	CombatRules.rng().state = dice_state


## The Troll (data/monsters/troll.tres): slow, a huge club, and at a quarter health its belly bursts and sprays acid, once.
func _check_troll() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	party.god_mode = false
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var def: Resource = load("res://data/monsters/troll.tres")
	check("troll: tier 3, 42 HP, damage 7-12, slow (step 2 s, blow 3.4 s), a belly burst at 25%, and a full set of frames",
			def.tier == 3 and def.max_hp == 42 and def.damage_min == 7 and def.damage_max == 12 and def.step_interval >= 2.0 and def.attack_interval >= 3.4
			and def.burst_hp_percent == 25 and def.hframes == 36 and def.walk_frames.size() == 8 and def.attack_hit_frame < def.attack_frames.size())
	var t: Node = _monster("troll", AHEAD_1, 20)
	CombatRules.seed_rng(31)
	var before := []
	for m in party.members:
		before.append(m.hp)
	t.take_hit({"hit": true, "damage": 5, "crit": false})
	check("troll: a blow that leaves it above a quarter does not burst it", not t.burst_done and t.hp == 15)
	t.take_hit({"hit": true, "damage": 5, "crit": false})
	var all_hurt := true
	for i in party.members.size():
		var lost: int = before[i] - party.members[i].hp
		if lost < def.burst_damage_min or lost > def.burst_damage_max:
			all_hurt = false
	check("troll: falling to a quarter bursts its belly: acid hurts every hero beside it for 2-4", t.burst_done and t.hp == 10 and all_hurt)
	var after := []
	for m in party.members:
		after.append(m.hp)
	t.take_hit({"hit": true, "damage": 2, "crit": false})
	var same := true
	for i in party.members.size():
		if after[i] != party.members[i].hp:
			same = false
	check("troll: it bursts only once", same and t.hp == 8)
	check("troll: the burst is saved", t.save_state().get("burst", false) == true)
	t.free()
	var killed: Node = _monster("troll", AHEAD_1, 5)
	killed.take_hit({"hit": true, "damage": 99, "crit": false})
	check("troll: a blow that kills it outright does not burst it", not killed.burst_done)
	for c in dungeon.gas.clouds:
		dungeon.gas.clouds[c].left = 0.0  # The burst's cloud is no part of the gas checks that follow.
	await create_timer(0.1).timeout
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	_rest_everyone()
	CombatRules.rng().state = dice_state


## The Troll's shout: a pause, then the shake and speed lines; spent for shout_interval; never from beside the party or out of range.
func _check_troll_shout() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	party.fight.in_fight = false
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	var near: Node = _monster("troll", Vector2i(8, 13), 40)  # Two tiles away.
	check("troll shout: ready, 2 tiles away, it can shout; 1 tile or 5 away it cannot", near.behaviour._can_shout(2) and not near.behaviour._can_shout(1) and not near.behaviour._can_shout(5))
	var real_cell: Vector2i = DungeonMap.player_cell
	DungeonMap.player_cell = near.cell + Vector2i(-2, -1)  # Close and in earshot, but not squarely in line: a diagonal.
	var from_diagonal: bool = near.behaviour._can_shout(3)
	DungeonMap.player_cell = real_cell
	check("troll shout: he does not shout from a diagonal, only squarely in line with the party", not from_diagonal and near.behaviour._can_shout(2))
	check("troll shout: it has a shout animation (breath in, roar, breath out, all inside the sheet), its own roar sound and a stronger shake", near.def.shout_frames.size() == 19 and near.def.shout_hit_frame == 4 and near.def.shout_roar_frames == 13 and absf(near.behaviour.shout_roar_seconds() - 1.3) < 0.01
			and near.def.shout_frames.size() > 0 and near.def.shout_frames.get(near.def.shout_frames.size() - 1) < near.def.hframes and near.def.shout_sound == "troll_roar" and FileAccess.file_exists("res://audio/sfx/troll_roar.wav") and near.def.shout_shake >= 0.15)
	near._on_tick()
	check("troll shout: he stops and bellows: the shout is spent for its interval and his step waits", near.behaviour.shout_wait > 13.0 and near.move_wait >= near.def.shout_seconds)
	check("troll shout: no second shout while it recharges", not near.behaviour._can_shout(2))
	near.free()
	dungeon.clear_monsters()
	DungeonMap.occupied.clear()
	await create_timer(0.1).timeout


## The background music: Walen's "Dark Heart", one looping player under the tree root so it survives scene changes.
func _check_music() -> void:
	var audio: Node = get_first_node_in_group("audio")
	await create_timer(0.3).timeout
	var music = audio.music if audio != null else null
	check("music: the background track plays on the Music bus from one player under the tree root, looping, and keeps playing while paused",
			music != null and music.playing and music.get_parent() == root and music.name == "BackgroundMusic" and music.bus == "Music"
			and music.stream is AudioStreamMP3 and music.stream.loop and music.process_mode == Node.PROCESS_MODE_ALWAYS)
	var again: Node = load("res://scripts/audio.gd").new()
	root.add_child(again)  # A second Audio node (the next scene's) must adopt the player, not start another.
	await create_timer(0.1).timeout
	check("music: a second scene's Audio node adopts the same player and does not restart it", again.music == music and music.playing and root.get_children().filter(func(n): return n.name == "BackgroundMusic").size() == 1)
	again.free()



func _check_curse_look() -> void:
	dungeon.clear_monsters()
	var real_zones: Array = DungeonMap.CURSE_ZONES
	var tiles := [Vector2i(8, 13), Vector2i(9, 13), Vector2i(10, 13), Vector2i(11, 13), Vector2i(12, 13)]
	DungeonMap.CURSE_ZONES = [{"id": "look_zone", "tiles": tiles}]
	var curse: Node = dungeon.curse
	var c: Resource = LightConfig.get_config()
	curse.pocket_left = 0.0
	curse.zones_changed()
	check("look: a fresh zone's fog has not crept in yet, and the edge tiles are the first to fill",
			curse.creep == 0.0 and curse._haze.all(func(h): return not h.mesh.visible))
	curse._animate_haze(c.fog_creep_seconds * 0.3)
	var edge_size: float = 0.0
	var middle_size: float = 0.0
	for h in curse._haze:
		if h.cell == Vector2i(8, 13):
			edge_size = h.mesh.scale.x if h.mesh.visible else 0.0
		elif h.cell == Vector2i(10, 13):
			middle_size = h.mesh.scale.x if h.mesh.visible else 0.0
	check("look: a third of the way in, the zone's edge is fogged and its middle is not (%.2f, %.2f)" % [edge_size, middle_size], edge_size > 0.5 and middle_size < edge_size)
	curse._animate_haze(c.fog_creep_seconds)
	check("look: given its time every tile is fogged", curse.creep == 1.0 and curse._haze.all(func(h): return h.mesh.visible and h.mesh.scale.x > 0.99))

	# The edge glow: slow and thickening in the dark.
	curse.vignette = 0.0
	curse.dark_time = 0.0
	curse._tick_glow(1.0, true, false)
	var first: float = curse.vignette
	for i in 5:
		curse._tick_glow(1.0, true, false)
	var later: float = curse.vignette
	check("look: the glow creeps in slowly (%.2f after 1 s, %.2f after 6)" % [first, later], first > 0.0 and first < 0.4 and later > first)
	curse._tick_glow(40.0, true, false)
	curse._tick_glow(10.0, true, false)
	check("look: and the longer the party stays dark the thicker it gets (%.2f)" % curse.vignette, curse.vignette > later and curse.vignette > 0.95)
	var steady: float = curse.vignette
	var was_reduced: bool = Settings.reduce_flashing
	Settings.reduce_flashing = false
	curse._clock = 1.0 / (4.0 * c.vignette_pulse_hz)  # The deepest dip of the slow breath.
	var pulsed: float = curse.glow_level()
	Settings.reduce_flashing = true
	var calm: float = curse.glow_level()
	Settings.reduce_flashing = was_reduced
	check("look: it breathes gently, and with Reduce flashing it is a steady vignette (%.2f vs %.2f)" % [pulsed, calm], is_equal_approx(calm, steady) and pulsed < calm and calm - pulsed <= c.vignette_pulse + 0.001)

	# A Bless: the fog recoils from the pocket, the glow pulls back, and both creep back over the last seconds.
	var spot := Vector2i(10, 13)
	curse.open_pocket(spot, 20.0)
	curse._tick_glow(1.0, true, true)
	curse._animate_haze(c.fog_recoil_seconds + 0.1)
	var pocket_fog_gone := true
	var outside_fog := false
	for h in curse._haze:
		if absi(h.cell.x - spot.x) <= c.zone_pocket_radius:
			pocket_fog_gone = pocket_fog_gone and not h.mesh.visible
		else:
			outside_fog = outside_fog or h.mesh.visible
	check("look: a Bless pushes the fog off the pocket's tiles and pulls the glow back", pocket_fog_gone and outside_fog and curse.vignette == 0.0 and curse.fog_pocket == 0.0)
	curse.pocket_left = c.pocket_warn_seconds * 0.5
	curse._animate_haze(3.0)
	curse._tick_glow(6.0, true, true)
	check("look: over the pocket's last seconds the fog and the glow creep back as a warning (%.2f, %.2f)" % [curse.fog_pocket, curse.vignette],
			curse.fog_pocket > 0.3 and curse.fog_pocket < 1.0 and curse.vignette > 0.1 and curse.vignette <= c.vignette_warn + 0.001)
	curse.pocket_left = 0.0
	curse._animate_haze(c.fog_return_seconds + 0.1)
	check("look: when the pocket ends the fog is all back", curse.fog_pocket == 1.0 and curse._haze.all(func(h): return h.mesh.visible))
	curse._tick_glow(20.0, false, false)
	check("look: leaving the zone clears the glow", curse.vignette == 0.0)

	# A flame that dies leaves a wisp that goes after a while.
	var wisps_before: int = curse._wisps.size()
	curse.flame_died(Vector2i(9, 13))
	check("look: a flame dying in the zone leaves a wisp of fog, and it is gone after its time", curse._wisps.size() == wisps_before + 1)
	curse._tick_wisps(c.wisp_seconds + 0.1)
	check("look: ...gone", curse._wisps.size() == wisps_before)
	var vignette_node: Node = get_first_node_in_group("curse_vignette")
	check("look: the screen-edge glow node is in the game", vignette_node != null and vignette_node.layer == 2)

	DungeonMap.CURSE_ZONES = real_zones
	curse.zones_changed()
	curse.creep = 1.0
	curse.dark_time = 0.0
	curse.vignette = 0.0
	curse.fog_pocket = 1.0
	curse.pocket_left = 0.0
	player.restore(SPOT, EAST)


## Wall sconces (7l.2): three kinds on floor 1, lit by a flame in a hero's hand (right click) or a Fireball, the torch taken with an
## empty hand and hung back in a bracket with its time kept, and that torches are never made: lighting a sconce and taking its torch
## back cannot be repeated for free.
func _check_sconces() -> void:
	var torch: Resource = load("res://data/items/torch.tres")
	var candle: Resource = load("res://data/items/candle.tres")
	var cursor: Node = get_first_node_in_group("cursor")
	cursor.release()
	dungeon.clear_monsters()
	var kinds := {0: 0, 1: 0, 2: 0}
	for key in dungeon.sconces:
		kinds[dungeon.sconce_at(key)] += 1
	check("sconces: floor 1 has 8 lit, 7 unlit with a torch and 10 empty brackets (%s)" % str(kinds), kinds == {0: 8, 1: 7, 2: 10})
	var unlit := Vector3i(12, 14, 1)
	var empty := Vector3i(12, 9, 1)
	var lit := Vector3i(3, 7, 0)
	check("sconces: a torch the level starts in a sconce has 120 s on it, a bare bracket none", is_equal_approx(dungeon.sconce_time(unlit), 120.0)
			and is_equal_approx(dungeon.sconce_time(lit), 120.0) and dungeon.sconce_time(empty) == 0.0)
	check("sconces: a lit one has a light and the animated flame, an unlit one and an empty one have a still picture and no light",
			dungeon.sconces[lit].light != null and dungeon.sconces[lit].node.flame.visible and dungeon.sconces[lit].node.torch.visible
			and dungeon.sconces[unlit].light == null and not dungeon.sconces[unlit].node.flame.visible and dungeon.sconces[unlit].node.torch.visible
			and dungeon.sconces[empty].light == null and not dungeon.sconces[empty].node.flame.visible and not dungeon.sconces[empty].node.torch.visible)

	# No hero holds anything for now. (Put back at the end.)
	var held_before := []
	for m in party.members:
		held_before.append(m.hands.duplicate())
		m.hands = [null, null]
	var fighter = party.members[party.formation.find(1)]
	var n0 := _torches_in_the_game()
	var t0 := _torch_seconds()

	# Lighting needs a flame, and makes no torch.
	DungeonMap.sconce_seen.clear()
	player.restore(Vector2i(12, 14), 1)  # Facing the unlit sconce's wall.
	check("sconces: the party has seen it from where it stands (the map shows it), and not the far ones",
			DungeonMap.sconce_seen.has(unlit) and not DungeonMap.sconce_seen.has(Vector3i(20, 22, 3)))
	player.world_right_click()
	check("sconces: with nothing lit in a hand it stays dark", dungeon.sconce_at(unlit) == DungeonMap.SCONCE_UNLIT)
	var flame: RefCounted = ItemStack.of(torch, 1)
	fighter.hands[1] = flame
	player.world_right_click()
	check("sconces: a lit torch in a hand lights it, and the torch stays in the hand",
			dungeon.sconce_at(unlit) == DungeonMap.SCONCE_LIT and fighter.hands[1] == flame and flame.count == 1 and dungeon.sconces[unlit].light != null)
	check("sconces: lighting one made no torch and used no time (%d torches, %.0f s in the game)" % [_torches_in_the_game(), _torch_seconds()],
			_torches_in_the_game() == n0 + 1 and is_equal_approx(_torch_seconds(), t0 + flame.seconds_left()))
	player.world_right_click()
	check("sconces: a burning one is already burning", dungeon.sconce_at(unlit) == DungeonMap.SCONCE_LIT)
	fighter.hands[1] = null

	# Taking the torch: an empty hand gets it with 120 s, the bracket is bare and the stretch goes dark.
	player.world_click()
	var taken: RefCounted = cursor.held
	check("sconces: an empty hand takes the torch out of a lit one: 120 s on it, the bracket bare, its light gone",
			taken != null and taken.def == torch and is_equal_approx(taken.seconds_left(), 120.0) and dungeon.sconce_at(unlit) == DungeonMap.SCONCE_EMPTY
			and dungeon.sconces[unlit].light == null)
	check("sconces: light it and take its torch back and the game holds exactly what it did (%d torches, %.0f s)" % [_torches_in_the_game(), _torch_seconds()],
			_torches_in_the_game() == n0 and is_equal_approx(_torch_seconds(), t0))
	cursor.release()
	player.world_click()
	fighter.hands[1] = ItemStack.of(torch, 1)
	player.world_right_click()
	fighter.hands[1] = null
	check("sconces: a bare bracket gives nothing when clicked and a flame does not relight it: the trick cannot be repeated for free (%d torches, the taken one in hand)" % _torches_in_the_game(),
			cursor.held == null and dungeon.sconce_at(unlit) == DungeonMap.SCONCE_EMPTY and _torches_in_the_game() == n0 - 1
			and is_equal_approx(_torch_seconds(), t0 - taken.seconds_left()))
	cursor.hold(taken)

	# Hanging a torch back: it lights the stretch for good, keeping its time, and loses none while it hangs.
	player.world_click()
	check("sconces: a torch from the cursor goes into the empty bracket and lights it, keeping its 120 s",
			cursor.held == null and dungeon.sconce_at(unlit) == DungeonMap.SCONCE_LIT and is_equal_approx(dungeon.sconce_time(unlit), 120.0)
			and dungeon.sconces[unlit].light != null and _torches_in_the_game() == n0 and is_equal_approx(_torch_seconds(), t0))
	await create_timer(0.6).timeout
	check("sconces: it loses no time while it hangs there", is_equal_approx(dungeon.sconce_time(unlit), 120.0) and is_equal_approx(_torch_seconds(), t0))
	player.world_click()
	check("sconces: taken out again it has that same time", cursor.held != null and is_equal_approx(cursor.held.seconds_left(), 120.0))
	for round_ in 5:  # Round and round: nothing is gained or lost.
		player.world_click()  # Hang it.
		player.world_click()  # Take it.
	check("sconces: five more rounds of hanging and taking change nothing (%d torches, %.0f s)" % [_torches_in_the_game(), _torch_seconds()],
			_torches_in_the_game() == n0 and is_equal_approx(_torch_seconds(), t0) and cursor.held != null and is_equal_approx(cursor.held.seconds_left(), 120.0))
	player.world_click()  # Hang it again: it lights the stretch.
	check("sconces: and it ends lit", dungeon.sconce_at(unlit) == DungeonMap.SCONCE_LIT and cursor.held == null)

	# A torch with a different time keeps it; a candle does not fit; a taken bracket is taken.
	var used: RefCounted = ItemStack.of(torch, 1)
	used.burn_left = 77.0
	cursor.hold(used)
	player.restore(Vector2i(12, 9), 1)
	player.world_click()
	check("sconces: a torch with 77 s left hung in a bare bracket keeps its 77 s", dungeon.sconce_at(empty) == DungeonMap.SCONCE_LIT and is_equal_approx(dungeon.sconce_time(empty), 77.0) and cursor.held == null)
	player.world_click()
	check("sconces: and comes out with 77 s", cursor.held != null and is_equal_approx(cursor.held.seconds_left(), 77.0))
	cursor.release()
	cursor.hold(ItemStack.of(candle, 1))
	player.restore(Vector2i(14, 11), 2)
	player.world_click()
	check("sconces: a candle does not fit a bracket, and is not lost", dungeon.sconce_at(Vector3i(14, 11, 2)) == DungeonMap.SCONCE_EMPTY and cursor.held != null and cursor.held.def == candle)
	cursor.release()
	cursor.hold(ItemStack.of(torch, 1))
	player.restore(Vector2i(3, 7), 0)
	player.world_click()
	check("sconces: a bracket that already holds a torch takes no second one", dungeon.sconce_at(lit) == DungeonMap.SCONCE_LIT and cursor.held != null and cursor.held.count == 1)
	cursor.release()

	for i in party.members.size():
		party.members[i].hands = held_before[i]

	# A Fireball cast at an unlit sconce at the end of the corridor lights it.
	var fire_at := Vector3i(14, 15, 0)  # Unlit, on the north wall of (14,15).
	player.restore(Vector2i(14, 15), 0)
	var count_before := _torches_in_the_game()
	check("sconces: setup: that one is unlit", dungeon.sconce_at(fire_at) == DungeonMap.SCONCE_UNLIT)
	var r := _cast("fireball")
	await create_timer(1.2).timeout
	check("sconces: a Fireball cast at an unlit sconce lights it, costs its mana and makes no torch",
			r.cast and _spent_right(r) and dungeon.sconce_at(fire_at) == DungeonMap.SCONCE_LIT and dungeon.sconces[fire_at].light != null and _torches_in_the_game() == count_before)
	player.restore(Vector2i(3, 7), 0)
	r = _cast("fireball")
	check("sconces: a Fireball at a wall with a lit sconce has nothing to target and costs nothing", not r.cast)


## Puzzles listen to the event bus (S7): any event re-checks them. The real puzzle is covered with the world events; here a made-up
## table checks conditions with memory (levers pulled in order, kept in the run flags), a flag condition, a chain (one puzzle's effect
## makes another true in the same check) and that a puzzle fires once. Levers are not really pulled (the state the later checks
## expect stays), only the news that they were is sent.
func _check_puzzles() -> void:
	var real_puzzles: Array = DungeonMap.PUZZLES
	var a := {"cell": Vector2i(19, 7), "side": 0}
	var b := {"cell": Vector2i(20, 5), "side": 3}
	DungeonMap.PUZZLES = [
		{"id": "smoke_order", "when": [{"kind": "lever_order", "levers": [a, b]}], "then": [{"kind": "set_flag", "name": "smoke.order", "value": true}]},
		{"id": "smoke_chain", "when": [{"kind": "flag", "name": "smoke.order"}], "then": [{"kind": "set_flag", "name": "smoke.chain", "value": 7}]},
	]
	var pulled := func(lever: Dictionary):
		root.get_node("GameEvents").lever_pulled.emit(lever.cell, lever.side, true)
	var solved_before: int = events.get("puzzle_solved", []).size()
	pulled.call(b)
	pulled.call(a)
	pulled.call(a)  # (Starting over: a pulled twice is a first pull again.)
	check("puzzles: levers pulled in the wrong order do not solve it", not DungeonMap.puzzles_done.has("smoke_order") and DungeonMap.flag("puzzle.smoke_order.step") == 1)
	pulled.call(b)
	check("puzzles: pulled in order they do, from the event alone, and the progress is a run flag", DungeonMap.puzzles_done.has("smoke_order") and DungeonMap.flag("smoke.order", false) == true
			and DungeonMap.flag("puzzle.smoke_order.step") == 2)
	check("puzzles: one puzzle's effect makes another true in the same check (a chain)", DungeonMap.puzzles_done.has("smoke_chain") and DungeonMap.flag("smoke.chain") == 7)
	check("puzzles: each fired once, and puzzle_solved was sent for each", events.get("puzzle_solved", []).size() == solved_before + 2)
	pulled.call(a)
	pulled.call(b)
	check("puzzles: a solved puzzle does not fire again", events.get("puzzle_solved", []).size() == solved_before + 2)
	# Any event re-checks: a flag set by hand and then any news at all.
	DungeonMap.PUZZLES = [{"id": "smoke_any", "when": [{"kind": "flag", "name": "smoke.go"}], "then": [{"kind": "set_flag", "name": "smoke.went"}]}]
	DungeonMap.set_flag("smoke.go", true)
	check("puzzles: a flag alone does nothing until some news arrives", not DungeonMap.puzzles_done.has("smoke_any"))
	root.get_node("GameEvents").fight_ended.emit()
	check("puzzles: any event at all re-checks them", DungeonMap.puzzles_done.has("smoke_any") and DungeonMap.flag("smoke.went", false) == true)
	DungeonMap.PUZZLES = real_puzzles
	for id in ["smoke_order", "smoke_chain", "smoke_any"]:
		DungeonMap.puzzles_done.erase(id)
	for flag_name in ["puzzle.smoke_order.step", "smoke.order", "smoke.chain", "smoke.go", "smoke.went"]:
		DungeonMap.flags.erase(flag_name)
	check("puzzles: the real puzzle is back in place and still done", DungeonMap.PUZZLES.size() == 6 and DungeonMap.puzzles_done.has("nook_blessing"))


## Reload floor 1 afresh (the areas, braziers and puzzles now in DungeonMap stay: only use_level changes them).
func _rebuild() -> void:
	paused = false
	await create_timer(1.5).timeout   # Let the old scene's deferred calls and short timers finish first.
	reload_current_scene()
	await create_timer(0.8).timeout
	_find_nodes()
	dungeon.clear_monsters()
	party.fight.in_fight = false


## 7e.1: the seal (Dungeon.seal_area / unseal_area), the new puzzle conditions and effects, saving while sealed, and no puzzle checked
## while a level is being built or after another has been put in place.
func _check_seals() -> void:
	DungeonMap.use_level("")
	var door := PLAIN_DOOR
	var inside := Vector2i(-1, -1)
	for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]:
		if inside.x < 0 and not DungeonMap.is_wall(door + d) and not DungeonMap.is_door(door + d) and not DungeonMap.is_wall(door - d):
			inside = door + d
	var outside: Vector2i = door * 2 - inside
	var gate := Vector2i(20, 6)
	var by_gate := Vector2i(20, 7)
	DungeonMap.AREAS = [{"id": "smoke_room", "tiles": [inside, by_gate, door]}]
	var bowl_a := Vector2i(10, 13)   # Two braziers out of the way of the walking (they are solid).
	var bowl_b := Vector2i(11, 13)
	DungeonMap.BRAZIERS = [{"cell": bowl_a, "group": "pair", "lit": false}, {"cell": bowl_b, "group": "pair", "lit": false}]
	DungeonMap.PUZZLES = []
	await _rebuild()
	var Puzzles := preload("res://scripts/puzzles.gd")
	var wait := func(): await create_timer(2.0).timeout
	check("seal: an area's exits are its doors and portcullises, and a door is never part of the area", DungeonMap.area_exits("smoke_room").has(door)
			and DungeonMap.area_exits("smoke_room").has(gate) and DungeonMap.area_has("smoke_room", inside) and not DungeonMap.area_has("smoke_room", door))

	player.restore(inside, 0)
	dungeon.open_door(door)
	dungeon.pull_lever(Vector2i(LEVER.x, LEVER.y), LEVER.z)
	await wait.call()
	check("seal: both ways out stand open first", DungeonMap.open_doors.has(door) and DungeonMap.open_doors.has(gate))
	dungeon.seal_area("smoke_room")
	await wait.call()
	check("seal: sealing shuts the door and drops the portcullis", not DungeonMap.open_doors.has(door) and not DungeonMap.open_doors.has(gate) and DungeonMap.is_sealed(door) and DungeonMap.is_sealed(gate))
	dungeon.open_door(door)
	dungeon.pull_lever(Vector2i(LEVER.x, LEVER.y), LEVER.z)
	dungeon.pull_lever(Vector2i(LEVER.x, LEVER.y), LEVER.z)
	Puzzles.run(dungeon, {"kind": "open_door", "id": "gate_n"})
	for facing in 4:
		if inside + player.DIRS[facing] == door:
			player.restore(inside, facing)
	player._interact()
	await wait.call()
	check("seal: no hand, lever or puzzle opens it, and the log says so", not DungeonMap.open_doors.has(door) and not DungeonMap.open_doors.has(gate)
			and get_first_node_in_group("hud").last_message == "The seal holds the door.")
	check("seal: no camp inside it, by bedroll, coal or fire", party.camp_refusal() == "The doors are sealed."
			and not party.use_item(0, load("res://data/items/hearth_coal.tres")).used)
	dungeon.seal_area("smoke_room", "ambush", false)
	dungeon.unseal_area("smoke_room", "puzzle")
	check("seal: one owner's unseal leaves the other's seal on", DungeonMap.is_sealed(door) and DungeonMap.is_sealed(gate))
	dungeon.unseal_area("smoke_room", "ambush")
	await wait.call()
	check("seal: unsealed, the switch door follows its switches again and the plain door stays shut", not DungeonMap.is_sealed(door) and DungeonMap.open_doors.has(gate) and not DungeonMap.open_doors.has(door))
	dungeon.open_door(door)
	await wait.call()
	check("seal: and the plain door opens by hand", DungeonMap.open_doors.has(door))

	# Nobody is crushed: a door waits for the party, or a monster, standing in it.
	player.restore(door, 0)
	dungeon.seal_area("smoke_room")
	await wait.call()
	check("seal: it never closes on the party standing in it", DungeonMap.open_doors.has(door) and DungeonMap.is_sealed(door))
	player.restore(inside, 0)
	await wait.call()
	check("seal: and shuts when they step out", not DungeonMap.open_doors.has(door))
	dungeon.unseal_area("smoke_room")
	dungeon.open_door(door)
	await wait.call()
	player.restore(SPOT, EAST)
	var guard := _monster("skeleton", door, 20)
	guard.move_wait = 999.0
	dungeon.seal_area("smoke_room")
	await wait.call()
	check("seal: it never closes on a monster standing in it", DungeonMap.open_doors.has(door))
	check("seal: nobody new steps into a sealed doorway", not guard._can_enter(gate))
	guard._step(outside - door)
	await wait.call()
	check("seal: and shuts when the monster walks out", not DungeonMap.open_doors.has(door) and guard.cell == outside)
	dungeon.unseal_area("smoke_room")
	dungeon.clear_monsters()

	# The new conditions.
	var pair := {"kind": "braziers", "group": "pair", "lit": true}
	var dark := {"kind": "braziers", "group": "pair", "lit": false}
	check("puzzle conditions: braziers all dark", Puzzles.met(dungeon, dark) and not Puzzles.met(dungeon, pair))
	dungeon.set_brazier(bowl_a, true)
	check("puzzle conditions: one lit is neither", not Puzzles.met(dungeon, dark) and not Puzzles.met(dungeon, pair))
	dungeon.set_brazier(bowl_b, true)
	check("puzzle conditions: all lit, and a group with none is never met", Puzzles.met(dungeon, pair) and not Puzzles.met(dungeon, {"kind": "braziers", "group": "nobody", "lit": false}))
	var potion := "res://data/items/healing_potion.tres"
	var on_altar := {"kind": "item_on_altar", "cell": outside, "def": potion}
	var tagged := {"kind": "item_on_altar", "cell": outside, "tag": "smoke_tag"}
	check("puzzle conditions: an empty altar", not Puzzles.met(dungeon, on_altar) and not Puzzles.met(dungeon, tagged))
	dungeon.set_pile(outside, [])
	dungeon.place_item(outside, load(potion))
	check("puzzle conditions: an item on it by file, not by a tag it lacks", Puzzles.met(dungeon, on_altar) and not Puzzles.met(dungeon, tagged))
	var def: Resource = load(potion)
	def.tags = PackedStringArray(["smoke_tag"])
	check("puzzle conditions: and by tag", Puzzles.met(dungeon, tagged))
	def.tags = PackedStringArray()
	var plate := Vector2i(18, 21)
	check("puzzle conditions: a plate nobody is on", not Puzzles.met(dungeon, {"kind": "plate_held", "cell": plate}))
	var sitter := _monster("skeleton", plate, 20)
	sitter.move_wait = 999.0
	await create_timer(1.8).timeout
	check("puzzle conditions: a monster holds a plate, and its gate rises for it", Puzzles.met(dungeon, {"kind": "plate_held", "cell": plate}) and DungeonMap.open_doors.has(Vector2i(19, 21)))
	dungeon.clear_monsters()
	await create_timer(1.8).timeout
	check("with the monster gone the plate rises and the gate drops", not dungeon.plate_held(plate) and not DungeonMap.open_doors.has(Vector2i(19, 21)))
	DungeonMap.MONSTERS = DungeonMap.MONSTERS + [{"cell": inside, "def": "res://data/monsters/skeleton.tres"}]
	var cleared := {"kind": "monsters_dead", "area": "smoke_room"}
	var held := _monster("skeleton", inside, 20)
	held.move_wait = 999.0
	check("puzzle conditions: an area with a monster in it is not clear", not Puzzles.met(dungeon, cleared))
	dungeon.clear_monsters()
	check("puzzle conditions: and is once it is dead", Puzzles.met(dungeon, cleared))

	# "Trap shut" (7d.4): an ambush's room, shut and sealed while its monsters live, worked out again after a load.
	dungeon.clear_monsters()
	DungeonMap.PUZZLES = []
	DungeonMap.AMBUSHES = [{"id": "trap", "triggers": [inside], "build_up": 0.0, "snap": false, "lock": "shut", "area": "smoke_room", "monsters": [{"cell": by_gate, "def": "res://data/monsters/goblin.tres"}]}]
	await _rebuild()
	party.god_mode = true
	player.restore(inside, 0)
	dungeon.open_door(door)
	dungeon.pull_lever(Vector2i(LEVER.x, LEVER.y), LEVER.z)
	await wait.call()
	check("lock: an armed ambush shuts nothing", DungeonMap.open_doors.has(door) and DungeonMap.open_doors.has(gate))
	dungeon.ambushes.spring("trap")
	await wait.call()
	var shut_in := func(): return DungeonMap.is_sealed(door) and DungeonMap.is_sealed(gate) and not DungeonMap.open_doors.has(door) and not DungeonMap.open_doors.has(gate)
	check("lock: trap shut: sprung, its door slams, its portcullis drops, both sealed", shut_in.call() and dungeon.ambushes.living("trap").size() == 1)
	party.fight.in_fight = false
	check("lock: ...no camp in there, by bedroll, coal or fire", party.camp_refusal() == "The doors are sealed." and preload("res://scripts/camp_zone.gd").refusal(self) == "The doors are sealed.")
	var pack: Node = get_first_node_in_group("inventory")
	pack.show_screen(0)
	var pack_open: bool = pack.visible
	pack.hide_screen()
	check("lock: ...the inventory still opens", pack_open and not paused)
	check("lock: ...and it can be saved", SaveGame.save(self) == "")
	var trap_save := SaveGame.read_file()
	check("lock: the seal itself is not in the save", trap_save.dungeon.get("seals", []).is_empty())
	await _rebuild()
	check("lock: a fresh level is open", not DungeonMap.is_sealed(door))
	check("lock: loading inside...", SaveGame.apply(self, trap_save) == "")
	check("lock: ...the seals are back at once, from the living monster", DungeonMap.is_sealed(door) and DungeonMap.is_sealed(gate) and dungeon.ambushes.living("trap").size() == 1)
	await wait.call()
	dungeon.open_door(door)
	check("lock: ...the doors are shut and stay so, lever or no lever, with no second scare", shut_in.call() and not dungeon.ambushes.pending() and get_nodes_in_group("monsters").size() == 1)
	player.restore(outside, 0)
	await create_timer(0.5).timeout
	check("lock: a party that got out is not kept out", not DungeonMap.is_sealed(door))
	player.restore(inside, 0)
	await create_timer(0.5).timeout
	check("lock: ...and is shut in again if it goes back", DungeonMap.is_sealed(door))
	dungeon.ambushes.living("trap")[0].take_hit({"hit": true, "damage": 999, "chance": 100, "crit": false, "by": 0})
	await wait.call()
	check("lock: its monsters dead, the seals go: the switch door opens again, the plain door by hand", not DungeonMap.is_sealed(door) and DungeonMap.open_doors.has(gate) and not DungeonMap.open_doors.has(door))
	party.god_mode = false
	DungeonMap.AMBUSHES = []

	# A room that seals on the way in, saved and loaded while sealed.
	DungeonMap.PUZZLES = [{"id": "smoke_seal", "when": [{"kind": "party_in", "area": "smoke_room"}], "then": [
		{"kind": "seal_area", "area": "smoke_room"},
		{"kind": "raise_reliquary", "cell": by_gate, "items": [{"def": potion, "count": 2}]},
		{"kind": "sound", "name": "rumble"},
	]}]
	await _rebuild()
	dungeon.set_pile(by_gate, [])
	var step: Vector2i = inside - door
	player.restore(outside, player.DIRS.find(step))
	dungeon.open_door(door)
	await wait.call()
	check("seal: standing outside solves nothing", not DungeonMap.puzzles_done.has("smoke_seal"))
	for i in 2:
		player._try_move(step)
		await create_timer(0.5).timeout
	await wait.call()
	check("seal: walking in solves it from the step alone, the door shuts behind and the reliquary rises", player.cell == inside and DungeonMap.puzzles_done.has("smoke_seal")
			and DungeonMap.is_sealed(door) and not DungeonMap.open_doors.has(door) and DungeonMap.reliquaries.has(by_gate) and dungeon.item_at(by_gate).count == 2)
	dungeon.set_brazier(bowl_a, true)
	dungeon.seal_area("smoke_room", "ambush", false)
	check("save: a sealed room can be saved", SaveGame.save(self) == "")
	var data := SaveGame.read_file()
	await _rebuild()
	check("save: a fresh level has no seal", not DungeonMap.is_sealed(door) and DungeonMap.reliquaries.is_empty())
	var news := []
	var bus := root.get_node("GameEvents")
	var heard := func(a = null, b = null): news.append(a)
	for name in ["party_moved", "brazier_changed", "pile_changed", "plate_changed", "puzzle_solved"]:
		bus.connect(name, heard)
	var problem: String = SaveGame.apply(self, data)
	check("save: loading sends no puzzle news and leaves the dungeon settled (%s)" % str(news), problem == "" and news.is_empty() and dungeon.settled)
	for name in ["party_moved", "brazier_changed", "pile_changed", "plate_changed", "puzzle_solved"]:
		bus.disconnect(name, heard)
	await wait.call()
	check("save: loaded inside, the room is still sealed and shut", player.cell == inside and DungeonMap.is_sealed(door) and DungeonMap.is_sealed(gate) and not DungeonMap.open_doors.has(door) and not DungeonMap.open_doors.has(gate))
	dungeon.open_door(door)
	check("save: the saved seal came back, the unsaved one did not", DungeonMap.seals.smoke_room.has("puzzle") and not DungeonMap.seals.smoke_room.has("ambush") and not DungeonMap.open_doors.has(door))
	check("save: the puzzle stays solved, the reliquary raised with its items once, the brazier lit", DungeonMap.puzzles_done.has("smoke_seal")
			and DungeonMap.reliquaries.has(by_gate) and dungeon.pile_at(by_gate).size() == 1 and dungeon.item_at(by_gate).count == 2 and DungeonMap.brazier_lit[bowl_a] and not DungeonMap.brazier_lit[bowl_b])
	var show: Node = dungeon.seal_show
	check("save: the seals, the glow and an open chest are there at once, with no show", show.door_seals.size() == DungeonMap.sealed_doors.size() and show.glows.has("smoke_room")
			and show.chests.has(by_gate) and show.chests[by_gate].sprite.frame == 1 and not dungeon.reliquary_rising(by_gate) and dungeon.items[by_gate].sprite.visible and show.effects.is_empty())
	dungeon.unseal_area("smoke_room")
	dungeon.open_door(door)
	await wait.call()
	check("save: and unsealing works after the load", DungeonMap.open_doors.has(door))
	var bad: Dictionary = data.duplicate(true)
	bad.dungeon["seals"] = [5]
	check("save: damaged seals are refused", SaveGame.apply(self, bad) != "")

	# Level changes: neither a dungeon being built nor one left behind checks a puzzle.
	var waiting := [{"id": "smoke_stale", "when": [{"kind": "flag", "name": "smoke.stale"}], "then": [{"kind": "set_flag", "name": "smoke.fired"}]}]
	DungeonMap.PUZZLES = waiting
	DungeonMap.set_flag("smoke.stale", true)
	dungeon.settled = false
	check("level: a dungeon being built or loaded checks nothing", Puzzles.check(dungeon).is_empty())
	dungeon.settled = true
	DungeonMap.use_level("")  # Another level is put in place; the old dungeon is still in the tree.
	DungeonMap.PUZZLES = waiting
	DungeonMap.set_flag("smoke.stale", true)
	bus.fight_ended.emit()
	check("level: a dungeon left behind checks nothing, from news or a direct call", Puzzles.check(dungeon).is_empty() and not DungeonMap.puzzles_done.has("smoke_stale"))
	await _rebuild()
	DungeonMap.set_flag("smoke.stale", true)
	check("level: the new dungeon does", Puzzles.check(dungeon) == ["smoke_stale"])
	DungeonMap.use_level("")


## The shockwave: a Fireball explosion starts a ring (a Magic Missile impact a smaller one) that is gone after shock_seconds; Reduce flashing (with
## shock_reduced_scale 0) starts none.
func _check_shockwave() -> void:
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	var wave: Node = root.find_child("Shockwave", true, false)
	var fx: Node = get_first_node_in_group("spell_effects")
	check("shockwave: the layer is in the dungeon view", wave != null and wave.get_viewport() is SubViewport)
	if wave == null or fx == null:
		return
	var before: int = wave.started
	fx.explosion(SPOT + Vector2i(2, 0))
	check("shockwave: a Fireball explosion starts one", wave.started == before + 1 and wave.rect.visible)
	await create_timer(SpellEffectsConfig.get_config().shock_seconds + 0.15).timeout
	check("shockwave: it is over after shock_seconds", wave.waves.is_empty() and not wave.rect.visible)
	before = wave.started
	fx._missile_impact(SPOT + Vector2i(2, 0))
	var c: Resource = SpellEffectsConfig.get_config()
	check("shockwave: a Magic Missile impact starts a smaller one", wave.started == before + 1 and wave.waves.size() > 0 			and wave.waves[-1].strength < c.shock_strength and wave.waves[-1].size < 1.0)
	await create_timer(c.shock_seconds + 0.15).timeout
	Settings.reduce_flashing = true
	before = wave.started
	fx.explosion(SPOT + Vector2i(2, 0))
	check("shockwave: none with Reduce flashing", wave.started == before)
	Settings.reduce_flashing = false


func _check_rat() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	var def: Resource = load("res://data/monsters/plague_rat.tres")
	check("rat: tier 1, 5 HP, attack 2, defence 1, bites for 1-3", def.tier == 1 and def.max_hp == 5 and def.attack == 2 and def.defence == 1 			and def.damage_min == 1 and def.damage_max == 3)
	check("rat: a blow every 1.4 s, a step every 0.7 s, fears fire", is_equal_approx(def.attack_interval, 1.4) and is_equal_approx(def.step_interval, 0.7) and def.fears_fire)
	var nest: Array = DungeonMap.MONSTERS.filter(func(e): return e.def == "res://data/monsters/plague_rat.tres").map(func(e): return e.cell)
	check("rat: three nest in the cave, and no skeleton stands at (9,18)", nest.size() == 3 and Vector2i(8, 17) in nest 			and DungeonMap.MONSTERS.filter(func(e): return e.cell == Vector2i(9, 18)).is_empty())
	check("rat: its bite effect sheet exists", load("res://art/spells/hit_fx/rat_bite_sheet.png") != null and def.hit_effect == "rat_bite")
	# A bite: 20% of landed blows leave the food sickness (6 HP over 6 s).
	var rat: Node = _monster("plague_rat", AHEAD_1)
	rat.move_wait = 999.0
	rat.attack_cooldown = 999.0
	var landed := 0
	var sick := 0
	var sick_ok := true
	var shown := false
	for i in 400:
		_rest_everyone()
		var before: int = _total_hp()
		party.take_hit_from(rat)
		if _total_hp() < before:
			landed += 1
			for m in party.members:
				if m.sick_left > 0.0:
					sick += 1
					sick_ok = sick_ok and is_equal_approx(m.sick_left, 6.0) and is_equal_approx(m.sick_rate, 1.0)
			shown = shown or get_first_node_in_group("hud").lines.any(func(l): return str(l.text).contains("The bite festers"))
	check("rat: about one landed bite in five makes a hero sick (%d of %d)" % [sick, landed], landed > 100 and float(sick) / landed > 0.12 and float(sick) / landed < 0.28)
	check("rat: a sick bite gives 6 HP over 6 s, and the log says so", sick_ok and shown)
	_rest_everyone()
	var tough: Node = _monster("skeleton", AHEAD_2)
	var plain := 0
	for i in 100:
		_rest_everyone()
		tough.move_wait = 999.0
		party.take_hit_from(tough)
		for m in party.members:
			plain += 1 if m.sick_left > 0.0 else 0
	check("rat: no other monster's bite makes anyone sick", plain == 0)
	dungeon.clear_monsters()
	# A bear trap catches it like any tier 1 monster: held for the full time, no oozing through.
	_rest_everyone()
	var trap_def: Resource = load("res://data/items/bear_trap.tres")
	var traps: Node = get_first_node_in_group("traps")
	var saved_break: float = trap_def.break_chance
	trap_def.break_chance = 0.0
	traps.caught.clear()
	dungeon.set_pile(AHEAD_1, [])
	traps.arm(AHEAD_1, trap_def, -1)
	var caught: Node = _monster("plague_rat", AHEAD_2, 40)
	caught.move_wait = 999.0
	caught.attack_cooldown = 999.0
	caught._step(Vector2i(-1, 0))
	await create_timer(0.45).timeout
	check("rat: a bear trap catches it and holds it the full %.1f s (%.1f)" % [trap_def.trap_seconds, caught.status_left("held")],
			caught.has_status("held") and absf(caught.status_left("held") - trap_def.trap_seconds) < 0.5 and traps.armed_at(AHEAD_1) == null)
	trap_def.break_chance = saved_break
	dungeon.clear_monsters()
	dungeon.set_pile(AHEAD_1, [])
	traps.caught.clear()
	# What it leaves: raw rat meat, 40% of the time.
	var meat: Resource = load("res://data/items/raw_rat_meat.tres")
	check("rat: it drops raw rat meat 40% of the time", def.drop_item == meat and is_equal_approx(def.drop_chance, 0.4))
	var drops := 0
	for i in 150:
		var r: Node = _monster("plague_rat", AHEAD_1)
		r.move_wait = 999.0
		r._drop_loot()
		if dungeon.item_at(AHEAD_1) != null:
			drops += 1
		dungeon.set_pile(AHEAD_1, [])
		dungeon.clear_monsters()
	check("rat: the drops come about 40%% of the time (%d of 150)" % drops, drops > 40 and drops < 80)
	# The meat: 6 HP over 6 s, and half the time the food sickness.
	check("meat: 6 HP over 6 s, 50% sickness of 6 HP over 6 s", meat.food_heal == 6 and is_equal_approx(meat.food_seconds, 6.0) and is_equal_approx(meat.food_sick_chance, 0.5) 			and meat.food_sick_damage == 6 and is_equal_approx(meat.food_sick_seconds, 6.0))
	var sick_eats := 0
	for i in 200:
		_rest_everyone()
		var eater = party.members[0]
		eater.hp = eater.base.max_hp - 10
		party.eat(0, meat)
		sick_eats += 1 if eater.sick_left > 0.0 else 0
	check("meat: eaten raw it makes half the eaters sick (%d of 200)" % sick_eats, sick_eats > 70 and sick_eats < 130)
	_rest_everyone()
	await create_timer(0.1).timeout


func _check_food() -> void:
	_rest_everyone()
	var bread: Resource = load("res://data/items/stale_bread.tres")
	var eater = party.members[0]
	eater.hp = eater.base.max_hp - 10
	var before: int = eater.hp
	var result: Dictionary = party.eat(0, bread)
	check("eating is accepted and does not heal at once", result.used and eater.hp == before)
	await create_timer(3.0).timeout
	check("food heals over time (+%d HP in 3 s)" % (eater.hp - before), eater.hp > before and eater.hp < before + bread.food_heal)
	check("the meal is still working", eater.food_left > 0.0)
	eater.hp = eater.base.max_hp
	check("a healthy hero is not hungry", not party.eat(0, bread).used)


func _check_resurrection() -> void:
	_rest_everyone()
	var scroll: Resource = load("res://data/items/scroll_resurrection.tres")
	check("the scroll does nothing for the living", not party.revive(2, scroll).used)
	var fallen = party.members[2]
	fallen.hp = 0
	party.hp_changed.emit(2)
	var result: Dictionary = party.revive(2, scroll)
	var expected: int = fallen.base.max_hp if fallen.def.magic == 2 else maxi(1, ceili(fallen.base.max_hp * scroll.revive_percent / 100.0))
	check("a Scroll of Resurrection raises a dead hero", result.used and fallen.is_alive() and fallen.hp == expected)
	check("the raised hero returns with no mana", is_zero_approx(fallen.mana))
	check("event: hero_revived once, naming the hero", _sent_once("hero_revived", [fallen.hero_index, true]))


# --------------------------------------------------------------------------
# The world: items, levers, doors, walls, puzzles (and their GameEvents signals)
# --------------------------------------------------------------------------

## A locked door other than the closet used by the save test, and an open tile to stand on facing it: [door, stand, facing].
func _a_locked_door() -> Array:
	var dirs: Array = player.DIRS
	for y in DungeonMap.MAP.size():
		for x in DungeonMap.MAP[y].size():
			var door := Vector2i(x, y)
			if DungeonMap.MAP[y][x] != 3 or door == CLOSETS[1] + Vector2i(0, 1):
				continue
			for facing in 4:
				var stand: Vector2i = door - dirs[facing]
				if not DungeonMap.is_blocked(stand):
					return [door, stand, facing]
	return []


func _check_world_events() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	var cursor: Node = get_first_node_in_group("cursor")

	# Picking an item up off the floor, then putting it back.
	player.restore(SWORD_TILE - Vector2i(0, 1), 2)  # North of it, facing south.
	var sword = dungeon.item_at(SWORD_TILE)
	player._click_item()
	check("a click picks the item in front up onto the cursor", sword != null and cursor.is_holding() and dungeon.item_at(SWORD_TILE) == null)
	check("event: item_picked_up once, naming the item and how many", sword != null and _sent_once("item_picked_up", [sword.def, 1]))
	player._click_item()
	check("a second click puts it back, with no event", not cursor.is_holding() and dungeon.item_at(SWORD_TILE) != null and events.item_picked_up.size() == 1)

	# A lever.
	dungeon.pull_lever(Vector2i(LEVER.x, LEVER.y), LEVER.z)
	check("event: lever_pulled once, naming the lever and that it is on", dungeon.lever_on.get(LEVER, false)
			and _sent_once("lever_pulled", [Vector2i(LEVER.x, LEVER.y), LEVER.z, true]))

	# A key on a locked door.
	var spot := _a_locked_door()
	check("setup: floor 1 has a second locked door", not spot.is_empty())
	if not spot.is_empty():
		party.add_to_backpack(0, ItemStack.of(load("res://data/items/key.tres"), 1))
		player.restore(spot[1], spot[2])
		player._interact()
		check("a key unlocks the door", DungeonMap.unlocked_doors.has(spot[0]) and party.take_key() == null)
		check("event: door_unlocked once, naming the door", _sent_once("door_unlocked", [spot[0]]))
		player._interact()
		check("the unlocked door sends no second event", events.door_unlocked.size() == 1)

	# A cracked wall.
	check("the cracked wall breaks", dungeon.break_wall(CRACKED_WALL, false) and not DungeonMap.is_wall(CRACKED_WALL))
	check("event: wall_broken once, naming the wall", _sent_once("wall_broken", [CRACKED_WALL]))
	check("a broken wall cannot break again", not dungeon.break_wall(CRACKED_WALL, false) and events.wall_broken.size() == 1)

	# A corrupted wall, and the puzzle that hangs on it.
	check("the corrupted wall starts to burn away", dungeon.purify_wall(THICK_CORRUPTION))
	var waited := 0.0
	while not DungeonMap.purified.has(THICK_CORRUPTION) and waited < 15.0:
		await create_timer(0.25).timeout
		waited += 0.25
	check("the corrupted wall is gone (%.1f s)" % waited, not DungeonMap.is_wall(THICK_CORRUPTION))
	check("event: wall_purified once, naming the wall", _sent_once("wall_purified", [THICK_CORRUPTION]))
	check("event: puzzle_solved once, naming the puzzle", DungeonMap.puzzles_done.has("nook_blessing") and _sent_once("puzzle_solved", ["nook_blessing"]))
	player.restore(SPOT, EAST)


## Party.hurt and Party.heal directly: the one path every HP change takes. Last, because it ends in a wipe.
func _check_hurt_and_heal() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	var m = party.members[0]
	var died_before: int = events.hero_died.size()
	var hurt_before: int = events.hero_hurt.size()
	check("hurt takes the HP and reports what was lost", party.hurt(m, 5, "test") == 5 and m.hp == m.base.max_hp - 5)
	check("heal never goes above the maximum", party.heal(m, 99, "test") == 5 and m.hp == m.base.max_hp)
	check("heal at full health does nothing", party.heal(m, 3, "test") == 0)
	check("hurt that cannot kill leaves the last HP", party.hurt(m, 999, "test", false) == m.base.max_hp - 1 and m.hp == 1 and m.is_alive())
	check("no death so far", events.hero_died.size() == died_before and events.hero_hurt.size() == hurt_before + 2)

	# Sickness goes through the same path and never kills.
	m.hp = 3
	m.sick_left = 2.0
	m.sick_rate = 6.0
	m.sick_acc = 0.0
	await create_timer(1.5).timeout
	check("sickness hurts but stops at 1 HP", m.hp == 1 and m.is_alive() and events.hero_died.size() == died_before)
	check("event: hero_hurt names sickness as the source", events.hero_hurt.any(func(e): return e[2] == "sickness" and e[0] == m.hero_index))
	m.sick_left = 0.0

	# A killing blow: buffs end, the dead are not healed, a resurrection is.
	_rest_everyone()
	_cast("shield", 0)
	check("setup: the hero has a buff", not m.buffs.is_empty())
	check("hurt can kill", party.hurt(m, 999, "test") == m.base.max_hp and not m.is_alive())
	check("death ends the hero's buffs", m.buffs.is_empty())
	check("event: hero_died for that death", events.hero_died.size() == died_before + 1 and events.hero_died[-1][0] == m.hero_index)
	check("hurting or healing the dead does nothing", party.hurt(m, 5, "test") == 0 and party.heal(m, 5, "test") == 0 and m.hp == 0)
	check("heal can raise the dead only when told to", party.heal(m, 4, "test", true) == 4 and m.hp == 4)

	# Everyone dead: Game over, once.
	var wipes := [0]
	party.wiped.connect(func(): wipes[0] += 1)
	for other in party.members:
		party.hurt(other, 999, "test")
	check("the party is wiped", party.is_wiped())
	await process_frame
	await process_frame
	var game_over: Node = get_first_node_in_group("game_over")
	check("a wipe shows Game over, once", wipes[0] == 1 and game_over != null and game_over.visible and paused)
	paused = false


## Hero names and class ids (docs/code_review.md step 3): the player reads the hero's own name; banter and item rules use the class id.
## Shared XP on floor 1: the design's curve, a secret wall pays, a solved puzzle pays once, and a camp lands the waiting level.
func _check_xp() -> void:
	var DM := load("res://scripts/dungeon_map.gd")
	var bus := root.get_node("GameEvents")
	for m in party.members:
		party._set_level(m, 1)
		m.hp = mini(maxi(1, m.hp), m.base.max_hp)
	party.xp = 0
	party.xp_awards.clear()
	check("floor 1 has a shield in room 3", DM.ITEMS.any(func(e): return e.cell == Vector2i(13, 10) and str(e.def).ends_with("/shield.tres")))
	check("floor 1 has a quiver beside the bow in room 2", DM.ITEMS.any(func(e): return e.cell == Vector2i(19, 9) and str(e.def).ends_with("/quiver.tres")))
	check("floor 1 has two bedrolls to camp with", (DM.ITEMS + DM.REMAINS).filter(func(e): return str(e).contains("/bedroll.tres")).size() == 2)
	check("xp: twenty levels, 100 for the second", party.curve().size() == 20 and party.curve()[1] == 100)
	check("xp: floor 1 names its two hidden rooms", DM.SECRETS.has(Vector2i(2, 6)) and DM.SECRETS.has(Vector2i(16, 4)) and not DM.SECRETS.has(Vector2i(7, 9)))
	bus.wall_broken.emit(Vector2i(2, 6))
	bus.wall_purified.emit(Vector2i(16, 4))
	bus.wall_purified.emit(Vector2i(7, 9))  # The shortcut: no room hidden.
	await create_timer(0.1).timeout
	check("xp: 40 for each hidden room opened, nothing for a shortcut", party.xp == 80 and party.xp_awards == [[40, "secret"], [40, "secret"]])
	party.add_xp(70, "test")
	check("xp: 150 earns level 2, which waits", party.earned_level() == 2 and party.members.all(func(m): return m.level == 1 and party.level_up_ready(m)))
	# 7i.3: at the fire the levels land one hero at a time.
	var Levelling := load("res://scripts/levelling.gd")
	var camp: Node = get_first_node_in_group("camp")
	var hp_before: Array = party.members.map(func(m): return m.base.max_hp)
	check("camp levels: a camp is made", camp != null and camp.begin())
	camp._process(5.0)
	check("camp levels: nobody levels by themselves, however long they rest", party.members.all(func(m): return m.level == 1) and not camp.levelling() and camp.waiting().size() == 4)
	var audio: Node = get_first_node_in_group("audio")
	var heard_from: int = audio.played.size() if audio != null else 0
	camp.level_all()  # The main fire.
	var first = party.members[0]
	var screen: Control = camp.screen
	check("camp levels: the first hero takes theirs on the level-up screen, the rest still wait", first.level == 2 and party.members[1].level == 1
			and screen.visible and screen.name_label.text == first.name() and screen.level_label.text == "LEVEL 1 -> LEVEL 2")
	var hp_row: Dictionary = screen.rows[0]
	check("camp levels: HP old -> new (%d -> %d), counting from the old" % [hp_row.from, hp_row.to], hp_row.label.text == "HP" and hp_row.from == hp_before[0]
			and hp_row.to == first.base.max_hp and hp_row.new.text == str(hp_before[0]) and not hp_row.tick.visible)
	screen._process(0.45)
	var halfway: String = hp_row.new.text
	screen._process(0.4)
	check("camp levels: the gain rolls up, then its tick lands (%s then %s)" % [halfway, hp_row.new.text], halfway != str(hp_row.from) and halfway != str(hp_row.to)
			and hp_row.new.text == str(hp_row.to) and hp_row.tick.visible)
	var rest_at: float = camp.elapsed
	camp._process(20.0)
	check("camp levels: the screen waits for NEXT, and the rest waits with it", screen.visible and party.members[1].level == 1 and camp.elapsed == rest_at)
	check("camp levels: no perk at level 2", screen.perk_boxes.is_empty())
	screen._process(2.0)
	check("camp levels: the hero's line at the end (%s)" % screen.line_label.text, screen.line_label.text.begins_with(first.name() + ": ") and screen.line_label.visible)
	var heard: Array = audio.played.slice(heard_from) if audio != null else []
	check("camp levels: a soft tick as each number lands, one low chime at the end, no jingle (%s)" % [heard], audio == null or (heard.has("level_tick")
			and heard.count("level_chime") == 1 and not heard.has("level_complete")))
	check("camp levels: the embers and the warm pool are on the page", screen.fx.size() == 2)
	var settings_script: Script = load("res://scripts/settings.gd")
	var was_reduced: bool = settings_script.reduce_flashing
	settings_script.reduce_flashing = true
	var looks := []
	for i in 6:
		screen._process(0.17)
		looks.append([screen.portrait.self_modulate, screen.fx[0].atlas.region])
	check("camp levels: Reduce flashing holds the warmth and the pool still", looks.all(func(l): return l == looks[0]))
	settings_script.reduce_flashing = was_reduced
	screen.press_next()
	var pts: Node = screen.points
	check("camp levels: NEXT turns the page to that hero's points", screen.visible and screen.mode == "points" and pts.visible
			and pts.member == first and screen.name_label.text == first.name() and party.members[1].level == 1 and not screen.next_button.visible)
	var keys: Array = Array(first.def.key_scores)
	check("camp levels: the key scores carry the gold marker, the rest none", Levelling.SCORES.all(func(k): return (pts.rows[k].marker.modulate.a > 0.0) == (k in keys)))
	check("camp levels: a hint on hover, in a line", Levelling.SCORES.all(func(k): return pts.rows[k].name.tooltip_text == Levelling.SCORE_HINTS[k] and Levelling.SCORE_HINTS[k].length() <= 42))
	pts.rows.wisdom.name.mouse_entered.emit()
	check("camp levels: the hovered score's hint shows across the page", pts.hint_label.visible and pts.hint_label.text == Levelling.SCORE_HINTS.wisdom)
	pts.rows.wisdom.name.mouse_exited.emit()
	check("camp levels: each score says what its next point gives", pts.rows.strength.next.text == "Next: +1 max damage"
			and pts.rows.intelligence.next.text.begins_with("No use"))
	check("camp levels: the numbers sit in the page's left column", pts.derived_box.get_parent() == screen.page and pts.derived_box.visible)
	var con_before: int = int(first.base.constitution)
	var hp_text: String = pts.derived.hp.text
	pts._move("constitution", 1)
	check("camp levels: a point moved shows at once, and nothing is spent (%s -> %s)" % [hp_text, pts.derived.hp.text], pts.derived.hp.text != hp_text
			and int(first.base.constitution) == con_before and first.points == Levelling.POINTS_PER_LEVEL)
	pts.reset()
	check("camp levels: RESET puts it back", pts.pending.is_empty() and pts.derived.hp.text == hp_text)
	var space := InputEventKey.new()
	space.physical_keycode = KEY_SPACE
	space.pressed = true
	pts._move("constitution", 1)
	screen._unhandled_input(space)
	check("camp levels: a stray Space spends nothing", screen.mode == "points" and first.points == Levelling.POINTS_PER_LEVEL)
	var enter := InputEventKey.new()
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	screen._unhandled_input(enter)
	check("camp levels: Enter confirms, and the next hero's level comes", int(first.base.constitution) == con_before + 1 and first.points == Levelling.POINTS_PER_LEVEL - 1
			and party.members[1].level == 2 and screen.mode == "level" and screen.name_label.text == party.members[1].name())
	screen._unhandled_input(space)
	check("camp levels: Space first finishes the count", screen.done and screen.visible and party.members[2].level == 1)
	screen._unhandled_input(space)
	check("camp levels: then NEXT opens their points", screen.mode == "points" and pts.member == party.members[1])
	pts.later()
	check("camp levels: LATER keeps them and moves on", party.members[1].points == Levelling.POINTS_PER_LEVEL and party.members[2].level == 2
			and screen.name_label.text == party.members[2].name() and screen.mode == "level")
	screen.press_skip()
	check("camp levels: SKIP ALL gives everyone left theirs at once", party.members.all(func(m): return m.level == 2) and not camp.levelling() and not screen.visible)
	camp.end(false)

	# An interrupted rest keeps its levels.
	party.add_xp(250, "test")  # 400: level 3.
	camp.begin()
	camp.end(true)
	check("camp levels: a rest ended without asking leaves them waiting", party.members.all(func(m): return m.level == 2 and party.level_up_ready(m)))
	camp.begin()
	camp.click_hero(1)
	check("camp levels: a click on a bed levels that hero alone", party.members[1].level == 3 and party.members[0].level == 2 and party.members[2].level == 2)
	camp.end(true)
	camp.begin()
	camp.level_all()
	camp.end(true)
	check("camp levels: once asked for, a rest broken mid-show still gives them", party.members.all(func(m): return m.level == 3))
	# A perk level: the perk's panel at the foot of the screen.
	for m in party.members:
		party._set_level(m, 2)
	camp.begin()
	camp.level_all()
	var first_perk: Dictionary = Levelling.perk_at(first.def, 3)
	screen.finish()
	check("camp levels: a new perk shows on the screen (%s)" % first_perk.get("name", "none"), not first_perk.is_empty() and screen.perk_boxes.size() == 1
			and screen.perk_box.visible and screen.perk_box.get_child(0) != null and screen.data.perks[0].text == first_perk.text and screen.data.perks[0].icon != null)
	check("camp levels: and the next hero waits for NEXT", party.members[1].level == 2)
	camp.end(false)
	check("camp levels: a rest ended mid-screen still gives the levels asked for", party.members.all(func(m): return m.level == 3) and not screen.visible)

	# A choice of two perks at a level: both show, NEXT waits for a pick, and the pick is kept (and saved).
	var real_def: Resource = first.def
	var two: Resource = real_def.duplicate()
	var other_perk: Resource = load("res://data/perks/firm_hand.tres").duplicate()
	other_perk.id = "test_choice"
	other_perk.display_name = "Test choice"
	other_perk.level = 3
	var both: Array[Resource] = real_def.perks.duplicate()
	both.append(other_perk)
	two.perks = both
	first.def = two
	party._set_level(first, 2)
	party.xp = maxi(party.xp, party.curve()[2])
	camp.begin()
	camp.click_hero(0)
	screen.finish()
	check("camp levels: a choice shows both perks and holds NEXT", screen.perk_boxes.size() == 2 and screen.needs_choice() and screen.next_button.disabled)
	screen.press_next()
	check("camp levels: NEXT does nothing until a perk is picked", screen.visible)
	screen.choose("test_choice")
	check("camp levels: once picked, NEXT is free", not screen.next_button.disabled)
	screen.press_next()
	check("camp levels: the picked perk is the hero's, the other is not", party.perks_of(first).size() == 1 and party.perks_of(first)[0].id == "test_choice"
			and first.perk_choices.get(3) == "test_choice")
	camp.end(false)
	var with_choice: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	first.perk_choices.clear()
	party.load_state(with_choice)
	check("camp levels: the choice is saved", first.perk_choices.get(3) == "test_choice" and party.perks_of(first)[0].id == "test_choice")
	first.perk_choices.clear()
	first.def = real_def

	for m in party.members:
		party._set_level(m, 1)
		m.hp = mini(m.hp, m.base.max_hp)
	party.xp = 0


## Ability points (7i.6): 5 a level, spent at camp, each score's effect counted from the class's starting value, saved.
## Class perks (7i.4): data on each class, unlocked at level 3, each doing its one thing through Party.perk_value.
## The perk ladder (docs/combat_design.md "The perk ladder"): a class's perks at 3, 5, 9, 13 and 17, a pick of two from level 5,
## every perk working through the system it touches. Each class has its own block.
func _check_perk_ladder() -> void:
	var dice_state: int = CombatRules.rng().state
	var by := {}
	for m in party.members:
		by[m.class_id()] = m
	await _check_fighter_perks(by)
	await _check_cleric_perks(by)
	await _check_thief_perks(by)
	await _check_mage_perks(by)
	var no_icon := []
	for f in DirAccess.get_files_at("res://data/perks"):
		if f.ends_with(".tres") and load("res://data/perks/" + f).icon == null:
			no_icon.append(f)
	check("perk ladder: every perk has its PixelLab icon %s" % [no_icon], no_icon.is_empty())
	_only_perks(by.fighter, ["cleave", "brutal", "iron_gut", "executioner"])
	var inv: Node = get_first_node_in_group("inventory")
	inv.show_screen(by.fighter.slot, true)
	await process_frame
	check("perk ladder: the sheet shows the newest perk and how many more (%s)" % inv.sheet.perk_label.text, inv.sheet.perk_label.text == "Perks: Executioner +4"
			and inv.sheet.perk_label.tooltip_text.split("\n").size() == 5)
	var perk_rows: Array = inv.details.perks_list.get_children()
	check("perk ladder: the details list all five with their icons, what each does in its tooltip", perk_rows.size() == 5
			and perk_rows.all(func(r): return r.get_child(0).get_child(0).texture != null) and perk_rows.any(func(r): return r.tooltip_text.begins_with("Cleave: "))
			and not inv.details.perks_label.visible)
	inv.hide_screen()
	for m in party.members:
		m.perk_choices.clear()
		party._set_level(m, 1)
		m.second_wind_used = false
		m.free_spell = false
	for key in DungeonMap.flags.keys():
		if str(key).begins_with("perk."):
			DungeonMap.flags.erase(key)
	party.fight.in_fight = false
	dungeon.clear_monsters()
	_rest_everyone()
	CombatRules.rng().state = dice_state


## The Barbarian (C.7): he stands in for the Fighter, and the party is put back as it was at the end.
func _check_barbarian() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	party.fight._end()
	var before: Dictionary = party.save_state()
	var LevellingScript: GDScript = load("res://scripts/levelling.gd")
	var hud: Node = get_first_node_in_group("party_hud")
	var b = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	b.def = load("res://data/party/barbarian.tres")
	b.start = LevellingScript.class_scores(b.def)
	b.hands = [null, null]
	party._set_level(b, 1)
	b.hp = party.stats(b).max_hp
	party.hp_changed.emit(b.slot)
	_check_ladder_shape(b)
	var full := []
	var on_full := func(hero): full.append(hero)
	root.get_node("GameEvents").rage_full.connect(on_full)
	party.set_process(false)  # (The clock is moved by hand.)

	check("barbarian: 40 HP, an empty bar", b.hp == 40 and b.rage == 0.0)
	party.fight.in_fight = true
	party.hurt(b, 10, "test")
	check("barbarian: a quarter of his HP fills half the bar (%.1f)" % b.rage, is_equal_approx(b.rage, 50.0))
	party._on_kill_perks(null, SPOT, b.hero_index)
	check("barbarian: a kill adds ten", is_equal_approx(b.rage, 60.0))
	party._on_kill_perks(null, SPOT, (b.hero_index + 1) % 4)
	check("barbarian: somebody else's adds none, and nobody else has a bar", is_equal_approx(b.rage, 60.0) and party.members.all(func(m): return m == b or m.rage == 0.0))
	party._tick_rage(2.0)
	check("barbarian: it holds during a fight", is_equal_approx(b.rage, 60.0))
	party.fight.in_fight = false
	party._tick_rage(2.0)
	check("barbarian: it drains 5 a second out of one", is_equal_approx(b.rage, 50.0))
	await process_frame
	await process_frame
	var p: Dictionary = hud.panels[b.slot]
	check("barbarian: the bar sits in the mana row, in blood red", p.mana_bar.modulate.a == 1.0 and is_equal_approx(p.mana_bar.value, 50.0) and p.mana_fill.bg_color == hud.RAGE_FILL)
	var inv: Node = get_first_node_in_group("inventory")
	inv.show_screen(b.slot, true)
	await process_frame
	check("barbarian: the sheet shows it", inv.sheet.rows.mana.name.text == "Rage" and inv.sheet.rows.mana.value.text == "50/100")
	inv.hide_screen()

	var horror: Node = _monster("horror", Vector2i(9, 13))
	party.grab_party(horror, player.cell)
	check("barbarian: (the party is held)", party.is_grabbed())
	b.rage = 100.0
	party._tick_rage(0.0)
	check("barbarian: a full bar ignites for 10 s and breaks the grip", b.raging_left == 10.0 and b.rage == 0.0 and not party.is_grabbed() and full == [b.hero_index])
	var cell_before: Vector2i = player.cell
	party.grab_party(horror, AHEAD_1)
	check("barbarian: raging, no tentacle drags the party", party.is_grabbed() and player.cell == cell_before and DungeonMap.player_cell == cell_before)
	party.release_grab("time")
	dungeon.clear_monsters()
	party.hurt(b, 5, "test")
	check("barbarian: nothing fills it while it burns", b.rage == 0.0)
	await process_frame
	await process_frame
	check("barbarian: the bar shows the time left, and the portrait is ringed", is_equal_approx(p.mana_bar.value, 100.0) and p.buff_ring.visible)

	var plain := _barbarian_blow(b, 0.0, "")
	check("barbarian: a raging blow does half as much again (%d, %d)" % [plain, _barbarian_blow(b, 10.0, "")], _barbarian_blow(b, 10.0, "") == ceili(plain * 1.5))
	b.raging_left = 10.0
	b.rage = 0.0
	var saved: Dictionary = party.save_state()
	b.raging_left = 0.0
	b.rage = 30.0
	var saved_part: Dictionary = party.save_state()
	party.load_state(saved)
	check("barbarian: a rage is saved", b.raging_left == 10.0 and party.validate_state(saved) == "")
	party.load_state(saved_part)
	check("barbarian: so is a part-full bar", b.rage == 30.0 and b.raging_left == 0.0)
	party._on_camp_perks()
	check("barbarian: a camp empties it", b.rage == 0.0)
	b.raging_left = 0.5
	party._tick_rage(1.0)
	check("barbarian: it burns out", b.raging_left == 0.0 and "rage burns out" in str(get_first_node_in_group("hud").last_message))

	# The nine perks.
	_only_perks(b, ["unstoppable", "thick_hide", "bad_temper", "too_angry_to_die"])
	b.rage = 0.0
	party._on_fight_started_perks()
	check("barbarian perks: Blood up, a fight starts with half a bar", b.rage == 50.0)
	check("barbarian perks: Unstoppable, 15 s", party.rage_seconds(b) == 15.0)
	b.rage = 0.0
	party._on_kill_perks(null, SPOT, b.hero_index)
	check("barbarian perks: Bad temper, a kill gives 15", is_equal_approx(b.rage, 15.0))
	b.raging_left = 5.0
	party.hurt(b, 9999, "test")
	check("barbarian perks: Too angry to die, 1 HP left while raging", b.hp == 1)
	b.raging_left = 0.0
	b.hp = party.stats(b).max_hp
	var knight: Node = _monster("knight", AHEAD_1)
	var hide := _blows_taken(b, knight)
	_only_perks(b, ["red_feast", "wide_swing", "roar", "berserk"])
	var bare := _blows_taken(b, knight)
	check("barbarian perks: Thick hide, about 15%% off every blow (%d against %d)" % [hide, bare], hide < bare * 0.92 and hide > bare * 0.78)
	b.hp = 10
	party._on_kill_perks(null, SPOT, b.hero_index)
	check("barbarian perks: Red feast, a kill heals a twentieth", b.hp == 10 + roundi(party.stats(b).max_hp * 0.05))
	b.hp = party.stats(b).max_hp
	dungeon.clear_monsters()

	var target: Node = _monster("troll", AHEAD_1)
	var beside: Node = _monster("troll", AHEAD_2)
	var t0: int = target.hp
	var b0: int = beside.hp
	b.raging_left = 10.0
	for i in 40:
		b.cooldown_left = 0.0
		party._melee(b, 0)
		if target.hp < t0:
			break
	await process_frame
	check("barbarian perks: Wide swing, half to the one beside (%d, %d)" % [t0 - target.hp, b0 - beside.hp], t0 > target.hp and b0 - beside.hp == ceili((t0 - target.hp) * 0.5))
	dungeon.clear_monsters()
	plain = _barbarian_blow(b, 0.0, "berserk")
	check("barbarian perks: Berserk, double (%d)" % plain, _barbarian_blow(b, 10.0, "berserk") == plain * 2)
	var small: Node = _monster("skeleton", AHEAD_1)
	small.attack_cooldown = 0.0
	b.raging_left = 0.0
	b.rage = 100.0
	party._tick_rage(0.0)
	check("barbarian perks: Roar, the monster beside the party flinches", small.attack_cooldown > 0.5)
	dungeon.clear_monsters()

	party.hurt(b, 9999, "test")
	check("barbarian: death ends the rage", b.hp == 0 and b.raging_left == 0.0 and b.rage == 0.0)
	party.set_process(true)
	root.get_node("GameEvents").rage_full.disconnect(on_full)
	party.load_state(before)
	for m in party.members:
		party.hp_changed.emit(m.slot)
	party.fight._end()
	_rest_everyone()
	check("barbarian: (the Fighter is back)", b.class_id() == "fighter" and b.level == 1)
	CombatRules.rng().state = dice_state


## The Bard (C.8): he stands in for the Thief, and the party is put back as it was at the end.
func _check_bard() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	party.fight._end()
	var before: Dictionary = party.save_state()
	var LevellingScript: GDScript = load("res://scripts/levelling.gd")
	var hud: Node = get_first_node_in_group("party_hud")
	var o = party.members.filter(func(m): return m.class_id() == "thief")[0]
	var f = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var mage = party.members.filter(func(m): return m.class_id() == "mage")[0]
	o.def = load("res://data/party/bard.tres")
	o.start = LevellingScript.class_scores(o.def)
	party._set_level(o, 1)
	o.hp = party.stats(o).max_hp
	o.mana = 10.0
	party.hp_changed.emit(o.slot)
	_check_ladder_shape(o)
	var march: Resource = o.def.abilities[0]
	var supper: Resource = o.def.abilities[1]
	var patience: Resource = o.def.abilities[2]
	var log := []
	var on_start := func(hero, song): log.append(["start", hero, song])
	var on_stop := func(hero, song): log.append(["stop", hero, song])
	var bus := root.get_node("GameEvents")
	bus.song_started.connect(on_start)
	bus.song_stopped.connect(on_stop)
	party.set_process(false)  # (The clock is moved by hand.)
	var sing := func(song: Resource) -> bool:
		o.cooldown_left = 0.0
		return party.cast(o.slot, party.ABILITY_HAND, song)
	var wait := func(m) -> float:
		party._start_cooldown(m)
		return m.cooldown_left

	# Starting, stopping, one at a time.
	var f_wait: float = wait.call(f)
	var o_wait: float = wait.call(o)
	check("bard: a song starts for 1 mana", sing.call(march) and o.mana == 9.0 and party.is_playing(o, march) and log == [["start", o.hero_index, "marching"]])
	check("bard: marching, every other hero waits 15% less, not he", is_equal_approx(wait.call(f), f_wait * 0.85) and is_equal_approx(wait.call(o), o_wait))
	party._tick_songs(3.0)
	check("bard: it drains 1 every 3 s", is_equal_approx(o.mana, 8.0))
	log.clear()
	check("bard: another song takes its place, with no goodbye", sing.call(supper) and o.songs.size() == 1 and party.is_playing(o, supper) and is_equal_approx(o.mana, 7.0) and log == [["start", o.hero_index, "supper"]])
	o.mana = 0.5
	check("bard: choosing it again stops it, whatever his mana", sing.call(supper) and o.songs.is_empty() and o.mana == 0.5 and o.cooldown_left == 0.0 and log[-1] == ["stop", o.hero_index, "supper"])
	check("bard: no mana, no song", not sing.call(march) and o.songs.is_empty())

	# What the other two do.
	var bread: Resource = load("res://data/items/stale_bread.tres")
	var eaten := func(m) -> int:  # The HP a loaf gives in its first 6 s.
		m.hp = 1
		party.eat(m.slot, bread)
		for i in 60:
			party._tick_food(m, 0.1)
		m.food_left = 0.0
		return m.hp - 1
	var plain_meal: int = eaten.call(f)
	var plain_own: int = eaten.call(o)
	o.mana = 10.0
	sing.call(supper)
	var sung_meal: int = eaten.call(f)
	check("bard: supper, food heals half as fast again, not his (%d, %d)" % [plain_meal, sung_meal], sung_meal > plain_meal and absf(sung_meal - plain_meal * 1.5) <= 1.0 and eaten.call(o) == plain_own)
	f.hp = 1
	party.eat(f.slot, bread)
	for i in 200:
		party._tick_food(f, 0.1)
	check("bard: ...the same amount in all (%d)" % (f.hp - 1), absi(f.hp - 1 - bread.food_heal) <= 1 and f.food_left == 0.0)
	sing.call(patience)
	mage.mana = 0.0
	o.mana = 5.0
	party._process(6.0)
	check("bard: patience, mana returns half as fast again to the others", is_equal_approx(mage.mana, 1.5))
	check("bard: ...and only as ever to him, so his song runs down", is_equal_approx(o.mana, 5.0 + 1.0 - 2.0))

	# What ends one.
	log.clear()
	o.mana = 0.1
	party._tick_songs(1.0)
	check("bard: no mana left, the song ends", o.songs.is_empty() and log.size() == 1)
	o.mana = 10.0
	sing.call(march)
	var horror: Node = _monster("horror", Vector2i(9, 13))
	party.grab_party(horror, player.cell)
	check("bard: a grab ends it, and none starts in one", o.songs.is_empty() and not sing.call(march) and o.mana == 9.0)
	party.release_grab("time")
	dungeon.clear_monsters()
	sing.call(march)
	party._on_camp_perks()
	check("bard: a camp ends it", o.songs.is_empty())
	sing.call(march)
	party.hurt(o, 9999, "test")
	check("bard: so does his death", o.hp == 0 and o.songs.is_empty())
	party.heal(o, 99, "revive", true)

	# The panel, the list and the save.
	o.mana = 10.0
	sing.call(patience)
	await process_frame
	await process_frame
	var p: Dictionary = hud.panels[o.slot]
	check("bard: a note and the song's own icon on his portrait", p.song_row.is_visible_in_tree() and p.song_row.get_child(2).visible and not p.song_row.get_child(3).visible
			and p.song_row.get_child(2).texture == load("res://art/spells/icons/patience_song.png") and not hud.panels[f.slot].song_row.visible)
	o.cooldown_left = 0.0
	o.mana = 0.2
	hud._on_abilities(o.slot)
	await process_frame
	await process_frame
	check("bard: the list says which one is on", hud.menu != null and hud.menu.rows.map(func(r): return r.cost.text) == ["1", "1", "ON"] and hud.menu.rows.all(func(r): return hud.menu.get_global_rect().grow(-10).encloses(r.cost.get_global_rect())) and not hud.menu.rows[2].button.disabled and hud.menu.rows[0].button.disabled)
	hud.cancel_casting()
	var saved: Dictionary = party.save_state()
	party.stop_songs(o)
	log.clear()
	party.load_state(JSON.parse_string(JSON.stringify(saved)))
	check("bard: a song is saved, and a load makes no news", party.is_playing(o, patience) and log.is_empty() and party.validate_state(saved) == "")
	var older: Dictionary = saved.duplicate(true)
	for h in older.heroes:
		h.erase("songs")
	check("bard: an older save has none", party.validate_state(older) == "")
	party.load_state(older)
	check("bard: ...and loads silent", o.songs.is_empty())
	older.heroes[0].songs = [{"spell": 3}]
	check("bard: damaged ones are refused", party.validate_state(older) != "")

	# The nine perks.
	o.hp = 1
	_only_perks(o, ["crescendo", "sour_note", "understudy", "medley"])
	o.mana = 20.0
	sing.call(march)
	o.mana = 10.0
	party._tick_songs(4.0)
	check("bard perks: Encore, 1 mana every 4 s", is_equal_approx(o.mana, 9.0))
	check("bard perks: Crescendo, a quarter stronger", is_equal_approx(wait.call(f), f_wait * (1.0 - 0.15 * 1.25)))
	check("bard perks: Medley, two at once, each draining", sing.call(supper) and o.songs.size() == 2)
	o.mana = 10.0
	party._tick_songs(4.0)
	check("bard perks: ...", is_equal_approx(o.mana, 8.0))
	await process_frame
	await process_frame
	check("bard perks: ...both on his portrait, which they fit", p.song_row.get_child(3).visible and p.song_row.get_child(3).position.x + 16 <= p.portrait.size.x)
	check("bard perks: ...a third takes the oldest's place", sing.call(patience) and o.songs.size() == 2 and not party.is_playing(o, march))
	party.stop_songs(o)
	var small: Node = _monster("skeleton", AHEAD_1)
	party.fight._end()  # (The grab above was one.)
	o.sour_used = false
	small.attack_cooldown = 0.0
	sing.call(march)
	check("bard perks: Sour note, nothing out of a fight", small.attack_cooldown == 0.0)
	party.stop_songs(o)
	party.fight.in_fight = true
	sing.call(march)
	check("bard perks: ...in one the monster beside flinches", small.attack_cooldown > 0.5)
	small.attack_cooldown = 0.0
	party.stop_songs(o)
	sing.call(march)
	check("bard perks: ...once a fight", small.attack_cooldown == 0.0)
	party.fight.in_fight = false
	party.stop_songs(o)
	dungeon.clear_monsters()
	check("bard perks: Understudy, a quarter of blows miss him", is_equal_approx(o.def.dodge + party.perk_value(o, "dodge"), 0.25))

	_only_perks(o, ["rousing_chorus", "hearty_supper", "deep_lungs", "finale"])
	o.mana = 20.0
	var target: Node = _monster("troll", AHEAD_1)
	target.blows_struck = 1
	var mods: Dictionary = party._attack_mods(f, target, null, false, false)
	sing.call(supper)
	check("bard perks: Rousing chorus, +5 to hit", party._attack_mods(f, target, null, false, false).hit == mods.hit + 5)
	f.hp = 1
	o.hp = 1
	for i in 1100:
		party._tick_songs(0.1)
		o.mana = 20.0
	check("bard perks: Hearty supper, a share of HP every 5 s, not his (%d)" % f.hp, absi(f.hp - 1 - int(party.stats(f).max_hp * 0.01 * 22)) <= 1 and o.hp == 1)
	check("bard perks: Finale, nothing while it plays", party.finale_left == 0.0)
	party.stop_songs(o)
	check("bard perks: ...+10 crit for all for 8 s when it ends", party.finale_left == 8.0 and party._attack_mods(f, target, null, false, false).crit == mods.crit + 10)
	party._tick_songs(8.1)
	check("bard perks: ...and gone", party._attack_mods(f, target, null, false, false).crit == mods.crit)
	sing.call(march)
	party._tick_songs(19.0)
	party.stop_songs(o)
	check("bard perks: ...a short song has none", party.finale_left == 0.0)
	dungeon.clear_monsters()
	# No song for ever: even with both mana perks the bar runs down.
	o.mana = 20.0
	sing.call(march)
	var seconds := 0
	while not o.songs.is_empty() and seconds < 3600:
		party._process(1.0)
		seconds += 1
	check("bard perks: with Encore and Deep lungs a song still ends (%d s on 19 mana)" % seconds, seconds < 600 and seconds > 300)

	party.set_process(true)
	party.finale_left = 0.0
	bus.song_started.disconnect(on_start)
	bus.song_stopped.disconnect(on_stop)
	party.load_state(before)
	for m in party.members:
		party.hp_changed.emit(m.slot)
	party.fight._end()
	_rest_everyone()
	check("bard: (the Thief is back)", o.class_id() == "thief" and o.level == 1)
	CombatRules.rng().state = dice_state


## The Ranger (C.9): he stands in for the Thief, and the party is put back as it was at the end.
func _check_ranger() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	party.fight._end()
	var before: Dictionary = party.save_state()
	var LevellingScript: GDScript = load("res://scripts/levelling.gd")
	var bow: Resource = load("res://data/items/bow.tres")
	var arrow: Resource = load("res://data/items/arrow.tres")
	var r = party.members.filter(func(m): return m.class_id() == "thief")[0]
	var bow_was: Array = r.hands.duplicate()
	r.def = load("res://data/party/ranger.tres")
	r.start = LevellingScript.class_scores(r.def)
	r.hands = [ItemStack.of_kit(bow, 1), ItemStack.of_kit(load("res://data/items/quiver.tres"), 12)]
	party._set_level(r, 1)
	r.hp = party.stats(r).max_hp
	_check_ladder_shape(r)
	party.set_process(false)  # (The clock is moved by hand.)
	var smelled := []
	var on_smell := func(hero, monster, steps, side): smelled.append([hero, monster, steps, side])
	root.get_node("GameEvents").monster_smelled.connect(on_smell)

	# Tracking.
	var AHEAD_2 := SPOT + Vector2i(2, 0)
	var far: Node = _monster("skeleton", SPOT + Vector2i(3, 0))
	party._tick_tracking()
	check("ranger: nothing smelled 3 tiles off", party.scent.is_empty() and smelled.is_empty())
	dungeon.clear_monsters()
	far = _monster("skeleton", AHEAD_2)
	party._tick_tracking()
	party._tick_tracking()
	check("ranger: a monster 2 tiles ahead, said once: %s" % get_first_node_in_group("hud").last_message, party.scent == {"ahead": true} and smelled == [[r.hero_index, far, 2, "ahead"]])
	await process_frame
	await process_frame
	var mark: Node = get_first_node_in_group("scent_mark")
	check("ranger: the paw shows at the top of the view", mark.paws.ahead.visible and not mark.paws.left.visible and load("res://scripts/ui_layout.gd").VIEW.encloses(mark.paws.ahead.get_global_rect()))
	var kept: Dictionary = far.save_state()
	check("ranger: the monster remembers it, saved", kept.smelled)
	player.restore(SPOT, 1)
	party._tick_tracking()
	check("ranger: not behind him", party.scent.is_empty())
	player.restore(SPOT, EAST)
	r.hp = 0
	party._tick_tracking()
	check("ranger: the dead smell nothing", party.scent.is_empty())
	r.hp = party.stats(r).max_hp
	var map_was: Array = DungeonMap.MAP.duplicate(true)
	dungeon.clear_monsters()
	far = _monster("skeleton", AHEAD_2)
	DungeonMap.MAP[AHEAD_1.y][AHEAD_1.x] = 1
	party._tick_tracking()
	check("ranger: not through a wall", party.scent.is_empty())
	DungeonMap.MAP[AHEAD_1.y][AHEAD_1.x] = 2
	party._tick_tracking()
	check("ranger: nor a shut door", party.scent.is_empty())
	DungeonMap.open_doors[AHEAD_1] = true
	party._tick_tracking()
	check("ranger: but an open one", party.scent.has("ahead"))
	DungeonMap.open_doors.erase(AHEAD_1)
	DungeonMap.MAP = map_was.duplicate(true)
	dungeon.clear_monsters()
	var round_corner := AHEAD_1 + Vector2i(0, 1)
	var beside := SPOT + Vector2i(0, 1)
	for cell in [round_corner, beside]:
		DungeonMap.MAP[cell.y][cell.x] = 0
	DungeonMap.MAP[beside.y][beside.x] = 1
	far = _monster("skeleton", round_corner)
	party._tick_tracking()
	check("ranger: round the next corner", party.scent == {"ahead": true})
	dungeon.clear_monsters()
	DungeonMap.MAP[round_corner.y][round_corner.x] = 1
	DungeonMap.MAP[beside.y][beside.x] = 0
	far = _monster("skeleton", beside)
	party._tick_tracking()
	check("ranger: not beside him", party.scent.is_empty())
	_only_perks(r, [])
	party._tick_tracking()
	check("ranger perks: Keen nose does (%s)" % str(smelled[-1][3]), party.scent == {"right": true} and smelled[-1][2] == 1 and smelled[-1][3] == "right")
	dungeon.clear_monsters()
	DungeonMap.MAP = map_was
	far = _monster("skeleton", SPOT + Vector2i(3, 0))
	party._tick_tracking()
	check("ranger perks: ...and 3 tiles ahead", party.scent == {"ahead": true})
	dungeon.clear_monsters()
	party._tick_tracking()
	party._set_level(r, 1)
	root.get_node("GameEvents").monster_smelled.disconnect(on_smell)

	# The bow: +2 attack, damage by level, half the misses left behind.
	var floor_arrows := func() -> int:
		var n := 0
		for cell in dungeon.items:
			for stack in dungeon.items[cell].pile:
				if stack.def == arrow:
					n += stack.count
		return n
	var clear_arrows := func():
		for cell in dungeon.items.keys():
			dungeon.set_pile(cell, dungeon.items[cell].pile.filter(func(stack): return stack.def != arrow))  # (Also the ones under something else.)
	var shoot := func(times: int, target: Node) -> Dictionary:  # What a run of shots did to a monster too tough to die.
		var out := {"hits": 0, "low": 999, "high": 0, "spent": 0, "free": 0}
		for i in times:
			r.cooldown_left = 0.0
			r.hands[1].loaded = 40
			if target != null:
				target.hp = target.max_hp()
				target.statuses.clear()
			party._fire(r, 0)
			out.spent += 40 - r.hands[1].loaded
			if target != null and target.hp < target.max_hp():
				var done: int = target.max_hp() - target.hp
				out.hits += 1
				out.low = mini(out.low, done)
				out.high = maxi(out.high, done)
		return out
	check("ranger: shots do 3-9, +1 every other level", party.shot_damage(r, bow) == Vector2i(3, 9))
	party._set_level(r, 5)
	check("ranger: ...5-11 at level 5", party.shot_damage(r, bow) == Vector2i(5, 11))
	party._set_level(r, 20)
	check("ranger: ...13-19 at level 20", party.shot_damage(r, bow) == Vector2i(13, 19))
	party._set_level(r, 1)
	var floor_before: int = floor_arrows.call()
	var foe: Node = _monster("troll", AHEAD_1)
	foe.max_hp_override = 100000
	foe.hp = 100000
	CombatRules.seed_rng(909)
	var got: Dictionary = shoot.call(400, foe)
	var wanted: int = CombatRules.hit_chance(r.base.attack + 3, foe.scaled().defence) + party._attack_mods(r, foe, bow, false, true).hit
	check("ranger: +2 attack with a bow (%d%% hit, %d%% wanted)" % [got.hits / 4, wanted], absf(got.hits / 4.0 - wanted) < 7.0)
	var lying: int = floor_arrows.call() - floor_before
	check("ranger: half his misses lie on the floor (%d of %d)" % [lying, 400 - got.hits], got.spent == 400 and absf(lying / float(400 - got.hits) - 0.5) < 0.12)
	clear_arrows.call()
	r.def = load("res://data/party/thief.tres")
	shoot.call(40, foe)
	check("ranger: nobody else's do", floor_arrows.call() == 0)
	r.def = load("res://data/party/ranger.tres")

	# The nine perks. (The Thief's kit is back at the end.)
	_only_perks(r, ["volley", "hamstring", "waste_nothing", "bodkin"])
	got = shoot.call(30, foe)
	check("ranger perks: Volley, every third shot is free (%d spent)" % got.spent, got.spent == 20)
	check("ranger perks: Waste nothing, every paid arrow lies there, none from nothing (%d)" % floor_arrows.call(), floor_arrows.call() == 20)
	clear_arrows.call()
	r.base.attack = 0
	foe.def = foe.def.duplicate()
	foe.def.defence = 6
	got = shoot.call(400, foe)
	wanted = CombatRules.hit_chance(3 + 4, foe.scaled().defence) + party._attack_mods(r, foe, bow, false, true).hit
	check("ranger perks: Bodkin, 4 points of defence ignored (%d%% hit, %d%% wanted)" % [got.hits / 4, wanted], absf(got.hits / 4.0 - wanted) < 7.0)
	party._set_level(r, 17)
	r.base.crit_base = 200
	dungeon.clear_monsters()
	var small: Node = _monster("skeleton", AHEAD_1)
	small.max_hp_override = 5000
	small.hp = 5000
	for i in 60:
		if not small.has_status("slowed"):
			r.cooldown_left = 0.0
			r.hands[1].loaded = 40
			party._fire(r, 0)
	check("ranger perks: Hamstring, a crit slows it for 4 s", small.has_status("slowed") and is_equal_approx(small.status_left("slowed"), 4.0))
	dungeon.clear_monsters()
	clear_arrows.call()

	_only_perks(r, ["long_eye", "first_arrow", "camp_cook", "two_strings"])
	foe = _monster("troll", SPOT + Vector2i(6, 0))
	foe.max_hp_override = 100000
	foe.hp = 100000
	r.base.crit_base = -100
	got = shoot.call(60, foe)
	check("ranger perks: Long eye, 6 tiles; First arrow, half as much again (%d-%d)" % [got.low, got.high], got.hits > 10 and got.low >= ceili(11 * 1.5) and got.high <= ceili(17 * 1.5) and got.high > 17)
	foe.hp = 90000
	foe.set_process(false)  # (It stands where it is while the arrows below fly.)
	var most := 0
	for i in 40:
		var was: int = foe.hp
		r.hands[1].loaded = 40
		party._loose(r, bow, true)
		most = maxi(most, was - foe.hp)
	check("ranger perks: ...only on an unhurt one (%d)" % most, most > 0 and most <= 17)
	await create_timer(0.4).timeout  # (The second arrows still in the air.)
	var second := [0]
	r.hands[1].loaded = 40
	foe.hp = 100000
	CombatRules.seed_rng(77)
	for i in 100:
		r.cooldown_left = 0.0
		r.hands[1].loaded = 40
		party._fire(r, 0)
		second[0] += 40 - r.hands[1].loaded
	var fired_now: int = r.shots
	var hp_now: int = foe.hp
	await create_timer(0.4).timeout
	check("ranger perks: Two strings, more arrows follow, for nothing", second[0] == 100 and r.shots == fired_now and foe.hp < hp_now)
	var fighter = party.members.filter(func(m): return m.class_id() == "fighter")[0]
	var bread: Resource = load("res://data/items/stale_bread.tres")
	fighter.hp = 1
	party.eat(fighter.slot, bread)
	for i in 200:
		party._tick_food(fighter, 0.1)
	check("ranger perks: Camp cook, 12 HP from a loaf of 8, for anyone (%d)" % (fighter.hp - 1), absi(fighter.hp - 1 - roundi(bread.food_heal * 1.5)) <= 1)

	# The sheet and the points page say what a shot does.
	party._set_level(r, 1)
	var inv: Node = get_first_node_in_group("inventory")
	inv.show_screen(r.slot, true)
	await process_frame
	check("ranger: the sheet shows his shots", inv.sheet.rows.damage.value.text == "3-9")
	inv.hide_screen()

	dungeon.clear_monsters()
	clear_arrows.call()
	party.set_process(true)
	r.hands = bow_was
	r.shots = 0
	party.load_state(before)
	for m in party.members:
		party.hp_changed.emit(m.slot)
	party.fight._end()
	_rest_everyone()
	check("ranger: (the Thief is back)", r.class_id() == "thief" and r.level == 1)
	CombatRules.rng().state = dice_state


## The Monk (C.12): he stands in for the Fighter, and the party is put back as it was at the end.
func _check_monk() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	dungeon.oil.load_state({"slicks": [], "burning": []})  # (An earlier check's fire may still burn on this tile.)
	player.restore(SPOT, EAST)
	party.fight._end()
	var before: Dictionary = party.save_state()
	var LevellingScript: GDScript = load("res://scripts/levelling.gd")
	var monster_level: int = LevellingScript.monster_level
	var m = party.members.filter(func(o): return o.class_id() == "fighter")[0]
	if m.slot != 0:
		party.swap_positions(m.slot, 0)  # (Whatever order earlier checks left, he is in front.)
	var others: Array = party.members.filter(func(o): return o != m)
	m.def = load("res://data/party/monk.tres")
	m.start = LevellingScript.class_scores(m.def)
	m.hands = [null, null]
	m.armour = null
	m.backpack = []
	m.backpack.resize(24)
	for i in 10:
		m.backpack[i * 2] = ItemStack.of(load("res://data/items/%s.tres" % ["long_sword", "mace", "dagger", "war_hammer", "bow", "shield", "mace", "dagger", "bow", "mace"][i]), 1)
	for o in others:
		o.backpack.fill(null)
	party._set_level(m, 1)
	m.hp = party.stats(m).max_hp
	_check_ladder_shape(m)
	party.set_process(false)  # (The clock is moved by hand.)
	var log_line := func() -> String: return get_first_node_in_group("hud").last_message
	var lines: Array = get_first_node_in_group("hud").lines

	# The light pack.
	party.fit_pack(m)
	var passed_on: int = others.reduce(func(sum, o): return sum + o.backpack.filter(func(s): return s != null).size(), 0)
	check("monk: carries 8 things, the rest goes to the others", m.backpack.size() == 8 and not m.backpack.has(null) and passed_on == 2)
	m.backpack.fill(null)
	var key := ItemStack.of(load("res://data/items/key.tres"), 1)
	party.stow_in_backpack(key)
	check("monk: a key goes to somebody else: %s" % log_line.call(), m.backpack.count(null) == 8 and others.any(func(o): return o.backpack.any(func(s): return s != null and s.def.type == ItemDef.Type.KEY)))
	var pile := [ItemStack.of(load("res://data/items/mace.tres"), 1), ItemStack.of(load("res://data/items/stale_bread.tres"), 2)]
	var report: String = party.share_out(pile)
	check("monk: Take all passes him by: %s" % report, m.backpack.count(null) == 8 and not "Tam" in report and pile.all(func(s): return s.count == 0))
	check("monk: ...but one thing can be sent to him", party.pack_room_text(m, ItemStack.of(load("res://data/items/key.tres"), 1)) == "8 FREE" and party.pack_into(m, ItemStack.of(load("res://data/items/stale_bread.tres"), 1)) == 1)
	var stored: Dictionary = party.save_state()
	party.load_state(JSON.parse_string(JSON.stringify(stored)))
	check("monk: saved and loaded with his 8 slots, the others with 24", m.backpack.size() == 8 and m.backpack.count(null) == 7 and others.all(func(o): return o.backpack.size() == 24))
	m.backpack.fill(null)
	var screen: Node = get_first_node_in_group("inventory")
	screen.show_screen(m.slot, true)
	check("monk: the inventory shows 8 pack slots and a fist in his hands", screen.backpack_slots.filter(func(s): return s.modulate.a > 0.0).size() == 8 and screen.hand_slots[0].icon.texture.resource_path.ends_with("slot_fist.png") and screen.armour_slot.icon.texture == null)
	screen.show_screen(others[0].slot, true)
	check("monk: ...and 24 for the next hero", screen.backpack_slots.filter(func(s): return s.modulate.a > 0.0).size() == 24)
	screen.hide_screen()

	# Dodge and counter. (The blow is taken straight from the monster; his answer comes at the end of the frame.)
	var foe: Node = _monster("troll", AHEAD_1)
	foe.set_process(false)
	foe.max_hp_override = 1000000
	foe.hp = 1000000
	var struck := func(times: int) -> Dictionary:  # {landed, dodged, counters, damage}
		var out := {"landed": 0, "dodged": 0, "counters": 0, "most": 0, "waited": false}
		for i in times:
			m.hp = party.stats(m).max_hp
			for o in others:
				o.hp = 0
			m.cooldown_left = 5.0
			foe.hp = 1000000
			var seen: int = lines.size()
			var said_before := str(lines[-1]) if seen > 0 else ""
			party.take_hit_from(foe)
			var hurt: bool = m.hp < party.stats(m).max_hp
			var swayed: bool = "sways aside" in log_line.call()
			await process_frame
			var dealt: int = 1000000 - foe.hp
			out.landed += int(hurt)
			out.dodged += int(swayed)
			out.counters += int(dealt > 0)
			if dealt > 0 and get_first_node_in_group("hud").last_tone != "crit":
				out.most = maxi(out.most, dealt)
			out.waited = out.waited or m.cooldown_left != 5.0 or (dealt > 0 and not swayed)
		return out
	var plain: Dictionary = await struck.call(600)
	var share: float = float(plain.dodged) / (plain.dodged + plain.landed)
	check("monk: about 15%% of the blows that would land miss (%.2f)" % share, share > 0.10 and share < 0.20)
	check("monk: he strikes back, only after a dodge and at no cost of his own wait %s" % [plain], plain.counters > 0 and plain.counters <= plain.dodged and not plain.waited)
	check("monk: ...for his fists' damage (at most %d)" % plain.most, plain.most > 0 and plain.most <= party.stats(m).damage_max)
	party.sure_dodge = true
	var hud_lines := func(times: int) -> Dictionary: return await struck.call(times)
	party.grabbed_left = 5.0
	var held: Dictionary = await hud_lines.call(60)
	check("monk: held by tentacles he dodges nothing", held.dodged == 0 and held.landed > 0 and party.dodge_chance(m) == 0.0)
	party.grabbed_left = 0.0
	player.restore(SPOT, (EAST + 2) % 4)  # The troll is behind now.
	var behind: Dictionary = await hud_lines.call(30)
	check("monk: from behind he dodges but cannot strike back", behind.dodged > 0 and behind.counters == 0)
	player.restore(SPOT, EAST)
	var place: int = m.slot
	party.swap_positions(place, 2)
	var back: Dictionary = await hud_lines.call(30)
	check("monk: nor from the middle row", back.counters == 0)
	party.swap_positions(2, place)
	party.sure_dodge = false

	# The nine perks.
	_only_perks(m, [])
	check("monk perks: Still water, one in four", is_equal_approx(party.dodge_chance(m), 0.25))
	_only_perks(m, ["no_mind", "echo", "two_hands"])
	check("monk perks: No mind, 35%", is_equal_approx(party.dodge_chance(m), 0.35))
	party.sure_dodge = true
	var echoed: Dictionary = await hud_lines.call(400)
	check("monk perks: Echo, counters half as hard again (%d)" % echoed.most, echoed.most == ceili(party.stats(m).damage_max * 1.5))
	party.sure_dodge = false
	var twice := 0
	var landed := 0
	for i in 600:
		foe.hp = 1000000
		m.cooldown_left = 0.0
		party._melee(m, 0)
		landed += int(foe.hp < 1000000)
		twice += int("strikes again" in log_line.call())
	check("monk perks: Two hands, one landed blow in five is followed by another (%d of %d)" % [twice, landed], twice > landed * 0.13 and twice < landed * 0.27)
	_only_perks(m, ["open_hand", "iron_fist", "reed", "pressure_point"])
	var scaled: Object = foe.scaled()
	check("monk perks: Iron fist, 3 points of defence, never below none", party._striker(m, 0, null, scaled).attack == party.stats(m, 0).attack + mini(3, scaled.defence) and party._striker(m, 0, load("res://data/items/torch.tres"), scaled).attack == party.stats(m, 0).attack)
	check("monk perks: Reed, a fifth less", is_equal_approx(party.perk_value(m, "blow_soak"), 0.2))
	dungeon.clear_monsters()
	var guard: Node = _monster("skeleton_guard", AHEAD_1)
	guard.set_process(false)
	guard.max_hp_override = 1000000
	var flinched := false
	for i in 60:
		guard.hp = 1000000
		guard.attack_cooldown = 0.0
		party._bare_blow(m, guard, true)
		if guard.hp < 1000000:
			flinched = guard.attack_cooldown > 0.0
			break
	check("monk perks: Open hand, a counter makes a guard flinch: %s" % [str(lines[-1])], flinched)
	dungeon.clear_monsters()
	guard = _monster("skeleton_guard", AHEAD_1)
	guard.set_process(false)
	guard.max_hp_override = 1000000
	var tries := 0
	while tries < 100 and not guard.has_status("held"):
		guard.hp = 1000000
		party._press_point(m, guard, false)  # Not a critical hit: never.
		if guard.has_status("held"):
			tries = 1000
		party._press_point(m, guard, true)
		tries += 1
	check("monk perks: Pressure point, a critical hit holds it 2 s: %s" % log_line.call(), tries < 100 and is_equal_approx(guard.status_left("held"), 2.0))
	dungeon.clear_monsters()
	_only_perks(m, ["quiet_breath"])
	m.hp = 1
	party.fight._end()
	for i in 100:
		party._tick_calm(0.1)
	var mended: int = m.hp - 1
	check("monk perks: Quiet breath, 2%% of full HP every 5 s (%d in 10 s of %d)" % [mended, party.stats(m).max_hp], absf(mended - party.stats(m).max_hp * 0.04) <= 1.0 and mended > 0)
	party.fight.blow()
	m.hp = 1
	party._tick_calm(60.0)
	check("monk perks: ...not in a fight", m.hp == 1)

	dungeon.clear_monsters()
	party.set_process(true)
	party.load_state(before)
	LevellingScript.monster_level = monster_level
	for o in party.members:
		party.hp_changed.emit(o.slot)
	party.fight._end()
	_rest_everyone()
	check("monk: (the Fighter is back)", m.class_id() == "fighter" and m.level == 1 and m.backpack.size() == 24)
	CombatRules.rng().state = dice_state


## The Necromancer (C.10): he stands in for the Mage, and the party is put back as it was at the end.
func _check_druid() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	dungeon.oil.load_state({"slicks": [], "burning": []})
	player.restore(SPOT, EAST)
	party.fight._end()
	var before: Dictionary = party.save_state()
	var LevellingScript: GDScript = load("res://scripts/levelling.gd")
	var monster_level: int = LevellingScript.monster_level
	var m = party.members.filter(func(o): return o.class_id() == "cleric")[0]
	if m.slot != 0:
		party.swap_positions(m.slot, 0)
	var other = party.member(1)
	m.def = load("res://data/party/druid.tres")
	m.start = LevellingScript.class_scores(m.def)
	for o in party.members:
		o.hands = [null, null]
	m.hands = [ItemStack.of(load("res://data/items/torch.tres"), 1), null]
	m.armour = ItemStack.of(load("res://data/items/leather_armour.tres"), 1)
	m.quick = [ItemStack.of(load("res://data/items/healing_potion.tres"), 2), null]
	party._set_level(m, 1)
	m.hp = party.stats(m).max_hp
	_check_ladder_shape(m)
	party.end_holy_light(true)
	party.set_process(false)  # (The clock is moved by hand.)
	var hud: Node = get_first_node_in_group("hud")
	var spells := {}
	for k in ["poultice", "reclaim", "bear_shape", "wolf_shape", "change_back"]:
		spells[k] = load("res://data/spells/%s.tres" % k)
	var put := func(k: String, on := 0) -> bool:
		m.mana = 30.0
		m.cooldown_left = 0.0
		return party.cast(m.slot, party.ABILITY_HAND, spells[k], on)

	# Bear and wolf.
	var own = party.stats(m)
	check("druid: her four abilities, and no praying", party.spells_in(m.slot, party.ABILITY_HAND).size() == 4 and not party._prays(m) and not party.can_equip(m, load("res://data/items/holy_symbol.tres")))
	var lit: float = party.light_level()
	check("druid: Bear, 3 mana, 30 s, and her wait starts: %s" % hud.lines[-1], put.call("bear_shape") and m.mana == 27.0 and m.cooldown_left > 0.0 and is_equal_approx(m.shape_left, 30.0))
	var bear = party.stats(m)
	check("druid: a bear is 4 / 6 / 3-9 / 2, her armour and torch count for nothing (%d %d %d-%d %d)" % [bear.attack, bear.defence, bear.damage_min, bear.damage_max, bear.speed],
			[bear.attack, bear.defence, bear.damage_min, bear.damage_max, bear.speed] == [4, 6, 3, 9, 2] and bear.max_hp == own.max_hp)
	check("druid: her torch is out and the log says so", lit > 0.0 and party.light_level() == 0.0 and hud.lines.slice(-4).any(func(l): return "goes out as fur comes in" in str(l)))
	var burn: float = m.hands[0].seconds_left()
	party._tick_lights(m, 5.0)
	check("druid: ...keeping its time", m.hands[0].seconds_left() == burn)
	check("druid: her portrait is the bear's", m.portrait().resource_path.ends_with("druid/bear.png") and m.portrait("hurt").resource_path.ends_with("bear_hurt.png"))
	check("druid: only Change back on her list", party.spells_in(m.slot, party.ABILITY_HAND) == [spells.change_back] and not put.call("poultice"))
	m.hp = 5
	var cursor: Node = get_first_node_in_group("cursor")
	check("druid: no quick slot", not party.use_quick(m.slot, 0).used and m.quick[0].count == 2 and "paws" in hud.last_message)
	check("druid: no potion or food by any other way", not party.use_item(m.slot, load("res://data/items/healing_potion.tres")).used and not party.eat(m.slot, load("res://data/items/stale_bread.tres")).used)
	check("druid: nothing taken from or put in her paws", party.lift_from_hand(m.slot, 0, cursor) != "" and m.hands[0] != null)
	check("druid: a paw strikes from the front row, and cannot reach from the back", party.action_for(m.slot, 0) == party.Act.MELEE and party.action_for(m.slot, 1) == party.Act.MELEE)
	var foe: Node = _monster("skeleton", AHEAD_1)
	foe.set_process(false)
	foe.max_hp_override = 1000000
	m.base.crit_base = -100
	var blows := func(times: int) -> Dictionary:
		var out := {"least": 999, "most": 0, "landed": 0}
		for i in times:
			foe.hp = 1000000
			m.cooldown_left = 0.0
			party.act(m.slot, 0)
			var dealt: int = 1000000 - foe.hp
			if dealt > 0:
				out.landed += 1
				out.least = mini(out.least, dealt)
				out.most = maxi(out.most, dealt)
		return out
	var claws: Dictionary = blows.call(300)
	check("druid: a bear's blows, no torch fire in them (%d-%d)" % [claws.least, claws.most], claws.least == 3 and claws.most == 9 and m.hands[0] != null)
	party.grabbed_left = 5.0
	party.grabbed_by = foe
	check("druid: held by tentacles she cannot change back: %s" % hud.last_message, not put.call("change_back") and m.shape != null)
	party._tick_shapes(31.0)
	check("druid: ...not even when her time is up", m.shape != null)
	party.grabbed_left = 0.0
	party.grabbed_by = null
	party._tick_shapes(0.01)
	check("druid: ...but as soon as they let go", m.shape == null and party.light_level() == lit and m.portrait().resource_path.ends_with("portrait.png") and m.hp == 5)
	party.grabbed_left = 5.0
	check("druid: nor change in their grip, at no cost", not put.call("wolf_shape") and m.mana == 30.0)
	party.grabbed_left = 0.0
	put.call("wolf_shape")
	var wolf = party.stats(m)
	check("druid: a wolf is 4 / 3 / 2-6 / 5, a blow every 1.25 s", [wolf.attack, wolf.defence, wolf.damage_min, wolf.damage_max, wolf.speed] == [4, 3, 2, 6, 5] and is_equal_approx(CombatRules.hero_cooldown(wolf.speed), 1.25))
	check("druid: she smells two tiles off and the dark is no trouble", party.track_reach(m) == 2 and party.dark_penalty(m) == 0)
	check("druid: Change back, free: %s" % hud.last_message, put.call("change_back") and m.shape == null and m.mana == 30.0 and party.track_reach(m) == 0)
	party._set_level(m, 8)
	m.base.strength += 2  # (+1 to the most, +1 to the least.)
	put.call("bear_shape")
	bear = party.stats(m)
	check("druid: at level 8 with 2 Strength a bear is 6 / 8 / 6-12 (%d %d %d-%d)" % [bear.attack, bear.defence, bear.damage_min, bear.damage_max], [bear.attack, bear.defence, bear.damage_min, bear.damage_max] == [6, 8, 6, 12])
	m.base.strength -= 2
	party._on_camp_perks()
	check("druid: a rest gives her her own shape", m.shape == null)
	m.hp = 10
	put.call("bear_shape")
	party.hurt(m, 999, "test")
	check("druid: so does death", m.shape == null and "druid/portrait_dead" in m.portrait().resource_path)
	party.revive(m.slot, load("res://data/items/scroll_resurrection.tres"))
	check("druid: raised like anyone, not shaken, no word of faith: %s" % hud.last_message, m.is_alive() and m.shaken_left == 0.0 and m.hp == ceili(party.stats(m).max_hp * 0.5) and not "pray" in hud.last_message)
	party._set_level(m, 1)

	# Poultice.
	other.hp = party.stats(other).max_hp
	check("druid: no poultice for the healthy, nothing spent", not put.call("poultice", other.slot) and m.mana == 30.0)
	other.hp = 1
	other.food_left = 10.0
	other.food_rate = 0.5
	check("druid: Poultice, 4 mana: %s" % hud.last_message, put.call("poultice", other.slot) and m.mana == 26.0 and is_equal_approx(other.poultice_left, 12.0))
	check("druid: ...leaves the meal alone", other.food_left == 10.0)
	other.food_left = 0.0
	for i in 60:
		party._tick_poultice(other, 0.1)
	check("druid: half of it in 6 s (%d)" % other.hp, other.hp == 7)
	other.hp = 1
	put.call("poultice", other.slot)
	check("druid: a second one starts it again", is_equal_approx(other.poultice_left, 12.0))
	for i in 121:
		party._tick_poultice(other, 0.1)
	check("druid: 12 HP in 12 s (%d)" % other.hp, other.hp == 13 and other.poultice_left == 0.0)
	m.base.wisdom += 3
	other.hp = 1
	put.call("poultice", other.slot)
	check("druid: Wisdom's healing goes on it", is_equal_approx(other.poultice_rate * 12.0, 12.0 + party.stats(m).heal_bonus) and party.stats(m).heal_bonus > 0)
	m.base.wisdom -= 3
	party.settle_poultice(other)
	check("druid: a camp gives the rest at once (%d)" % other.hp, other.hp > 12 and other.poultice_left == 0.0)

	# Reclaim.
	var zones_were: Array = DungeonMap.CURSE_ZONES
	dungeon.curse.pocket_left = 0.0
	check("druid: nothing to reclaim, nothing spent: %s" % hud.last_message, not put.call("reclaim") and m.mana == 30.0)
	DungeonMap.CURSE_ZONES = [{"id": "druid_zone", "tiles": [SPOT]}]
	check("druid: Reclaim opens a pocket for flames", dungeon.flame_blocked(SPOT) and put.call("reclaim") and m.mana == 25.0 and not dungeon.flame_blocked(SPOT) and is_equal_approx(dungeon.curse.pocket_left, 20.0))
	DungeonMap.CURSE_ZONES = zones_were
	dungeon.curse.pocket_left = 0.0

	var thin := Vector2i(7, 9)
	var stage: int = DungeonMap.corrupted_left.get(thin, 1)
	DungeonMap.corrupted_left[thin] = 2  # (Made a thick one, so it only half gives way and the level stays as it is.)
	player.restore(thin + Vector2i(-1, 0), EAST)
	check("druid: Reclaim works on a corrupted wall as a Bless does", DungeonMap.is_corrupted(thin) and put.call("reclaim") and m.mana == 25.0 and DungeonMap.corrupted_left[thin] == 1 and hud.lines.any(func(l): return "reclaiming again" in str(l)))
	DungeonMap.corrupted_left[thin] = stage
	player.restore(SPOT, EAST)

	# Saved.
	_only_perks(m, ["bitter_root", "thornskin"])
	other.hp = 1
	put.call("poultice", other.slot)
	put.call("wolf_shape")
	m.shape_left = 11.5
	var stored = JSON.parse_string(JSON.stringify(party.save_state()))
	party._own_shape(m)
	party._end_poultice(other)
	party.load_state(stored)
	check("druid: shape and poultice saved and loaded", m.shape == spells.wolf_shape and is_equal_approx(m.shape_left, 11.5) and is_equal_approx(other.poultice_left, 12.0)
			and other.poultice_thorns >= 4 and other.poultice_by == m.hero_index and is_equal_approx(other.cure_left, 60.0))
	var bad = stored.duplicate(true)
	bad.heroes[0].poultice = {"left": "x"}
	var worse = stored.duplicate(true)
	worse.heroes[0].shape = 4
	var old = stored.duplicate(true)
	for h in old.heroes:
		h.erase("shape")
		h.erase("shape_left")
		h.erase("poultice")
	check("druid: damaged ones refused, an older save fine", party.validate_state(bad) != "" and party.validate_state(worse) != "" and party.validate_state(old) == "")
	party.load_state(old)
	check("druid: ...with neither", m.shape == null and other.poultice_left == 0.0)

	# The nine perks.
	_only_perks(m, ["deep_roots"])
	other.hp = 1
	put.call("poultice", other.slot)
	check("druid perks: Deep roots, half as much again", is_equal_approx(other.poultice_rate * 12.0, 18.0))
	_only_perks(m, ["bitter_root"])
	other.hp = 1
	other.sick_left = 6.0
	other.sick_rate = 1.0
	put.call("poultice", other.slot)
	check("druid perks: Bitter root, 4 at once and the sickness gone", other.hp >= 5 and other.sick_left == 0.0 and is_equal_approx(other.cure_left, 60.0))
	var sick := 0
	for i in 60:
		other.hp = 1
		party.eat(other.slot, load("res://data/items/mouldy_bread.tres"))
		sick += int(other.sick_left > 0.0)
	check("druid perks: ...and it stays away", sick == 0)
	other.food_left = 0.0
	party._end_poultice(other)
	_only_perks(m, ["old_growth"])
	put.call("bear_shape")
	check("druid perks: Old growth, 60 s", is_equal_approx(m.shape_left, 60.0))
	put.call("change_back")
	_only_perks(m, ["second_skin"])
	put.call("bear_shape")
	check("druid perks: Second skin, no mana and no wait", m.shape != null and m.mana == 30.0 and m.cooldown_left == 0.0)
	_only_perks(m, ["long_teeth"])
	m.base.crit_base = 2
	var as_bear: int = party._attack_mods(m, foe, null, false, false).crit
	put.call("change_back")
	put.call("wolf_shape")
	check("druid perks: Long teeth, +15 crit as a wolf only", party._attack_mods(m, foe, null, false, false).crit == mini(as_bear + 15, CombatRules.CRIT_CAP))
	put.call("change_back")
	m.base.crit_base = -100
	var struck := func(foe, times: int) -> float:  # The average of a troll's landed blows on her.
		var total := 0
		var landed := 0
		for o in party.members:
			if o != m:
				o.hp = 0
		for i in times:
			m.hp = 100000
			party.take_hit_from(foe)
			if m.hp < 100000:
				total += 100000 - m.hp
				landed += 1
		for o in party.members:
			o.hp = party.stats(o).max_hp
		return float(total) / maxi(1, landed)
	foe.queue_free()
	DungeonMap.occupied.erase(AHEAD_1)
	await process_frame
	foe = _monster("troll", AHEAD_1)
	foe.set_process(false)
	foe.max_hp_override = 1000000
	_only_perks(m, ["thick_fur"])
	var bare: float = struck.call(foe, 300)
	put.call("bear_shape")
	var furred: float = struck.call(foe, 300)
	put.call("change_back")
	check("druid perks: Thick fur, a fifth off a bear's wounds (%.1f to %.1f)" % [bare, furred], furred < bare * 0.87 and furred > bare * 0.73)
	_only_perks(m, ["thornskin"])
	put.call("poultice", m.slot)
	check("druid perks: Thornskin on herself at full health too", m.poultice_left > 0.0 and m.poultice_thorns == 4 + maxi(0, m.level - 13) / 4)
	foe.hp = 1000000
	for o in party.members:
		if o != m:
			o.hp = 0
	for i in 40:
		m.hp = 1000
		party.take_hit_from(foe)
		if m.hp < 1000:
			break
	await process_frame
	check("druid perks: ...and whoever strikes it is stung (%d)" % [1000000 - foe.hp], 1000000 - foe.hp == m.poultice_thorns)
	for o in party.members:
		o.hp = party.stats(o).max_hp
	party._end_poultice(m)
	_only_perks(m, ["overgrowth"])
	other.hp = 5
	party.member(2).hp = party.stats(party.member(2)).max_hp - 1
	party.member(3).hp = 1
	put.call("poultice", other.slot)
	check("druid perks: Overgrowth, on the most hurt other hero as well: %s" % hud.last_message, party.members.filter(func(o): return o.poultice_left > 0.0).map(func(o): return o.slot) == [1, 3])
	_only_perks(m, ["wild_heart"])
	put.call("bear_shape")
	var fed_right := true
	for i in 60:
		foe.hp = 1000000
		m.hp = 5
		m.cooldown_left = 0.0
		party.act(m.slot, 0)
		var dealt: int = 1000000 - foe.hp
		fed_right = fed_right and m.hp == mini(party.stats(m).max_hp, 5 + ceili(dealt * 0.25 - 0.001))
	check("druid perks: Wild heart, a quarter of it back", fed_right)

	# On the party panel.
	party.hp_changed.emit(m.slot)
	await process_frame
	await process_frame
	var panel: Dictionary = get_first_node_in_group("party_hud").panels[m.slot]
	check("druid: the panel shows the bear, her paws and the seconds left (%s)" % panel.shape_label.text, "bear" in panel.portrait.texture_normal.resource_path and panel.hands[0].texture_normal.resource_path.ends_with("hand_paw.png")
			and panel.shape_label.visible and int(panel.shape_label.text) == ceili(m.shape_left) and panel.quick[0].modulate.r < 0.6)
	put.call("change_back")
	await process_frame
	await process_frame
	check("druid: ...and herself again after", panel.portrait.texture_normal.resource_path.ends_with("druid/portrait.png") and not panel.shape_label.visible and panel.quick[0].modulate == Color.WHITE)
	party.set_process(true)
	dungeon.clear_monsters()
	party.load_state(before)
	LevellingScript.monster_level = monster_level
	CombatRules.rng().state = dice_state


## Weapon quality (scripts/quality.gd): the agreed numbers, names and saving; the effects; the curses; the Charm; floor 1's places.
func _check_quality() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	party.fight._end()
	var before: Dictionary = party.save_state()
	var Q: GDScript = load("res://scripts/quality.gd")
	var SaveData: GDScript = load("res://scripts/save_data.gd")
	var item := func(name: String, quality := "", effect := "", curse := "") -> Resource:
		return Q.make(load("res://data/items/%s.tres" % name), quality, effect, curse)
	var mace: Resource = item.call("mace")

	# The rounding, exactly as agreed on the combat design page: [Rusted, Fine, Cursed Fine].
	var table := {"dagger": ["2-5", "2-7", "3-7"], "short_sword": ["2-7", "3-9", "4-9"], "long_sword": ["3-8", "4-10", "5-11"], "mace": ["3-9", "4-11", "5-12"],
			"flail": ["1-11", "2-13", "3-14"], "war_hammer": ["4-10", "6-13", "6-14"], "slingshot": ["2-5", "2-7", "3-7"], "bow": ["2-8", "3-10", "4-10"]}
	var wrong := []
	for name in table:
		var def: Resource = item.call(name)
		var low: int = def.damage_min if def.ammo == null else def.shot_damage_min
		var high: int = def.damage_max if def.ammo == null else def.shot_damage_max
		var kinds := [item.call(name, "rusted"), item.call(name, "fine"), item.call(name, "fine", "", "baleful")]
		for i in 3:
			var r: Vector2i = Q.scale(low, high, kinds[i])
			if "%d-%d" % [r.x, r.y] != table[name][i]:
				wrong.append("%s %d: %s" % [name, i, r])
	check("quality: every weapon rounds as agreed %s" % [wrong], wrong.is_empty())
	var long_fine: Resource = item.call("long_sword", "fine")
	check("quality: it counts on the whole blow, Strength included", Q.scale(11, 16, item.call("long_sword", "rusted")) == Vector2i(9, 14)
			and Q.scale(11, 16, long_fine) == Vector2i(12, 18) and Q.scale(11, 16, item.call("long_sword", "fine", "", "baleful")) == Vector2i(13, 19))
	var flat := []
	for low in range(1, 25):
		for high in range(low + 1, low + 13):
			var sums := []
			for def in [item.call("mace", "rusted"), mace, item.call("mace", "fine"), item.call("mace", "fine", "", "baleful")]:
				var r: Vector2i = Q.scale(low, high, def)
				sums.append(r.x + r.y)
			if not (sums[0] < sums[1] and sums[1] < sums[2] and sums[2] < sums[3]):
				flat.append([low, high])
	check("quality: no step ever does nothing %s" % [flat], flat.is_empty())
	check("quality: an enchanted one does a Fine one's damage; a cursed one is a step on, so Cursed Rusted is Plain", Q.scale(4, 10, item.call("mace", "enchanted", "keen")) == Vector2i(4, 11)
			and Q.scale(4, 10, item.call("mace", "enchanted", "keen", "baleful")) == Vector2i(5, 12) and Q.scale(4, 10, item.call("mace", "rusted", "", "baleful")) == Vector2i(4, 10))

	# Names, sharing, what may have one.
	check("quality: the names", [item.call("mace", "rusted").display_name, item.call("bow", "rusted").display_name, item.call("mace", "fine").display_name,
			item.call("mace", "enchanted", "thirsty").display_name, item.call("mace", "fine", "", "baleful").display_name, item.call("mace", "enchanted", "keen", "grasping").display_name]
			== ["Rusted Mace", "Worn Bow", "Fine Mace", "Thirsty Mace", "Cursed Fine Mace", "Cursed Keen Mace"])
	check("quality: Plain is the shared item itself, and one kind is one def", item.call("mace", "") == mace and mace.display_name == "Mace" and item.call("mace", "fine") == item.call("mace", "fine")
			and item.call("mace", "fine") != item.call("mace", "rusted") and mace.quality_step == 0 and mace.extra_text() == "")
	check("quality: darts, arrows, stones, armour and legendaries never have one", ["darts", "arrow", "stone", "leather_armour", "azure_brand", "torch"].all(func(n): return item.call(n, "fine") == item.call(n)))
	var same := true
	for name in ["mace", "spellbook", "bow"]:
		var fine: Resource = item.call(name, "fine", "", "stifling")
		var plain: Resource = item.call(name)
		same = same and fine.cant_use == plain.cant_use and fine.attack_bonus == plain.attack_bonus and fine.crit_bonus == plain.crit_bonus and fine.source_path() == plain.resource_path
		for m in party.members:
			same = same and party.can_equip(m, fine) == party.can_equip(m, plain)
	check("quality: who can use it, to hit and crit never change", same)
	var redrawn := true
	for k in ["rusted", "fine", "enchanted"]:
		var d: Resource = item.call("mace", k)
		redrawn = redrawn and d.shown_icon(1) != mace.shown_icon(1) and d.hud_texture(1) != mace.hud_texture(1) and d.floor_texture(1) != mace.floor_texture(1) and d.shown_icon(1).get_size() == mace.shown_icon(1).get_size()
	var plain_icon: Image = mace.shown_icon(1).get_image()
	check("quality: its icons, hand icons and floor sprites are drawn again, the shared ones are left alone", redrawn and plain_icon.get_data() == mace.shown_icon(1).get_image().get_data())
	var lines := 0
	for kind in [item.call("mace", "enchanted", "burning", "stifling"), item.call("spellbook", "enchanted", "thrifty"), item.call("mace", "rusted")]:
		lines += kind.extra_text().split("\n").size()
	check("quality: the tooltip says what each does", lines == 3 + 2 + 1 and "CURSED" in item.call("mace", "fine", "", "baleful").extra_text())

	# Saving.
	var keen: RefCounted = ItemStack.of(item.call("mace", "enchanted", "keen", "grasping"), 1)
	var data: Dictionary = JSON.parse_string(JSON.stringify(SaveData.stack_to_data(keen)))
	check("quality: saved with the item and read back as the same one", data.def == "res://data/items/mace.tres" and SaveData.data_to_stack(data).def == keen.def)
	check("quality: a Plain one saves as it always did, and an old save's weapon is Plain", not SaveData.stack_to_data(ItemStack.of(mace, 1)).has("quality") and SaveData.data_to_stack({"def": "res://data/items/mace.tres", "count": 1}).def == mace)
	check("quality: an unknown word in a save is Plain, a wrong kind of value is refused", SaveData.data_to_stack({"def": "res://data/items/mace.tres", "count": 1, "quality": "shiny"}).def == mace
			and not SaveData.is_stack({"def": "res://data/items/mace.tres", "quality": 3}))

	# In the hand: damage, the arrows, the sheet's numbers.
	var m = party.members.filter(func(o): return o.class_id() == "fighter")[0]
	party.set_process(false)
	party.fight.set_process(false)
	for o in party.members:
		o.hands = [null, null]
		o.buffs.clear()
		o.hp = party.stats(o).max_hp
	if m.slot != 0:
		party.swap_positions(m.slot, 0)
	var hold := func(def: Resource, index := 0) -> void:
		m.hands[index] = ItemStack.of(def, 1) if def != null else null
	hold.call(mace)
	var plain_blow = party.stats(m, 0)
	hold.call(item.call("mace", "fine"))
	var fine_blow = party.stats(m, 0)
	check("quality: only the damage moves in Party.stats", fine_blow.damage_max == plain_blow.damage_max + 1 and fine_blow.damage_min == plain_blow.damage_min and fine_blow.attack == plain_blow.attack and fine_blow.speed == plain_blow.speed)
	hold.call(mace)
	var up: Dictionary = party.equip_change(m, item.call("mace", "fine"))
	var down: Dictionary = party.equip_change(m, item.call("mace", "rusted"))
	check("quality: the equip arrow shows half a point up, and down for a rusted one (%s, %s)" % [up.delta, down.delta], up.delta == 0.5 and down.delta == -1.0)
	hold.call(null)
	check("quality: the arrow judges a bow by its shot, not as an empty hand (%s)" % party.equip_change(m, item.call("bow")).delta, party.equip_change(m, item.call("bow")).delta > 0.0)

	# The effects, over many landed blows. A monster that will not die or hit back.
	var target: Node = _monster("skeleton", AHEAD_1)
	target.set_process(false)
	target.max_hp_override = 9999
	var swing := func(def: Resource, times: int) -> Dictionary:
		hold.call(def)
		var out := {"fire": 0, "slow": 0, "hits": 0, "healed": 0}
		for i in times:
			target.hp = 9999
			target.remove_status("slowed", true)
			m.hp = 5
			m.cooldown_left = 0.0
			party._melee(m, 0)
			if m.hands[0] == null:  # (It slipped.)
				hold.call(def)
				dungeon.take_item(AHEAD_1)
			if target.hp < 9999:
				out.hits += 1
			out.slow += 1 if target.has_status("slowed") else 0
			out.healed += 1 if m.hp > 5 else 0
		return out
	CombatRules.seed_rng(41)
	var chill: Dictionary = swing.call(item.call("mace", "enchanted", "chilling"), 200)
	var thirst: Dictionary = swing.call(item.call("mace", "enchanted", "thirsty"), 200)
	var none: Dictionary = swing.call(item.call("mace", "fine"), 100)
	check("quality: Chilling slows some of its blows %s" % chill, chill.slow > 8 and chill.slow < chill.hits / 2 and chill.healed == 0)
	check("quality: Thirsty gives back a little on about one in three %s" % thirst, thirst.healed > thirst.hits / 5 and thirst.healed < thirst.hits / 2 and thirst.slow == 0)
	check("quality: a Fine one does neither %s" % none, none.healed == 0 and none.slow == 0)
	var burning: Resource = item.call("mace", "enchanted", "burning")
	var flares := 0
	var most := 0
	for i in 500:
		var result := {"hit": true, "damage": 10}
		party._quality_flare(burning, result, 10, target)
		if result.get("fire", false):
			flares += 1
			most = maxi(most, result.damage)
	var doubled := {"hit": true, "damage": 10, "fire": true}
	for i in 100:
		party._quality_flare(burning, doubled, 10, target)
	check("quality: Burning flares about one blow in five for half as much again, never on top of other fire (%d of 500, %d)" % [flares, most], flares > 70 and flares < 135 and most == 15 and doubled.damage == 10)
	var sharp: Resource = item.call("mace", "enchanted", "keen")
	check("quality: Keen is +10 crit and lifts the cap to 50", CombatRules.crit_chance(party.stats(m), sharp) == CombatRules.crit_chance(party.stats(m), mace) + 10
			and CombatRules.crit_chance(party.stats(m), sharp, 90) == 50 and CombatRules.crit_chance(party.stats(m), mace, 90) == 40)

	# The curses.
	hold.call(item.call("mace", "fine"))
	var guard: int = party.stats(m).defence
	hold.call(item.call("mace", "fine", "", "baleful"))
	check("quality: Baleful is -2 defence while it is in the hand", party.stats(m).defence == guard - 2)
	hold.call(item.call("mace", "fine", "", "grasping"))
	m.hp = party.stats(m).max_hp
	party._on_kill_perks(null, SPOT, m.hero_index)
	var after_kill: int = m.hp
	m.hp = 1
	party._on_kill_perks(null, SPOT, m.hero_index)
	check("quality: Grasping takes a twentieth for a kill, never the last point", after_kill == party.stats(m).max_hp - maxi(1, roundi(party.stats(m).max_hp * 0.05)) and m.hp == 1)
	hold.call(item.call("mace", "fine", "", "stifling"))
	m.stifled = 0.0
	m.hp = 1
	var gained: int = party.heal(m, 8, "spell")
	m.hp = 1
	var trickle := 0
	for i in 8:
		trickle += party.heal(m, 1, "food")
	m.hp = 1
	check("quality: Stifling takes a quarter of healing, a point at a time too, but not from a rest", gained == 6 and trickle == 6 and party.heal(m, 8, "rest") == 8)
	hold.call(null)
	m.hp = party.stats(m).max_hp
	dungeon.clear_monsters()

	# Casters and the Charm.
	var mage = party.members.filter(func(o): return o.class_id() == "mage")[0]
	var missile: Resource = load("res://data/spells/magic_missile.tres")
	check("quality: a book's spells, as agreed", Q.scale(missile.damage_min, missile.damage_max, item.call("spellbook", "fine")) == Vector2i(2, 7) and Q.scale(5, 11, item.call("spellbook", "rusted")) == Vector2i(4, 10)
			and Q.scale(4, 10, item.call("holy_symbol", "fine")) == Vector2i(4, 11))
	mage.hands = [ItemStack.of(item.call("spellbook", "enchanted", "thrifty"), 1), null]
	check("quality: a Fine book offers the same spells", party.spells_in(mage.slot, 0) == load("res://data/items/spellbook.tres").spells)
	var free := 0
	party._casting_from = mage.hands[0].def
	for i in 300:
		mage.mana = 10.0
		party._spend_mana(mage, missile)
		free += 1 if mage.mana == 10.0 else 0
	party._casting_from = null
	check("quality: Thrifty casts one in five for nothing (%d of 300)" % free, free > 35 and free < 90)
	var charm: Resource = item.call("charm", "fine")
	check("quality: a Charm is never worn out, is Keen when enchanted, and only three classes hold one", item.call("charm", "rusted") == load("res://data/items/charm.tres") and item.call("charm", "enchanted", "burning").effect == "keen"
			and not party.can_equip(m, charm) and not party.can_equip(mage, charm))
	m.def = load("res://data/party/monk.tres")
	var fists = party.stats(m)
	hold.call(charm)
	var charmed = party.stats(m)
	check("quality: the Monk's fists take a Fine charm's strength, and that hand still strikes", charmed.damage_min + charmed.damage_max > fists.damage_min + fists.damage_max and party.action_for(m.slot, 0) == party.Act.MELEE and party.can_equip(m, charm))
	hold.call(item.call("charm", "enchanted", "keen"))
	check("quality: a Keen charm sharpens them", party.crit_in_hand(m, 0) == CombatRules.crit_chance(party.stats(m)) + 10)
	m.def = load("res://data/party/druid.tres")
	m.shape = load("res://data/spells/bear_shape.tres")
	hold.call(null)
	var paws = party.stats(m)
	hold.call(charm)
	check("quality: the Druid's shapes feel it though nothing else she holds counts", party.stats(m).damage_max > paws.damage_max and party.stats(m).defence == paws.defence)
	m.shape = null
	m.def = load("res://data/party/fighter.tres")
	hold.call(null)

	# What lies on floor 1.
	var level: Dictionary = load("res://levels/floor_1.gd").get_script_constant_map()
	var count := {"rusted": 0, "": 0, "fine": 0, "enchanted": 0}
	var cursed := 0
	for e in level.ITEMS:
		var d: Resource = Q.from_data(e)
		if d.type == Q.WEAPON and d.max_stack <= 1:
			count[d.quality] += 1
		cursed += 1 if d.curse != "" else 0
	check("quality: floor 1 has 4 Rusted, 6 Plain, 3 Fine, 1 Enchanted and nothing cursed %s" % count, count == {"rusted": 4, "": 6, "fine": 3, "enchanted": 1} and cursed == 0)
	mage.hands = [ItemStack.of(load("res://data/items/spellbook.tres"), 1), null]
	check("quality: the class item is for the caster or Monk with the poorest one", party.suited_item() in [load("res://data/items/spellbook.tres"), load("res://data/items/holy_symbol.tres")])
	mage.hands[0] = ItemStack.of(item.call("spellbook", "fine"), 1)
	check("quality: ...so with a Fine book in the party it is the Cleric's", party.suited_item() == load("res://data/items/holy_symbol.tres"))

	party.load_state(before)
	party.set_process(true)
	party.fight.set_process(true)
	_rest_everyone()
	CombatRules.rng().state = dice_state


## The heavier armour and the Warded Robes (docs/combat_design.md "Equipment rules").
func _check_armour() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	party.set_process(false)
	var before: Dictionary = party.save_state()
	var m = party.member(0)
	m.def = load("res://data/party/fighter.tres")
	m.hands = [null, null]
	m.armour = null
	var wear := func(name: String) -> Array:  # [defence, the wait after a blow]
		m.armour = ItemStack.of(load("res://data/items/%s.tres" % name), 1) if name != "" else null
		party._start_cooldown(m)
		return [party.stats(m).defence, m.cooldown_left]
	var bare: Array = wear.call("")
	var got := ["leather_armour", "studded_leather", "chainmail", "plate_armour"].map(func(n): return wear.call(n))
	check("armour: +3, +4, +5 and +6 defence", got.map(func(g): return g[0] - bare[0]) == [3, 4, 5, 6])
	check("armour: mail is 5% slower and plate 15%, leather not at all", is_equal_approx(got[0][1], bare[1]) and is_equal_approx(got[1][1], bare[1]) and is_equal_approx(got[2][1], bare[1] * 1.05) and is_equal_approx(got[3][1], bare[1] * 1.15))
	check("armour: the wipe on the hands starts full", is_equal_approx(m.cooldown_total, m.cooldown_left))
	m.def = load("res://data/party/druid.tres")
	m.shape = load("res://data/spells/bear_shape.tres")
	check("armour: a shape wears none of it", party.burden(m) == 1.0)
	m.shape = null
	m.def = load("res://data/party/mage.tres")
	m.armour = ItemStack.of(load("res://data/items/warded_robes.tres"), 1)
	check("warded robes: mana a tenth faster", is_equal_approx(party.perk_value(m, "mana_faster"), 0.1))
	# Shift+click on armour on the floor never takes a class item off anybody.
	m.def = load("res://data/party/barbarian.tres")
	m.armour = ItemStack.of(load("res://data/items/bearskin.tres"), 1)
	for o in party.members:
		if o != m:
			o.hp = 0
	check("armour: nobody is talked out of a Bearskin", party.equip_best(ItemStack.of(load("res://data/items/chainmail.tres"), 1)) == "" and m.armour.def.resource_path.ends_with("bearskin.tres"))
	party.load_state(before)
	party.set_process(true)
	_rest_everyone()


## The shared weapons: reach, two hands, the sweep, the crossbow.
func _check_placed_gear() -> void:
	var item := func(n: String) -> Resource: return load("res://data/items/%s.tres" % n)
	var m = party.member(0)
	var was := [m.def, m.hands, m.armour]
	m.def = load("res://data/party/fighter.tres")
	m.armour = null
	m.hands = [null, ItemStack.of(item.call("shield"), 1)]
	var plain: int = party.stats(m).defence
	check("shields: a plain one slows nobody", party.burden(m) == 1.0)
	m.hands[1] = ItemStack.of(item.call("tower_shield"), 1)
	check("tower shield: one more defence than the Shield, and 10% slower", party.stats(m).defence == plain + 1 and is_equal_approx(party.burden(m), 1.1))
	m.armour = ItemStack.of(item.call("plate_armour"), 1)
	check("tower shield: its weight comes on top of the plate's", is_equal_approx(party.burden(m), 1.25))
	m.def = load("res://data/party/ranger.tres")
	m.armour = null
	m.hands = [null, null]
	var bare: int = party.stats(m).defence
	m.hands[1] = ItemStack.of(item.call("buckler"), 1)
	check("buckler: +1 defence for the Ranger, and no slower", party.stats(m).defence == bare + 1 and party.burden(m) == 1.0)
	# What a "suits" entry turns into.
	var wrong := []
	for def in load("res://data/classes.tres").classes:
		m.def = def
		var got: Resource = party.suited_gear(def.role)
		if got == null or not party.can_equip(m, got) or got.gives.is_empty():
			if not party.members.any(func(o): return o != m and o.def.role == def.role):
				wrong.append(def.class_id)
	check("suits: a role gives the item of that hero's own class %s" % [wrong], wrong.is_empty())
	m.def = load("res://data/party/barbarian.tres")
	check("suits: the first of a list that anybody can use", party.suited_gear(["great_axe", "spear"]) == item.call("great_axe"))
	var all: Array = party.members.map(func(o): return o.def)
	for o in party.members:
		o.def = load("res://data/party/monk.tres")
	check("suits: nothing when nobody can use any, or nobody has the role", party.suited_gear(["great_axe", "spear"]) == null and party.suited_gear("caster") == null)
	for i in all.size():
		party.members[i].def = all[i]
	m.def = was[0]
	m.hands = was[1]
	m.armour = was[2]
	# Where it all lies: on open floor, and every class finds its own.
	for path in ["res://levels/floor_1.gd", "res://levels/demo_1.gd"]:
		var level: Dictionary = load(path).get_script_constant_map()
		var names: Array = level.ITEMS.map(func(e): return str(e.def).get_file().get_basename())
		check("gear: %s has the shared arms and armour, all of it on open floor" % path.get_file(), ["spear", "greatsword", "rapier", "throwing_axe", "crossbow", "bolt", "quarterstaff",
				"buckler", "tower_shield", "leather_cap", "iron_helm", "hood", "studded_leather", "chainmail", "warded_robes"].all(func(n): return n in names)
				and level.ITEMS.all(func(e): return level.MAP[e.cell.y][e.cell.x] == 0))
		check("gear: %s has something for every other place on the body" % path.get_file(), ["legs", "boots", "gloves", "cloak", "neck", "ring"].all(func(p):
			return level.ITEMS.any(func(e): return load(e.def).body_place(load(e.def).type) == p)))
		check("gear: %s keeps a class item for each of the four roles" % path.get_file(),
				["front", "healer", "sneak", "caster"].all(func(r): return level.ITEMS.filter(func(e): return e.get("suits") is String and e.suits == r).size() == 1))


func _check_shared_weapons() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	party.set_process(false)
	var before: Dictionary = party.save_state()
	var cursor = get_first_node_in_group("cursor")
	var item := func(n: String) -> Resource: return load("res://data/items/%s.tres" % n)
	var one := func(n: String) -> RefCounted: return ItemStack.of(item.call(n), 1)
	var start: Vector2i = player.cell
	var facing: int = player.facing
	player.cell = Vector2i(8, 13)
	player.facing = 3
	player._report_position()
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	# Reach.
	var back = party.member(2)
	back.def = load("res://data/party/cleric.tres")
	back.hands = [one.call("spear"), one.call("mace")]
	check("spear: it reaches from the middle row, a mace does not", party.action_for(2, 0) == party.Act.MELEE and party.action_for(2, 1) == party.Act.CANT_REACH)
	var foe = dungeon.spawn_monster(load("res://data/monsters/troll.tres"), front)
	foe.set_process(false)
	var struck := false
	for i in 40:
		back.cooldown_left = 0.0
		party.act(2, 0)
		if foe.hp < foe.max_hp():
			struck = true
			break
	check("spear: ... and the blow lands", struck)
	# Two hands.
	var m = party.member(0)
	m.def = load("res://data/party/fighter.tres")
	m.armour = null
	m.backpack.fill(null)
	m.hands = [one.call("short_sword"), one.call("shield")]
	cursor.hold(one.call("greatsword"))
	check("greatsword: it won't go in a hand beside a shield", party.place_in_hand(0, 0, cursor) == "The greatsword needs both hands." and cursor.is_holding())
	var put: Dictionary = party.equip_from_cursor(0, cursor)
	check("greatsword: Shift+click takes it up and packs the shield", put.done and m.hands[0].def == item.call("greatsword") and m.hands[1] == null and m.backpack.any(func(s): return s != null and s.def == item.call("shield"))
			and cursor.held != null and cursor.held.def == item.call("short_sword"))
	check("greatsword: nothing goes in the other hand", party.place_in_hand(0, 1, cursor) == "The greatsword needs both hands.")
	cursor.release()
	m.quick[0] = one.call("torch")
	check("greatsword: nor a torch from a quick slot", not party._swap_with_hand(m, 0) and m.quick[0] != null and m.hands[1] == null)
	m.quick[0] = null
	check("greatsword: either hand's button swings it", party.grip_hand(m, 1) == 0 and party.action_for(0, 1) == party.Act.MELEE)
	m.cooldown_left = 0.0
	party.act(0, 1)
	check("greatsword: its swing takes 15% longer", is_equal_approx(m.cooldown_total, CombatRules.hero_cooldown(party.stats(m).speed) * 1.15))
	# A full pack: the shield stays and the greatsword stays on the cursor.
	m.hands = [null, one.call("shield")]
	for i in m.backpack.size():
		m.backpack[i] = one.call("mace")
	cursor.hold(one.call("greatsword"))
	put = party.equip_from_cursor(0, cursor)
	check("greatsword: with a full pack it is refused and nothing is lost", not put.done and cursor.is_holding() and m.hands[1] != null)
	cursor.release()
	m.backpack.fill(null)
	# The great axe's sweep.
	dungeon.clear_monsters()
	await process_frame
	m.hands = [one.call("great_axe"), null]
	foe = dungeon.spawn_monster(load("res://data/monsters/troll.tres"), front)
	var other = dungeon.spawn_monster(load("res://data/monsters/troll.tres"), front + player.DIRS[player.facing])
	foe.set_process(false)
	other.set_process(false)
	var hurts := []
	var hear := func(monster, amount, _by): hurts.append([monster, amount])
	root.get_node("GameEvents").monster_hurt.connect(hear)
	for i in 40:
		m.cooldown_left = 0.0
		party.act(0, 0)
		await process_frame
		if other.hp < other.max_hp() or foe.hp <= 14:
			break
	root.get_node("GameEvents").monster_hurt.disconnect(hear)
	check("great axe: half the blow hits the one beside (%s)" % str(hurts.map(func(h): return h[1])), hurts.size() >= 2 and hurts[-1][0] == other and hurts[-2][0] == foe and hurts[-1][1] == ceili(hurts[-2][1] / 2.0))
	# The crossbow.
	m.hands = [one.call("crossbow"), null]
	m.cooldown_left = 0.0
	party.act(0, 0)
	check("crossbow: no bolts, no shot", m.cooldown_left == 0.0)
	m.backpack[0] = ItemStack.of(item.call("bolt"), 5)
	party.act(0, 0)
	check("crossbow: a bolt is spent and the loading is slow", m.backpack[0].count == 4 and is_equal_approx(m.cooldown_total, CombatRules.hero_cooldown(party.stats(m).speed) * 1.5))
	# The throwing axe: swung in front, thrown from behind.
	m.hands = [ItemStack.of(item.call("throwing_axe"), 3), null]
	back.def = load("res://data/party/ranger.tres")
	back.hands = [ItemStack.of(item.call("throwing_axe"), 3), null]
	check("throwing axe: swung from the front row, thrown from the middle", party.action_for(0, 0) == party.Act.MELEE and party.action_for(2, 0) == party.Act.THROW)
	dungeon.clear_monsters()
	player.cell = start
	player.facing = facing
	player._report_position()
	party.load_state(before)
	party.set_process(true)
	_rest_everyone()


## The head slot: helmets and the hood.
func _check_head() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	var before: Dictionary = party.save_state()
	var screen = get_first_node_in_group("inventory")
	var cursor = get_first_node_in_group("cursor")
	var m = party.member(0)
	m.def = load("res://data/party/fighter.tres")
	m.head = null
	var cap: Resource = load("res://data/items/leather_cap.tres")
	var helm: Resource = load("res://data/items/iron_helm.tres")
	var hood: Resource = load("res://data/items/hood.tres")
	var bare: int = party.stats(m).defence
	cursor.hold(ItemStack.of(cap, 1))
	var done: Dictionary = party.equip_from_cursor(0, cursor)
	check("head: Shift+click puts the cap on the head, not the body (+1)", done.done and m.head != null and m.head.def == cap and not cursor.is_holding() and party.stats(m).defence == bare + 1)
	cursor.hold(ItemStack.of(helm, 1))
	party.equip_from_cursor(0, cursor)
	check("head: the helm goes on (+2) and the cap onto the cursor", m.head.def == helm and cursor.held != null and cursor.held.def == cap and party.stats(m).defence == bare + 2)
	cursor.release()
	screen.show_screen(0, true)
	await process_frame
	await process_frame
	var slot = screen.head_slot
	check("head: the inventory shows it, and the slot takes helmets only", slot.get_item() == m.head and slot.refusal(ItemStack.of(load("res://data/items/leather_armour.tres"), 1)) != ""
			and slot.refusal(ItemStack.of(cap, 1)) == "" and screen.armour_slot.refusal(ItemStack.of(cap, 1)) != "")
	check("head: the sheet names it", screen.sheet.gear_labels[3].text == "H Iron Helm")
	var left: float = screen.sheet.get_global_rect().position.x
	var rect: Rect2 = screen.window.get_global_rect()
	check("head: the window still fits between its two sheets (%s)" % rect, left >= 0.0 and screen.sheet.get_global_rect().end.x <= rect.position.x and rect.end.x <= screen.details.get_global_rect().position.x
			and screen.details.get_global_rect().end.x <= 640.0 and [screen.sheet, screen.details, screen.window].all(func(p): return p.get_global_rect().end.y <= 360.0))
	screen.hide_screen()
	# The hood: half the dark's penalty; even the Monk may wear one.
	var where: Vector2i = player.cell
	var lit: bool = party.tile_is_lit()
	var full := int(load("res://data/light.tres").dark_hit_penalty)
	m.head = ItemStack.of(hood, 1)
	check("hood: it takes half the dark's penalty off", party.perk_value(m, "dark_aim") * 2.0 == full and party.dark_penalty(m) == (0 if lit else full / 2) and player.cell == where)
	m.def = load("res://data/party/monk.tres")
	check("head: the Monk wears a hood but no helmet", party.can_equip(m, hood) and not party.can_equip(m, cap) and not party.can_equip(m, helm))
	m.def = load("res://data/party/fighter.tres")
	# Saved, and an older save has nothing there.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	m.head = null
	party.load_state(saved)
	check("head: saved and loaded", party.member(0).head != null and party.member(0).head.def == hood)
	for h in saved.heroes:
		h.erase("head")
	check("head: an older save loads bareheaded", party.validate_state(saved, party.members.size()) == "")
	party.load_state(saved)
	check("head: ... with nothing on it", party.member(0).head == null)
	# From the floor: to whoever it helps.
	var floor_cap: RefCounted = ItemStack.of(cap, 1)
	check("head: Shift+click on a cap on the floor puts it on a bare head", party.equip_best(floor_cap) != "" and party.members.filter(func(o): return o.head != null and o.head.def == cap).size() == 1)
	party.load_state(before)
	_rest_everyone()


## The rest of the body (Party.body_gear): legs, boots, gloves, cloak, neck and two rings; and the paper doll that shows them.
func _check_worn() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	var before: Dictionary = party.save_state()
	var screen = get_first_node_in_group("inventory")
	var cursor = get_first_node_in_group("cursor")
	var m = party.member(0)
	m.def = load("res://data/party/fighter.tres")
	for place in m.worn:
		m.worn[place] = null
	var item := func(n: String) -> RefCounted: return ItemStack.of(load("res://data/items/%s.tres" % n), 1)
	var bare: int = party.stats(m).defence
	var names := {"legs": "leather_leggings", "boots": "leather_boots", "gloves": "leather_gloves", "cloak": "travel_cloak", "neck": "tooth_necklace"}
	for place in names:
		cursor.hold(item.call(names[place]))
		party.equip_from_cursor(0, cursor)
	check("worn: Shift+click puts each thing where it goes", names.keys().all(func(k): return m.worn[k] != null and m.worn[k].def == item.call(names[k]).def) and not cursor.is_holding())
	check("worn: only the leggings are armour (+1)", party.stats(m).defence == bare + 1)
	var rings := [item.call("iron_ring"), item.call("iron_ring"), item.call("iron_ring")]
	for r in rings:
		cursor.hold(r)
		party.equip_from_cursor(0, cursor)
	check("worn: a ring on each finger, the third takes the first's place", m.worn.ring_0 == rings[2] and m.worn.ring_1 == rings[1] and cursor.held == rings[0])
	cursor.release()
	check("worn: two of the same ring count once (5% dodge)", is_equal_approx(party.perk_value(m, "dodge"), 0.05))
	check("worn: gloves aim, the necklace feeds", party.perk_value(m, "ranged_hit") == 5.0 and is_equal_approx(party.perk_value(m, "food_faster"), 0.25))
	# The second of each (gear keys the systems already ask for).
	var worn_now: Dictionary = m.worn.duplicate()
	var second := {"legs": "chain_leggings", "boots": "hobnailed_boots", "gloves": "iron_gauntlets", "cloak": "rat_fur_cloak", "neck": "quartz_pendant", "ring_0": "moonstone_ring", "ring_1": "bone_ring"}
	for place in second:
		m.worn[place] = item.call(second[place])
	check("worn: chain leggings +2, and 5% slower", party.stats(m).defence == bare + 2 and is_equal_approx(party.burden(m), 1.05))
	check("worn: the rest give what they say", party.perk_value(m, "no_drag") > 0.0 and party.perk_value(m, "no_sickness") > 0.0 and is_equal_approx(party.gear_value(m, "follow_through"), 0.1)
			and is_equal_approx(party.gear_value(m, "spell_more"), 0.1) and is_equal_approx(party.gear_value(m, "mana_faster"), 0.15) and is_equal_approx(party.gear_value(m, "smite"), 0.15))
	check("worn: a Mage may wear the pendant and rings, not the mail", second.values().all(func(n):
		var kept: Resource = m.def
		m.def = load("res://data/party/mage.tres")
		var may: bool = party.can_equip(m, item.call(n).def)
		m.def = kept
		return may == (not n in ["chain_leggings", "iron_gauntlets"])))
	m.worn = worn_now
	m.hp = 20
	check("cloak: fire, acid and gas hurt half as much, a blow does not", party.hurt(m, 6, "fire") == 3 and party.hurt(m, 1, "gas") == 1 and party.hurt(m, 3, "acid") == 2 and party.hurt(m, 4, "monster") == 4)
	party.webbed_left = 0.0
	party.web_party(null, 4.0)
	check("boots: a web holds the party half as long", is_equal_approx(party.webbed_left, 2.0))
	party.webbed_left = 0.0
	get_first_node_in_group("web_overlay").show_web(0.0)

	# The screen.
	screen.show_screen(0, true)
	await process_frame
	await process_frame
	check("doll: a slot for everything, 24 in the pack", screen.worn_slots.size() == 7 and screen.backpack_slots.size() == 24 and range(7).all(func(i): return screen.worn_slots[i].get_item() == m.worn.values()[i]))
	check("doll: each slot takes its own kind", screen.worn_slots[0].refusal(item.call("leather_boots")) != "" and screen.worn_slots[1].refusal(item.call("leather_boots")) == "" and screen.worn_slots[6].refusal(rings[0]) == ""
			and screen.armour_slot.refusal(item.call("travel_cloak")) != "")
	check("doll: the Fighter stands there full length", screen.figure.texture.resource_path.ends_with("figures/fighter.png"))
	check("doll: every class has a figure that fits (at most 200x280)", load("res://data/classes.tres").classes.all(func(c):
		var path := "res://art/figures/%s.png" % c.class_id
		return ResourceLoader.exists(path) and load(path).get_width() <= 200 and load(path).get_height() <= 280))
	var doll: Rect2 = screen.window.get_global_rect()
	var all: Array = screen.worn_slots + screen.hand_slots + screen.quick_slots + [screen.armour_slot, screen.head_slot, screen.floor_slot, screen.figure]
	check("doll: nothing overlaps, all inside the window (%s)" % doll, all.all(func(a): return doll.encloses(a.get_global_rect()) and all.all(func(b): return a == b or not a.get_global_rect().intersects(b.get_global_rect()))))
	check("doll: the window is on the screen, clear of both sheets", Rect2(0, 0, 640, 360).encloses(doll) and not doll.intersects(screen.sheet.get_global_rect()) and not doll.intersects(screen.details.get_global_rect()))
	screen.worn_slots[1]._click_slot()
	check("doll: a click takes the boots off", m.worn.boots == null and cursor.held != null and cursor.held.def == item.call("leather_boots").def)

	# The floor in front.
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	if screen.can_drop_on_floor():
		var lay: Array = dungeon.items[front].pile.duplicate() if dungeon.item_at(front) != null else []
		screen.floor_slot._click_floor()
		check("floor: a click puts the boots down in front", not cursor.is_holding() and dungeon.item_at(front).def == item.call("leather_boots").def and screen.floor_slot.get_item() == dungeon.item_at(front))
		screen.floor_slot._click_floor()
		check("floor: ...and another picks them up", cursor.is_holding() and cursor.held.def == item.call("leather_boots").def and (dungeon.items[front].pile.size() if dungeon.item_at(front) != null else 0) == lay.size())
	else:
		check("floor: nothing to reach for here", screen.floor_item() == null)
	cursor.release()
	screen.hide_screen()

	# Saved; an older save has nothing there; a damaged one is refused.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	for place in m.worn:
		m.worn[place] = null
	party.load_state(saved)
	check("worn: saved and loaded", party.member(0).worn.cloak != null and party.member(0).worn.ring_1 != null and party.member(0).worn.boots == null)
	saved.heroes[0].worn.cloak = 7
	check("worn: a damaged save is refused", party.validate_state(saved, party.members.size()) != "")
	for h in saved.heroes:
		h.erase("worn")
		h.backpack.resize(12)
	check("worn: an older save still loads", party.validate_state(saved, party.members.size()) == "")
	party.load_state(saved)
	check("worn: ... with nothing on and a bigger pack", party.member(0).worn.values().all(func(s): return s == null) and party.member(0).backpack.size() == 24)
	party.load_state(before)
	_rest_everyone()


## The class items (ItemDef.gives; docs/combat_design.md "Class items"): the lutes, the Bone Sceptre, the Bearskin and the Hand Wraps.
func _check_class_items() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	party.fight._end()
	party.set_process(false)
	var before: Dictionary = party.save_state()
	var Quality: GDScript = load("res://scripts/quality.gd")
	var hud: Node = get_first_node_in_group("hud")
	var item := func(name: String) -> Resource: return load("res://data/items/%s.tres" % name)
	var stack := func(name: String): return ItemStack.of(item.call(name), 1)
	var become := func(m, id: String) -> void:
		m.def = load("res://data/party/%s.tres" % id)
		m.start = load("res://scripts/levelling.gd").class_scores(m.def)
		m.hands = [null, null]
		m.armour = null
		party._set_level(m, 1)
		m.hp = party.stats(m).max_hp
		m.mana = float(party.stats(m).max_mana)
		m.cooldown_left = 0.0

	# Who may have which.
	var owners := {"lute": "bard", "magic_lute": "bard", "bone_sceptre": "necromancer", "bearskin": "barbarian", "hand_wraps": "monk", "captains_shield": "fighter", "blessed_censer": "cleric",
			"antler_staff": "druid", "oathblade": "paladin", "shadow_cloak": "thief", "long_bow": "ranger", "wizards_staff": "mage", "runed_blade": "spellsword"}
	var m = party.member(0)
	var wrong := []
	for def in load("res://data/classes.tres").classes:
		m.def = def
		for name in owners:
			if party.can_equip(m, item.call(name)) != (owners[name] == def.class_id):
				wrong.append([def.class_id, name])
	check("class items: each is for its one class %s" % [wrong], wrong.is_empty())
	check("class items: the Bard starts with a dagger and a plain lute", load("res://data/party/bard.tres").start_hands == [item.call("dagger"), item.call("lute")])
	check("class items: the tooltip says what one does, and its quality too", item.call("bearskin").extra_text() == item.call("bearskin").does
			and Quality.make(item.call("hand_wraps"), "fine").extra_text().split("\n").size() == 2 and Quality.make(item.call("magic_lute"), "fine") == item.call("magic_lute"))

	# The lutes, from the middle row.
	var back = party.member(2)
	become.call(back, "bard")
	back.hands = [null, stack.call("lute")]
	check("lute: it is strummed, from the middle row too", party.action_for(2, 1) == party.Act.STRUM and party.action_for(2, 0) == party.Act.CANT_REACH and party.strum_damage(back, item.call("lute")) == Vector2i(1, 3))
	party.act(2, 1)
	check("lute: nobody in front costs nothing", back.cooldown_left == 0.0 and str(hud.lines[-1].text) == "There is nothing to target.")
	var foe = dungeon.spawn_monster(load("res://data/monsters/skullslug.tres"), SPOT + Vector2i(1, 0))
	foe.set_process(false)
	var mana: float = back.mana
	var dealt := []
	for i in 40:
		var hp: int = foe.hp
		back.cooldown_left = 0.0
		party.act(2, 1)
		dealt.append(hp - foe.hp)
		foe.hp = foe.max_hp()
	check("lute: 1 to 3, never a miss, past the Skull Slug's armour, for no mana (%d to %d)" % [dealt.min(), dealt.max()], dealt.min() == 1 and dealt.max() == 3 and back.mana == mana and back.cooldown_left > 0.0)
	var power: float = party.song_power(back)
	back.hands[1] = stack.call("magic_lute")
	check("magic lute: songs a quarter stronger, and a harder strum", is_equal_approx(party.song_power(back), power + 0.25) and party.strum_damage(back, item.call("magic_lute")) == Vector2i(3, 5))
	back.cooldown_left = 0.0
	party.cast(2, party.ABILITY_HAND, back.def.abilities[0])
	mana = back.mana
	party._tick_songs(4.0)
	check("magic lute: a song drains 1 mana every 4 s, not 3, and a strum does not stop it", is_equal_approx(back.mana, mana - 1.0))
	back.cooldown_left = 0.0
	party.act(2, 1)
	check("magic lute: ...the song plays on", back.songs.size() == 1)
	back.hands[0] = stack.call("magic_lute")
	check("class items: two of the same count once", is_equal_approx(party.song_power(back), power + 0.25))
	foe.hp = 1
	back.cooldown_left = 0.0
	party.act(2, 1)
	check("lute: it can kill", foe.dying or not is_instance_valid(foe))
	dungeon.clear_monsters()
	party.stop_songs(back)

	# The Bearskin.
	become.call(m, "barbarian")
	var bare: int = party.stats(m).defence
	party._add_rage(m, 10.0)
	check("bearskin: 10 rage is 10 without it", is_equal_approx(m.rage, 10.0))
	m.rage = 0.0
	m.armour = stack.call("bearskin")
	party._add_rage(m, 10.0)
	check("bearskin: 13 with it, and +3 defence", is_equal_approx(m.rage, 13.0) and party.stats(m).defence == bare + 3)

	# The Hand Wraps.
	become.call(m, "monk")
	var fists = party.stats(m)
	m.hands[0] = stack.call("hand_wraps")
	var wrapped = party.stats(m)
	check("hand wraps: fists hit for 1 more, whichever hand strikes, and the hand still strikes", wrapped.damage_min == fists.damage_min + 1 and wrapped.damage_max == fists.damage_max + 1
			and party.stats(m, 1).damage_max == wrapped.damage_max and party.action_for(0, 0) == party.Act.MELEE and is_equal_approx(party.perk_value(m, "counter_more"), 0.25))
	check("hand wraps: Shift+click shows what they add", party.equip_change(m, item.call("hand_wraps")).delta == 0.0)
	m.hands[0] = null
	check("hand wraps: ...1 a blow against bare hands", is_equal_approx(party.equip_change(m, item.call("hand_wraps")).delta, 1.0))
	m.hands = [stack.call("hand_wraps"), ItemStack.of(Quality.make(item.call("charm"), "fine"), 1)]
	check("hand wraps: a Fine charm in the other hand still counts", party.stats(m).damage_max > wrapped.damage_max)

	# The Bone Sceptre.
	become.call(back, "necromancer")
	check("bone sceptre: nothing without it", party.party_perk_value("minion_damage") == 0.0)
	back.hands[0] = stack.call("bone_sceptre")
	check("bone sceptre: minions hit a quarter harder, Life Drain gives a quarter more", is_equal_approx(party.party_perk_value("minion_damage"), 0.25) and is_equal_approx(party.perk_value(back, "drain_more"), 0.25))
	dungeon.corpses.leave(load("res://data/monsters/skeleton.tres"), SPOT + Vector2i(1, 0))
	back.mana = 10.0
	check("bone sceptre: one raised with it stands 135 s, not 90", party.cast(2, party.ABILITY_HAND, back.def.abilities[0]) and party.minions.size() == 1 and is_equal_approx(party.minions[0].minion_left, 135.0))
	party.dismiss_minions(true)
	dungeon.corpses.clear()

	# Step 2: the other eight. The Captain's Shield.
	var other = party.member(1)
	foe = dungeon.spawn_monster(load("res://data/monsters/goblin.tres"), SPOT + Vector2i(1, 0))
	foe.set_process(false)
	become.call(m, "fighter")
	become.call(other, "thief")
	var struck := func(who, times: int) -> int:  # How many of these certain blows landed on this hero.
		var landed := 0
		for i in times:
			who.hp = party.stats(who).max_hp
			party.take_hit_from(foe, who)
			landed += 1 if who.hp < party.stats(who).max_hp else 0
		return landed
	var defence: int = party.stats(m).defence
	var open: int = struck.call(m, 600)
	m.hands[1] = stack.call("captains_shield")
	check("captain's shield: +3 defence", party.stats(m).defence == defence + 3)
	m.base.defence -= 3  # (The same odds as before, so only the block differs.)
	var shut: int = struck.call(m, 600)
	check("captain's shield: about one landed blow in seven stopped (%d landed without, %d with)" % [open, shut], shut < open * 0.93 and shut > open * 0.77)
	check("captain's shield: the log says so", hud.lines.slice(-60).any(func(l): return str(l.text).contains("shield stops the goblin cold.")))
	m.base.defence += 3

	# The Shadow Cloak.
	var picked := func() -> int:
		var n := 0
		for i in 1000:
			n += 1 if party._pick_target([m, other]) == other else 0
		return n
	other.armour = stack.call("shadow_cloak")
	var hidden: int = picked.call()
	other.armour = null
	var seen: int = picked.call()
	check("shadow cloak: picked half as often of two (%d in 1000, %d without)" % [hidden, seen], hidden > 200 and hidden < 300 and seen > 440 and seen < 560)
	check("shadow cloak: alone in reach, no use", party._pick_target([other]) == other)
	dungeon.clear_monsters()

	# The Oathblade.
	become.call(m, "paladin")
	foe = dungeon.spawn_monster(load("res://data/monsters/skullslug.tres"), SPOT + Vector2i(1, 0))
	foe.set_process(false)
	var verdict: Resource = load("res://data/spells/judgement.tres")
	var most := func() -> int: return range(60).map(func(_i): return party.judgement_bonus(m, verdict, foe)).max()
	var plain: int = most.call()
	m.hands[0] = stack.call("oathblade")
	var sworn: int = most.call()
	m.vow_broken = true
	check("oathblade: Judgement does 3 more, but not with the Vow broken", sworn == plain + 3 and most.call() == plain)
	m.vow_broken = false

	# The Wizard's Staff.
	become.call(back, "mage")
	back.hands = [stack.call("spellbook"), stack.call("wizards_staff")]
	mana = back.mana
	dungeon.clear_monsters()
	foe = dungeon.spawn_monster(load("res://data/monsters/skullslug.tres"), SPOT + Vector2i(3, 0))
	foe.set_process(false)
	dealt = []
	for i in 40:
		var hp: int = foe.hp
		back.cooldown_left = 0.0
		party.act(2, 1)
		dealt.append(hp - foe.hp)
		foe.hp = foe.max_hp()
	check("wizard's staff: a spark three tiles off, 1 to 3, no mana", dealt.min() == 1 and dealt.max() == 3 and back.mana == mana)
	back.base.spell_crit = -100
	dealt = []
	for i in 80:
		var hp: int = foe.hp
		back.cooldown_left = 0.0
		back.mana = 10.0
		party.cast(2, 0, load("res://data/spells/magic_missile.tres"))
		dealt.append(hp - foe.hp)
		foe.hp = foe.max_hp()
	check("wizard's staff: Magic Missile 2 to 7, not 2 to 6 (%d to %d)" % [dealt.min(), dealt.max()], dealt.min() == 2 and dealt.max() == 7)
	dungeon.clear_monsters()

	# The Blessed Censer.
	become.call(back, "cleric")
	back.hands = [stack.call("holy_symbol"), stack.call("blessed_censer")]
	party.swap_positions(0, 2)
	check("blessed censer: the hand that holds it still strikes", party.action_for(0, 1) == party.Act.MELEE)
	party.swap_positions(0, 2)
	become.call(m, "fighter")
	m.hp = 1
	other.hp = 1
	back.mana = 10.0
	back.cooldown_left = 0.0
	party.cast(2, 0, load("res://data/spells/heal.tres"), 0)
	var gained: int = m.hp - 1
	check("blessed censer: a Heal gives a third to the most hurt other too (%d and %d)" % [gained, other.hp - 1], gained > 0 and other.hp - 1 == ceili(gained * 0.33 - 0.001))

	# The Antler Staff.
	become.call(back, "druid")
	back.hands[0] = stack.call("antler_staff")
	check("antler staff: poultices a quarter stronger", is_equal_approx(party.perk_value(back, "heal_more"), 0.25))
	var bear: Resource = load("res://data/spells/bear_shape.tres")
	back.mana = 10.0
	check("antler staff: a shape lasts half as long again", party.cast(2, party.ABILITY_HAND, bear) and is_equal_approx(back.shape_left, bear.shape_seconds * 1.5))
	party._own_shape(back)

	# The Long Bow.
	become.call(back, "ranger")
	back.hands = [stack.call("bow"), ItemStack.of(item.call("quiver"), 1)]
	back.hands[1].loaded = 20
	var aim := func() -> float:
		back.cooldown_left = 0.0
		party.act(2, 0)
		return back.cooldown_left
	foe = dungeon.spawn_monster(load("res://data/monsters/skullslug.tres"), SPOT + Vector2i(1, 0))
	foe.set_process(false)
	var short_range: Vector2i = party.shot_damage(back, item.call("bow"))
	var quick: float = aim.call()
	back.hands[0] = stack.call("long_bow")
	check("long bow: a quarter slower, two harder at least and three at most, two tiles further", is_equal_approx(aim.call(), quick * 1.25)
			and party.shot_damage(back, item.call("long_bow")) == short_range + Vector2i(2, 3) and party.perk_value(back, "shot_range") == 2.0)
	dungeon.clear_monsters()

	# The Runed Blade.
	become.call(back, "spellsword")
	back.hands[0] = stack.call("runed_blade")
	back.mana = 10.0
	party.cast(2, party.ABILITY_HAND, back.def.abilities[0])
	check("runed blade: an enchantment lasts 6 blows and 30 s, not 4 and 20", back.enchants.size() == 1 and back.enchants[0].hits == 6 and is_equal_approx(back.enchants[0].left, 30.0))

	party.load_state(before)
	party.set_process(true)
	_rest_everyone()
	CombatRules.rng().state = dice_state


func _check_paladin() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	party.fight._end()
	var before: Dictionary = party.save_state()
	var LevellingScript: GDScript = load("res://scripts/levelling.gd")
	var monster_level: int = LevellingScript.monster_level
	var m = party.members.filter(func(o): return o.class_id() == "cleric")[0]
	if m.slot != 0:
		party.swap_positions(m.slot, 0)
	var other = party.member(1)
	m.def = load("res://data/party/paladin.tres")
	m.start = LevellingScript.class_scores(m.def)
	for o in party.members:
		o.hands = [null, null]
		o.buffs.clear()
	party._set_level(m, 1)
	m.hp = party.stats(m).max_hp
	_check_ladder_shape(m)
	party.end_holy_light(true)
	party.set_process(false)  # (The clock is moved by hand.)
	party.fight.set_process(false)
	var hud: Node = get_first_node_in_group("hud")
	var lay: Resource = load("res://data/spells/lay_on_hands.tres")
	var judgement: Resource = load("res://data/spells/judgement.tres")
	var put := func(spell: Resource, on := 0, mana := 30.0) -> bool:
		m.mana = mana
		m.cooldown_left = 0.0
		return party.cast(m.slot, party.ABILITY_HAND, spell, on)
	var fresh := func() -> void:
		DungeonMap.flags.erase(party._uses_flag(m, lay))

	# Lay on Hands.
	check("paladin: his two abilities, and no holy symbol", party.spells_in(m.slot, party.ABILITY_HAND) == [lay, judgement] and not party.can_equip(m, load("res://data/items/holy_symbol.tres")))
	other.hp = party.stats(other).max_hp
	check("paladin: no hands on the healthy, no use spent", not put.call(lay, other.slot) and party.uses_left(m, lay) == 1)
	other.hp = 1
	check("paladin: Lay on Hands, 12 HP for no mana: %s" % hud.last_message, put.call(lay, other.slot, 0.0) and other.hp == 13 and m.mana == 0.0)
	other.hp = 1
	check("paladin: once between camps: %s" % hud.last_message, party.uses_left(m, lay) == 0 and not put.call(lay, other.slot) and other.hp == 1)
	party._on_camp_perks()
	party._set_level(m, 4)
	m.hp = 1
	var gives: int = 12 + 6 + party.stats(m).heal_bonus
	check("paladin: back after a rest, +2 a level, on himself too (%d)" % (m.hp - 1), put.call(lay, m.slot) and m.hp == mini(1 + gives, party.stats(m).max_hp))
	var was: Resource = other.def
	other.def = load("res://data/party/necromancer.tres")
	other.hp = 1
	fresh.call()
	var laid: bool = put.call(lay, other.slot)
	check("paladin: refused on the Necromancer, no use spent (level 4: Steadfast has two)", not laid and other.hp == 1 and party.uses_left(m, lay) == 2)
	other.def = was
	other.hp = party.stats(other).max_hp
	party._set_level(m, 1)

	# The aura and the Vow.
	var plain: int = party.stats(other, -1, false).defence
	check("paladin: the aura is +1 defence on everybody", party.aura() == 1 and party.stats(other).defence == plain + 1 and party.stats(m).defence == party.stats(m, -1, false).defence + 1)
	party._add_buff(other, load("res://data/spells/shield.tres"))
	check("paladin: ...on top of Shield", party.stats(other).defence == plain + 1 + load("res://data/spells/shield.tres").buff_defence)
	other.buffs.clear()
	var foe: Node = _monster("skeleton", AHEAD_1)
	foe.set_process(false)
	var kill := func(mon: Node) -> void:
		mon.take_hit({"hit": true, "damage": 9999, "chance": 100, "crit": false, "by": 1})
	party.fight.noticed(foe)
	party.fight._end()
	check("paladin: a monster only seen is no broken Vow", not m.vow_broken)
	foe.take_hit({"hit": false, "damage": 0, "chance": 0, "crit": false, "by": 1})
	party.fight._end()
	check("paladin: one that was swung at and left alive breaks it: %s" % hud.last_message, m.vow_broken and party.aura() == 0 and party.stats(other).defence == plain
			and hud.lines.any(func(l): return "left alive" in str(l)))
	party._on_camp_perks()
	check("paladin: a rest does not mend it", m.vow_broken)
	party.fight.noticed(foe)
	party.fight._end()
	check("paladin: nor does a fight with no blow in it", m.vow_broken)
	kill.call(foe)
	party.fight._end()
	check("paladin: a fight won does", not m.vow_broken and party.aura() == 1)
	foe = _monster("goblin", AHEAD_1)
	foe.set_process(false)
	party.take_hit_from(foe)
	party.fight._end()
	check("paladin: a monster that only struck counts", m.vow_broken)
	kill.call(foe)
	party.fight._end()
	m.hp = 0
	foe = _monster("goblin", AHEAD_1)
	foe.set_process(false)
	party.take_hit_from(foe)
	check("paladin: dead, no aura", party.aura() == 0)
	party.fight._end()
	check("paladin: ...and nobody's Vow to break", not m.vow_broken)
	m.hp = party.stats(m).max_hp
	party.take_hit_from(foe)
	party._judge_stairs()
	check("paladin: the stairs with a fight unfinished break it", m.vow_broken)
	kill.call(foe)
	party.fight._end()
	var a: Node = _monster("swarm_slime", AHEAD_1)
	var b: Node = _monster("swarm_slime", AHEAD_1 + Vector2i(1, 0))
	a.set_process(false)
	b.set_process(false)
	party.fight.blow(a)
	party.fight.merged([a, b], b)
	dungeon.clear_monsters()
	party.fight._end()
	check("paladin: monsters taken off the level are not left alive", not m.vow_broken)

	# Judgement.
	foe = _monster("skeleton", AHEAD_1)
	foe.set_process(false)
	foe.max_hp_override = 1000000
	foe.hp = 1000000
	m.base.crit_base = -100
	m.base.damage_min = 1
	m.base.damage_max = 1
	var fist: int = party.stats(m).damage_min
	check("paladin: Judgement, 2 mana, 10 s: %s" % hud.last_message, put.call(judgement) and m.mana == 28.0 and m.judge == judgement and is_equal_approx(m.judge_left, 10.0))
	check("paladin: not twice over, nothing spent", not put.call(judgement) and m.mana == 30.0)
	var strikes := func(kind: String, times: int, level: int) -> Dictionary:
		dungeon.clear_monsters()
		party._set_level(m, level)
		m.base.crit_base = -100
		var it: Node = _monster(kind, AHEAD_1)
		it.set_process(false)
		it.max_hp_override = 1000000
		var s = party.stats(m)
		var out := {"least": 999, "most": 0}
		for i in times:
			m.judge = null
			put.call(judgement)
			m.cooldown_left = 0.0
			it.hp = 1000000
			party.act(m.slot, 0)
			if it.hp == 1000000:
				if m.judge == null:
					out.lost = true
				continue
			if m.judge != null:
				out.kept = true
			out.least = mini(out.least, 1000000 - it.hp - s.damage_min)
			out.most = maxi(out.most, 1000000 - it.hp - s.damage_max)
		return out
	var undead: Dictionary = strikes.call("skeleton", 300, 1)
	check("paladin: +4 to 8 on the undead, spent on a hit, kept on a miss %s" % undead, undead == {"least": 4, "most": 8})
	check("paladin: ...the same on the cursed", strikes.call("slime", 300, 1) == {"least": 4, "most": 8})
	var living: Dictionary = strikes.call("goblin", 300, 1)
	check("paladin: +1 to 2 on anything else %s" % living, living == {"least": 1, "most": 2})
	var grown: Dictionary = strikes.call("skeleton", 300, 6)
	check("paladin: +3 at level 6 %s" % grown, grown == {"least": 7, "most": 11})
	party._set_level(m, 1)
	put.call(judgement)
	party._tick_vow(10.1)
	check("paladin: gone after 10 s: %s" % hud.last_message, m.judge == null)
	put.call(judgement)
	party._on_camp_perks()
	check("paladin: gone after a rest", m.judge == null)
	var minion = party.raise_minion(load("res://data/monsters/skeleton.tres"), 1.0, 60.0)
	minion = party.minions[0]
	var had: int = minion.hp
	put.call(judgement)
	party._judged(m, party._monster_in_reach(1))
	check("paladin: the flash burns a minion for 3: %s" % hud.last_message, minion.hp == had - 3)
	minion.hp = 1
	check("paladin: no hands on a minion", not put.call(lay, minion.slot))
	party.dismiss_minions(true)
	if m.slot != 0:
		party.swap_positions(m.slot, 0)
	other = party.member(1)

	# Judgement on the ground.
	dungeon.clear_monsters()
	var zones_were: Array = DungeonMap.CURSE_ZONES
	dungeon.curse.pocket_left = 0.0
	DungeonMap.CURSE_ZONES = [{"id": "paladin_zone", "tiles": [SPOT]}]
	check("paladin: Judgement in cursed air opens a pocket for 5 mana", party.spell_cost(m, judgement) == 5 and not put.call(judgement, 0, 4.0) and put.call(judgement) and m.mana == 25.0 and m.judge == null
			and not dungeon.flame_blocked(SPOT) and is_equal_approx(dungeon.curse.pocket_left, 20.0))
	foe = _monster("skeleton", AHEAD_1)
	foe.set_process(false)
	check("paladin: ...but with a monster in front it is for the monster", party.spell_cost(m, judgement) == 2 and put.call(judgement) and m.judge == judgement)
	m.judge = null
	dungeon.clear_monsters()
	DungeonMap.CURSE_ZONES = zones_were
	dungeon.curse.pocket_left = 0.0
	var thin := Vector2i(7, 9)
	var stage: int = DungeonMap.corrupted_left.get(thin, 1)
	DungeonMap.corrupted_left[thin] = 2  # (A thick one, so the level stays as it is.)
	player.restore(thin + Vector2i(-1, 0), EAST)
	check("paladin: on a corrupted wall it is a Bless, 5 mana", put.call(judgement) and m.mana == 25.0 and m.judge == null and DungeonMap.corrupted_left[thin] == 1)
	DungeonMap.corrupted_left[thin] = stage
	player.restore(SPOT, EAST)

	# The perks.
	_only_perks(m, ["steadfast", "beacon", "stand_between", "clear_conscience", "in_your_place"])
	fresh.call()
	check("paladin: Steadfast, two uses; Beacon, +2", party.uses_left(m, lay) == 2 and party.aura() == 2)
	foe = _monster("goblin", AHEAD_1)
	foe.set_process(false)
	var with_vow: int = party._attack_mods(m, foe, null, false, false).hit
	m.vow_broken = true
	check("paladin: Clear conscience, +10 to hit while it holds", with_vow == party._attack_mods(m, foe, null, false, false).hit + 10)
	m.vow_broken = false
	var most: int = party.stats(other).max_hp
	var shares := {}
	DungeonMap.set_flag("perk.in_your_place.%d" % m.hero_index, true)
	for i in 400:
		m.hp = 500
		other.hp = most / 4 - 1 if i % 2 == 0 else most
		var had_other: int = other.hp
		party.take_hit_from(foe)
		if other.hp < had_other:
			var lost: int = had_other - other.hp
			if i % 2 == 0:
				shares["weak"] = shares.get("weak", true) and (500 - m.hp == lost or 500 - m.hp == lost - 1 or other.hp == 0)
			else:
				shares["well"] = shares.get("well", true) and m.hp == 500
	check("paladin: Stand between halves a blow on a hero nearly down, no other %s" % shares, shares == {"weak": true, "well": true})
	DungeonMap.flags.erase("perk.in_your_place.%d" % m.hero_index)
	m.hp = 30
	other.hp = 5
	party.hurt(other, 7, "monster")
	check("paladin: In your place, all of it on him", other.hp == 5 and m.hp == 23)
	party.hurt(other, 7, "monster")
	check("paladin: ...once between camps", other.hp == 0 and m.hp == 23)
	party._on_camp_perks()
	check("paladin: ...and back after a rest", not DungeonMap.flag("perk.in_your_place.%d" % m.hero_index, false))
	other.hp = most
	_only_perks(m, ["steadfast", "zeal", "open_hands", "make_amends", "dawn"])
	m.hp = party.stats(m).max_hp
	fresh.call()
	other.hp = 1
	var amount: int = 12 + 2 * (m.level - 1) + party.stats(m).heal_bonus
	put.call(lay, other.slot)
	check("paladin: Open hands, half as much again (%d)" % (other.hp - 1), other.hp == mini(party.stats(other).max_hp, 1 + ceili(amount * 1.5)))
	put.call(judgement)
	check("paladin: Zeal, two blows", m.judge_blows == 2)
	dungeon.clear_monsters()
	foe = _monster("skeleton", AHEAD_1)
	var near: Node = _monster("slime", AHEAD_1 + Vector2i(1, 0))
	var goblin: Node = _monster("goblin", SPOT + Vector2i(-1, 0))
	for mon in [foe, near, goblin]:
		mon.set_process(false)
		mon.max_hp_override = 1000
		mon.hp = 1000
	party._judged(m, foe)
	check("paladin: Dawn burns the cursed two tiles off, not the goblin (%d)" % (1000 - near.hp), near.hp < 1000 and goblin.hp == 1000 and foe.hp == 1000 and m.judge_blows == 1)
	party.fight._end()
	check("paladin: Make amends counts 60 s", m.vow_broken and is_equal_approx(m.vow_mends_in, 60.0))
	party._tick_vow(30.0)
	check("paladin: ...not before", m.vow_broken)

	# Saved.
	var stored = JSON.parse_string(JSON.stringify(party.save_state()))
	m.vow_broken = false
	m.judge = null
	party.load_state(stored)
	check("paladin: a broken Vow and a ready Judgement saved and loaded", false if m.judge != null else m.vow_broken and is_equal_approx(m.vow_mends_in, 30.0))
	put.call(judgement)
	m.judge_left = 4.5
	stored = JSON.parse_string(JSON.stringify(party.save_state()))
	m.judge = null
	party.load_state(stored)
	check("paladin: ...the Judgement too", m.judge == judgement and m.judge_blows == 2 and is_equal_approx(m.judge_left, 4.5))
	party._tick_vow(30.1)
	check("paladin: ...and it mends: %s" % hud.last_message, not m.vow_broken and party.aura() == 1)
	var bad = stored.duplicate(true)
	bad.heroes[0].vow = {"broken": "x"}
	var worse = stored.duplicate(true)
	worse.heroes[0].judgement = {"spell": 4}
	var old = stored.duplicate(true)
	for h in old.heroes:
		h.erase("vow")
		h.erase("judgement")
	check("paladin: damaged ones refused, an older save fine", party.validate_state(bad) != "" and party.validate_state(worse) != "" and party.validate_state(old) == "")

	# On the party panel.
	put.call(judgement)
	party.hp_changed.emit(m.slot)
	await process_frame
	await process_frame
	var panel: Dictionary = get_first_node_in_group("party_hud").panels[m.slot]
	check("paladin: the panel shows his Vow and the ready Judgement", panel.vow_mark.visible and panel.vow_mark.modulate == Color.WHITE and panel.hands[0].has_meta("judge") and panel.hands[0].get_meta("judge").glow.visible)
	m.vow_broken = true
	m.judge = null
	await process_frame
	await process_frame
	check("paladin: ...the gold gone when it is broken", panel.vow_mark.modulate != Color.WHITE and not panel.hands[0].get_meta("judge").glow.visible)
	party.set_process(true)
	party.fight.set_process(true)
	dungeon.clear_monsters()
	party.fight._end()
	party.load_state(before)
	LevellingScript.monster_level = monster_level
	CombatRules.rng().state = dice_state



func _check_spellsword() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	dungeon.oil.load_state({"slicks": [], "burning": []})
	player.restore(SPOT, EAST)
	party.fight._end()
	var before: Dictionary = party.save_state()
	var LevellingScript: GDScript = load("res://scripts/levelling.gd")
	var monster_level: int = LevellingScript.monster_level
	var m = party.members.filter(func(o): return o.class_id() == "mage")[0]
	if m.slot != 0:
		party.swap_positions(m.slot, 0)
	m.def = load("res://data/party/spellsword.tres")
	m.start = LevellingScript.class_scores(m.def)
	m.hands = [ItemStack.of(load("res://data/items/dagger.tres"), 1), null]
	m.armour = null
	party._set_level(m, 1)
	m.hp = party.stats(m).max_hp
	_check_ladder_shape(m)
	party.set_process(false)  # (The clock is moved by hand.)
	var hud: Node = get_first_node_in_group("hud")
	var kinds := {}
	for k in ["fire", "frost", "shock"]:
		kinds[k] = load("res://data/spells/enchant_%s.tres" % k)
	var put := func(kind: String) -> bool:
		m.mana = 30.0
		m.cooldown_left = 0.0
		return party.cast(m.slot, party.ABILITY_HAND, kinds[kind])
	var foe: Node = _monster("troll", AHEAD_1)
	foe.set_process(false)
	foe.max_hp_override = 1000000
	# Blows with one kind on the blade, each enchantment kept fresh. {least, most, slowed, jolts, fire}
	var fight := func(foe, on: Array, times: int) -> Dictionary:
		var out := {"least": 999, "most": 0, "landed": 0, "slowed": 0, "jolts": 0, "mana": 0}
		for i in times:
			m.enchants.clear()
			for k in on:
				m.enchants.append({"spell": kinds[k], "hits": 4, "left": 20.0})
			foe.hp = 1000000
			for id in ["slowed", "burning", "held"]:
				foe.remove_status(id, false)
			foe.attack_cooldown = 0.01
			m.cooldown_left = 0.0
			m.mana = 1.0
			m.hands[0] = ItemStack.of(load("res://data/items/dagger.tres"), 1)  # (It may have slipped.)
			party.act(m.slot, 0)
			var dealt: int = 1000000 - foe.hp
			if dealt == 0:
				continue
			out.landed += 1
			out.slowed += int(foe.has_status("slowed"))
			out.jolts += int(foe.attack_cooldown > 1.0)
			out.mana += int(m.mana >= 2.0)
			out.least = mini(out.least, dealt)
			out.most = maxi(out.most, dealt)
		return out

	# Putting it on.
	m.hands[0] = null
	m.mana = 6.0
	check("spellsword: no weapon, no enchantment and no mana spent: %s" % hud.last_message, not put.call("frost") and m.mana == 30.0 and m.enchants.is_empty())
	m.hands[0] = ItemStack.of(load("res://data/items/bow.tres"), 1)
	check("spellsword: nor on a bow", not put.call("frost"))
	m.hands[0] = ItemStack.of(load("res://data/items/dagger.tres"), 1)
	check("spellsword: Frost, 3 mana, 4 blows or 20 s, and his wait starts: %s" % hud.last_message, put.call("frost") and m.mana == 27.0 and m.cooldown_left > 0.0
			and m.enchants.size() == 1 and m.enchants[0].hits == 4 and is_equal_approx(m.enchants[0].left, 20.0))
	put.call("shock")
	check("spellsword: one at a time, the new one takes its place", m.enchants.size() == 1 and party.has_enchant(m, "shock"))
	m.mana = 1.0
	m.cooldown_left = 0.0
	check("spellsword: too little mana: refused", not party.cast(m.slot, party.ABILITY_HAND, kinds.fire) and party.has_enchant(m, "shock") and m.mana == 1.0)

	# What it does. (Seeded dice; his Intelligence gives nothing until he puts points in.)
	m.base.crit_base = -100  # (No crits, so the damage is what it is.)
	var s = party.stats(m, 0)
	var bare: Dictionary = fight.call(foe, [], 300)
	check("spellsword: a bare blade %d-%d" % [bare.least, bare.most], bare.least == s.damage_min and bare.most == s.damage_max and bare.slowed == 0 and bare.jolts == 0)
	var fire: Dictionary = fight.call(foe, ["fire"], 500)
	check("spellsword: Fire, 2 to 4 more (%d-%d)" % [fire.least, fire.most], fire.least == s.damage_min + 2 and fire.most == s.damage_max + 4)
	m.base.intelligence += 9
	var bright: int = party.stats(m).spell_damage_bonus
	var frost: Dictionary = fight.call(foe, ["frost"], 300)
	check("spellsword: his Intelligence on a Frost blow (+%d: %d-%d)" % [bright, frost.least, frost.most], bright > 0 and frost.least == s.damage_min + bright and frost.most == s.damage_max + bright)
	fire = fight.call(foe, ["fire"], 500)
	check("spellsword: ...and once on a Fire one", fire.least == s.damage_min + 2 + bright and fire.most == s.damage_max + 4 + bright)
	m.base.intelligence -= 9
	check("spellsword: Frost slows a troll about six times in ten (%d of %d)" % [frost.slowed, frost.landed], frost.slowed > frost.landed * 0.45 and frost.slowed < frost.landed * 0.75)
	var shock: Dictionary = fight.call(foe, ["shock"], 600)
	check("spellsword: Shock costs a troll its blow about one time in ten (%d of %d)" % [shock.jolts, shock.landed], shock.jolts > shock.landed * 0.05 and shock.jolts < shock.landed * 0.16)
	foe.add_status(load("res://data/statuses/held.tres"), 5.0, -1, true)
	check("spellsword: ...a held monster has no blow to lose", not foe.lose_blow())
	foe.remove_status("held", false)
	foe.queue_free()
	DungeonMap.occupied.erase(AHEAD_1)
	await process_frame
	foe = _monster("skeleton", AHEAD_1)
	foe.set_process(false)
	foe.max_hp_override = 1000000
	shock = fight.call(foe, ["shock"], 600)
	check("spellsword: ...a skeleton one in four (%d of %d)" % [shock.jolts, shock.landed], shock.jolts > shock.landed * 0.18 and shock.jolts < shock.landed * 0.32)
	frost = fight.call(foe, ["frost"], 60)
	check("spellsword: ...and Frost always slows it", frost.slowed == frost.landed and frost.landed > 0)

	# It wears off by blows and by time.
	m.enchants = [{"spell": kinds.frost, "hits": 4, "left": 20.0}]
	var landed := 0
	for i in 60:
		foe.hp = 1000000
		m.hands[0] = ItemStack.of(load("res://data/items/dagger.tres"), 1)
		m.cooldown_left = 0.0
		party.act(m.slot, 0)
		landed += int(foe.hp < 1000000)
		await process_frame
		if m.enchants.is_empty():
			break
	check("spellsword: four landed blows and it is gone (%d): %s" % [landed, hud.last_message], landed == 4 and m.enchants.is_empty())
	put.call("shock")
	party._tick_enchants(19.0)
	var still: bool = party.has_enchant(m, "shock")
	party._tick_enchants(1.1)
	check("spellsword: ...or 20 s: %s" % hud.last_message, still and m.enchants.is_empty() and "sparks" in hud.last_message)

	# Fire is a flame: oil, light, a curse zone.
	var doused: Resource = load("res://data/statuses/doused.tres")
	m.enchants = [{"spell": kinds.fire, "hits": 40, "left": 20.0}]
	m.oiled_hits = 3
	foe.remove_status("burning", false)
	foe.add_status(doused, 20.0, -1, true)
	var burnt := false
	for i in 40:
		m.cooldown_left = 0.0
		m.hands[0] = ItemStack.of(load("res://data/items/dagger.tres"), 1)
		foe.hp = 1000000
		party.act(m.slot, 0)
		if foe.hp < 1000000:
			burnt = foe.has_status("burning") and 1000000 - foe.hp >= s.damage_min + 2 + 6
			break
	check("spellsword: his fire sets a doused monster burning, and the oil on the blade is kept", burnt and m.oiled_hits == 3)
	m.oiled_hits = 0
	for o in party.members:
		if o != m:
			o.hands = [null, null]
	party.holy_light_left = 0.0
	var lights: Array = party.held_lights()
	check("spellsword: a burning blade is a small light, less than a candle", lights.size() == 1 and lights[0].def.light_energy < load("res://data/items/candle.tres").light_energy and party.light_level() > 0.0)
	m.enchants = [{"spell": kinds.frost, "hits": 4, "left": 20.0}]
	check("spellsword: a frosted one is not", party.held_lights().is_empty())
	var zones_were: Array = DungeonMap.CURSE_ZONES
	dungeon.curse.pocket_left = 0.0  # (An earlier Bless.)
	DungeonMap.CURSE_ZONES = [{"id": "blade_zone", "tiles": [SPOT]}]
	m.enchants = [{"spell": kinds.fire, "hits": 4, "left": 20.0}, {"spell": kinds.frost, "hits": 4, "left": 20.0}]
	party._tick_enchants(0.01)
	check("spellsword: a curse zone puts the fire out and leaves the frost: %s" % hud.last_message, dungeon.flame_blocked(SPOT) and not party.has_enchant(m, "fire") and party.has_enchant(m, "frost"))
	check("spellsword: ...and it cannot be lit there, at no cost", not put.call("fire") and m.mana == 30.0)
	DungeonMap.CURSE_ZONES = zones_were

	# Saved; ended by death and by a rest.
	m.enchants = [{"spell": kinds.shock, "hits": 3, "left": 11.5}]
	var stored = JSON.parse_string(JSON.stringify(party.save_state()))
	m.enchants.clear()
	party.load_state(stored)
	check("spellsword: saved and loaded", m.enchants.size() == 1 and m.enchants[0].spell == kinds.shock and m.enchants[0].hits == 3 and is_equal_approx(m.enchants[0].left, 11.5))
	var bad = stored.duplicate(true)
	for h in bad.heroes:
		h.enchants = [{"spell": 4}]
	check("spellsword: a damaged one is refused", party.validate_state(bad) != "" and party.validate_state(stored) == "")
	party._on_camp_perks()
	check("spellsword: a rest ends it", m.enchants.is_empty())
	put.call("fire")
	party.hurt(m, 9999, "test")
	check("spellsword: so does his death", m.enchants.is_empty())
	party.heal(m, 9999, "test", true)

	# The nine perks.
	var missile: Resource = load("res://data/spells/magic_missile.tres")
	check("spellsword perks: no Magic Missile before Spellstrike", not missile in party.spells_in(m.slot, party.ABILITY_HAND))
	_only_perks(m, [])
	m.mana = 20.0
	m.cooldown_left = 0.0
	foe.hp = 1000000
	check("spellsword perks: Spellstrike casts it with no book", missile in party.spells_in(m.slot, party.ABILITY_HAND) and party.cast(m.slot, party.ABILITY_HAND, missile) and foe.hp < 1000000)
	_only_perks(m, ["long_edge"])
	put.call("fire")
	check("spellsword perks: Long edge, 8 blows or 40 s", m.enchants[0].hits == 8 and is_equal_approx(m.enchants[0].left, 40.0))
	_only_perks(m, ["crib_notes"])
	m.enchants.clear()
	put.call("fire")
	check("spellsword perks: Crib notes, 2 mana and no wait", m.enchants.size() == 1 and m.mana == 28.0 and m.cooldown_left == 0.0)
	_only_perks(m, ["black_ice"])
	foe.remove_status("slowed", false)
	var dagger: Resource = m.hands[0].def
	var warm: int = party._attack_mods(m, foe, dagger, false, false).crit
	foe.add_status(load("res://data/statuses/slowed.tres"), 9.0, -1, true)
	check("spellsword perks: Black ice, +15 crit on a slowed monster", party._attack_mods(m, foe, dagger, false, false).crit == mini(warm + 15, CombatRules.CRIT_CAP))
	foe.remove_status("slowed", false)
	_only_perks(m, ["old_drill"])
	m.enchants.clear()
	var plain: int = party.stats(m).defence
	put.call("frost")
	check("spellsword perks: Old drill, +2 defence while it lasts", party.stats(m).defence == plain + 2 and party.stats(m, -1, false).defence == plain)
	_only_perks(m, ["twin_edge"])
	m.enchants.clear()
	put.call("fire")
	put.call("frost")
	check("spellsword perks: Twin edge, two at once", m.enchants.size() == 2)
	put.call("shock")
	check("spellsword perks: ...and a third takes the oldest one's place", m.enchants.size() == 2 and not party.has_enchant(m, "fire"))
	_only_perks(m, ["full_marks"])
	var marks: Dictionary = fight.call(foe, ["frost"], 40)
	check("spellsword perks: Full marks, 1 mana for each landed blow", marks.landed > 0 and marks.mana == marks.landed)
	_only_perks(m, ["wildfire"])
	m.enchants = [{"spell": kinds.fire, "hits": 40, "left": 20.0}]
	foe.remove_status("burning", false)
	for i in 40:
		m.cooldown_left = 0.0
		m.hands[0] = ItemStack.of(load("res://data/items/dagger.tres"), 1)
		foe.hp = 1000000
		party.act(m.slot, 0)
		if foe.hp < 1000000:
			break
	check("spellsword perks: Wildfire leaves it burning 4 s (%.1f)" % foe.status_left("burning"), is_equal_approx(foe.status_left("burning"), 4.0))
	_only_perks(m, ["live_wire"])
	var beside: Node = _monster("skeleton", AHEAD_1 + Vector2i(1, 0))
	beside.set_process(false)
	beside.max_hp_override = 1000
	beside.hp = 1000
	m.enchants = [{"spell": kinds.shock, "hits": 40, "left": 20.0}]
	for i in 40:
		m.cooldown_left = 0.0
		m.hands[0] = ItemStack.of(load("res://data/items/dagger.tres"), 1)
		foe.hp = 1000000
		party.act(m.slot, 0)
		if foe.hp < 1000000:
			break
	var first: int = 1000000 - foe.hp
	await process_frame
	check("spellsword perks: Live wire, half of a %d blow to the one beside (%d)" % [first, 1000 - beside.hp], 1000 - beside.hp == ceili(first * 0.5))

	# On the party panel.
	m.enchants = [{"spell": kinds.fire, "hits": 3, "left": 12.0}]
	await process_frame
	await process_frame
	var panel: Node = get_first_node_in_group("party_hud")
	var button = panel.panels[m.slot].hands[0]
	var row: Dictionary = button.get_meta("enchants")[0]
	check("spellsword: the hand shows its glow and 3 pips, and says so: %s" % button.tooltip_text, row.glow.visible and row.glow.texture != null and row.pips.get_children().filter(func(p): return p.visible).size() == 3
			and "3 more blows" in button.tooltip_text)
	m.enchants.clear()
	await process_frame
	await process_frame
	check("spellsword: ...and nothing when it is gone", not row.glow.visible and not row.pips.visible)
	party.set_process(true)
	dungeon.clear_monsters()
	party.load_state(before)
	LevellingScript.monster_level = monster_level
	CombatRules.rng().state = dice_state


func _check_necromancer() -> void:
	var dice_state: int = CombatRules.rng().state
	_rest_everyone()
	dungeon.clear_monsters()
	dungeon.oil.load_state({"slicks": [], "burning": []})  # (An earlier check's fire may still burn on this tile.)
	dungeon.corpses.clear()
	player.restore(SPOT, EAST)
	party.fight._end()
	var before: Dictionary = party.save_state()
	var LevellingScript: GDScript = load("res://scripts/levelling.gd")
	var monster_level: int = LevellingScript.monster_level
	var by_class := func(id): return party.members.filter(func(m): return m.class_id() == id)[0]
	var n = by_class.call("mage")
	var cleric = by_class.call("cleric")
	var fighter = by_class.call("fighter")
	var hands_was: Array = n.hands.duplicate()
	n.def = load("res://data/party/necromancer.tres")
	n.start = LevellingScript.class_scores(n.def)
	n.hands = [null, null]
	party._set_level(n, 1)
	n.hp = party.stats(n).max_hp
	_check_ladder_shape(n)
	party.set_process(false)  # (The clock is moved by hand.)
	var raise: Resource = load("res://data/spells/raise_dead.tres")
	var drain: Resource = load("res://data/spells/life_drain.tres")
	var bone: Resource = load("res://data/spells/bone_armour.tres")
	var skeleton: Resource = load("res://data/monsters/skeleton.tres")
	var goblin: Resource = load("res://data/monsters/goblin.tres")
	var hud: Node = get_first_node_in_group("party_hud")
	var log_line := func() -> String: return get_first_node_in_group("hud").last_message
	var ready := func():
		n.mana = 30.0
		n.cooldown_left = 0.0
	var cast := func(spell: Resource, target := -1) -> bool:
		ready.call()
		return party.cast(n.slot, party.ABILITY_HAND, spell, target)
	check("necromancer: three abilities, no spellbook", party.spells_in(n.slot, party.ABILITY_HAND) == [raise, drain, bone] and not party.can_equip(n, load("res://data/items/spellbook.tres")))

	# Raise Dead.
	check("necromancer: no corpse, no cast, nothing spent: %s" % log_line.call(), not cast.call(raise) and n.mana == 30.0 and n.cooldown_left == 0.0)
	dungeon.corpses.leave(skeleton, AHEAD_1)
	check("necromancer: Raise Dead, the corpse gets up for 6 mana", cast.call(raise) and n.mana == 24.0 and n.cooldown_left > 0.0 and party.minions.size() == 1 and dungeon.corpses.corpse_at(AHEAD_1) == null)
	var minion = party.minions[0]
	check("necromancer: ...with half its HP, for 90 s", minion.hp == ceili(LevellingScript.monster_max_hp(skeleton) * 0.5) and is_equal_approx(minion.minion_left, 90.0) and minion.was == skeleton)
	dungeon.corpses.leave(goblin, AHEAD_1)
	cast.call(raise)
	dungeon.corpses.leave(goblin, AHEAD_1)
	check("necromancer: never a third, and the corpse stays: %s" % log_line.call(), not cast.call(raise) and party.minions.size() == 2 and n.mana == 30.0 and dungeon.corpses.corpse_at(AHEAD_1) == goblin)
	party.dismiss_minions(true)
	n.mana = 3.0
	n.cooldown_left = 0.0
	check("necromancer: too little mana leaves the corpse alone", not party.cast(n.slot, party.ABILITY_HAND, raise) and dungeon.corpses.corpse_at(AHEAD_1) == goblin)

	# A minion in a hero's place (dragged there): when the last one falls, the hero steps back up out of the third row.
	minion = party.raise_minion(goblin)
	var moved = party.member(1)
	party.swap_positions(1, minion.slot)
	check("minions: one takes a hero's place in the front row", party.member(1) == minion and moved.slot == 4)
	party.hurt(minion, 9999, "test")
	await process_frame
	await process_frame
	check("minions: ...and when it falls the hero has their place back", party.member(1) == moved and moved.slot == 1 and party.members.map(func(m): return m.slot) == [0, 1, 2, 3])

	# Bone Armour.
	var plain: int = party.stats(fighter).defence
	check("necromancer: Bone Armour, 3 mana and the corpse, +3 defence", cast.call(bone, fighter.slot) and n.mana == 27.0 and dungeon.corpses.corpse_at(AHEAD_1) == null and party.stats(fighter).defence == plain + 3)
	check("necromancer: ...for 40 s", is_equal_approx(fighter.buffs[0].left, 40.0))
	party._add_buff(fighter, load("res://data/spells/shield.tres"))
	check("necromancer: ...it does not add to Shield", fighter.buffs.size() == 2 and party.stats(fighter).defence == plain + 3)
	fighter.buffs.clear()
	hud.menu_owner = {"caster": n.slot, "hand": party.ABILITY_HAND}
	hud._on_spell_chosen(bone)
	check("necromancer: with no corpse it never asks whom: %s" % log_line.call(), hud.pending.is_empty() and not hud.catcher.visible and "corpse" in log_line.call())

	# Life Drain.
	var foe: Node = _monster("troll", SPOT + Vector2i(4, 0))
	foe.max_hp_override = 1000
	foe.hp = 1000
	var fair := true
	var seen := {}
	for i in 60:
		n.hp = 1
		foe.hp = 1000
		cast.call(drain)
		var took: int = 1000 - foe.hp
		seen[took] = true
		fair = fair and n.hp - 1 == ceili(took * 0.5)
	check("necromancer: Life Drain, 3 to 7 from 4 tiles, half of it back", fair and seen.keys().min() == 3 and seen.keys().max() == 7 and n.mana == 26.0)
	check("necromancer: ...he says so in the log: %s" % log_line.call(), "gains" in log_line.call())
	dungeon.clear_monsters()
	foe = _monster("skeleton", AHEAD_1)
	foe.max_hp_override = 1000
	foe.hp = 1000
	n.hp = 1
	cast.call(drain)
	check("necromancer: ...nothing back from the undead: %s" % log_line.call(), foe.hp < 1000 and n.hp == 1 and log_line.call().ends_with("Nothing in it."))
	dungeon.clear_monsters()
	check("necromancer: ...nothing ahead, nothing spent", not cast.call(drain) and n.mana == 30.0)

	# The Light will not have him.
	var heal: Resource = load("res://data/spells/heal.tres")
	var bless: Resource = load("res://data/spells/bless.tres")
	var holy_hand: int = 0 if cleric.hands[0] != null and cleric.hands[0].def.type == ItemDef.Type.FOCUS else 1
	cleric.cooldown_left = 0.0
	cleric.mana = 12.0
	n.hp = 1
	check("necromancer: Heal is refused and costs nothing: %s" % log_line.call(), not party.cast(cleric.slot, holy_hand, heal, n.slot) and n.hp == 1 and cleric.mana == 12.0 and cleric.cooldown_left == 0.0)
	fighter.hp = 1
	_only_perks(cleric, ["shared_grace"])
	check("necromancer: Shared grace passes him by", party.cast(cleric.slot, holy_hand, heal, fighter.slot) and fighter.hp > 1 and n.hp == 1)
	party._set_level(cleric, 1)
	cleric.cooldown_left = 0.0
	cleric.mana = 12.0
	party.cast(cleric.slot, holy_hand, bless)
	check("necromancer: ...and so does Bless", n.buffs.is_empty() and fighter.buffs.size() == 1)
	fighter.buffs.clear()
	cleric.buffs.clear()
	party.use_item(n.slot, load("res://data/items/healing_potion.tres"))
	check("necromancer: a potion heals him", n.hp > 1)
	n.hp = 0
	party.revive(n.slot, load("res://data/items/scroll_resurrection.tres"))
	check("necromancer: a Scroll of Resurrection raises him", n.hp > 0)

	# The nine perks.
	_only_perks(n, ["dear_departed", "long_goodbye", "keepsakes"])
	dungeon.corpses.leave(goblin, AHEAD_1)
	check("necromancer perks: Keepsakes, corpses lie for 90 s", is_equal_approx(dungeon.corpses.piles[AHEAD_1][0].left, 90.0))
	cast.call(raise)
	minion = party.minions[0]
	check("necromancer perks: ...and raising costs 4", n.mana == 26.0)
	check("necromancer perks: Dear departed, all its HP; Long goodbye, 180 s", minion.hp == LevellingScript.monster_max_hp(goblin) and is_equal_approx(minion.minion_left, 180.0))
	party.dismiss_minions(true)
	_only_perks(n, ["second_helping", "marrow"])
	dungeon.corpses.leave(goblin, AHEAD_1)
	cast.call(bone, fighter.slot)
	check("necromancer perks: Marrow, 80 s", is_equal_approx(fighter.buffs[0].left, 80.0))
	fighter.buffs.clear()
	foe = _monster("troll", AHEAD_1)
	foe.max_hp_override = 1000
	foe.hp = 1000
	n.hp = 1
	cast.call(drain)
	check("necromancer perks: Second helping, all of it back", n.hp - 1 == 1000 - foe.hp)
	_only_perks(n, ["shared_cup"])
	var other: Node = _monster("goblin", SPOT + Vector2i(2, 0))
	other.max_hp_override = 1000
	other.hp = 1000
	foe.hp = 1000
	n.hp = 1
	cast.call(drain)
	var took: int = 1000 - foe.hp
	check("necromancer perks: Shared cup, half as much from a second (%d and %d)" % [took, 1000 - other.hp], 1000 - other.hp == ceili(took * 0.5) and n.hp - 1 == ceili(took * 0.5) + ceili(ceili(took * 0.5) * 0.5))
	dungeon.clear_monsters()

	_only_perks(n, ["good_posture", "parting_gift", "one_of_the_family"])
	foe = _monster("troll", AHEAD_1)
	foe.max_hp_override = 100000
	foe.hp = 100000
	minion = party.raise_minion(goblin)
	var most := 0
	for i in 200:
		var hp_was: int = foe.hp
		party._minion_strikes(minion, foe)
		if get_first_node_in_group("hud").last_tone != "crit":
			most = maxi(most, hp_was - foe.hp)
	var top: int = LevellingScript.monster_stats(goblin).damage_max
	check("necromancer perks: Good posture, a quarter more (%d, was %d)" % [most, top], most == ceili(top * 1.25))
	party.hurt(minion, 9999, "test")
	await process_frame
	check("necromancer perks: One of the family, up again at half: %s" % log_line.call(), minion in party.minions and minion.hp == ceili(party.stats(minion).max_hp * 0.5))
	check("necromancer: ...and that is saved", party.save_state().minions[0].again)
	foe.hp = 100000
	var behind: Node = _monster("goblin", SPOT + Vector2i(2, 0))
	var behind_hp: int = behind.hp
	party.hurt(minion, 9999, "test")
	await process_frame
	check("necromancer perks: ...only once; Parting gift, 14 at level 17 to the one beside", party.minions.is_empty() and 100000 - foe.hp == 14 and behind.hp == behind_hp)

	dungeon.clear_monsters()
	dungeon.corpses.clear()
	party.set_process(true)
	n.hands = hands_was
	party.load_state(before)
	LevellingScript.monster_level = monster_level
	for m in party.members:
		party.hp_changed.emit(m.slot)
	party.fight._end()
	_rest_everyone()
	check("necromancer: (the Mage is back)", n.class_id() == "mage" and n.level == 1)
	CombatRules.rng().state = dice_state


## One landed, plain blow of his on a troll, always the same dice: the damage. (His perks but the one named are left out.)
func _barbarian_blow(b, raging: float, perk: String) -> int:
	var kept: Dictionary = b.perk_choices.duplicate()
	b.perk_choices[5] = "unstoppable"
	if perk != "":
		b.perk_choices[17] = perk
	var out := 0
	for dice in range(1, 60):
		var troll: Node = _monster("troll", AHEAD_1, 500)
		var hp: int = troll.hp
		b.raging_left = raging
		b.cooldown_left = 0.0
		CombatRules.seed_rng(dice)
		party._melee(b, 0)
		out = hp - troll.hp
		dungeon.clear_monsters()
		if out > 0:
			break
	b.perk_choices = kept
	b.raging_left = 0.0
	return out


## The damage of 300 of this monster's blows on him with the same dice, his HP put back each time (the others lie down meanwhile).
func _blows_taken(b, monster: Node) -> int:
	var total := 0
	var others: Array = party.members.filter(func(m): return m != b)
	for m in others:
		m.hp = 0
	CombatRules.seed_rng(5)
	for i in 300:
		b.hp = 1000
		party.take_hit_from(monster)
		total += 1000 - b.hp
	for m in others:
		m.hp = party.stats(m).max_hp
	b.hp = party.stats(b).max_hp
	b.rage = 0.0
	return total


## A class's ladder: one perk at 3, a pick of two at 5, 9, 13 and 17, all built, each with a short rule and a short line.
func _check_ladder_shape(m) -> void:
	var perks: Array = m.def.perks
	var shape := [3, 5, 9, 13, 17].all(func(l): return perks.filter(func(p): return p.level == l).size() == (1 if l == 3 else 2))
	var words := perks.all(func(p): return not p.placeholder and p.text.length() <= 54 and p.quote.length() > 0 and p.quote.length() <= 40)
	check("perk ladder: the %s has one perk at 3 and a pick of two at 5, 9, 13 and 17, all built, every line short" % m.class_id(), shape and perks.size() == 9 and words)


## Only these perks for this hero (and the level 3 one), at level 17.
func _only_perks(m, ids: Array) -> void:
	party._set_level(m, 17)
	m.perk_choices.clear()
	for p in m.def.perks:
		if p.id in ids and p.level > 3:
			m.perk_choices[p.level] = p.id
	m.hp = party.stats(m).max_hp


## The hand that holds this hero's spells (-1: none).
func _focus_hand(m) -> int:
	for h in 2:
		if not party.spells_in(m.slot, h).is_empty():
			return h
	return -1


## Cast as this hero, ready and paid for: mana full, no wait, no recast.
func _cast_now(m, spell_file: String, target_slot := -1) -> bool:
	m.mana = float(party.stats(m).max_mana)
	m.cooldown_left = 0.0
	m.spell_wait.clear()
	return party.cast(m.slot, _focus_hand(m), load("res://data/spells/%s.tres" % spell_file), target_slot)


func _check_mage_perks(by: Dictionary) -> void:
	var g = by.mage
	_check_ladder_shape(g)
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	CombatRules.seed_rng(31)
	check("mage perks: (the mage holds the spellbook)", _focus_hand(g) >= 0)
	var no_crit: int = g.base.spell_crit
	g.base.spell_crit = -100  # (No spell crits in this block: the numbers below are plain rolls.)

	var missile: Resource = load("res://data/spells/magic_missile.tres")
	_only_perks(g, ["thrift"])
	check("mage perks: Thrift, Magic Missile costs 1 less, Fireball the same", party.spell_cost(g, missile) == missile.mana_cost - 1
			and party.spell_cost(g, load("res://data/spells/fireball.tres")) == 6)

	_only_perks(g, ["wide_blast"])
	var main: Node = _monster("knight", AHEAD_2)
	var beside: Node = _monster("knight", Vector2i(9, 13))
	var main_hp: int = main.hp
	var beside_hp: int = beside.hp
	_cast_now(g, "fireball")
	var dealt: int = main_hp - main.hp
	check("mage perks: Wide blast, the splash is three quarters of the roll (%d, then %d)" % [dealt, beside_hp - beside.hp],
			dealt > 0 and beside_hp - beside.hp == maxi(1, ceili(dealt * 0.75)))
	dungeon.clear_monsters()

	_only_perks(g, ["forked"])
	for x in [7, 8, 9, 10]:
		_monster("knight", Vector2i(x, 13))
	_cast_now(g, "chain_lightning")
	check("mage perks: Forked, Chain Lightning leaps to three more, not two", "leaps to 3 more" in str(get_first_node_in_group("hud").last_message)
			or get_first_node_in_group("hud").lines.slice(-4).any(func(l): return "leaps to 3 more" in str(l)))
	dungeon.clear_monsters()

	_only_perks(g, ["long_hold", "quick_study"])
	var held: Node = _monster("skeleton", AHEAD_1)
	var hold: Resource = load("res://data/spells/hold_monster.tres")
	for i in 6:
		if held.has_status("held"):
			break
		_cast_now(g, "hold_monster")
	check("mage perks: Long hold, held half as long again (%.1f s)" % held.status_left("held"), held.status_left("held") > hold.status_seconds * 1.4)
	check("mage perks: Quick study, the recast is half as long", is_equal_approx(g.spell_wait.get(hold, 0.0), hold.recast_seconds * 0.5))
	dungeon.clear_monsters()

	_only_perks(g, ["sharp_mind"])
	check("mage perks: Sharp mind, +8 spell crit", party.stats(g).spell_crit == g.base.spell_crit + 8)

	_only_perks(g, ["arcane_surge"])
	_monster("skeleton", AHEAD_1, 1)
	_cast_now(g, "magic_missile")
	check("mage perks: Arcane surge, a kill with a spell makes the next one free", g.free_spell and party.spell_cost(g, missile) == 0)
	var target: Node = _monster("knight", AHEAD_1)
	g.cooldown_left = 0.0
	var mana_before: float = g.mana
	party.cast(g.slot, _focus_hand(g), missile)
	check("mage perks: Arcane surge, the free spell costs nothing, then the price is back", is_equal_approx(g.mana, mana_before) and not g.free_spell
			and party.spell_cost(g, missile) == missile.mana_cost)
	dungeon.clear_monsters()

	_only_perks(g, ["mana_shield"])
	_rest_everyone()
	var side := Vector2i(5, 13) if party._reachable_from(Vector2i(5, 13)).has(g) else AHEAD_1
	var hitter: Node = _monster("knight", side)
	var shielded := false
	for i in 60:
		for m in party.members:
			m.hp = party.stats(m).max_hp
		g.mana = float(party.stats(g).max_mana)
		party.take_hit_from(hitter)
		if g.mana < party.stats(g).max_mana and g.hp < party.stats(g).max_hp:
			shielded = (party.stats(g).max_mana - int(g.mana)) == (party.stats(g).max_hp - g.hp + (party.stats(g).max_mana - int(g.mana))) / 2
			break
	check("mage perks: Mana shield, half of a blow comes off his mana", shielded)
	g.base.spell_crit = no_crit
	dungeon.clear_monsters()
	_rest_everyone()


func _check_thief_perks(by: Dictionary) -> void:
	var t = by.thief
	var f = by.fighter
	_check_ladder_shape(t)
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	CombatRules.seed_rng(23)

	var bones: Node = _monster("skeleton", AHEAD_1)
	_only_perks(t, [])
	var plain: Dictionary = party._attack_mods(t, bones, null, false, false)
	_only_perks(t, ["backstab"])
	check("thief perks: Backstab, a sure crit on a monster that has not struck yet", party._attack_mods(t, bones, null, false, false).crit == 100)
	bones.blows_struck = 1
	check("thief perks: Backstab, gone once it has struck", party._attack_mods(t, bones, null, false, false).crit == plain.crit)
	_only_perks(t, ["dead_eye"])
	check("thief perks: Dead eye, +10 to hit with throws and shots, not swings", party._attack_mods(t, bones, null, false, true).hit == plain.hit + 10
			and party._attack_mods(t, bones, null, false, false).hit == plain.hit)
	_only_perks(t, ["assassin"])
	check("thief perks: Assassin, +25 crit against a held monster, capped at 60", party.stats(t).helpless_crit == t.base.helpless_crit + 25
			and party._attack_mods(t, bones, null, true, false).crit <= CombatRules.HELPLESS_CRIT_CAP)
	_only_perks(t, ["shadow"])
	check("thief perks: Shadow, no dark penalty for them, as ever for the others", party.dark_penalty(t) == 0
			and party.dark_penalty(f) == (0 if party.tile_is_lit() else int(LightConfig.get_config().dark_hit_penalty)))

	_only_perks(t, ["quick_hands"])
	var dart_hand := -1
	for h in 2:
		if t.hands[h] != null and t.hands[h].def.can_throw():
			dart_hand = h
	t.cooldown_left = 0.0
	party.act(t.slot, dart_hand, true)
	check("thief perks: Quick hands, a third less wait after a throw", dart_hand >= 0
			and is_equal_approx(t.cooldown_left, CombatRules.hero_cooldown(party.stats(t).speed) * (1.0 - 0.33)))
	dungeon.clear_monsters()

	_only_perks(t, ["trapper"])
	var traps: Node = dungeon.traps
	var trap_def: Resource = load("res://data/items/bear_trap.tres")
	traps.arm(AHEAD_2, trap_def, t.hero_index)
	var caught: Node = _monster("skeleton", AHEAD_2)
	var whole: int = caught.hp
	traps.monster_entered(caught)
	check("thief perks: Trapper, their trap bites for 2 more and holds 1.5 s longer (%d lost, held %.1f s)" % [whole - caught.hp, caught.status_left("held")],
			whole - caught.hp >= trap_def.trap_damage_min + 2 and caught.status_left("held") > trap_def.trap_seconds + 1.0)
	dungeon.clear_monsters()
	for item in dungeon.items.keys():
		if item == AHEAD_2:
			dungeon.items.erase(item)

	_only_perks(t, ["second_pocket"])
	var looted: Node = _monster("skeleton", AHEAD_1)
	looted.def = looted.def.duplicate()
	looted.def.drop_chance = 1.0
	var count_at := func(cell: Vector2i) -> int:
		return dungeon.items[cell].pile.filter(func(st): return st.def == looted.def.drop_item).reduce(func(n, st): return n + st.count, 0) if dungeon.items.has(cell) else 0
	var pile_before: int = count_at.call(AHEAD_1)
	looted._drop_loot(t.hero_index)
	var theirs: int = count_at.call(AHEAD_1) - pile_before
	looted._drop_loot(f.hero_index)
	var his: int = count_at.call(AHEAD_1) - pile_before - theirs
	check("thief perks: Second pocket, a monster they kill drops twice, the fighter's once (%d, %d)" % [theirs, his], theirs == 2 and his == 1)
	dungeon.clear_monsters()

	_only_perks(t, ["nimble"])
	_rest_everyone()
	var side := Vector2i(5, 13) if party._reachable_from(Vector2i(5, 13)).has(t) else AHEAD_1  # Whichever side reaches the thief.
	var behind: Node = _monster("skeleton", side)
	var slips := 0
	for i in 400:
		for m in party.members:
			m.hp = party.stats(m).max_hp
		party.take_hit_from(behind)
		if "slips the" in str(get_first_node_in_group("hud").last_message):
			slips += 1
	check("thief perks: Nimble, some blows at them miss outright (%d slips in 400 blows)" % slips, slips > 5 and slips < 60)
	dungeon.clear_monsters()
	_rest_everyone()


func _check_cleric_perks(by: Dictionary) -> void:
	var c = by.cleric
	var f = by.fighter
	_check_ladder_shape(c)
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	CombatRules.seed_rng(11)
	check("cleric perks: (the cleric holds the holy symbol)", _focus_hand(c) >= 0)

	_only_perks(c, ["turn_undead"])
	var bones: Node = _monster("skeleton", AHEAD_2)
	var slime: Node = _monster("slime", Vector2i(6, 12) if not DungeonMap.is_wall(Vector2i(6, 12)) else Vector2i(9, 13))
	for i in 6:
		if bones.has_status("held"):
			break
		_cast_now(c, "bless")
	check("cleric perks: Turn Undead, a holy spell holds the skeleton two tiles off, not the slime", bones.has_status("held") and not slime.has_status("held"))
	var smite_plain: int = party.perk_damage(c.hero_index, bones, 10)
	_only_perks(c, ["smite"])
	check("cleric perks: Smite, +50% on the undead only", smite_plain == 10 and party.perk_damage(c.hero_index, bones, 10) == 15
			and party.perk_damage(c.hero_index, slime, 10) == 10)
	dungeon.clear_monsters()

	_only_perks(c, ["shared_grace"])
	_rest_everyone()
	for m in party.members:
		m.hp = 1
	_cast_now(c, "heal", f.slot)
	var others_up: int = party.members.filter(func(m): return m != f and m.hp > 1).size()
	check("cleric perks: Shared grace, a Heal on one mends the other three a little (%d of 3, %d HP to the target)" % [others_up, f.hp], others_up == 3 and f.hp > 1
			and party.members.filter(func(m): return m != f).all(func(m): return m.hp - 1 <= ceili((f.hp - 1) * 0.25) + 1))
	_rest_everyone()

	var bless: Resource = load("res://data/spells/bless.tres")
	_only_perks(c, ["long_blessing"])
	_cast_now(c, "bless")
	var left: float = f.buffs.filter(func(b): return b.spell == bless)[0].left if f.buffs.any(func(b): return b.spell == bless) else 0.0
	check("cleric perks: Long blessing, Bless lasts half as long again (%.1f s)" % left, is_equal_approx(left, bless.duration * 1.5))
	_rest_everyone()
	_only_perks(c, ["quick_prayer"])
	_cast_now(c, "bless")
	check("cleric perks: Quick prayer, a quarter less wait after a spell", is_equal_approx(c.cooldown_left, CombatRules.hero_cooldown(party.stats(c).speed) * 0.75))
	_rest_everyone()

	_only_perks(c, ["lantern_bearer"])
	_cast_now(c, "holy_light")
	var holy: Resource = load("res://data/spells/holy_light.tres")
	check("cleric perks: Lantern bearer, Holy Light shines twice as long (%.0f s)" % party.holy_light_left, is_equal_approx(party.holy_light_left, holy.light_seconds * 2.0))
	party.end_holy_light(true)

	_only_perks(c, ["last_rites"])
	var t = by.thief
	party.hurt(t, 999, "test")
	party.revive(t.slot, load("res://data/items/scroll_resurrection.tres"))
	check("cleric perks: Last rites, the scroll raises at full HP", t.hp == party.stats(t).max_hp)
	party.hurt(c, 999, "test")
	party.revive(c.slot, load("res://data/items/scroll_resurrection.tres"))
	check("cleric perks: Last rites works only while he lives: raised himself, he comes back shaken as ever", c.shaken_left > 0.0)
	_rest_everyone()

	_only_perks(c, ["miracle"])
	party.hurt(t, 999, "test")
	check("cleric perks: Miracle, the fallen lie still a moment", t.hp == 0)
	await create_timer(party.MIRACLE_SECONDS + 0.3).timeout
	check("cleric perks: Miracle, then rise with a quarter of their HP (%d)" % t.hp, t.hp == ceili(party.stats(t).max_hp * 0.25))
	party.hurt(t, 999, "test")
	await create_timer(party.MIRACLE_SECONDS + 0.3).timeout
	check("cleric perks: Miracle, once between camps", t.hp == 0)
	party._on_camp_perks()
	party.heal(t, 999, "test", true)
	_rest_everyone()


func _check_fighter_perks(by: Dictionary) -> void:
	var f = by.fighter
	var c = by.cleric
	_check_ladder_shape(f)
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)
	await create_timer(0.2).timeout
	CombatRules.seed_rng(7)

	_only_perks(f, ["stand_fast"])
	var full: int = party.stats(f).defence
	f.hp = party.stats(f).max_hp / 2 - 1
	check("fighter perks: Stand fast, +2 defence below half HP only", party.stats(f).defence == full + 2)
	var horror: Node = _monster("horror", Vector2i(9, 13))
	var cell_before: Vector2i = player.cell
	party.grab_party(horror, AHEAD_1)
	check("fighter perks: Stand fast, the tentacles hold the party where it stands", party.is_grabbed() and player.cell == cell_before and DungeonMap.player_cell == cell_before)
	party.release_grab("time")
	dungeon.clear_monsters()
	f.hp = party.stats(f).max_hp

	_only_perks(f, ["cleave"])
	var first: Node = _monster("skeleton", AHEAD_1, 1)
	var second: Node = _monster("skeleton", AHEAD_2)
	var full_hp: int = second.hp
	for i in 30:
		if first.hp <= 0:
			break
		f.cooldown_left = 0.0
		party._melee(f, 0)
	await process_frame
	check("fighter perks: Cleave, the kill's leftover damage goes into the monster beside it (%d of %d)" % [second.hp, full_hp], first.hp <= 0 and second.hp < full_hp)
	dungeon.clear_monsters()

	_only_perks(f, ["draw_their_eye"])
	var his := 0
	for i in 400:
		if party._pick_target([f, c]) == f:
			his += 1
	check("fighter perks: Draw their eye, about 3 blows in 4 come to him (%d of 400)" % his, his > 260 and his < 340)

	_only_perks(f, ["brutal"])
	var target: Node = _monster("skeleton", AHEAD_1)
	check("fighter perks: Brutal, his crits do x2.5", is_equal_approx(party._attack_mods(f, target, null, false, false).mult, 2.5)
			and is_equal_approx(party._attack_mods(c, target, null, false, false).mult, 2.0))
	_only_perks(f, ["executioner"])
	var whole: int = party.perk_damage(f.hero_index, target, 10)
	target.hp = 1
	check("fighter perks: Executioner, +50% on a monster under a quarter HP only", whole == 10 and party.perk_damage(f.hero_index, target, 10) == 15
			and party.perk_damage(c.hero_index, target, 10) == 10)
	dungeon.clear_monsters()

	_only_perks(f, ["second_wind"])
	party.fight.in_fight = true
	var top: int = party.stats(f).max_hp
	party.hurt(f, top - 2, "test")
	var after_wind: int = f.hp
	party.hurt(f, maxi(1, f.hp - 2), "test")
	check("fighter perks: Second wind, under a quarter HP a quarter comes back, once a fight (%d, then %d)" % [after_wind, f.hp], after_wind == 2 + ceili(top * 0.25) and f.hp == 2)
	party._on_fight_over_perks()
	check("fighter perks: Second wind, ready again when the fight is over", not f.second_wind_used)
	party.fight.in_fight = false
	f.hp = top

	_only_perks(f, ["iron_gut"])
	f.hp = 1
	var bread: Resource = load("res://data/items/mouldy_bread.tres")
	var sick := false
	for i in 20:
		f.food_left = 0.0
		f.sick_left = 0.0
		f.hp = 1
		party.eat(f.slot, bread)
		sick = sick or f.sick_left > 0.0
	check("fighter perks: Iron gut, food heals in half the time and mouldy bread never sickens him", not sick and is_equal_approx(f.food_left, bread.food_seconds / 2.0))
	f.food_left = 0.0
	f.hp = top

	_only_perks(f, ["unbroken"])
	party.hurt(f, 999, "test")
	var held_on: bool = f.hp == 1
	party.hurt(f, 999, "test")
	check("fighter perks: Unbroken, the first killing blow leaves 1 HP, the next one kills", held_on and f.hp == 0)
	party._on_camp_perks()
	check("fighter perks: Unbroken, a camp makes it ready again", not DungeonMap.has_flag("perk.unbroken.%d" % f.hero_index))
	party.heal(f, 999, "test", true)
	_rest_everyone()


func _check_perks() -> void:
	var Levelling := load("res://scripts/levelling.gd")
	var by := {}
	for m in party.members:
		party._set_level(m, 1)
		m.hp = mini(maxi(1, m.hp), m.base.max_hp)
		m.cooldown_left = 0.0
		by[m.class_id()] = m
	var names := {"fighter": "Follow-through", "cleric": "Firm hand", "thief": "Light fingers", "mage": "Deep breath"}
	for id in names:
		check("perks: the %s's level 3 perk is %s" % [id, names[id]], Levelling.perk_at(by[id].def, 3).get("name", "") == names[id])
	check("perks: none before level 3", party.members.all(func(m): return party.perks_of(m).is_empty()) and party.perk_value(by.fighter, "follow_through") == 0.0)
	for m in party.members:
		party._set_level(m, 3)
		m.hp = m.base.max_hp
	check("perks: one each at level 3", party.members.all(func(m): return party.perks_of(m).size() == 1))
	check("perks: the numbers (20% follow-through, heal +50%, drops +50%, mana +25%)", party.perk_value(by.fighter, "follow_through") == 0.2
			and party.perk_value(by.cleric, "heal_more") == 0.5 and party.perk_value(by.thief, "drop_more") == 0.5
			and party.perk_value(by.mage, "mana_faster") == 0.25 and party.perk_value(by.fighter, "heal_more") == 0.0)
	check("perks: Light fingers helps the party only while the thief lives", party.party_perk_value("drop_more") == 0.5)
	by.thief.hp = 0
	check("perks: (the thief down: no extra drops)", party.party_perk_value("drop_more") == 0.0)
	by.thief.hp = by.thief.base.max_hp

	# Deep breath: the mage's mana returns a quarter faster than the cleric's.
	by.mage.mana = 0.0
	by.cleric.mana = 0.0
	by.cleric.shaken_left = 0.0
	party._process(6.0)
	check("perks: Deep breath (mage %.2f mana in 6 s, cleric %.2f)" % [by.mage.mana, by.cleric.mana], is_equal_approx(by.mage.mana, 1.25) and is_equal_approx(by.cleric.mana, 1.0))

	# Firm hand: the cleric's Heal mends half as much again (rounded up).
	var heal_spell: Resource = load("res://data/spells/heal.tres")
	var hurt_one = by.fighter
	CombatRules.seed_rng(41)
	var plain_roll: int = CombatRules.roll_damage(heal_spell.heal_min, heal_spell.heal_max) + party.stats(by.cleric).heal_bonus
	CombatRules.seed_rng(41)
	hurt_one.hp = 1
	by.cleric.mana = 20.0
	by.cleric.cooldown_left = 0.0
	var symbol_hand := -1
	for i in 2:
		if by.cleric.hands[i] != null and by.cleric.hands[i].def.magic == by.cleric.def.magic and by.cleric.hands[i].def.spells.has(heal_spell):
			symbol_hand = i
	var cast_ok: bool = symbol_hand >= 0 and party.cast(by.cleric.slot, symbol_hand, heal_spell, hurt_one.slot)
	check("perks: Firm hand (a roll of %d heals %d)" % [plain_roll, hurt_one.hp - 1], cast_ok and hurt_one.hp - 1 == mini(ceili(plain_roll * 1.5 - 0.001), hurt_one.base.max_hp - 1))
	hurt_one.hp = hurt_one.base.max_hp
	by.cleric.cooldown_left = 0.0

	# Follow-through: some landed blows halve the fighter's wait, and he says so.
	var plain_wait: float = CombatRules.hero_cooldown(party.stats(by.fighter).speed)
	var halved := 0
	var hits := 60
	var exact := true
	for i in hits:
		by.fighter.cooldown_left = plain_wait
		if party._follow_through(by.fighter):
			halved += 1
			exact = exact and is_equal_approx(by.fighter.cooldown_left, plain_wait * 0.5)
	check("perks: Follow-through halves the wait", halved > 0 and exact)
	by.fighter.cooldown_left = 0.0
	check("perks: Follow-through comes now and then (%d of %d)" % [halved, hits], halved > 3 and halved < 25)
	check("perks: and never for a hero without it", not party._follow_through(by.mage))

	# Light fingers' traps: a trap the thief set never breaks; one the fighter set still can.
	var traps: Node = get_first_node_in_group("traps")
	check("perks: Light fingers keeps the thief's traps whole", traps._setter_keeps_traps(by.thief.hero_index) and not traps._setter_keeps_traps(by.fighter.hero_index))

	# Saving (7i.5): perks come from the level, so a save's levels bring them back.
	var saved: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	for m in party.members:
		party._set_level(m, 1)
	party.load_state(saved)
	check("perks: a loaded level 3 hero has the perk again", party.members.all(func(m): return m.level == 3 and party.perks_of(m).size() == 1))

	# 7i.5: a level is news (GameEvents.hero_levelled) and the hero says something.
	var banter: Node = get_first_node_in_group("banter")
	for m in party.members:
		party._set_level(m, 1)
	party.xp = 450  # Level 4 earned: everyone has levels waiting.
	events["hero_levelled"] = []
	banter.reset_timers()
	banter.said.clear()
	banter.last_levelled = {"actor": "", "at": -1000.0}
	party.level_up(by.thief)
	check("level banter: a level is sent once, with the hero and the new level", _sent_once("hero_levelled", [by.thief.hero_index, 2]))
	check("level banter: the hero says a line (%s)" % str(banter.said), banter.said.size() == 1 and banter.said[0].begins_with(by.thief.name() + ":"))
	# The cleric goes up, then the fighter straight after: the cleric is quietly furious.
	banter.reset_timers()
	banter.said.clear()
	party.level_up(by.cleric)
	banter.reset_timers()
	party.level_up(by.fighter)
	banter._process(2.0)
	check("level banter: the fighter levels after the cleric (%s)" % str(banter.said), banter.said.size() == 3
			and banter.said[1] == by.fighter.name() + ": Feel stronger. Still hungry." and banter.said[2].ends_with("The Light is generous. Too generous."))
	# The fighter's next level, straight after his own, still counts as after the cleric.
	banter.reset_timers()
	banter.said.clear()
	party.level_up(by.fighter)
	banter._process(2.0)
	check("level banter: and again (%s)" % str(banter.said), banter.said.size() == 2 and banter.said[1].ends_with("Too generous."))
	# Long after the cleric, the fighter's level is just his own.
	banter.reset_timers()
	banter.said.clear()
	party.level_up(by.cleric)
	banter.last_levelled.at = banter.game_time - 500.0
	banter.reset_timers()
	party._set_level(by.fighter, 2)
	party.level_up(by.fighter)
	banter._process(2.0)
	check("level banter: not when the cleric's level was long ago (%s)" % str(banter.said), banter.said.size() == 2 and not banter.said[1].ends_with("Too generous."))
	banter.reset_timers()
	banter.said.clear()

	for m in party.members:
		party._set_level(m, 1)
		m.hp = mini(maxi(1, m.hp), m.base.max_hp)
	party.xp = 0


func _check_points() -> void:
	var Levelling := load("res://scripts/levelling.gd")
	var by := {}
	for m in party.members:
		party._set_level(m, 1)
		m.hp = mini(maxi(1, m.hp), m.base.max_hp)
		by[m.class_id()] = m
	party.xp = 0
	var f = by.fighter
	check("points: the classes start with their scores (fighter Str 14, mage Int 15) and no points", f.base.strength == 14 and by.mage.base.intelligence == 15 and f.points == 0)
	var plain = party.stats(f, -1, false)
	check("points: an untouched hero gets nothing from them", plain.hit_bonus == 0 and plain.melee_bonus == 0 and plain.max_hp == f.base.max_hp)
	party.add_xp(150, "test")
	party.apply_waiting_levels(false)
	check("points: a level gives 5", f.points == 5 and by.mage.points == 5)
	check("points: no more than you have", party.allocate(f, {"strength": 6}) != "" and f.points == 5)
	f.points = 200
	check("points: never past the starting score + 40 (Strength 54)", party.allocate(f, {"strength": 41}) != "" and f.base.strength == 14
			and Levelling.score_cap(f.def, "strength") == 54 and Levelling.score_cap(by.mage.def, "intelligence") == 55)
	var every := true  # Every single point moves exactly something, for every score and class.
	for m in party.members:
		for key in Levelling.SCORES:
			var useless: bool = (key == "intelligence" and m.def.magic != 1) or (key == "wisdom" and m.def.magic != 2)
			for n in range(1, Levelling.SCORE_ROOM + 1):
				var a: Dictionary = Levelling.score_gains(key, n - 1, m.def.magic)
				var b: Dictionary = Levelling.score_gains(key, n, m.def.magic)
				var grew := 0
				for g in b:
					grew += int(b[g]) - int(a.get(g, 0))
				if grew != (0 if useless else 1):
					every = false
	check("points: every point is one small step (none for a score the class can't use)", every)
	check("points: the panel's next step (Strength, 0 then 1 then 2 spent)", Levelling.next_step("strength", 0, false, 0) == "Next: +1 max damage"
			and Levelling.next_step("strength", 1, false, 0) == "Next: +1 min damage" and Levelling.next_step("strength", 2, false, 0) == "Next: +1% to hit")
	check("points: at the limit, or of no use", Levelling.next_step("dexterity", 40, true, 0) == "At its limit."
			and Levelling.next_step("wisdom", 0, false, 1) == "No use to this hero.")
	var fits := true
	for key in Levelling.SCORES:
		for n in 3:
			for kind in 4:
				fits = fits and Levelling.next_step(key, n, false, kind).length() <= 21
	check("points: every next step fits its line (21 characters)", fits)
	f.points = 10
	var hp_before: int = f.hp
	check("points: spent", party.allocate(f, {"strength": 5, "dexterity": 5}) == "" and f.points == 0 and f.base.strength == 19 and f.base.dexterity == 16)
	var now = party.stats(f, -1, false)
	check("points: 5 Strength is +2/+2 damage and +1% to hit, 5 Dexterity +3% to hit and +2% crit", now.melee_bonus == 2 and now.melee_max_bonus == 2
			and now.damage_min == plain.damage_min + 2 and now.damage_max == plain.damage_max + 2
			and now.hit_bonus == 4 and CombatRules.crit_chance(now) == CombatRules.crit_chance(plain) + 2)
	var one = party.stats(f, -1, false, {"strength": 1})
	var two = party.stats(f, -1, false, {"strength": 2})
	check("points: the 6th Strength point is +1% to hit, the 7th +1 max damage", one.hit_bonus == now.hit_bonus + 1 and one.damage_max == now.damage_max
			and two.damage_max == now.damage_max + 1 and two.damage_min == now.damage_min)
	check("points: the class file is untouched", f.def.strength == 14)
	var preview = party.stats(by.mage, -1, false, {"intelligence": 5, "constitution": 2})
	check("points: a preview changes nothing (mage 5 Intelligence and 2 Constitution: +4 mana, +1 spell damage, +2 HP)", preview.max_mana == party.stats(by.mage).max_mana + 4
			and preview.spell_damage_bonus == 1 and preview.max_hp == party.stats(by.mage).max_hp + 2 and by.mage.base.intelligence == 15)
	var cleric = by.cleric
	var hp_c: int = cleric.hp
	cleric.points = 7
	party.allocate(cleric, {"wisdom": 5, "constitution": 2})
	check("points: Wisdom is the cleric's mana and healing; Constitution's HP arrives at once", party.stats(cleric).heal_bonus == 1 and cleric.hp == hp_c + 2)
	check("points: Intelligence does nothing for a fighter", party.stats(f, -1, false, {"intelligence": 10}).max_mana == 0)
	var banter: Node = get_first_node_in_group("banter")
	banter.reset_timers()
	banter.said.clear()
	party.allocate(by.mage, {"strength": 1})
	check("points: a mage in Strength gets a remark", banter.said.any(func(s): return "Books, mostly" in s))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	check("points: saved with the hero", int(saved.heroes[0].points) >= 0 and saved.heroes.any(func(h): return int(h.get("points", -1)) == 4))
	for m in party.members:
		party._set_level(m, 1)
	party.load_state(saved)
	check("points: loading gives back what was spent and what was not", f.base.strength == 19 and f.points == 0 and by.mage.points == 4 and by.mage.base.strength == 9
			and saved.heroes.all(func(h): return int(h.get("scores", 0)) == Levelling.SCORES_VERSION))
	var before_rules: Dictionary = saved.duplicate(true)  # Saved under the per-5 rules: no "scores" mark.
	for h in before_rules.heroes:
		h.erase("scores")
	party.load_state(before_rules)
	check("points: a save from before the per-point rules gets every spent point back", f.base.strength == 14 and f.base.dexterity == 11
			and f.points == 10 and by.mage.base.strength == 8 and by.mage.points == 5 and cleric.base.wisdom == 14 and cleric.points == 7)
	await process_frame
	check("points: and the log says so", get_first_node_in_group("hud").lines.any(func(l): return "rules for ability points have changed" in str(l)))
	party.load_state(saved)
	var older: Dictionary = saved.duplicate(true)
	for h in older.heroes:
		h.erase("points")
		h.erase("base")
	party.load_state(older)
	check("points: an older save gets its levels' points, unspent", f.base.strength == 14 and f.points == 5)
	# The panel at camp.
	party.xp = 0
	for m in party.members:
		party._set_level(m, 1)
	party.add_xp(150, "test")
	var camp: Node = get_first_node_in_group("camp")
	camp.begin()
	camp.level_all()
	camp.skip_levels()
	camp._process(0.1)
	var panel: Node = camp.points_panel
	check("points panel: opens after the level-ups, for the first hero", panel.visible and panel.member == party.members[0])
	var elapsed: float = camp.elapsed
	camp._process(1.0)
	check("points panel: the rest waits while it is open", camp.elapsed == elapsed)
	panel._move("constitution", 1)
	panel._move("constitution", 1)
	check("points panel: nothing is spent before CONFIRM; the HP preview moves", party.members[0].points == 5 and panel.derived.hp.text == "HP %d" % (party.stats(party.members[0]).max_hp + 2))
	panel.reset()
	check("points panel: RESET puts them back", panel.spent() == 0)
	panel._move("constitution", 1)
	panel.confirm()
	check("points panel: CONFIRM spends them and moves on to the next hero", party.members[0].points == 4 and panel.visible and panel.member == party.members[1])
	panel.later()
	check("points panel: LATER keeps the points", party.members[1].points == 5 and panel.member == party.members[2])
	camp.end(false)
	check("points panel: breaking camp closes it; points stay", not panel.visible and party.members[2].points == 5)
	await process_frame
	await process_frame
	var hud: Node = root.find_child("PartyHud", true, false)
	check("points: the portrait shows unspent points", hud.panels[party.members[2].slot].points_mark.visible)
	for m in party.members:
		party._set_level(m, 1)
		m.hp = mini(m.hp, m.base.max_hp)
		m.mana = minf(m.mana, float(party.stats(m).max_mana))
	party.xp = 0


## Holy Light (the Cleric's): 6 mana, 50 s of torch-bright light from the party that no curse puts out, and undead keep off its side.
func _check_holy_light() -> void:
	var cleric = null
	var hand := -1
	for m in party.members:
		if m.class_id() == "cleric":
			cleric = m
	for i in cleric.hands.size():
		if cleric.hands[i] != null and cleric.hands[i].def.resource_path.ends_with("holy_symbol.tres"):
			hand = i
	var spell: Resource = load("res://data/spells/holy_light.tres")
	check("holy light: on the holy symbol", hand >= 0 and spell in party.spells_in(cleric.slot, hand))
	var kept: Array = []
	for m in party.members:
		kept.append(m.hands.duplicate())
		for i in m.hands.size():
			if m.hands[i] != null and m.hands[i].def.is_light():
				m.hands[i] = null  # No torches: the light is the spell's alone.
	cleric.hp = maxi(cleric.hp, 1)
	cleric.mana = 20.0
	cleric.cooldown_left = 0.0
	cleric.shaken_left = 0.0
	cleric.spell_wait.clear()
	check("holy light: in the dark first", party.light_level() == 0.0)
	check("holy light: cast for 6 mana", party.cast(cleric.slot, hand, spell) and is_equal_approx(cleric.mana, 14.0))
	check("holy light: as bright as a torch, for 50 s", is_equal_approx(party.light_level(), 1.6) and is_equal_approx(party.holy_light_left, 50.0))
	party.flames_out = true
	check("holy light: a curse zone does not put it out", party.light_level() > 0.0)
	party.flames_out = false
	dungeon.clear_monsters()
	player.restore(Vector2i(5, 9), 3)
	var skel: Node = dungeon.spawn_monster(load("res://data/monsters/skeleton.tres"), Vector2i(7, 9))
	var goblin: Node = dungeon.spawn_monster(load("res://data/monsters/goblin.tres"), Vector2i(6, 8))
	await process_frame
	check("holy light: undead will not step beside the party; others will", not skel._can_enter(Vector2i(6, 9)) and goblin._can_enter(Vector2i(6, 9)))
	dungeon.clear_monsters()
	var beside: Node = dungeon.spawn_monster(load("res://data/monsters/skeleton.tres"), Vector2i(6, 9))
	await process_frame
	beside._on_tick()
	check("holy light: one already beside the party backs away", beside.cell != Vector2i(6, 9))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	party.end_holy_light(true)
	party.load_state(saved)
	check("holy light: saved with its time", party.holy_light_left > 49.0 and party.light_level() > 0.0)
	party.end_holy_light(true)
	var fighter = party.members[0]
	var scroll: Resource = load("res://data/items/scroll_holy_light.tres")
	fighter.hp = maxi(fighter.hp, 1)
	var mana_before: float = cleric.mana
	var r: Dictionary = party.use_item(fighter.slot, scroll)
	check("holy light: the scroll, read by anyone, for no mana (%s)" % r.message, r.used and party.holy_light_left == 50.0 and is_equal_approx(cleric.mana, mana_before))
	check("holy light: floor 1 has a scroll of it in room 3", load("res://scripts/dungeon_map.gd").ITEMS.any(func(e): return e.cell == Vector2i(14, 10) and str(e.def).ends_with("/scroll_holy_light.tres")))
	party._process(51.0)
	check("holy light: it fades after 50 s", party.holy_light_left == 0.0 and party.light_level() == 0.0 and not load("res://scripts/dungeon_map.gd").holy_light)
	dungeon.clear_monsters()
	for i in party.members.size():
		var m = party.members[i]
		for h in m.hands.size():
			m.hands[h] = kept[i][h]
	party.sync_light_level()


## The first-playthrough tips run on New Game's floor too, with tips for its cracked wall, corrupted wall and plate.
func _check_floor_tips() -> void:
	var Tutorial := load("res://scripts/tutorial.gd")
	var Settings := load("res://scripts/settings.gd")
	Settings.forget_hints("tutorial.")
	Settings.set_show_hints(true)
	check("tips: none in a test run by default", not Tutorial.wanted())
	Tutorial.allow_headless = true
	check("tips: wanted on New Game's floor", Tutorial.wanted())
	Tutorial.allow_headless = false
	var tips: Node = Tutorial.new()
	tips.party = party
	tips.player = player
	root.add_child(tips)
	tips.set_process(false)
	dungeon.clear_monsters()
	var kept_hp: Array = party.members.map(func(m): return m.hp)
	for m in party.members:
		m.hp = party.stats(m).max_hp
	for id in ["move", "dead", "enemy", "spells", "holding", "key", "lever", "level", "inventory", "map", "save"]:
		Settings.mark_hint("tutorial." + id)
	player.restore(Vector2i(6, 9), 3)
	var next: Dictionary = tips.due()
	check("tips: facing the corrupted wall, cast Bless (%s)" % next.get("id", "nothing"), next.get("id", "") == "corrupted" and next.names.name != "")
	var DM := load("res://scripts/dungeon_map.gd")
	var was_broken: bool = DM.broken_walls.has(Vector2i(2, 6))
	DM.broken_walls.erase(Vector2i(2, 6))  # (An earlier check broke it.)
	player.restore(Vector2i(2, 7), 0)
	next = tips.due()
	check("tips: facing the cracked wall, the war hammer or Fireball (%s)" % next.get("id", "nothing"), next.get("id", "") == "cracked")
	if was_broken:
		DM.broken_walls[Vector2i(2, 6)] = true
	tips.free()
	for i in party.members.size():
		party.members[i].hp = kept_hp[i]
	Settings.forget_hints("tutorial.")


## A torch put onto a torch becomes one that burns for both: in a quick slot, a hand or the pack. Candles still stack.
func _check_torch_fuse() -> void:
	var torch: Resource = load("res://data/items/torch.tres")
	var candle: Resource = load("res://data/items/candle.tres")
	var cursor: Node = get_first_node_in_group("cursor")
	var m = party.members[0]
	m.hp = maxi(1, m.hp)
	var kept_quick = m.quick[0]
	var kept_hand = m.hands[0]
	m.quick[0] = ItemStack.of(torch, 1)
	m.quick[0].burn_left = 100.0
	cursor.hold(ItemStack.of(torch, 1))
	check("torches: onto a torch in a quick slot, the time is added", party.place_in_quick(m.slot, 0, cursor) == "" and m.quick[0].count == 1
			and is_equal_approx(m.quick[0].seconds_left(), 340.0) and not cursor.is_holding())
	m.hands[0] = ItemStack.of(torch, 1)
	var two: RefCounted = ItemStack.of(torch, 2)
	two.burn_left = -1.0
	cursor.hold(two)
	check("torches: onto a torch in a hand, a pair and all (720 s)", party.place_in_hand(m.slot, 0, cursor) == "" and m.hands[0].count == 1
			and is_equal_approx(m.hands[0].seconds_left(), 720.0) and not cursor.is_holding())
	m.quick[0] = ItemStack.of(candle, 1)
	cursor.hold(ItemStack.of(candle, 1))
	party.place_in_quick(m.slot, 0, cursor)
	check("torches: candles still stack as before", m.quick[0].count == 2)
	m.quick[0] = kept_quick
	m.hands[0] = kept_hand


## The maps' fog of war: only what the party has seen is uncovered, a step or a turn uncovers more, and it is saved.
func _check_map_fog() -> void:
	var DM := load("res://scripts/dungeon_map.gd")
	var kept: Dictionary = DM.explored.duplicate()
	var spot: Vector2i = player.cell
	var way: int = player.facing
	DM.explored.clear()
	player.restore(Vector2i(5, 9), 3)
	check("fog: the party's tile and those round it are seen, the far end of the level is not", DM.explored.has(Vector2i(5, 9)) and DM.explored.has(Vector2i(4, 9))
			and DM.explored.has(Vector2i(6, 10)) and not DM.explored.has(Vector2i(20, 22)))
	check("fog: it sees down the corridor ahead, but not through the wall at its end", DM.explored.has(Vector2i(6, 9)) and not DM.explored.has(Vector2i(9, 9)))
	var before: int = DM.explored.size()
	player._turn(1)
	check("fog: turning uncovers more", DM.explored.size() >= before)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(dungeon.save_state()))
	check("fog: saved with the dungeon, and accepted", saved.explored.size() == DM.explored.size() and dungeon.validate_state(saved) == "")
	var older: Dictionary = saved.duplicate(true)
	older.erase("explored")
	check("fog: a save from before the fog still loads", dungeon.validate_state(older) == "")
	DM.explored.clear()
	DM.explored.merge(kept)
	player.restore(spot, way)


## Standing beside a campfire makes the torches and candles in hands whole again; ones in a quick slot are left as they are.
func _check_campfire_recharge() -> void:
	var DM := load("res://scripts/dungeon_map.gd")
	var torch: Resource = load("res://data/items/torch.tres")
	var candle: Resource = load("res://data/items/candle.tres")
	var m = party.members[0]
	m.hp = maxi(1, m.hp)
	var kept_hands: Array = m.hands.duplicate()
	var kept_quick = m.quick[0]
	var spot: Vector2i = player.cell
	var way: int = player.facing
	m.hands[0] = ItemStack.of(torch, 1)
	m.hands[0].burn_left = 30.0
	m.hands[1] = ItemStack.of(candle, 1)
	m.hands[1].burn_left = 20.0
	m.quick[0] = ItemStack.of(candle, 1)
	m.quick[0].burn_left = 20.0
	player.restore(Vector2i(5, 9), 3)
	check("campfire: away from one, nothing is renewed", not party.at_campfire())
	var fire := {"cell": Vector2i(6, 9), "kind": "campfire"}
	DM.STRUCTURES.append(fire)
	check("campfire: beside one, the party knows it", party.at_campfire())
	party.recharge_lights()
	check("campfire: the torch and candle in hand are whole again", m.hands[0].seconds_left() == torch.burn_seconds and m.hands[1].seconds_left() == candle.burn_seconds)
	check("campfire: one put away in a quick slot is not", m.quick[0].seconds_left() == 20.0)
	m.hands[0].burn_left = 500.0
	party.recharge_lights()
	check("campfire: a torch with more than a fresh one's time keeps it", m.hands[0].seconds_left() == 500.0)
	DM.STRUCTURES.erase(fire)
	m.hands[0] = kept_hands[0]
	m.hands[1] = kept_hands[1]
	m.quick[0] = kept_quick
	player.restore(spot, way)


## VOX PROTO: floor 1 in voxels. The meshes build, the level is floor 1's map under its own id, and it cannot be saved.
func _check_vox_proto() -> void:
	var DM := load("res://scripts/dungeon_map.gd")
	var Vox := load("res://scripts/voxel_builder.gd")
	var mesh: ArrayMesh = Vox.level_mesh()
	check("vox: the level's walls, floor and ceiling make one voxel mesh", mesh != null and mesh.get_surface_count() == 1 and mesh.surface_get_array_len(0) > 10000)
	var door: ArrayMesh = Vox.door_mesh(2.0, 2.0, 0.2, true)
	check("vox: a locked door has its own mesh", door != null and door.get_surface_count() == 1)
	var was_id: String = DM.level_id
	DM.use_vox_proto()
	check("vox: the prototype is floor 1's map in the voxel look, and cannot be saved", DM.voxel_look and DM.level_id == DM.VOX_PROTO_ID and DM.MAP.size() == load(DM.FLOOR_1_PATH).MAP.size() and not DM.level_saveable())
	check("vox: a save naming it builds it again", DM.use_level_id(DM.VOX_PROTO_ID) and DM.voxel_look)
	check("vox: every wall breaks, except the level's outer edge", DM.is_destructible(Vector2i(5, 8)) and not DM.is_destructible(Vector2i(0, 9)) and not DM.is_destructible(Vector2i(5, 0)))
	check("vox: the skeleton is drawn in cubes; other monsters are not", Vox.voxel_monster(load("res://data/monsters/skeleton.tres")) and not Vox.voxel_monster(load("res://data/monsters/slime.tres")))
	var View := load("res://scripts/voxel_monster_view.gd")
	var cubes: Array = View.frames_for(load("res://data/monsters/skeleton.tres"))
	check("vox: every skeleton frame has a model (%d)" % cubes.size(), cubes.size() == load("res://data/monsters/skeleton.tres").hframes and cubes.all(func(m): return m != null and m.get_surface_count() == 1))
	DM.use_level_id(was_id)
	check("vox: any other level is drawn as before", not DM.voxel_look and not DM.is_destructible(Vector2i(5, 8)))


## The shield: the Fighter starts with it in his second hand, +2 defence while held (less than Leather Armour's +3); only he can hold one.
func _check_shield() -> void:
	var fighter = null
	for m in party.members:
		if m.class_id() == "fighter":
			fighter = m
	var shield: Resource = load("res://data/items/shield.tres")
	check("shield: the Fighter starts with it in his second hand", fighter.def.start_hands.size() > 1 and fighter.def.start_hands[1] == shield)
	var kept: Array = fighter.hands.duplicate()
	fighter.hands[1] = null
	var bare: int = party.stats(fighter).defence
	fighter.hands[1] = ItemStack.of(shield, 1)
	check("shield: +2 defence while held", party.stats(fighter).defence == bare + 2)
	check("shield: only the Fighter can hold one", party.members.all(func(m): return party.can_equip(m, shield) == (m.class_id() == "fighter")))
	for i in kept.size():
		fighter.hands[i] = kept[i]


## The quiver: Wren starts with an empty one in her pack; it goes in a hand beside the bow (not a quick slot); arrows clicked onto it
## fill it (to 40); the bow draws from it before loose arrows; saved.
func _check_quiver() -> void:
	var thief = null
	for m in party.members:
		if m.class_id() == "thief":
			thief = m
	var kit: Array = thief.def.start_backpack
	check("quiver: the Thief starts with one in her pack", kit.size() > 0 and kit[0] != null and kit[0].resource_path.ends_with("quiver.tres"))
	var quiver_def: Resource = kit[0]
	check("quiver: it goes in a hand, not a quick slot", party.hand_refusal(ItemStack.of(quiver_def, 1)) == "" and not party.quick_accepts(quiver_def))
	var kept: Array = thief.hands.duplicate()
	thief.hands[0] = ItemStack.of(load("res://data/items/bow.tres"), 1)
	thief.hands[1] = ItemStack.of(quiver_def, 1)
	var quiver = thief.hands[1]
	var arrow: Resource = load("res://data/items/arrow.tres")
	var cursor: Node = get_first_node_in_group("cursor")
	cursor.hold(ItemStack.of(arrow, 20))
	check("quiver: arrows clicked onto it go in", party.place_in_hand(thief.slot, 1, cursor) == "" and quiver.loaded == 20 and not cursor.is_holding())
	cursor.hold(ItemStack.of(arrow, 30))
	party.place_in_hand(thief.slot, 1, cursor)
	check("quiver: it holds 40; the rest stay on the cursor", quiver.loaded == 40 and cursor.is_holding() and cursor.held.count == 10)
	check("quiver: and says so when full", party.place_in_hand(thief.slot, 1, cursor) == "The quiver is full.")
	cursor.release()
	thief.cooldown_left = 5.0
	party.act(thief.slot, 1)
	var log_line: String = str(get_first_node_in_group("hud").last_message)
	check("quiver: clicking its hand says how many it holds, even mid-swing (%s)" % log_line, log_line == "Wren's quiver holds 40 arrows." and thief.cooldown_left == 5.0)
	thief.cooldown_left = 0.0
	check("quiver: its label and slot number are what it holds", quiver.label() == "Quiver (40 arrows)" and quiver.shown_count() == 40)
	var loose: int = thief.backpack.size() - 1
	var kept_pack = thief.backpack[loose]
	thief.backpack[loose] = ItemStack.of(arrow, 5)
	thief.cooldown_left = 0.0
	thief.hp = maxi(thief.hp, 1)
	player.restore(Vector2i(5, 9), 3)
	dungeon.clear_monsters()
	party._fire(thief, 0)
	check("quiver: the bow shoots from the quiver in the other hand first", quiver.loaded == 39 and thief.backpack[loose].count == 5 and party.ammo_left(thief, arrow) == 44)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	quiver.loaded = 0
	party.load_state(saved)
	check("quiver: saved with what it holds", thief.hands[1].loaded == 39)
	thief.hands[1].loaded = 1
	for n in 2:
		thief.cooldown_left = 0.0
		party._fire(thief, 0)
	check("quiver: empty, the bow takes loose arrows from the pack", thief.hands[1].loaded == 0 and thief.backpack[loose].count == 4)
	for i in kept.size():
		thief.hands[i] = kept[i]
	thief.backpack[loose] = kept_pack
	thief.cooldown_left = 0.0


## A hero's numbers are their own (Member.base), read through Party.stats and saved; the class resource is never touched.
func _check_hero_stats() -> void:
	var m = party.members[0]
	party._set_level(m, 1)  # Earlier checks earn XP and camp: start from a fresh hero.
	m.hp = mini(m.hp, m.base.max_hp)
	var shared_hp: int = m.def.max_hp
	var shared_speed: int = m.def.speed
	check("stats: a new hero's base is the class's numbers", m.base.max_hp == shared_hp and m.base.speed == shared_speed)
	var first = party.stats(m)
	first.max_hp += 100
	check("stats: each call is a fresh copy", party.stats(m).max_hp == m.base.max_hp)
	m.base.max_hp += 7
	m.base.speed += 1
	check("stats: raising the base raises the hero, not the class", party.stats(m).max_hp == shared_hp + 7 and m.def.max_hp == shared_hp and m.def.speed == shared_speed)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(party.save_state()))
	check("stats: the save holds the base and is accepted", party.validate_state(saved, 4) == "" and saved.heroes.all(func(h): return h.has("base")))
	m.base.take(m.def)
	party.load_state(saved)
	check("stats: loading puts the base back", m.base.max_hp == shared_hp + 7 and m.base.speed == shared_speed + 1)
	var older: Dictionary = saved.duplicate(true)
	for h in older.heroes:
		h.erase("base")
	party.load_state(older)
	check("stats: an older save without them keeps the class's numbers", m.base.max_hp == shared_hp and m.base.speed == shared_speed)
	var broken: Dictionary = saved.duplicate(true)
	broken.heroes[0].base = {"max_hp": "many"}
	check("stats: damaged saved stats are refused", party.validate_state(broken, 4) != "")


func _check_names() -> void:
	_rest_everyone()
	var by_class := {}
	for m in party.members:
		by_class[m.class_id()] = m
	check("the four heroes have their class ids", by_class.keys().size() == 4 and by_class.has("cleric") and by_class.has("fighter")
			and by_class.has("thief") and by_class.has("mage"))
	check("the heroes have their own names", by_class.cleric.name() == "Brother Felix" and by_class.fighter.name() == "Brannoc"
			and by_class.thief.name() == "Wren" and by_class.mage.name() == "Fennick")
	check("the class is still the class label", by_class.cleric.def.display_name == "Cleric" and by_class.mage.def.display_name == "Mage")
	check("a long name gets a short form for a narrow label", by_class.cleric.short_name() == "Felix" and by_class.fighter.short_name() == "Brannoc")

	# Messages use the name.
	var cleric = by_class.cleric
	cleric.hp = 1
	var line_count: int = get_first_node_in_group("hud").lines.size()
	cleric.hp = cleric.base.max_hp - 5
	party.eat(cleric.slot, load("res://data/items/stale_bread.tres"))
	_cast("heal", cleric.slot)
	var said: String = " ".join(get_first_node_in_group("hud").lines.slice(line_count).map(func(l): return str(l.text)))
	check("a casting message names the hero, not the class", "Brother Felix" in said and not ("Cleric" in said))

	# Item rules match the class id.
	var armour: Resource = load("res://data/items/leather_armour.tres")
	check("the Mage cannot wear leather armour (cant_use is a class id)", not party.can_equip(by_class.mage, armour) and party.can_equip(by_class.fighter, armour))
	check("the refusal names the hero", "Fennick" in party.equip_refusal(by_class.mage, armour))

	# Banter: speakers are class ids; the log shows the hero's name, and renaming changes only that.
	var banter: Node = get_first_node_in_group("banter")
	banter.reset_timers()
	var lines: Array = banter.event("hit_behind", {"actor": "fighter"})
	check("banter speaks as the hero's name, not the class", lines.size() == 1 and str(lines[0]).begins_with("Fennick: "))
	var mage_def: Resource = by_class.mage.def
	mage_def.hero_name = "Fenwick the Test"  # (Restored below: this resource is shared.)
	banter.reset_timers()
	lines = banter.event("hit_behind", {"actor": "fighter"})
	check("renaming a hero changes the banter prefix and nothing else", lines.size() == 1 and str(lines[0]).begins_with("Fenwick the Test: "))
	check("a renamed Mage still cannot wear leather armour", not party.can_equip(by_class.mage, armour))
	mage_def.hero_name = "Fennick"
	banter.reset_timers()
	_rest_everyone()


## The fight tracker (docs/code_review.md step 4): a fight starts with a blow or a monster noticing the party, and ends after quiet.
func _check_fight() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	player.restore(SPOT, EAST)  # (The stairs check left the party on the stairs.)
	var fight: Node = party.fight
	check("the party has a fight tracker", fight != null)
	if fight == null:
		return
	var config: Resource = SpellEffectsConfig.get_config()
	var clear_was: float = config.fight_clear_seconds
	var gap_was: float = config.fight_gap_seconds
	config.fight_clear_seconds = 0.6  # Short, so the test need not wait long.
	config.fight_gap_seconds = 1.5
	var banter: Node = get_first_node_in_group("banter")
	var gap_was_banter: float = banter.min_gap
	banter.min_gap = 0.0  # (The global gap would hide the second warning: it is tested in banter_test.gd.)
	var warnings := func() -> int:
		return banter.said.filter(func(l): return "BEHIND US" in str(l)).size()

	var waited := 0.0
	while fight.in_fight and waited < 4.0:
		await create_timer(0.2).timeout
		waited += 0.2
	check("no fight while nothing is going on", not fight.in_fight and fight.aware_count() == 0)
	fight_log.clear()

	# A hero's spell, even before the monster has noticed anything.
	var target: Node = _monster("skeleton", AHEAD_2, 99)
	_cast("magic_missile")
	check("a blow starts a fight, and says so once", fight.in_fight and fight_log == ["started"])
	_cast("magic_missile")
	check("a second blow does not start another", fight_log == ["started"])
	dungeon.clear_monsters()
	await create_timer(1.2).timeout
	check("the fight ends when it goes quiet (and says so once)", not fight.in_fight and fight_log == ["started", "ended"])

	# A monster that sees the party starts one with no blow at all; one shut in a closet does not.
	var seen: Node = _monster("skeleton", AHEAD_2 + Vector2i(2, 0))
	var hidden: Node = _monster("slime", CLOSETS[0])
	hidden._on_tick()
	check("a monster behind a shut door starts no fight", not fight.in_fight and fight_log.size() == 2)
	seen._on_tick()
	check("a monster that notices the party starts a fight", fight.in_fight and fight.aware_count() == 1 and fight_log.size() == 3)
	dungeon.clear_monsters()
	await create_timer(1.2).timeout
	check("with it gone the fight ends", not fight.in_fight and fight_log == ["started", "ended", "started", "ended"])

	# A monster's blow, and "Something's behind you!" once a fight.
	player.restore(Vector2i(9, 13), 1)  # Facing west: east, where the skeleton stands, is behind.
	var rear: Node = _monster("skeleton", Vector2i(10, 13))
	var blows := 0
	while warnings.call() == 0 and blows < 80:
		_rest_everyone()
		party.take_hit_from(rear)
		blows += 1
	check("a monster's blow from behind starts a fight and warns (%d blows)" % blows, fight.in_fight and warnings.call() == 1 and fight_log.size() == 5)
	for i in 12:
		_rest_everyone()
		party.take_hit_from(rear)
	check("the warning is said once in a fight", warnings.call() == 1 and fight.behind_warned)
	dungeon.clear_monsters()
	await create_timer(1.2).timeout
	check("the fight ends and the warning is ready again", not fight.in_fight and not fight.behind_warned)
	rear = _monster("skeleton", Vector2i(10, 13))
	blows = 0
	while warnings.call() < 2 and blows < 80:
		_rest_everyone()
		party.take_hit_from(rear)
		blows += 1
	check("in the next fight it warns again", warnings.call() == 2)
	dungeon.clear_monsters()
	await create_timer(1.2).timeout
	var four := ["started", "ended", "started", "ended", "started", "ended", "started", "ended"]  # A spell, a monster noticing, two blows from behind.
	check("four fights: each started once and ended once", fight_log == four)

	config.fight_clear_seconds = clear_was
	config.fight_gap_seconds = gap_was
	banter.min_gap = gap_was_banter
	player.restore(SPOT, EAST)
	_rest_everyone()


func _check_stairs() -> void:
	var stairs := Vector2i(-1, -1)
	for y in DungeonMap.MAP.size():
		for x in DungeonMap.MAP[y].size():
			if DungeonMap.MAP[y][x] == 4:
				stairs = Vector2i(x, y)
	player.restore(stairs, 0)
	player._arrive()
	check("event: level_completed once, on the stairs", stairs.x >= 0 and _sent_once("level_completed", []))
	paused = false  # (The Level complete screen pauses the game.)


# --------------------------------------------------------------------------
# Save and load
# --------------------------------------------------------------------------

## Replace the save file's contents (a test of damaged files).
func _write_save(text: String) -> void:
	var f := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _stack_text(stack) -> String:
	return "-" if stack == null else "%s x%d" % [stack.def.resource_path, stack.count]


## Everything the round trip must give back, as plain values that can be compared.
func _snapshot() -> Dictionary:
	var hp := [0, 0, 0, 0]
	var mana := [0.0, 0.0, 0.0, 0.0]
	var items := ["", "", "", ""]
	for m in party.members:  # By hero, not by position: the formation is compared on its own.
		hp[m.hero_index] = m.hp
		mana[m.hero_index] = m.mana
		var parts := []
		for stack in m.hands:
			parts.append(_stack_text(stack))
		parts.append(_stack_text(m.armour))
		for stack in m.backpack:
			parts.append(_stack_text(stack))
		for stack in m.quick:
			parts.append(_stack_text(stack))
		items[m.hero_index] = " | ".join(parts)
	var doors := []
	for cell in DungeonMap.open_doors:
		doors.append(str(cell))
	doors.sort()
	var levers := []
	for key in dungeon.lever_on:
		if dungeon.lever_on[key]:
			levers.append(str(key))
	levers.sort()
	var piles := []
	for cell in dungeon.items:
		var parts := []
		for stack in dungeon.items[cell].pile:
			parts.append(_stack_text(stack))
		piles.append("%s: %s" % [cell, " | ".join(parts)])
	piles.sort()
	var monsters := []
	for n in get_nodes_in_group("monsters"):
		if is_instance_valid(n) and n.is_inside_tree() and not n.dying:
			monsters.append("%s at %s hp %d" % [n.def.resource_path, n.cell, n.hp])
	monsters.sort()
	var formation := []  # A copy: party.formation itself changes when heroes swap.
	for h in party.formation:
		formation.append(int(h))
	return {"formation": formation, "hp": hp, "mana": mana, "items": items, "cell": player.cell,
			"facing": player.facing, "doors": doors, "levers": levers, "piles": piles, "monsters": monsters}


func _check_save_load() -> void:
	_rest_everyone()
	dungeon.clear_monsters()
	# A state unlike a fresh game in every part that is saved.
	dungeon.open_door(PLAIN_DOOR)  # (The lever was pulled, a wall broken and another purified in _check_world_events.)
	await create_timer(2.0).timeout  # The door slides for 0.6 s, the portcullis for 1.5 s.
	check("setup: a door is open and a lever is on", DungeonMap.open_doors.has(PLAIN_DOOR) and dungeon.lever_on.get(LEVER, false))
	party.swap_positions(0, 2)
	var potion: Resource = load("res://data/items/healing_potion.tres")
	var stone: Resource = load("res://data/items/stone.tres")
	party.add_to_backpack(1, ItemStack.of(potion, 3))
	party.add_to_backpack(3, ItemStack.of(stone, 7))
	dungeon.place_item(Vector2i(10, 13), ItemStack.of(stone, 4))
	dungeon.take_item(SWORD_TILE)  # The short sword in front of the start is gone.
	DungeonMap.set_flag("smoke.seen", true)
	DungeonMap.set_flag("smoke.count", 3)
	DungeonMap.set_flag("smoke.ratio", 0.5)
	DungeonMap.set_flag("smoke.name", "Fennick")
	DungeonMap.set_flag("smoke.bad", [1, 2])  # (Refused with a warning: only simple values are saved.)
	check("a run flag holds a bool, a number or a string and nothing else", DungeonMap.has_flag("smoke.seen") and DungeonMap.flag("smoke.count") == 3
			and not DungeonMap.has_flag("smoke.bad") and DungeonMap.flag("smoke.missing", 7) == 7)
	var n := 0
	for m in party.members:
		m.hp = maxi(1, m.base.max_hp - 3 - 2 * n)
		m.mana = minf(float(m.base.max_mana), 2.0 + n)
		n += 1
	player.restore(Vector2i(9, 13), 1)
	_monster("slime", CLOSETS[0], 3)
	_monster("skeleton_guard", CLOSETS[1], 5).add_status(load("res://data/statuses/held.tres"), 4.0, 3)
	get_first_node_in_group("traps").arm(Vector2i(11, 13), load("res://data/items/bear_trap.tres"), 2)
	# Added since the code review: the Warden (greeted already, held), a plague rat (held), a hero's food and sickness running,
	# torch and candle burn times, and a torch lying lit on the floor.
	var warden: Node = _monster("warden", Vector2i(8, 13), 41)
	warden._boss_seen = true
	warden.add_status(load("res://data/statuses/held.tres"), 4.0, 1)
	var rat: Node = _monster("plague_rat", Vector2i(12, 13), 2)
	rat.add_status(load("res://data/statuses/held.tres"), 4.0, 0)
	var sick = party.members[party.formation.find(1)]
	sick.food_left = 5.0
	sick.food_rate = 2.0
	sick.sick_left = 4.0
	sick.sick_rate = 1.5
	var torch: Resource = load("res://data/items/torch.tres")
	var candle: Resource = load("res://data/items/candle.tres")
	var torch_holder = null
	for m in party.members:
		for stack in m.hands:
			if stack != null and stack.def == torch:
				stack.burn_left = 123.0
				torch_holder = m
	var candle_stack: RefCounted = ItemStack.of(candle, 1)
	candle_stack.burn_left = 40.0
	var candle_holder = party.members[party.formation.find(2)]
	candle_holder.backpack[5] = candle_stack
	var floor_torch: RefCounted = ItemStack.of(torch, 1)
	floor_torch.burn_left = 77.0
	dungeon.place_item(Vector2i(12, 13), floor_torch)
	dungeon.lights.drop(Vector2i(12, 13), floor_torch)

	# Sconces: one emptied, a torch with 77 s hung in another bracket, one seen and one not.
	var torch_def: Resource = load("res://data/items/torch.tres")
	dungeon.take_sconce_torch(Vector3i(6, 11, 1), torch_def)
	var used_torch: RefCounted = ItemStack.of(torch_def, 1)
	used_torch.burn_left = 77.0
	dungeon.hang_sconce_torch(Vector3i(19, 3, 0), used_torch)
	DungeonMap.sconce_seen.clear()
	DungeonMap.sconce_seen[Vector3i(19, 3, 0)] = true

	# Oil: a slick, a tile burning (4 s left), a doused monster and a hero's oiled weapon.
	dungeon.oil.load_state({"slicks": [], "burning": []})
	dungeon.oil.add_slick(Vector2i(7, 13))
	dungeon.oil.add_slick(Vector2i(10, 13))
	dungeon.oil.ignite(Vector2i(10, 13))
	dungeon.oil.burning[Vector2i(10, 13)].left = 4.0
	DungeonMap.occupied.get(CLOSETS[0]).add_status(load("res://data/statuses/doused.tres"), 20.0, 2)
	for m in party.members:
		if m.class_id() == "fighter":
			m.oiled_hits = 2

	var saved := _snapshot()
	var sent_before := _event_counts()
	var error: String = SaveGame.save(self)
	check("the game saves", error == "" and SaveGame.has_save())

	# Wreck the state, so a load that did nothing cannot pass.
	party.swap_positions(1, 3)
	for m in party.members:
		m.hp = 1
		m.mana = 0.0
		m.backpack[0] = null
	dungeon.clear_monsters()
	dungeon.set_pile(Vector2i(10, 13), [])
	player.restore(DungeonMap.START_TILE, 0)
	DungeonMap.flags.clear()
	DungeonMap.set_flag("smoke.wrecked", true)

	error = SaveGame.load_game(self)
	check("the game loads", error == "")
	var frames := 0
	await process_frame
	while (not SaveGame.pending.is_empty() or get_first_node_in_group("party") == party) and frames < 120:
		await process_frame  # The scene reloads, then the save is applied once it is built.
		frames += 1
	await process_frame
	_find_nodes()
	if party == null or player == null or dungeon == null or not SaveGame.pending.is_empty():
		check("the loaded game is ready", false)
		return
	var loaded := _snapshot()

	check("load: sends no GameEvents (a broken wall, a purified wall and a solved puzzle are put back silently)",
			_event_counts() == sent_before and DungeonMap.broken_walls.has(CRACKED_WALL) and DungeonMap.purified.has(THICK_CORRUPTION)
			and DungeonMap.puzzles_done.has("nook_blessing"))
	var smoke_flags := {}  # (Banter has set flags of its own during the run: look at the test's.)
	for flag_name in DungeonMap.flags:
		if str(flag_name).begins_with("smoke."):
			smoke_flags[flag_name] = DungeonMap.flags[flag_name]
	check("load: run flags come back, with their types, and nothing else", smoke_flags == {"smoke.seen": true, "smoke.count": 3, "smoke.ratio": 0.5, "smoke.name": "Fennick"}
			and typeof(DungeonMap.flags["smoke.count"]) == TYPE_INT and typeof(DungeonMap.flags["smoke.ratio"]) == TYPE_FLOAT
			and not DungeonMap.has_flag("smoke.wrecked"))
	check("load: formation", loaded.formation == saved.formation)
	check("load: every hero's HP", loaded.hp == saved.hp)
	var mana_ok := true
	for i in 4:
		mana_ok = mana_ok and absf(loaded.mana[i] - saved.mana[i]) < 0.25  # (Mana regenerates a little in the frames between.)
	check("load: every hero's mana", mana_ok)
	check("load: hands, armour, backpacks and quick slots", loaded.items == saved.items)
	check("load: player cell and facing", loaded.cell == saved.cell and loaded.facing == saved.facing)
	check("load: open doors", loaded.doors == saved.doors and saved.doors.size() >= 2)
	check("load: levers", loaded.levers == saved.levers and saved.levers.size() == 1)
	check("load: floor piles", loaded.piles == saved.piles)
	check("load: monsters (kind, cell, hp)", loaded.monsters == saved.monsters and saved.monsters.size() == 4)
	var loaded_traps: Node = get_first_node_in_group("traps")
	check("load: an armed trap is still armed where it was set", loaded_traps != null and loaded_traps.armed_at(Vector2i(11, 13)) != null
			and loaded_traps.armed[Vector2i(11, 13)].setter == 2)
	var guard = DungeonMap.occupied.get(CLOSETS[1])
	check("load: a held monster is still held, with its time left (%.2f s)" % (guard.status_left("held") if guard else -1.0),
			guard != null and guard.has_status("held") and guard.status_left("held") > 2.5 and guard.status_left("held") <= 4.0
			and guard.statuses.held.source == 3)
	for key in ["formation", "hp", "items", "doors", "levers", "piles", "monsters"]:
		if loaded[key] != saved[key]:
			print("  ", key, " saved:  ", saved[key])
			print("  ", key, " loaded: ", loaded[key])

	# What was added after the code review survives too.
	var warden_back = DungeonMap.occupied.get(Vector2i(8, 13))
	check("load: the Warden is back with his hit points, held, and does not greet the party again",
			warden_back != null and warden_back.def.boss and warden_back.hp == 41 and warden_back.has_status("held") and warden_back._boss_seen)
	var rat_back = DungeonMap.occupied.get(Vector2i(12, 13))
	check("load: a plague rat is back with its hit points, held", rat_back != null and rat_back.def.resource_path == "res://data/monsters/plague_rat.tres"
			and rat_back.hp == 2 and rat_back.has_status("held") and rat_back.statuses.held.source == 0)
	var sick_back = party.members[party.formation.find(1)]
	check("load: a hero's food and sickness are still running",
			sick_back.food_left > 3.0 and is_equal_approx(sick_back.food_rate, 2.0) and sick_back.sick_left > 2.0 and is_equal_approx(sick_back.sick_rate, 1.5))
	var held_torch: RefCounted = null
	for m in party.members:
		for stack in m.hands:
			if stack != null and stack.def == torch:
				held_torch = stack
	check("load: a held torch keeps its burn time (%.1f s left)" % (held_torch.burn_left if held_torch else -1.0),
			held_torch != null and held_torch.burn_left > 115.0 and held_torch.burn_left <= 123.0)
	var candle_back: RefCounted = party.members[party.formation.find(2)].backpack[5]
	check("load: a candle in a backpack keeps its burn time, unlit", candle_back != null and candle_back.def == candle and is_equal_approx(candle_back.burn_left, 40.0) and not candle_back.burning)
	var lying: RefCounted = null
	for stack in dungeon.items[Vector2i(12, 13)].pile:
		if stack.def == torch:
			lying = stack
	check("load: a torch lying lit on the floor still burns there, with its time left (%.1f s)" % (lying.burn_left if lying else -1.0),
			lying != null and lying.burning and lying.burn_left > 60.0 and lying.burn_left <= 77.0 and dungeon.lights.burning.size() == 1)
	check("load: a taken sconce is still bare, a hung torch still lights its stretch with its 77 s, the lights are rebuilt, and what was seen stays seen",
			dungeon.sconce_at(Vector3i(6, 11, 1)) == DungeonMap.SCONCE_EMPTY and dungeon.sconces[Vector3i(6, 11, 1)].light == null
			and dungeon.sconce_at(Vector3i(19, 3, 0)) == DungeonMap.SCONCE_LIT and is_equal_approx(dungeon.sconce_time(Vector3i(19, 3, 0)), 77.0)
			and dungeon.sconces[Vector3i(19, 3, 0)].light != null and dungeon.sconce_at(Vector3i(12, 9, 1)) == DungeonMap.SCONCE_EMPTY
			and DungeonMap.sconce_seen.has(Vector3i(19, 3, 0)) and not DungeonMap.sconce_seen.has(Vector3i(20, 22, 3)))
	var doused_back = DungeonMap.occupied.get(CLOSETS[0])
	var oiled_back := 0
	for m in party.members:
		if m.class_id() == "fighter":
			oiled_back = m.oiled_hits
	check("load: a slick (still about 2 minutes), a burning tile (a few seconds left, lit, flames), a doused monster and an oiled weapon all come back",
			dungeon.oil.has_slick(Vector2i(7, 13)) and dungeon.oil.slicks[Vector2i(7, 13)].left > 50.0 and dungeon.oil.is_burning(Vector2i(10, 13))
			and dungeon.oil.burning[Vector2i(10, 13)].left > 0.0 and dungeon.oil.burning[Vector2i(10, 13)].left <= 4.0 and dungeon.oil.burning[Vector2i(10, 13)].light.is_in_group("sprite_lights")
			and doused_back != null and doused_back.has_status("doused") and doused_back.status_left("doused") > 10.0 and oiled_back == 2)
	var level_text := FileAccess.get_file_as_string(SaveGame.path)
	var written = JSON.parse_string(level_text)
	check("the save stores the level id too (floor_1)", written is Dictionary and written.get("level_id") == DungeonMap.FLOOR_1_ID)
	var no_id: Dictionary = written.duplicate(true)
	no_id.erase("level_id")
	var other_id: Dictionary = written.duplicate(true)
	other_id["level_id"] = "seed:9"
	check("a save without a level id (an older one) is accepted, and one naming a level this game cannot build is refused",
			SaveGame.validate(no_id, party.members.size()) == "" and SaveGame.validate(other_id, party.members.size()) != "")
	check("the save stores its version and level path", written is Dictionary and int(written.version) == SaveGame.VERSION and written.level == DungeonMap.level_path
			and written.cursor is Dictionary and written.cursor.has("held"))

	# A bad file is refused cleanly and changes nothing.
	var good_text := level_text
	party.members[0].hp = 3
	var monsters_before: int = get_nodes_in_group("monsters").size()
	_write_save(good_text.substr(0, good_text.length() / 2))  # Cut off half way, as a crash while writing would leave it.
	var read: Dictionary = SaveGame.read_file()
	check("a truncated save file is refused with a message", read.has("error") and str(read.error) != "")
	error = SaveGame.load_game(self)
	await process_frame
	check("loading a truncated file refuses, leaves nothing pending and does not reload the game",
			error != "" and SaveGame.pending.is_empty() and get_first_node_in_group("party") == party and party.members[0].hp == 3)
	var missing_parts := []
	for part in [["party"], ["player"], ["dungeon"], ["cursor"], ["party", "heroes"], ["party", "formation"], ["dungeon", "monsters"], ["dungeon", "items"], ["dungeon", "levers"]]:
		var broken: Dictionary = JSON.parse_string(good_text)
		var holder: Dictionary = broken
		for i in part.size() - 1:
			holder = holder[part[i]]
		holder.erase(part[part.size() - 1])
		_write_save(JSON.stringify(broken))
		var refused: bool = SaveGame.read_file().has("error") and SaveGame.apply(self, broken) != ""
		if not refused:
			missing_parts.append("/".join(part))
	check("a file missing a key is refused by read_file and apply (not refused: %s)" % str(missing_parts), missing_parts.is_empty())
	var wrong: Dictionary = JSON.parse_string(good_text)
	wrong.party.heroes[2].hp = "lots"
	error = SaveGame.apply(self, wrong)
	check("a file with a wrong kind of value is refused", error != "")
	var half_bad: Dictionary = JSON.parse_string(good_text)  # The party part is fine, the dungeon part is not: nothing loads at all.
	half_bad.party.heroes[0].hp = 9
	half_bad.dungeon.monsters[0].erase("cell")
	error = SaveGame.apply(self, half_bad)
	check("a bad dungeon part stops the good party part loading too (nothing changed)", error != "" and party.members[0].hp == 3
			and get_nodes_in_group("monsters").size() == monsters_before)
	var newer: Dictionary = JSON.parse_string(good_text)
	newer.version = 99
	_write_save(JSON.stringify(newer))
	check("a save from a newer version is refused", SaveGame.read_file().has("error"))
	# A version 1 save (no level, the cursor's stack bare) still loads.
	var old: Dictionary = JSON.parse_string(good_text)
	old.version = 1
	old.erase("level")
	old.cursor = old.cursor.held
	_write_save(JSON.stringify(old))
	var old_read: Dictionary = SaveGame.read_file()
	check("a version 1 save is accepted and brought up to date", not old_read.has("error") and int(old_read.version) == SaveGame.VERSION
			and old_read.level == "" and old_read.cursor is Dictionary and old_read.cursor.has("held"))
	party.members[0].hp = 3
	error = SaveGame.apply(self, old_read)
	check("a version 1 save applies", error == "" and party.members[0].hp != 3 and DungeonMap.occupied.get(Vector2i(8, 13)) != null)
	_write_save(good_text)

	# A save from before run flags existed has no "flags": it loads, with none set.
	var old_save: Dictionary = SaveGame.read_file()
	old_save.erase("flags")
	DungeonMap.set_flag("smoke.stale", true)
	error = SaveGame.apply(self, old_save)
	check("an older save without flags loads, with no flags set", error == "" and DungeonMap.flags.is_empty())
	old_save.dungeon.erase("sconces")  # A save from before sconces: every wall torch was burning then.
	error = SaveGame.apply(self, old_save)
	var all_lit := true
	for key in dungeon.sconces:
		all_lit = all_lit and dungeon.sconce_at(key) == DungeonMap.SCONCE_LIT and dungeon.sconces[key].light != null
	check("an older save without sconces loads with every wall torch lit", error == "" and all_lit)
