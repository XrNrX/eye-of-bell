extends SceneTree
## A PLAYER MADE OF CODE, for balance checks (roadmap C.11, C.16): it plays floor 1 from the start to the stairs through the game's own
## commands (steps, turns, doors, hand buttons, spells, potions, bedrolls) and prints one line of JSON about the run. tools/ is never shipped.
##   "$G" --headless --fixed-fps 30 --path . -s tools/playtest/play_floor_1.gd -- front=barbarian sneak=ranger caster=necromancer seed=3
## healer=druid stands in the front row and fights as a bear; with back=1 the sneak takes her place there.
## shape=wolf: the Druid fights as a wolf instead.
## click=1.5: seconds between two clicks in a fight (0.25 if left out, a brisk hand; 1.5 is somebody new to the game).
## A role left out is the ready-made hero. --fixed-fps makes every frame 1/30 s of game time however fast it really runs.
## tools/playtest/run_batch.py runs many seeds and sums them up.
##
## What it is NOT: it knows the map, never sets a trap, holds a monster, pours oil, reads the Holy Light, casts Bone Armour or retreats,
## and a Hearth Coal is a rest on the spot. So read it as a plain, average player: compare parties with each other, not with a person.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const ItemDef := preload("res://scripts/item_def.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")
const DIRS := [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]
const ROLES := {"front": 0, "healer": 1, "sneak": 2, "caster": 3}   # Checked against the ready-made party below.
const CLICK := 0.25          # Seconds between two clicks: a brisk hand.
const LONGEST := 3600.0      # Game seconds before it gives up.
const UP_CLOSE := 1

var args := {}
var party: Node
var player: Node
var dungeon: Node
var camp: Node
var clock := 0.0
var longest := LONGEST
var over := ""               # "stairs", "wiped", "stuck: ..."
var waited := 0.0
var fought := 0.0
var potions := 0
var rests := 0
var broken_rests := 0
var raised := []
var minion_seconds := 0.0
var dealt := {}              # Class id (or "minions", "other") -> damage done to monsters.
var taken := {}              # Class id -> HP lost.
var deaths := []
var kills := {}
var low := 1.0               # The party's lowest share of HP.
var last_hp := {}            # Monster -> HP when last looked at.
var next_click := 0.0
var place := "start"
var vow_out := 0.0           # Seconds a Paladin's Vow was broken.
var quiet := 0.0             # Seconds since anybody spoke, and the longest of those.
var quietest := 0.0
var spoken := 0
var last_line = null
var said_by := {}            # Class id -> lines said.
var ambush_log := {}         # Ambush id -> [share of the party's HP lost, seconds, mana spent] from its burst to its end.
var ambush_from := {}        # ...and what each stood at when it burst.
var mana_spent := 0.0
var last_mana := {}
var fight_log := {}          # Monster name -> [HP share lost while it was the toughest about, fights]


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var tag := "%s_%s" % [args.get("seed", "0"), OS.get_process_id()]
	var Settings: GDScript = load("res://scripts/settings.gd")
	Settings.path = "user://playtest_%s.cfg" % tag
	Settings.loaded = true
	var SaveGame: GDScript = load("res://scripts/save_game.gd")
	SaveGame.path = "user://playtest_%s.json" % tag
	var feel: Resource = load("res://scripts/combat_feel_config.gd").get_config()
	feel.hit_pause_enabled = false
	var PartySetup: GDScript = load("res://scripts/party_setup.gd")
	PartySetup.clear()
	await process_frame
	DungeonMap.use_level(_level())
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	await process_frame
	party = get_first_node_in_group("party")
	for role in ["front", "healer", "sneak", "caster"]:
		if args.has(role):
			for m in party.members:
				if m.def.role == role:
					PartySetup.classes[m.hero_index] = args[role]
	seed(int(args.get("seed", "1")) * 7919)
	CombatRules.seed_rng(int(args.get("seed", "1")) * 104729)
	reload_current_scene()
	for i in 5:
		await process_frame
	party = get_first_node_in_group("party")
	player = get_first_node_in_group("player")
	dungeon = get_first_node_in_group("dungeon")
	camp = get_first_node_in_group("camp")
	for m in party.members:
		if m.class_id() == "spellsword" and m.slot != 1:  # He fights: beside the front hero, the healer in the row behind.
			party.swap_positions(m.slot, 1)
			break
	if args.has("back"):
		party.swap_positions(1, 2)
	var events := root.get_node("GameEvents")
	events.hero_hurt.connect(func(h, amount, _source): _add(taken, _class_of(h), amount))
	events.hero_died.connect(func(h): deaths.append("%s @%s" % [_class_of(h), place]))
	events.monster_killed.connect(func(def, _c, _k): _add(kills, def.display_name, 1))
	events.level_completed.connect(func(): over = "stairs")
	party.wiped.connect(func(): over = "wiped")
	await _play()
	if over == "":
		over = "stuck: " + place
	var out := {"party": party.members.map(func(m): return m.class_id()), "seed": int(args.get("seed", "1")), "end": over, "place": place,
		"minutes": snappedf(clock / 60.0, 0.1), "waited": int(waited), "fought": int(fought), "level": party.members.map(func(m): return m.level).max(),
		"xp": party.xp, "potions": potions, "rests": rests, "broken_rests": broken_rests, "deaths": deaths, "dealt": dealt, "taken": taken, "low": snappedf(low, 0.01),
		"raised": raised, "minion_seconds": int(minion_seconds), "said": spoken, "said_by": said_by, "silence": int(quietest), "vow_out": int(vow_out), "kills": kills.values().reduce(func(a, b): return a + b, 0), "fights": fight_log,
		"ambushes": ambush_log, "puzzles": DungeonMap.puzzles_done.keys(),
		"gear": party.members.map(func(m): return (m.hands + party.body_gear(m)).map(func(s): return s.def.display_name if s != null else "-"))}
	print("RUN " + JSON.stringify(out))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	quit()


