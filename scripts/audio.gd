extends Node
## The game's sound: effects and an ambient loop. One of these sits in each scene that makes
## noise (main.tscn, main_menu.tscn); other scripts never hold a reference to it, they call it
## through the group, like the HUD:
##
##     get_tree().call_group("audio", "play", "door_open")
##     get_tree().call_group("audio", "play", "hit", -3.0)          # a little quieter
##
## Sounds are WAV files in res://audio/sfx/ named for what they are (door_open.wav). Variants
## are name_2.wav, name_3.wav...: play("step") picks one of step, step_2, step_3 at random, and
## every play also shifts the pitch a little (CUES below), so repeats don't sound identical.
## The effects come from tools/audio/gen_sounds.py; replace any with a real recording of the same
## name. If a file is missing, play() just does nothing.
##
## Effects play on the SFX bus, the ambient loop on the Music bus; both volumes are in the Options
## screen (settings.gd). The node runs while the game is paused, so the end-screen jingles and
## the inventory's clicks sound.

const Settings := preload("res://scripts/settings.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const SpellEffectsConfig := preload("res://scripts/spell_effects_config.gd")

const SFX_DIR := "res://audio/sfx/"
const MUSIC_PATH := "res://audio/music/dark_heart.mp3"          # Walen, "Dark Heart" (freetouse.com): the background music; see audio/music/CREDITS.md.
const DEMO_MUSIC_PATH := "res://audio/music/encounter_with_darkness.mp3"  # Syouki Takahashi (Pixabay): the Demo Level's own track.
const CAMP_ZONE_ID := "res://levels/camp_zone.gd"  # The safe camp: whatever was playing carries on there.
const FALLBACK_MUSIC_PATH := "res://audio/music/dungeon_drone.wav"  # The old synthesised drone, if the track is missing.
const MUSIC_NODE := "BackgroundMusic"  # The one player, under the tree root, so the track carries on across the menu, a new game and a reload.
const VOICES := 12  # How many effects can sound at once; a new one takes over the oldest.

## How each sound behaves, when it differs from the default (0 dB, 4% pitch wobble, no gap):
##   db     volume offset      pitch  random pitch wobble (+/-, as a fraction)
##   gap    the shortest time before the same sound may play again (stops a held key machine-gunning it)
const CUES := {
	"step": {"db": -7.0, "pitch": 0.08, "gap": 0.12},
	"level_tick": {"db": -8.0, "gap": 0.05},
	"level_chime": {"db": -6.0, "gap": 0.5},
	"turn": {"db": -10.0, "gap": 0.1},
	"bump": {"db": -4.0, "gap": 0.45},
	"fireball": {"db": -3.0},
	"explosion": {"db": -1.0, "pitch": 0.05},
	"portcullis": {"db": -2.0, "pitch": 0.05},
	"ambush_scrape": {"db": -4.0, "pitch": 0.05},
	"skull_drop": {"db": -3.0, "pitch": 0.05},
	"bat_shriek": {"db": -4.0, "pitch": 0.05},
	"ambush_sting": {"db": -1.0, "pitch": 0.02},
	"rest_sting": {"db": -3.0, "pitch": 0.02},
	"rumble": {"db": -1.0, "pitch": 0.05},
	"song_marching": {"db": -5.0, "pitch": 0.0},  # A tune is never pitched about.
	"song_supper": {"db": -5.0, "pitch": 0.0},
	"song_patience": {"db": -5.0, "pitch": 0.0},
	"song_stop": {"db": -5.0, "pitch": 0.0},
	"shield_block": {"db": -3.0, "pitch": 0.05},
	"strum": {"db": -4.0, "pitch": 0.0},
	"raise_dead": {"db": -3.0, "pitch": 0.03},
	"life_drain": {"db": -3.0, "pitch": 0.05},
	"bone_armour": {"db": -3.0, "pitch": 0.05},
	"enchant_fire": {"db": -3.0, "pitch": 0.05},
	"enchant_frost": {"db": -3.0, "pitch": 0.05},
	"enchant_shock": {"db": -3.0, "pitch": 0.05},
	"shape_bear": {"db": -3.0, "pitch": 0.05},
	"shape_wolf": {"db": -3.0, "pitch": 0.05},
	"change_back": {"db": -3.0, "pitch": 0.05},
	"lay_on_hands": {"db": -3.0, "pitch": 0.03},
	"judgement": {"db": -3.0, "pitch": 0.03},
	"judgement_hit": {"db": -2.0, "pitch": 0.05},
	"vow_broken": {"db": -3.0, "pitch": 0.0},
	"vow_restored": {"db": -4.0, "pitch": 0.0},
	"poultice": {"db": -3.0, "pitch": 0.05},
	"reclaim": {"db": -3.0, "pitch": 0.05},
	"thunder": {"db": -2.0, "pitch": 0.08},
	"lightning": {"db": 0.0, "pitch": 0.05},  # Chain Lightning: the loudest cast.
	"door_open": {"db": -3.0},
	"door_close": {"db": -4.0},
	"hit": {"db": -2.0, "pitch": 0.1},
	"crit_hit": {"db": -1.0, "pitch": 0.05},
	"crit_hurt": {"db": -2.0, "pitch": 0.05},
	"fumble": {"db": -3.0, "pitch": 0.08},
	"whiff": {"db": -6.0, "pitch": 0.1},
	"swing": {"db": -5.0, "pitch": 0.1},
	"monster_attack": {"db": -4.0},
	"hero_hurt": {"db": -3.0, "pitch": 0.1},
	"pickup": {"db": -6.0},
	"trap_set": {"db": -6.0, "pitch": 0.05},
	"trap_snap": {"db": -2.0, "pitch": 0.06},
	"drop": {"db": -6.0},
	"ui_click": {"db": -8.0, "pitch": 0.0, "gap": 0.03},
	"ui_swap": {"db": -6.0, "pitch": 0.0},
	"level_complete": {"pitch": 0.0},
	"game_over": {"pitch": 0.0},
}
const DEFAULT_PITCH_WOBBLE := 0.04

## Start the ambient loop on _ready. A scene can turn it off (or change its level) in the editor.
@export var music_on := true
@export var music_db := -10.0  # A mastered track is far louder than the old drone: sit it well down (the Options slider and the Music bus do the rest).

var library := {}      # name -> Array of AudioStream (the variants)
var voices: Array[AudioStreamPlayer] = []
var next_voice := 0
var last_played := {}  # name -> time (msec) it last sounded, for the gaps
var played: Array = [] # the last 64 names played, newest last (tests and debugging read this)
var music: AudioStreamPlayer
var _music_fade: Tween


func _ready() -> void:
	add_to_group("audio")
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.apply()  # Creates the Music and SFX buses and applies the saved volumes.
	_load_library()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = Settings.SFX_BUS
		add_child(p)
		voices.append(p)
	if music_on:
		start_music()


## Find every WAV in the sound folder and group the variants under their base name.
func _load_library() -> void:
	var dir := DirAccess.open(SFX_DIR)
	if dir == null:
		return
	var seen := {}
	for f in dir.get_files():
		# An exported game lists "name.wav.import" or "name.wav.remap" instead of the plain name.
		f = f.trim_suffix(".remap").trim_suffix(".import")
		if not f.ends_with(".wav") or seen.has(f):
			continue  # (The editor lists both name.wav and name.wav.import: load it once.)
		seen[f] = true
		var stream: AudioStream = load(SFX_DIR + f)
		if stream == null:
			continue
		var base := f.get_basename()
		var variant := RegEx.create_from_string("^(.*)_\\d+$").search(base)
		if variant:
			base = variant.get_string(1)
		library.get_or_add(base, []).append(stream)


func has_sound(sound: String) -> bool:
	return library.has(sound)


func variants(sound: String) -> int:
	return library[sound].size() if library.has(sound) else 0


## Play a sound effect by name. volume_db adds to the sound's own level, pitch multiplies its speed.
func play(sound: String, volume_db := 0.0, pitch := 1.0, bus := Settings.SFX_BUS) -> void:
	if not library.has(sound):
		return
	var cue: Dictionary = CUES.get(sound, {})
	var now := Time.get_ticks_msec()
	if now - last_played.get(sound, -100000) < int(cue.get("gap", 0.0) * 1000.0):
		return
	last_played[sound] = now
	var options: Array = library[sound]
	var voice := _free_voice()
	voice.bus = bus
	voice.stream = options[randi() % options.size()]
	voice.volume_db = volume_db + float(cue.get("db", 0.0))
	voice.pitch_scale = pitch * (1.0 + randf_range(-1.0, 1.0) * float(cue.get("pitch", DEFAULT_PITCH_WOBBLE)))
	voice.play()
	played.append(sound)
	if played.size() > 64:
		played.pop_front()


## Play a sound from a side of the party: "left" and "right" are panned, "behind" is muffled (stereo has no behind), and
## anything else is the plain effects bus.
func play_from(sound: String, side: String, volume_db := 0.0, pitch := 1.0) -> void:
	play(sound, volume_db, pitch, _side_bus(side))


## The bus for that side, made the first time it is wanted. Each sends to SFX, so the Effects volume still applies.
func _side_bus(side: String) -> String:
	if side not in ["left", "right", "behind"]:
		return Settings.SFX_BUS
	var bus_name := "SFX " + side.capitalize()
	if AudioServer.get_bus_index(bus_name) != -1:
		return bus_name
	Settings.ensure_buses()
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, Settings.SFX_BUS)
	var c: Resource = SpellEffectsConfig.get_config()
	if side == "behind":
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = c.hit_sound_behind_cutoff
		AudioServer.add_bus_effect(i, filter)
	else:
		var panner := AudioEffectPanner.new()
		panner.pan = -c.hit_sound_pan if side == "left" else c.hit_sound_pan
		AudioServer.add_bus_effect(i, panner)
	return bus_name


