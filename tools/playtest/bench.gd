extends SceneTree
## THE BENCH, for balance checks (roadmap C.11, C.16): each class swings or shoots thousands of times at a monster of the party's level that
## stands still, through Party.act, and the damage a second is compared with docs/design/new_classes_plan.md section 3. Then what a raised
## minion is worth beside the Fighter. Prints Markdown tables. tools/ is never shipped.
##   "$G" --headless --path . -s tools/playtest/bench.gd            (-- front: only the front line's table; -- high: the front line at levels 10 to 20)
## Points: level 5 has 20 in the first key score; level 20 has 40 in each of two (Strength or Dexterity, then Constitution or Strength).

const CombatRules := preload("res://scripts/combat_rules.gd")
const ItemStack := preload("res://scripts/item_stack.gd")
const Levelling := preload("res://scripts/levelling.gd")
const Minion := preload("res://scripts/minion.gd")
const SPOT := Vector2i(6, 13)   # Floor 1's long corridor, facing east; the torch overhead is lit.
const SWINGS := 3000

var party: Node
var player: Node
var dungeon: Node


func _init() -> void:
	var Settings: GDScript = load("res://scripts/settings.gd")
	Settings.path = "user://bench.cfg"
	Settings.loaded = true
	load("res://scripts/save_game.gd").path = "user://bench.json"
	load("res://scripts/combat_feel_config.gd").get_config().hit_pause_enabled = false
	await process_frame
	change_scene_to_file("res://scenes/main.tscn")
	for i in 5:
		await process_frame
	party = get_first_node_in_group("party")
	player = get_first_node_in_group("player")
	dungeon = get_first_node_in_group("dungeon")
	dungeon.clear_monsters()
	player.restore(SPOT, 3)
	party.set_process(false)
	get_first_node_in_group("banter").enabled = false
	CombatRules.seed_rng(11)
	await process_frame
	print("dark penalty here: %d" % party.dark_penalty())

	if "high" in OS.get_cmdline_user_args():
		await _high()
		quit()
		return
	var levels := [[1, "skeleton"], [5, "skeleton_guard"], [20, "skeleton_guard"]]
	print("\n| Front line | Level 1, skeleton | Level 5, guard | Level 20, guard |\n|---|---|---|---|")
	var swords := ["", "long_sword", "long_sword"]
	for row in [["fighter", false], ["barbarian", false], ["barbarian", true], ["monk", false], ["spellsword", false], ["spellsword", true], ["druid", false], ["druid", true], ["paladin", false]]:
		var text := "| %s%s |" % [row[0], "" if not row[1] else " raging" if row[0] == "barbarian" else ", bear (then wolf, damage only)" if row[0] == "druid" else ", blade always on fire (no cost counted)"]
		for i in 3:
			for with_perks in [false, true]:
				var gear := {"hands": [swords[i] if row[0] != "spellsword" or i > 0 else "dagger", "shield" if row[0] == "fighter" else ""], "armour": "" if i == 0 else "leather_armour"}
				if row[0] == "monk":
					gear = {"hands": ["", ""], "armour": ""}  # (His counters come on top: they are not measured here.)
				var m = _dress(0, row[0], levels[i][0], gear, ["intelligence" if row[0] == "spellsword" else "strength", "constitution"], with_perks)
				var r: float = await _hammer(m, 0, levels[i][1], row[1])
				if row[0] == "druid" and row[1]:
					m.shape = load("res://data/spells/wolf_shape.tres")
					var bite: float = await _hammer(m, 0, levels[i][1], false)
					m.shape = load("res://data/spells/bear_shape.tres")
					text += " [wolf %.1f]" % bite
					r = await _hammer(m, 0, levels[i][1], false)
				text += (" %d / %.1f" % [_toughness(m, levels[i][1]), r]) if not with_perks else (" (perks %d / %.1f) |" % [_toughness(m, levels[i][1]), r])
		print(text)

	if "front" in OS.get_cmdline_user_args():  # Only the first table.
		quit()
		return
	print("\n| Sneak at a skeleton | Level 1 | Level 5 | Level 20 |\n|---|---|---|---|")
	for row in [["thief", "dagger", 0], ["thief", "bow", 2], ["ranger", "bow", 2], ["bard", "dagger", 0], ["bard", "bow", 2]]:
		var text := "| %s, %s |" % [row[0], row[1]]
		for i in 3:
			for with_perks in [false, true]:
				var m = _dress(row[2], row[0], levels[i][0], {"hands": [row[1], ""], "armour": ""}, ["dexterity", "strength"], with_perks)
				if row[1] == "bow":
					m.hands[1] = ItemStack.of(load("res://data/items/quiver.tres"), 1)
				var r: float = await _hammer(m, 0, "skeleton", false)
				text += " %.1f" % r if not with_perks else " (perks %.1f) |" % r
		print(text)

	print("\n| In the front row, against a guard | Level | HP | Defence | Effective HP | Damage a second |\n|---|---|---|---|---|---|")
	for level in [3, 5, 9, 13, 17]:
		var f = _dress(0, "fighter", level, {"hands": ["long_sword", "shield"], "armour": "leather_armour"}, ["strength", "constitution"], true)
		var r: float = await _hammer(f, 0, "skeleton_guard", false)
		print("| Fighter, long sword, shield | %d | %d | %d | %d | %.1f |" % [level, party.stats(f).max_hp, party.stats(f).defence, _toughness(f, "skeleton_guard"), r])
		for kind in ["knight", "skeleton_guard", "spider", "skeleton", "goblin"]:
			var foe := _target("skeleton_guard")
			var raised = party.raise_minion(load("res://data/monsters/%s.tres" % kind), 1.0)
			var dealt := 0
			for i in SWINGS:
				foe.hp = 100000
				party._minion_strikes(raised, foe)
				dealt += 100000 - foe.hp
				if i % 200 == 0:
					await process_frame
		
			print("| %s, Dear departed | %d | %d | %d | %d | %.1f |" % [kind, level, party.stats(raised).max_hp, party.stats(raised).defence, _toughness(raised, "skeleton_guard"), float(dealt) / SWINGS / raised.was.attack_interval])
			party.dismiss_minions(true)
	quit()


