extends Node3D
## A monster: occupies one tile, blocks movement, shown as a billboard sprite.
## It moves on its own clock (MonsterDef.step_interval; nothing the party does resets it). If the
## player is within sight_range tiles with a clear line of sight it chases them, otherwise it wanders.
## Never diagonal. Next to the party it stops moving and attacks every attack_interval seconds.
## Pacing (all on the MonsterDef): a reaction_delay before it follows a party that stepped out of
## reach, an arrival_recovery after it steps up before its wind-up starts, and flanking only after
## flank_after seconds held back, one monster at a time (data/monster_ai.tres; see "Movement AI").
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
const MonsterBolt := preload("res://scripts/monster_bolt.gd")

const DAMAGE_COLOUR := Color(0.961, 0.812, 0.502)  # Palette torch_300.
const MISS_COLOUR := Color(0.667, 0.663, 0.706)   # Palette stone_100.

## Per sheet: for each frame, how many transparent rows lie below its lowest opaque pixel. A
## monster stands with that pixel on the floor, so art with empty space under the feet (or a
## puddle that does not reach the frame's bottom) does not float. Computed once per sheet.
static var _foot_gap_cache := {}

const DIRS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0),
]

## The monsters allowed to go round to another side of the party right now (at most max_flankers).
static var _passes: Array = []

const BURNING := "res://data/statuses/burning.tres"  # What a doused monster becomes when fire touches it (2 a second for 3 s).
var feel_cfg: Resource = FeelConfigScript.get_config()  # data/combat_feel.tres
var ai_cfg: Resource = AiConfigScript.get_config()      # data/monster_ai.tres
var def: Resource  # The MonsterDef.
var move_wait := 0.0       # Seconds until its next move, on its own clock.
var recovery_left := 0.0   # Arrival recovery left: its attack can't start until this runs out.
var held_back := 0.0       # Seconds it has been queued behind a monster already at the party (flank_after unlocks a pass).
var shout_wait := 0.0      # Seconds until it may shout again (MonsterDef.shout_range).
var web_wait := 0.0        # Seconds until it may spit another web (MonsterDef.web_range).
var grab_wait := 0.0       # Seconds until it may grab again (MonsterDef.grab_range).
var gripping := false      # Its tentacles hold the party now (Party.grab_party); Party.release_grab clears it.
var grip_damage := 0       # Damage the party has done to it since it took hold (MonsterDef.grab_break_damage).
var blows_struck := 0      # Attacks it has made (read by tests).
var _was_in_reach := false
var _queued := false       # Its last move found it held back (see _chase_dir).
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
var holds_ground := false  # It does not wander: it stands where it is until it sees the party (a level entry with "holds": true; saved).
var _swinging := false  # The attack animation is playing and the blow lands when attack_cooldown runs out (see _begin_swing).


## Call before adding to the tree.
func setup(monster_def: Resource, start_cell: Vector2i) -> void:
	def = monster_def
	cell = start_cell
	zone = DungeonMap.tuning.zone_of(start_cell) if DungeonMap.tuning != null else -1
	hp = max_hp()


## Its HP and fighting numbers at the party's level (Levelling.monster_level): read these, not the shared MonsterDef.
func max_hp() -> int:
	if max_hp_override > 0:
		return max_hp_override
	var most := Levelling.monster_max_hp(def)
	return most if zone < 0 or DungeonMap.tuning == null else DungeonMap.tuning.scale_hp(most, zone)


func scaled() -> Object:
	var numbers := Levelling.monster_stats(def)
	if zone >= 0 and DungeonMap.tuning != null:
		DungeonMap.tuning.scale_damage(numbers, zone)
	return numbers


func _ready() -> void:
	position = DungeonMap.cell_to_world(cell)
	add_to_group("monsters")
	DungeonMap.occupied[cell] = self
	attack_cooldown = def.attack_interval * def.wind_up
	move_wait = randf_range(0.1, def.step_interval)  # Stagger so monsters don't move in step.

	sprite = Sprite3D.new()
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.texture = def.sheet
	sprite.hframes = def.hframes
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


