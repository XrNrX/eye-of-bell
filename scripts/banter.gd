extends Node
## Banter: short lines in the message log when something happens. Scripts never hold this node; they call it through the
## group, and a scene without it is simply quiet. Read docs/tone.md before writing a line.
##
##     get_tree().call_group("banter", "event", "crit", {"actor": "thief", "weapon": "Dagger", "target": "mage"})
##     get_tree().call_group("banter", "set_quiet", "ambush", true)     # no banter until set_quiet("ambush", false)
##
## It also listens to GameEvents (monster_killed, monster_held, monster_released, trap_triggered, hero_died, hero_revived, item_picked_up, door_unlocked, lever_pulled, wall_broken,
## wall_purified, secret_door_opened, skull_answered, remains_searched, puzzle_solved, level_completed, fight_started, fight_ended, hero_hurt, mana_low, entered_curse_zone, left_curse_zone, hero_levelled): each becomes an event of the same
## name, with a context made from the signal's arguments (see CONTEXTS below), so a line for "hero_died" in the JSON just works.
##
## THE DATA (data/banter.json), one entry per event:
##     chance    0..1, how often the event gets a line at all
##     cooldown  seconds of GAME time before this event may speak again (the game clock: it stops while paused)
##     lines     [{speaker, text, ...conditions}]
##   and for quiet talk, where a repeat would show (the campfire chats, "campfire"):
##     rotate       true: no line again in a run until every line that fits has been said (run flags "banter.told.<event>.<id>", so each
##                  line needs an `id`), and a line is only begun if everybody its replies need is there
##     reply_delay  seconds between its lines when a reply gives no `delay`
##     own_dice     true: picks with banter's own dice, not the combat dice (talk must not change what a rest or a fight rolls)
##
## THE CONTEXT of an event (a Dictionary the sender fills in; every key is optional):
##     actor     the hero it happened to or who did it, a class id ("cleric", "fighter", "thief", "mage")
##     target    a second hero the event is aimed at (a class id)
##     weapon    the name of the weapon involved ("Grudge")
##     slipped   true if a weapon slipped; any other key is free ("monster": "Skeleton", "puzzle": "gate_n") and a line may test it
## A revival also carries "earlier": true if another hero was revived before this one this run. The ambush system (docs/code_review.md
## phase 7d) sends three events of its own, not GameEvents signals: "ambush_warning" (a quick exchange before the burst), "ambush_started"
## (context {"warned": whether the warning was said}: the battle cry) and "ambush_over" (the grudging remark), and keeps banter quiet
## with set_quiet("ambush") between the first two and the last. The test room's ambush corridor sends them already.
##
## A LINE: `speaker` (a living hero by CLASS ID, so renaming a hero changes nothing here; a weapon the actor holds, "Grudge"; or "$actor", or "$" and any
## other key of the context that holds a class id ("$asker");
## or a ROLE, "role:front", "role:healer", "role:sneak", "role:caster": the living hero in that slot, whatever their class), `text`, and these optional fields:
##   conditions (all must hold):
##     about        "self" (the speaker is the actor), "target" (the speaker is the target) or anything else = another hero (not the actor)
##     actor / target   the context's actor / target must be this class id
##     with         class ids that must all be alive in the party: a line that names a job ("Shut up, cleric!") or is one half of a pair.
##                  Its replies need them too
##     holding / not_holding   the actor's weapon name contains / doesn't contain this
##     slipped      the context's "slipped" must equal this
##     alone        whether the actor is the only hero alive
##     if           {key: value, ...}: the context must have each key equal to the value (text is compared without caring about case)
##     in_fight     true / false: the party must (not) be in a fight (the fight tracker). A conversation is "in_fight": false
##     once         true: said once a RUN, remembered in the run flags (so saved). Give it an `id` ("first_death"): the default is the
##                  line's place in the file, which moves when lines are added
##     flag         a run flag that must be set: "banter.once.first_death" is set once the line with that id has been said, so this
##                  line only follows it (a scene told across the run: the first death, and later the first revival)
##     chance       0..1: how often this one line may be picked at all (for an event that comes often, a kill)
##     rest         seconds of game time before this one line may be said again
##     not_actor    the context's actor must not be this class id
##     rare         true: kept back. Only RARE_SHARE of the picks go to the rare lines while an ordinary one fits
##   behaviour:
##     priority     among the lines that fit, only the highest priority is picked from (default 0; a role line ROLE_PRIORITY, far below:
##                  it is only said when no class line fits, so a class's own words always win)
##     always       said as well as the picked line
##     before       a plain line from the narrator just ahead of it ("{name} coughs.")
##     urgent       said even in quiet and inside the minimum gap (a battle cry, a shout of alarm)
##     reply        [{speaker, text, delay, ...}]: said one after another after the line, `delay` seconds (default REPLY_DELAY) after the
##                  one before. A reply has the same fields as a line (and may have its own `reply`). It is checked when it comes due: if its
##                  conditions no longer hold, or it is quiet and the reply is not urgent, it and the rest of its exchange are dropped
## PLACEHOLDERS in text: {name} the speaker, {actor} the event's actor, {target} the event's target (else its actor): always the hero's own
## name. {minion} is the context's "minion" (its name) and {was} what it was ("skeleton guard"). A line that uses {actor} or {target} when the event has no such hero (or minion) does not fit and is not said. Never type a hero's name.
##
## THE RULES (docs/code_review.md M3): after the cooldown and the chance, at most one line is picked from those that fit, plus any
## `always`; nothing at all is said while quiet (set_quiet: ambushes and scenes switch it on, any number of reasons at once) or less
## than min_gap seconds after the last line, except `urgent` lines and replies. Rolls use the combat dice, so tests can seed them.

