extends SubViewportContainer
## The 3D dungeon view: a SubViewport (ui_layout.VIEW_SOURCE, 416x260) shown 1:1 in the top-left of
## the screen with nearest-neighbour filtering, so the dungeon stays crisp however the window is
## scaled. (It used to be rendered at 208x130 and enlarged 2x by `stretch_shrink = 2`; with
## `stretch_shrink = 1` its pixels are the screen pixels.)
##
## World clicks (picking up and putting down floor items) arrive here as ordinary GUI events on
## the container, in screen coordinates, and are passed on to the player. Going through the GUI
## (rather than forwarding raw input into the SubViewport) keeps the mouse position in the
## 640x360 space the rest of the HUD uses: the view's own pixel is the screen pixel.
##
## Anything drawn above this (the frame, the log, the arrows, the party) sits on a higher canvas
## layer and takes its own clicks first, so only clicks that land on the picture reach here.

const UiLayout := preload("res://scripts/ui_layout.gd")
const PaletteFilter := preload("res://scripts/palette_filter.gd")
const Shockwave := preload("res://scripts/shockwave.gd")
const AmbushOverlay := preload("res://scripts/ambush_overlay.gd")
const CurseVignette := preload("res://scripts/curse_vignette.gd")
const WebOverlay := preload("res://scripts/web_overlay.gd")
const BloodSplash := preload("res://scripts/blood_splash.gd")
const ShoutOverlay := preload("res://scripts/shout_overlay.gd")
const ScentMark := preload("res://scripts/scent_mark.gd")
const EnemyBars := preload("res://scripts/enemy_bars.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const UiScale := preload("res://scripts/ui_scale.gd")
const Camp := preload("res://scripts/camp.gd")
const LevelIntro := preload("res://scripts/level_intro.gd")
const Tutorial := preload("res://scripts/tutorial.gd")

var player: Node


func _ready() -> void:
	# Position and size come from ui_layout.gd (the .tscn has the same numbers as a default).
	stretch = true
	stretch_shrink = UiLayout.VIEW_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# The viewport renders at the real screen resolution (ui_scale.gd), so the picture is as sharp as the window allows.
	UiScale.keep_fitted(self, UiLayout.VIEW.position, UiLayout.VIEW.size, _view_scale_changed)
	var port := get_node_or_null("Port")
	if port:
		var wave := Shockwave.new()  # Spell impact ripples; hidden while none runs.
		wave.name = "Shockwave"
		port.add_child(wave)
		var filter := PaletteFilter.new()  # Hidden unless Options: PALETTE FILTER is on.
		filter.name = "PaletteFilter"
		port.add_child(filter)
		var bars_layer := CanvasLayer.new()  # Inside the view, so bars are clipped to it and drawn at its 1:1 pixels.
		bars_layer.name = "EnemyBarsLayer"
		bars_layer.layer = 1
		bars_layer.add_child(EnemyBars.new())
		port.add_child(bars_layer)
		_view_scale_changed(get_meta("view_scale", 1))
	# Debug builds only: the test room's tools (F12, debug keys). The files are left out of a release export, so look them up
	# by path instead of preloading them.
	(owner if owner != null else get_tree().root).add_child.call_deferred(Camp.new())  # The camp screen (a bedroll), over the view and under the frame.
	(owner if owner != null else get_tree().root).add_child.call_deferred(WebOverlay.new())  # The webbing over the view while the party is stuck in a web.
	(owner if owner != null else get_tree().root).add_child.call_deferred(WebOverlay.new(WebOverlay.GRAB_PATH, "grab_overlay"))  # The tentacles over the view while a monster holds the party.
	(owner if owner != null else get_tree().root).add_child.call_deferred(ScentMark.new())  # The paw at the top of the view while a tracker smells a monster.
	(owner if owner != null else get_tree().root).add_child.call_deferred(BloodSplash.new())  # Red over the view when a crushing blow draws blood.
	(owner if owner != null else get_tree().root).add_child.call_deferred(ShoutOverlay.new())  # Speed lines for a monster's shout.
	(owner if owner != null else get_tree().root).add_child.call_deferred(AmbushOverlay.new())  # An ambush's flash, and its hold on the controls.
	(owner if owner != null else get_tree().root).add_child.call_deferred(CurseVignette.new())  # The curse zone's edge glow (over the view, under the frame).
	if LevelIntro.take(DungeonMap.level_id):  # A level just started from the menu may open with a short intro card.
		(owner if owner != null else get_tree().root).add_child.call_deferred(LevelIntro.new())
	if Tutorial.wanted():  # The Demo Level's first-playthrough tips.
		(owner if owner != null else get_tree().root).add_child.call_deferred(Tutorial.new())
	if DungeonMap.test_room_available():
		var tools: Script = load(DungeonMap.TOOLS_PATH)
		(owner if owner != null else get_tree().root).add_child.call_deferred(tools.new())
		if DungeonMap.level_id == DungeonMap.GAUNTLET_PATH:
			(owner if owner != null else get_tree().root).add_child.call_deferred(load(DungeonMap.GAUNTLET_TOOLS).new())
		DungeonMap.add_editor(get_tree())  # F10: the dungeon editor (at the tree root, once).


func _view_scale_changed(k: int) -> void:
	var bars := get_node_or_null("Port/EnemyBarsLayer")
	if bars is CanvasLayer:
		bars.scale = Vector2(k, k)


## The party position whose name floats under this point of the view (over a campfire's bedrolls), or -1.
func _camper_at(point: Vector2) -> int:
	for site in get_tree().get_nodes_in_group("camp_sites"):
		var slot: int = site.name_at(point)
		if slot >= 0:
			return slot
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if player == null or not is_instance_valid(player):
			player = get_tree().get_first_node_in_group("player")
		if player and event.button_index == MOUSE_BUTTON_LEFT:
			var camper := _camper_at(event.position)
			if camper >= 0:
				player.click_camper(camper)  # A name over a bedroll: level that hero up, or open their pack.
			else:
				player.world_click(event.shift_pressed)
		elif player:
			player.world_right_click(get_global_transform_with_canvas() * event.position)  # Right click: who takes the item (loot_menu.gd).
		accept_event()