func _exit_tree() -> void:
	_release_tiles()
	_drop_pass()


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
	web_wait = maxf(0.0, web_wait - delta)
	grab_wait = maxf(0.0, grab_wait - delta)
	if gripping and (_status_flag("stops_attacking") or _status_flag("stops_moving")):  # Held (Hold Monster, a trap): the grip goes slack.
		get_tree().call_group("party", "release_grab", "slack")
	shout_wait = maxf(0.0, shout_wait - delta)
	# The party slipped out of reach: a beat before it follows. This only ever pushes the next move later.
	var in_reach := _can_strike()
	if _was_in_reach and not in_reach:
		move_wait = maxf(move_wait, def.reaction_delay)
	held_back = held_back + delta if _queued else 0.0
	if is_merging:
		return  # (Part of a merge that happens at the end of this frame: no step, no blow.)
	if not _status_flag("stops_moving"):  # Held: the move clock pauses.
		move_wait -= delta / _status_scale("move_time_scale")
		if move_wait <= 0.0:
			move_wait = def.step_interval
			_on_tick()
			if dying:
				return  # (A swarm slime that merged on its turn is gone.)
	_was_in_reach = _can_strike()
	_fight(delta)


## Attack while next to the party. Never while a step is animating or during the arrival recovery after one, so it can't step
## up and strike in the same moment; the wind-up (MonsterDef.wind_up) is held until both are over. A status that stops attacks
## (held) pauses the attack clock where it is and cancels a swing in progress.
func _fight(delta: float) -> void:
	if _status_flag("stops_attacking"):
		if _swinging:
			_swinging = false
			_one_shot = PackedInt32Array()
			attack_cooldown = maxf(attack_cooldown, _hit_delay())  # The swing starts again from the top when it is free.
		return
	var in_reach := _can_strike()
	if in_reach and not _walking and recovery_left <= 0.0:
		attack_cooldown -= delta / _status_scale("attack_time_scale")
		# The swing starts early enough that its impact frame appears just as the blow lands (see _begin_swing).
		if not _swinging and attack_cooldown <= _hit_delay():
			_begin_swing()
		if attack_cooldown <= 0.0:
			_attack()
		return
	if not in_reach:
		_swinging = false  # The party moved away: no blow comes of it.
		recovery_left = 0.0
	elif not _walking:
		recovery_left -= delta
	attack_cooldown = maxf(attack_cooldown, def.attack_interval * def.wind_up)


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
	return {"def": def.resource_path, "cell": [cell.x, cell.y], "zone": zone, "hp": hp, "attack_cooldown": attack_cooldown,
			"statuses": list, "boss_seen": _boss_seen, "smelled": smelled, "holds": holds_ground, "burst": burst_done, "max_hp": max_hp_override, "size": swarm_size}


## The part of a saved monster the dungeon's spawn_monster does not set (kind, tile, hp and attack timer it does).
func load_state(d: Dictionary) -> void:
	max_hp_override = int(d.get("max_hp", 0))  # (A merged swarm slime's own maximum; an older save has none.)
	swarm_size = int(d.get("size", 0))
	zone = int(d.get("zone", zone))  # (It may have been lured out of the one it belongs to.)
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
			var fw: int = image.get_width() / maxi(1, def.hframes)
			for f in def.hframes:
				rows = maxi(rows, image.get_region(Rect2i(f * fw, 0, fw, image.get_height())).get_used_rect().size.y)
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
	var gaps := _foot_gaps()
	sprite.offset.y = -float(gaps[i]) if i < gaps.size() else 0.0


