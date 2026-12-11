extends SceneTree
## Records the website's "See it move" animation: a scripted tour of the test room, one PNG (640x360) a game frame at 20 fps.
## Run it through tools/showcase/make_showcase.py, which sets SHOWCASE_FRAMES and turns the frames into showcase.webp.
## Staged: monsters are placed (some weakened or held still), mana is refilled and items are handed to the heroes.
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const ItemStack := preload("res://scripts/item_stack.gd")
const Settings := preload("res://scripts/settings.gd")
var n := 0
var recording := false
var player: Node
var party: Node
var dungeon: Node
var H := {}
var focus := {}
var spells := {}
var marks := []
var out_dir := ""  # SHOWCASE_FRAMES: where the frames go.

func _cap() -> void:
	if not recording or n >= 1500:
		return
	var img := root.get_texture().get_image()
	img.resize(640, 360, Image.INTERPOLATE_NEAREST)
	img.save_png(out_dir.path_join("f%04d.png" % n))
	n += 1

func mark(what: String) -> void:
	marks.append("%s@%d" % [what, n])

func wait(s: float) -> void:
	await create_timer(s).timeout

func item(name: String) -> Resource:
	return load("res://data/items/%s.tres" % name)

func refill() -> void:
	for m in party.members:
		m.mana = float(m.def.max_mana)

func cast(who: String, spell: String, target := -1) -> bool:
	var m = H[who]
	var waited := 0.0
	while m.cooldown_left > 0.0 and waited < 3.0:
		await wait(0.1)
		waited += 0.1
	if m.mana < spells[spell].mana_cost:
		m.mana = float(m.def.max_mana)
	var ok: bool = party.cast(m.slot, focus[who], spells[spell], target)
	mark("%s %s %s" % [who, spell, ok])
	return ok

func swing(who: String) -> void:
	var m = H[who]
	if not m.is_alive() or m.cooldown_left > 0.0:
		return
	for h in 2:
		if m.hands[h] and not m.hands[h].def.is_light() and h != focus.get(who, -1):
			party.act(m.slot, h)
			return

func ahead(k: int) -> Vector2i:
	return player.cell + player.DIRS[player.facing] * k

func spawn(kind: String, cell: Vector2i, hp := 0, frozen := false) -> Node:
	var m: Node = dungeon.spawn_monster(load("res://data/monsters/%s.tres" % kind), cell)
	if hp > 0:
		m.hp = hp
	if frozen:
		m.move_wait = 999.0
	return m

func alive(m) -> bool:
	return is_instance_valid(m) and m.hp > 0

func finish(m) -> void:
	if alive(m):
		m.take_hit({"hit": true, "damage": 99, "crit": false, "by": H["fighter"].hero_index})