func _add(d: Dictionary, key, n) -> void:
	d[key] = d.get(key, 0) + n


func _class_of(hero_index: int) -> String:
	var m = party.member_by_hero(hero_index)
	return m.class_id() if m != null else "nobody"


# --- The route ---------------------------------------------------------------------------------------------------------------------

## The level to play ("" is floor 1); play_demo_basic.gd has its own, and its own route.
func _level() -> String:
	return ""


func _play() -> void:
	await _sweep("west", Rect2i(3, 7, 4, 5))
	await _sweep("room 5", Rect2i(7, 9, 4, 3))
	await _sweep("long corridor", Rect2i(6, 13, 7, 2))
	await _sweep("east corridor", Rect2i(12, 15, 7, 1))
	await _touch_skull(Vector2i(16, 15), 0)
	await _sweep("skull closet", Rect2i(16, 13, 1, 2))
	await _sweep("shaman's corridor", Rect2i(18, 11, 1, 4))
	await _rest_if_worth_it()
	await _sweep("room 2", Rect2i(18, 7, 3, 3))
	await _sweep("room 3", Rect2i(12, 7, 5, 5))
	await _sweep("nook", Rect2i(16, 5, 1, 1))
	await _bless_open(Vector2i(16, 5), 0)
	await _sweep("blessed closet", Rect2i(16, 3, 1, 1))
	await _sweep("room 7", Rect2i(18, 3, 3, 3))
	await _light_braziers()
	await _sweep("closets", Rect2i(18, 1, 3, 1))
	await _rest_if_worth_it()
	await _smash(Vector2i(2, 7), 0)
	await _sweep("west closet", Rect2i(2, 3, 1, 3))
	await _sweep("south corridor", Rect2i(18, 16, 3, 2))
	await _rest_if_worth_it()
	await _sweep("stairs corridor", Rect2i(20, 19, 1, 1))
	if over == "" and await _go(Vector2i(20, 20)):
		if not dungeon.lever_on.get(Vector3i(20, 20, 3), false):
			await _face(3)
			player._interact()
			await _wait(1.8)
	await _sweep("room 6", Rect2i(16, 20, 3, 2))
	await _sweep("knight's corridor", Rect2i(12, 17, 7, 3))
	await _read_runes()
	await _sweep("cave", Rect2i(6, 15, 6, 5))
	await _rest_if_worth_it()
	place = "stairs"
	if over == "":
		await _go(Vector2i(19, 23))


## Clear a part of the level and pick up what lies in it.
func _sweep(name: String, rect: Rect2i) -> void:
	if over != "":
		return
	place = name
	var given_up := {}
	while over == "":
		await _breathe()
		var todo := []
		for cell in dungeon.items:
			if rect.has_point(cell) and not given_up.has(cell) and dungeon.item_at(cell) != null:
				todo.append(cell)
		for monster in _alive():
			if rect.has_point(monster.cell) and not given_up.has(monster.cell):
				todo.append(monster.cell)
		var best = null
		var best_path := []
		for cell in todo:
			var path := _path(cell, true)
			if path.is_empty() and _dist(cell) > UP_CLOSE:
				given_up[cell] = true
				continue
			if best == null or path.size() < best_path.size():
				best = cell
				best_path = path
		if best == null:
			return
		if not await _go(best, true):
			given_up[best] = true
			continue
		if dungeon.item_at(best) != null and not DungeonMap.is_occupied(best):
			await _pick_up(best)
			if dungeon.item_at(best) != null:
				given_up[best] = true
		elif not DungeonMap.is_occupied(best):
			given_up[best] = true


# --- Walking -----------------------------------------------------------------------------------------------------------------------

