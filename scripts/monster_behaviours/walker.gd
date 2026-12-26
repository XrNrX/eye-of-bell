extends "res://scripts/monster_behaviour.gd"
## The walker (Foundations step 10): what every monster is unless its MonsterDef.behaviour says otherwise. It moves on its own clock
## (MonsterDef.step_interval; nothing the party does resets it): if the party is within sight_range tiles with a clear line it chases,
## otherwise it wanders, never diagonally. In reach of the party it stops moving and attacks every attack_interval seconds.
## Pacing (all on the MonsterDef): a reaction_delay before it follows a party that stepped out of reach, an arrival_recovery after it
## steps up before its wind-up starts, and flanking only after flank_after seconds held back, one monster at a time
## (data/monster_ai.tres). A MonsterDef may also give it a ranged attack, a web, a tentacle grab or a shout: see those groups there.

const DungeonMap := preload("res://scripts/dungeon_map.gd")
const MonsterBolt := preload("res://scripts/monster_bolt.gd")

const DIRS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0),
]

## The monsters allowed to go round to another side of the party right now (at most max_flankers).
static var _passes: Array = []

var held_back := 0.0       # Seconds it has been queued behind a monster already at the party (flank_after unlocks a pass).
var shout_wait := 0.0      # Seconds until it may shout again (MonsterDef.shout_range).
var web_wait := 0.0        # Seconds until it may spit another web (MonsterDef.web_range).
var grab_wait := 0.0       # Seconds until it may grab again (MonsterDef.grab_range).
var grip_damage := 0       # Damage the party has done to it since it took hold (MonsterDef.grab_break_damage).
var _was_in_reach := false
var _queued := false       # Its last move found it held back (see _chase_dir).


func tick(delta: float) -> void:
	web_wait = maxf(0.0, web_wait - delta)
	grab_wait = maxf(0.0, grab_wait - delta)
	if mon.gripping and (mon._status_flag("stops_attacking") or mon._status_flag("stops_moving")):  # Held (Hold Monster, a trap): the grip goes slack.
		mon.get_tree().call_group("party", "release_grab", "slack")
	shout_wait = maxf(0.0, shout_wait - delta)
	# The party slipped out of reach: a beat before it follows. This only ever pushes the next move later.
	var in_reach := can_strike()
	if _was_in_reach and not in_reach:
		mon.move_wait = maxf(mon.move_wait, def.reaction_delay)
	held_back = held_back + delta if _queued else 0.0
	if mon.is_merging:
		return  # (Part of a merge that happens at the end of this frame: no step, no blow.)
	if not mon._status_flag("stops_moving"):  # Held: the move clock pauses.
		mon.move_wait -= delta / mon._status_scale("move_time_scale")
		if mon.move_wait <= 0.0:
			mon.move_wait = def.step_interval
			turn()
			if mon.dying:
				return  # (A swarm slime that merged on its turn is gone.)
	_was_in_reach = can_strike()
	_fight(delta)


## Hurt it enough and the tentacles let go (MonsterDef.grab_break_damage).
func struck(damage: int) -> void:
	if not mon.gripping:
		return
	grip_damage += damage
	if def.grab_break_damage > 0 and grip_damage >= def.grab_break_damage:
		mon.get_tree().call_group("party", "release_grab", "broken")


## Its tentacles go limp with it.
func died() -> void:
	if mon.gripping:
		mon.get_tree().call_group("party", "release_grab", "dead")


## Gone from the level: another may have its flank pass.
func left() -> void:
	_drop_pass()


# --------------------------------------------------------------------------
# Attacks
# --------------------------------------------------------------------------

## Can it attack the party now: standing next to it, or (a caster, MonsterDef.ranged_range above 1) on the same row or column within range
## with a clear line. A monster that can strike stops moving and fights.
func can_strike() -> bool:
	if mon._next_to_player():
		return true
	if def.ranged_range <= 1:
		return false
	var d := DungeonMap.player_cell - cell
	if d.x != 0 and d.y != 0:
		return false
	return absi(d.x) + absi(d.y) <= def.ranged_range and DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell)


