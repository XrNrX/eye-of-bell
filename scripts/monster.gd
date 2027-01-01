extends Node3D
## A monster's body: the tile it holds, its billboard sprite and animation, hit points, statuses, being hit, death and drops, the same for
## every monster. What it DOES (chase, wander, attack; or sit in a wall and grab) is its behaviour, a small script named by
## MonsterDef.behaviour (scripts/monster_behaviour.gd; the walker for all of them so far). The clocks both sides share are kept here:
## spells, traps and torches push them, and the save keeps the attack timer.
## All stats and art come from a MonsterDef resource, so new monsters are data.

const Events := preload("res://scripts/game_events.gd")
const VoxelBuilder := preload("res://scripts/voxel_builder.gd")
const VoxelMonsterView := preload("res://scripts/voxel_monster_view.gd")
const Levelling := preload("res://scripts/levelling.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const FloatingText := preload("res://scripts/floating_text.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")
const ItemStack := preload("res://scripts/item_stack.gd")
const LightConfig := preload("res://scripts/light_config.gd")
const FeelConfigScript := preload("res://scripts/combat_feel_config.gd")
const AiConfigScript := preload("res://scripts/monster_ai_config.gd")
const MonsterTiers := preload("res://scripts/monster_tiers.gd")
const Walker := preload("res://scripts/monster_behaviours/walker.gd")

const DAMAGE_COLOUR := Color(0.961, 0.812, 0.502)  # Palette torch_300.
const MISS_COLOUR := Color(0.667, 0.663, 0.706)   # Palette stone_100.

## Per sheet: for each frame, how many transparent rows lie below its lowest opaque pixel. A
## monster stands with that pixel on the floor, so art with empty space under the feet (or a
## puddle that does not reach the frame's bottom) does not float. Computed once per sheet.
static var _foot_gap_cache := {}

const BURNING := "res://data/statuses/burning.tres"  # What a doused monster becomes when fire touches it (2 a second for 3 s).
var feel_cfg: Resource = FeelConfigScript.get_config()  # data/combat_feel.tres
var ai_cfg: Resource = AiConfigScript.get_config()      # data/monster_ai.tres
var def: Resource  # The MonsterDef.
var behaviour: RefCounted  # Its own MonsterBehaviour (scripts/monster_behaviour.gd): what it does.
var move_wait := 0.0       # Seconds until its next move, on its own clock.
var recovery_left := 0.0   # Arrival recovery left: its attack can't start until this runs out.
var gripping := false      # Its tentacles hold the party now (Party.grab_party); Party.release_grab clears it.
var blows_struck := 0      # Attacks it has made (read by tests).
var statuses := {}         # StatusDef.id -> {def, left (seconds), source (hero_index), dot (damage owed), fx (the loop effect node)}
var cell: Vector2i
var hp: int
var dying := false
var sprite: Sprite3D
var anim_time := 0.0
var attack_cooldown := 0.0
## Art taller than this (world units, a little under the 2.0 ceiling) is squeezed down to fit and bulges out sideways instead
## (_fit_under_ceiling): a Megaslimezoid or the Gloopocalypse never pokes through the roof.
const CEILING_FIT := 1.92
const SQUEEZE_BULGE := 0.6  # How much wider it gets for each bit it is squashed (0.6: squashed to 80% tall, 12% wider).
static var _art_height_cache := {}  # Per sheet: the most opaque rows any frame has.
var _squeeze := 1.0               # Its height as a share of the art's (1: as drawn).
var _base_scale := Vector3.ONE    # The sprite's resting scale (squeezed under the ceiling, or 1).
var zone := -1  # Which zone of a tuned playtest level it was placed in (DungeonMap.tuning): its HP and damage are scaled by it. Saved there.
var max_hp_override := 0  # Above 0: its max HP instead of the MonsterDef's (a merged swarm slime: what its parts had). Saved.
var swarm_size := 0        # A merged swarm slime: how many small slimes it is made of (0: its MonsterDef's swarm_size). Saved.
var wobble_left := 0.0     # Seconds a just-merged swarm slime still wobbles and glows (slime_swarm.gd).
var is_merging := false    # A swarm slime in a merge waiting for the end of the frame (SlimeSwarm.request_merge): it does nothing else. Not saved.
var merge_rest := 0        # Swarm turns it sits out before it regroups or merges (just split off a bigger one).
var _glow := Color(1, 1, 1)  # The merge's pulse, laid over the sprite (PLACEHOLDER: drawn in code, not a VFX sheet).
var disguise_sprite: Sprite3D  # A status's disguise (the polymorph chicken) shown instead of the sprite, or null.
var cubes: Node3D  # VOX PROTO: the voxel view, or null.
var _status_tint := Color(1, 1, 1)  # From its statuses (_refresh_tint)...
var _light := Color(1, 1, 1)        # ...times the light that reaches it (set_light).
var smelled := false     # A tracker has said so once (Party "Tracking"). Saved.
var _boss_seen := false  # A boss has had its first-sight banter (see _on_tick).
var _walking := false  # True while a step between tiles is animating (plays def.walk_frames).
var _walk_time := 0.0
var _one_shot := PackedInt32Array()  # Frames of an attack/hurt animation playing now.
var _one_shot_time := 0.0
var _one_shot_fps := 10.0
var burst_done := false  # The belly burst (MonsterDef.burst_hp_percent) has happened; saved as "burst".
var intruder := false  # It broke a rest (broken_rest.gd): no XP, no loot, and no puzzle counts it. Saved.
var ambush := ""  # The id of the ambush it came out of (ambush_field.gd): beaten once none of them lives. Saved.
var holds_ground := false  # It does not wander: it stands where it is until it sees the party (a level entry with "holds": true; saved).
var _swinging := false  # The attack animation is playing and the blow lands when attack_cooldown runs out (see _begin_swing).


## Call before adding to the tree.
func setup(monster_def: Resource, start_cell: Vector2i) -> void:
	def = monster_def
	cell = start_cell
	behaviour = (def.behaviour if def.behaviour != null else Walker).new()
	behaviour.mon = self
	zone = DungeonMap.tuning.zone_of(start_cell) if DungeonMap.tuning != null else -1
	hp = max_hp()


## Its HP and fighting numbers at the party's level (Levelling.monster_level): read these, not the shared MonsterDef.
func max_hp() -> int:
	if max_hp_override > 0:
		return max_hp_override
	var most := Levelling.monster_max_hp(def)
	return most if zone < 0 or DungeonMap.tuning == null else DungeonMap.tuning.scale_hp(most, zone)


var _skull_told := {}  # Which of the two lines about its hard skull have been said (_skull_turns).


func scaled() -> Object:
	var numbers := Levelling.monster_stats(def)
	if zone >= 0 and DungeonMap.tuning != null:
		DungeonMap.tuning.scale_damage(numbers, zone)
	return numbers


func _ready() -> void:
	position = behaviour.stand_at()
	add_to_group("monsters")
	DungeonMap.occupied[cell] = self
	attack_cooldown = def.attack_interval * def.wind_up
	move_wait = randf_range(0.1, def.step_interval)  # Stagger so monsters don't move in step.

	sprite = Sprite3D.new()
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.texture = def.sheet
	sprite.hframes = def.columns()
	sprite.vframes = def.rows()
	sprite.pixel_size = def.pixel_size
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y  # Always faces the camera, stays upright.
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	# Unshaded: sprite_lighting.gd tints it by the light that reaches it (set_light): a dim silhouette in the dark, bone by torchlight.
	# Stand on the floor: lift by half the frame height (the lowest opaque pixel of each frame is then
	# dropped to the floor in _set_frame).
	sprite.position.y = _sprite_height() / 2.0
	add_child(sprite)
	_fit_under_ceiling()
	_status_tint = def.tint
	sprite.modulate = _status_tint
	if VoxelBuilder.voxel_monster(def):  # VOX PROTO: drawn as cubes (the sprite stays, hidden, and drives it).
		cubes = MeshInstance3D.new()
		cubes.set_script(VoxelMonsterView)
		add_child(cubes)
		cubes.setup(sprite, def)
	behaviour.entered()


func _exit_tree() -> void:
	_release_tiles()
	behaviour.left()


func _process(delta: float) -> void:
	if not _status_flag("freezes_animation"):
		_animate(delta)
	wobble_left = maxf(0.0, wobble_left - delta)
	_merge_wobble()
	if disguise_sprite != null:  # The chicken hops as it runs.
		disguise_sprite.position.y = disguise_sprite.pixel_size * disguise_sprite.texture.get_height() / 2.0 \
				+ (absf(sin(_walk_time * 16.0)) * 0.06 if _walking else 0.0)
	if dying:
		return
	_tick_statuses(delta)
	if dying:
		return  # (A damage-over-time tick killed it.)
	behaviour.tick(delta)


# --------------------------------------------------------------------------
# Status effects (StatusDef: data/statuses/*.tres). Every rule is a field of the StatusDef, so a new status is data.
# --------------------------------------------------------------------------

## Try to put a status on, the way every status source does it (a spell, a trap): the tier table (data/tiers.tres) for this
## monster's tier, or its own MonsterDef.status_overrides, decides whether it lands and for how much of `seconds`. Returns
## {"outcome": "landed" / "resisted" / "immune", "seconds": the time it got, "chance": percent, "message": a flavour line or ""}.
## A resisted try plays the status's ending effect at once (the runes form and break). Rolled with the combat dice.
func try_status(status: Resource, seconds: float, source := -1, row := "") -> Dictionary:
	var odds: Dictionary = MonsterTiers.get_config().odds(row if row != "" else status.id, def)  # row: a source's own row (a trap).
	var out := {"outcome": "immune", "seconds": 0.0, "chance": odds.chance, "message": odds.message}
	if dying or odds.immune or (status.get("bosses_immune") and def.boss):
		return out
	if odds.chance < 100 and CombatRules.rng().randi_range(1, 100) > odds.chance:
		out.outcome = "resisted"
		var fx := get_tree().get_first_node_in_group("spell_effects")
		if fx != null and row == "":  # A spell's runes form and break at once (a trap has its own snap instead).
			fx.status_ended(self, status)
		return out
	out.outcome = "landed"
	out.seconds = seconds * odds.duration
	add_status(status, out.seconds, source)
	return out


## What a living monster is, as plain data (the dungeon's save_state lists these): its kind, tile, hit points, attack timer,
## timed statuses (held, with the time left) and whether a boss has already had its first-sight banter.
func save_state() -> Dictionary:
	var list := []
	for entry in statuses.values():
		list.append({"def": entry.def.resource_path, "left": entry.left, "source": entry.source})
	return {"def": def.resource_path, "cell": [cell.x, cell.y], "zone": zone, "ambush": ambush, "intruder": intruder, "hp": hp, "attack_cooldown": attack_cooldown,
			"statuses": list, "boss_seen": _boss_seen, "smelled": smelled, "holds": holds_ground, "burst": burst_done, "max_hp": max_hp_override, "size": swarm_size}


## The part of a saved monster the dungeon's spawn_monster does not set (kind, tile, hp and attack timer it does).
func load_state(d: Dictionary) -> void:
	max_hp_override = int(d.get("max_hp", 0))  # (A merged swarm slime's own maximum; an older save has none.)
	swarm_size = int(d.get("size", 0))
	zone = int(d.get("zone", zone))  # (It may have been lured out of the one it belongs to.)
	ambush = str(d.get("ambush", ""))  # (An older save has none.)
	intruder = bool(d.get("intruder", false))
	burst_done = bool(d.get("burst", false))
	holds_ground = bool(d.get("holds", false))  # (An older save has none: it wanders.)
	smelled = bool(d.get("smelled", false))
	_boss_seen = bool(d.get("boss_seen", false))  # (An older save has none: the boss may greet the party again.)
	for st in d.get("statuses", []):
		if ResourceLoader.exists(str(st.def)):
			add_status(load(st.def), float(st.left), int(st.source), true)  # Quiet: no news, no binding again.


## Put a status on (or refresh it to `seconds` if it is already on: the longer of the two). source: the hero_index who did it
## (-1: nobody). quiet: no signal and no starting effect (loading a save).
func add_status(status: Resource, seconds: float, source := -1, quiet := false) -> void:
	if dying or status == null or seconds <= 0.0:
		return
	if statuses.has(status.id):
		var entry: Dictionary = statuses[status.id]
		entry.left = maxf(entry.left, seconds)
		entry.source = source
		return
	statuses[status.id] = {"def": status, "left": seconds, "source": source, "dot": 0.0, "fx": null}
	_refresh_tint()
	_refresh_disguise()
	var fx := get_tree().get_first_node_in_group("spell_effects")
	if fx != null:
		statuses[status.id].fx = fx.status_started(self, status, quiet)
	if not quiet and status.started_event != "":
		Events.send(get_tree(), status.started_event, [self, source])


## Take a status off. by_itself: it ran out (its ended_event is sent and its ending effect plays); false when the monster dies.
func remove_status(id: String, by_itself := true) -> void:
	if not statuses.has(id):
		return
	var entry: Dictionary = statuses[id]
	statuses.erase(id)
	_refresh_tint()
	_refresh_disguise()
	if entry.fx != null and is_instance_valid(entry.fx):
		entry.fx.queue_free()
	var fx := get_tree().get_first_node_in_group("spell_effects") if is_inside_tree() else null
	if fx != null and by_itself:
		fx.status_ended(self, entry.def)
	if by_itself and entry.def.ended_event != "":
		Events.send(get_tree(), entry.def.ended_event, [self])


func has_status(id: String) -> bool:
	return statuses.has(id)


## Seconds left on a status (0 if it is not on).
func status_left(id: String) -> float:
	return float(statuses[id].left) if statuses.has(id) else 0.0


## Can't defend itself (a held monster): heroes' blows get their helpless_crit (CombatRules.crit_chance).
func is_helpless() -> bool:
	return _status_flag("helpless")


## The icons to draw beside its health bar (enemy_bars.gd).
func status_icons() -> Array:
	var out := []
	for entry in statuses.values():
		if entry.def.icon != null:
			out.append(entry.def.icon)
	return out


func _status_flag(field: String) -> bool:
	for entry in statuses.values():
		if entry.def.get(field):
			return true
	return false


func _status_scale(field: String) -> float:
	var s := 1.0
	for entry in statuses.values():
		s *= maxf(0.05, float(entry.def.get(field)))
	return s


func _tick_statuses(delta: float) -> void:
	for id in statuses.keys():
		var entry: Dictionary = statuses[id]
		if entry.def.damage_per_second > 0.0:
			entry.dot += entry.def.damage_per_second * delta
			var whole := int(entry.dot)
			if whole > 0:
				entry.dot -= whole
				take_hit({"hit": true, "damage": whole, "chance": 100, "crit": false, "by": entry.source, "status": id})
				if dying:
					return
		entry.left -= delta
	# The ones whose time is up (filter), each taken off and the monster given back as it was (map): a polymorphed chicken
	# becomes its old self again, with the HP and tile it has now.
	var expired := statuses.keys().filter(func(id): return statuses[id].left <= 0.0)
	expired.map(func(id): remove_status(id))


func _refresh_tint() -> void:
	if sprite == null:
		return
	var tint: Color = def.tint
	for entry in statuses.values():
		tint = def.tint * entry.def.tint
	_status_tint = tint
	sprite.modulate = _status_tint * _light * _glow


## A swarm slime that has just merged squashes and stretches and pulses pale (PLACEHOLDER, drawn in code); otherwise it is as it was.
func _merge_wobble() -> void:
	if sprite == null or dying:
		return
	if wobble_left > 0.0:
		var t := Time.get_ticks_msec() / 1000.0
		var s := sin(t * 18.0) * 0.1
		sprite.scale = _base_scale * Vector3(1.0 + s, 1.0 - s, 1.0)
		var pulse := 1.0 + 0.45 * (0.5 + 0.5 * sin(t * 9.0))
		_glow = Color(pulse * 0.95, pulse, pulse * 0.85)
	elif _glow != Color(1, 1, 1):
		sprite.scale = _base_scale
		_glow = Color(1, 1, 1)
	sprite.modulate = _status_tint * _light * _glow


## How much light reaches it (sprite_lighting.gd, every frame). Its status tint (held blue) is kept on top.
func set_light(light: Color) -> void:
	_light = light
	if dying and def.death_glow != Color(0, 0, 0):  # Lit by its own acid, not by the torches.
		_light = light.lerp(Color(1, 1, 1), clampf(_one_shot_time * 2.0, 0.0, 1.0))
	if sprite != null:
		sprite.modulate = _status_tint * _light * _glow
	if disguise_sprite != null:
		disguise_sprite.modulate = _light


## Art that would reach the ceiling is squashed to CEILING_FIT tall and made wider, its feet still on the floor (the frame is
## scaled about its middle, so the middle comes down with it). Smaller art is left as drawn.
func _fit_under_ceiling() -> void:
	var tall: float = _art_rows() * def.pixel_size
	if tall <= CEILING_FIT:
		return
	_squeeze = CEILING_FIT / tall
	_base_scale = Vector3(1.0 + (1.0 - _squeeze) * SQUEEZE_BULGE, _squeeze, 1.0)
	sprite.scale = _base_scale
	sprite.position.y = _sprite_height() * _squeeze / 2.0


## The most opaque rows any frame of its sheet has (cached per sheet).
func _art_rows() -> int:
	var key: String = def.sheet.resource_path if def.sheet.resource_path != "" else str(def.sheet.get_instance_id())
	if not _art_height_cache.has(key):
		var rows := 0
		var image: Image = def.sheet.get_image()
		if image != null:
			for f in def.hframes:
				rows = maxi(rows, image.get_region(def.frame_rect(f)).get_used_rect().size.y)
		_art_height_cache[key] = rows
	return _art_height_cache[key]


## Show a status's disguise (the polymorph chicken) instead of its own sprite while one is on, and its own again after. The
## sprite keeps animating underneath, hidden, so it is just as it was when the disguise goes.
func _refresh_disguise() -> void:
	if sprite == null:
		return
	var look: Resource = null
	for entry in statuses.values():
		if entry.def.get("disguise") != null:
			look = entry.def
	if look == null:
		if disguise_sprite != null:
			disguise_sprite.queue_free()
			disguise_sprite = null
		sprite.visible = cubes == null  # (VOX PROTO: the cubes stand in for the sprite.)
		if cubes != null:
			cubes.visible = true
		return
	if disguise_sprite == null:
		disguise_sprite = Sprite3D.new()
		disguise_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disguise_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		disguise_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		disguise_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		add_child(disguise_sprite)
	disguise_sprite.texture = look.disguise
	disguise_sprite.pixel_size = look.disguise_height / float(look.disguise.get_height())
	disguise_sprite.position.y = look.disguise_height / 2.0  # The picture is cropped to the bird, so its feet are its bottom row.
	disguise_sprite.modulate = _light
	sprite.visible = false
	if cubes != null:
		cubes.visible = false


## Show the attack/hurt animation if one is playing, else the walk cycle while stepping (if the
## monster has one), else loop the idle frames.
func _animate(delta: float) -> void:
	anim_time += delta
	if not _one_shot.is_empty():
		_one_shot_time += delta
		var i := int(_one_shot_time * _one_shot_fps)
		if i < _one_shot.size():
			_set_frame(_frame(_one_shot[i]))
			return
		if dying:
			_set_frame(_frame(_one_shot[_one_shot.size() - 1]))  # Hold the last frame while dying.
			return
		_one_shot = PackedInt32Array()
	if _walking and not def.walk_frames.is_empty():
		_walk_time += delta
		_set_frame(_frame(def.walk_frames[int(_walk_time * def.walk_fps) % def.walk_frames.size()]))
		return
	var frames: PackedInt32Array = def.idle_frames
	_set_frame(_frame(frames[int(anim_time * def.idle_fps) % frames.size()]))


## Show a frame, with its lowest opaque pixel on the floor.
func _set_frame(i: int) -> void:
	sprite.frame = i
	if def.wall_monster:
		return  # (It hangs on a wall: its picture stays where it is, whatever the frame.)
	var gaps := _foot_gaps()
	sprite.offset.y = -float(gaps[i]) if i < gaps.size() else 0.0


func _foot_gaps() -> PackedInt32Array:
	var key: String = def.sheet.resource_path if def.sheet.resource_path != "" else str(def.sheet.get_instance_id())
	if _foot_gap_cache.has(key):
		return _foot_gap_cache[key]
	var gaps := PackedInt32Array()
	var image: Image = def.sheet.get_image()
	if image != null:
		for f in def.hframes:
			var at: Rect2i = def.frame_rect(f)
			var gap := at.size.y
			for row in range(at.size.y - 1, -1, -1):
				var seen := false
				for x in at.size.x:
					if image.get_pixel(at.position.x + x, at.position.y + row).a > 0.5:
						seen = true
						break
				if seen:
					gap = at.size.y - 1 - row
					break
			gaps.append(gap if gap < at.size.y else 0)
	_foot_gap_cache[key] = gaps
	return gaps


## A frame number from the definition, kept inside the sheet (a definition listing a frame the
## sheet doesn't have shows the nearest one instead of erroring).
func _frame(i: int) -> int:
	return clampi(i, 0, maxi(0, def.hframes - 1))


## A monster with a forming clip appearing (an ambush's hand reaching out of the wall, its tentacles coming up; a merged swarm slime): its PixelLab forming clip (MonsterDef.form_frames, a puddle rising into the slime) plays, and it
## neither moves nor strikes until it has risen.
func rise_from_puddle() -> void:
	if def.form_frames.is_empty():
		return
	_play(def.form_frames, def.form_fps)
	var seconds: float = def.form_frames.size() / maxf(1.0, def.form_fps)
	move_wait = maxf(move_wait, seconds)
	attack_cooldown = maxf(attack_cooldown, seconds + _hit_delay())


func _play(frames: PackedInt32Array, fps: float) -> void:
	_one_shot = frames
	_one_shot_time = 0.0
	_one_shot_fps = fps


# --------------------------------------------------------------------------
# Combat
# --------------------------------------------------------------------------

## Seconds from the start of the attack animation to the frame where the blow lands (MonsterDef.attack_hit_frame): the
## swing's anticipation. 0 for a monster with no attack animation.
func _hit_delay() -> float:
	if def.attack_frames.is_empty():
		return 0.0
	var hit: int = def.attack_hit_frame if def.attack_hit_frame >= 0 else def.attack_frames.size() / 2
	return float(clampi(hit, 0, def.attack_frames.size() - 1)) / maxf(def.attack_fps, 0.01)


## Called by the party with a CombatRules result: show the number, flash, maybe die.
func take_hit(result: Dictionary) -> void:
	if dying:
		return
	get_tree().call_group("fight_tracker", "blow", self)  # A hit or a miss, by a weapon, a missile or a spell: a fight is on.
	if not result.hit:
		if result.get("fail", false) and feel_cfg.fail_text_enabled:
			_float_text("CRITICAL\nFAIL!", feel_cfg.fail_colour, 0.62, feel_cfg.fail_text_size)  # Two lines, so the end does not run under the corner map, and high enough to clear the health bar.
		else:
			_float_text("Miss", MISS_COLOUR)
		return
	var crit: bool = result.get("crit", false)
	if result.get("fire", false) and has_status("doused") and not _flame_blocked():  # Fire touches a doused monster: more damage, and it burns.
		var c: Resource = LightConfig.get_config()
		result.damage += int(c.doused_fire_bonus)
		remove_status("doused")
		try_status(load(BURNING), c.burning_seconds, int(result.get("by", -1)))
	var party := get_tree().get_first_node_in_group("party")
	if party != null and party.has_method("perk_damage") and int(result.get("by", -1)) >= 0:
		result.damage = party.perk_damage(int(result.by), self, int(result.damage))  # Smite, Executioner (the striker's perks).
	if def.armour > 0 and result.has("blood"):  # (Only a weapon's blow has the key.)
		_skull_turns(result)
	Events.send(get_tree(), "monster_hurt", [self, mini(maxi(hp, 0), int(result.damage)), int(result.get("by", -1))])
	hp -= result.damage
	get_tree().call_group("enemy_bars", "monster_hit", self, result.damage, crit)
	if hp > 0:
		behaviour.struck(result.damage)
	if crit and feel_cfg.crit_text_enabled:
		_float_text(str(result.damage), feel_cfg.crit_colour, 0.0, feel_cfg.crit_number_size, true)
		_float_text("CRITICAL!", feel_cfg.crit_colour, 0.5, feel_cfg.crit_text_size, true)
	else:
		_float_text(str(result.damage), DAMAGE_COLOUR)
	if crit:
		get_tree().call_group("combat_feel", "monster_crit", hp <= 0)
		get_tree().call_group("audio", "play", "crit_hit")
	else:
		get_tree().call_group("combat_feel", "monster_hit", result.damage, hp <= 0)
	get_tree().call_group("audio", "play", "monster_die" if hp <= 0 else "monster_hurt")
	var hold: int = feel_cfg.crit_hurt_hold_frames if crit and feel_cfg.crit_hold_enabled else 0
	if def.hurt_frames.size() == 2:  # [hurt, flash]: alternate the white frame with the hurt frame.
		var hurt: int = def.hurt_frames[0]
		var flash: int = def.hurt_frames[1]
		_play(_held(PackedInt32Array([flash, hurt, flash, hurt]), hold), def.hurt_fps)
	elif not def.hurt_frames.is_empty():  # Any other number of frames: play them as drawn.
		_play(_held(def.hurt_frames, hold), def.hurt_fps)
	_bleed(str(result.get("blood", "")), crit or hp <= 0)
	if hp <= 0:
		_die(crit and feel_cfg.crit_death_enabled, int(result.get("by", -1)))
	elif def.burst_hp_percent > 0 and not burst_done and hp * 100 <= def.burst_hp_percent * max_hp():
		_belly_burst()


## A weapon on bone (MonsterDef.armour): it loses some of its bite, unless it crushes. Told once each way, so the player learns which to use.
func _skull_turns(result: Dictionary) -> void:
	var crushes: bool = str(result.blood) == "crush"
	if not crushes:
		result.damage = maxi(1, int(result.damage) - def.armour)
	if not _skull_told.has(crushes):
		_skull_told[crushes] = true
		get_tree().call_group("hud", "show_message", "The skull cracks under the blow." if crushes else "The skull turns some of the blow.")


## A landed weapon blow draws blood from a monster that bleeds (MonsterDef.bleeds): a cut (ItemDef.blood "cut") marks the floor
## and the nearest wall (blood_marks.gd), a crushing blow ("crush") splashes red over the view (blood_splash.gd). `big` (a crit or
## a kill) makes a bigger mark and a pool. Spells set no blood kind, so they draw none.
func _bleed(kind: String, big: bool) -> void:
	if not def.bleeds or kind == "":
		return
	match kind:
		"cut":
			get_tree().call_group("blood_marks", "cut", cell, DungeonMap.player_cell, big)
		"crush":
			get_tree().call_group("blood_splash", "splash", big)


## A torch's fire struck a monster that fears it (MonsterDef.fears_fire): it flinches from the flame. A swing it had started is
## lost, its next blow comes LightConfig.recoil_delay later, and it backs off one tile, straight away from `from_cell`, if that tile
## is free and it can move. Returns whether it stepped back.
func recoil(from_cell: Vector2i) -> bool:
	return _back_off(from_cell) if def.fears_fire else false


## A perk makes it flinch (docs/combat_design.md "The flinch rule"): what a torch does to a monster that fears fire, for any monster of
## tier 1 or 2. Tougher ones, bosses and wall monsters stand their ground. Returns whether it flinched.
func flinch(from_cell: Vector2i) -> bool:
	if dying or def.tier > 2 or def.boss or def.wall_monster:
		return false
	_back_off(from_cell)
	return true


## A shock (the Spellsword's): the blow it was working up to is lost and its wait starts again. Nothing on a monster that is not swinging
## at all (held). Returns whether it lost one.
func lose_blow() -> bool:
	if dying or def.wall_monster or _status_flag("stops_attacking"):
		return false
	_swinging = false
	attack_cooldown = def.attack_interval
	return true


## It loses the blow it was winding up and gives ground if it can. Returns whether it stepped back.
func _back_off(from_cell: Vector2i) -> bool:
	if dying:
		return false
	var c: Resource = LightConfig.get_config()
	_swinging = false
	attack_cooldown = maxf(attack_cooldown, def.attack_interval * def.wind_up) + c.recoil_delay
	var away := cell - from_cell
	if not c.recoil_steps_back or not behaviour.moves() or _walking or _status_flag("stops_moving") or absi(away.x) + absi(away.y) != 1:
		return false
	if not _can_enter(cell + away):
		return false
	_step(away)
	move_wait = maxf(move_wait, def.step_interval)
	return true


## These frames with the last one repeated `extra` more times: a crit holds the hurt frame a moment longer.
func _held(frames: PackedInt32Array, extra: int) -> PackedInt32Array:
	var out := frames.duplicate()
	for i in extra:
		out.append(frames[frames.size() - 1])
	return out


## Free the tile at once (so the player can walk in), then sink into the floor. killer: the hero_index that struck the
## last blow (`by` in the result given to take_hit), or -1.
func _die(big := false, killer := -1) -> void:
	dying = true
	behaviour.died()
	for id in statuses.keys():
		remove_status(id, false)  # It dies held: no "released" news and no shatter.
	Events.send(get_tree(), "monster_killed", [def, cell, killer])
	_drop_loot(killer)
	_release_gas()
	_release_tiles()
	get_tree().call_group("corpses", "leave", def, behaviour.floor_cell())
	if def.merge_into != "" or def.split_into != "" or def.swarm_size > 1:  # A swarm slime: if it was the biggest, the swarm grows no more (slime_swarm.gd).
		get_tree().call_group("slime_swarm", "slime_died", self)
	if def.split_into != "":  # A merged swarm slime breaks into the tier below (slime_swarm.gd). (The Gloopocalypse has none: nothing comes out of him.)
		get_tree().call_group("slime_swarm", "split", def, cell, max_hp())
	get_tree().call_group("dungeon", "refresh")
	var tween := create_tween()
	if not def.death_frames.is_empty():  # Its own death: played through, the body left lying a moment, then gone.
		_play(def.death_frames, def.death_fps)
		if def.death_glow != Color(0, 0, 0):
			_shine()
		if def.death_hit_frame >= 0:
			get_tree().create_timer(def.death_hit_frame / maxf(def.death_fps, 0.01)).timeout.connect(_crash)
		tween.tween_interval(def.death_frames.size() / maxf(def.death_fps, 0.01) + def.death_linger)
	elif big:  # A crit that kills: it swells a little and hangs there before it goes down.
		tween.tween_property(sprite, "scale", sprite.scale * feel_cfg.crit_death_swell, 0.08).set_ease(Tween.EASE_OUT)
		tween.tween_interval(feel_cfg.crit_death_hold)
	else:
		tween.tween_interval(0.3)  # Let the hurt flash play first.
	if def.wall_monster and def.death_hit_frame < 0:  # It drops off its wall, out of sight below the view. (One that has crashed to the floor sinks there.)
		tween.tween_property(sprite, "position:y", sprite.position.y - 1.8, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(queue_free)
		return
	tween.tween_property(sprite, "scale:y", 0.0, 0.3).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(sprite, "position:y", 0.0, 0.3).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


## The light its death gives off (MonsterDef.death_glow), low over the floor, gone with the body. Only a look: it is not in "sprite_lights",
## so it does not count as light to fight by.
func _shine() -> void:
	var glow := OmniLight3D.new()
	glow.light_color = def.death_glow
	glow.light_energy = 0.0
	glow.omni_range = 4.0
	glow.position.y = 0.7
	add_child(glow)
	create_tween().tween_property(glow, "light_energy", 1.4, 0.8)


## Its body hits the floor (MonsterDef.death_hit_frame).
func _crash() -> void:
	if is_inside_tree():
		get_tree().call_group("audio", "play", def.death_sound)
		get_tree().call_group("combat_feel", "shake_by", 0.12, 0.4)


## Maybe leave something on this tile (MonsterDef.drop_item, drop_chance), rolled with the combat dice so tests
## can seed it. The dungeon puts it on the floor (a pile if something is already there).
func _drop_loot(killer := -1) -> void:
	if intruder or def.drop_item == null or def.drop_chance <= 0.0:
		return
	var chance: float = def.drop_chance
	var rolls := 1
	var party := get_tree().get_first_node_in_group("party")
	if party != null and party.has_method("party_perk_value"):
		chance = minf(1.0, chance * (1.0 + party.party_perk_value("drop_more")))  # Light fingers: half as often again.
		var by = party.member_by_hero(killer) if killer >= 0 else null
		if by != null:
			rolls += int(party.perk_value(by, "double_drop"))  # Second pocket: her kills roll twice.
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon == null:
		return
	for i in rolls:
		if CombatRules.rng().randf() >= chance:
			continue
		dungeon.place_item(behaviour.floor_cell(), ItemStack.wrap(def.drop_item))
		get_tree().call_group("hud", "show_message", "The %s leaves %s." % [def.display_name.to_lower(), def.drop_item.display_name.to_lower()])


## Its belly bursts (MonsterDef.burst_hp_percent, once): acid sprays every living hero if the party is near, and gas is left round it.
func _belly_burst() -> void:
	burst_done = true
	get_tree().call_group("hud", "show_message", "The %s's belly bursts. Acid sprays!" % def.display_name.to_lower())
	get_tree().call_group("audio", "play", def.burst_sound)
	_float_text("ACID!", Color(0.5, 0.72, 0.4), 0.3)
	var party := get_tree().get_first_node_in_group("party")
	var d: Vector2i = DungeonMap.player_cell - cell
	if party != null and maxi(absi(d.x), absi(d.y)) <= def.burst_radius:
		for m in party.bodies():
			if m.is_alive():
				party.hurt(m, CombatRules.rng().randi_range(def.burst_damage_min, def.burst_damage_max), "acid")
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon != null and dungeon.get("gas") != null:
		dungeon.gas.release(behaviour.floor_cell(), 1)


## Maybe let off toxic gas where it fell (MonsterDef.death_gas_chance and death_gas_radius), rolled with the combat dice.
func _release_gas() -> void:
	if def.death_gas_chance <= 0.0 or CombatRules.rng().randf() >= def.death_gas_chance:
		return
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon == null or dungeon.get("gas") == null:
		return
	dungeon.gas.release(behaviour.floor_cell(), def.death_gas_radius)
	get_tree().call_group("hud", "show_message", "The %s splits. Gas rolls out." % def.display_name.to_lower())


## Remove every tile this monster holds (it can hold two while mid-step).
func _release_tiles() -> void:
	for c in DungeonMap.occupied.keys():
		if DungeonMap.occupied[c] == self:
			DungeonMap.occupied.erase(c)


func _float_text(value: String, colour: Color, above := 0.0, size := 0, linger := false) -> void:
	var label := FloatingText.new()
	label.setup(value, colour, size, linger)
	# Parented to the dungeon, not the monster, so it outlives a monster that dies.
	var sideways := 0.0 if size > 0 else randf_range(-0.25, 0.25)  # Big text stays centred, where it fits the view.
	label.position = position + Vector3(sideways, _sprite_height() * 0.75 + above, 0.0)
	get_parent().add_child(label)


## A point just above the sprite's head, in world space: where its health bar hangs.
func bar_anchor() -> Vector3:
	var high := _sprite_height() * _squeeze
	if disguise_sprite != null:  # Over the chicken's head, not the monster's.
		high = disguise_sprite.pixel_size * disguise_sprite.texture.get_height()
	return global_position + Vector3(0.0, high + 0.08, 0.0)


func _sprite_height() -> float:
	return def.sheet.get_height() / def.rows() * def.pixel_size


# --------------------------------------------------------------------------
# Moving: what any behaviour can ask of the body
# --------------------------------------------------------------------------

## Its turn to move, now (the behaviour does this on its own clock; the slime swarm's rules hang on it, and tests call it).
func _on_tick() -> void:
	if not dying:
		behaviour.turn()


## Can it hurt the party from where it is?
func _can_strike() -> bool:
	return behaviour.can_strike()


func _next_to_player() -> bool:
	var d := DungeonMap.player_cell - cell
	return absi(d.x) + absi(d.y) == 1


## Monsters stop at walls and closed doors, and at other monsters and the player.
func _can_enter(target: Vector2i) -> bool:
	return not DungeonMap.is_blocked(target) and not DungeonMap.is_campfire(target) and not DungeonMap.is_brazier(target) and not DungeonMap.is_altar(target) and not DungeonMap.is_occupied(target) \
			and target != DungeonMap.player_cell and not DungeonMap.is_sealed(target) and not (def.fears_fire and _fire_at(target)) \
			and not _repelled_at(target)


## Is there fire on this tile (burning oil, a burning torch lying there)? A monster that fears fire will not step onto it.
func _fire_at(tile: Vector2i) -> bool:
	var dungeon := get_parent()
	return dungeon != null and dungeon.has_method("fire_at") and dungeon.fire_at(tile)


## Holy Light keeps an undead monster (not a boss) off the tiles beside the party.
func _repelled_at(tile: Vector2i) -> bool:
	if not DungeonMap.holy_light or not def.undead or def.boss:
		return false
	var d := tile - DungeonMap.player_cell
	return absi(d.x) + absi(d.y) == 1


## Does a curse zone's air stop fire catching on it (a doused monster will not catch there)?
func _flame_blocked() -> bool:
	var dungeon := get_parent()
	return dungeon != null and dungeon.has_method("flame_blocked") and dungeon.flame_blocked(cell)


## Claim the new tile at once (so nobody else can step in) and free the old
## tile when the move animation ends.
func _step(dir: Vector2i) -> void:
	var old := cell
	cell += dir
	DungeonMap.occupied[cell] = self
	_walking = true
	_walk_time = 0.0
	var tween := create_tween()
	tween.tween_property(self, "position", DungeonMap.cell_to_world(cell), ai_cfg.step_seconds)
	tween.tween_callback(func():
		_walking = false
		if _next_to_player():
			recovery_left = def.arrival_recovery  # Just stepped up: a moment before its wind-up can start.
		get_tree().call_group("traps", "monster_entered", self)  # An armed trap on this tile snaps (trap_field.gd).
		if DungeonMap.occupied.get(old) == self:
			DungeonMap.occupied.erase(old)
		get_tree().call_group("dungeon", "refresh"))  # Doors re-check who's standing in them.
