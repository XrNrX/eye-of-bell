extends Node3D
## Ambushes (7d; rules in docs/combat_design.md "Ambushes"): the node "Ambushes" in the dungeon (Dungeon.ambushes, group "ambushes").
## An ambush is DATA, an entry of the level's DungeonMap.AMBUSHES:
##   id         String, unique in the level
##   triggers   [Vector2i, ...]: a step onto one of these springs it, once armed
##   monsters   [{"cell": Vector2i, "def": MonsterDef path}, ...]: they appear at the burst (on the nearest free tile if theirs is taken)
##              A monster that lives in a wall (the giant hand) has its WALL tile as its cell. One with "beside" ("front", "left" or
##              "right") instead of a cell (the tentacles) comes up on that side of the party, or on another free side, or not at all.
##   wall       optional Vector2i: this wall bursts. A cracked wall (tile 6) breaks open for good; any other wall only throws stones.
##   armed_by   optional {"cell": Vector2i, "item": ItemDef path}: asleep until that item is taken off that tile. Without it, armed at once.
##   lock       optional: how the party is kept in until the monsters are dead.
##              "grab": in front of a giant hand it can neither step nor turn, even between two grabs (hand.gd `holds`).
##              "shut", with "area" (an id in the level's AREAS): every way out of the area shuts and takes the curse seal
##              (Dungeon.seal_area, never saved: `sync_locks` works it out from the living monsters and where the party stands).
##              Tentacles need none: they root the party by themselves.
##   clues      what gives it away, at least two, one of them for the dark (the format is the header of ambush_clues.gd; the level warns
##              in the log about an ambush without them)
##   text       optional: a line in the log at the burst
##   build_up   optional seconds, instead of the shared 1.8. 0: no build-up and no warning (the second half of a double tap).
##   snap       optional false: the party is not turned to face it
##   after      optional: the id of a fake-out. Asleep until that one has gone off, and then it springs with no build-up and no warning
##              (unless it gives a "build_up"): the second half of a double tap. Put its triggers a few tiles further on.
##   fake       optional: "skull", "bat" or "wall", with "at": a FAKE-OUT (fake_outs.gd has the format). The full build-up, sting and
##              shake, then nothing: no monsters, no XP and no clues. Once a level at most.
##   anytime    optional true: it springs in the middle of another fight too (the Gauntlet's; never on a real floor)
##
## Its STATE is one run flag, "ambush.<id>": "armed", "sprung" or "done" (DungeonMap.ambush_state), so it is saved with the flags. Its
## monsters carry the id (Monster.ambush, saved), and everything about a fight in progress is worked out from the living ones: a load
## needs nothing more, and there is no second scare.
##
## THE SEQUENCE: build-up (input held, lights sink, music fades, a scrape), burst (the wall, a sting, a shake, a flash, the monsters),
## snap (the party turned to face it), fight. A fake-out ends in relief instead: a line in the log and banter's "ambush_relief" (`fake`). A trigger stepped on in the middle of another fight does nothing: the ambush stays armed.
## Banter is told here and nowhere else: "ambush_warning", quiet from the build-up until the fight is over, "ambush_started", "ambush_over".

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const AmbushConfig := preload("res://scripts/ambush_config.gd")
const LightConfig := preload("res://scripts/light_config.gd")
const Settings := preload("res://scripts/settings.gd")
const Events := preload("res://scripts/game_events.gd")
const AmbushClues := preload("res://scripts/ambush_clues.gd")
const FakeOuts := preload("res://scripts/fake_outs.gd")
const WallDebris := preload("res://scripts/wall_debris.gd")

const NOWHERE := Vector2i(-1, -1)
const LOOK_EVERY := 0.2
const QUIET_AT_MOST := 12.0   # If the fight never starts, or the party walks away from it, banter does not stay quiet for ever.