## Attack while next to the party. Never while a step is animating or during the arrival recovery after one, so it can't step
## up and strike in the same moment; the wind-up (MonsterDef.wind_up) is held until both are over. A status that stops attacks
## (held) pauses the attack clock where it is and cancels a swing in progress.
func _fight(delta: float) -> void:
	if mon._status_flag("stops_attacking"):
		if mon._swinging:
			mon._swinging = false
			mon._one_shot = PackedInt32Array()
			mon.attack_cooldown = maxf(mon.attack_cooldown, mon._hit_delay())  # The swing starts again from the top when it is free.
		return
	var in_reach := can_strike()
	if in_reach and not mon._walking and mon.recovery_left <= 0.0:
		mon.attack_cooldown -= delta / mon._status_scale("attack_time_scale")
		# The swing starts early enough that its impact frame appears just as the blow lands (see _begin_swing).
		if not mon._swinging and mon.attack_cooldown <= mon._hit_delay():
			_begin_swing()
		if mon.attack_cooldown <= 0.0:
			_attack()
		return
	if not in_reach:
		mon._swinging = false  # The party moved away: no blow comes of it.
		mon.recovery_left = 0.0
	elif not mon._walking:
		mon.recovery_left -= delta
	mon.attack_cooldown = maxf(mon.attack_cooldown, def.attack_interval * def.wind_up)


## Start the attack animation, so that its impact frame is on screen the moment the damage, the red flash and the
## screen shake arrive (_attack): the blow comes `_hit_delay()` seconds after this. The rhythm of attacks is unchanged
## (attack_interval), only the animation leads it; a monster that was late to begin waits for the impact frame.
func _begin_swing() -> void:
	mon._swinging = true
	mon.attack_cooldown = maxf(mon.attack_cooldown, mon._hit_delay())
	if not def.attack_frames.is_empty():
		mon._play(def.attack_frames, def.attack_fps)


## The blow lands: sound, damage and everything that follows (flash, shake, jolt) happen here, together, on the impact frame.
func _attack() -> void:
	mon.attack_cooldown = def.attack_interval
	mon._swinging = false
	mon.blows_struck += 1
	if def.ranged_range > 0:
		_cast()
		return
	mon.get_tree().call_group("party", "cue_attack_from", mon)
	mon.get_tree().call_group("party", "take_hit_from", mon)


## A caster's attack: a bolt leaves now (a picture flying to the party and the cast sound) and does its damage when it arrives. A caster
## that dies before it arrives takes the bolt with it.
func _cast() -> void:
	var d := DungeonMap.player_cell - cell
	var tiles := maxi(1, absi(d.x) + absi(d.y))
	var travel: float = tiles * def.ranged_seconds_per_tile
	if def.cast_sound != "":
		mon.get_tree().call_group("audio", "play", def.cast_sound)
	if def.bolt_effect != "" and mon.is_inside_tree():
		var bolt := MonsterBolt.new()
		mon.get_parent().add_child(bolt)
		var start: Vector3 = (mon.sprite.global_position if mon.sprite != null else mon.global_position) + Vector3(0, 0.15, 0)
		var toward := Vector3(-d.x, 0.0, -d.y) * 0.4  # (Stops a little short of the camera.)
		bolt.launch(def.bolt_effect, start, DungeonMap.cell_to_world(DungeonMap.player_cell) + Vector3(0, 1.0, 0) + toward, travel)
	mon.get_tree().create_timer(travel).timeout.connect(_bolt_lands)


## The bolt arrives: the hit, with everything that follows from it (sound, flash, shake), exactly as a blow landing.
func _bolt_lands() -> void:
	if mon.dying or not mon.is_inside_tree():
		return
	mon.get_tree().call_group("party", "cue_attack_from", mon)
	mon.get_tree().call_group("party", "take_hit_from", mon)


# --------------------------------------------------------------------------
# A shout, a web and a tentacle grab (MonsterDef groups of those names): instead of a step, when one is ready
# --------------------------------------------------------------------------

## A shout is ready and the party is in earshot but not yet at its side, and he is squarely in line with it (the same row or column, a clear line: he
## roars AT the party, never from a diagonal or round a corner) (not held, not stopped).
func _can_shout(distance: int) -> bool:
	if def.shout_range <= 0 or shout_wait > 0.0 or mon._walking or mon.dying or distance < 2 or distance > def.shout_range:
		return false
	var d := DungeonMap.player_cell - cell
	if (d.x != 0 and d.y != 0) or not DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell):
		return false
	return not (mon._status_flag("stops_attacking") or mon._status_flag("stops_moving"))