## The Fighter (three weapons), the Barbarian and the Monk at levels 10 to 20 against a guard, all perks. The Monk's counters are not in it
## (play_gauntlet.gd with and without counters=0 shows them).
func _high() -> void:
	var fighter := ["cleave", "brutal", "second_wind", "executioner"]
	for row in [
			["Fighter, long sword", "fighter", ["long_sword", "shield"], fighter, false],
			["Fighter, war hammer", "fighter", ["war_hammer", "shield"], fighter, false],
			["Fighter, Azure Brand", "fighter", ["azure_brand", "shield"], fighter, false],
			["Barbarian, long sword, never raging", "barbarian", ["long_sword", ""], [], false],
			["Barbarian, long sword, always raging", "barbarian", ["long_sword", ""], [], true],
			["Barbarian, Azure Brand, always raging", "barbarian", ["azure_brand", ""], [], true],
			["Monk, Two hands", "monk", ["", ""], ["open_hand", "two_hands", "echo", "no_mind"], false],
			["Monk, Iron fist", "monk", ["", ""], ["open_hand", "iron_fist", "echo", "no_mind"], false],
			["Druid, bear", "druid", ["", ""], ["old_growth", "thick_fur", "second_skin", "wild_heart"], false, "bear"],
			["Druid, wolf", "druid", ["", ""], ["old_growth", "long_teeth", "second_skin", "wild_heart"], false, "wolf"],
			["Spellsword, long sword, blade always on fire", "spellsword", ["long_sword", ""], [], true],
			["Paladin, long sword, no Judgement", "paladin", ["long_sword", "shield"], ["zeal", "open_hands", "clear_conscience", "dawn"], false],
			["Paladin, long sword, Judgement always, undead", "paladin", ["long_sword", "shield"], ["zeal", "open_hands", "clear_conscience", "dawn"], true]]:
		for level in range(10, 21):
			var m = _dress(0, row[1], level, {"hands": row[2], "armour": "" if row[1] == "monk" else "leather_armour"}, ["intelligence" if row[1] == "spellsword" else "strength", "constitution"], true)
			if row.size() > 5:
				m.shape = load("res://data/spells/%s_shape.tres" % row[5])
				m.shape_left = 100000.0
			for p in m.def.perks:
				if p.id in row[3]:
					m.perk_choices[p.level] = p.id
			m.hp = party.stats(m).max_hp
			var own: float = await _hammer(m, 0, "skeleton_guard", row[4])
			print("HIGH | %s | %d | %.1f | %d" % [row[0], level, own, _toughness(m, "skeleton_guard")])