func _dist(cell: Vector2i) -> int:
	return absi(cell.x - player.cell.x) + absi(cell.y - player.cell.y)


func _open(cell: Vector2i) -> bool:
	if DungeonMap.is_door(cell):
		if DungeonMap.open_doors.has(cell):
			return true
		if DungeonMap.is_portcullis(cell):
			return false
		return not DungeonMap.is_locked(cell) or _has_key()
	return not DungeonMap.is_wall(cell) and not DungeonMap.is_brazier(cell) and not DungeonMap.is_campfire(cell)


func _has_key() -> bool:
	return party.members.any(func(m): return m.backpack.any(func(s): return s != null and s.def.type == ItemDef.Type.KEY))


## The tiles to walk to `goal` (or beside it), not counting where the party stands. Empty: already there, or no way.
func _path(goal: Vector2i, beside := false) -> Array:
	var from := {player.cell: null}
	var queue := [player.cell]
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		if at == goal or (beside and absi(at.x - goal.x) + absi(at.y - goal.y) == 1):
			var path := []
			while at != player.cell:
				path.push_front(at)
				at = from[at]
			return path
		for d in DIRS:
			var next: Vector2i = at + d
			if not from.has(next) and _open(next) and (not DungeonMap.is_stairs(next) or next == goal):
				from[next] = at
				queue.append(next)
	return []


func _go(goal: Vector2i, beside := false) -> bool:
	var tries := 0
	while over == "" and tries < 400:
		tries += 1
		await _breathe()
		if player.cell == goal or (beside and _dist(goal) == 1):
			if beside:
				await _face(DIRS.find(goal - player.cell))
			return over == ""
		var path := _path(goal, beside)
		if path.is_empty():
			return false
		var step: Vector2i = path[0]
		await _face(DIRS.find(step - player.cell))
		if DungeonMap.is_door(step) and not DungeonMap.open_doors.has(step):
			player._interact()
			await _wait(0.8)
			continue
		if DungeonMap.is_occupied(step):
			await _wait(0.3)
			continue
		await _command("forward")
	return false


func _face(facing: int) -> void:
	while over == "" and facing >= 0 and player.facing != facing:
		await _command("turn_left" if (facing - player.facing + 4) % 4 <= 2 else "turn_right")


func _command(kind: String) -> void:
	player.command(kind)
	await _tick()
	while player.tween != null and player.tween.is_running() and over == "":
		await _tick()


## One frame of the game: the clock, and whose blows took what.
func _tick() -> void:
	await process_frame
	var delta := 1.0 / 30.0
	clock += delta
	if clock > longest and over == "":
		over = "too long"
	if party.fight.in_fight:
		fought += delta
	if not party.minions.is_empty():
		minion_seconds += delta
	_count("minions" if not party.minions.is_empty() else "other")
	if party.members.any(func(m): return m.vow_broken):
		vow_out += delta
	_listen(delta)
	_watch_ambushes()


func _watch_ambushes() -> void:
	for m in party.members:
		mana_spent += maxf(0.0, last_mana.get(m.hero_index, m.mana) - m.mana)
		last_mana[m.hero_index] = m.mana
	var lost: int = taken.values().reduce(func(a, b): return a + b, 0)
	for a in DungeonMap.AMBUSHES:
		var state: String = DungeonMap.ambush_state(a)
		if state == "sprung" and not ambush_from.has(a.id):
			ambush_from[a.id] = [lost, clock, mana_spent]
		elif state == "done" and not ambush_log.has(a.id):
			var from: Array = ambush_from.get(a.id, [lost, clock, mana_spent])
			var most := 0.0
			for m in party.members:
				most += party.stats(m).max_hp
			ambush_log[a.id] = [snappedf((lost - from[0]) / most, 0.001), snappedf(clock - from[1], 0.1), snappedf(mana_spent - from[2], 0.1)]


func _listen(delta: float) -> void:
	quiet += delta
	var banter := get_first_node_in_group("banter")
	if banter == null:
		return
	if last_line != null and banter.said.size() < last_line:  # (A reload.)
		last_line = 0
	for line in banter.said.slice(0 if last_line == null else last_line):
		spoken += 1
		quietest = maxf(quietest, quiet)
		quiet = 0.0
		for m in party.members:
			if str(line).begins_with(m.name() + ":"):
				_add(said_by, m.class_id(), 1)
	last_line = banter.said.size()


func _count(who: String) -> void:
	for monster in get_nodes_in_group("monsters"):
		if not is_instance_valid(monster):
			continue
		var hp: int = maxi(0, monster.hp)
		var before: int = last_hp.get(monster.get_instance_id(), hp)
		if hp < before:
			_add(dealt, who, before - hp)
		last_hp[monster.get_instance_id()] = hp


func _wait(seconds: float) -> void:
	var until := clock + seconds
	while clock < until and over == "":
		await _tick()