## Stand and bellow: the shout animation (rearing back, then the roar held), the sound starting with the rearing (its own breath in leads to the bellow),
## and from the roar frame the shake and the speed lines for as long as the roar lasts. It deals no damage.
func _begin_shout() -> void:
	shout_wait = def.shout_interval
	if def.shout_sound != "":
		mon.get_tree().call_group("audio", "play", def.shout_sound)
	var delay: float = def.shout_seconds  # Until the roar itself; the animation (if any) leads it, as an attack's does.
	var total: float = def.shout_seconds
	if not def.shout_frames.is_empty():
		mon._play(def.shout_frames, def.shout_fps)
		var hit: int = def.shout_hit_frame if def.shout_hit_frame >= 0 else def.shout_frames.size() / 2
		delay = float(clampi(hit, 0, def.shout_frames.size() - 1)) / maxf(def.shout_fps, 0.01)
		total = float(def.shout_frames.size()) / maxf(def.shout_fps, 0.01)
	mon.move_wait = maxf(mon.move_wait, total + 0.4)
	mon.get_tree().create_timer(delay).timeout.connect(_shout)


func _shout() -> void:
	if mon.dying or not mon.is_inside_tree():
		return
	var seconds := shout_roar_seconds()
	mon.get_tree().call_group("combat_feel", "shake_by", def.shout_shake, seconds)
	mon.get_tree().call_group("shout_overlay", "play", seconds)


## How long the roar itself lasts: the frames from the roar frame on (`shout_roar_frames`) at `shout_fps`, else 0.9 s.
func shout_roar_seconds() -> float:
	if def.shout_roar_frames > 0:
		return float(def.shout_roar_frames) / maxf(def.shout_fps, 0.01)
	return 0.9


## May it spit a web now (MonsterDef.web_range): a web ready, the party 2 to web_range tiles away on its row or column with a clear line, not already
## stuck in one, and nothing holding the monster still or stopping its attacks.
func _can_web() -> bool:
	if def.web_range <= 1 or web_wait > 0.0 or mon._walking or mon.dying:
		return false
	if mon._status_flag("stops_attacking") or mon._status_flag("stops_moving"):
		return false
	var party := mon.get_tree().get_first_node_in_group("party")
	if party != null and party.has_method("is_webbed") and party.is_webbed():
		return false
	var d := DungeonMap.player_cell - cell
	if d.x != 0 and d.y != 0:
		return false
	var tiles := absi(d.x) + absi(d.y)
	return tiles >= 2 and tiles <= def.web_range and DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell)


## Start a web: the attack animation, and the web leaves on its impact frame (_spit_web). It does not step meanwhile.
func _begin_web() -> void:
	web_wait = def.web_interval
	if not def.attack_frames.is_empty():
		mon._play(def.attack_frames, def.attack_fps)
	var delay: float = mon._hit_delay()
	mon.move_wait = maxf(mon.move_wait, delay + 0.5)
	mon.get_tree().create_timer(delay).timeout.connect(_spit_web)


## The web leaves the monster for the party, if the line is still clear (a party that stepped out of line, or a monster that died, spits nothing).
func _spit_web() -> void:
	if mon.dying or not mon.is_inside_tree():
		return
	var d := DungeonMap.player_cell - cell
	if (d.x != 0 and d.y != 0) or not DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell):
		return
	var tiles := maxi(1, absi(d.x) + absi(d.y))
	var travel: float = tiles * def.web_seconds_per_tile
	if def.web_sound != "":
		mon.get_tree().call_group("audio", "play", def.web_sound)
	if def.web_effect != "" and is_instance_valid(mon.get_parent()):
		var bolt := MonsterBolt.new()
		mon.get_parent().add_child(bolt)
		var start: Vector3 = (mon.sprite.global_position if mon.sprite != null else mon.global_position) + Vector3(0, 0.15, 0)
		var toward := Vector3(-d.x, 0.0, -d.y) * 0.4
		bolt.launch(def.web_effect, start, DungeonMap.cell_to_world(DungeonMap.player_cell) + Vector3(0, 1.0, 0) + toward, travel, Color(1.0, 1.0, 1.05), Color(0.75, 0.8, 0.95), 0.6)
	mon.get_tree().create_timer(travel).timeout.connect(_web_lands)