var cfg: Resource = AmbushConfig.get_config()
var phase := ""        # "" (nothing), "build" or "snap": input is held in both.
var current := {}      # The entry being sprung.
var left := 0.0        # Seconds left of the phase.
var length := 0.0      # ...out of how many.
var warned := {}       # id -> true once banter has given its warning.
var quiet := false     # Banter is held quiet by us.
var _ending := false   # An ambush is beaten; the remark waits until the fight is over.
var _since := 0.0      # Seconds since the last burst (or the load).
var _look := 0.0
var clues: Node3D      # The marks they leave (ambush_clues.gd).
var fakes: Node3D      # The harmless bangs (fake_outs.gd).
var _relief := {}      # The fake-out whose relief is still to come...
var _relief_left := 0.0  # ...in this many seconds.
var _scrape_left := 0.0  # Seconds until the "scrape" clue may be heard again.
var _dimmed := []      # The lights we have turned down.
var _dim_tween: Tween
var _gloom := false


func _enter_tree() -> void:
	add_to_group("ambushes")


func _ready() -> void:
	var bus := get_node_or_null("/root/GameEvents")
	if bus != null:
		bus.party_moved.connect(_on_party_moved)
		bus.pile_changed.connect(_on_pile_changed)


## The marks in the level, once it is built, and a warning for an ambush that gives the player no fair chance.
func build_clues() -> void:
	clues = AmbushClues.new()
	clues.name = "Clues"
	add_child(clues)
	clues.build()
	for a in DungeonMap.AMBUSHES:
		var wrong: String = AmbushClues.problem(a)
		if wrong != "":
			push_warning(wrong)
	if DungeonMap.AMBUSHES.filter(func(a): return a.has("fake")).size() > 1:
		push_warning("more than one fake-out on a level: the trick only works once")
	fakes = FakeOuts.new()
	fakes.name = "FakeOuts"
	add_child(fakes)
	fakes.build()


func _exit_tree() -> void:
	if phase != "":
		_lights(1.0, 0.0)
		_set_gloom(0.0)
		get_tree().call_group("player", "hold_input", false)


## Is the build-up (or the snap) running? Input is ignored and saving refused.
func pending() -> bool:
	return phase != ""


func entry(id: String) -> Dictionary:
	for a in DungeonMap.AMBUSHES:
		if a.id == id:
			return a
	return {}


## The living monsters of a sprung ambush.
func living(id: String) -> Array:
	return get_tree().get_nodes_in_group("monsters").filter(func(m): return m.ambush == id and not m.dying and m.hp > 0 and not m.is_queued_for_deletion())


# --- What sets it off ---------------------------------------------------------------------------------------------------------------

func _live() -> bool:
	var dungeon := get_parent()
	return dungeon.settled and dungeon.populate and dungeon.level_serial == DungeonMap.level_serial


## The thing that arms one has been taken off its tile.
func _on_pile_changed(cell: Vector2i) -> void:
	if not _live():
		return
	for a in DungeonMap.AMBUSHES:
		if a.has("armed_by") and a.armed_by.cell == cell and DungeonMap.ambush_state(a) == "" \
				and not get_parent().pile_at(cell).any(func(s): return s.def.source_path() == a.armed_by.item):
			DungeonMap.set_flag("ambush." + a.id, "armed")


func _on_party_moved(cell: Vector2i) -> void:
	if not _live() or phase != "":
		return
	for a in DungeonMap.AMBUSHES:
		if DungeonMap.ambush_state(a) != "armed":
			continue
		if cell in a.triggers and (a.get("anytime", false) or not _in_fight()):
			spring(a.id)
			return
		if _build_up(a) > 0.0 and not warned.has(a.id) and not _in_fight() and a.triggers.any(func(t): return absi(t.x - cell.x) + absi(t.y - cell.y) <= cfg.warn_distance):
			warned[a.id] = true
			get_tree().call_group("banter", "event", "ambush_warning", {"fake": a.fake} if a.has("fake") else {})


func _build_up(a: Dictionary) -> float:
	return float(a.get("build_up", 0.0 if a.has("after") else cfg.build_up))