# --- Fighting ----------------------------------------------------------------------------------------------------------------------

func _alive() -> Array:
	return get_nodes_in_group("monsters").filter(func(m): return is_instance_valid(m) and not m.dying and m.hp > 0)


func _seen() -> Array:
	return _alive().filter(func(m): return _dist(m.cell) <= 6 and DungeonMap.has_line_of_sight(m.cell, player.cell))


func _share() -> float:
	var hp := 0.0
	var most := 0.0
	for m in party.members:
		hp += maxi(0, m.hp)
		most += party.stats(m).max_hp
	return hp / most


## Called between any two things it does: fight whatever is there, then patch the party up.
func _breathe() -> void:
	await _tick()
	if over == "" and not _seen().is_empty():
		await _fight()
		if over == "":
			await _after_fight()


func _fight() -> void:
	var began := _share()
	var toughest := ""
	var top := -1
	var quiet := 0.0
	var idle := 0.0
	var until := clock + 240.0
	_song(true)
	while over == "" and clock < until:
		var seen := _seen()
		for m in seen:
			if m.max_hp() > top:
				top = m.max_hp()
				toughest = m.def.display_name
		if seen.is_empty():
			quiet += 1.0 / 30.0
			if quiet > 2.0:
				break
			await _tick()
			continue
		quiet = 0.0
		low = minf(low, _share())
		var near := seen.filter(func(m): return _dist(m.cell) == 1)
		if not near.is_empty():
			near.sort_custom(func(a, b): return a.hp < b.hp)
			var front: Vector2i = player.cell + DIRS[player.facing]
			var facing_one := near.filter(func(m): return m.cell == front)
			if facing_one.is_empty():
				await _face(DIRS.find(near[0].cell - player.cell))
			idle = 0.0
		else:
			var line := seen.filter(func(m): return m.cell.x == player.cell.x or m.cell.y == player.cell.y)
			if not line.is_empty():
				line.sort_custom(func(a, b): return _dist(a.cell) < _dist(b.cell))
				var d: Vector2i = line[0].cell - player.cell
				await _face(DIRS.find(Vector2i(signi(d.x), signi(d.y))))
			idle += 1.0 / 30.0
			var reach_me: bool = not line.is_empty() and line[0].def.ranged_range > 1
			if idle > (1.0 if reach_me else 4.0) and not party.is_webbed() and not party.is_grabbed():  # It is not coming: go to it.
				seen.sort_custom(func(a, b): return _dist(a.cell) < _dist(b.cell))
				var path := _path(seen[0].cell, true)
				if path.is_empty():
					if idle > 8.0:
						break  # (Behind a grate.)
				elif DungeonMap.is_door(path[0]) and not DungeonMap.open_doors.has(path[0]):
					break
				elif not DungeonMap.is_occupied(path[0]):
					await _face(DIRS.find(path[0] - player.cell))
					await _command("forward")
		if clock >= next_click and _one_action():
			next_click = clock + float(args.get("click", CLICK))
		await _tick()
	_song(false)
	if toughest != "":
		var e: Array = fight_log.get(toughest, [0.0, 0])
		fight_log[toughest] = [snappedf(e[0] + maxf(0.0, began - _share()), 0.001), e[1] + 1]


## One click: patch up whoever is worst off, else the first hero who is ready does their best thing.
func _one_action() -> bool:
	for m in party.members:
		if m.is_alive() and m.hp <= party.stats(m).max_hp * 0.35 and _drink(m):
			return true
	if _heal(0.55):
		return true
	var ahead = party._first_monster_ahead()
	for m in party.members:
		if not m.is_alive() or m.cooldown_left > 0.0:
			continue
		var did := false
		match m.class_id():
			"mage":
				did = _mage(m, ahead)
			"necromancer":
				did = _drain(m, ahead)
			"spellsword":
				did = _spellsword(m, ahead)
			"paladin":
				did = _paladin(m, ahead)
			"druid":
				did = _druid(m, ahead)
		if did or _use_hands(m, ahead):
			_count(m.class_id())
			return true
	return false


func _use_hands(m, ahead) -> bool:
	if ahead == null:
		return false
	for hand in [0, 1]:
		var act: int = party.action_for(m.slot, hand)
		var ok := false
		if act == party.Act.MELEE:
			ok = _dist(ahead.cell) == 1 and not (hand == 0 and m.hands[0] == null and m.hands[1] != null and party.action_for(m.slot, 1) == party.Act.MELEE)
		elif act == party.Act.STRUM:
			ok = _dist(ahead.cell) <= m.hands[hand].def.strum_reach
		elif act == party.Act.FIRE:
			ok = party.ammo_left(m, m.hands[hand].def.ammo) > 0
		elif act == party.Act.THROW:
			ok = not m.hands[hand].def.is_oil
		if ok:
			party.act(m.slot, hand)
			if m.cooldown_left > 0.0:
				return true
	return false


