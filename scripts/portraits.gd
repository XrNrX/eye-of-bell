extends RefCounted
## THE PORTRAITS A CLASS CAN WEAR (roadmap 8b.4). Look 0 is the class's own (CharacterDef.portrait, portrait_hurt, portrait_dead);
## look 1 is the files beside it named portrait_2.png, portrait_2_hurt.png and portrait_2_dead.png, look 2 portrait_3 and so on, so a
## new portrait is only files (tools/art/gen_portraits_hd.py makes the hurt and dead ones).

const FILE := "%s/portrait_%d%s.png"


## How many looks this class has.
static func count(class_def: Resource) -> int:
	var n := 1
	while ResourceLoader.exists(_path(class_def, n, "")):
		n += 1
	return n


## `state` is "", "hurt" or "dead". A look that is not there falls back to the class's own.
static func texture(class_def: Resource, look: int, state := "") -> Texture2D:
	var path := _path(class_def, look, state)
	if look > 0 and ResourceLoader.exists(path):
		return load(path)
	match state:
		"hurt": return class_def.portrait_hurt
		"dead": return class_def.portrait_dead
	return class_def.portrait


## A Druid's bear or wolf: <shape>.png beside the class's own, with _hurt.
static func shape_texture(class_def: Resource, shape: String, state := "") -> Texture2D:
	return load("%s/%s%s.png" % [class_def.portrait.resource_path.get_base_dir(), shape, "_hurt" if state == "hurt" else ""])


## (A class standing in with another's picture has only that one: it is not named portrait.png.)
static func _path(class_def: Resource, look: int, state: String) -> String:
	if class_def.portrait.resource_path.get_file() != "portrait.png":
		return ""
	return FILE % [class_def.portrait.resource_path.get_base_dir(), look + 1, "" if state == "" else "_" + state]
