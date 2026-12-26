extends "res://scripts/monster_behaviours/walker.gd"
## The rooted one (7d.3; rules in docs/combat_design.md "Ambushes"): an ordinary monster that never moves, an ambush's tentacle. It strikes
## as any other from the tile it came up on (so it hits the side of the party it stands on), and while it stands beside the party and is
## not held the party can turn but not step. Nothing pushes it back.


func turn() -> void:
	if can_strike():
		mon.get_tree().call_group("fight_tracker", "noticed", mon)


func moves() -> bool:
	return false


func holds(turning: bool) -> String:
	if turning or not can_strike() or mon._status_flag("stops_attacking") or mon._status_flag("stops_moving"):
		return ""
	return "The tentacles have your legs."