func _mage(m, ahead) -> bool:
	if ahead == null or _dist(ahead.cell) > 4:
		return false
	for hand in 2:
		var spells: Array = party.spells_in(m.slot, hand)
		for want in (["fireball", "magic_missile"] if ahead.hp >= 9 else ["magic_missile"]):
			for s in spells:
				if s.resource_path.get_file().get_basename() == want and party.can_afford(m.slot, s):
					return party.cast(m.slot, hand, s)
	return false


## In front: fire on the blade whenever it is bare and something is close enough to hit. Magic Missile (once he has it) while they come.
func _spellsword(m, ahead) -> bool:
	if ahead == null or _dist(ahead.cell) > 4:
		return false
	var missile := _ability(m, "magic_missile")
	if party.can_melee(m.slot) and _dist(ahead.cell) <= 1:
		var fire := _ability(m, "enchant_fire")
		return m.enchants.is_empty() and party.can_afford(m.slot, fire) and party.cast(m.slot, party.ABILITY_HAND, fire)
	var keep: int = party.spell_cost(m, _ability(m, "enchant_fire")) if party.can_melee(m.slot) else 0
	return missile != null and m.mana >= party.spell_cost(m, missile) + keep and party.cast(m.slot, party.ABILITY_HAND, missile)


## In front, a bear while there is something close to hit; at the back she keeps her mana for poultices.
func _druid(m, ahead) -> bool:
	if ahead == null or _dist(ahead.cell) > 1 or not party.can_melee(m.slot) or m.shape != null:
		return false
	var form := _ability(m, "%s_shape" % args.get("shape", "bear"))
	return party.can_afford(m.slot, form) and party.cast(m.slot, party.ABILITY_HAND, form)


## Judgement before a blow at the undead or the cursed; the rest is not worth his mana.
func _paladin(m, ahead) -> bool:
	if ahead == null or _dist(ahead.cell) > 1 or not party.can_melee(m.slot) or m.judge != null or not (ahead.def.undead or ahead.def.cursed):
		return false
	var spell := _ability(m, "judgement")
	return party.can_afford(m.slot, spell) and party.cast(m.slot, party.ABILITY_HAND, spell)


func _ability(m, id: String) -> Resource:
	for s in party.abilities_of(m):
		if s.resource_path.get_file().get_basename() == id:
			return s
	return null


## Life Drain, but he keeps enough mana for a body to raise while there is room for one.
func _drain(m, ahead) -> bool:
	if ahead == null or _dist(ahead.cell) > 4:
		return false
	var spell := _ability(m, "life_drain")
	var keep: int = party.spell_cost(m, _ability(m, "raise_dead")) if party.minions.is_empty() and ahead.def.leaves_corpse and ahead.def.tier < 3 else 0
	if m.mana < party.spell_cost(m, spell) + keep:
		return false
	return party.cast(m.slot, party.ABILITY_HAND, spell)


func _song(on: bool) -> void:
	for m in party.members:
		if m.is_alive() and m.class_id() == "bard":
			var song := _ability(m, "marching_song")
			if party.is_playing(m, song) != on and (not on or m.mana >= 3.0):
				party.cast(m.slot, party.ABILITY_HAND, song)


# --- Patching up -------------------------------------------------------------------------------------------------------------------

func _healer():
	for m in party.members:
		if m.is_alive() and m.def.role == "healer":
			if m.def.of_the_land:
				return {"m": m, "hand": party.ABILITY_HAND, "spell": load("res://data/spells/poultice.tres")}
			if m.def.keeps_vow:
				return {"m": m, "hand": party.ABILITY_HAND, "spell": load("res://data/spells/lay_on_hands.tres")}
			for hand in 2:
				for s in party.spells_in(m.slot, hand):
					if s.resource_path.ends_with("/heal.tres"):
						return {"m": m, "hand": hand, "spell": s}
	return null


## The healer heals whoever is worst off, if they are below this share.
func _heal(below: float) -> bool:
	var h = _healer()
	if h == null or h.m.cooldown_left > 0.0 or not party.can_afford(h.m.slot, h.spell) or party.uses_left(h.m, h.spell) == 0:
		return false
	var worst = null
	if h.spell.poultice_heal > 0:
		below = minf(0.9, below + 0.15)  # It works slowly, so it goes on sooner.
	for m in party.members:
		if m.is_alive() and (not m.def.no_holy_healing or not h.spell.holy) and m.poultice_left <= 0.0:
			var share: float = float(m.hp) / party.stats(m).max_hp
			if share < below:
				below = share
				worst = m
	if worst != null and h.m.shape != null:  # Paws bind nothing: she gives up the shape only when somebody badly needs it.
		return below < 0.4 and party.cast(h.m.slot, h.hand, load(party.CHANGE_BACK))
	return worst != null and party.cast(h.m.slot, h.hand, h.spell, worst.slot)