const CombatRules := preload("res://scripts/combat_rules.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const Levelling := preload("res://scripts/levelling.gd")

const PATH := "res://data/banter.json"
const MIN_GAP := 3.0       # Seconds of game time between one exchange and the next.
const REPLY_DELAY := 1.4   # Seconds between a line and its reply when the reply gives no `delay`.
const ONCE_FLAG := "banter.once."  # Run flags that remember the once-lines: "banter.once.<id>".
const REVIVED_FLAG := "banter.revived."  # ...and the heroes already revived this run: "banter.revived.<class id>".
const ROLE_PREFIX := "role:"     # A speaker that is a slot, not a class.
const ROLE_PRIORITY := -10       # Plain lines for any class: said only when no class line fits.
const TOLD_FLAG := "banter.told."  # Run flags of a `rotate` event's lines: "banter.told.<event>.<id>".
const RARE_SHARE := 0.2
const LEVEL_AFTER_SECONDS := 120.0  # A level within this long after another hero's carries "after": that hero's class id.

var events := {}
var ready_at := {}          # event -> game time when it may speak again.
var said: Array = []        # Every line said this run, newest last, for tests.
var enabled := true         # Debug (the test room's B key) switches it off.
var game_time := 0.0        # Seconds of game time since this node was made: the clock for cooldowns, the gap and replies.
var min_gap := MIN_GAP
var last_line_at := -1000.0 # Game time of the last line said.
var pending: Array = []     # Replies waiting for their time: {at, seq, chain, line, context, event, path}, in order.
var _quiet := {}            # Reason -> true while that reason keeps banter quiet.
var last_levelled := {"actor": "", "at": -1000.0}  # The last hero to take a level, and when (game time): hero_levelled's "after".
var _seq := 0
var _chain := 0
var own_dice := RandomNumberGenerator.new()  # For events with `own_dice`.
var held := {}              # Event -> true while its waiting replies stand still (the campfire chat, during a level-up).
var _last_told := ""        # The newest told flag, so a fresh round does not begin with the line that ended the last.


func _ready() -> void:
	add_to_group("banter")
	own_dice.randomize()
	var file: Resource = load(PATH)
	if file != null and file.data is Dictionary:
		events = file.data
	_listen()


func _process(delta: float) -> void:
	game_time += delta
	if not held.is_empty():
		for p in pending:
			if held.has(p.event):
				p.at += delta
	_fire_replies()


# --------------------------------------------------------------------------
# Quiet
# --------------------------------------------------------------------------

## Keep banter quiet (or let it speak again) for this reason. Several reasons can hold at once; it speaks when none do.
func set_quiet(reason: String, on := true) -> void:
	if on:
		_quiet[reason] = true
	else:
		_quiet.erase(reason)


func is_quiet() -> bool:
	return not _quiet.is_empty()


## For the test room's help overlay: "OFF", "ON" or "ON  QUIET (ambush)".
func status() -> String:
	if not enabled:
		return "OFF"
	return "ON  QUIET (%s)" % ", ".join(_quiet.keys()) if is_quiet() else "ON"


## Forget cooldowns, the gap and any replies still waiting (a test starts from a clean slate).
func reset_timers() -> void:
	ready_at.clear()
	last_line_at = -1000.0
	pending.clear()


# --------------------------------------------------------------------------
# Events
# --------------------------------------------------------------------------

## Something happened: maybe say a line. Returns the lines said now (replies come later).
func event(event_name: String, context := {}) -> Array:
	var e: Dictionary = events.get(event_name, {})
	if e.is_empty() or not enabled:
		return []
	if game_time < float(ready_at.get(event_name, 0.0)):
		return []
	var chance := float(e.get("chance", 1.0))
	var dice: RandomNumberGenerator = own_dice if e.get("own_dice", false) else CombatRules.rng()
	if chance < 1.0 and dice.randf() >= chance:
		return []
	var all_lines: Array = e.get("lines", [])
	var candidates := []
	for i in all_lines.size():
		if _fits(all_lines[i], context, event_name, str(i)) and game_time >= float(ready_at.get("%s/%d" % [event_name, i], 0.0)) \
				and (not all_lines[i].has("chance") or dice.randf() < float(all_lines[i].chance)):
			candidates.append({"line": all_lines[i], "path": str(i)})
	if is_quiet() or game_time - last_line_at < min_gap:  # Only an urgent line may speak now.
		candidates = candidates.filter(func(c): return c.line.get("urgent", false))
	if e.get("rotate", false):
		candidates = _untold(candidates, context, event_name)
	var chosen := candidates.filter(func(c): return c.line.get("always", false))
	var pickable := candidates.filter(func(c): return not c.line.get("always", false))
	if not pickable.is_empty():
		var top := int(pickable.map(func(c): return _priority(c.line)).max())
		var best := pickable.filter(func(c): return _priority(c.line) == top)
		var rare := best.filter(func(c): return c.line.get("rare", false))
		if not rare.is_empty() and rare.size() < best.size():
			best = rare if dice.randf() < RARE_SHARE else best.filter(func(c): return not c.line.get("rare", false))
		chosen.append(best[dice.randi_range(0, best.size() - 1)])
	var out := []
	for c in chosen:
		out.append(_say(c.line, context, event_name, c.path))
		if e.get("rotate", false):
			_last_told = _told_key(c, event_name)
			DungeonMap.set_flag(_last_told)
		if c.line.has("rest"):
			ready_at["%s/%s" % [event_name, c.path]] = game_time + float(c.line.rest)
	for c in chosen:
		_schedule_replies(c.line, context, event_name, c.path)
	if not out.is_empty():
		ready_at[event_name] = game_time + float(e.get("cooldown", 0.0))
	return out


## The lines of a `rotate` event that may be begun: everybody in their exchange is there, and they have not been told this run. When all
## of them have, the round starts again (without the one just told, if there is another).
func _untold(candidates: Array, context: Dictionary, event_name: String) -> Array:
	var whole := candidates.filter(func(c): return c.line.get("reply", []).all(func(r): return _fits(r, context, event_name, c.path)))
	var fresh := whole.filter(func(c): return not DungeonMap.has_flag(_told_key(c, event_name)))
	if not fresh.is_empty():
		return fresh
	for c in whole:
		DungeonMap.flags.erase(_told_key(c, event_name))
	var others := whole.filter(func(c): return _told_key(c, event_name) != _last_told)
	return whole if others.is_empty() else others


func _told_key(candidate: Dictionary, event_name: String) -> String:
	return "%s%s.%s" % [TOLD_FLAG, event_name, str(candidate.line.get("id", candidate.path))]


## Could an ordinary line be said this moment? (Not in quiet, not inside the gap, no exchange still running.)
func is_free() -> bool:
	return enabled and not is_quiet() and pending.is_empty() and game_time - last_line_at >= min_gap


## Hold an event's waiting replies where they are, or let them run on.
func hold(event_name: String, on: bool) -> void:
	if on:
		held[event_name] = true
	else:
		held.erase(event_name)


## Break off whatever exchange of this event is still running.
func drop(event_name: String) -> void:
	held.erase(event_name)
	pending = pending.filter(func(p): return p.event != event_name)


## One line that fits this event and context, its text filled in, WITHOUT saying it (no chance, cooldown, gap or quiet): what the
## level-up screen shows when the log had nothing for it. "" if no line fits.
func pick_line(event_name: String, context := {}) -> String:
	var all_lines: Array = events.get(event_name, {}).get("lines", [])
	var fits := []
	for i in all_lines.size():
		if _fits(all_lines[i], context, event_name, str(i)) and not all_lines[i].get("always", false):
			fits.append(all_lines[i])
	if fits.is_empty():
		return ""
	var top := int(fits.map(func(l): return _priority(l)).max())
	var best := fits.filter(func(l): return _priority(l) == top)  # for l in fits: keep the top priority
	var line: Dictionary = best[CombatRules.rng().randi_range(0, best.size() - 1)]
	return _fill(str(line.get("text", "")), context, _speaker_of(line, context))


## Say one line now: the log, `said`, the gap clock and (for a once-line) the run flag. Returns what was shown.
func _say(line: Dictionary, context: Dictionary, event_name: String, path: String) -> String:
	var speaker := _speaker_of(line, context)
	var text := "%s: %s" % [_display(speaker), _fill(str(line.get("text", "")), context, speaker)]
	if line.has("before"):
		get_tree().call_group("hud", "show_message", _fill(str(line.before), context, speaker))
	get_tree().call_group("hud", "show_message", text, false, "banter")
	said.append(text)
	last_line_at = game_time
	if line.get("once", false):
		DungeonMap.set_flag(_once_key(line, event_name, path))
	return text


## Queue the replies of a line that was just said, each after the one before it. One chain: if one is dropped, so are the rest.
func _schedule_replies(line: Dictionary, context: Dictionary, event_name: String, path: String) -> void:
	var replies: Array = line.get("reply", [])
	if replies.is_empty():
		return
	_chain += 1
	var gap := float(events.get(event_name, {}).get("reply_delay", REPLY_DELAY))
	var at := game_time
	for i in replies.size():
		at += float(replies[i].get("delay", gap))
		_seq += 1
		var reply: Dictionary = replies[i]
		if line.has("with"):  # What the line needs, its replies need too.
			reply = reply.duplicate()
			reply["with"] = line["with"] + replies[i].get("with", [])
		pending.append({"at": at, "seq": _seq, "chain": _chain, "line": reply, "context": context, "event": event_name,
				"path": "%s.r%d" % [path, i]})
	pending.sort_custom(func(a, b): return a.at < b.at or (a.at == b.at and a.seq < b.seq))


## Say every reply that has come due, unless it no longer fits (a hero died, a fight began, quiet fell).
func _fire_replies() -> void:
	while not pending.is_empty() and float(pending[0].at) <= game_time:
		var p: Dictionary = pending.pop_front()
		var urgent: bool = p.line.get("urgent", false)
		if not enabled or (is_quiet() and not urgent) or not _fits(p.line, p.context, p.event, p.path):
			pending = pending.filter(func(other): return other.chain != p.chain)  # The exchange is over.
			continue
		_say(p.line, p.context, p.event, p.path)
		_schedule_replies(p.line, p.context, p.event, p.path)


# --------------------------------------------------------------------------
# Does a line fit
# --------------------------------------------------------------------------

func _fits(line: Dictionary, context: Dictionary, event_name: String, path: String) -> bool:
	var actor: String = str(context.get("actor", ""))
	var weapon: String = str(context.get("weapon", "")).to_lower()
	var speaker := _speaker_of(line, context)
	if speaker == "":
		return false
	var living := _living()
	if speaker not in living and (weapon == "" or speaker.to_lower() not in weapon):
		return false
	if line.has("with") and not line["with"].all(func(id): return id in living):
		return false
	if line.has("about"):
		match str(line.about):
			"self":
				if speaker != actor:
					return false
			"target":
				if speaker != _target_class(context):
					return false
			_:
				if speaker == actor:
					return false
	if line.has("actor") and line.actor != actor:
		return false
	if line.has("not_actor") and line.not_actor == actor:
		return false
	if line.has("target") and line.target != str(context.get("target", "")):
		return false
	if line.has("holding") and str(line.holding).to_lower() not in weapon:
		return false
	if line.has("not_holding") and str(line.not_holding).to_lower() in weapon:
		return false
	if line.has("slipped") and bool(line.slipped) != bool(context.get("slipped", false)):
		return false
	if line.has("alone") and bool(line.alone) != (living == [actor]):
		return false
	if line.has("if"):
		for key in line["if"]:
			if not context.has(key) or not _same(context[key], line["if"][key]):
				return false
	if line.has("in_fight") and bool(line.in_fight) != _in_fight():
		return false
	if line.get("once", false) and DungeonMap.has_flag(_once_key(line, event_name, path)):
		return false
	if line.has("flag") and not DungeonMap.has_flag(str(line.flag)):
		return false
	var text := str(line.get("text", ""))
	if "{actor}" in text and _name_of(actor) == "":
		return false
	if "{target}" in text and _name_of(_target_class(context)) == "":
		return false
	for key in ["minion", "was"]:
		if "{%s}" % key in text and str(context.get(key, "")) == "":
			return false
	return true


func _speaker_of(line: Dictionary, context: Dictionary) -> String:
	var speaker := str(line.get("speaker", ""))
	if speaker.begins_with(ROLE_PREFIX):
		return _in_role(speaker.trim_prefix(ROLE_PREFIX))
	return str(context.get(speaker.trim_prefix("$"), "")) if speaker.begins_with("$") else speaker


func _priority(line: Dictionary) -> int:
	return int(line.get("priority", ROLE_PRIORITY if str(line.get("speaker", "")).begins_with(ROLE_PREFIX) else 0))


## The class id of the living hero in this role (CharacterDef.role), or "".
func _in_role(role: String) -> String:
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		for m in party.members:
			if m.is_alive() and m.def.role == role:
				return m.class_id()
	return ""


## The class id of the hero a line is "about": the context's target, else its actor.
func _target_class(context: Dictionary) -> String:
	var target := str(context.get("target", ""))
	return target if target != "" else str(context.get("actor", ""))


## The flag that remembers a once-line: its `id`, or where it is in the file.
func _once_key(line: Dictionary, event_name: String, path: String) -> String:
	return ONCE_FLAG + str(line.get("id", "%s.%s" % [event_name, path]))


func _same(a, b) -> bool:
	if typeof(a) == TYPE_STRING and typeof(b) == TYPE_STRING:
		return a.to_lower() == b.to_lower()
	return a == b


func _in_fight() -> bool:
	var party := get_tree().get_first_node_in_group("party")
	return party != null and party.get("fight") != null and party.fight.in_fight


## The text with {name}, {actor} and {target} filled in with the heroes' own names.
func _fill(text: String, context: Dictionary, speaker: String) -> String:
	return text.replace("{name}", _display(speaker)).replace("{actor}", _name_of(str(context.get("actor", "")))) \
			.replace("{target}", _name_of(_target_class(context))).replace("{minion}", str(context.get("minion", ""))) \
			.replace("{was}", str(context.get("was", "")).to_lower())


## The class ids of the heroes still alive ("cleric"...), which is what a line's `speaker` and `actor` are.
func _living() -> Array:
	var names := []
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		for m in party.members:
			if m.is_alive():
				names.append(m.class_id())
	return names


## A hero's own name from their class id, or "" if no hero has it.
func _name_of(class_id: String) -> String:
	var party := get_tree().get_first_node_in_group("party")
	if party != null and class_id != "":
		for m in party.members:
			if m.class_id() == class_id:
				return m.name()
	return ""


## What the log shows before a line: the hero's own name for a class id ("cleric" -> "Brother Felix"), else the speaker as written
## (a weapon: "Grudge").
func _display(speaker: String) -> String:
	var hero := _name_of(speaker)
	return hero if hero != "" else speaker


## The class id of the hero with this hero_index (who they are, wherever they stand), or "".
func _class_of(hero_index: int) -> String:
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		for m in party.members:
			if m.hero_index == hero_index:
				return m.class_id()
	return ""


# --------------------------------------------------------------------------
# GameEvents: each signal is an event of the same name
# --------------------------------------------------------------------------

func _listen() -> void:
	var bus := get_tree().root.get_node_or_null("GameEvents")
	if bus == null:
		return
	bus.monster_killed.connect(_on_monster_killed)
	bus.monster_held.connect(_on_monster_held)
	bus.monster_released.connect(_on_monster_released)
	bus.trap_triggered.connect(_on_trap_triggered)
	bus.hero_died.connect(_on_hero_died)
	bus.hero_revived.connect(_on_hero_revived)
	bus.hero_hurt.connect(_on_hero_hurt)
	bus.mana_low.connect(_on_mana_low)
	bus.item_picked_up.connect(_on_item_picked_up)
	bus.door_unlocked.connect(_on_door_unlocked)
	bus.lever_pulled.connect(_on_lever_pulled)
	bus.wall_broken.connect(_on_wall_broken)
	bus.wall_purified.connect(_on_wall_purified)
	bus.skull_answered.connect(func(kind: String, cell: Vector2i): event("skull_answered", {"kind": kind, "cell": cell}))
	bus.remains_searched.connect(func(kind: String, hero: int): event("remains_searched", {"kind": kind, "actor": _class_of(hero)}))
	bus.secret_door_opened.connect(func(wall: Vector2i): event("secret_door_opened", {"cell": wall}))
	bus.puzzle_solved.connect(_on_puzzle_solved)
	bus.level_completed.connect(_on_level_completed)
	bus.fight_started.connect(_on_fight_started)
	bus.fight_ended.connect(_on_fight_ended)
	bus.hero_levelled.connect(_on_hero_levelled)
	bus.legendary_found.connect(func(item: Resource, hero: int): event("legendary_found", {"actor": _class_of(hero), "item": item.display_name}))
	bus.rage_full.connect(func(hero: int): event("rage_full", {"actor": _class_of(hero)}))
	bus.song_started.connect(func(hero: int, song: String): event("song_started", {"actor": _class_of(hero), "song": song}))
	bus.song_stopped.connect(func(hero: int, song: String): event("song_stopped", {"actor": _class_of(hero), "song": song}))
	bus.monster_smelled.connect(func(hero: int, monster: Node, steps: int, side: String): event("tracking",
			{"actor": _class_of(hero), "monster": monster.def.display_name, "undead": monster.def.undead, "steps": steps, "side": side}))
	bus.minion_raised.connect(func(minion: String, was: Resource): event("minion_raised", {"minion": minion, "was": was.display_name}))
	bus.minion_fell.connect(func(minion: String, was: Resource): event("minion_fell", {"minion": minion, "was": was.display_name}))
	bus.oil_ignited.connect(func(cell: Vector2i): event("oil_ignited", {"cell": str(cell)}))
	bus.entered_curse_zone.connect(func(id: String): event("entered_curse_zone", {"zone": id}))
	bus.left_curse_zone.connect(func(id: String): event("left_curse_zone", {"zone": id}))


func _on_monster_killed(def: Resource, cell: Vector2i, killer: int) -> void:
	event("monster_killed", {"actor": _class_of(killer), "monster": def.display_name, "cell": cell, "bones": def.leaves_corpse})


func _on_monster_held(monster: Node, source: int) -> void:
	event("monster_held", {"actor": _class_of(source), "monster": monster.def.display_name})


func _on_monster_released(monster: Node) -> void:
	event("monster_released", {"monster": monster.def.display_name})


func _on_trap_triggered(trap: Resource, monster: Node) -> void:
	event("trap_triggered", {"monster": monster.def.display_name, "held": monster.has_status("held"), "trap": trap.display_name})


func _on_hero_died(hero: int) -> void:
	event("hero_died", {"actor": _class_of(hero)})


func _on_hero_revived(hero: int, by_scroll: bool) -> void:
	var who := _class_of(hero)
	var earlier := false  # Has another hero been revived before this one this run?
	for flag_name in DungeonMap.flags:
		if str(flag_name).begins_with(REVIVED_FLAG) and flag_name != REVIVED_FLAG + who:
			earlier = true
	if who != "":
		DungeonMap.set_flag(REVIVED_FLAG + who)
	event("hero_revived", {"actor": who, "by_scroll": by_scroll, "earlier": earlier})


## A level taken: context {"actor", "level", "perk" (it unlocked one), "after" (the class id of ANOTHER hero who levelled within
## LEVEL_AFTER_SECONDS, else "")}. A hero's second level in a row keeps "after" pointing at whoever went before them.
func _on_hero_levelled(hero: int, level: int) -> void:
	var who := _class_of(hero)
	var before: String = str(last_levelled.actor)  # Who levelled before this hero: the last one, or the one before that if it was them.
	var before_at: float = float(last_levelled.at)
	if before == who:
		before = str(last_levelled.get("before", ""))
		before_at = float(last_levelled.get("before_at", -1000.0))
	var after := before if before != "" and game_time - before_at <= LEVEL_AFTER_SECONDS else ""
	var party := get_tree().get_first_node_in_group("party")
	var member = party.member_by_hero(hero) if party != null and party.has_method("member_by_hero") else null
	var perk := member != null and not Levelling.perk_at(member.def, level).is_empty()
	if who != last_levelled.actor:
		last_levelled = {"actor": who, "at": game_time, "before": last_levelled.actor, "before_at": last_levelled.at}
	else:
		last_levelled.at = game_time
	event("hero_levelled", {"actor": who, "level": level, "perk": perk, "after": after})


func _on_hero_hurt(hero: int, amount: int, source: String) -> void:
	event("hero_hurt", {"actor": _class_of(hero), "amount": amount, "source": source})


func _on_mana_low(hero: int) -> void:
	event("mana_low", {"actor": _class_of(hero)})


func _on_item_picked_up(def: Resource, count: int) -> void:
	event("item_picked_up", {"item": def.plain_name(), "count": count, "food": def.is_food()})


func _on_door_unlocked(cell: Vector2i) -> void:
	event("door_unlocked", {"cell": cell})


func _on_lever_pulled(cell: Vector2i, side: int, on: bool) -> void:
	event("lever_pulled", {"cell": cell, "side": side, "on": on})


func _on_wall_broken(cell: Vector2i) -> void:
	event("wall_broken", {"cell": cell})


func _on_wall_purified(cell: Vector2i) -> void:
	event("wall_purified", {"cell": cell})


func _on_puzzle_solved(id: String) -> void:
	event("puzzle_solved", {"puzzle": id})


func _on_level_completed() -> void:
	event("level_completed")


func _on_fight_started() -> void:
	event("fight_started")


func _on_fight_ended() -> void:
	var party := get_tree().get_first_node_in_group("party")
	event("fight_ended", {"fallen": party != null and party.members.any(func(m): return not m.is_alive())})  # (So nobody says "all of us" over a body.)