## The web arrives (a monster that died while it flew takes it with it): the party is stuck.
func _web_lands() -> void:
	if mon.dying or not mon.is_inside_tree():
		return
	mon.get_tree().call_group("party", "web_party", mon)


## May it grab now (MonsterDef.grab_range): a grab ready, the party 2 to grab_range tiles away on its row or column with a clear line and every tile
## between free to be dragged over, the party not already held or webbed, and nothing holding the monster still or stopping its attacks.
func _can_grab() -> bool:
	if def.grab_range <= 1 or grab_wait > 0.0 or mon._walking or mon.dying or mon.gripping:
		return false
	if mon._status_flag("stops_attacking") or mon._status_flag("stops_moving"):
		return false
	var party := mon.get_tree().get_first_node_in_group("party")
	if party != null and party.has_method("is_grabbed") and (party.is_grabbed() or party.is_webbed() or party.camping):
		return false
	return _grab_line_clear()


## The party in line 2 to grab_range tiles away, in sight, and every tile from the party to the one in front of the monster one it could be dragged onto.
func _grab_line_clear() -> bool:
	var d := DungeonMap.player_cell - cell
	if d.x != 0 and d.y != 0:
		return false
	var tiles := absi(d.x) + absi(d.y)
	if tiles < 2 or tiles > def.grab_range or not DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell):
		return false
	var step := Vector2i(signi(d.x), signi(d.y))
	for i in range(1, tiles):
		var c := cell + step * i
		if DungeonMap.is_blocked(c) or DungeonMap.is_occupied(c) or DungeonMap.is_sealed(c) or DungeonMap.is_brazier(c) \
				or DungeonMap.is_altar(c) or DungeonMap.is_campfire(c):
			return false
	return true


## Start a grab: the grab animation (else the attack's), and the tentacles take hold on its grab frame (_grab_lands). It does not step meanwhile.
func _begin_grab() -> void:
	grab_wait = def.grab_interval
	if def.grab_sound != "":
		mon.get_tree().call_group("audio", "play", def.grab_sound)
	var frames: PackedInt32Array = def.grab_frames if not def.grab_frames.is_empty() else def.attack_frames
	var fps: float = def.grab_fps if not def.grab_frames.is_empty() else def.attack_fps
	var delay: float = mon._hit_delay()
	var total := delay
	if not frames.is_empty():
		mon._play(frames, fps)
		if not def.grab_frames.is_empty():
			var hit: int = def.grab_hit_frame if def.grab_hit_frame >= 0 else frames.size() / 2
			delay = float(clampi(hit, 0, frames.size() - 1)) / maxf(fps, 0.01)
		total = float(frames.size()) / maxf(fps, 0.01)
	mon.move_wait = maxf(mon.move_wait, total + 0.4)
	mon.get_tree().create_timer(delay).timeout.connect(_grab_lands)


## The tentacles reach the party, if it is still in line with nothing in the way (a party that stepped aside, or a monster that died or was held,
## grabs nobody): the party is dragged to the tile in front of the monster and held (Party.grab_party).
func _grab_lands() -> void:
	if mon.dying or not mon.is_inside_tree() or mon._status_flag("stops_attacking") or mon._status_flag("stops_moving"):
		return
	if not _grab_line_clear():
		return
	var d := DungeonMap.player_cell - cell
	var party := mon.get_tree().get_first_node_in_group("party")
	if party != null and party.has_method("grab_party") and party.grab_party(mon, cell + Vector2i(signi(d.x), signi(d.y))):
		mon.gripping = true
		grip_damage = 0


# --------------------------------------------------------------------------
# Moving
# --------------------------------------------------------------------------