## This class in position `slot` at this level, with this gear, its points spent on `scores` (20 on the first at level 5, 40 on each at 20).
func _dress(slot: int, id: String, level: int, gear: Dictionary, scores: Array, with_perks: bool):
	dungeon.clear_monsters()
	var m = party.member(slot)
	m.def = load("res://data/party/%s.tres" % id).duplicate()
	if not with_perks:
		m.def.perks = [] as Array[Resource]
	m.start = Levelling.class_scores(m.def)
	m.hands = [null, null]
	m.armour = null
	m.buffs.clear()
	m.perk_choices.clear()
	m.shape = null
	party._set_level(m, level)
	var points := (level - 1) * Levelling.POINTS_PER_LEVEL
	m.points = points
	party.allocate(m, {scores[0]: mini(points, 40), scores[1]: mini(maxi(0, points - 40), 40)})
	for h in 2:
		if gear.hands[h] != "":
			m.hands[h] = ItemStack.of(load("res://data/items/%s.tres" % gear.hands[h]), 1)
	if gear.armour != "":
		m.armour = ItemStack.of(load("res://data/items/%s.tres" % gear.armour), 1)
	m.hp = party.stats(m).max_hp
	for other in party.members:  # The monsters match the highest level taken.
		if other != m:
			party._set_level(other, 1)
	Levelling.monster_level = level
	return m


func _target(kind: String) -> Node:
	dungeon.clear_monsters()
	var foe: Node = dungeon.spawn_monster(load("res://data/monsters/%s.tres" % kind), SPOT + Vector2i(1, 0))
	foe.set_process(false)
	foe.max_hp_override = 100000
	foe.hp = 100000
	return foe


## Damage a second over SWINGS actions. A shot or swing that ends in a fumble costs its double wait, and the weapon is put back.
func _hammer(m, hand: int, kind: String, raging: bool) -> float:
	var foe := _target(kind)
	var hands: Array = m.hands.duplicate()
	var dealt := 0
	var seconds := 0.0
	for i in SWINGS:
		foe.hp = 99999  # (Never whole: First arrow is for the first shot at a fresh monster.)
		m.cooldown_left = 0.0
		m.hands = hands.duplicate()
		m.raging_left = 5.0 if raging and m.def.rages else 0.0
		if raging and m.def.class_id == "spellsword":
			m.enchants = [{"spell": load("res://data/spells/enchant_fire.tres"), "hits": 4, "left": 20.0}]
		if raging and m.def.keeps_vow:
			m.judge = load("res://data/spells/judgement.tres")
			m.judge_blows = 1
			m.judge_left = 10.0
		if m.hands[1] != null and m.hands[1].def.holds_ammo != null:
			m.hands[1].loaded = 40
		party.act(m.slot, hand)
		dealt += 99999 - foe.hp
		seconds += m.cooldown_left
		if i % 100 == 0:
			for cell in dungeon.items.keys():
				if (cell - SPOT).abs().x <= 5:
					dungeon.set_pile(cell, [])
			await process_frame
	m.raging_left = 0.0
	return dealt / maxf(0.01, seconds)


## HP divided by the chance to be hit (a class that dodges is hit less).
func _toughness(m, kind: String) -> int:
	var foe := Levelling.monster_stats(load("res://data/monsters/%s.tres" % kind))
	return int(party.stats(m).max_hp * 100.0 / CombatRules.hit_chance(foe.attack, party.stats(m).defence) / (1.0 - party.dodge_chance(m)))
