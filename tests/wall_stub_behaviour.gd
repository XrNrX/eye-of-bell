extends "res://scripts/monster_behaviour.gd"
## Test only (smoke_test.gd `_check_behaviours`): the least a monster in a wall needs, to prove the seam before the giant hand (7d.3) is built.

var out := Vector2i.ZERO  # The way it faces, out of its wall.
var hurt_by := 0


func tick(_delta: float) -> void:
	var party := mon.get_tree().get_first_node_in_group("party")
	if can_strike() and not mon.gripping and hurt_by < 10 and party.grab_party(mon, Map.player_cell):
		mon.gripping = true


func can_strike() -> bool:
	return Map.player_cell == floor_cell()


func struck(damage: int) -> void:
	hurt_by += damage
	if mon.gripping and hurt_by >= 10:
		mon.get_tree().call_group("party", "release_grab", "broken")


func died() -> void:
	if mon.gripping:
		mon.get_tree().call_group("party", "release_grab", "dead")


func floor_cell() -> Vector2i:
	return cell + out