## One move, on the monster's own clock (tick): hold position next to the party, chase if it's close and visible,
## else wander.
func turn() -> void:
	_queued = false
	if mon._status_flag("flees"):  # A polymorphed chicken: it only runs.
		_flee()
		return
	if mon._repelled_at(cell) and _back_away():  # The holy light: it will not stay at the party's side (cornered, it fights).
		return
	var swarm: Node = mon.get_tree().get_first_node_in_group("slime_swarm") if def.merge_into != "" else null
	if can_strike():
		mon.get_tree().call_group("fight_tracker", "noticed", mon)  # (Keeps the fight on while it stands at the party's side.)
		if _others_at(_around_party()).is_empty():
			_drop_pass()  # It is simply the one at the party now: another may earn a pass.
		if swarm != null:
			swarm.log_attack(mon)  # A swarm slime at the party fights: it does not run off to merge mid-fight.
		return
	if swarm != null:  # A swarm slime merges with any it touches, or regroups with others a short walk away (slime_swarm.gd).
		var plan: Dictionary = swarm.take_turn(mon)
		if plan.state == "merge":
			return  # (It is part of a merge that happens at the end of the frame.)
		if plan.state == "regroup":
			if plan.dir != Vector2i.ZERO:
				mon._swinging = false
				mon._step(plan.dir)
			return
	var to_player := DungeonMap.player_cell - cell
	var distance := absi(to_player.x) + absi(to_player.y)
	var dir := Vector2i.ZERO
	if distance <= def.sight_range and DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell):
		mon.get_tree().call_group("fight_tracker", "noticed", mon)
		if def.boss and not mon._boss_seen:  # The party's first look at a boss: one quick exchange before the fight (banter "boss_seen").
			mon._boss_seen = true
			mon.get_tree().call_group("banter", "event", "boss_seen", {"monster": def.display_name})
		if _can_shout(distance):
			_begin_shout()
			return
		if _can_web():  # A clear line to the party and a web ready: spit it instead of stepping.
			_begin_web()
			return
		if _can_grab():  # A clear line, nothing in the way, a grab ready: drag the party in instead of stepping.
			_begin_grab()
			return
		dir = _chase_dir()
	else:
		_drop_pass()
		dir = Vector2i.ZERO if mon.holds_ground else _wander_dir()
	if dir != Vector2i.ZERO:
		mon._step(dir)


## The chase. With nobody at the party yet (or holding a flank pass) it heads for the nearest free tile next to the party, the
## one in front of the party when two are as near. Otherwise it queues: as close as it can get behind the monsters already at
## the party, never onto another tile beside the party. After flank_after seconds queued it may take a pass (at most
## max_flankers at once) and go round. Paths are found by a short breadth-first search (path_radius steps).
func _chase_dir() -> Vector2i:
	if def.ranged_range > 1:  # A caster wants a firing line, not the party's side; if there is none to reach, it closes in as the rest do.
		var line := _path_dir(_ranged_goals(), {})
		if line != Vector2i.ZERO:
			return line
	var around := _around_party()
	var at_party := _others_at(around)
	var may_close: bool = at_party.is_empty() or _has_pass()
	if not may_close and held_back >= def.flank_after:
		may_close = _take_pass()
	if may_close:
		var free := {}
		for c in around:
			if not DungeonMap.is_occupied(c):
				free[c] = true
		var dir := _path_dir(free, {})
		if dir != Vector2i.ZERO:
			return dir
		_drop_pass()  # No way round from here: let another monster try.
		if at_party.is_empty():
			return Vector2i.ZERO  # Nobody is holding it back; the way is simply shut.
	# Queue behind the monsters at the party.
	_queued = true
	var keep_off := {}
	for c in around:
		keep_off[c] = true
	var line := {}
	for m in at_party:
		for d in DIRS:
			var c: Vector2i = m.cell + d
			if not keep_off.has(c) and not DungeonMap.is_blocked(c):
				line[c] = true
	if line.has(cell):
		return Vector2i.ZERO  # In line already.
	return _path_dir(line, keep_off)


## The tiles a caster would like to stand on: in line with the party within range, with a clear line to it (never beside it), not taken.
func _ranged_goals() -> Dictionary:
	var goals := {}
	for d in DIRS:
		for k in range(2, def.ranged_range + 1):
			var c: Vector2i = DungeonMap.player_cell + d * k
			if DungeonMap.is_blocked(c) or not DungeonMap.has_line_of_sight(c, DungeonMap.player_cell):
				break  # (Past a wall or a door nothing is in line.)
			if not DungeonMap.is_occupied(c) or c == cell:
				goals[c] = true
	return goals