## The first stack in any pack or quick slot this test likes: [array, index], or [].
func _find(test: Callable) -> Array:
	for m in party.members:
		for row in [m.backpack, m.quick]:
			for i in row.size():
				if row[i] != null and test.call(row[i].def):
					return [row, i]
	return []


func _use_up(at: Array) -> void:
	at[0][at[1]].count -= 1
	if at[0][at[1]].count <= 0:
		at[0][at[1]] = null


func _drink(m) -> bool:
	if "potion" in m.def.refuses:
		return false
	var at := _find(func(d): return d.heal_amount > 0 and not d.is_food())
	if at.is_empty() or not party.use_item(m.slot, at[0][at[1]].def).used:
		return false
	_use_up(at)
	potions += 1
	return true


func _after_fight() -> void:
	await _raise()
	var fallen: Array = party.fallen()
	while not fallen.is_empty():
		var at := _find(func(d): return d.revive_percent > 0)
		if at.is_empty() or not party.revive(fallen[0].slot, at[0][at[1]].def).used:
			break
		_use_up(at)
		fallen = party.fallen()
	for m in party.members:
		if m.is_alive() and m.hp < party.stats(m).max_hp * 0.7 and m.food_left <= 0.0:
			var at := _find(func(d): return d.is_food() and not d.can_cook())
			if not at.is_empty() and party.use_item(m.slot, at[0][at[1]].def).used:
				_use_up(at)
	if party.held_lights().is_empty() and not party.flames_out:
		_new_light()
	var worst := 1.0
	for m in party.members:
		if m.is_alive():
			worst = minf(worst, float(m.hp) / party.stats(m).max_hp)
	if _share() < 0.4 and await _rest():
		return
	if _share() < 0.6 or worst < 0.4:  # Stand still while the healer's mana comes back: slow, and free, as it is for anybody.
		var began := clock
		while over == "" and clock - began < 150.0 and _seen().is_empty() and party.minions.is_empty():
			if _heal(0.75):
				await _wait(0.5)
			await _tick()
			if _share() > 0.75:
				break
		waited += clock - began


func _new_light() -> void:
	var at := _find(func(d): return d.is_light())
	if at.is_empty():
		return
	for m in party.members:
		if m.is_alive() and m.def.role == "healer":
			for hand in 2:
				if m.hands[hand] == null:
					m.hands[hand] = at[0][at[1]].take_one()
					if at[0][at[1]].count <= 0:
						at[0][at[1]] = null
					return


func _raise() -> void:
	for m in party.members:
		if not m.is_alive() or m.class_id() != "necromancer" or not party.minions.is_empty():
			continue
		var spell := _ability(m, "raise_dead")
		if m.mana < party.spell_cost(m, spell):
			return
		var best = null
		var most := 0
		for cell in dungeon.corpses.piles:
			var def = dungeon.corpses.corpse_at(cell)
			var path := _path(cell, true)
			if def != null and (not path.is_empty() or _dist(cell) == 1) and path.size() <= 8 and def.max_hp > most:
				best = cell
				most = def.max_hp
		if best == null:
			return
		if _dist(best) == 0:
			await _command("back")
		for step in _path(best, true):
			if not _seen().is_empty():
				return
			await _face(DIRS.find(step - player.cell))
			await _command("forward")
		if _dist(best) != 1:
			return
		await _face(DIRS.find(best - player.cell))
		await _wait(m.cooldown_left + 0.05)
		var def = dungeon.corpses.corpse_at(best)
		if def != null and party.cast(m.slot, party.ABILITY_HAND, spell):
			raised.append(def.display_name)
			for other in party.members:  # It takes the healer's place in the front row.
				if other.slot < 2 and other.def.role == "healer":
					party.swap_positions(other.slot, party.minions[0].slot)
					break


# --- Rest and levels ---------------------------------------------------------------------------------------------------------------

func _rest_if_worth_it() -> void:
	if over != "":
		return
	await _breathe()
	if _share() < 0.75 or party.members.any(func(m): return party.level_up_ready(m)):
		await _rest()


func _rest() -> bool:
	var at := _find(func(d): return d.makes_camp or d.opens_camp_zone)
	if at.is_empty() or over != "":
		return false
	await _wait(3.0)
	if party.camp_refusal() != "" or not camp.begin():
		return false
	_use_up(at)
	await _sit_by_the_fire()
	return true


## The camp has begun: take the levels, spend the points, rest to the end.
func _sit_by_the_fire() -> void:
	rests += 1
	camp.level_all()
	camp.skip_levels()
	for m in party.members:
		if m.points > 0:  # Three to the first key score, two to the second.
			var first: int = ceili(m.points * 0.6)
			party.allocate(m, {m.def.key_scores[0]: first, m.def.key_scores[1]: m.points - first})
	var until := clock + 60.0
	while camp.active and clock < until and over == "":
		if camp.screen.visible or camp.points_panel.visible:
			camp.screen.visible = false
			camp.points_panel.visible = false
		await _tick()
	if get_nodes_in_group("monsters").any(func(m): return m.intruder and not m.dying):  # Something broke it: fight.
		broken_rests += 1
		await _breathe()