## An idle voice, or the one that has been sounding longest.
func _free_voice() -> AudioStreamPlayer:
	for v in voices:
		if not v.playing:
			return v
	next_voice = (next_voice + 1) % voices.size()
	return voices[next_voice]


## The track this scene wants: the Demo Level has its own; the menu and every other level have the game's. "" means keep
## whatever is playing (the safe camp, which both New Game and the demo visit).
func wanted_track() -> String:
	var parent := get_parent()
	if parent != null and parent.scene_file_path.ends_with("main_menu.tscn"):
		return MUSIC_PATH  # (The level in use may still be the one just left.)
	if parent != null and parent.scene_file_path.ends_with("party_screen.tscn"):
		return ""  # The menu's music carries on; the level brings its own.
	if DungeonMap.level_id == CAMP_ZONE_ID:
		return ""
	return DEMO_MUSIC_PATH if DungeonMap.level_id in DungeonMap.DEMO_LEVELS else MUSIC_PATH


func start_music() -> void:
	var root := get_tree().root
	var shared := root.get_node_or_null(MUSIC_NODE)
	var track := wanted_track()
	if shared is AudioStreamPlayer and shared.playing and (track == "" or shared.get_meta("track", "") == track):
		if shared.has_meta("ducked"):  # Left in the middle of an ambush's build-up.
			music = shared
			unduck(1.0)
		music = shared  # Already playing the right thing (we came from another scene): no restart, no new fade.
		return
	if track == "":
		track = MUSIC_PATH
	var stream: AudioStream = _music_stream(track)
	if stream == null:
		return
	if shared is AudioStreamPlayer:
		music = shared
	else:
		music = AudioStreamPlayer.new()
		music.name = MUSIC_NODE
		music.bus = Settings.MUSIC_BUS
		music.process_mode = Node.PROCESS_MODE_ALWAYS  # The inventory, the pause menu and the camp pause the game, not the music.
		root.add_child.call_deferred(music)
	music.set_meta("track", track)
	music.stream = stream
	_play_music.call_deferred(music, music_db)


