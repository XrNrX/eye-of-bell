extends RefCounted
## The base class of what a monster does (Foundations step 10, S4 in docs/code_review.md): a script on `MonsterDef.behaviour` that extends
## this. `monster.gd` is the body, the same for all of them: tile, sprite, hit points, statuses, `take_hit`, death and drops. A behaviour
## decides, and works the body through `mon`: `_step`, `_can_enter`, `_play`, `_status_flag`, `_next_to_player`, and the clocks
## (`move_wait`, `attack_cooldown`, `recovery_left`, `_swinging`), which spells, traps and torches push as well.
## One instance per monster, so it may keep state in its own vars. That state is NOT saved (nor is a walker's): one that needs it saved
## adds its own key to `Monster.save_state` and `load_state`.
##
## `monster_behaviours/walker.gd` is the chasing, wandering, attacking one: every monster without a behaviour of its own.
##
## A monster that lives in a wall (7d.3) fits like this: spawn it on the WALL tile. `cell` is then that tile and `DungeonMap.occupied` holds
## it there, so a blow or a missile at the wall finds it and no floor tile is taken; `stand_at` puts its picture on the wall's face and
## `floor_cell` says where its drops fall. It never calls `_step`. It holds the party the way the horror and the spider do: through Party
## (`grab_party`, `web_party`, `release_grab`, or `seize` and `let_go` for one hero), letting go in `struck` and `died`, or with `holds`.
## `monster_behaviours/hand.gd` (the giant hand) is one; `rooted.gd` (the tentacle) is a walker that cannot move.

const Map := preload("res://scripts/dungeon_map.gd")

var mon: Node3D  # The body (monster.gd), set before anything below is called.
var def: Resource:
	get: return mon.def
var cell: Vector2i:
	get: return mon.cell


## Every frame it is alive (statuses ticked, animation moved on): run its clocks, take its turns, fight.
func tick(_delta: float) -> void:
	pass


## One turn, on whatever clock `tick` keeps (a walker's: a step). Never called on a dying monster.
func turn() -> void:
	pass


## It has just come into the level, its body and sprite ready.
func entered() -> void:
	pass


## Can anything move it? False for one that is part of a wall or rooted: it never flinches back a tile.
func moves() -> bool:
	return true


## Is it lying in wait where nobody can see it? Then no name bar gives it away (enemy_bars.gd).
func unseen() -> bool:
	return false


## Why the party cannot step (or turn, if `turning`) while this one lives, as the line the player reads; "" if it can.
func holds(_turning: bool) -> String:
	return ""


## Can it hurt the party from where it is?
func can_strike() -> bool:
	return false


## It lost this much HP and lives.
func struck(_damage: int) -> void:
	pass


## It has just died; the body is still in the level, its tile not yet given up.
func died() -> void:
	pass


## It is leaving the level (freed: dead and gone, a save loading, the scene changing).
func left() -> void:
	pass


## Where its feet are in the world as it appears.
func stand_at() -> Vector3:
	return Map.cell_to_world(cell)


## The tile its loot, its corpse and any gas land on.
func floor_cell() -> Vector2i:
	return cell
