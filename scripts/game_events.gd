extends Node
## The game's news: signals only, no logic. An autoload (project.godot: GameEvents), so it outlives a scene reload and
## listeners (banter, XP, puzzles, legendary items) connect to it in their _ready:
##
##     get_node("/root/GameEvents").monster_killed.connect(_on_monster_killed)
##
## A listener that is freed drops its connection by itself. Use call_group for commands ("do this"); this is for news
## ("this happened"). Each signal is sent from the ONE place the thing happens, through send(), which is quiet when the
## autoload is missing (a bare test scene):
##
##     const Events := preload("res://scripts/game_events.gd")
##     Events.send(get_tree(), "monster_killed", [def, cell, hero])
##
## A hero is always their `hero_index` (Party.Member.hero_index: who they are, whatever position they stand in), or -1
## when no hero did it. Nothing is sent while a save is being loaded: these are things that happen in play.

## A monster died. killer: the hero_index of whoever struck the last blow (-1: nobody, e.g. a debug kill).
signal monster_killed(def: Resource, cell: Vector2i, killer: int)
## A monster was held in place (the "held" status: Hold Monster). source: the hero_index who held it (-1: nothing, e.g. a trap).
## Sent by Monster.add_status (StatusDef.started_event).
signal monster_held(monster: Node, source: int)
## A monster stepped on an armed trap and it went off (trap_field.gd): trap is its ItemDef (the rusty bear trap).
signal trap_triggered(trap: Resource, monster: Node)
signal party_webbed(monster: Node)   # Sent by Party.web_party: a spider's web has landed and the party cannot step.
signal web_ended                       # ...and it has torn loose.
signal party_grabbed(monster: Node)  # Sent by Party.grab_party: a monster's tentacles have dragged the party in and hold it.
signal grab_ended(reason: String)    # ...and let go ("time", "broken", "dead", "slack": Party.release_grab).
signal hero_seized(hero: int, monster: Node)    # The giant hand has closed on this hero, who cannot act (Party.seize; -1: a minion).
signal hero_let_go(hero: int, reason: String)  # ...and opened again ("broken", "dead", "rage", "gone": Party.let_go).
## A hero's light burned out in their hand (Party._tick_lights): hero is their hero_index.
signal light_out(hero: int)
## The party's light changed: a light was taken up, put away or burned out (Party.light_level: 0 is dark, else the brightest held
## light's energy, plus a little for each extra one). Not sent as it flickers, nor while a save loads.
signal light_changed(level: float)
## A held monster can move again: the hold ran out (not when it died holding). Sent by Monster (StatusDef.ended_event).
signal monster_released(monster: Node)
## A hero's HP reached 0.
signal hero_died(hero: int)
## A fallen hero was raised. by_scroll: with a Scroll of Resurrection (the only way so far).
signal hero_revived(hero: int, by_scroll: bool)
## The party took an item (or part of a stack) off the floor: onto the cursor, into a pack, a hand or a quick slot.
signal item_picked_up(def: Resource, count: int)
## A key was spent on a locked door.
signal door_unlocked(cell: Vector2i)
## A wall lever was switched (cell and side as in DungeonMap.LEVERS).
signal lever_pulled(cell: Vector2i, side: int, on: bool)
## A cracked wall was broken open.
signal wall_broken(cell: Vector2i)
## A corrupted wall has finished burning away.
signal wall_purified(cell: Vector2i)
## A puzzle's conditions were met and its effects have run (DungeonMap.PUZZLES id).
signal puzzle_solved(id: String)
## The party stepped onto a new tile (a step in play, not a load or a teleport).
signal party_moved(cell: Vector2i)
## A brazier was lit or snuffed (Dungeon.set_brazier).
signal brazier_changed(cell: Vector2i, lit: bool)
## The pile of items on a floor tile changed (something put down, dropped or taken).
signal pile_changed(cell: Vector2i)
## The party or a monster stepped onto or off a pressure plate (Dungeon.plate_held).
signal plate_changed(cell: Vector2i, held: bool)
## The party touched darkness runes and their wall began to open (Dungeon.read_runes; DungeonMap.RUNES id).
signal runes_read(id: String)
## The party touched the skull of a secret door and its slab began to sink (Dungeon.touch_skull).
signal secret_door_opened(wall: Vector2i)
## A skull arch gave something up (Dungeon.touch_skull): `kind` "jewel", "lamp" or "bomb" (it blew).
signal skull_answered(kind: String, cell: Vector2i)
## The party took the stairs.
signal level_completed
## The party stepped into a curse zone (DungeonMap.CURSE_ZONES id) / out of it. Not sent while a save loads.
signal entered_curse_zone(id: String)
signal left_curse_zone(id: String)
## A slick of oil caught fire on this tile (oil_field.gd): a torch, a swing, a Fireball or a thrown torch touched it.
signal oil_ignited(cell: Vector2i)