## A track (looped, a copy so the imported resource is untouched), else the old drone.
func _music_stream(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		var track = load(path)
		if track is AudioStreamMP3:
			var looped: AudioStreamMP3 = track.duplicate()
			looped.loop = true
			return looped
	if not ResourceLoader.exists(FALLBACK_MUSIC_PATH):
		return null
	var stream: AudioStreamWAV = (load(FALLBACK_MUSIC_PATH) as AudioStreamWAV).duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD  # Whatever the import settings say.
	stream.loop_begin = 0
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)  # In samples. (Not data.size(): the import may compress the data.)
	return stream


func _play_music(player: AudioStreamPlayer, db: float) -> void:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	player.volume_db = -40.0
	player.play()
	create_tween().tween_property(player, "volume_db", db, 2.0)  # Fade in, so the track never starts with a bang.


## The music fades away (an ambush's build-up)...
func duck(seconds: float) -> void:
	if music != null and is_instance_valid(music) and music.is_inside_tree():
		music.set_meta("ducked", true)
		_fade(-50.0, seconds)


## ...and comes back.
func unduck(seconds: float) -> void:
	if music != null and is_instance_valid(music) and music.is_inside_tree():
		music.remove_meta("ducked")
		_fade(music_db, seconds)


func _fade(db: float, seconds: float) -> void:
	if _music_fade != null:
		_music_fade.kill()
	_music_fade = music.create_tween()
	_music_fade.tween_property(music, "volume_db", db, seconds)


func stop_music() -> void:
	if music != null:
		music.stop()