func _foot_gaps() -> PackedInt32Array:
	var key: String = def.sheet.resource_path if def.sheet.resource_path != "" else str(def.sheet.get_instance_id())
	if _foot_gap_cache.has(key):
		return _foot_gap_cache[key]
	var gaps := PackedInt32Array()
	var image: Image = def.sheet.get_image()
	if image != null:
		var fw: int = image.get_width() / maxi(1, def.hframes)
		for f in def.hframes:
			var gap := image.get_height()
			for row in range(image.get_height() - 1, -1, -1):
				var seen := false
				for x in fw:
					if image.get_pixel(f * fw + x, row).a > 0.5:
						seen = true
						break
				if seen:
					gap = image.get_height() - 1 - row
					break
			gaps.append(gap if gap < image.get_height() else 0)
	_foot_gap_cache[key] = gaps
	return gaps


## A frame number from the definition, kept inside the sheet (a definition listing a frame the
## sheet doesn't have shows the nearest one instead of erroring).
func _frame(i: int) -> int:
	return clampi(i, 0, maxi(0, def.hframes - 1))


## A merged swarm slime appearing: its PixelLab forming clip (MonsterDef.form_frames, a puddle rising into the slime) plays, and it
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

func _next_to_player() -> bool:
	var d := DungeonMap.player_cell - cell
	return absi(d.x) + absi(d.y) == 1


## Can it attack the party now: standing next to it, or (a caster, MonsterDef.ranged_range above 1) on the same row or column within range
## with a clear line. A monster that can strike stops moving and fights.
func _can_strike() -> bool:
	if _next_to_player():
		return true
	if def.ranged_range <= 1:
		return false
	var d := DungeonMap.player_cell - cell
	if d.x != 0 and d.y != 0:
		return false
	return absi(d.x) + absi(d.y) <= def.ranged_range and DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell)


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


## Seconds from the start of the attack animation to the frame where the blow lands (MonsterDef.attack_hit_frame): the
## swing's anticipation. 0 for a monster with no attack animation.
func _hit_delay() -> float:
	if def.attack_frames.is_empty():
		return 0.0
	var hit: int = def.attack_hit_frame if def.attack_hit_frame >= 0 else def.attack_frames.size() / 2
	return float(clampi(hit, 0, def.attack_frames.size() - 1)) / maxf(def.attack_fps, 0.01)


## Start the attack animation, so that its impact frame is on screen the moment the damage, the red flash and the
## screen shake arrive (_attack): the blow comes `_hit_delay()` seconds after this. The rhythm of attacks is unchanged
## (attack_interval), only the animation leads it; a monster that was late to begin waits for the impact frame.
func _begin_swing() -> void:
	_swinging = true
	attack_cooldown = maxf(attack_cooldown, _hit_delay())
	if not def.attack_frames.is_empty():
		_play(def.attack_frames, def.attack_fps)


## The blow lands: sound, damage and everything that follows (flash, shake, jolt) happen here, together, on the impact frame.
func _attack() -> void:
	attack_cooldown = def.attack_interval
	_swinging = false
	blows_struck += 1
	if def.ranged_range > 0:
		_cast()
		return
	get_tree().call_group("party", "cue_attack_from", self)
	get_tree().call_group("party", "take_hit_from", self)


## May it spit a web now (MonsterDef.web_range): a web ready, the party 2 to web_range tiles away on its row or column with a clear line, not already
## stuck in one, and nothing holding the monster still or stopping its attacks.
func _can_web() -> bool:
	if def.web_range <= 1 or web_wait > 0.0 or _walking or dying:
		return false
	if _status_flag("stops_attacking") or _status_flag("stops_moving"):
		return false
	var party := get_tree().get_first_node_in_group("party")
	if party != null and party.has_method("is_webbed") and party.is_webbed():
		return false
	var d := DungeonMap.player_cell - cell
	if d.x != 0 and d.y != 0:
		return false
	var tiles := absi(d.x) + absi(d.y)
	return tiles >= 2 and tiles <= def.web_range and DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell)


