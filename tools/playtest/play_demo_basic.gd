extends "res://tools/playtest/play_floor_1.gd"
## The player made of code (play_floor_1.gd) on the basic demo: every room, a rest at the campfire, then the last room and the stairs.
##   "$G" --headless --fixed-fps 30 --path . -s tools/playtest/play_demo_basic.gd -- front=barbarian seed=3


func _level() -> String:
	return DungeonMap.DEMO_BASIC_PATH


func _play() -> void:
	await _sweep("start", Rect2i(1, 8, 3, 1))
	await _sweep("first room", Rect2i(5, 6, 4, 5))
	await _sweep("larder", Rect2i(5, 1, 5, 4))
	if over == "" and await _go(Vector2i(9, 2)):
		await _face(3)
		player._interact()
		await _wait(1.8)
	await _touch_skull(Vector2i(11, 8), 0)
	await _sweep("skull closet", Rect2i(11, 6, 1, 2))
	await _sweep("hall", Rect2i(13, 6, 5, 5))
	await _sweep("crypt", Rect2i(12, 12, 6, 4))
	await _sweep("camp", Rect2i(13, 1, 5, 4))
	await _rest_if_worth_it()
	await _sweep("last room", Rect2i(19, 5, 6, 7))
	place = "stairs"
	if over == "":
		await _go(Vector2i(25, 8))


## There is no bedroll here: the rest is at the campfire, if it can be reached.
func _rest() -> bool:
	if over != "" or not await _go(Vector2i(15, 3)):
		return false
	await _wait(3.0)
	if party.camp_refusal() != "" or not camp.begin():
		return false
	await _sit_by_the_fire()
	return true