## The party made camp (Camp.begin: bedroll was used where it may be). camp_ended: the rest is over, because it ran its 30 s, the player
## stopped it or moved (interrupted false), or a fight broke it (interrupted true).
signal camp_made
signal camp_ended(interrupted: bool)
## The party went to the safe campfire zone with a Hearth Coal (camp_zone.gd), and came back from it.
signal camp_zone_entered
signal camp_zone_left

## The party held a legendary item for the first time this run (once per item: the run flag "legendary.found.<item path>", saved).
## `item` is its ItemDef, `hero` the hero_index of whoever was holding it. Sent by Party._note_legendaries; Party pays XP for it.
signal legendary_found(item: Resource, hero: int)
signal remains_searched(kind: String, hero: int)  # A fallen adventurer was gone through (remains_field.gd): "items", "note", "nothing", "bite", "sits_up".
signal ambush_survived(id: String)                # Every monster of an ambush is dead (ambush_field.gd).
## Food was cooked at a camp fire (Camp.cook_*): def is the raw ItemDef it started as, hero the hero_index who carried it (-1: the cursor's).
signal food_cooked(def: Resource, hero: int)
## A hero took a level (Party.level_up: at a camp fire, or the test room's keys). `hero` is the hero_index, `level` the new level.
## Never sent while a save loads (levels are put back with Party._set_level).
signal hero_levelled(hero: int, level: int)

## A slain monster left a corpse on this tile (corpse_field.gd), and it is gone again: crumbled, or used up (`used`). `def` is its MonsterDef.
signal corpse_left(def: Resource, cell: Vector2i)
signal corpse_gone(def: Resource, cell: Vector2i, used: bool)

## A corpse got up and joined the party, and it fell apart again (Party.raise_minion). `minion` is the name it was given, `was` its MonsterDef.
signal rage_full(hero: int)  # Sent by Party._ignite: a Barbarian's rage bar is full and has caught.
## A Bard's song began or ended (Party "Songs"; `song` is SpellDef.song: "marching", "supper", "patience"). Never sent by a load.
signal song_started(hero: int, song: String)
signal song_stopped(hero: int, song: String)
## A tracker smelled a monster for the first time (Party "Tracking"): `steps` away along open tiles, on `side` "ahead", "left" or "right".
signal monster_smelled(hero: int, monster: Node, steps: int, side: String)
signal minion_raised(minion: String, was: Resource)
signal minion_fell(minion: String, was: Resource)

# Sent by Party.hurt, Party.cast (mana_low) and the fight tracker.
signal monster_hurt(monster: Node, amount: int, by: int)  # Sent by Monster.take_hit: HP it really lost, and the hero_index who struck (-1: a minion, or nobody).
signal ability_used(hero: int, spell: Resource)  # Sent by Party.cast: a spell, class ability or song took effect.
signal hero_hurt(hero: int, amount: int, source: String)  # Sent by Party.hurt: a hero lost HP (source: "monster", "sickness"...).
signal fight_started                                      # Sent by the fight tracker (fight_tracker.gd): the first blow, or a monster noticed the party.
signal fight_ended                                        # ...and quiet again: nothing struck for a few seconds and no monster aware.
signal mana_low(hero: int)                                # Sent by Party.cast: this hero tried to cast and could not afford it ("Not enough mana.").


## Send one of the signals above, if the autoload is there. args are the signal's arguments, in order.
static func send(tree: SceneTree, event: StringName, args: Array = []) -> void:
	if tree == null:
		return
	var bus := tree.root.get_node_or_null("GameEvents")
	if bus != null:
		bus.callv("emit_signal", [event] + args)