## A shout is ready and the party is in earshot but not yet at its side, and he is squarely in line with it (the same row or column, a clear line: he
## roars AT the party, never from a diagonal or round a corner) (not held, not stopped).
func _can_shout(distance: int) -> bool:
	if def.shout_range <= 0 or shout_wait > 0.0 or _walking or dying or distance < 2 or distance > def.shout_range:
		return false
	var d := DungeonMap.player_cell - cell
	if (d.x != 0 and d.y != 0) or not DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell):
		return false
	return not (_status_flag("stops_attacking") or _status_flag("stops_moving"))


## Stand and bellow: the shout animation (rearing back, then the roar held), the sound starting with the rearing (its own breath in leads to the bellow),
## and from the roar frame the shake and the speed lines for as long as the roar lasts. It deals no damage.
func _begin_shout() -> void:
	shout_wait = def.shout_interval
	if def.shout_sound != "":
		get_tree().call_group("audio", "play", def.shout_sound)
	var delay: float = def.shout_seconds  # Until the roar itself; the animation (if any) leads it, as an attack's does.
	var total: float = def.shout_seconds
	if not def.shout_frames.is_empty():
		_play(def.shout_frames, def.shout_fps)
		var hit: int = def.shout_hit_frame if def.shout_hit_frame >= 0 else def.shout_frames.size() / 2
		delay = float(clampi(hit, 0, def.shout_frames.size() - 1)) / maxf(def.shout_fps, 0.01)
		total = float(def.shout_frames.size()) / maxf(def.shout_fps, 0.01)
	move_wait = maxf(move_wait, total + 0.4)
	get_tree().create_timer(delay).timeout.connect(_shout)


func _shout() -> void:
	if dying or not is_inside_tree():
		return
	var seconds := shout_roar_seconds()
	get_tree().call_group("combat_feel", "shake_by", def.shout_shake, seconds)
	get_tree().call_group("shout_overlay", "play", seconds)


## How long the roar itself lasts: the frames from the roar frame on (`shout_roar_frames`) at `shout_fps`, else 0.9 s.
func shout_roar_seconds() -> float:
	if def.shout_roar_frames > 0:
		return float(def.shout_roar_frames) / maxf(def.shout_fps, 0.01)
	return 0.9


## May it grab now (MonsterDef.grab_range): a grab ready, the party 2 to grab_range tiles away on its row or column with a clear line and every tile
## between free to be dragged over, the party not already held or webbed, and nothing holding the monster still or stopping its attacks.
func _can_grab() -> bool:
	if def.grab_range <= 1 or grab_wait > 0.0 or _walking or dying or gripping:
		return false
	if _status_flag("stops_attacking") or _status_flag("stops_moving"):
		return false
	var party := get_tree().get_first_node_in_group("party")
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
		get_tree().call_group("audio", "play", def.grab_sound)
	var frames: PackedInt32Array = def.grab_frames if not def.grab_frames.is_empty() else def.attack_frames
	var fps: float = def.grab_fps if not def.grab_frames.is_empty() else def.attack_fps
	var delay := _hit_delay()
	var total := delay
	if not frames.is_empty():
		_play(frames, fps)
		if not def.grab_frames.is_empty():
			var hit: int = def.grab_hit_frame if def.grab_hit_frame >= 0 else frames.size() / 2
			delay = float(clampi(hit, 0, frames.size() - 1)) / maxf(fps, 0.01)
		total = float(frames.size()) / maxf(fps, 0.01)
	move_wait = maxf(move_wait, total + 0.4)
	get_tree().create_timer(delay).timeout.connect(_grab_lands)


## The tentacles reach the party, if it is still in line with nothing in the way (a party that stepped aside, or a monster that died or was held,
## grabs nobody): the party is dragged to the tile in front of the monster and held (Party.grab_party).
func _grab_lands() -> void:
	if dying or not is_inside_tree() or _status_flag("stops_attacking") or _status_flag("stops_moving"):
		return
	if not _grab_line_clear():
		return
	var d := DungeonMap.player_cell - cell
	var party := get_tree().get_first_node_in_group("party")
	if party != null and party.has_method("grab_party") and party.grab_party(self, cell + Vector2i(signi(d.x), signi(d.y))):
		gripping = true
		grip_damage = 0