func _in_fight() -> bool:
	var party := get_tree().get_first_node_in_group("party")
	return party != null and party.fight.in_fight


## Set it off now, whatever its state (a step onto a trigger, or the test room's key).
func spring(id: String) -> void:
	var a := entry(id)
	if a.is_empty() or phase != "":
		return
	_relief = {}
	current = a
	length = _build_up(a)
	left = length
	_set_quiet(true)
	if length <= 0.0:
		_burst()
		return
	phase = "build"
	get_tree().call_group("player", "hold_input", true)
	var party := get_tree().get_first_node_in_group("party")
	get_tree().call_group("audio", "play_from", "ambush_scrape", party.side_of(_look_at(a)) if party != null else "front")
	get_tree().call_group("audio", "duck", cfg.music_out)
	_gloom = party != null and party.brightest_light() == null
	_lights(cfg.dim_to, cfg.dim_seconds)


# --- The sequence -------------------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_since += delta
	if phase != "":
		left -= delta
		if phase == "build":
			if _gloom:
				var t := clampf(1.0 - left / length, 0.0, 1.0)
				_set_gloom(sin(PI * t * (1 if Settings.reduce_flashing else cfg.gloom_pulses)) ** 2)
			if left <= 0.0:
				_burst()
		elif left <= 0.0:
			_release()
	if not _relief.is_empty():
		_relief_left -= delta
		if _relief_left <= 0.0:
			_relieve()
	_scrape_left -= delta
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		look()
		_scrape()


## The "scrape" clue: something moves in the stone while the party is close to an armed ambush, now and then, from its side.
func _scrape() -> void:
	if _scrape_left > 0.0 or not _live() or phase != "" or _in_fight():
		return
	var party := get_tree().get_first_node_in_group("party")
	if party == null or party.camping:
		return
	for a in DungeonMap.AMBUSHES:
		if DungeonMap.ambush_state(a) != "armed" or not a.get("clues", []).any(func(c): return c.kind == "scrape"):
			continue
		var from: Array = a.triggers + ([a.wall] if a.has("wall") else [])
		from = from.filter(func(t): return maxi(absi(t.x - DungeonMap.player_cell.x), absi(t.y - DungeonMap.player_cell.y)) <= cfg.scrape_reach)
		if not from.is_empty():
			_scrape_left = cfg.scrape_every
			get_tree().call_group("audio", "play_from", "ambush_scrape", party.side_of(from.back()), cfg.scrape_db)
			return


func _burst() -> void:
	var a := current
	if a.has("fake"):
		_bang(a)
		return
	DungeonMap.set_flag("ambush." + a.id, "sprung")
	_since = 0.0
	if a.has("wall") and not get_parent().break_wall(a.wall):  # (A cracked wall breaks as it would for a hammer.)
		_throw_stones(a.wall)
	for m in a.monsters:
		var def: Resource = load(m.def)
		var at: Vector2i = _beside(m.beside) if m.has("beside") else (m.cell if def.wall_monster else _free_tile(m.cell))
		if at == NOWHERE:
			continue
		var monster: Node = get_parent().spawn_monster(def, at)
		monster.ambush = a.id
		monster.rise_from_puddle()  # It reaches out, or comes up through the floor, if it has the frames for it.
	sync_locks()
	if a.get("text", "") != "":
		get_tree().call_group("hud", "show_message", a.text)
	get_tree().call_group("banter", "event", "ambush_started", {"warned": a.has("after") or warned.get(a.id, false)})
	_shock(a)


## A fake-out goes off: over at once, and what comes after it is awake.
func _bang(a: Dictionary) -> void:
	fakes.play(a)
	DungeonMap.set_flag("ambush." + a.id, "done")
	for b in DungeonMap.AMBUSHES:
		if b.get("after", "") == a.id and DungeonMap.ambush_state(b) == "":
			DungeonMap.set_flag("ambush." + b.id, "armed")
	_relief = a
	_relief_left = cfg.relief_delay
	_shock(a)


