extends "res://scripts/monster_behaviours/walker.gd"
## The burrower (the skull slug): a walker that waits under the floor. All that shows is the hole it went down, the first of its
## `form_frames`. When the party comes within `burrow_range` tiles with a clear line, or it is hurt, it bursts out (the rest of them) and
## from then on it is a walker. Every `lash_every`th blow is its tail (`lash_frames`, landing on the same position as the bite): it
## sweeps everyone it can reach, each with a hit roll of their own, for `lash_share` of the damage.
## Not saved: a loaded one that is unhurt is back in its hole, a hurt one climbs out at once.

var burrowed := false


func entered() -> void:
	if def.burrow_range > 0 and not def.form_frames.is_empty():
		burrowed = true
		mon._play(def.form_frames.slice(0, 1), 0.0)  # (At 0 frames a second it stays.)


func tick(delta: float) -> void:
	if burrowed:
		if not mon._status_flag("stops_moving") and (mon.hp < mon.max_hp() or _party_near()):
			_burst_out()
		return
	super(delta)


func _party_near() -> bool:
	var d := DungeonMap.player_cell - cell
	return absi(d.x) + absi(d.y) <= def.burrow_range and DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell)


func _burst_out() -> void:
	burrowed = false
	mon.rise_from_puddle()
	mon.get_tree().call_group("audio", "play", def.burrow_sound)
	mon.get_tree().call_group("combat_feel", "shake_by", def.shout_shake, 0.5)
	mon.get_tree().call_group("fight_tracker", "noticed", mon)


func can_strike() -> bool:
	return not burrowed and super()


## Nothing shoves it about in its hole.
func moves() -> bool:
	return not burrowed


## Is its next blow the tail?
func _lashes() -> bool:
	return def.lash_every > 0 and not def.lash_frames.is_empty() and (mon.blows_struck + 1) % def.lash_every == 0


func _begin_swing() -> void:
	super()
	if _lashes():
		mon._play(def.lash_frames, def.attack_fps)


func _attack() -> void:
	if not _lashes():
		super()
		return
	mon.attack_cooldown = def.attack_interval
	mon._swinging = false
	mon.blows_struck += 1
	mon.get_tree().call_group("party", "cue_attack_from", mon)
	mon.get_tree().call_group("party", "take_sweep_from", mon, def.lash_share)