## Start a web: the attack animation, and the web leaves on its impact frame (_spit_web). It does not step meanwhile.
func _begin_web() -> void:
	web_wait = def.web_interval
	if not def.attack_frames.is_empty():
		_play(def.attack_frames, def.attack_fps)
	var delay := _hit_delay()
	move_wait = maxf(move_wait, delay + 0.5)
	get_tree().create_timer(delay).timeout.connect(_spit_web)


## The web leaves the monster for the party, if the line is still clear (a party that stepped out of line, or a monster that died, spits nothing).
func _spit_web() -> void:
	if dying or not is_inside_tree():
		return
	var d := DungeonMap.player_cell - cell
	if (d.x != 0 and d.y != 0) or not DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell):
		return
	var tiles := maxi(1, absi(d.x) + absi(d.y))
	var travel: float = tiles * def.web_seconds_per_tile
	if def.web_sound != "":
		get_tree().call_group("audio", "play", def.web_sound)
	if def.web_effect != "" and is_instance_valid(get_parent()):
		var bolt := MonsterBolt.new()
		get_parent().add_child(bolt)
		var start: Vector3 = (sprite.global_position if sprite != null else global_position) + Vector3(0, 0.15, 0)
		var toward := Vector3(-d.x, 0.0, -d.y) * 0.4
		bolt.launch(def.web_effect, start, DungeonMap.cell_to_world(DungeonMap.player_cell) + Vector3(0, 1.0, 0) + toward, travel, Color(1.0, 1.0, 1.05), Color(0.75, 0.8, 0.95), 0.6)
	get_tree().create_timer(travel).timeout.connect(_web_lands)


## The web arrives (a monster that died while it flew takes it with it): the party is stuck.
func _web_lands() -> void:
	if dying or not is_inside_tree():
		return
	get_tree().call_group("party", "web_party", self)


## A caster's attack: a bolt leaves now (a picture flying to the party and the cast sound) and does its damage when it arrives. A caster
## that dies before it arrives takes the bolt with it.
func _cast() -> void:
	var d := DungeonMap.player_cell - cell
	var tiles := maxi(1, absi(d.x) + absi(d.y))
	var travel: float = tiles * def.ranged_seconds_per_tile
	if def.cast_sound != "":
		get_tree().call_group("audio", "play", def.cast_sound)
	if def.bolt_effect != "" and is_inside_tree():
		var bolt := MonsterBolt.new()
		get_parent().add_child(bolt)
		var start: Vector3 = (sprite.global_position if sprite != null else global_position) + Vector3(0, 0.15, 0)
		var toward := Vector3(-d.x, 0.0, -d.y) * 0.4  # (Stops a little short of the camera.)
		bolt.launch(def.bolt_effect, start, DungeonMap.cell_to_world(DungeonMap.player_cell) + Vector3(0, 1.0, 0) + toward, travel)
	get_tree().create_timer(travel).timeout.connect(_bolt_lands)