## Everybody breathes out. (Cut off if the real one springs first.)
func _relieve() -> void:
	var a := _relief
	_relief = {}
	get_tree().call_group("hud", "show_message", a.get("text", FakeOuts.TEXTS[a.fake]))
	get_tree().call_group("banter", "event", "ambush_relief", {"fake": a.fake})


## What every burst has, real or not: the sting, the shake, the flash, the lights and the music back, the party turned round.
func _shock(a: Dictionary) -> void:
	get_tree().call_group("audio", "play", "ambush_sting")
	get_tree().call_group("combat_feel", "shake_by", cfg.shake, cfg.shake_seconds)
	get_tree().call_group("ambush_overlay", "flash", cfg.flash_seconds)
	if phase == "build":
		_set_gloom(0.0)
		_lights(1.0, cfg.dim_back_seconds)
		get_tree().call_group("audio", "unduck", cfg.music_back)
	if a.get("snap", true):
		phase = "snap"
		left = cfg.snap_seconds
		get_tree().call_group("player", "hold_input", true)
		get_tree().call_group("player", "face_cell", _look_at(a), cfg.snap_seconds)
	else:
		_release()


func _release() -> void:
	phase = ""
	current = {}
	get_tree().call_group("player", "hold_input", false)


## What the party is turned to: the wall that burst, else the first monster.
func _look_at(a: Dictionary) -> Vector2i:
	if a.has("fake"):
		return FakeOuts.wall_of(a)
	if a.has("wall"):
		return a.wall
	for m in a.monsters:
		return m.cell if m.has("cell") else DungeonMap.player_cell + _side("front")
	return DungeonMap.player_cell


## The way to the party's front, left or right as it stands now.
func _side(side: String) -> Vector2i:
	var player := get_tree().get_first_node_in_group("player")
	return player.DIRS[(player.facing + {"front": 0, "left": 1, "behind": 2, "right": 3}[side]) % 4]


## The free tile on that side of the party, else on any other side, else NOWHERE.
func _beside(side: String) -> Vector2i:
	for s in [side, "front", "left", "right", "behind"]:
		var c: Vector2i = DungeonMap.player_cell + _side(s)
		if not (DungeonMap.is_blocked(c) or DungeonMap.is_occupied(c) or DungeonMap.is_brazier(c) or DungeonMap.is_altar(c) or DungeonMap.is_campfire(c) \
				or DungeonMap.is_door(c) or DungeonMap.is_stairs(c)):
			return c
	return NOWHERE


## The cracked wall's flying cubes, from a wall that stays where it is.
func _throw_stones(cell: Vector2i) -> void:
	var debris := Node3D.new()
	debris.set_script(WallDebris)
	get_parent().add_child(debris)
	var d := DungeonMap.cell_to_world(DungeonMap.player_cell) - DungeonMap.cell_to_world(cell)
	debris.start(cell, d.normalized(), get_parent()._wall_material)
	if DungeonMap.is_wall(cell):  # The wall still stands: the stones come off its face, not out of its middle, where nobody would see them.
		var out := d.normalized()
		var middle := DungeonMap.cell_to_world(cell)
		for cube in debris.cubes:
			var deep: float = (cube.position - middle).dot(out)
			cube.position += out * (DungeonMap.TILE_SIZE / 2.0 + 0.2 + deep * 0.1 - deep)
		for puff in debris.get_children().filter(func(c): return c is CPUParticles3D):
			puff.free()  # The dust is for a hole; this close it is only a grey square.
	get_tree().call_group("audio", "play", "rumble")


## This tile, or the nearest one nobody stands on (never the party's).
func _free_tile(cell: Vector2i) -> Vector2i:
	var queue := [cell]
	var seen := {cell: true}
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if not DungeonMap.is_blocked(c) and not DungeonMap.is_occupied(c) and c != DungeonMap.player_cell:
			return c
		for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)]:
			if not seen.has(c + d) and not DungeonMap.is_blocked(c + d):
				seen[c + d] = true
				queue.append(c + d)
	return cell