func _init() -> void:
	out_dir = OS.get_environment("SHOWCASE_FRAMES")
	if out_dir == "":
		print("SHOWCASE_FRAMES is not set: run tools/showcase/make_showcase.py")
		quit(1)
		return
	Settings.path = "user://show_rec.cfg"
	Settings.mark_hint("intro_played")
	await process_frame
	Settings.show_hints = false
	Settings.fullscreen = false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DungeonMap.use_level(DungeonMap.TEST_ROOM_PATH)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await wait(1.0)
	party = get_first_node_in_group("party")
	dungeon = get_first_node_in_group("dungeon")
	player = get_first_node_in_group("player")
	dungeon.clear_monsters()
	var hud: Node = get_first_node_in_group("hud")
	for m in party.members:
		H[m.class_id()] = m
		for h in 2:
			if m.hands[h] and m.hands[h].def.spells.size() > 0:
				focus[m.class_id()] = h
				for sp in m.hands[h].def.spells:
					spells[sp.display_name] = sp
	var fighter = H["fighter"]
	var thief = H["thief"]
	var mage = H["mage"]
	var cleric = H["cleric"]
	fighter.hands[0] = ItemStack.wrap(item("long_sword"))
	load("res://scripts/combat_rules.gd").seed_rng(7)
	# ---------------- A: a fight in the hall ----------------
	player.restore(Vector2i(6, 13), 3)
	await wait(0.4)
	hud.lines.clear()
	hud.show_message("The party goes down into the dark.")
	process_frame.connect(_cap)
	recording = true
	await wait(0.3)
	player.command("forward")
	await wait(0.35)
	player.command("forward")
	await wait(0.35)
	await cast("cleric", "Bless")
	await wait(0.4)
	await cast("mage", "Shield", fighter.slot)
	await wait(0.3)
	var side := Vector2i(0, 1)
	var guard := spawn("skeleton_guard", ahead(4), 16)
	await wait(0.4)
	await cast("mage", "Magic Missile")
	var t := 0.0
	while alive(guard) and guard.cell != ahead(1) and t < 6.0:
		await wait(0.1)
		t += 0.1
	if alive(guard):
		refill()
		await cast("mage", "Hold Monster")
		if alive(guard) and not guard.has_status("held"):
			guard.add_status(load("res://data/statuses/held.tres"), 5.0, mage.hero_index)
		t = 0.0
		while alive(guard) and t < 3.0:
			swing("fighter")
			swing("thief")
			await wait(0.2)
			t += 0.2
		finish(guard)
	mark("guard down")
	await wait(0.6)
	var slime := spawn("slime_acid", ahead(3), 14, true)
	var skel := spawn("skeleton", ahead(3) - side, 10, true)
	await wait(0.9)
	refill()
	mage.cooldown_left = 0.0
	await cast("mage", "Fireball")
	mark("hp after fireball %d %d" % [slime.hp if alive(slime) else 0, skel.hp if alive(skel) else 0])
	await wait(0.9)
	if alive(slime):
		slime.move_wait = 0.0
	if alive(skel):
		skel.move_wait = 0.0
	t = 0.0
	while (alive(slime) or alive(skel)) and t <= 7.4:
		swing("fighter")
		swing("thief")
		await wait(0.2)
		t += 0.2
	finish(slime)
	finish(skel)
	mark("hall clear")
	await wait(0.9)
	# ---------------- B: healing and food ----------------
	if fighter.hp > fighter.def.max_hp - 8:
		party.hurt(fighter, 9, "monster", false)
	if thief.hp > thief.def.max_hp - 6:
		party.hurt(thief, 7, "monster", false)
	if mage.hp > mage.def.max_hp - 5:
		party.hurt(mage, 6, "monster", false)
	await wait(0.4)
	refill()
	await cast("cleric", "Heal", fighter.slot)
	await wait(0.9)
	party.eat(thief.slot, item("dried_meat"))
	await wait(0.7)
	party.use_item(mage.slot, item("healing_potion"))
	mark("fed")
	await wait(1.4)
	# ---------------- C: walls ----------------
	player.restore(Vector2i(16, 4), 0)
	fighter.hands[0] = ItemStack.wrap(item("war_hammer"))
	await wait(0.4)
	player.command("forward")
	await wait(0.35)
	player.command("forward")
	await wait(0.5)
	fighter.cooldown_left = 0.0
	party.act(fighter.slot, 0)
	mark("hammer")
	await wait(2.4)
	player.command("strafe_right")
	await wait(0.35)
	player.command("strafe_right")
	await wait(0.5)
	refill()
	await cast("cleric", "Bless")
	mark("purify")
	await wait(4.0)
	# ---------------- C2: Chain Lightning ----------------
	player.restore(Vector2i(20, 14), 3)
	dungeon.clear_monsters()
	await wait(0.4)
	var right := Vector2i(0, 1)
	var struck := [spawn("skeleton_guard", ahead(2), 3, true), spawn("skeleton", ahead(3) - right, 3, true), spawn("skeleton", ahead(3) + right, 3, true)]
	await wait(1.0)
	refill()
	mage.cooldown_left = 0.0
	await cast("mage", "Chain Lightning")
	await wait(2.4)
	for m3 in struck:
		finish(m3)
	await wait(0.3)
	# ---------------- D: a trap, a death, a resurrection ----------------
	player.restore(Vector2i(22, 13), 3)
	fighter.hands[0] = ItemStack.wrap(item("long_sword"))
	await wait(0.5)
	var cursor: Node = get_first_node_in_group("cursor")
	cursor.hold(item("bear_trap"))
	party.set_trap_from_cursor(cursor)
	await wait(1.1)
	var last := spawn("skeleton", ahead(3), 12)
	t = 0.0
	while alive(last) and last.cell != ahead(1) and t < 5.0:
		await wait(0.1)
		t += 0.1
	mark("snap")
	await wait(0.5)
	party.hurt(cleric, 99, "monster")
	t = 0.0
	while alive(last) and t < 2.5:
		swing("fighter")
		swing("thief")
		await wait(0.2)
		t += 0.2
	finish(last)
	await wait(0.9)
	party.revive(cleric.slot, item("scroll_resurrection"))
	mark("revive")
	await wait(3.0)
	# ---------------- E: the slime swarm (three slimes gather and merge into a Megaslimezoid, which splits when it dies) ----------------
	dungeon.clear_monsters()
	party.god_mode = true
	refill()
	player.restore(Vector2i(29, 46), 0)
	await wait(0.8)
	var swarm: Array = [spawn("swarm_slime", Vector2i(27, 43)), spawn("swarm_slime", Vector2i(31, 43)), spawn("swarm_slime", Vector2i(29, 42))]
	var big: Node = null
	t = 0.0
	while big == null and t < 12.0:
		await wait(0.1)
		t += 0.1
		for m in get_nodes_in_group("monsters"):
			if is_instance_valid(m) and m.def.resource_path.ends_with("swarm_megaslimezoid.tres"):
				big = m
	mark("merged")
	await wait(1.6)
	if big != null:
		t = 0.0
		while alive(big) and t < 2.5:
			swing("fighter")
			swing("thief")
			await wait(0.2)
			t += 0.2
		await cast("mage", "Fireball")
		await wait(0.4)
		finish(big)
		mark("split")
	await wait(2.2)
	await cast("mage", "Chain Lightning")
	await wait(1.4)
	await cast("mage", "Fireball")
	await wait(3.0)
	recording = false
	print("frames ", n, " ", marks)
	for line in hud.lines:
		if "Fireball" in line.text or "Lightning" in line.text:
			print("LINE ", line.text)
	quit()