## The bolt arrives: the hit, with everything that follows from it (sound, flash, shake), exactly as a blow landing.
func _bolt_lands() -> void:
	if dying or not is_inside_tree():
		return
	get_tree().call_group("party", "cue_attack_from", self)
	get_tree().call_group("party", "take_hit_from", self)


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
	Events.send(get_tree(), "monster_hurt", [self, mini(maxi(hp, 0), int(result.damage)), int(result.get("by", -1))])
	hp -= result.damage
	get_tree().call_group("enemy_bars", "monster_hit", self, result.damage, crit)
	if gripping and hp > 0:  # Hurt it enough and the tentacles let go (MonsterDef.grab_break_damage).
		grip_damage += result.damage
		if def.grab_break_damage > 0 and grip_damage >= def.grab_break_damage:
			get_tree().call_group("party", "release_grab", "broken")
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
	if dying or _status_flag("stops_attacking"):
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
	if not c.recoil_steps_back or _walking or _status_flag("stops_moving") or absi(away.x) + absi(away.y) != 1:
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
	if gripping:  # Its tentacles go limp with it.
		get_tree().call_group("party", "release_grab", "dead")
	for id in statuses.keys():
		remove_status(id, false)  # It dies held: no "released" news and no shatter.
	Events.send(get_tree(), "monster_killed", [def, cell, killer])
	_drop_loot(killer)
	_release_gas()
	_release_tiles()
	get_tree().call_group("corpses", "leave", def, cell)
	if def.merge_into != "" or def.split_into != "" or def.swarm_size > 1:  # A swarm slime: if it was the biggest, the swarm grows no more (slime_swarm.gd).
		get_tree().call_group("slime_swarm", "slime_died", self)
	if def.split_into != "":  # A merged swarm slime breaks into the tier below (slime_swarm.gd). (The Gloopocalypse has none: nothing comes out of him.)
		get_tree().call_group("slime_swarm", "split", def, cell, max_hp())
	get_tree().call_group("dungeon", "refresh")
	var tween := create_tween()
	if not def.death_frames.is_empty():  # Its own death: played through, the body left lying a moment, then gone.
		_play(def.death_frames, def.death_fps)
		tween.tween_interval(def.death_frames.size() / maxf(def.death_fps, 0.01) + def.death_linger)
	elif big:  # A crit that kills: it swells a little and hangs there before it goes down.
		tween.tween_property(sprite, "scale", sprite.scale * feel_cfg.crit_death_swell, 0.08).set_ease(Tween.EASE_OUT)
		tween.tween_interval(feel_cfg.crit_death_hold)
	else:
		tween.tween_interval(0.3)  # Let the hurt flash play first.
	tween.tween_property(sprite, "scale:y", 0.0, 0.3).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(sprite, "position:y", 0.0, 0.3).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


## Maybe leave something on this tile (MonsterDef.drop_item, drop_chance), rolled with the combat dice so tests
## can seed it. The dungeon puts it on the floor (a pile if something is already there).
func _drop_loot(killer := -1) -> void:
	if def.drop_item == null or def.drop_chance <= 0.0:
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
		dungeon.place_item(cell, ItemStack.wrap(def.drop_item))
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
		dungeon.gas.release(cell, 1)


## Maybe let off toxic gas where it fell (MonsterDef.death_gas_chance and death_gas_radius), rolled with the combat dice.
func _release_gas() -> void:
	if def.death_gas_chance <= 0.0 or CombatRules.rng().randf() >= def.death_gas_chance:
		return
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon == null or dungeon.get("gas") == null:
		return
	dungeon.gas.release(cell, def.death_gas_radius)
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
	return def.sheet.get_height() * def.pixel_size


# --------------------------------------------------------------------------
# Movement AI
# --------------------------------------------------------------------------

## One move, on the monster's own clock (_process): hold position next to the party, chase if it's close and visible,
## else wander.
func _on_tick() -> void:
	if dying:
		return
	_queued = false
	if _status_flag("flees"):  # A polymorphed chicken: it only runs.
		_flee()
		return
	if _repelled_at(cell) and _back_away():  # The holy light: it will not stay at the party's side (cornered, it fights).
		return
	var swarm: Node = get_tree().get_first_node_in_group("slime_swarm") if def.merge_into != "" else null
	if _can_strike():
		get_tree().call_group("fight_tracker", "noticed", self)  # (Keeps the fight on while it stands at the party's side.)
		if _others_at(_around_party()).is_empty():
			_drop_pass()  # It is simply the one at the party now: another may earn a pass.
		if swarm != null:
			swarm.log_attack(self)  # A swarm slime at the party fights: it does not run off to merge mid-fight.
		return
	if swarm != null:  # A swarm slime merges with any it touches, or regroups with others a short walk away (slime_swarm.gd).
		var plan: Dictionary = swarm.take_turn(self)
		if plan.state == "merge":
			return  # (It is part of a merge that happens at the end of the frame.)
		if plan.state == "regroup":
			if plan.dir != Vector2i.ZERO:
				_swinging = false
				_step(plan.dir)
			return
	var to_player := DungeonMap.player_cell - cell
	var distance := absi(to_player.x) + absi(to_player.y)
	var dir := Vector2i.ZERO
	if distance <= def.sight_range and DungeonMap.has_line_of_sight(cell, DungeonMap.player_cell):
		get_tree().call_group("fight_tracker", "noticed", self)
		if def.boss and not _boss_seen:  # The party's first look at a boss: one quick exchange before the fight (banter "boss_seen").
			_boss_seen = true
			get_tree().call_group("banter", "event", "boss_seen", {"monster": def.display_name})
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
		dir = Vector2i.ZERO if holds_ground else _wander_dir()
	if dir != Vector2i.ZERO:
		_step(dir)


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
		if m != null and m != self and is_instance_valid(m) and not m.dying and not out.has(m):
			out.append(m)
	return out