# --- Loot --------------------------------------------------------------------------------------------------------------------------

func _pick_up(cell: Vector2i) -> void:
	for i in 12:
		var top = dungeon.item_at(cell)
		if top == null or over != "":
			return
		var stack = dungeon.take_item(cell)
		root.get_node("GameEvents").item_picked_up.emit(stack.def, stack.count)
		if party.return_to_origin(stack) != "":
			continue
		var got := false
		var order: Array = party.members.filter(func(m): return m.is_alive())
		if stack.def.type == ItemDef.Type.AMMO or stack.def.ammo != null or stack.def.holds_ammo != null:
			order.sort_custom(func(a, _b): return a.def.role == "sneak")
		for m in order:
			party.pack_into(m, stack)
			if stack.count <= 0:
				got = true
				break
		if not got:
			dungeon.place_item(cell, stack)
			return
		_dress()
		await _wait(0.2)


func _worth(m, def: Resource) -> float:
	var blow: Vector2i = load("res://scripts/quality.gd").scale(def.damage_min, def.damage_max, def)
	return (blow.x + blow.y) / 2.0 * (1.0 + 0.08 * def.attack_bonus) / (1.0 + def.wait_more)


## Where on this hero a helmet, a shield, a class item or a staff to poke with belongs, as [holder, index]; index -3 is one of the other places on the body, -2 the head, -1 the armour;
## empty: it stays in the pack. One hand in the party is always left free, for the next torch.
func _place_for(m, def: Resource) -> Array:
	if def.type == ItemDef.Type.HELMET:
		return [-2] if m.head == null or def.defence_bonus > m.head.def.defence_bonus else []
	if def.type == ItemDef.Type.ARMOUR:
		return [-1] if not def.gives.is_empty() and (m.armour == null or (m.armour.def.gives.is_empty() and def.defence_bonus >= m.armour.def.defence_bonus - 2)) else []
	if party.is_worn(def):  # Legs to rings: onto a bare place, or over something with less defence.
		if party.stats(m).max_mana <= 0 and ["mana_faster", "spell_more", "heal_more"].any(func(k): return def.gives.has(k)):
			return []  # (For somebody with magic.)
		var on = party.worn_there(m, def)
		return [-3] if on == null or def.defence_bonus > on.def.defence_bonus else []
	var own: bool = not def.gives.is_empty()
	if def.type != ItemDef.Type.SHIELD and not own and not (def.reach and m.def.role == "caster"):
		return []
	for hand in [1, 0]:
		var there = m.hands[hand]
		if there == null or not there.def.gives.is_empty() or party.grip_refusal(m, hand, def) != "":
			continue
		var same: bool = there.def.type == def.type and (there.def.ammo != null) == (def.ammo != null)
		if (same and (own or def.defence_bonus > there.def.defence_bonus)) or (def.type == ItemDef.Type.TALISMAN and there.def.type == ItemDef.Type.WEAPON):
			return [hand]
	var free := 0
	for other in party.members:
		if other.is_alive():
			free += other.hands.count(null)
	var hand: int = 1 if m.hands[1] == null else m.hands.find(null)
	if hand < 0 or free < 2 or def.ammo != null or party.grip_refusal(m, hand, def) != "" or m.hands.any(func(s): return s != null and (s.def.type == def.type or s.def.ammo != null)):
		return []
	return [hand]