# --- The fight, and its end ---------------------------------------------------------------------------------------------------------

## Worked out from the living monsters, so it is the same after a load: an ambush with none left is beaten (60 XP, by
## GameEvents.ambush_survived), and banter is quiet until the fight is over.
func look() -> void:
	if not _live() or phase != "":
		return
	var fighting := false
	for a in DungeonMap.AMBUSHES:
		if DungeonMap.ambush_state(a) != "sprung":
			continue
		if living(a.id).is_empty():
			DungeonMap.set_flag("ambush." + a.id, "done")
			_ending = true
			Events.send(get_tree(), "ambush_survived", [a.id])
		else:
			fighting = true
	sync_locks()
	if clues != null:
		clues.sync()
		fakes.sync()
	var in_fight := _in_fight()
	_set_quiet((fighting and (in_fight or _since < QUIET_AT_MOST)) or (_ending and in_fight))
	if _ending and not fighting and not in_fight:
		_ending = false
		get_tree().call_group("banter", "event", "ambush_over", {})


## Shut and seal the room of every "shut" ambush whose monsters live while the party is in it (or in one of its doorways), and take our
## seal off all others. A party that slipped out through the doorway it was sprung in can open the door again and go back.
func sync_locks() -> void:
	for a in DungeonMap.AMBUSHES:
		if a.get("lock", "") != "shut":
			continue
		var owner_id: String = "ambush." + a.id
		var here := DungeonMap.player_cell
		var shut: bool = DungeonMap.ambush_state(a) == "sprung" and not living(a.id).is_empty() \
				and (DungeonMap.area_has(a.area, here) or here in DungeonMap.area_exits(a.area))
		if shut == DungeonMap.seals.get(a.area, {}).has(owner_id):
			continue
		if shut:
			get_parent().seal_area(a.area, owner_id, false)
		else:
			get_parent().unseal_area(a.area, owner_id)


func _set_quiet(on: bool) -> void:
	if on != quiet:
		quiet = on
		get_tree().call_group("banter", "set_quiet", "ambush", on)


## Ready to spring again (the test room only).
func rearm(id: String) -> void:
	if entry(id).has("after"):  # (Asleep again, until its fake-out has gone off.)
		DungeonMap.flags.erase("ambush." + id)
	else:
		DungeonMap.set_flag("ambush." + id, "armed")
	warned.erase(id)


# --- Light --------------------------------------------------------------------------------------------------------------------------

## The party's light and every fixed one within reach go to this share of themselves (party_light.gd and torch.gd have `dim`).
func _lights(to: float, seconds: float) -> void:
	if to < 1.0:
		_dimmed = get_tree().get_nodes_in_group("sprite_lights").filter(func(l):
			if not "dim" in l:
				return false
			var at := Vector2i(roundi(l.global_position.x / DungeonMap.TILE_SIZE), roundi(l.global_position.z / DungeonMap.TILE_SIZE))
			var d := (at - DungeonMap.player_cell).abs()
			return l.is_in_group("party_light") or maxi(d.x, d.y) <= cfg.dim_reach)
	if _dim_tween != null:
		_dim_tween.kill()
	var set_all := func(v: float):
		for l in _dimmed:
			if is_instance_valid(l):  # (A torch taken or snuffed meanwhile.)
				l.dim = v
	if seconds <= 0.0:
		set_all.call(to)
		return
	_dim_tween = create_tween()
	_dim_tween.tween_method(set_all, 1.0 if to < 1.0 else cfg.dim_to, to, seconds)


## How far the ambient has gone over to green (0 to 1).
func _set_gloom(amount: float) -> void:
	if not is_inside_tree():
		return
	var world := get_world_3d()
	if world == null or world.environment == null:
		return
	var light: Resource = LightConfig.get_config()
	world.environment.ambient_light_color = light.ambient_color.lerp(cfg.gloom_color, amount)