## The first step of a shortest path to the nearest tile in `goals` (a set), through tiles it could enter and not through
## `keep_off` (a set). Of goals equally near, the tile in front of the party wins. ZERO if none is within path_radius.
func _path_dir(goals: Dictionary, keep_off: Dictionary) -> Vector2i:
	if goals.is_empty():
		return Vector2i.ZERO
	var front := DungeonMap.player_cell + _party_forward()
	var radius: int = ai_cfg.path_radius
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
			if dist.has(n) or not _can_enter(n) or (keep_off.has(n) and not goals.has(n)):
				continue
			dist[n] = dc + 1
			first[n] = d if c == cell else first[c]
			frontier.append(n)
	return first[best] if best_d >= 0 else Vector2i.ZERO


## The grid direction the party faces (DIRS order, the same as the player's).
func _party_forward() -> Vector2i:
	var player := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	return DIRS[int(player.facing) % 4] if player != null else Vector2i.ZERO


func _has_pass() -> bool:
	return _passes.has(self)


## Take a flank pass if fewer than max_flankers are out.
func _take_pass() -> bool:
	if _has_pass():
		return true
	_passes = _passes.filter(func(m): return is_instance_valid(m) and not m.dying and m.is_inside_tree())
	if _passes.size() >= int(ai_cfg.max_flankers):
		return false
	_passes.append(self)
	return true


func _drop_pass() -> void:
	_passes.erase(self)


## A random open neighbouring direction, or stand still sometimes.
func _wander_dir() -> Vector2i:
	if randf() < ai_cfg.wander_pause:
		return Vector2i.ZERO
	var dirs := DIRS.duplicate()
	dirs.shuffle()
	for dir in dirs:
		if _can_enter(cell + dir):
			return dir
	return Vector2i.ZERO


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


## Run from the party (a status that flees: the polymorph chicken): one step to the free tile that puts it furthest away, if any
## is further than where it stands; cornered, it stays where it is (it cannot attack while polymorphed).
func _flee() -> void:
	if _walking or _status_flag("stops_moving"):
		return
	var here := cell - DungeonMap.player_cell
	var best := Vector2i.ZERO
	var best_far := absi(here.x) + absi(here.y)
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var d: Vector2i = cell + dir - DungeonMap.player_cell
		var far := absi(d.x) + absi(d.y)
		if far > best_far and _can_enter(cell + dir):
			best = dir
			best_far = far
	if best != Vector2i.ZERO:
		_swinging = false
		_step(best)


## Standing beside the party when the holy light shines: step back a tile, away from it, if it can. Returns whether it did.
func _back_away() -> bool:
	if _walking or _status_flag("stops_moving"):
		return false
	var away := cell - DungeonMap.player_cell
	var tries := [away]
	for dir in [Vector2i(away.y, away.x), Vector2i(-away.y, -away.x)]:
		tries.append(dir)
	for dir in tries:
		if _can_enter(cell + dir):
			_swinging = false
			_step(dir)
			move_wait = maxf(move_wait, def.step_interval)
			return true
	return false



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