## Better armour and weapons go on, as anybody would do it with the inventory open (the game is paused then).
func _dress() -> void:
	for m in party.members:
		if not m.is_alive():
			continue
		for owner in party.members:
			for i in owner.backpack.size():
				var stack = owner.backpack[i]
				if stack == null or not party.can_equip(m, stack.def):
					continue
				var def: Resource = stack.def
				var place := _place_for(m, def)
				if not place.is_empty():
					match place[0]:
						-3:
							owner.backpack[i] = party.worn_there(m, def)
							party.wear_at(m, party.worn_place(m, def), stack)
						-2:
							owner.backpack[i] = m.head
							m.head = stack
						-1:
							owner.backpack[i] = m.armour
							m.armour = stack
						_:
							owner.backpack[i] = m.hands[place[0]]
							m.hands[place[0]] = stack
					continue
				if def.type == ItemDef.Type.ARMOUR and (m.armour == null or (m.armour.def.gives.is_empty() and def.defence_bonus > m.armour.def.defence_bonus)):
					owner.backpack[i] = m.armour
					m.armour = stack
				elif def.type == ItemDef.Type.WEAPON and def.melee and def.ammo == null and m.def.role == "front" and party.grip_refusal(m, 0, def) == "":
					var now: float = _worth(m, m.hands[0].def) if m.hands[0] != null else (m.def.damage_min + m.def.damage_max) / 2.0
					if _worth(m, def) > now + 0.2:
						owner.backpack[i] = m.hands[0]
						m.hands[0] = stack
				elif def.type == ItemDef.Type.WEAPON and def.ammo != null and m.def.role == "sneak" and def.shot_damage_max > (m.hands[0].def.shot_damage_max if m.hands[0] != null else 0) and party.ammo_left(m, def.ammo) + _loose(def.ammo) > 0:
					for hand in 2:  # Both hands are the bow's (a blade beside it would be thrown instead).
						if m.hands[hand] != null and m.hands[hand].def.holds_ammo == null:
							var gone = m.hands[hand]
							m.hands[hand] = null
							party.pack_into(m, gone)
					m.hands[0] = stack
					owner.backpack[i] = null
	for m in party.members:  # Arrows go to whoever has the bow.
		if m.is_alive() and m.hands[0] != null and m.hands[0].def.ammo != null:
			for owner in party.members:
				for i in owner.backpack.size():
					var stack = owner.backpack[i]
					if owner != m and stack != null and stack.def == m.hands[0].def.ammo:
						party.pack_into(m, stack)
						if stack.count <= 0:
							owner.backpack[i] = null


func _loose(ammo: Resource) -> int:
	var n := 0
	for m in party.members:
		n += party.ammo_left(m, ammo)
	return n


# --- Walls that hide rooms ---------------------------------------------------------------------------------------------------------

## Room 7: the torch from room 2's sconce, carried to both bowls. (Short cut: it is not put in a hand on the way.)
func _light_braziers() -> void:
	place = "braziers"
	var bracket := Vector3i(19, 9, 2)
	if over != "" or dungeon.sconce_at(bracket) == DungeonMap.SCONCE_EMPTY or not await _go(Vector2i(19, 9)) or not await _go(Vector2i(19, 4)):
		return
	for side in [1, 3]:
		await _face(side)
		dungeon.ignite_brazier(player.cell + DIRS[side])
		await _wait(CLICK)
	await _wait(1.0)


## Room 4: both bowls snuffed and the runes touched. (Short cut: the party's lights are not put away for it.)
func _read_runes() -> void:
	place = "runes"
	for step in [[Vector2i(12, 18), 2], [Vector2i(14, 18), 0]]:
		if over != "" or not await _go(step[0]):
			return
		await _face(step[1])
		player.world_click()
		await _wait(CLICK)
	if await _go(Vector2i(13, 17)):
		await _face(0)
		dungeon._open_runes("room_4", true)
		await _wait(4.0)


func _touch_skull(stand: Vector2i, side: int) -> void:
	place = "skull door"
	if over != "" or not await _go(stand):
		return
	await _face(side)
	player._interact()
	await _wait(3.5)


func _bless_open(stand: Vector2i, side: int) -> void:
	place = "corrupted wall"
	var wall: Vector2i = stand + DIRS[side]
	for i in 6:
		if over != "" or not DungeonMap.is_wall(wall) or not await _go(stand):
			return
		await _face(side)
		var h = _healer()
		if h == null:
			return
		var bless: Resource = load("res://data/spells/%s.tres" % ("judgement" if h.m.def.keeps_vow else "reclaim" if h.hand == party.ABILITY_HAND else "bless"))
		if h.m.shape != null:
			party._change_back(h.m)
		if not party.can_afford(h.m.slot, bless):
			var began := clock
			while over == "" and _seen().is_empty() and not party.can_afford(h.m.slot, bless) and clock - began < 60.0:
				await _tick()
			waited += clock - began
		await _wait(h.m.cooldown_left + 0.05)
		party.cast(h.m.slot, h.hand, bless)
		await _wait(4.0)


func _smash(stand: Vector2i, side: int) -> void:
	place = "cracked wall"
	var wall: Vector2i = stand + DIRS[side]
	if over != "" or not DungeonMap.is_wall(wall) or not await _go(stand):
		return
	await _face(side)
	var at := _find(func(d): return d.breaks_walls)
	for m in party.members:
		if m.is_alive() and m.slot < 2 and m.hands[0] != null and m.hands[0].def.breaks_walls:
			await _wait(m.cooldown_left + 0.05)
			party.act(m.slot, 0)
		elif m.is_alive() and m.def.role == "front" and not at.is_empty():
			var was = m.hands[0]
			m.hands[0] = at[0][at[1]]
			at[0][at[1]] = null
			await _wait(m.cooldown_left + 0.05)
			party.act(m.slot, 0)
			at[0][at[1]] = m.hands[0]
			m.hands[0] = was
	await _wait(1.0)