## The open tiles next to the party.
func _around_party() -> Array:
	var out := []
	for d in DIRS:
		var c: Vector2i = DungeonMap.player_cell + d
		if not DungeonMap.is_blocked(c):
			out.append(c)
	return out


## The other living monsters standing on (or stepping into) these tiles.
func _others_at(tiles: Array) -> Array:
	var out := []
	for c in tiles:
		var m = DungeonMap.occupied.get(c)
		if m != null and m != mon and is_instance_valid(m) and not m.dying and not out.has(m):
			out.append(m)
	return out


## The first step of a shortest path to the nearest tile in `goals` (a set), through tiles it could enter and not through
## `keep_off` (a set). Of goals equally near, the tile in front of the party wins. ZERO if none is within path_radius.
func _path_dir(goals: Dictionary, keep_off: Dictionary) -> Vector2i:
	if goals.is_empty():
		return Vector2i.ZERO
	var front := DungeonMap.player_cell + _party_forward()
	var radius: int = mon.ai_cfg.path_radius
	var dist := {cell: 0}
	var first := {cell: Vector2i.ZERO}
	var frontier: Array[Vector2i] = [cell]
	var best := cell
	var best_d := -1
	var head := 0
	while head < frontier.size():
		var c: Vector2i = frontier[head]
		head += 1
		var dc: int = dist[c]
		if best_d >= 0 and dc > best_d:
			break
		if c != cell and goals.has(c):
			if best_d < 0 or (c == front and best != front):
				best = c
				best_d = dc
			continue
		if dc >= radius:
			continue
		for d in DIRS:
			var n: Vector2i = c + d
			if dist.has(n) or not mon._can_enter(n) or (keep_off.has(n) and not goals.has(n)):
				continue
			dist[n] = dc + 1
			first[n] = d if c == cell else first[c]
			frontier.append(n)
	return first[best] if best_d >= 0 else Vector2i.ZERO


## The grid direction the party faces (DIRS order, the same as the player's).
func _party_forward() -> Vector2i:
	var player := mon.get_tree().get_first_node_in_group("player") if mon.is_inside_tree() else null
	return DIRS[int(player.facing) % 4] if player != null else Vector2i.ZERO


func _has_pass() -> bool:
	return _passes.has(mon)


## Take a flank pass if fewer than max_flankers are out.
func _take_pass() -> bool:
	if _has_pass():
		return true
	_passes = _passes.filter(func(m): return is_instance_valid(m) and not m.dying and m.is_inside_tree())
	if _passes.size() >= int(mon.ai_cfg.max_flankers):
		return false
	_passes.append(mon)
	return true


func _drop_pass() -> void:
	_passes.erase(mon)


## A random open neighbouring direction, or stand still sometimes.
func _wander_dir() -> Vector2i:
	if randf() < mon.ai_cfg.wander_pause:
		return Vector2i.ZERO
	var dirs := DIRS.duplicate()
	dirs.shuffle()
	for dir in dirs:
		if mon._can_enter(cell + dir):
			return dir
	return Vector2i.ZERO


## Run from the party (a status that flees: the polymorph chicken): one step to the free tile that puts it furthest away, if any
## is further than where it stands; cornered, it stays where it is (it cannot attack while polymorphed).
func _flee() -> void:
	if mon._walking or mon._status_flag("stops_moving"):
		return
	var here := cell - DungeonMap.player_cell
	var best := Vector2i.ZERO
	var best_far := absi(here.x) + absi(here.y)
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var d: Vector2i = cell + dir - DungeonMap.player_cell
		var far := absi(d.x) + absi(d.y)
		if far > best_far and mon._can_enter(cell + dir):
			best = dir
			best_far = far
	if best != Vector2i.ZERO:
		mon._swinging = false
		mon._step(best)


## Standing beside the party when the holy light shines: step back a tile, away from it, if it can. Returns whether it did.
func _back_away() -> bool:
	if mon._walking or mon._status_flag("stops_moving"):
		return false
	var away := cell - DungeonMap.player_cell
	var tries := [away]
	for dir in [Vector2i(away.y, away.x), Vector2i(-away.y, -away.x)]:
		tries.append(dir)
	for dir in tries:
		if mon._can_enter(cell + dir):
			mon._swinging = false
			mon._step(dir)
			mon.move_wait = maxf(mon.move_wait, def.step_interval)
			return true
	return false
