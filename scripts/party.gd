extends Node
## The party: up to four heroes in slots 0-3 (0 and 1 are the front row). Owns their
## HP and attack cooldowns and resolves fights with CombatRules.
## Other scripts talk to it through the "party" group:
##   act(slot, hand)         a hero acts with what's in that hand (party HUD hand buttons):
##                           swing, throw, or "can't reach"; see action_for()
##   cast(slot, hand, spell, target)  cast a spell from the FOCUS in that hand
##   place_in_hand / place_in_quick(slot, i, cursor)  click-with-an-item on the party panel
##   return_to_origin(stack)  a thrown item picked up off the floor goes back to its slot
##   stow(stack)              shift-click on a floor item: first free quick slot, else a backpack
##   attack(slot)            a hero swings with their first weapon (older API, tests)
##   take_hit_from(monster)  a monster next to the party attacks it
## The party HUD listens to its signals and polls cooldowns, mana and buffs. The
## inventory screen calls use_item() when a consumable is right-clicked.
##
## One action cooldown per hero is shared by swinging, throwing and casting. Mana
## regenerates all the time; Shield/Bless are timed buffs counted in stats(),
## which both sides of a fight read.

const Events := preload("res://scripts/game_events.gd")
const PartySetup := preload("res://scripts/party_setup.gd")
const ClassList := preload("res://scripts/class_list.gd")
const Portraits := preload("res://scripts/portraits.gd")
const DungeonMap := preload("res://scripts/dungeon_map.gd")
const CombatRules := preload("res://scripts/combat_rules.gd")
const ItemDef := preload("res://scripts/item_def.gd")
const ItemStack := preload("res://scripts/item_stack.gd")
const Quality := preload("res://scripts/quality.gd")
const CLASS_ITEMS := ["res://data/items/spellbook.tres", "res://data/items/holy_symbol.tres", "res://data/items/charm.tres"]  # What a caster or a Monk holds instead of a weapon (suited_item).
const CLASS_GEAR := {  # Each class's own item (suited_gear): the reward a level keeps for whoever is in the party.
	"fighter": "captains_shield", "barbarian": "bearskin", "monk": "hand_wraps", "cleric": "blessed_censer", "druid": "antler_staff", "paladin": "oathblade",
	"thief": "shadow_cloak", "ranger": "long_bow", "bard": "magic_lute", "mage": "wizards_staff", "necromancer": "bone_sceptre", "spellsword": "runed_blade",
}
const Levelling := preload("res://scripts/levelling.gd")
const HeroStats := preload("res://scripts/hero_stats.gd")
const SpellDef := preload("res://scripts/spell_def.gd")
const SaveData := preload("res://scripts/save_data.gd")
const Minion := preload("res://scripts/minion.gd")
const MINION_ROW := 4  # The first spare position: the third row is 4 and 5.

const SpellEffectsConfig := preload("res://scripts/spell_effects_config.gd")
const FightTracker := preload("res://scripts/fight_tracker.gd")
const MonsterTiers := preload("res://scripts/monster_tiers.gd")
const LightConfig := preload("res://scripts/light_config.gd")
const HOLY_LIGHT_GLOW := "res://data/spells/holy_light_glow.tres"  # Holy Light's light (a saved light is rebuilt from it).
const CAMP_MONSTER_REACH := 4   # No living monster within this many tiles (a square) when making camp...
const CAMP_SIGHT_REACH := 12    # ...or in sight, up to this far.
const CAMP_AMBUSH_REACH := 2    # ...and no armed ambush trigger this close.
const NO_CELL := Vector2i(-1, -1)
const TURN_STATUS := "res://data/statuses/held.tres"  # Turn Undead (a perk): what it puts on the undead...
const TURN_SECONDS := 3.0                              # ...and for how long (the tier table scales it).
const MIRACLE_SECONDS := 3.0  # Miracle (a perk): how long a fallen hero lies before rising.
const SLOWED := preload("res://data/statuses/slowed.tres")
const HELD := preload("res://data/statuses/held.tres")
const SECOND_SHOT_AFTER := 0.18  # Two strings: seconds between the two arrows.
const MISSILE_RANGE := 4  # How many tiles down the corridor ahead a scroll's missile reaches.
const QUICK_SLOTS := 2        # Quick slots per member (see use_quick), shown under their portrait.
const QUICK_COOLDOWN := 1.0   # Seconds a quick slot is unusable after an item is used from it.
const LIGHT_HAND := 1         # A light taken up from a quick slot goes into the second hand if no hand is free, so the weapon stays in the first.
const MANA_REGEN_TIME := 6.0  # Seconds per point of mana regained (always). Was 2.5 until 14 Nov 2026: at that rate the Cleric out-healed every potion and meal by standing still (docs/design/expansion_design.md section 2).

## What clicking a hand does (see action_for).
enum Act { NOTHING, MELEE, THROW, SPELLS, CANT_REACH, USE, FIRE, SET_TRAP, STRUM }  # USE: a potion, food or scroll held in a hand.

signal hp_changed(slot: int)
signal formation_changed  # The party was rearranged (see set_formation); HUDs redraw every panel.
signal quick_changed(slot: int)  # A member's quick slots changed (contents or cooldown started).
signal cooldown_started(slot: int, duration: float)
signal hero_hit(slot: int, damage: int)  # damage 0 means the monster missed.
signal buff_cast(slots: Array, effect: String)  # Heal, Bless or Shield took hold on these party positions: the HUD plays the spell over their portraits.
signal holy_cast(slot: int, hand: int, spell: Resource)  # A Heal or Bless was cast from a holy symbol in this hand.
signal revived(slot: int, shaken: bool)  # A fallen hero was raised (shaken: a divine caster, who returns rattled).
signal revive_requested(slot: int, index: int)  # A Scroll of Resurrection was used from this quick slot: the HUD asks "Raise whom?".
signal food_tick(slot: int, amount: int)  # Food healed this much just now (the HUD shows a warm tick on the HP bar).
signal sick_tick(slot: int, amount: int)  # Sickness took this much just now.
signal hero_crit(slot: int, damage: int)  # A monster's crit landed on this hero (the HUD flashes the portrait red).
signal hit_from(side: String, slot: int, damage: int)  # A monster's blow landed: "front", "behind", "left" or "right" of the party.
signal monster_struck(monster: Node, side: String, damage: int, crit: bool)  # The same landed blow, naming the monster (hit_overlay.gd).
signal critical_fail(slot: int, slipped: bool)  # A hero's attack went badly wrong (slipped: they dropped their weapon).
signal wiped

var flames_out := false   # A curse zone has put the party's held flames out (curse_zones.gd; see snuffed).
var sputter_left := 0.0   # Seconds a held flame still has before it goes out in a curse zone (0: not sputtering): the light flickers hard.
var _behaviours := {}   # ItemDef -> its ItemBehaviour instance, made on first use (behaviour_of).
var _item_where := {}   # ItemStack -> {"where": "worn" | "pack", "member": Member}: where each behaviour item was last frame (_tick_items).
var holy_light_left := 0.0  # Holy Light (SpellDef.light_seconds): seconds it still shines from the party. Saved.
var holy_light_stack: RefCounted = null  # Its light, as a held light: brightest_light and party_light.gd read it like a torch.
var last_polymorph: Array = []  # Polymorph All's last cast (_cast_status_all): {monster, cell, hp_percent, outcome} per monster it tried, for tests.
var grabbed_left := 0.0  # Seconds the party is held by a monster's tentacles (grab_party): like a web, no stepping. Not saved.
var grabbed_by: Node     # The monster holding it (its `gripping` is cleared when it lets go).
var webbed_left := 0.0  # Seconds the party is stuck in a spider's web (web_party): they can turn, fight and cast but not step (Player._try_move). Not saved.
var camping := false   # The party is resting at a camp (camp.gd): burn timers, meals and slow mana regeneration wait.
var sure_dodge := false  # Debug (the test room's Page Down key): whoever can dodge always does.
var god_mode := false  # Debug (the test room's G key): monsters' blows land on nobody.

## The ready-made four (CharacterDef .tres), in slot order. In a run: the class each hero has (PartySetup, or a loaded save).
@export var hero_defs: Array[Resource] = []
@export var player_path: NodePath


## Backpack size and hand-slot count, shared by every member (see inventory_screen.gd).
const BACKPACK_SIZE := 24
const HAND_SLOTS := 2
const ABILITY_HAND := -1  # The "hand" a class ability is cast from (cast, spells_in, cast_refusal): CharacterDef.abilities, no item needed.
## The classes of a save made before there was a choice, by hero_index.
const READY_MADE := ["fighter", "cleric", "thief", "mage"]


class Member:
	var def: Resource    # The class (CharacterDef): shared, never changed. Read numbers through Party.stats(m).
	var base: RefCounted  # HeroStats: this hero's own numbers, copied from the class, raised by levels and saved.
	var hero_index: int  # Which hero this is (index into hero_defs). Never changes.
	var slot: int        # Where they stand now: 0-3, front row first (4 or 5 with a minion in front of them). Changes when the formation does.
	var was: Resource = null  # A minion (minion.gd): the MonsterDef it was. Null for a hero.
	var minion_left := 0.0    # A minion: seconds until it falls apart.
	var risen_again := false  # A minion: it has got up once already (One of the family).
	var hp: int
	var level := 1       # The level applied to this hero (see level_up).
	var own_name := ""   # The name the player gave them on the party screen; "" for the hero's own (see name()). Saved.
	var look := 0        # Which of the class's portraits (portraits.gd). Saved.
	var start := {}      # The six ability scores they began with (score -> value): the class's, or rolled on the party screen. Points count from here. Saved.
	var points := 0      # Ability points earned and not yet spent (Party.allocate, at a camp).
	var perk_choices := {}  # Level -> perk id, where the class offers two perks at a level (Party.choose_perk; saved).
	var cooldown_left := 0.0

	# Inventory: an ItemStack or null per slot. Hands and armour hold one item, except
	# that a hand may hold a stack of a throwable (darts). A weapon in a hand changes the
	# member's attack and damage (see Party.stats); armour is still data only.
	var hands: Array = [null, null]
	var armour: RefCounted = null
	var head: RefCounted = null  # A helmet or a hood.
	var worn := {"legs": null, "boots": null, "gloves": null, "cloak": null, "neck": null, "ring_0": null, "ring_1": null}  # The rest of the body.
	var backpack: Array = []

	# Quick slots (ItemStack or null): consumables ready to use with one click or a number key. Stored
	# here, on the runtime member, not on the CharacterDef -- that resource is shared
	# and must never be changed while the game runs. Cooldowns count down in
	# Party._process.
	var quick: Array = [null, null]
	var quick_cooldown: Array = [0.0, 0.0]

	# Magic: mana (float, regenerating; spells need whole points) and active buffs,
	# each {"spell": SpellDef, "left": seconds}.
	var mana := 0.0
	var buffs: Array = []
	# Food: HP a second while eating (replaced, never stacked, by eating again) and sickness from bad food.
	var food_left := 0.0
	var food_rate := 0.0
	var food_acc := 0.0
	var sick_left := 0.0
	var sick_rate := 0.0
	var sick_acc := 0.0
	var cooldown_total := 0.0  # How long the wait now running was when it began (the clock wipe on the hands).
	var spell_wait := {}    # SpellDef -> seconds before this hero may cast it again (SpellDef.recast_seconds).
	var second_wind_used := false  # Second wind (a perk): once a fight; cleared when the fight is over. Not saved.
	var free_spell := false        # Arcane surge (a perk): a spell kill makes the next spell cost nothing. Not saved.
	var rage := 0.0         # CharacterDef.rages: the rage bar, 0 to RAGE_FULL (Party "Rage"). Saved.
	var raging_left := 0.0  # ...and the seconds the rage has left once it has caught (0: not raging). Saved.
	var songs: Array = []   # A Bard: the songs playing, oldest first, each {"spell": SpellDef, "played": seconds} (Party "Songs"). Saved.
	var enchants: Array = []  # A Spellsword: what is on the blade, oldest first, each {"spell": SpellDef, "hits": landed blows left, "left": seconds} (Party "The enchanted blade"). Saved.
	var shape: Resource = null  # A Druid: the SpellDef of the shape she is in (Party "Shapes and poultices"), or null for her own. Saved...
	var shape_left := 0.0       # ...with the seconds it has left.
	var poultice_left := 0.0    # A poultice on this hero: seconds left, HP a second, and what is owed. Saved.
	var poultice_rate := 0.0
	var poultice_acc := 0.0
	var poultice_thorns := 0    # Thornskin (a perk): what a blow on them costs the striker...
	var poultice_by := -1       # ...in the name of this hero.
	var cure_left := 0.0        # Bitter root (a perk): seconds in which nothing makes them sick. Saved.
	var vow_broken := false     # A Paladin (CharacterDef.keeps_vow): he left one alive (Party "The Vow, Judgement and the aura"). Saved...
	var vow_mends_in := 0.0     # ...with the seconds until it mends by itself (Make amends; 0: only a fight won will do).
	var judge: Resource = null  # Judgement is ready: the SpellDef...
	var judge_blows := 0        # ...for this many landed blows...
	var judge_left := 0.0       # ...in this many seconds. Saved.
	var calm_heal := 0.0    # Quiet breath (a perk): HP owed, given in whole points.
	var song_heal := 0.0    # Hearty supper (a perk): HP owed to this hero by somebody's song, given in whole points.
	var sour_used := false  # Sour note (a perk): once a fight. Not saved.
	var shots := 0          # Shots fired this run (Volley counts them). Not saved.
	var stifled := 0.0      # Healing a Stifling curse has taken and not yet taken off (parts of a point).
	var oiled_hits := 0     # Oil on the weapon: this many more landed melee hits do +2 fire (a flask used on it: LightConfig "Oil").
	var shaken_left := 0.0  # A resurrected Cleric: seconds until their faith steadies (no mana, no prayer until then).
	var seized_by = null    # The monster whose fist they are in (Party.seize): they cannot act. Not saved.
	var had_light := false  # Held a lit light last frame (banter when one is taken up; see _tick_lights).

	func is_alive() -> bool:
		return hp > 0

	## What is in their hands to use: nothing while they have paws (it is all still there when they change back).
	func held() -> Array:
		return hands if shape == null else []

	func is_minion() -> bool:
		return was != null

	## What the player sees: the hero's own name ("Brother Felix"), or their class if they have none.
	func name() -> String:
		if own_name != "":
			return own_name
		return def.hero_name if def.hero_name != "" else def.display_name

	## Their picture: alive or dead as they are now, or "hurt" for the flash when struck.
	func portrait(state := "") -> Texture2D:
		if shape != null and is_alive():
			return Portraits.shape_texture(def, shape.shape, state)
		return Portraits.texture(def, look, state if state != "" else ("" if is_alive() else "dead"))

	## The class as a key ("cleric"): what banter and ItemDef.cant_use match, whatever the hero is called.
	func class_id() -> String:
		return def.class_id if def.class_id != "" else def.display_name.to_lower()

	## A name that fits a narrow label (the party panel): the whole name if it fits, else its last word, cut to length.
	func short_name(max_chars := 9) -> String:
		var full := name()
		if full.length() <= max_chars:
			return full
		var last := full.get_slice(" ", full.get_slice_count(" ") - 1)
		return last.substr(0, max_chars)


var xp := 0              # Shared party XP (levelling.gd); everyone has a share, dead or alive. Saved.
var xp_awards := []      # [amount, reason] of every award this run, for tests.
var last_hit_side := "front"  # Where the latest blow came from (the HUD's full-view flash is for the front only).
var _casting_from: Resource   # The book, symbol or charm behind the cast going on (its quality), or null.
var fight: Node               # The fight tracker (fight_tracker.gd): is the party in a fight, and has "Something's behind you!" been said in it.
var _wipe_shown := false      # The party is wiped and Game over has been shown (see _check_wiped).
var _light_level := 0.0       # The light level last sent with GameEvents.light_changed (see light_level).
var members: Array = []  # The HEROES, front row first. Reordered by set_formation. With no minion about, a hero's index is their slot.
var minions: Array = []  # Members raised from corpses (minion.gd), at most two. They stand among the heroes: see bodies() and member().

## The formation: the hero_index standing in each position, e.g. [0, 1, 2, 3] by default
## or [2, 1, 0, 3] after the fighter and thief swap. This is the party data a save/load
## stores; restore it with set_formation(). Everything keyed by position (front row =
## slots 0-1, who can melee, who a monster can reach, the HUD panels) follows it.
var formation: Array[int] = []
@onready var player: Node3D = get_node_or_null(player_path)


func _enter_tree() -> void:
	add_to_group("party")
	DungeonMap.holy_light = false
	Levelling.monster_level = 1  # A new party: the monsters built with this scene start at level 1 (load_state raises them).


func _ready() -> void:
	var bus := get_node_or_null("/root/GameEvents")
	if bus != null:  # Deferred, so "+10 XP." follows the line for the event that earned it.
		bus.monster_killed.connect(func(def: Resource, cell: Vector2i, killer: int):
			if not _was_intruder(cell):  # (Asked now, while the body is there; paid after the line for the kill.)
				_on_kill_xp.call_deferred(def, cell, killer))
		bus.puzzle_solved.connect(_on_puzzle_xp, CONNECT_DEFERRED)
		bus.wall_broken.connect(_on_wall_opened_xp, CONNECT_DEFERRED)
		bus.wall_purified.connect(_on_wall_opened_xp, CONNECT_DEFERRED)
		bus.secret_door_opened.connect(_on_wall_opened_xp, CONNECT_DEFERRED)
		bus.legendary_found.connect(_on_legendary_xp, CONNECT_DEFERRED)
		bus.remains_searched.connect(_on_remains_xp, CONNECT_DEFERRED)
		bus.ambush_survived.connect(_on_ambush_xp, CONNECT_DEFERRED)
		bus.fight_ended.connect(_on_fight_over_perks)
		bus.fight_started.connect(_on_fight_started_perks)
		bus.monster_killed.connect(_on_kill_perks)
		bus.camp_made.connect(_on_camp_perks)
		bus.fight_ended.connect(_judge_vow)
		bus.level_completed.connect(_judge_stairs)
		bus.camp_ended.connect(func(_interrupted: bool): dismiss_minions())  # The party wakes.
	fight = FightTracker.new()
	fight.name = "FightTracker"
	add_child(fight)
	hero_defs = hero_defs.duplicate()  # (The scene's own array stays the ready-made four.)
	for i in hero_defs.size():
		hero_defs[i] = PartySetup.class_for(i, hero_defs[i])
		var m := Member.new()
		m.def = hero_defs[i]
		m.base = HeroStats.new()
		m.start = PartySetup.scores_for(i, m.def)
		m.own_name = str(PartySetup.names.get(i, ""))
		m.look = int(PartySetup.looks.get(i, 0))
		_reset_base(m)
		m.hero_index = i
		m.slot = i
		m.hp = stats(m).max_hp
		m.mana = stats(m).max_mana
		m.backpack.resize(m.def.pack_size)
		# Starting kit: what each hero holds when a run begins.
		for h in mini(HAND_SLOTS, m.def.start_hands.size()):
			var item: Resource = m.def.start_hands[h]
			if item != null:
				var n: int = m.def.start_hand_counts[h] if h < m.def.start_hand_counts.size() else 1
				m.hands[h] = ItemStack.of_kit(item, n)
		for q in mini(QUICK_SLOTS, m.def.start_quick.size()):
			var item: Resource = m.def.start_quick[q]
			if item != null:
				var n: int = m.def.start_quick_counts[q] if q < m.def.start_quick_counts.size() else 1
				m.quick[q] = ItemStack.of(item, maxi(1, n))
		for b in mini(m.backpack.size(), m.def.start_backpack.size()):
			if m.def.start_backpack[b] != null:
				m.backpack[b] = ItemStack.of(m.def.start_backpack[b], 1)
		members.append(m)
		formation.append(i)
	if not PartySetup.formation.is_empty():
		set_formation(PartySetup.formation)  # The order chosen on the party screen.
	sync_light_level()  # The light the party starts with is not news.


func _process(delta: float) -> void:
	if holy_light_left > 0.0:
		holy_light_left = maxf(0.0, holy_light_left - delta)
		holy_light_stack.burn_left = holy_light_left
		if holy_light_left <= 0.0:
			end_holy_light()
	if grabbed_left > 0.0:
		grabbed_left = maxf(0.0, grabbed_left - delta)
		if grabbed_left <= 0.0 or not is_instance_valid(grabbed_by):  # Its time is up, or the monster has gone (cleared away).
			release_grab("time")
	if webbed_left > 0.0:
		webbed_left = maxf(0.0, webbed_left - delta)
		if webbed_left <= 0.0:
			_say("The webbing tears loose.")
			Events.send(get_tree(), "web_ended", [])
	for m in members:
		m.cooldown_left = maxf(0.0, m.cooldown_left - delta)
		for spell in m.spell_wait.keys():
			m.spell_wait[spell] -= delta
			if m.spell_wait[spell] <= 0.0:
				m.spell_wait.erase(spell)
		for i in QUICK_SLOTS:
			m.quick_cooldown[i] = maxf(0.0, m.quick_cooldown[i] - delta)
		if not camping:  # (A camp settles the meal, the sickness and the burn timers itself: Camp.begin / Camp.rest.)
			_tick_food(m, delta)
			_tick_poultice(m, delta)
		if not m.is_alive():
			m.shaken_left = 0.0  # Dying ends it.
		elif camping:
			pass  # The camp raises mana evenly over the rest (camp.gd), so the slow regeneration waits.
		elif m.shaken_left > 0.0:
			m.shaken_left -= delta
			if m.shaken_left <= 0.0:
				m.shaken_left = 0.0
				_say("%s's faith steadies." % m.name())
		else:
			m.mana = minf(stats(m).max_mana, m.mana + delta / MANA_REGEN_TIME * (1.0 + perk_value(m, "mana_faster") + song_effect("patience", m)))  # Deep breath
		for b in m.buffs:
			b.left -= delta
		m.buffs = m.buffs.filter(func(b): return b.left > 0.0)
		if not camping:  # "Lights do not burn down during a rest. The fire is the light."
			_tick_lights(m, delta)
	if not camping:
		_tick_rage(delta)
		_tick_songs(delta)
		_tick_calm(delta)
		_tick_enchants(delta)
		_tick_shapes(delta)
		_tick_vow(delta)
	_tick_tracking()
	_tick_minions(delta)
	if at_campfire():
		recharge_lights()
	_check_light_level()
	_tick_items(0.0 if camping else delta)  # Item behaviours (step 11) and the first sight of a legendary (7g).


# --------------------------------------------------------------------------
# Hit points: hurt() and heal() are the only places a hero's hp changes in play
# --------------------------------------------------------------------------
# (A new run sets hp in _ready, loading a save sets it in save_game.gd, and the test room's refill key sets it: those
# put a state in place, they are not things that happen to a hero.)

## Take `amount` HP from a living hero. `source` says what did it ("monster", "sickness", later a trap or a curse) and
## goes out with GameEvents.hero_hurt. With can_kill false the last HP is never taken (sickness). At 0 HP the hero is
## dead: their buffs end, GameEvents.hero_died is sent, and if nobody is left the party is wiped (Game over, at the end
## of this frame so that whatever struck the blow can finish its own messages first). Returns the HP actually lost.
func hurt(m: Member, amount: int, source := "", can_kill := true) -> int:
	if m == null or not m.is_alive() or amount <= 0:
		return 0
	if source in ["fire", "acid", "gas"]:  # A cloak keeps some of it off.
		amount = maxi(1, ceili(amount * (1.0 - minf(0.75, gear_value(m, "burn_soak")))))
	if can_kill and amount >= m.hp and perk_value(m, "unbroken") > 0.0 and not DungeonMap.flag("perk.unbroken.%d" % m.hero_index, false):
		can_kill = false  # Unbroken: once between camps, the killing blow leaves 1 HP.
		DungeonMap.set_flag("perk.unbroken.%d" % m.hero_index, true)
		_say.call_deferred("%s will not go down." % m.name())
	if m.raging_left > 0.0 and perk_value(m, "rage_undying") > 0.0:
		can_kill = false  # Too angry to die.
	if can_kill and amount >= m.hp and not m.is_minion() and _dies_for(m, amount, source):
		return 0  # In your place: somebody else took it.
	var lost := mini(amount, m.hp if can_kill else m.hp - 1)
	if lost <= 0:
		return 0
	m.hp -= lost
	var wind := perk_value(m, "second_wind")
	if wind > 0.0 and m.hp > 0 and m.hp * 4 < stats(m).max_hp and not m.second_wind_used and fight != null and fight.in_fight:
		m.second_wind_used = true  # Second wind: once a fight.
		m.hp = mini(stats(m).max_hp, m.hp + ceili(stats(m).max_hp * wind))
		_say.call_deferred("%s finds a second wind." % m.name())
	_add_rage(m, RAGE_FULL * lost / (stats(m).max_hp * RAGE_HP_SHARE))
	if m.hp == 0:
		m.buffs.clear()
		m.rage = 0.0
		m.raging_left = 0.0
		m.enchants.clear()
		m.judge = null
		_end_poultice(m)
		_own_shape(m)
		stop_songs(m)
	hp_changed.emit(m.slot)
	if m.is_minion():  # No hero: no news of one hurt or fallen. It goes at the end of the frame, once the blow has been told.
		if m.hp == 0:
			_minion_falls.call_deferred(m)
		return lost
	Events.send(get_tree(), "hero_hurt", [m.hero_index, lost, source])
	if m.hp == 0:
		Events.send(get_tree(), "hero_died", [m.hero_index])
		_try_miracle(m)
		_check_wiped.call_deferred()
	return lost


## Miracle (a perk): while its owner lives, once between camps, a hero who falls is raised 3 s later at a share of their HP.
func _try_miracle(fallen: Member) -> void:
	for saint in members:
		var share := perk_value(saint, "miracle")
		if saint != fallen and saint.is_alive() and share > 0.0 and not DungeonMap.flag("perk.miracle.%d" % saint.hero_index, false):
			DungeonMap.set_flag("perk.miracle.%d" % saint.hero_index, true)
			_wipe_shown = true  # (Not over yet: the wipe check waits for the miracle.)
			get_tree().create_timer(MIRACLE_SECONDS, false).timeout.connect(_miracle.bind(saint, fallen, share))
			return


func _miracle(saint: Member, fallen: Member, share: float) -> void:
	_wipe_shown = false
	if not saint.is_alive() or fallen.is_alive():
		_check_wiped()
		return
	heal(fallen, ceili(stats(fallen).max_hp * share), "revive", true)
	fallen.shaken_left = 0.0
	fallen.mana = 0.0
	_cue("bless")
	revived.emit(fallen.slot, false)
	Events.send(get_tree(), "hero_revived", [fallen.hero_index, false])
	_say("The Light answers %s: %s rises." % [saint.name(), fallen.name()])


func _on_fight_over_perks() -> void:
	for m in members:
		m.second_wind_used = false
		m.sour_used = false


func _on_fight_started_perks() -> void:
	for m in members:
		var start := perk_value(m, "rage_start")  # Blood up.
		if m.def.rages and m.is_alive() and m.raging_left <= 0.0 and start > 0.0:
			m.rage = maxf(m.rage, RAGE_FULL * start)


## The killer's own reward: rage for the Barbarian, and Red feast.
func _on_kill_perks(_def: Resource, _cell: Vector2i, killer: int) -> void:
	var m := member_by_hero(killer)
	if m == null or not m.is_alive():
		return
	_add_rage(m, RAGE_PER_KILL)
	if holds_curse(m, "grasping"):
		_grasp(m)
	var share := perk_value(m, "kill_heal")
	if share > 0.0:
		var healed := heal(m, maxi(1, roundi(stats(m).max_hp * share)), "perk")
		if healed > 0:
			food_tick.emit(m.slot, healed)  # (The same small "+2" on the HP bar.)


# --------------------------------------------------------------------------
# Rage (the Barbarian, CharacterDef.rages; docs/combat_design.md "The Barbarian")
# --------------------------------------------------------------------------

const RAGE_FULL := 100.0
const RAGE_HP_SHARE := 0.5    # Losing this share of full HP fills the bar (a share, so it keeps pace with the levels).
const RAGE_PER_KILL := 10.0
const RAGE_SECONDS := 10.0    # How long a full bar burns.
const RAGE_DAMAGE := 0.5      # Added to his melee blows while it does.
const RAGE_DRAIN := 5.0       # Lost each second out of a fight.


## How long this hero's rage burns (Unstoppable: half as long again).
func rage_seconds(m: Member) -> float:
	return RAGE_SECONDS * (1.0 + perk_value(m, "rage_longer"))


## Fill the bar. Nothing goes in while it burns. A full one catches on the next frame (_tick_rage), once the blow has been told.
func _add_rage(m: Member, amount: float) -> void:
	if m.def.rages and m.raging_left <= 0.0:
		m.rage = minf(RAGE_FULL, m.rage + amount * (1.0 + perk_value(m, "rage_fill")))


func _tick_rage(delta: float) -> void:
	for m in members:
		if not m.def.rages or not m.is_alive():
			m.rage = 0.0
			m.raging_left = 0.0
		elif m.raging_left > 0.0:
			m.raging_left = maxf(0.0, m.raging_left - delta)
			if m.raging_left <= 0.0:
				_say("%s's rage burns out." % m.name())
		elif m.rage >= RAGE_FULL - 0.001:
			_ignite(m)
		elif not fight.in_fight:
			m.rage = maxf(0.0, m.rage - RAGE_DRAIN * delta)


func _ignite(m: Member) -> void:
	m.rage = 0.0
	m.raging_left = rage_seconds(m)
	_cue("rage")
	_say("%s flies into a rage!" % m.name())
	Events.send(get_tree(), "rage_full", [m.hero_index])
	if is_grabbed():
		release_grab("broken")
	if is_seized(m):
		let_go(m.seized_by, m, "rage")
	if perk_value(m, "rage_flinch") > 0.0:  # Roar.
		_flinch_beside("roar")


## Every monster on the four tiles beside the party flinches (tiers 1 and 2: Monster.flinch), from the roar or the sour note.
func _flinch_beside(what: String) -> void:
	if player == null:
		return
	var flinched := 0
	for dir in player.DIRS:
		var monster = DungeonMap.occupied.get(player.cell + dir)
		if monster != null and is_instance_valid(monster) and monster.flinch(player.cell):
			flinched += 1
	if flinched > 0:
		_say("%d %s from the %s." % [flinched, "flinches" if flinched == 1 else "flinch", what])


## Wide swing (a perk): a raging blow also does a share of itself to one monster beside the target.
func _wide_swing(m: Member, struck: Node, damage: int) -> void:
	var other := _monster_beside(struck)
	if other == null:
		return
	var blow := {"hit": true, "damage": damage, "chance": 100, "crit": false, "by": m.hero_index}
	other.take_hit(blow)
	_say("%s catches the %s too for %d." % [m.name(), other.def.display_name.to_lower(), int(blow.damage)])


# --------------------------------------------------------------------------
# Songs (the Bard, SpellDef.song; docs/combat_design.md "The Bard")
# --------------------------------------------------------------------------

const SONG_DRAIN := 1.0 / 3.0     # Mana a second for each song that plays: 1 every 3 s.
const CALM_SECONDS := 5.0         # Quiet breath (a perk) heals its share this often.
const SONG_HEAL_SECONDS := 5.0    # Hearty supper heals its share this often.
const FINALE_MIN_SECONDS := 20.0  # A song must have played this long for the Finale...
const FINALE_SECONDS := 8.0       # ...which lasts this long.

var finale_left := 0.0  # Finale (a perk): seconds the whole party has finale_crit more crit. Not saved.
var finale_crit := 0


func is_playing(m: Member, spell: Resource) -> bool:
	return m.songs.any(func(s): return s.spell == spell)


## How strong this hero's songs are (1.0: as written): their Charisma and Crescendo.
func song_power(m: Member) -> float:
	return 1.0 + stats(m).song_bonus / 100.0 + perk_value(m, "song_power")


## What a song of this kind does for this hero now (0.0: none plays). Never their own.
func song_effect(kind: String, m: Member) -> float:
	var best := 0.0
	for singer in members:
		if singer == m:
			continue
		for s in singer.songs:
			if s.spell.song == kind:
				best = maxf(best, s.spell.song_strength * song_power(singer))
	return best


## Rousing chorus (a perk): to-hit for the whole party while its owner plays anything.
func _chorus_hit() -> int:
	var best := 0
	for singer in members:
		if not singer.songs.is_empty():
			best = maxi(best, int(perk_value(singer, "song_hit")))
	return best


## A song chosen from the list (cast): the one that plays is stopped, which is free; another one starts, taking the place of the
## oldest if there is no room for both.
func _toggle_song(m: Member, spell: Resource) -> bool:
	if is_playing(m, spell):
		stop_songs(m, spell)
		return true
	if camping or is_grabbed():
		_say("This is no time for a song.")
		return false
	if not can_afford(m.slot, spell):
		_say("Not enough mana.")
		Events.send(get_tree(), "mana_low", [m.hero_index])
		return false
	while m.songs.size() >= 1 + int(perk_value(m, "songs")):  # Medley: two at once.
		_end_song(m, m.songs[0], true)
	_spend_mana(m, spell)
	m.songs.append({"spell": spell, "played": 0.0})
	_start_cooldown(m)
	_cue(spell.sound)
	_say("%s starts the %s." % [m.name(), spell.display_name.to_lower()])
	Events.send(get_tree(), "song_started", [m.hero_index, spell.song])
	if perk_value(m, "song_flinch") > 0.0 and fight.in_fight and not m.sour_used:  # Sour note.
		m.sour_used = true
		_flinch_beside("sour note")
	return true


## Stop one of this hero's songs, or all of them.
func stop_songs(m: Member, spell: Resource = null) -> void:
	for s in m.songs.duplicate():
		if spell == null or s.spell == spell:
			_end_song(m, s)


## `replaced`: another song follows at once, so there is no closing phrase and no news.
func _end_song(m: Member, s: Dictionary, replaced := false) -> void:
	m.songs.erase(s)
	if perk_value(m, "finale") > 0.0 and s.played >= FINALE_MIN_SECONDS and m.is_alive() and not camping:
		finale_crit = int(perk_value(m, "finale"))
		finale_left = FINALE_SECONDS
		_say("The finale stirs the party.")
	if replaced:
		return
	_cue("song_stop")
	_say("The %s ends." % s.spell.display_name.to_lower())
	Events.send(get_tree(), "song_stopped", [m.hero_index, s.spell.song])


func _tick_songs(delta: float) -> void:
	finale_left = maxf(0.0, finale_left - delta)
	for m in members:
		for s in m.songs.duplicate():
			s.played += delta
			m.mana = maxf(0.0, m.mana - delta * SONG_DRAIN * (1.0 - perk_value(m, "song_cheaper")))  # Encore.
			var share := perk_value(m, "song_heal") if s.spell.song == "supper" else 0.0
			if share > 0.0:  # Hearty supper: everyone else, a little at a time.
				for other in members:
					if other != m and other.is_alive() and other.hp < stats(other).max_hp:
						other.song_heal += stats(other).max_hp * share * song_power(m) * delta / SONG_HEAL_SECONDS
						var whole := int(other.song_heal)
						other.song_heal -= whole
						if whole > 0 and heal(other, whole, "song") > 0:
							food_tick.emit(other.slot, whole)
			if m.mana <= 0.0:
				stop_songs(m)
				break


# --------------------------------------------------------------------------
# The enchanted blade (the Spellsword, SpellDef.enchantment; docs/combat_design.md "The Spellsword")
# --------------------------------------------------------------------------

const ENCHANT_HITS := 4          # Landed blows an enchantment lasts...
const ENCHANT_SECONDS := 20.0    # ...or seconds, whichever comes first.
const ENCHANT_FIRE := Vector2i(2, 4)  # Fire: added to each landed blow.
const ENCHANT_SLOW := 4.0        # Frost: seconds of the slowed status, by the monster's tier.
const ENCHANT_JOLT := 0.25       # Shock: the chance that a landed blow costs the monster its next one...
const ENCHANT_JOLT_TOUGH := 0.10 # ...and the same at tier 3 and 4.
const BLADE_GLOW := "res://data/spells/blade_glow.tres"  # The light of a burning blade (a LIGHT ItemDef).
const BURNING := "res://data/statuses/burning.tres"      # Wildfire leaves it on the monster.
const ENCHANT_WORDS := {  # kind: [as it goes on, as it ends]; {who} and {blade} are filled in.
	"fire": ["Fire runs along {who}'s {blade}.", "The fire on {who}'s {blade} goes out."],
	"frost": ["Frost creeps along {who}'s {blade}.", "The frost on {who}'s {blade} melts."],
	"shock": ["Sparks crawl along {who}'s {blade}.", "The sparks on {who}'s {blade} die."],
}


## Everything this hero's class can do without an item: its abilities, and any a perk has taught (Spellstrike's `learns`).
func abilities_of(m: Member) -> Array:
	if m.shape != null:  # No casting with paws: only the way back.
		return [load(CHANGE_BACK)]
	var out: Array = m.def.abilities.duplicate()
	for perk in perks_of(m):
		if perk.effects.has("learns"):
			out.append(load(perk.effects.learns))
	return out


# --------------------------------------------------------------------------
# Shapes and poultices (the Druid, C.14; docs/combat_design.md "The Druid")
# --------------------------------------------------------------------------

const CHANGE_BACK := "res://data/spells/change_back.tres"
const THORNS_FROM_LEVEL := 13  # Thornskin does 1 more for every THORNS_LEVELS above its own level.
const THORNS_LEVELS := 4


## Does this hero pray to the Light, through a holy symbol? (The Druid's magic is divine too, but the land's.)
func _prays(m: Member) -> bool:
	return m.def.magic == ItemDef.Magic.DIVINE and not m.def.of_the_land


## Why nothing can be put in, taken from or used by a hero in a shape.
func paws_text(m: Member) -> String:
	return "%s has only paws just now." % m.name()


## Into a shape, or back out of it ("own"). Refused in the tentacles' grip and during a rest.
func _change_shape(m: Member, spell: Resource) -> bool:
	if camping:
		_say("Not while the party rests.")
		return false
	if is_grabbed():
		_say("There is no room to change in this grip.")
		return false
	if spell.shape == "own":
		_change_back(m)
	else:
		if not can_afford(m.slot, spell):
			_say("Not enough mana.")
			Events.send(get_tree(), "mana_low", [m.hero_index])
			return false
		_spend_mana(m, spell)
		var light = null
		for stack in m.hands:
			if stack != null and stack.def.is_light():
				light = stack.def
		m.shape_left = spell.shape_seconds * (1.0 + perk_value(m, "shape_longer"))  # Old growth, the Antler Staff (asked while she still holds it).
		m.shape = spell
		_cue(spell.sound)
		_say("Fur closes over %s. A %s looks up." % [m.name(), spell.shape])
		if light != null:
			_say("%s's %s goes out as fur comes in." % [m.name(), light.display_name.to_lower()])
		_shape_changed(m)
		_banter("shapeshift", m, null, {"form": spell.shape})
	if perk_value(m, "free_shape") <= 0.0:  # Second skin: no wait at all.
		_start_cooldown(m, 1.0 - perk_value(m, "cast_faster"))
	return true


func _change_back(m: Member) -> void:
	_own_shape(m)
	_cue("change_back")
	_say("The fur falls away. %s stands up." % m.name())
	_shape_changed(m)
	_banter("change_back", m)


## Her own shape again, with no news (death, a rest).
func _own_shape(m: Member) -> void:
	if m.shape == null:
		return
	m.shape = null
	m.shape_left = 0.0
	hp_changed.emit(m.slot)  # (The panel redraws.)


func _shape_changed(m: Member) -> void:
	hp_changed.emit(m.slot)
	buff_cast.emit([m.slot], "druid_fur")
	_check_light_level()


## Its time runs. In the tentacles' grip she cannot change back, so it lasts until they let go.
func _tick_shapes(delta: float) -> void:
	for m in members:
		if m.shape == null:
			continue
		m.shape_left = maxf(0.0, m.shape_left - delta)
		if m.shape_left <= 0.0 and not is_grabbed():
			_change_back(m)


## A poultice on a hero: a slow cure beside any meal; a second one starts it again.
func _poultice(m: Member, spell: Resource, t: Member) -> bool:
	if camping:
		_say("Not while the party rests.")
		return false
	if t == null or not t.is_alive() or t.is_minion():
		_say("%s is beyond help." % t.name() if t != null else "No one to target.")
		return false
	if t.hp >= stats(t).max_hp and perk_value(m, "thorns") <= 0.0 and perk_value(m, "poultice_cure") <= 0.0:
		_say("%s is already healthy." % t.name())
		return false
	if not can_afford(m.slot, spell):
		_say("Not enough mana.")
		Events.send(get_tree(), "mana_low", [m.hero_index])
		return false
	_spend_mana(m, spell)
	_start_cooldown(m, 1.0 - perk_value(m, "cast_faster"))
	var who := [t]
	if perk_value(m, "poultice_second") > 0.0:  # Overgrowth: also on whoever else is hurt most.
		var worst: Member = null
		for o in members:
			if o != t and o.is_alive() and o.hp < stats(o).max_hp and (worst == null or stats(o).max_hp - o.hp > stats(worst).max_hp - worst.hp):
				worst = o
		if worst != null:
			who.append(worst)
	for o in who:
		_put_poultice(m, spell, o)
	_cue(spell.sound)
	buff_cast.emit(who.map(func(o): return o.slot), "druid_leaves")
	_say("%s binds a poultice on %s." % [m.name(), _and_list(who.map(func(o): return o.name()))])
	_banter("poultice", m, null, {"target": t.class_id()})
	return true


func _put_poultice(m: Member, spell: Resource, t: Member) -> void:
	var strength := Quality.scale(spell.poultice_heal + stats(m).heal_bonus, spell.poultice_heal + stats(m).heal_bonus, charm_of(m))  # Wisdom; a charm in her hand.
	var amount := ceili(CombatRules.roll_damage(strength.x, strength.y) * (1.0 + perk_value(m, "heal_more")) - 0.001)  # Deep roots.
	t.poultice_left = spell.poultice_seconds
	t.poultice_rate = float(maxi(1, amount)) / spell.poultice_seconds
	t.poultice_acc = 0.0
	var thorns := int(perk_value(m, "thorns"))
	t.poultice_thorns = thorns + maxi(0, m.level - THORNS_FROM_LEVEL) / THORNS_LEVELS if thorns > 0 else 0
	t.poultice_by = m.hero_index
	var cure := perk_value(m, "poultice_cure")
	if cure > 0.0:  # Bitter root: what ails them is gone, and stays away.
		t.sick_left = 0.0
		t.sick_acc = 0.0
		t.cure_left = cure
	var now := heal(t, int(perk_value(m, "poultice_now")), "spell")
	if now > 0:
		food_tick.emit(t.slot, now)


func _end_poultice(m: Member) -> void:
	m.poultice_left = 0.0
	m.poultice_acc = 0.0
	m.poultice_thorns = 0
	m.cure_left = 0.0


func _tick_poultice(m: Member, delta: float) -> void:
	m.cure_left = maxf(0.0, m.cure_left - delta)
	if m.poultice_left <= 0.0:
		return
	m.poultice_acc += m.poultice_rate * minf(delta, m.poultice_left)
	m.poultice_left = maxf(0.0, m.poultice_left - delta)
	var whole := int(m.poultice_acc + 0.001)
	if whole > 0:
		m.poultice_acc -= whole
		var healed := heal(m, whole, "poultice")
		if healed > 0:
			food_tick.emit(m.slot, healed)


## A camp settles it: the rest of its healing at once (camp.gd).
func settle_poultice(m: Member) -> void:
	if m.poultice_left > 0.0:
		heal(m, ceili(m.poultice_left * m.poultice_rate + m.poultice_acc - 0.001), "poultice")
	m.poultice_left = 0.0
	m.poultice_acc = 0.0


func _thorns(monster, damage: int, by: int) -> void:
	if not is_instance_valid(monster) or monster.dying:
		return
	monster.take_hit({"hit": true, "damage": damage, "chance": 100, "by": by})
	_say("The poultice stings the %s for %d." % [monster.def.display_name.to_lower(), damage])


## Reclaim: what Bless does for a cursed place, done by roots. A corrupted wall in front, or a pocket in the curse's air.
func _reclaim(m: Member, spell: Resource) -> bool:
	var wall: bool = DungeonMap.is_corrupted(player.cell + player.DIRS[player.facing])
	if camping:
		_say("Not while the party rests.")
		return false
	if not wall and DungeonMap.curse_zone_near(player.cell, 1) == "":
		_say("There is nothing here to reclaim.")  # Nothing is spent.
		return false
	if not can_afford(m.slot, spell):
		_say("Not enough mana.")
		Events.send(get_tree(), "mana_low", [m.hero_index])
		return false
	var text := "%s kneels to the stone." % m.name()
	if wall:
		var done := _bless_corruption(m)
		if done == "":
			return false  # (It is already on its way out.)
		text += done
	else:
		get_tree().call_group("curse_zones", "open_pocket", player.cell, spell.pocket_seconds)
		text += " The air steadies."
	_spend_mana(m, spell)
	_start_cooldown(m, 1.0 - perk_value(m, "cast_faster"))
	_cue(spell.sound)
	buff_cast.emit([m.slot], "druid_leaves")
	_say(text)
	return true


# --------------------------------------------------------------------------
# The Vow, Judgement and the aura (the Paladin, C.15; docs/combat_design.md "The Paladin")
# --------------------------------------------------------------------------

const JUDGEMENT_BURNS_MINION := 3  # What the holy flash does to every minion in the party.
const DAWN_REACH := 2              # Dawn: tiles round the party (diagonals count one).


## The defence every hero has from a living Paladin whose Vow holds (Beacon adds to it).
func aura() -> int:
	var best := 0
	for m in members:
		if m.def.aura_defence > 0 and m.is_alive() and not m.vow_broken:
			best = maxi(best, m.def.aura_defence + int(perk_value(m, "aura_more")))
	return best


## A fight is over: every monster that struck or was struck in it dead, and his Vow holds (again); one left alive, and it is broken.
## A fight in which nobody was struck is neither.
func _judge_vow() -> void:
	if fight.foes == 0:
		return
	for m in members:
		if not m.def.keeps_vow or not m.is_alive():
			continue
		if fight.left_alive > 0:
			_break_vow(m)
		elif m.vow_broken:
			_mend_vow(m, "The fight is won. %s's Vow holds again.")


## The stairs, with a fight unfinished, are walking away from it.
func _judge_stairs() -> void:
	if fight.in_fight and fight.still_alive() > 0:
		for m in members:
			if m.def.keeps_vow and m.is_alive():
				_break_vow(m)


func _break_vow(m: Member) -> void:
	m.vow_mends_in = perk_value(m, "vow_mends")  # Make amends (counted again from the last one he left).
	if m.vow_broken:
		return
	m.vow_broken = true
	_cue("vow_broken")
	_say("An enemy was left alive. %s's Vow is broken." % m.name())
	_banter("vow_broken", m)


func _mend_vow(m: Member, words: String) -> void:
	m.vow_broken = false
	m.vow_mends_in = 0.0
	_cue("vow_restored")
	_say(words % m.name())
	_banter("vow_restored", m)


func _tick_vow(delta: float) -> void:
	for m in members:
		if m.judge != null:
			m.judge_left -= delta
			if m.judge_left <= 0.0:
				m.judge = null
				_say("%s's Judgement passes." % m.name())
		if m.vow_broken and m.vow_mends_in > 0.0 and m.is_alive():
			m.vow_mends_in -= delta
			if m.vow_mends_in <= 0.0:
				_mend_vow(m, "%s has made amends. The Vow holds again.")


## Would Judgement go into the ground just now: a corrupted wall in front, or cursed air with no monster in front?
func _judges_ground() -> bool:
	if player == null:
		return false
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	return DungeonMap.is_corrupted(front) or (_monster_in_reach(1) == null and DungeonMap.curse_zone_near(player.cell, 1) != "")


func _call_judgement(m: Member, spell: Resource) -> bool:
	if camping:
		_say("Not while the party rests.")
		return false
	var ground := _judges_ground()
	var blows := 1 + int(perk_value(m, "judgement_blows"))  # Zeal: two.
	if not ground and m.judge != null and m.judge_blows >= blows:
		_say("%s is ready to strike already." % m.name())  # Nothing is spent.
		return false
	if not can_afford(m.slot, spell):
		_say("Not enough mana.")
		Events.send(get_tree(), "mana_low", [m.hero_index])
		return false
	var text := "%s calls down Judgement." % m.name()
	if ground and DungeonMap.is_corrupted(player.cell + player.DIRS[player.facing]):
		var done := _bless_corruption(m)
		if done == "":
			return false  # (It is already on its way out.)
		text += done
	elif ground:
		get_tree().call_group("curse_zones", "open_pocket", player.cell, spell.pocket_seconds)
		text += " The air steadies."
	else:
		text += " The next %s will burn." % ("blow" if blows == 1 else "blows")
	_spend_mana(m, spell)
	_start_cooldown(m, 1.0 - perk_value(m, "cast_faster"))
	if ground:
		get_tree().call_group("spell_effects", "holy_pulse")
	else:
		m.judge = spell
		m.judge_blows = blows
		m.judge_left = spell.judgement_seconds
	_cue(spell.sound)
	_say(text)
	if not ground:
		_banter("judgement", m)
	return true


## What Judgement adds against this monster: more for the undead and the cursed, and +1 every second level.
func judgement_bonus(m: Member, spell: Resource, monster: Node) -> int:
	var foul: bool = monster.def.undead or monster.def.cursed
	var oath := 0 if m.vow_broken else int(perk_value(m, "vow_judgement"))  # The Oathblade.
	return CombatRules.roll_damage(spell.judgement.x if foul else spell.judgement_plain.x, spell.judgement.y if foul else spell.judgement_plain.y) + m.level / 2 + oath


## A landed melee blow with Judgement ready: its bonus goes in with the blow. Returns whether it did (_judged does the rest, after it).
func _judge_blow(m: Member, target: Node, result: Dictionary) -> bool:
	if m.judge == null or not result.hit:
		return false
	result.damage = maxi(1, result.damage + judgement_bonus(m, m.judge, target))
	return true


## The holy flash: it burns every minion in the party too, and with Dawn the undead and the cursed all round.
func _judged(m: Member, target: Node) -> void:
	var spell: Resource = m.judge
	m.judge_blows -= 1
	if m.judge_blows <= 0:
		m.judge = null
	_cue("judgement_hit")
	get_tree().call_group("spell_effects", "judgement", target.cell)
	if perk_value(m, "judgement_burst") > 0.0:
		_dawn(m, spell, target)
	for minion in minions.duplicate():
		if hurt(minion, JUDGEMENT_BURNS_MINION, "light") > 0:
			_say("The flash burns %s for %d." % [minion.name(), JUDGEMENT_BURNS_MINION])
			_banter("minion_smitten", m, null, {"minion": minion.name()})


## Dawn (a perk): every other undead or cursed monster the party can see within DAWN_REACH takes the bonus alone.
func _dawn(m: Member, spell: Resource, target: Node) -> void:
	var seen := {}  # (A monster stepping between tiles holds both.)
	for monster in DungeonMap.occupied.values():
		if not is_instance_valid(monster) or monster == target or monster.dying or seen.has(monster) or not (monster.def.undead or monster.def.cursed):
			continue
		var d: Vector2i = (monster.cell - player.cell).abs()
		if maxi(d.x, d.y) <= DAWN_REACH and DungeonMap.has_line_of_sight(player.cell, monster.cell):
			seen[monster] = true
	for monster in seen:
		get_tree().call_group("spell_effects", "judgement", monster.cell)
		monster.take_hit({"hit": true, "damage": judgement_bonus(m, spell, monster), "chance": 100, "crit": false, "by": m.hero_index})
	if not seen.is_empty():
		_say("The light burns %d more." % seen.size())


## Stand between (a perk): who takes half of a blow meant for this hero, when they are under a quarter of their HP. Null: nobody.
func _guard_for(m: Member) -> Member:
	if m.is_minion() or m.hp * 4 >= stats(m).max_hp:
		return null
	for other in members:
		if other != m and other.is_alive() and perk_value(other, "guard_weak") > 0.0:
			return other
	return null


## In your place (a perk): once between camps, a blow that would kill another hero lands on him instead, all of it.
func _dies_for(m: Member, amount: int, source: String) -> bool:
	for other in members:
		var used := "perk.in_your_place.%d" % other.hero_index
		if other != m and other.is_alive() and perk_value(other, "take_death") > 0.0 and not DungeonMap.flag(used, false):
			DungeonMap.set_flag(used, true)
			_say.call_deferred("%s takes the blow meant for %s." % [other.name(), m.name()])
			hurt(other, amount, source)
			return true
	return false


## The melee weapon in this hero's hands (what an enchantment goes on), or null: no fists, no torch, no bow.
func blade_of(m: Member) -> Resource:
	for hand in HAND_SLOTS:
		if _is_blade(_melee_weapon_in(m, hand)):
			return _melee_weapon_in(m, hand)
	return null


func _is_blade(weapon: Resource) -> bool:
	return weapon != null and weapon.type == ItemDef.Type.WEAPON and weapon.melee


func has_enchant(m: Member, kind: String) -> bool:
	return m.enchants.any(func(e): return e.spell.enchantment == kind)


## Is this hero's blade burning just now (so it counts as a flame and gives light)?
func _blade_burns(m: Member) -> bool:
	return m.is_alive() and has_enchant(m, "fire") and blade_of(m) != null


func _fire_smothered() -> bool:
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	return player != null and dungeon != null and dungeon.flame_blocked(player.cell)


## Put an enchantment on the weapon in hand. The same one again starts afresh; another takes the oldest one's place, unless there is
## room for both (Twin edge). Nothing is spent when it can't be done.
func _enchant(m: Member, spell: Resource) -> bool:
	var blade := blade_of(m)
	if blade == null:
		_say("%s has no weapon in hand to enchant." % m.name())
		return false
	if camping:
		_say("Not while the party rests.")
		return false
	if spell.enchantment == "fire" and _fire_smothered():
		_say("The air here hates fire.")
		return false
	if not can_afford(m.slot, spell):
		_say("Not enough mana.")
		Events.send(get_tree(), "mana_low", [m.hero_index])
		return false
	var longer := 1.0 + perk_value(m, "enchant_longer")  # Long edge.
	m.enchants = m.enchants.filter(func(e): return e.spell != spell)
	while m.enchants.size() >= 1 + int(perk_value(m, "enchants")):  # Twin edge: two at once.
		m.enchants.pop_front()
	m.enchants.append({"spell": spell, "hits": roundi(ENCHANT_HITS * longer), "left": ENCHANT_SECONDS * longer})
	_spend_mana(m, spell)
	if perk_value(m, "free_enchant") <= 0.0:  # Crib notes: no wait at all.
		_start_cooldown(m, 1.0 - perk_value(m, "cast_faster"))
	_cue(spell.sound)
	_say(_enchant_words(m, spell.enchantment, 0, blade))
	_banter("enchant", m, blade, {"kind": spell.enchantment})
	return true


func _enchant_words(m: Member, kind: String, which: int, blade: Resource) -> String:
	return ENCHANT_WORDS[kind][which].format({"who": m.name(), "blade": blade.display_name.to_lower() if blade != null else "blade"})


## Their time runs. Fire goes out at once where a curse zone lets no flame live.
func _tick_enchants(delta: float) -> void:
	for m in members:
		for e in m.enchants.duplicate():
			e.left -= delta
			if e.spell.enchantment == "fire" and _fire_smothered():
				m.enchants.erase(e)
				_say("The dark smothers the fire on %s's blade." % m.name())
			elif e.left <= 0.0:
				_enchant_ends(m, e)


func _enchant_ends(m: Member, e: Dictionary) -> void:
	m.enchants.erase(e)
	_say(_enchant_words(m, e.spell.enchantment, 1, blade_of(m)))


## A landed blow with an enchanted weapon: his Intelligence once, and the fire. Returns the kinds on the blade ([]: none), for _enchant_bites.
func _enchant_blow(m: Member, weapon: Resource, result: Dictionary) -> Array:
	if not result.hit or m.enchants.is_empty() or not _is_blade(weapon):
		return []
	var kinds: Array = m.enchants.map(func(e): return e.spell.enchantment)
	var more: int = stats(m).spell_damage_bonus
	if "fire" in kinds:
		more += CombatRules.rng().randi_range(ENCHANT_FIRE.x, ENCHANT_FIRE.y)
	result.damage = maxi(1, result.damage + more)
	return kinds


## What the enchantments do once the blow has landed, and one blow fewer on each.
func _enchant_bites(m: Member, kinds: Array, target: Node, result: Dictionary) -> void:
	if kinds.is_empty():
		return
	for kind in kinds:
		get_tree().call_group("spell_effects", "enchant_hit", kind, target.cell)
	var foe: String = target.def.display_name.to_lower()
	if target.hp > 0:
		if "frost" in kinds:
			var fresh: bool = not target.has_status("slowed")
			if target.try_status(SLOWED, ENCHANT_SLOW, m.hero_index).outcome == "landed" and fresh:
				_say("The %s slows." % foe)
		if "shock" in kinds and CombatRules.rng().randf() < (ENCHANT_JOLT if target.def.tier < 3 else ENCHANT_JOLT_TOUGH) and target.lose_blow():
			_say("The %s jerks and loses its blow." % foe)
		var burns := perk_value(m, "fire_burns")  # Wildfire.
		if "fire" in kinds and burns > 0.0:
			target.try_status(load(BURNING), burns, m.hero_index)
	if "shock" in kinds and perk_value(m, "shock_jump") > 0.0:
		_shock_jumps.call_deferred(m, target, ceili(int(result.damage) * perk_value(m, "shock_jump") - 0.001))
	m.mana = minf(stats(m).max_mana, m.mana + perk_value(m, "mana_on_hit"))  # Full marks.
	for e in m.enchants.duplicate():
		e.hits -= 1
		if e.hits <= 0:
			_enchant_ends.call_deferred(m, e)  # (Once the blow has been told.)


## Live wire (a perk): the shock also strikes one monster beside the target.
func _shock_jumps(m: Member, struck, damage: int) -> void:
	if not is_instance_valid(struck):
		return
	var other := _monster_beside(struck)
	if other == null:
		return
	var blow := {"hit": true, "damage": damage, "chance": 100, "crit": false, "by": m.hero_index}
	get_tree().call_group("spell_effects", "enchant_hit", "shock", other.cell)
	other.take_hit(blow)
	_say("The shock jumps to the %s for %d." % [other.def.display_name.to_lower(), int(blow.damage)])


## Quiet breath (a perk): out of a fight the hero mends by themselves, a share of full HP every CALM_SECONDS.
func _tick_calm(delta: float) -> void:
	for m in members:
		var share := perk_value(m, "calm_heal")
		if share <= 0.0 or fight.in_fight or not m.is_alive() or m.hp >= stats(m).max_hp:
			m.calm_heal = 0.0
			continue
		m.calm_heal += stats(m).max_hp * share * delta / CALM_SECONDS
		var whole := int(m.calm_heal)
		m.calm_heal -= whole
		if whole > 0 and heal(m, whole, "calm") > 0:
			food_tick.emit(m.slot, whole)


func _on_camp_perks() -> void:  # The once-between-camps perks come back.
	for m in members:
		stop_songs(m)
		m.rage = 0.0  # A rest empties the rage bar.
		m.raging_left = 0.0
		m.enchants.clear()  # Nor does an enchantment last the night.
		m.judge = null  # (A rest does not mend a broken Vow.)
		_own_shape(m)  # A rest gives her back her own shape.
		DungeonMap.flags.erase("perk.in_your_place.%d" % m.hero_index)
		DungeonMap.flags.erase("perk.unbroken.%d" % m.hero_index)
		DungeonMap.flags.erase("perk.miracle.%d" % m.hero_index)
		for spell in m.def.abilities:
			DungeonMap.flags.erase(_uses_flag(m, spell))


## Give a living hero up to `amount` HP, never above their maximum. `source` says what did it ("food", "potion",
## "spell", "revive"). The dead are not healed unless raise_dead is true (a resurrection: revive() does the rest).
## Returns the HP actually gained.
func heal(m: Member, amount: int, source := "", raise_dead := false) -> int:
	if m == null or amount <= 0 or (not m.is_alive() and not raise_dead):
		return 0
	if not source in ["rest", "revive"] and holds_curse(m, "stifling"):  # A quarter less. What is lost adds up, so healing a point at a time loses it too.
		m.stifled += amount * Quality.STIFLE_SHARE
		amount -= int(m.stifled)
		m.stifled -= int(m.stifled)
	var gained := mini(amount, stats(m).max_hp - m.hp)
	if gained <= 0:
		return 0
	m.hp += gained
	_wipe_shown = false
	hp_changed.emit(m.slot)
	return gained


## Everyone is dead: say so once (the `wiped` signal and the Game over screen).
func _check_wiped() -> void:
	if _wipe_shown or not is_wiped():
		return
	_wipe_shown = true
	wiped.emit()
	get_tree().call_group("game_over", "show_screen")


## Food heals and sickness hurts a little at a time: the rate is HP a second, the whole points are applied as they
## add up (so a 10 HP heal over 10 s is about 1 HP a second). Sickness never takes the last HP. Dying ends both.
func _tick_food(m: Member, delta: float) -> void:
	if not m.is_alive():
		m.food_left = 0.0
		m.sick_left = 0.0
		return
	if m.food_left > 0.0:
		var eaten := delta * (1.0 + song_effect("supper", m))  # The supper song: the same healing, sooner.
		m.food_acc += m.food_rate * minf(eaten, m.food_left)
		m.food_left = maxf(0.0, m.food_left - eaten)
		var whole := int(m.food_acc)
		if whole > 0:
			m.food_acc -= whole
			var healed := heal(m, whole, "food")
			if healed > 0:
				food_tick.emit(m.slot, healed)
		if m.food_left <= 0.0:
			m.food_acc = 0.0
	if m.sick_left > 0.0:
		m.sick_acc += m.sick_rate * minf(delta, m.sick_left)
		m.sick_left = maxf(0.0, m.sick_left - delta)
		var due := int(m.sick_acc)
		if due > 0:
			m.sick_acc -= due
		var lost := hurt(m, due, "sickness", false)  # Never the last HP.
		if lost > 0:
			sick_tick.emit(m.slot, lost)
		if m.sick_left <= 0.0:
			m.sick_acc = 0.0
			_say("%s feels better." % m.name())


## Eat a food (ItemDef.is_food): it heals over time, replacing any food heal already running. Refused for the dead
## and at full health ("is not hungry"). Bad food may make the eater sick. Returns {used, message, close}; the caller
## spends one from the stack when `used`.
func eat(slot: int, def: Resource) -> Dictionary:
	var m := member(slot)
	if m == null or def == null or not def.is_food():
		return {"used": false, "message": "", "close": false}
	if not m.is_alive():
		return {"used": false, "message": "%s is dead." % m.name(), "close": false}
	if is_pinned(m):
		return {"used": false, "message": seized_text(m), "close": false}
	if m.shape != null:
		return {"used": false, "message": paws_text(m), "close": false}
	if m.hp >= stats(m).max_hp:
		return {"used": false, "message": "%s is not hungry." % m.name(), "close": false}
	var faster := 1.0 + perk_value(m, "food_faster")  # Iron gut: the same healing in half the time.
	m.food_left = def.food_seconds / faster
	m.food_rate = float(def.food_heal) * (1.0 + party_perk_value("food_more")) / m.food_left  # Camp cook, whoever eats.
	m.food_acc = 0.0
	var text := "%s eats the %s." % [m.name(), def.display_name.to_lower()]
	if not m.def.iron_stomach and def.food_sick_chance > 0.0 and def.food_sick_seconds > 0.0 and perk_value(m, "no_sickness") <= 0.0 and m.cure_left <= 0.0 and CombatRules.rng().randf() < def.food_sick_chance:
		m.sick_left = def.food_sick_seconds
		m.sick_rate = float(def.food_sick_damage) / def.food_sick_seconds
		m.sick_acc = 0.0
		text += " It tastes foul: %s feels sick." % m.name()
	_cue("potion")
	_banter.call_deferred("eat", m, null, {"item": def.display_name})  # After the "eats" line the caller shows.
	return {"used": true, "message": text, "close": false}


## Swap two positions (e.g. drag one portrait onto another). Whole characters move:
## their stats, hands, backpack, quick slots, mana and buffs are on the Member and go
## with them. Dead characters can be swapped too. Returns false for a bad position.
func swap_positions(a: int, b: int) -> bool:
	if a == b or member(a) == null or member(b) == null:
		return false
	for pos in [a, b]:
		if is_pinned(member(pos)):
			_say(seized_text(member(pos)))
			return false
	var one := member(a)
	var other := member(b)
	one.slot = b
	other.slot = a
	_arrange()
	var names := "%s and %s" % [one.name(), other.name()]
	_cue("ui_swap")
	_say("%s swap places." % names)
	return true


## Apply a formation: the hero_index for each position. It must be a permutation of
## every hero (otherwise nothing changes and false is returned). Used by swap_positions
## and, later, by loading a save.
func set_formation(order: Array) -> bool:
	if order.size() != members.size():
		return false
	var by_hero := {}
	for m in members:
		by_hero[m.hero_index] = m
	var seen := {}
	for h in order:
		if not by_hero.has(h) or seen.has(h):
			return false
		seen[h] = true
	var taken := minions.map(func(m): return m.slot)  # The heroes stand in the places no minion holds, in order.
	var pos := 0
	for h in order:
		while pos in taken:
			pos += 1
		by_hero[h].slot = pos
		pos += 1
	_arrange()
	return true


## Everyone's slot is set: put the heroes in order and tell the HUD.
func _arrange() -> void:
	members.sort_custom(func(a, b): return a.slot < b.slot)
	formation.assign(members.map(func(m): return m.hero_index))
	for m in bodies():
		quick_changed.emit(m.slot)  # Quick-slot widgets are keyed by position: redraw them.
	formation_changed.emit()


# --------------------------------------------------------------------------
# Minions (minion.gd; docs/combat_design.md "Minions and the third row")
# --------------------------------------------------------------------------

## Everybody standing in the party: the heroes, then the minions. For whatever strikes the whole party.
func bodies() -> Array:
	return members + minions


## A corpse of this kind gets up and joins the party, in the first spare position. `share` is how much of its HP it has. Returns it, or null
## if there is no room.
func raise_minion(was: Resource, share := Minion.HP_SHARE, seconds := Minion.SECONDS) -> Member:
	if minions.size() >= Minion.MOST or was == null:
		return null
	var hp := Minion.hp_for(was, share)
	var m := _make_minion(was, Minion.pick_name(bodies().map(func(b): return b.name())), hp, hp, seconds)
	m.slot = members.size() + minions.size()
	minions.append(m)
	_arrange()
	_say("The %s gets up. It answers to %s." % [was.display_name.to_lower(), m.name()])
	Events.send(get_tree(), "minion_raised", [m.name(), was])
	return m


func _make_minion(was: Resource, its_name: String, hp: int, max_hp: int, seconds: float) -> Member:
	var m := Member.new()
	m.was = was
	m.def = Minion.make_class(was, max_hp)
	m.base = HeroStats.new()
	m.base.take(m.def)
	m.own_name = its_name
	m.hero_index = -1  # Nobody, wherever a hero is named by number.
	m.hp = hp
	m.minion_left = seconds
	m.cooldown_left = was.attack_interval * was.wind_up
	return m


## Each minion's time runs (not at a camp), and one in the front row strikes whatever stands in front, at the pace it kept in life. With
## nothing there it draws breath: its first blow at a newcomer waits out its wind-up, as a monster's does.
func _tick_minions(delta: float) -> void:
	if camping or is_wiped():
		return
	for m in minions.duplicate():
		if not m.is_alive():
			continue
		m.minion_left -= delta
		if m.minion_left <= 0.0:
			_minion_falls(m)
			continue
		m.cooldown_left = maxf(0.0, m.cooldown_left - delta)
		var target = DungeonMap.occupied.get(player.cell + player.DIRS[player.facing])
		if m.slot >= 2 or target == null or not is_instance_valid(target) or target.dying:
			m.cooldown_left = maxf(m.cooldown_left, m.was.attack_interval * m.was.wind_up)
		elif m.cooldown_left <= 0.0:
			m.cooldown_left = m.was.attack_interval
			_minion_strikes(m, target)


## Its own attack, damage and crit, with a monster's crit multiplier. The dark is nothing to it.
func _minion_strikes(m: Member, target: Node) -> void:
	_cue("swing")
	var crit: int = m.was.crit_chance
	var charm := _raisers_charm()
	if charm != null and charm.effect == "keen":
		crit += Quality.KEEN_CRIT
	var result := CombatRules.resolve_attack(stats(m), target.scaled(), crit, CombatRules.MONSTER_CRIT_MULT)
	if result.hit:
		result.damage = ceili(result.damage * (1.0 + party_perk_value("minion_damage")) - 0.001)  # Good posture.
	result.by = m.hero_index
	target.take_hit(result)
	var foe: String = target.def.display_name
	if not result.hit:
		_say("%s swings at the %s and misses." % [m.name(), foe], "miss")
		return
	_cue("hit")
	var text := "%s kills the %s!" % [m.name(), foe] if target.hp <= 0 else "%s hits the %s for %d." % [m.name(), foe, result.damage]
	_say("CRITICAL! " + text if result.crit else text, "crit" if result.crit else "")


## It falls apart: out of HP, out of time, or let go. Whoever stands in a spare position steps up into its place.
func _minion_falls(m: Member, quiet := false) -> void:
	if not m in minions:
		return
	var again := party_perk_value("minion_again")
	if m.hp <= 0 and again > 0.0 and not m.risen_again and not quiet:  # One of the family: struck down, it gets up once.
		m.risen_again = true
		m.hp = maxi(1, ceili(stats(m).max_hp * again - 0.001))
		hp_changed.emit(m.slot)
		_cue("raise_dead")
		_say("%s gets up again." % m.name())
		return
	minions.erase(m)
	_close_ranks()
	if quiet:
		return
	_cue("monster_die")
	_say("%s falls apart." % m.name())
	_burst_minion(m)
	Events.send(get_tree(), "minion_fell", [m.name(), m.was])


## Parting gift (a perk): the falling minion's bones hurt every monster beside the party.
func _burst_minion(fallen: Member) -> void:
	var owner: Member = null
	for m in members:
		if m.is_alive() and perk_value(m, "minion_burst") > 0.0:
			owner = m
	if owner == null or player == null:
		return
	var damage := int(perk_value(owner, "minion_burst")) + maxi(0, owner.level - BURST_FROM_LEVEL)
	var struck := 0
	for dir in player.DIRS:
		var monster = DungeonMap.occupied.get(player.cell + dir)
		if monster == null or not is_instance_valid(monster) or monster.dying or not _clear_between(player.cell, monster.cell):
			continue
		get_tree().call_group("spell_effects", "bone_shards", monster.cell)
		monster.take_hit({"hit": true, "damage": damage, "chance": 100, "by": owner.hero_index})
		struck += 1
	if struck > 0:
		_cue("bone_armour")
		_say("%s's bones fly. %d %s hurt." % [fallen.name(), struck, "monster is" if struck == 1 else "monsters are"])


# --------------------------------------------------------------------------
# The dead (the Necromancer, SpellDef.uses_corpse / raises_dead / drain_share; docs/combat_design.md "The Necromancer")
# --------------------------------------------------------------------------

const BURST_FROM_LEVEL := 13  # Parting gift does 1 more for every level of his above this.


func _corpses() -> Node:
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	return dungeon.corpses if dungeon != null else null


## Why this can't be cast at all just now, whoever it is for, or "". The party HUD asks before it asks "whom?".
func cast_blocked(spell: Resource) -> String:
	if not spell.uses_corpse:
		return ""
	var corpses := _corpses()
	if corpses == null or corpses.corpse_at(player.cell + player.DIRS[player.facing]) == null:
		return "There is no corpse in front."
	if spell.raises_dead and minions.size() >= Minion.MOST:
		return "There is no room for another."
	return ""


## Raise Dead: the corpse in front gets up. (cast has made sure there is one, and room.)
func _raise_dead(m: Member, spell: Resource) -> void:
	var cell: Vector2i = player.cell + player.DIRS[player.facing]
	_spend_mana(m, spell)
	_start_cooldown(m, 1.0 - perk_value(m, "cast_faster"))
	_start_recast(m, spell)
	_cue(spell.sound)
	get_tree().call_group("spell_effects", "raise_dead", cell)
	raise_minion(_corpses().take(cell), Minion.HP_SHARE + perk_value(m, "minion_hp"), Minion.SECONDS * (1.0 + perk_value(m, "minion_longer")))


## Life Drain: what he gets back for what it did to each of these ([{"undead", "damage"}]). Returns the end of the log line.
func _drain_back(m: Member, spell: Resource, struck: Array) -> String:
	var share: float = spell.drain_share + perk_value(m, "drain_more")  # Second helping.
	var living := struck.filter(func(s): return not s.undead)
	if living.is_empty():
		return " Nothing in it."
	var gained := 0
	for s in living:
		gained += heal(m, ceili(s.damage * share - 0.001), "spell")
	return " %s gains %d HP." % [m.name(), gained] if gained > 0 else ""


## Every minion falls apart (the party wakes from a rest, or leaves the level).
func dismiss_minions(quiet := false) -> void:
	for m in minions.duplicate():
		_minion_falls(m, quiet)


## No gaps: an empty position is filled from the spare row, a hero before a minion.
func _close_ranks() -> void:
	for slot in bodies().size():
		if member(slot) != null:
			continue
		var spare := bodies().filter(func(m): return m.slot > slot and m.slot >= MINION_ROW)
		spare.sort_custom(func(a, b): return a.slot < b.slot if a.is_minion() == b.is_minion() else not a.is_minion())
		if not spare.is_empty():
			spare[0].slot = slot
	_arrange()


# --------------------------------------------------------------------------
# Saving (docs/code_review.md S1; save_game.gd gathers this with the other systems' states)
# --------------------------------------------------------------------------

## The party as plain data: the formation and every hero (hp, mana, hands, armour, backpack, quick slots, buffs, food and
## sickness, shaken). Cooldowns restart ready. Heroes are keyed by hero_index, whatever position they stand in.
func save_state() -> Dictionary:
	var heroes := []
	for m in members:
		var buffs := []
		for b in m.buffs:
			buffs.append({"spell": b.spell.resource_path, "left": b.left})
		heroes.append({
			"hero": m.hero_index, "class": m.class_id(), "hp": m.hp, "mana": m.mana, "shaken": m.shaken_left, "oiled": m.oiled_hits, "rage": m.rage, "raging": m.raging_left,
			"food": {"left": m.food_left, "rate": m.food_rate, "sick_left": m.sick_left, "sick_rate": m.sick_rate},
			"hands": m.hands.map(SaveData.stack_to_data), "armour": SaveData.stack_to_data(m.armour), "head": SaveData.stack_to_data(m.head),
			"worn": m.worn.keys().reduce(func(d, k): d[k] = SaveData.stack_to_data(m.worn[k]); return d, {}),
			"backpack": m.backpack.map(SaveData.stack_to_data), "quick": m.quick.map(SaveData.stack_to_data),
			"enchants": m.enchants.map(func(e): return {"spell": e.spell.resource_path, "hits": e.hits, "left": e.left}), "shape": m.shape.resource_path if m.shape != null else "", "shape_left": m.shape_left,
			"vow": {"broken": int(m.vow_broken), "mends": m.vow_mends_in}, "judgement": {"spell": m.judge.resource_path, "blows": m.judge_blows, "left": m.judge_left} if m.judge != null else {}, "poultice": {"left": m.poultice_left, "rate": m.poultice_rate, "thorns": m.poultice_thorns, "by": m.poultice_by, "cure": m.cure_left}, "songs": m.songs.map(func(s): return {"spell": s.spell.resource_path, "played": s.played}), "buffs": buffs, "base": m.base.to_data(), "start": m.start.duplicate(), "name": m.own_name, "look": m.look, "level": m.level, "points": m.points, "scores": Levelling.SCORES_VERSION, "perk_choices": _choices_data(m),
		})
	var raised := minions.filter(func(m): return m.is_alive()).map(func(m): return {"kind": m.was.resource_path, "name": m.name(), "hp": m.hp,
			"max_hp": m.base.max_hp, "left": m.minion_left, "slot": m.slot, "again": m.risen_again})
	return {"formation": formation.duplicate(), "heroes": heroes, "xp": xp, "holy_light": holy_light_left, "minions": raised}


## Is this saved party usable? "" if so, else why not. Static and node-free, so a whole file can be checked before the
## game is touched. `count` is how many heroes this game has (-1: don't compare).
static func validate_state(d, count := -1) -> String:
	if not d is Dictionary:
		return "The save has no party."
	var problem: String = SaveData.need(d, "formation", "array", "saved party")
	if problem == "":
		problem = SaveData.need(d, "heroes", "array", "saved party")
	if problem != "":
		return problem
	problem = SaveData.maybe(d, "xp", "number", "saved party")  # (An older save has none.)
	if problem == "":
		problem = SaveData.maybe(d, "curve", "string", "saved party")
	if problem == "":
		problem = SaveData.maybe(d, "minions", "array", "saved party")  # (An older save has none.)
	if problem == "":
		problem = SaveData.each(d.get("minions", []), func(e): return "" if e is Dictionary and e.get("kind") is String and e.get("name") is String \
				and ["hp", "max_hp", "left", "slot"].all(func(key): return SaveData.is_number(e.get(key))) else "The saved minions are damaged.")
	if problem != "":
		return problem
	var n: int = d.heroes.size()
	if n == 0 or (count >= 0 and n != count):
		return "The saved party doesn't match this game."
	var seen := {}
	for h in d.heroes:
		if not h is Dictionary:
			return "The saved party is damaged."
		for key in ["hero", "hp", "mana"]:
			problem = SaveData.need(h, key, "number", "saved hero")
			if problem != "":
				return problem
		for key in ["hands", "backpack", "quick", "buffs"]:
			problem = SaveData.need(h, key, "array", "saved hero")
			if problem != "":
				return problem
		problem = SaveData.need(h, "armour", "stack", "saved hero")
		if problem == "":
			problem = SaveData.maybe(h, "head", "stack", "saved hero")  # (An older save has none.)
		if problem == "":
			problem = SaveData.maybe(h, "worn", "dict", "saved hero")
		if problem == "":
			problem = SaveData.each(h.get("worn", {}).values(), func(e): return SaveData.kind_error(e, "stack", "saved gear"))
		if problem == "":
			for key in ["hands", "backpack", "quick"]:
				problem = SaveData.each(h[key], func(e): return SaveData.kind_error(e, "stack", "saved " + key))
				if problem != "":
					break
		if problem == "":
			problem = SaveData.each(h.buffs, func(b): return "" if b is Dictionary and b.get("spell") is String and SaveData.is_number(b.get("left")) else "The saved buffs are damaged.")
		if problem == "":
			problem = SaveData.maybe(h, "songs", "array", "saved hero")  # (An older save has none.)
		if problem == "":
			problem = SaveData.each(h.get("songs", []), func(s): return "" if s is Dictionary and s.get("spell") is String and SaveData.is_number(s.get("played")) else "The saved songs are damaged.")
		if problem == "":
			problem = SaveData.maybe(h, "enchants", "array", "saved hero")  # (An older save has none.)
		if problem == "":
			problem = SaveData.each(h.get("enchants", []), func(e): return "" if e is Dictionary and e.get("spell") is String \
					and SaveData.is_number(e.get("hits")) and SaveData.is_number(e.get("left")) else "The saved enchantments are damaged.")
		if problem == "":
			problem = SaveData.maybe(h, "shape", "string", "saved hero")  # (An older save has none of these.)
		if problem == "":
			problem = SaveData.maybe(h, "shape_left", "number", "saved hero")
		if problem == "":
			problem = SaveData.maybe(h, "poultice", "dict", "saved hero")
		if problem == "":
			problem = SaveData.maybe(h, "vow", "dict", "saved hero")
		if problem == "" and h.has("vow"):
			problem = SaveData.each(h.vow.values(), func(v): return "" if SaveData.is_number(v) else "The saved Vow is damaged.")
		if problem == "":
			problem = SaveData.maybe(h, "judgement", "dict", "saved hero")
		if problem == "" and not h.get("judgement", {}).is_empty() and not (h.judgement.get("spell") is String \
				and SaveData.is_number(h.judgement.get("blows")) and SaveData.is_number(h.judgement.get("left"))):
			problem = "The saved Judgement is damaged."
		if problem == "" and h.has("poultice"):
			problem = SaveData.each(h.poultice.values(), func(v): return "" if SaveData.is_number(v) else "The saved poultice is damaged.")
		if problem == "" and h.has("food"):
			problem = SaveData.kind_error(h.food, "dict", "saved food")
		if problem == "" and h.has("base"):  # (An older save has none: the class's numbers, plus its levels.)
			problem = HeroStats.data_error(h.base)
		if problem == "":
			problem = SaveData.maybe(h, "start", "dict", "saved hero")  # (An older save has none: the class's scores.)
		if problem == "" and h.has("start"):
			problem = SaveData.each(h.start.values(), func(v): return "" if SaveData.is_number(v) else "The saved scores are damaged.")
		if problem == "":
			problem = SaveData.maybe(h, "class", "string", "saved hero")  # (An older save has none: the ready-made four.)
		if problem == "" and h.has("class") and ClassList.find(h["class"]) == null:
			problem = "The save has a class this game doesn't."
		if problem == "":
			problem = SaveData.maybe(h, "name", "string", "saved hero")
		if problem == "":
			problem = SaveData.maybe(h, "look", "number", "saved hero")
		if problem == "":
			problem = SaveData.maybe(h, "level", "number", "saved hero")
		if problem == "":
			problem = SaveData.maybe(h, "points", "number", "saved hero")
		if problem == "":
			problem = SaveData.maybe(h, "scores", "number", "saved hero")
		for key in ["rage", "raging"]:  # (An older save has neither.)
			if problem == "":
				problem = SaveData.maybe(h, key, "number", "saved hero")
		if problem == "":
			problem = SaveData.maybe(h, "perk_choices", "dict", "saved hero")
		if problem != "":
			return problem
		var index := int(h.hero)
		if index < 0 or index >= n or seen.has(index):
			return "The saved party doesn't match this game."
		seen[index] = true
	var order := {}
	for h in d.formation:
		if not SaveData.is_number(h) or int(h) < 0 or int(h) >= n:
			return "The saved formation is invalid."
		order[int(h)] = true
	if d.formation.size() != n or order.size() != n:
		return "The saved formation is invalid."
	return ""


## Put a saved party (already checked with validate_state) onto this one.
## A hero saved under the old score rules (a bonus every 5 points, cap 100) gets every spent point back: the scores return to
## the starting values and the points wait to be spent again at a camp. Returns how many came back.
func _refund_scores(m: Member) -> int:
	var back := 0
	for key in Levelling.SCORES:
		back += maxi(0, int(m.base.get(key)) - int(m.start[key]))
		m.base.set(key, int(m.start[key]))
	m.points += back
	return back


func load_state(d: Dictionary) -> void:
	xp = maxi(0, int(d.get("xp", 0)))
	if float(d.get("holy_light", 0.0)) > 0.0:  # (An older save has none.)
		start_holy_light(load(HOLY_LIGHT_GLOW), float(d.holy_light), true)
	else:
		end_holy_light(true)
	var by_hero := {}
	for m in members:
		by_hero[m.hero_index] = m
	var refunded := false
	for h in d.heroes:
		var m = by_hero[int(h.hero)]
		var saved_class := str(h.get("class", READY_MADE[m.hero_index] if m.hero_index < READY_MADE.size() else m.class_id()))
		if saved_class != m.class_id():
			m.def = ClassList.find(saved_class)
			hero_defs[m.hero_index] = m.def
		# Their levels and numbers first: HP and mana are held to these maximums. (A v0.16 save has XP but no level: it applied
		# levels at once. One without saved numbers is the class's, raised by its levels.)
		m.own_name = PartySetup.clean_name(str(h.get("name", "")))  # (An older save: their own name and portrait.)
		m.look = maxi(0, int(h.get("look", 0)))
		m.start = Levelling.class_scores(m.def)
		for key in h.get("start", {}):
			if key in Levelling.SCORES:
				m.start[key] = clampi(int(h.start[key]), Levelling.SCORE_MIN, Levelling.SCORE_MAX)
		_set_level(m, int(h.get("level", earned_level())))
		m.base.from_data(h.get("base", {}))
		m.points = maxi(0, int(h.get("points", m.points)))  # (An older save: the points its levels earned, unspent.)
		if int(h.get("scores", 1)) < Levelling.SCORES_VERSION and _refund_scores(m) > 0:
			refunded = true
		m.perk_choices.clear()  # (An older save has none.)
		for key in h.get("perk_choices", {}):
			if str(key).is_valid_int():
				m.perk_choices[int(key)] = str(h.perk_choices[key])
		m.hp = clampi(int(h.hp), 0, stats(m).max_hp)
		m.mana = clampf(float(h.mana), 0.0, float(stats(m).max_mana))
		var alive: bool = m.hp > 0
		m.shaken_left = maxf(0.0, float(h.get("shaken", 0.0))) if alive else 0.0  # (An older save has none.)
		m.oiled_hits = maxi(0, int(h.get("oiled", 0))) if alive else 0
		m.rage = clampf(float(h.get("rage", 0.0)), 0.0, RAGE_FULL) if alive and m.def.rages else 0.0
		m.raging_left = clampf(float(h.get("raging", 0.0)), 0.0, rage_seconds(m)) if alive and m.def.rages else 0.0
		var food: Dictionary = h.get("food", {})  # (So does an older save: no food or sickness running.)
		m.food_left = maxf(0.0, float(food.get("left", 0.0))) if alive else 0.0
		m.food_rate = maxf(0.0, float(food.get("rate", 0.0)))
		m.sick_left = maxf(0.0, float(food.get("sick_left", 0.0))) if alive else 0.0
		m.sick_rate = maxf(0.0, float(food.get("sick_rate", 0.0)))
		m.food_acc = 0.0
		m.sick_acc = 0.0
		m.vow_broken = m.def.keeps_vow and int(h.get("vow", {}).get("broken", 0)) != 0
		m.vow_mends_in = maxf(0.0, float(h.get("vow", {}).get("mends", 0.0))) if m.vow_broken else 0.0
		m.judge = null
		var judged: Dictionary = h.get("judgement", {}) if alive else {}
		for spell in m.def.abilities:
			if spell.judgement != Vector2i.ZERO and spell.resource_path == str(judged.get("spell", "")) and float(judged.left) > 0.0 and int(judged.blows) > 0:
				m.judge = spell
				m.judge_blows = int(judged.blows)
				m.judge_left = float(judged.left)
		var poultice: Dictionary = h.get("poultice", {}) if alive else {}
		m.poultice_left = maxf(0.0, float(poultice.get("left", 0.0)))
		m.poultice_rate = maxf(0.0, float(poultice.get("rate", 0.0)))
		m.poultice_thorns = maxi(0, int(poultice.get("thorns", 0)))
		m.poultice_by = int(poultice.get("by", -1))
		m.poultice_acc = 0.0
		m.cure_left = maxf(0.0, float(poultice.get("cure", 0.0)))
		m.shape = null
		m.shape_left = maxf(0.0, float(h.get("shape_left", 0.0)))
		for spell in m.def.abilities:
			if alive and spell.shape != "" and m.shape_left > 0.0 and spell.resource_path == str(h.get("shape", "")):
				m.shape = spell
		m.cooldown_left = 0.0
		m.spell_wait.clear()
		for i in m.hands.size():
			m.hands[i] = SaveData.data_to_stack(h.hands[i]) if i < h.hands.size() else null
		m.armour = SaveData.data_to_stack(h.armour)
		m.head = SaveData.data_to_stack(h.get("head"))
		for place in m.worn:
			m.worn[place] = SaveData.data_to_stack(h.get("worn", {}).get(place))
		m.backpack.resize(BACKPACK_SIZE)  # (Cut down to the class's own below, once every hero has theirs.)
		for i in m.backpack.size():
			m.backpack[i] = SaveData.data_to_stack(h.backpack[i]) if i < h.backpack.size() else null
		for i in m.quick.size():
			m.quick[i] = SaveData.data_to_stack(h.quick[i]) if i < h.quick.size() else null
			m.quick_cooldown[i] = 0.0
		m.buffs.clear()
		for b in h.buffs:
			if ResourceLoader.exists(str(b.spell)):
				m.buffs.append({"spell": load(b.spell), "left": float(b.left)})
		m.songs.clear()
		m.song_heal = 0.0
		for s in h.get("songs", []) if alive else []:
			if ResourceLoader.exists(str(s.spell)) and load(s.spell) in m.def.abilities:
				m.songs.append({"spell": load(s.spell), "played": float(s.played)})
		m.enchants.clear()
		for e in h.get("enchants", []) if alive else []:
			if ResourceLoader.exists(str(e.spell)) and load(e.spell) in m.def.abilities and int(e.hits) > 0:
				m.enchants.append({"spell": load(e.spell), "hits": int(e.hits), "left": float(e.left)})
	if refunded:  # Said after the load's own messages.
		_say.call_deferred("The rules for ability points have changed. Spend them again at a camp.")
	for m in members:
		fit_pack(m)
		m.calm_heal = 0.0
	minions.clear()
	for e in d.get("minions", []):
		var slot := int(e.slot)
		if minions.size() >= Minion.MOST or slot < 0 or slot >= MINION_ROW + Minion.MOST or minions.any(func(m): return m.slot == slot) or not ResourceLoader.exists(e.kind):
			continue  # (A kind this game no longer has is left out, as a missing monster is.)
		var most := maxi(1, int(e.max_hp))
		var raised := _make_minion(load(e.kind), str(e.name), clampi(int(e.hp), 1, most), most, float(e.left))
		raised.slot = slot
		raised.risen_again = bool(e.get("again", false))
		minions.append(raised)
	var order := []
	for h in d.formation:
		order.append(int(h))
	set_formation(order)  # Also redraws the HUD.
	_close_ranks()
	for m in bodies():
		hp_changed.emit(m.slot)
	sync_light_level()  # The light held after loading is not news.


# --------------------------------------------------------------------------
# Levelling (levelling.gd has the numbers)
# --------------------------------------------------------------------------

## Did the monster dying on this tile break a rest (broken_rest.gd)? Those pay nothing, or a free campfire could be farmed.
func _was_intruder(cell: Vector2i) -> bool:
	return get_tree().get_nodes_in_group("monsters").any(func(m): return is_instance_valid(m) and m.intruder and m.dying and m.cell == cell)


func _on_kill_xp(def: Resource, _cell: Vector2i, _killer: int) -> void:
	add_xp(Levelling.KILL_XP.get(def.tier, 0), "kill")


func _on_puzzle_xp(_id: String) -> void:
	add_xp(Levelling.PUZZLE_XP, "puzzle")


## A wall broken or purified, or a secret door opened, is worth XP only if it hid a room (the level's SECRETS).
func _on_wall_opened_xp(cell: Vector2i) -> void:
	if DungeonMap.SECRETS.has(cell):
		add_xp(Levelling.SECRET_XP, "secret")


func _on_legendary_xp(_item: Resource, _hero: int) -> void:
	add_xp(Levelling.LEGENDARY_XP, "legendary")


## Who goes through a dead one's pockets: the sneak of the party if they live, else the first living hero. Null if nobody lives.
func searcher() -> Member:
	var living := members.filter(func(m): return m.is_alive())
	var sneaks := living.filter(func(m): return m.def.role == "sneak")
	return sneaks[0] if not sneaks.is_empty() else (living[0] if not living.is_empty() else null)


func _on_remains_xp(_kind: String, _hero: int) -> void:
	add_xp(Levelling.REMAINS_XP, "remains")


func _on_ambush_xp(_id: String) -> void:
	add_xp(Levelling.AMBUSH_XP, "ambush")


## Give the party XP. It is one number, shared by everyone, dead or alive. The line is the XP alone: the event has its own.
## `reason` is for listeners and tests ("kill", "puzzle", "secret"...), never shown.
func add_xp(amount: int, reason := "") -> void:
	if amount <= 0:
		return
	if DungeonMap.tuning != null:
		amount = DungeonMap.tuning.scale_xp(amount, DungeonMap.player_cell)
	var before := earned_level()
	xp += amount
	xp_awards.append([amount, reason])
	_say("+%d XP." % amount)
	if earned_level() > before:
		_say("A level waits for the camp fire.")


func curve() -> Array:
	return Levelling.CURVE


## The level the party's XP has earned, applied or not.
func earned_level() -> int:
	return Levelling.level_for(xp, curve())


## Does this hero have a level waiting?
func level_up_ready(m: Member) -> bool:
	return m.level < earned_level()


## Apply one waiting level to one hero and say so: their own numbers grow, and the living gain the new HP and mana.
## Returns what was gained ({"level", "max_hp", ...}), or nothing if no level was waiting.
func level_up(m: Member) -> Dictionary:
	if not level_up_ready(m):
		return {}
	var add := _apply_level(m)
	if m.is_alive():
		m.hp += add.get("max_hp", 0)
		m.mana += add.get("max_mana", 0)
	hp_changed.emit(m.slot)
	_sync_monster_level()
	_say("%s reaches level %d." % [m.name(), m.level])
	add["level"] = m.level
	add["perk"] = Levelling.perk_at(m.def, m.level)
	Events.send(get_tree(), "hero_levelled", [m.hero_index, m.level])
	return add


## Every waiting level at once, in party order: for tests and debug only (nothing in play levels by itself).
func apply_waiting_levels(with_sound := true) -> void:
	var any := false
	for m in members:
		while level_up_ready(m):
			level_up(m)
			any = true
	if any and with_sound:
		_cue("bless")


## Class perks (7i.4; scripts/perk_def.gd): the PerkDefs this hero's class has unlocked at the level they have taken.
func perks_of(m: Member) -> Array:
	return Levelling.perks_at(m.def, m.level, m.perk_choices) if m != null else []


## Take one of the perks offered at `level` (the level-up screen's choice). False if the class offers no such perk there.
func choose_perk(m: Member, level: int, perk_id: String) -> bool:
	if m == null or not Levelling.perk_options(m.def, level).any(func(p): return p.id == perk_id):
		return false
	m.perk_choices[level] = perk_id
	return true


## One perk effect for this hero: the sum of `key` over their unlocked perks, 0 if none has it. Every perk hook asks this,
## so no code checks a class name.
func perk_value(m: Member, key: String) -> float:
	var total := 0.0
	for perk in perks_of(m):
		total += float(perk.effects.get(key, 0.0))
	return total + gear_value(m, key)


## What the things this hero holds and wears add to a perk's effect (ItemDef.gives: the class items). Two of the same count once.
func gear_value(m: Member, key: String) -> float:
	if m == null or m.is_minion() or m.shape != null:
		return 0.0
	var total := 0.0
	var counted := []
	for stack in m.hands + body_gear(m):
		if stack == null or not stack.def.gives.has(key) or m.class_id() in stack.def.cant_use or stack.def.source_path() in counted:
			continue
		counted.append(stack.def.source_path())
		total += float(stack.def.gives[key])
	return total


## A perk that helps the whole party (Light fingers' drops): the largest `key` among the living heroes.
func party_perk_value(key: String) -> float:
	var best := 0.0
	for m in members:
		if m.is_alive():
			best = maxf(best, perk_value(m, key))
	return best


## Perk choices for the save: JSON keys are strings.
func _choices_data(m: Member) -> Dictionary:
	var out := {}
	for level in m.perk_choices:
		out[str(level)] = m.perk_choices[level]
	return out


## The hero in this party with this hero_index (a trap's setter), or null.
## The striker's damage perks, asked by Monster.take_hit for every landed blow, missile or spell: Smite (more against the
## undead) and Executioner (more against a monster already under a quarter of its HP). Shares add; rounded up.
func perk_damage(hero_index: int, monster: Node, damage: int) -> int:
	var m := member_by_hero(hero_index)
	if m == null or damage <= 0:
		return damage
	var more := 0.0
	if monster.def.undead:
		more += perk_value(m, "smite")
	if monster.hp * 4 < monster.max_hp():
		more += perk_value(m, "execute")
	return ceili(damage * (1.0 + more) - 0.001) if more > 0.0 else damage


## Cleave (a perk): a melee kill carries what was left of the blow into a living monster beside the one that fell.
func _cleave(m: Member, fallen: Node, overflow: int) -> void:
	if overflow <= 0 or perk_value(m, "cleave") <= 0.0:
		return
	var other := _monster_beside(fallen)
	if other == null:
		return
	var blow := {"hit": true, "damage": overflow, "chance": 100, "crit": false, "by": m.hero_index}
	other.take_hit(blow)
	_say("%s cleaves into the %s for %d." % [m.name(), other.def.display_name.to_lower(), int(blow.damage)])


## A living monster on one of the eight tiles round this one (the four sides first), or null.
func _monster_beside(monster: Node) -> Node:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var other = DungeonMap.occupied.get(monster.cell + dir)
		if other != null and is_instance_valid(other) and not other.dying and other != monster:
			return other
	return null


func member_by_hero(hero_index: int) -> Member:
	for m in members:
		if m.hero_index == hero_index:
			return m
	return null


## Spend ability points: `adds` is score -> points. "" when done, else why not (nothing changes). The living gain the new HP and
## mana at once. A point in a score the class has no use for gets a remark.
func allocate(m: Member, adds: Dictionary) -> String:
	var total := 0
	for key in adds:
		var n := int(adds[key])
		if not key in Levelling.SCORES or n < 0:
			return "That is not a score."
		var cap: int = Levelling.score_cap(m.start, key)
		if int(m.base.get(key)) + n > cap:
			return "%s can go no higher than %d." % [Levelling.SCORE_NAMES[key], cap]
		total += n
	if total > m.points:
		return "Not enough points."
	if total == 0:
		return ""
	var before := stats(m)
	for key in adds:
		m.base.set(key, int(m.base.get(key)) + int(adds[key]))
	m.points -= total
	var after := stats(m)
	if m.is_alive():
		m.hp += maxi(0, after.max_hp - before.max_hp)
		m.mana += maxf(0.0, float(after.max_mana - before.max_mana))
	hp_changed.emit(m.slot)
	for key in adds:
		if int(adds[key]) > 0 and key in m.def.odd_scores:
			_banter("odd_score", m, null, {"score": key})
			break
	return ""


## The test room's U key: just enough XP for the next level, which waits for the camp fire like any other.
func grant_level() -> void:
	if earned_level() < curve().size():
		add_xp(curve()[earned_level()] - xp, "test")


## For tests and debug: give enough XP for the next level if none waits, then apply what waits (the U key uses grant_level).
func level_up_party() -> void:
	var waiting := members.any(func(m): return level_up_ready(m))
	if not waiting and earned_level() < curve().size():
		add_xp(curve()[earned_level()] - xp, "test")
	apply_waiting_levels()


func _apply_level(m: Member) -> Dictionary:
	m.level += 1
	m.points += Levelling.POINTS_PER_LEVEL
	var add: Dictionary = Levelling.gains(m.def, m.level)
	for key in add:
		m.base.set(key, m.base.get(key) + add[key])
	return add


## Level 1 numbers: the class's, with this hero's own starting scores.
func _reset_base(m: Member) -> void:
	m.base.take(m.def)
	for key in m.start:
		m.base.set(key, m.start[key])


## Put a hero at a level, quietly (loading): the class's numbers again, then each level's gains.
func _set_level(m: Member, level: int) -> void:
	_reset_base(m)
	m.level = 1
	m.points = 0
	while m.level < mini(level, curve().size()):
		_apply_level(m)
	_sync_monster_level()


## The monsters match the strongest hero's level; those alive keep their share of HP.
func _sync_monster_level() -> void:
	var top := 1
	for h in members:
		top = maxi(top, h.level)
	if top == Levelling.monster_level:
		return
	var share := {}
	for mon in get_tree().get_nodes_in_group("monsters"):
		share[mon] = float(mon.hp) / maxf(1.0, float(mon.max_hp()))
	Levelling.monster_level = top
	for mon in share:
		if mon.hp > 0:
			mon.hp = clampi(ceili(share[mon] * mon.max_hp()), 1, mon.max_hp())


## Whoever stands in this position: a hero or a minion, or null.
func member(slot: int) -> Member:
	if minions.is_empty() and slot >= 0 and slot < members.size() and members[slot].slot == slot:
		return members[slot]  # (Not while ranks are closing: the last minion gone, a hero may still stand in the third row.)
	for m in bodies():
		if m.slot == slot:
			return m
	return null


## Front row can always melee; a back-row hero can once the hero in front is dead.
func can_melee(slot: int) -> bool:
	if slot < 2:
		return true
	if slot >= MINION_ROW:
		return false  # The third row never reaches.
	var front := member(slot - 2)
	return front == null or not front.is_alive()


func is_wiped() -> bool:
	return members.all(func(m): return not m.is_alive())


## The weapon this member fights with: the first weapon in a hand slot (left hand
## first), or null for bare hands. A weapon in the backpack doesn't count.
func equipped_weapon(m: Member) -> Resource:
	for stack in m.held():
		if stack != null and stack.def.type == ItemDef.Type.WEAPON and stack.def.damage_max > 0:
			return stack.def
	return null


## Every number a hero fights and lives by: their own base (Member.base) with gear and buffs applied, as a fresh copy.
## The weapon adds its attack bonus and replaces their bare-handed damage range: by default their first weapon
## (equipped_weapon), or with `hand` the melee weapon in that hand (bare hands if it holds none). Worn armour adds its
## defence_bonus. Buffs (Shield, Bless) add attack and defence, unless with_buffs is false (the character sheet shows gear
## alone). CombatRules reads it as it would a MonsterDef.
func stats(m: Member, hand := -1, with_buffs := true, extra := {}) -> HeroStats:
	var s := HeroStats.new()
	s.take(m.base)
	for key in extra:  # Points not yet confirmed (the camp's allocation panel previews them).
		s.set(key, s.get(key) + int(extra[key]))
	s.apply_scores(m.def)
	if m.shape != null:  # The shape's own numbers, grown with her level; nothing she carries counts.
		s.attack = m.shape.shape_attack + (m.level + 2) / 4
		s.defence = m.shape.shape_defence + m.level / 4
		s.damage_min = m.shape.shape_damage_min + m.level / 4
		s.damage_max = m.shape.shape_damage_max + m.level / 4
		s.speed = m.shape.shape_speed
	var weapon: Resource = equipped_weapon(m) if hand < 0 else _melee_weapon_in(m, hand)
	if weapon:
		s.attack += weapon.attack_bonus
		s.damage_min = weapon.damage_min
		s.damage_max = weapon.damage_max
	elif m.shape == null:  # Hand wraps.
		var harder := int(gear_value(m, "fist_damage"))
		s.damage_min += harder
		s.damage_max += harder
	if weapon == null or weapon.melee or weapon.is_light():  # Strength: melee and fists (throws add it in _do_throw).
		s.add_melee_bonus()
	var kind: Resource = weapon if weapon != null else _raisers_charm() if m.is_minion() else _blow_charm(m)
	if kind != null and kind.quality_step != 0:  # Quality, on the whole blow: the weapon's, or for fists and paws the charm's.
		var range_now := Quality.scale(s.damage_min, s.damage_max, kind)
		s.damage_min = range_now.x
		s.damage_max = range_now.y
	if holds_curse(m, "baleful"):
		s.defence -= Quality.BALEFUL_DEFENCE
	if m.shape == null:
		for stack in body_gear(m):
			if stack != null:
				s.defence += stack.def.defence_bonus
	for h in m.held():  # A shield held in a hand (the Fighter's): its defence counts as long as it is held.
		if h != null and h.def.type == ItemDef.Type.SHIELD:
			s.defence += h.def.defence_bonus
	if with_buffs:
		var shells := {}
		for b in m.buffs:
			s.attack += b.spell.buff_attack
			if b.spell.buff_group == "":
				s.defence += b.spell.buff_defence
			else:  # Shield and Bone Armour: the larger, not both.
				shells[b.spell.buff_group] = maxi(shells.get(b.spell.buff_group, 0), b.spell.buff_defence)
		for group in shells:
			s.defence += shells[group]
		if not m.enchants.is_empty():
			s.defence += int(perk_value(m, "enchant_defence"))  # Old drill.
		if not m.is_minion():
			s.defence += aura()  # The Paladin's, on every hero.
	s.helpless_crit += int(perk_value(m, "helpless_crit"))  # Assassin.
	s.spell_crit += int(perk_value(m, "spell_crit"))  # Sharp mind.
	if m.hp * 2 < s.max_hp and m.hp > 0:
		s.defence += int(perk_value(m, "low_hp_defence"))  # Stand fast: below half HP.
	return s


# --------------------------------------------------------------------------
# Quality (scripts/quality.gd; docs/combat_design.md "Weapon quality")
# --------------------------------------------------------------------------

## The charm in this hero's hand (the finer of two), or null. The one held thing that counts in a Druid's other shapes too.
func charm_of(m: Member) -> Resource:
	var best: Resource = null
	for stack in m.hands:
		if stack != null and stack.def.type == ItemDef.Type.CHARM and not m.class_id() in stack.def.cant_use:
			if best == null or stack.def.quality_step > best.quality_step or (stack.def.quality_step == best.quality_step and best.effect == ""):
				best = stack.def
	return best


## The charm that strengthens this hero's own blows: the Monk's fists, the Druid's shapes. (The Necromancer's is for his minions.)
func _blow_charm(m: Member) -> Resource:
	return charm_of(m) if m.shape != null or m.def.no_weapons else null


## The charm of whoever raises the dead here: it is their minions' too.
func _raisers_charm() -> Resource:
	for m in members:
		if m.is_alive() and charm_of(m) != null and m.def.abilities.any(func(s): return s.raises_dead):
			return charm_of(m)
	return null


## What strengthens a cast from this hand: the book or symbol in it, or for an ability the caster's charm.
func _power_of(m: Member, hand: int) -> Resource:
	if hand == ABILITY_HAND:
		return charm_of(m)
	return m.hands[hand].def if m.hands[hand] != null else null


## Does something in this hero's hand carry this curse?
func holds_curse(m: Member, curse: String) -> bool:
	for stack in m.hands:
		if stack != null and stack.def.curse == curse and (m.shape == null or stack.def.type == ItemDef.Type.CHARM):
			return true
	return false


## Grasping: a kill costs the holder a little, never the last point.
func _grasp(m: Member) -> void:
	hurt(m, maxi(1, roundi(stats(m).max_hp * Quality.GRASP_SHARE)), "curse", false)


## Burning: one landed blow in five does half as much again (`damage`, before other fire), as fire. Not where flames cannot live, and never
## on top of another flame on the blow.
func _quality_flare(weapon: Resource, result: Dictionary, damage: int, target: Node) -> void:
	if not result.hit or weapon == null or weapon.effect != "burning" or result.get("fire", false):
		return
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon != null and (dungeon.flame_blocked(player.cell) or dungeon.flame_blocked(target.cell)):
		return
	if CombatRules.rng().randf() < Quality.BURN_CHANCE:
		result.damage += maxi(1, roundi(damage * Quality.BURN_MORE))
		result.fire = true
		get_tree().call_group("spell_effects", "enchant_hit", "fire", target.cell)


## What an enchanted or cursed weapon does once the blow has landed, on a monster that had `hp_before`.
func _quality_bites(m: Member, weapon: Resource, target: Node, result: Dictionary, hp_before: int) -> void:
	if weapon == null or not result.hit:
		return
	match weapon.effect:
		"chilling":
			if target.hp > 0 and CombatRules.rng().randf() < Quality.CHILL_CHANCE:
				get_tree().call_group("spell_effects", "enchant_hit", "frost", target.cell)
				var fresh: bool = not target.has_status("slowed")
				if target.try_status(SLOWED, Quality.CHILL_SECONDS, m.hero_index).outcome == "landed" and fresh:
					_say("The %s slows." % target.def.display_name.to_lower())
		"thirsty":
			if CombatRules.rng().randf() < Quality.THIRST_CHANCE:
				var fed := heal(m, maxi(1, roundi(mini(int(result.damage), hp_before) * Quality.THIRST_SHARE)), "thirst")
				if fed > 0:
					food_tick.emit(m.slot, fed)
	if weapon.curse == "grasping" and target.hp <= 0 and not holds_curse(m, "grasping"):  # (Thrown: it has left the hand, not the bargain.)
		_grasp(m)


## What a level's "suits" entry becomes for this party, or null for nothing: a role's name ("front", "healer", "sneak", "caster") is the
## class item of the hero in that role, a list of item names is the first of them that anybody here can use, true is suited_item().
func suited_gear(suits) -> Resource:
	if suits is String:
		for m in members:
			if m.def.role == suits:
				return load("res://data/items/%s.tres" % CLASS_GEAR[m.class_id()])
		return null
	if suits is Array:
		for name in suits:
			var def: Resource = load("res://data/items/%s.tres" % name)
			if members.any(func(m): return can_equip(m, def)):
				return def
		return null
	return suited_item()


## A book, symbol or charm for this party (a level's "suits" entry): for the caster or Monk whose own is the poorest, the first in line
## if several are. Null if nobody here uses one.
func suited_item() -> Resource:
	var best: Resource = null
	var least := 99
	for m in members:
		for path in CLASS_ITEMS:
			var def: Resource = load(path)
			if not can_equip(m, def):
				continue
			var has := 0
			for stack in m.hands + m.backpack:
				if stack != null and stack.def.source_path() == path:
					has = maxi(has, stack.def.quality_step)
			if has < least:
				least = has
				best = def
	return best


func _melee_weapon_in(m: Member, hand: int) -> Resource:
	var stack = m.hands[hand]
	if stack == null or m.shape != null or stack.def.damage_max <= 0:
		return null
	if (stack.def.type == ItemDef.Type.WEAPON and stack.def.melee) or stack.def.type == ItemDef.Type.LIGHT:
		return stack.def
	return null


## The hand that acts when `hand` is clicked: the other one, if this is the empty half of a two-handed grip.
func grip_hand(m: Member, hand: int) -> int:
	if m.shape == null and m.hands[hand] == null and m.hands[1 - hand] != null and m.hands[1 - hand].def.two_handed:
		return 1 - hand
	return hand


## Why `def` can't go in this hand for want of the other one, or "": a two-handed weapon needs it empty, and nothing goes beside one.
func grip_refusal(m: Member, hand: int, def: Resource) -> String:
	var other = m.hands[1 - hand]
	if other == null:
		return ""
	if def.two_handed:
		return "The %s needs both hands." % def.display_name.to_lower()
	return "The %s needs both hands." % other.def.display_name.to_lower() if other.def.two_handed else ""


## What heavy armour does to this hero's waits: 1.0, or more in mail or plate (ItemDef.wait_more). A Druid's shape wears nothing.
func burden(m: Member) -> float:
	if m.shape != null:
		return 1.0
	var more := 0.0
	for stack in body_gear(m):
		if stack != null:
			more += stack.def.wait_more
	for stack in m.hands:
		if stack != null and stack.def.type == ItemDef.Type.SHIELD:
			more += stack.def.wait_more
	return 1.0 + more


func _start_cooldown(m: Member, factor := 1.0) -> void:
	var duration := CombatRules.hero_cooldown(stats(m).speed) * burden(m) * factor * (1.0 - song_effect("marching", m))  # The marching song.
	m.cooldown_left = duration
	m.cooldown_total = duration
	cooldown_started.emit(m.slot, duration)


# --------------------------------------------------------------------------
# Hands: what clicking a hand button does
# --------------------------------------------------------------------------

## What clicking this hand would do right now. A melee weapon or an empty hand
## swings if the hero can melee (front row, or the hero in front is dead) and
## otherwise "can't reach". A throwable is thrown if it can't melee (darts) or the
## hero can't reach (the back row throws a dagger, the front row stabs with it). A
## FOCUS opens its spell list. Anything else (a potion) does nothing.
func action_for(slot: int, hand: int) -> int:
	var m := member(slot)
	if m == null or not m.is_alive() or m.is_minion() or hand < 0 or hand >= HAND_SLOTS:
		return Act.NOTHING  # (A minion strikes by itself.)
	hand = grip_hand(m, hand)
	var stack = m.hands[hand] if m.shape == null else null  # (Paws.)
	if stack == null or stack.def.type in [ItemDef.Type.CHARM, ItemDef.Type.TALISMAN]:  # (A charm is no weapon: the hand that holds it still strikes.)
		return Act.MELEE if can_melee(slot) else Act.CANT_REACH
	var def: Resource = stack.def
	if def.type == ItemDef.Type.FOCUS:
		return Act.SPELLS
	if def.type == ItemDef.Type.INSTRUMENT:  # From either row: sound carries.
		return Act.STRUM
	if def.is_oil:  # A flask of oil is thrown (at the floor or at a monster); using it on a weapon is the inventory's shift+right-click.
		return Act.THROW
	if def.type == ItemDef.Type.CONSUMABLE:
		return Act.USE
	if def.type == ItemDef.Type.TRAP:
		return Act.SET_TRAP
	if def.type == ItemDef.Type.LIGHT:  # A torch or candle: a weak swing (a torch's adds a little fire).
		return Act.MELEE if can_melee(slot) else Act.CANT_REACH
	if def.type != ItemDef.Type.WEAPON:
		return Act.NOTHING
	if def.ammo != null:
		return Act.FIRE
	if def.can_throw() and (not def.melee or not can_melee(slot)):
		return Act.THROW
	if def.melee:
		return Act.MELEE if can_melee(slot) or (def.reach and slot < MINION_ROW) else Act.CANT_REACH  # (A spear reaches past the front row.)
	return Act.NOTHING


## A hero acts with the item in one hand: swing or throw (each starts the shared
## action cooldown), or say they can't reach (no cooldown). SPELLS does nothing
## here: the party HUD opens the spell list and calls cast().
func act(slot: int, hand: int, throw := false) -> void:
	var m := member(slot)
	if m == null or not m.is_alive():
		return
	if is_pinned(m):
		_say(seized_text(m))
		return
	hand = grip_hand(m, hand)
	if m.shape == null and m.hands[hand] != null and m.hands[hand].def.holds_ammo != null:  # A quiver: say what it holds (no cooldown).
		_say(quiver_text(m, m.hands[hand]))
		return
	if m.cooldown_left > 0.0:
		return
	var action := action_for(slot, hand)
	var held = m.hands[hand] if m.shape == null else null
	if throw and held != null and held.def.can_throw() and action in [Act.MELEE, Act.CANT_REACH]:
		action = Act.THROW  # Shift+click: throw what is in the hand instead of swinging it (a lit torch, a dagger; a candle cannot be thrown).
	match action:
		Act.MELEE:
			_melee(m, hand)
		Act.THROW:
			_throw(m, hand)
		Act.CANT_REACH:
			_say("%s can't reach." % m.name())
		Act.USE:
			_use_from_hand(m, hand)
		Act.FIRE:
			_fire(m, hand)
		Act.SET_TRAP:
			_set_trap(m, {"where": "hand", "index": hand})
		Act.STRUM:
			_strum(m, m.hands[hand].def)


## A strum of this instrument, for this player: the range, grown by a point every fourth level and by the strength of their songs.
func strum_damage(m: Member, instrument: Resource) -> Vector2i:
	var more: int = m.level / 4
	var power := song_power(m)
	return Quality.scale(maxi(1, roundi((instrument.strum_min + more) * power)), maxi(1, roundi((instrument.strum_max + more) * power)), instrument)


## A lute strummed at the monster on the tile in front, from either row: it never misses, costs no mana, stops no song, and goes past
## armour as a spell does (its result has no `blood`: Monster.armour is for weapons). With nobody there nothing happens.
func _strum(m: Member, instrument: Resource) -> void:
	var target = _monster_in_reach(instrument.strum_reach)
	if target == null:
		_say("There is nothing to target.")
		return
	_start_cooldown(m)
	var bolt: bool = instrument.strum_reach > 1
	if bolt:
		_cue("zap")
		_fx("missile", target.cell)
	else:
		_cue("strum")
		get_tree().call_group("spell_effects", "strum", target.cell)
	var power := strum_damage(m, instrument)
	var result := {"hit": true, "damage": maxi(1, CombatRules.roll_damage(power.x, power.y)), "chance": 100, "crit": false, "by": m.hero_index}
	target.take_hit(result)
	_say("%s %s: it hits the %s for %d.%s" % [m.name(), "sends a spark" if bolt else "strums", target.def.display_name, result.damage, " It dies!" if target.hp <= 0 else ""])


## A potion, food or scroll held in a hand is used by clicking the hand: one is spent only if it worked, and
## the hero's action cooldown runs (a quick slot has its own, shorter one).
func _use_from_hand(m: Member, hand: int) -> void:
	var stack = m.hands[hand]
	var result := use_item(m.slot, stack.def)
	if result.used:
		stack.count -= 1
		if stack.count <= 0:
			m.hands[hand] = null
		_start_cooldown(m)
	if result.message != "":
		_say(result.message)


## Right-click on a hand: lift what is in it onto the cursor (joining a matching stack already held), so nothing
## can be stuck in a hand. Works for a dead hero too. Returns a message, "" if all is well.
func lift_from_hand(slot: int, hand: int, cursor: Node) -> String:
	var m := member(slot)
	if m == null or hand < 0 or hand >= HAND_SLOTS or m.hands[hand] == null:
		return ""
	if m.shape != null:
		return paws_text(m)
	var here = m.hands[hand]
	if not cursor.accepts_more(here):
		return "Your hand is full."
	m.hands[hand] = null
	cursor.add(here)
	return ""


## Throw one item from this hand straight ahead (see the blueprint): it hits the first
## monster within MISSILE_RANGE with a normal hit roll and lands on that monster's
## tile, hit or miss; with no monster it lands on the last open tile. A wall or closed
## door right in front means there's nowhere to throw: refused, no cooldown.
## "Wren's quiver holds 24 arrows." (or "is empty.")
func quiver_text(m: Member, quiver: RefCounted) -> String:
	var ammo: String = quiver.def.holds_ammo.display_name.to_lower()
	if quiver.loaded <= 0:
		return "%s's quiver is empty." % m.name()
	return "%s's quiver holds %d %s%s." % [m.name(), quiver.loaded, ammo, "" if quiver.loaded == 1 else "s"]


## A quiver this hero carries (in a hand beside the bow first, then the pack; a quick slot for an older save) holding at least one of
## `ammo`, or null.
func _quiver_for(m: Member, ammo: Resource) -> RefCounted:
	for stack in m.hands + m.backpack + m.quick:
		if stack != null and stack.def.holds_ammo == ammo and stack.loaded > 0:
			return stack
	return null


## How much of `ammo` this hero has: in quivers and loose in the pack.
func ammo_left(m: Member, ammo: Resource) -> int:
	var n := 0
	for stack in m.backpack:
		if stack != null and stack.def == ammo:
			n += stack.count
	for stack in m.hands + m.backpack + m.quick:
		if stack != null and stack.def.holds_ammo == ammo:
			n += stack.loaded
	return n


## The slingshot (or any weapon with ItemDef.ammo): take one piece of its ammo from this hero's quiver, else backpack and shoot the first monster in
## line. Nothing happens, with no cooldown, if there is no ammo or no room.
func _fire(m: Member, hand: int) -> void:
	var weapon: Resource = m.hands[hand].def
	var quiver := _quiver_for(m, weapon.ammo)
	var pack := -1
	for i in m.backpack.size():
		var held = m.backpack[i]
		if held != null and held.def == weapon.ammo:
			pack = i
			break
	if quiver == null and pack < 0:
		_say("%s has no %s for the %s." % [m.name(), weapon.ammo.display_name.to_lower(), weapon.display_name.to_lower()])
		return
	var dir: Vector2i = player.DIRS[player.facing]
	if _stops(player.cell + dir):
		_say("There's no room to shoot.")
		return
	_start_cooldown(m, (1.0 - perk_value(m, "ranged_faster")) * (1.0 + weapon.wait_more))  # Quick hands; a long bow is slow.
	m.shots += 1
	var every := int(perk_value(m, "free_shot"))
	var free := every > 0 and m.shots % every == 0  # Volley.
	if free:
		pass
	elif quiver != null:  # The quiver first, then the pack.
		quiver.loaded -= 1
		quick_changed.emit(m.slot)
		hp_changed.emit(m.slot)  # (The hand's count redraws.)
	else:
		var stack = m.backpack[pack]
		stack.count -= 1
		if stack.count <= 0:
			m.backpack[pack] = null
	_loose(m, weapon, free)
	var second := perk_value(m, "double_shot")
	if second > 0.0 and CombatRules.rng().randf() < second:  # Two strings.
		get_tree().create_timer(SECOND_SHOT_AFTER, false).timeout.connect(_second_shot.bind(m, weapon))


## Two strings: the arrow sent after the first, if the archer still can. It costs nothing (and so is never left to pick up).
func _second_shot(m: Member, weapon: Resource) -> void:
	if m.is_alive() and not is_pinned(m) and not camping and not _stops(player.cell + player.DIRS[player.facing]):
		_loose(m, weapon, true)


## The weapon a hero shoots with: a bow or slingshot in a hand, with no melee weapon beside it; else null.
func launcher_of(m: Member) -> Resource:
	if equipped_weapon(m) != null:
		return null
	for stack in m.held():
		if stack != null and stack.def.ammo != null:
			return stack.def
	return null


## What this hero's shots do with that weapon: its own damage, what the class adds with its level, and Dead eye.
func shot_damage(m: Member, weapon: Resource) -> Vector2i:
	var more := shot_growth(m) + int(perk_value(m, "ranged_damage"))
	return Quality.scale(weapon.shot_damage_min + more, weapon.shot_damage_max + more, weapon)


func shot_growth(m: Member) -> int:
	return m.level / m.def.shot_growth if m.def.shot_growth > 0 else 0


## One arrow or stone on its way: at the first monster in line. `free` cost no ammunition, so it is never left to pick up (or
## arrows could be made from nothing).
func _loose(m: Member, weapon: Resource, free: bool) -> void:
	var dir: Vector2i = player.DIRS[player.facing]
	var land: Vector2i = player.cell
	var target = null
	for i in range(1, MISSILE_RANGE + int(perk_value(m, "shot_range")) + 1):  # Long eye.
		var cell: Vector2i = player.cell + dir * i
		if _stops(cell):
			break
		land = cell
		var monster = DungeonMap.occupied.get(cell)
		if monster != null and is_instance_valid(monster) and not monster.dying:
			target = monster
			break
	var left: int = ammo_left(m, weapon.ammo)
	_cue("throw")
	var dungeon = get_tree().get_first_node_in_group("dungeon")
	if dungeon:
		dungeon.show_throw(player.cell, land, weapon.ammo)
	land = _falls_at(target, land)
	var left_text := "%d left" % left if left > 0 else "that was the last"
	if target == null:
		_say("%s shoots a %s (%s)." % [m.name(), weapon.ammo.display_name.to_lower(), left_text])
		_leave_shot(m, weapon.ammo, land, false, free)
		return
	var foe: Object = target.scaled()
	var s := HeroStats.new()  # Their own attack (buffs added below) plus the weapon's bonus.
	s.take(m.base)
	s.attack += weapon.attack_bonus + m.def.launcher_attack
	s.attack += mini(int(perk_value(m, "ignore_defence_shot")), maxi(0, foe.defence))  # Bodkin: a point of attack undoes one of defence.
	for buff in m.buffs:
		s.attack += buff.spell.buff_attack
	var range_now := shot_damage(m, weapon)
	s.damage_min = range_now.x
	s.damage_max = range_now.y
	var helpless: bool = target.is_helpless()
	var mods := _attack_mods(m, target, weapon, helpless, true)
	var result := CombatRules.resolve_attack(s, foe, mods.crit, mods.mult, mods.hit)
	result.by = m.hero_index  # Who struck: GameEvents.monster_killed names the killer.
	result.blood = weapon.ammo.blood  # An arrow cuts, a sling stone crushes (only a monster that bleeds shows it).
	var opening := perk_value(m, "opening_shot")
	if result.hit and opening > 0.0 and target.hp >= target.max_hp():  # First arrow.
		result.damage = ceili(result.damage * (1.0 + opening) - 0.001)
	_quality_flare(weapon, result, result.damage, target)
	var shot_with = _item_hit(m, weapon, -1, target, result)  # (An item behaviour may change the damage.)
	var hp_before: int = target.hp
	target.take_hit(result)
	_item_kill(m, shot_with, target)
	_leave_shot(m, weapon.ammo, land, result.hit, free)
	if helpless and result.hit:
		_banter("hit_held", m, weapon)
	if not result.hit:
		_say("%s's %s misses the %s (%s)." % [m.name(), weapon.ammo.display_name.to_lower(), target.def.display_name, left_text], "miss")
		_banter("shot_missed", m, weapon)
	elif target.hp <= 0:
		_say_hit("%s kills the %s with the %s! (%s)" % [m.name(), target.def.display_name, weapon.display_name.to_lower(), left_text], m, weapon, result.crit)
	else:
		_say_hit("%s hits the %s with the %s for %d. (%s)" % [m.name(), target.def.display_name, weapon.display_name.to_lower(), result.damage, left_text], m, weapon, result.crit)
		var slow := perk_value(m, "crit_slows")  # Hamstring.
		if result.crit and slow > 0.0 and target.try_status(SLOWED, slow, m.hero_index).outcome == "landed":
			_say("The %s is slowed." % target.def.display_name.to_lower())
	_quality_bites(m, weapon, target, result, hp_before)


## A shot arrow or stone may lie where it came down: a share of the class's misses, or every one with Waste nothing.
func _leave_shot(m: Member, ammo: Resource, land: Vector2i, hit: bool, free: bool) -> void:
	var share := maxf(perk_value(m, "ammo_back"), 0.0 if hit else m.def.ammo_back)
	if free or share <= 0.0 or (share < 1.0 and CombatRules.rng().randf() >= share):
		return
	var back: Vector2i = player.DIRS[player.facing]
	while land != player.cell and DungeonMap.is_altar(land):  # (As a thrown thing: only a hand offers.)
		land -= back
	var dungeon = get_tree().get_first_node_in_group("dungeon")
	if dungeon != null:
		dungeon.place_item(land, ItemStack.wrap(ammo))


# --------------------------------------------------------------------------
# Tracking (the Ranger, C.9; docs/combat_design.md "The Ranger")
# --------------------------------------------------------------------------

## What the party's trackers smell now: "ahead", "left", "right" -> true. scent_mark.gd shows a paw for each.
var scent := {}


## How many open tiles off this hero smells a monster (0: not a tracker).
func track_reach(m: Member) -> int:
	if m.shape != null:
		return m.shape.shape_tracks
	return m.def.tracks + int(perk_value(m, "track_more")) if m.def.tracks > 0 else 0


## Smell what is near: any monster within reach along open tiles (round corners, never through a wall or a shut door), the walk
## starting with the tile ahead, or with those to each side as well (Keen nose). Light makes no difference. Each monster is
## mentioned once.
func _tick_tracking() -> void:
	scent.clear()
	if player == null or camping:
		return
	for m in members:
		var reach := track_reach(m)
		if reach <= 0 or not m.is_alive():
			continue
		var ways := {"ahead": 0}
		if perk_value(m, "track_more") > 0.0:
			ways = {"ahead": 0, "left": 1, "right": 3}  # (Facings go round to the left.)
		var seen := {player.cell: true}
		var edge := []  # [tile, steps, side], nearest first.
		for side in ways:
			edge.append([player.cell + player.DIRS[(player.facing + ways[side]) % 4], 1, side])
		while not edge.is_empty():
			var at: Array = edge.pop_front()
			if seen.has(at[0]) or DungeonMap.is_blocked(at[0]):
				continue
			seen[at[0]] = true
			var monster = DungeonMap.occupied.get(at[0])
			if monster != null and is_instance_valid(monster) and not monster.dying:
				scent[at[2]] = true
				if not monster.smelled:
					monster.smelled = true
					_say("%s smells something %s." % [m.name(), "ahead" if at[2] == "ahead" else "to the " + at[2]])
					Events.send(get_tree(), "monster_smelled", [m.hero_index, monster, at[1], at[2]])
			if at[1] < reach:
				for dir in player.DIRS:
					edge.append([at[0] + dir, at[1] + 1, at[2]])


## Set a trap from a hand or quick slot on the empty floor tile in front (trap_field.gd): one is taken from the stack at once and the
## hero is busy for the setting time (the trap's set_seconds times their trap_set_time: the Thief takes half), which is their
## action cooldown. Returns whether setting began; refused (nothing spent) on a tile that won't take a trap.
func _set_trap(m: Member, source: Dictionary) -> bool:
	var traps := get_tree().get_first_node_in_group("traps")
	if traps == null:
		return false
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	var why: String = traps.can_set(front)
	if why != "":
		_say(why)
		return false
	var stack = _source_stack(m, source)
	var def: Resource = stack.def
	stack.count -= 1
	if stack.count <= 0:
		if source.where == "hand":
			m.hands[source.index] = null
		else:
			m.quick[source.index] = null
	if source.where == "quick":
		quick_changed.emit(m.slot)
	_begin_trap(traps, m, def, front)
	return true


## A trap dropped from the cursor onto the tile in front is set there, as from a hand: by the living hero who sets traps fastest
## (CharacterDef.trap_set_time: the Thief), who is busy for the time it takes. Refused with the reason, and kept on the cursor, if the
## tile won't take a trap. Returns whether it is being set.
func set_trap_from_cursor(cursor: Node) -> bool:
	var traps := get_tree().get_first_node_in_group("traps")
	var held: RefCounted = cursor.held if cursor != null else null
	if traps == null or held == null or held.def.type != ItemDef.Type.TRAP:
		return false
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	var why: String = traps.can_set(front)
	var setter: Member = null
	for m in members:
		if m.is_alive() and m.shape == null and not is_pinned(m) and (setter == null or _trap_time(m) < _trap_time(setter)):
			setter = m
	if why == "" and setter == null:
		why = "Nobody is left to set it."
	if why != "":
		_say(why)
		return false
	if held.count > 1:
		held.count -= 1
		cursor.refresh()
	else:
		cursor.release()
	_begin_trap(traps, setter, held.def, front)
	return true


func _trap_time(m: Member) -> float:
	return stats(m).trap_set_time


## Start setting `def` on `front`: the hero is busy for set_seconds x their trap_set_time, then it is armed (trap_field.gd).
func _begin_trap(traps: Node, m: Member, def: Resource, front: Vector2i) -> void:
	var seconds: float = def.set_seconds * _trap_time(m)
	m.cooldown_left = seconds
	m.cooldown_total = seconds
	cooldown_started.emit(m.slot, seconds)
	traps.begin_setting(front, def, m.hero_index, seconds, player.cell, player.facing)
	_cue("trap_set")
	_say("%s kneels to set the %s." % [m.name(), str(def.display_name).to_lower()])


func _throw(m: Member, hand: int) -> void:
	_do_throw(m, {"where": "hand", "index": hand})


const DOUSED := "res://data/statuses/doused.tres"


## Throw a Flask of oil (docs/combat_design.md "Oil and fire"). At a monster in line (within MISSILE_RANGE): it bursts on it and the monster is
## DOUSED for 30 s (the tier table's row "doused": the next fire that touches it does +6 and sets it burning). Otherwise it is thrown AT THE FLOOR:
## it always lands on the tile in front, never under the party, and leaves a slick. Refused, and nothing spent, with no room to throw or while the
## party stands in a curse zone (the air will not let oil catch). Returns whether it was thrown.
func _throw_oil(m: Member, source: Dictionary) -> bool:
	var dungeon = get_tree().get_first_node_in_group("dungeon")
	if dungeon == null or dungeon.get("oil") == null:
		return false
	if dungeon.flame_blocked(player.cell):
		_say("The air here hates fire. The flask stays corked.")
		return false
	var dir: Vector2i = player.DIRS[player.facing]
	var front: Vector2i = player.cell + dir
	if _stops(front):
		_say("There's no room to throw.")
		return false
	var land: Vector2i = front
	var target = null
	for i in range(1, MISSILE_RANGE + 1):
		var cell: Vector2i = player.cell + dir * i
		if _stops(cell):
			break
		var monster = DungeonMap.occupied.get(cell)
		if monster != null and is_instance_valid(monster) and not monster.dying:
			target = monster
			land = cell
			break
	var stack = _source_stack(m, source)
	var def: Resource = stack.def
	_start_cooldown(m)
	stack.take_one()  # The flask is spent: it breaks, it does not lie on the floor to be picked up.
	if stack.count <= 0:
		if source.where == "hand":
			m.hands[source.index] = null
		else:
			m.quick[source.index] = null
	if source.where == "quick":
		quick_changed.emit(m.slot)
	_cue("throw")
	dungeon.show_throw(player.cell, land, def)
	dungeon.oil.burst(land)
	if target == null:
		dungeon.oil.add_slick(front)
		_say("%s throws the flask at the floor. Oil spreads across the stones." % m.name())
		return true
	var result: Dictionary = target.try_status(load(DOUSED), LightConfig.get_config().doused_seconds, m.hero_index)
	if result.outcome == "landed":
		_say("%s throws the oil at the %s. It is soaked." % [m.name(), target.def.display_name.to_lower()])
	else:
		_say("The oil runs off the %s." % target.def.display_name.to_lower())
	return true


## Fire under the party (oil_field.gd): each living hero loses `amount` HP (source "fire"), and someone remarks on it.
func burn_party(amount: int) -> void:
	var front = null
	for m in bodies():
		if m.is_alive():
			if front == null and not m.is_minion():
				front = m
			hurt(m, amount, "fire")
	if front != null:
		get_tree().call_group("banter", "event", "walked_into_fire", {"actor": front.class_id()})


## Toxic gas under the party (gas_field.gd): each living hero loses `amount` HP (source "gas").
func gas_party(amount: int, say := true) -> void:
	for m in bodies():
		if m.is_alive():
			hurt(m, amount, "gas")
	if say:
		get_tree().call_group("hud", "show_message", "The gas burns your lungs.")


## A flask of oil used on this hero's weapon (the inventory's shift+right-click, `use_item`): the next LightConfig.oiled_hits landed melee hits
## do +oiled_bonus fire. Returns {used, message, close}.
func _oil_weapon(m: Member) -> Dictionary:
	var weapon := equipped_weapon(m)
	if weapon == null:
		return {"used": false, "message": "%s has no weapon to oil." % m.name(), "close": false}
	var hits: int = LightConfig.get_config().oiled_hits
	if m.oiled_hits >= hits:
		return {"used": false, "message": "The %s is already oiled." % weapon.display_name.to_lower(), "close": false}
	m.oiled_hits = hits
	return {"used": true, "message": "%s oils the %s. The next %d hits will burn." % [m.name(), weapon.display_name.to_lower(), hits], "close": false}


## A jewel set into what this hero holds: the first thing in their hands that has a quality at all becomes an enchanted one (Quality.make)
## with the jewel's effect, or its own kind's if it is no weapon. Rust comes off with it. Nothing enchanted, cursed or legendary will take one.
func _set_jewel(m: Member, def: Resource) -> Dictionary:
	var refusal := "%s holds nothing to set it in." % m.name()
	for stack in m.held():
		if stack == null or not (Quality.takes(stack.def) or stack.def.legendary):
			continue
		var item_name: String = stack.def.display_name.to_lower()
		if stack.def.legendary or stack.def.quality == "enchanted" or stack.def.curse != "":
			refusal = "The %s won't take a stone." % item_name
			continue
		var effect: String = def.enchants if stack.def.type == ItemDef.Type.WEAPON else ""
		stack.def = Quality.make(stack.def, "enchanted", effect)
		_cue("unlock")
		return {"used": true, "message": "%s sets the stone in the %s." % [m.name(), item_name], "close": false}
	return {"used": false, "message": refusal, "close": false}


## A skull in a wall blew up beside the party: the living in the front row lose a few HP each, never the last one (source "fire").
func skull_blast(low: int, high: int) -> void:
	for m in bodies():
		if m.is_alive() and m.slot < 2:
			hurt(m, CombatRules.rng().randi_range(low, high), "fire", false)


## The item a throw would take from: {"where": "hand" or "quick", "index": n}.
func _source_stack(m: Member, source: Dictionary):
	return m.hands[source.index] if source.where == "hand" else m.quick[source.index]


## Throw one item from a hand or quick slot. Returns whether it was thrown. The piece
## that lands on the floor remembers where it came from (see return_to_origin).
func _do_throw(m: Member, source: Dictionary) -> bool:
	var stack = _source_stack(m, source)
	var def: Resource = stack.def
	if def.is_oil:
		return _throw_oil(m, source)
	var dir: Vector2i = player.DIRS[player.facing]
	if _stops(player.cell + dir):
		_say("There's no room to throw.")
		return false
	var land: Vector2i = player.cell
	var target = null
	for i in range(1, MISSILE_RANGE + 1):
		var cell: Vector2i = player.cell + dir * i
		if _stops(cell):
			break
		land = cell
		var monster = DungeonMap.occupied.get(cell)
		if monster != null and is_instance_valid(monster) and not monster.dying:
			target = monster
			break
	while land != player.cell and DungeonMap.is_altar(land):  # Nothing thrown comes to rest on an altar: only a hand offers.
		land -= dir
	_start_cooldown(m, 1.0 - perk_value(m, "ranged_faster"))  # Quick hands.
	var piece: RefCounted = stack.take_one()
	piece.origin = {"hero": m.hero_index, "where": source.where, "index": source.index}
	if def.is_light():  # A lit torch keeps burning where it lands (and never merges into a pile while it burns); one a curse zone put out is cold.
		piece.burning = not flames_out or def.curse_proof
	if stack.count <= 0:
		if source.where == "hand":
			m.hands[source.index] = null
		else:
			m.quick[source.index] = null
	if source.where == "quick":
		quick_changed.emit(m.slot)
	var dungeon = get_tree().get_first_node_in_group("dungeon")
	_cue("throw")
	if dungeon:
		dungeon.show_throw(player.cell, land, def)
		land = _falls_at(target, land)
		dungeon.place_item(land, piece)
		if piece.burning and dungeon.get("lights") != null:
			dungeon.lights.drop(land, piece)  # (A curse zone, or its reach, puts it out at once.)
	if target == null:
		_say("%s throws the %s." % [m.name(), def.display_name])
		return true
	var s := HeroStats.new()  # Their own attack (buffs added below) plus the item's bonus.
	s.take(m.base)
	s.attack += def.attack_bonus
	for buff in m.buffs:
		s.attack += buff.spell.buff_attack
	s.damage_min = def.throw_damage_min
	s.damage_max = def.throw_damage_max
	s.melee_bonus = stats(m).melee_bonus
	s.melee_max_bonus = stats(m).melee_max_bonus
	s.add_melee_bonus()
	var helpless: bool = target.is_helpless()
	s.damage_min += int(perk_value(m, "ranged_damage"))  # Dead eye.
	s.damage_max += int(perk_value(m, "ranged_damage"))
	var range_now := Quality.scale(s.damage_min, s.damage_max, def)
	s.damage_min = range_now.x
	s.damage_max = range_now.y
	var mods := _attack_mods(m, target, def, helpless, true)
	var result := CombatRules.resolve_attack(s, target.scaled(), mods.crit, mods.mult, mods.hit)
	result.fail = not result.hit and CombatRules.roll_fumble()
	result.by = m.hero_index  # Who struck: GameEvents.monster_killed names the killer.
	result.blood = def.blood  # A dagger or darts cut (only a monster that bleeds shows it).
	var flame: bool = def.is_light() and result.hit  # A thrown torch burns what it hits: fire (a doused monster catches), and a monster that fears fire flinches.
	if flame:
		result.fire = true
	_quality_flare(def, result, result.damage, target)
	var thrown_with = _item_hit(m, def, -1, target, result)
	var hp_before: int = target.hp
	target.take_hit(result)
	_item_kill(m, thrown_with, target)
	if flame and target.hp > 0 and target.def.fears_fire:
		target.recoil(player.cell)
		_say("The %s recoils from the flame." % target.def.display_name.to_lower())
	if helpless and result.hit:
		_banter("hit_held", m, def)
	if result.fail:
		_critical_fail(m, source.index, def, true, land)  # It has already left the hand: a stumble.
	elif not result.hit:
		_say("%s's %s misses the %s." % [m.name(), def.display_name, target.def.display_name], "miss")
	elif target.hp <= 0:
		_say_hit("%s kills the %s with the %s!" % [m.name(), target.def.display_name, def.display_name], m, def, result.crit)
	else:
		_say_hit("%s hits the %s with the %s for %d." % [m.name(), target.def.display_name, def.display_name, result.damage], m, def, result.crit)
	_quality_bites(m, def, target, result, hp_before)
	return true


# --------------------------------------------------------------------------
# Spells
# --------------------------------------------------------------------------

## Why this hero can't cast from the item in this hand, or "" if they can: it must
## be a FOCUS whose magic matches theirs (a Mage reads a spellbook, a Cleric uses a
## holy symbol).
func cast_refusal(slot: int, hand: int) -> String:
	var m := member(slot)
	if m == null or not m.is_alive():
		return ""
	if is_pinned(m):
		return seized_text(m)
	if m.shaken_left > 0.0 and _prays(m):
		return "%s is too shaken to pray." % m.name()
	if hand == ABILITY_HAND:
		return ""
	var stack = m.hands[hand]
	if stack == null or stack.def.type != ItemDef.Type.FOCUS:
		if _prays(m):
			return "You need your holy symbol."  # The cleric prays through it; it must be in a hand.
		return "Nothing to cast from."
	if stats(m).max_mana <= 0 or m.def.magic != stack.def.magic:
		return "%s can't make sense of the %s." % [m.name(), stack.def.display_name]
	return ""


## The spells the FOCUS in this hand offers this hero (empty if they can't use it), or with ABILITY_HAND what their class can do.
func spells_in(slot: int, hand: int) -> Array:
	if cast_refusal(slot, hand) != "":
		return []
	if hand == ABILITY_HAND:
		return abilities_of(member(slot)) if member(slot) != null else []
	if member(slot) != null and member(slot).shape != null:
		return []
	return member(slot).hands[hand].def.spell_list()


## How often this hero may still use an ability before the next camp (SpellDef.uses_per_rest); -1 when it is not counted.
func uses_left(m: Member, spell: Resource) -> int:
	return maxi(0, _uses(m, spell) - int(DungeonMap.flag(_uses_flag(m, spell), 0))) if spell.uses_per_rest > 0 else -1


## Steadfast (a perk): Lay on Hands once more.
func _uses(m: Member, spell: Resource) -> int:
	return spell.uses_per_rest + (int(perk_value(m, "lay_more")) if spell.heal_per_level > 0 else 0)


## The run flag (saved) that counts them. Cleared at a camp (_on_camp_perks).
func _uses_flag(m: Member, spell: Resource) -> String:
	return "ability.%s.%d" % [spell.resource_path.get_file().get_basename(), m.hero_index]


## False while this hero must wait before casting this spell again (SpellDef.recast_seconds).
func spell_ready(slot: int, spell: Resource) -> bool:
	var m := member(slot)
	return m != null and not m.spell_wait.has(spell)


## Seconds before this hero may cast this spell again (0: ready).
func spell_wait_left(slot: int, spell: Resource) -> float:
	var m := member(slot)
	return float(m.spell_wait.get(spell, 0.0)) if m != null else 0.0


func _start_recast(m: Member, spell: Resource) -> void:
	if spell.uses_per_rest > 0:
		DungeonMap.set_flag(_uses_flag(m, spell), int(DungeonMap.flag(_uses_flag(m, spell), 0)) + 1)
	if spell.recast_seconds > 0.0:
		m.spell_wait[spell] = spell.recast_seconds * (1.0 - perk_value(m, "recast_faster"))  # Quick study.


func can_afford(slot: int, spell: Resource) -> bool:
	var m := member(slot)
	return m != null and int(m.mana) >= spell_cost(m, spell)


## What this spell costs this hero: its mana cost, less Thrift (a perk, on Magic Missile), nothing after Arcane surge.
func spell_cost(m: Member, spell: Resource) -> int:
	if m == null or spell == null:
		return 0
	if m.free_spell:
		return 0
	var cost: int = spell.mana_cost
	if spell.judgement_ground_cost > 0 and _judges_ground():
		cost = spell.judgement_ground_cost  # Judgement on a corrupted wall or the cursed air: the price of a Bless.
	if spell.resource_path.get_file().get_basename() == "magic_missile":
		cost -= int(perk_value(m, "cheap_missile"))
	if spell.raises_dead:
		cost -= int(perk_value(m, "cheap_raise"))  # Keepsakes.
	if spell.enchantment != "":
		cost -= int(perk_value(m, "cheap_enchant"))  # Crib notes.
	if spell.shape != "" and perk_value(m, "free_shape") > 0.0:  # Second skin.
		return 0
	return maxi(1, cost) if spell.mana_cost > 0 else 0


func _spend_mana(m: Member, spell: Resource) -> void:
	if _casting_from != null and _casting_from.effect == "thrifty" and spell_cost(m, spell) > 0 and CombatRules.rng().randf() < Quality.THRIFT_CHANCE:
		_say.call_deferred("The %s takes no mana for it." % _casting_from.plain_name().to_lower())
		return  # (A free spell waiting is not used up either: this one was already free.)
	m.mana = maxf(0.0, m.mana - spell_cost(m, spell))
	m.free_spell = false


## Turn Undead (a perk): a holy spell holds every undead monster within its reach for a moment, through the tier table.
func _turn_undead(m: Member) -> String:
	var reach := int(perk_value(m, "turn_undead"))
	if reach <= 0 or not _prays(m):
		return ""
	var held := 0
	var status: Resource = load(TURN_STATUS)
	for monster in DungeonMap.occupied.values():
		if not is_instance_valid(monster) or monster.dying or not monster.def.undead:
			continue
		var d: Vector2i = (monster.cell - player.cell).abs()
		if maxi(d.x, d.y) <= reach and monster.try_status(status, TURN_SECONDS, m.hero_index).outcome == "landed":
			held += 1
	return " %d undead %s back." % [held, "shrinks" if held == 1 else "shrink"] if held > 0 else ""


## Cast a spell from the FOCUS in a hand. target_slot is the hero for HERO spells
## (Shield, Heal). A spell that can't take effect (nothing ahead, Heal at full health,
## a dead target) costs nothing and starts no cooldown, like potions and scrolls.
## Otherwise it spends the mana and starts the caster's action cooldown. Returns
## whether it was cast.
func cast(slot: int, hand: int, spell: Resource, target_slot := -1) -> bool:
	var who := member(slot)
	var done := _cast(slot, hand, spell, target_slot)
	if done and who != null:
		Events.send(get_tree(), "ability_used", [who.hero_index, spell])
	return done


func _cast(slot: int, hand: int, spell: Resource, target_slot: int) -> bool:
	var m := member(slot)
	if m == null or not m.is_alive() or m.cooldown_left > 0.0:
		return false
	_casting_from = _power_of(m, hand)
	if not (spell in spells_in(slot, hand)):
		if _prays(m):
			var why := cast_refusal(slot, hand)  # "You need your holy symbol." or "... too shaken to pray."
			if why != "":
				_say(why)
		return false
	if spell.song != "":
		return _toggle_song(m, spell)
	if spell.enchantment != "":
		return _enchant(m, spell)
	if spell.shape != "":
		return _change_shape(m, spell)
	if spell.judgement != Vector2i.ZERO:
		return _call_judgement(m, spell)
	if spell.poultice_heal > 0:
		return _poultice(m, spell, member(target_slot))
	if spell.purifies_corruption and not spell.holy:
		return _reclaim(m, spell)
	var blocked := cast_blocked(spell)  # Raise Dead, Bone Armour: no corpse, no room.
	if blocked != "":
		_say(blocked)
		return false
	if not spell_ready(slot, spell):
		_say("%s is not ready yet." % spell.display_name)
		return false
	if uses_left(m, spell) == 0:
		_say("%s must wait for a rest." % spell.display_name)
		return false
	if not can_afford(slot, spell):
		_say("Not enough mana.")
		Events.send(get_tree(), "mana_low", [m.hero_index])
		return false
	if spell.target == SpellDef.Target.HERO and member(target_slot) != null and member(target_slot).is_minion():
		_say("%s is past helping." % member(target_slot).name())  # Nothing is spent.
		return false
	if spell.target == SpellDef.Target.HERO and spell.holy and member(target_slot) != null and member(target_slot).is_alive() and member(target_slot).def.no_holy_healing:
		_say("The Light turns away from %s." % member(target_slot).name())  # Nothing is spent.
		_banter("heal_refused", m, null, {"target": member(target_slot).class_id()})
		return false
	if spell.raises_dead:
		_raise_dead(m, spell)
		return true
	if spell.rewinds_time:  # PROTOTYPE: the rewind node takes the mana step by step and starts the cooldown when it is over.
		var rewind := get_tree().get_first_node_in_group("rewind")
		return rewind != null and rewind.cast()
	if spell.applies_status != null and spell.target == SpellDef.Target.AHEAD:  # Hold Monster: a status, no damage.
		var status_text := _cast_status_all(m, spell) if spell.status_radius > 0 else _cast_status(m, spell)
		if status_text == "":
			return false
		_spend_mana(m, spell)
		_start_cooldown(m, 1.0 - perk_value(m, "cast_faster"))
		_start_recast(m, spell)
		if spell.sound != "":
			_cue(spell.sound)
		_say(status_text)
		return true
	var who: String = m.name()
	var text := ""
	var spell_crit := false
	var surged := false  # Arcane surge: this spell killed, so the next is free.
	match spell.target:
		SpellDef.Target.AHEAD:
			var monster = _first_monster_ahead()
			var wall := NO_CELL
			var swallowed := NO_CELL
			var sconce := NO_CELL
			var brazier := NO_CELL
			if monster == null and (spell.breaks_walls or (DungeonMap.voxel_look and spell.damage_max > 0)):  # (VOX PROTO: every damage spell breaks walls.)
				wall = _cracked_wall_ahead()  # A blast can also be aimed at a cracked wall.
				if wall == NO_CELL:
					swallowed = _corrupted_wall_ahead()  # ...and a corrupted one swallows it.
				if wall == NO_CELL and swallowed == NO_CELL:
					brazier = _dark_brazier_ahead()  # ...or at a dark brazier down the corridor...
				if wall == NO_CELL and swallowed == NO_CELL and brazier == NO_CELL:
					sconce = _unlit_sconce_ahead()  # ...or at an unlit sconce on the wall at its end.
			if monster == null and wall == NO_CELL and swallowed == NO_CELL and sconce == NO_CELL and brazier == NO_CELL:
				_say("There is nothing to target.")
				return false
			if swallowed != NO_CELL:
				var along: Vector2i = player.DIRS[player.facing]
				_fx(spell.effect, swallowed - along if swallowed - along != player.cell else swallowed)
				text = "%s casts %s: the corruption swallows the blast." % [who, spell.display_name]
				_corruption_bounced(m)
			elif monster == null and brazier != NO_CELL:
				_fx(spell.effect, brazier)  # It catches as the fire arrives (spell_effects.explosion).
				text = "%s casts %s: the brazier catches." % [who, spell.display_name]
			elif monster == null and sconce != NO_CELL:
				var along: Vector2i = player.DIRS[player.facing]
				_fx(spell.effect, sconce + along if sconce == player.cell else sconce)  # The blast lights it when it lands (spell_effects.explosion).
				text = "%s casts %s: the sconce catches." % [who, spell.display_name]
			elif monster == null:
				var dir: Vector2i = player.DIRS[player.facing]
				var burst_at: Vector2i = wall - dir if wall - dir != player.cell else wall
				_fx(spell.effect, burst_at)
				_break_wall(wall, player.cell, burst_at)
				text = "%s casts %s: the cracked wall explodes!" % [who, spell.display_name]
			else:
				var more: int = stats(m).spell_damage_bonus  # Intelligence
				var power := Quality.scale(spell.damage_min + more, spell.damage_max + more, _casting_from)  # The book, or a charm.
				var stronger := 1.0 + perk_value(m, "spell_more")  # The Wizard's Staff.
				var damage := maxi(1, CombatRules.roll_damage(roundi(power.x * stronger), roundi(power.y * stronger)))
				var crit := CombatRules.roll_crit(stats(m).spell_crit + (Quality.KEEN_CRIT if _casting_from != null and _casting_from.effect == "keen" else 0))
				var dealt := CombatRules.crit_damage(damage, CombatRules.SPELL_CRIT_MULT) if crit else damage
				var struck: Vector2i = monster.cell
				var blow := {"hit": true, "damage": dealt, "chance": 100, "crit": crit, "by": m.hero_index, "fire": spell.fire}
				monster.take_hit(blow)
				dealt = int(blow.damage)  # (Smite and Executioner may have added to it.)
				if monster.hp <= 0 and perk_value(m, "surge") > 0.0:
					surged = true
				if crit:
					spell_crit = true
				var caught := 0  # (The splash below is half the plain roll: a crit is for the main target alone.)
				if spell.splash_radius > 0:
					var percent: float = minf(100.0, spell.splash_percent + 100.0 * perk_value(m, "splash_more"))  # Wide blast.
					caught = _splash(monster, spell.splash_radius, maxi(1, ceili(damage * percent / 100.0)), m.hero_index, spell.fire)
				var opened := 0
				if spell.breaks_walls:  # The shockwave cracks open any cracked wall beside the target.
					opened = _break_walls_near(monster.cell, maxi(1, spell.splash_radius))
				var leaps: Array[Vector2i] = []
				var drained := [{"undead": monster.def.undead, "damage": dealt}]
				var standing: Dictionary = DungeonMap.occupied.duplicate()
				if spell.drain_share > 0.0:
					_fx(spell.effect, struck)
					for cell in _chain(monster, spell, damage, m.hero_index, int(perk_value(m, "drain_second"))):  # Shared cup.
						drained.append({"undead": standing[cell].def.undead, "damage": maxi(1, ceili(damage * spell.chain_percent / 100.0 - 0.001))})
						_fx(spell.effect, cell)
				elif spell.chain_targets > 0:
					leaps = _chain(monster, spell, damage, m.hero_index, int(perk_value(m, "chain_more")))
					var path: Array[Vector2i] = [struck]
					path.append_array(leaps)
					get_tree().call_group("spell_effects", "lightning", player.cell, path)
				else:
					_fx(spell.effect, monster.cell)
				text = "%s casts %s: it hits the %s for %d!" % [who, spell.display_name, monster.def.display_name, dealt]
				if monster.hp <= 0:
					text += " It dies!"
				if drained.size() > 1:
					text += " It takes from another too."
				if spell.drain_share > 0.0:
					text += _drain_back(m, spell, drained)
					_banter.call_deferred("life_drain", m)  # (After the cast's own line.)
				if caught > 0:
					text += " %d more %s caught in the blast." % [caught, "is" if caught == 1 else "are"]
				if opened > 0:
					text += " The blast breaks open the wall!"
				if not leaps.is_empty():
					text += " It leaps to %d more." % leaps.size()
		SpellDef.Target.HERO:
			var t := member(target_slot)
			if t == null or not t.is_alive():
				_say("%s is beyond help." % t.name() if t else "No one to target.")
				return false
			if spell.heal_max > 0:
				if t.hp >= stats(t).max_hp:
					_say("%s is already healthy." % t.name())
					return false
				var more: int = spell.heal_per_level * (m.level - 1) + stats(m).heal_bonus  # Wisdom
				var power := Quality.scale(spell.heal_min + more, spell.heal_max + more, _casting_from)  # The holy symbol.
				var amount: int = maxi(1, CombatRules.roll_damage(power.x, power.y))
				amount = ceili(amount * (1.0 + perk_value(m, "heal_more")) - 0.001)  # Firm hand: half as much again.
				var healed := heal(t, amount, "spell")
				text = "%s casts %s on %s (+%d HP)." % [who, spell.display_name, t.name(), healed]
				if spell.heal_per_level > 0:
					text = "%s lays hands on %s (+%d HP)." % [who, "the wound" if t == m else t.name(), healed]
					_banter.call_deferred("lay_on_hands", m, null, {"target": t.class_id(), "on_self": t == m})
				var second := perk_value(m, "heal_second")
				if second > 0.0 and spell.holy:  # The Blessed Censer: the most hurt of the others.
					var also: Member = null
					for other in members:
						if other != t and other.is_alive() and not other.def.no_holy_healing and other.hp < stats(other).max_hp:
							if also == null or float(other.hp) / stats(other).max_hp < float(also.hp) / stats(also).max_hp:
								also = other
					if also != null:
						text += " The smoke finds %s (+%d)." % [also.name(), heal(also, ceili(amount * second - 0.001), "spell")]
				var share := perk_value(m, "heal_share")  # Shared grace: everyone else gets a little of it.
				if share > 0.0:
					var others := 0
					for other in members:
						if other != t and other.is_alive() and not (spell.holy and other.def.no_holy_healing):
							others += heal(other, ceili(amount * share - 0.001), "spell")
					if others > 0:
						text += " The others feel it too."
			if spell.duration > 0.0:
				if spell.uses_corpse:  # Bone Armour (Marrow makes it last).
					_corpses().take(player.cell + player.DIRS[player.facing])
					_add_buff(t, spell, perk_value(m, "bone_longer"))
					_banter.call_deferred("bone_armour", m, null, {"target": t.class_id()})
				else:
					_add_buff(t, spell, perk_value(m, "buff_longer"))
				text = "%s casts %s on %s." % [who, spell.display_name, t.name()]
		SpellDef.Target.PARTY:
			if spell.light_seconds > 0.0:  # Holy Light: a light from the party, and the undead keep back.
				start_holy_light(spell.light, spell.light_seconds * (1.0 + perk_value(m, "holy_light_longer")))  # Lantern bearer.
				text = "%s casts %s. The dark draws back." % [who, spell.display_name]
			else:
				for other in members:
					if other.is_alive() and not (spell.holy and other.def.no_holy_healing):  # (It passes the Necromancer by.)
						_add_buff(other, spell, perk_value(m, "buff_longer"))
				text = "%s casts %s." % [who, spell.display_name]
	if spell.pocket_seconds > 0.0:  # Bless: a pocket where flames live, if the party stands in (or beside) a curse zone.
		get_tree().call_group("curse_zones", "open_pocket", player.cell, spell.pocket_seconds)
		if DungeonMap.curse_zone_at(player.cell) != "":
			text += " The air steadies."
	if spell.purifies_corruption and m.def.magic == ItemDef.Magic.DIVINE:
		text += _bless_corruption(m)
	_spend_mana(m, spell)
	m.free_spell = surged
	if surged:
		text += " The next spell comes free."
	_start_cooldown(m, 1.0 - perk_value(m, "cast_faster"))  # Quick prayer.
	_start_recast(m, spell)
	text += _turn_undead(m)
	if spell.sound != "":
		_cue(spell.sound)
	if spell.effect in ["heal", "bless", "shield", "bone_armour", "lay_on_hands"]:  # Played over the portraits that got it (party_hud), not out in the dungeon where it looks aimed at the monster.
		var slots := []
		if spell.target == SpellDef.Target.HERO:
			slots.append(target_slot)
		else:
			for other in members:
				if other.is_alive() and not (spell.holy and other.def.no_holy_healing):
					slots.append(other.slot)
		buff_cast.emit(slots, spell.effect)
	elif spell.target != SpellDef.Target.AHEAD:
		_fx(spell.effect)
	var focus = m.hands[hand] if hand != ABILITY_HAND else null
	if spell.light_seconds > 0.0:
		get_tree().call_group("spell_effects", "holy_pulse")  # STAND-IN look: the holy pulse, until Holy Light has its own PixelLab effect.
	if focus != null and focus.def.magic == ItemDef.Magic.DIVINE and spell.effect in ["heal", "bless"]:
		get_tree().call_group("spell_effects", "holy_pulse")  # The one pure warm light in a cursed land.
		holy_cast.emit(slot, hand, spell)
	_say_hit(text, m, null, spell_crit)
	return true


## Cast a status spell (SpellDef.applies_status: Hold Monster) at the monster within the spell's reach. Whether it lands, and for
## how long, is Monster.try_status (the tier table, data/tiers.tres). Returns the log line, or "" when it can't take effect
## (nothing there, or an immune monster), which costs nothing. A resisted cast is still a cast: the mana, the cooldown and the
## recast wait are spent. The cast starts a fight either way.
func _cast_status(m: Member, spell: Resource) -> String:
	var status: Resource = spell.applies_status
	var target = _monster_in_reach(spell.reach)
	if target == null:
		_say("There is nothing to target.")
		return ""
	var monster_name: String = str(target.def.display_name).to_lower()
	var odds: Dictionary = MonsterTiers.get_config().odds(status.id, target.def)
	if odds.immune:
		_say((odds.message if odds.message != "" else status.immune_message).replace("{monster}", monster_name))
		return ""
	fight.blow()
	var opener := "%s casts %s. " % [m.name(), spell.display_name]
	var result: Dictionary = target.try_status(status, spell.status_seconds * (1.0 + perk_value(m, "status_longer")), m.hero_index)  # Long hold.
	if result.outcome == "resisted":
		_banter("status_resisted", m, null, {"status": status.id, "monster": target.def.display_name})
		return opener + status.resist_message.replace("{monster}", monster_name)
	var text := opener + "The %s is %s." % [monster_name, str(status.display_name).to_lower()]
	if result.message != "":
		text += " " + str(result.message).replace("{monster}", monster_name)  # A special case's own line (the slime wobbling free).
	return text


## Cast a status spell on EVERY monster in sight (SpellDef.status_radius: Polymorph All, which turns them into chickens). filter()
## picks who it can touch: alive, not a boss, within status_radius tiles (diagonals count one) with a clear line from the party.
## map() then tries the status on each and builds the cast's record: the monster itself (it stays the same monster under the
## chicken, so its HP, tile and save are untouched and killing the chicken kills it), the tile it stood on and its HP as a
## percentage. When the time runs out the monster's own status clock gives it back (Monster._tick_statuses). Nothing to touch:
## nothing spent; touched but all resisted: the mana is spent, as for Hold Monster.
func _cast_status_all(m: Member, spell: Resource) -> String:
	var status: Resource = spell.applies_status
	var reach: int = spell.status_radius
	var targets := get_tree().get_nodes_in_group("monsters").filter(func(mon):
		var d: Vector2i = mon.cell - player.cell
		return is_instance_valid(mon) and not mon.dying and not mon.def.boss \
				and maxi(absi(d.x), absi(d.y)) <= reach and DungeonMap.has_line_of_sight(player.cell, mon.cell) \
				and not MonsterTiers.get_config().odds(status.id, mon.def).immune)
	if targets.is_empty():
		_say("There is nothing to target.")
		return ""
	fight.blow()
	last_polymorph = targets.map(func(mon):
		var hp_percent := roundi(100.0 * mon.hp / maxf(1.0, mon.max_hp()))
		var result: Dictionary = mon.try_status(status, spell.status_seconds, m.hero_index)
		return {"monster": mon, "cell": mon.cell, "hp_percent": hp_percent, "outcome": result.outcome})
	var changed := last_polymorph.filter(func(r): return r.outcome == "landed")
	var text := "%s casts %s. " % [m.name(), spell.display_name]
	if changed.is_empty():
		_banter("status_resisted", m, null, {"status": status.id, "monster": targets[0].def.display_name})
		return text + "Nothing changes."
	var names := changed.map(func(r): return str(r.monster.def.display_name).to_lower())
	if changed.size() == 1:
		text += "The %s turns into a chicken." % names[0]
	else:
		text += "%d monsters turn into chickens." % changed.size()
	if changed.size() < last_polymorph.size():
		text += " %d resist." % (last_polymorph.size() - changed.size())
	_banter("polymorph_cast", m, null, {"count": changed.size()})
	return text


## The first monster within `reach` tiles straight ahead (0: MISSILE_RANGE), or null; walls and closed doors stop the search.
func _monster_in_reach(reach: int) -> Node:
	if reach <= 0:
		return _first_monster_ahead()
	var dir: Vector2i = player.DIRS[player.facing]
	for i in range(1, reach + 1):
		var cell: Vector2i = player.cell + dir * i
		if _stops(cell):
			return null
		var monster = DungeonMap.occupied.get(cell)
		if monster != null and is_instance_valid(monster) and not monster.dying:
			return monster
	return null


## Start a buff, or refresh it if it's already running (buffs don't stack).
func _add_buff(m: Member, spell: Resource, longer := 0.0) -> void:  # longer: Long blessing (the caster's perk).
	var seconds: float = spell.duration * (1.0 + longer)
	for b in m.buffs:
		if b.spell == spell:
			b.left = seconds
			return
	m.buffs.append({"spell": spell, "left": seconds})


## Remove and return a key from the first member whose backpack holds one, or null
## if the party has none. Dead members' packs count too, so a key can't end up
## stranded on a corpse with the door still locked. (Keys can only live in a
## backpack: hand and armour slots refuse them.)
func take_key() -> Resource:
	for m in members:
		for i in m.backpack.size():
			var stack = m.backpack[i]
			if stack != null and stack.def.type == ItemDef.Type.KEY:
				stack.count -= 1
				if stack.count <= 0:
					m.backpack[i] = null
				return stack.def
	return null


## Put a stack in a member's backpack: top up matching stacks first, then use the
## first empty cell. Returns true if all of it fit; otherwise whatever didn't fit is
## left in `stack` (its count reduced) and the backpack is as full as it can be.
func add_to_backpack(slot: int, stack: RefCounted) -> bool:
	var m := member(slot)
	for s in m.backpack:
		if s != null and s.can_stack_with(stack):
			s.merge_from(stack)
			if stack.count <= 0:
				return true
	var i: int = m.backpack.find(null)
	if i < 0:
		return false
	m.backpack[i] = stack
	return true


## A light pack (CharacterDef.pack_size, the Monk): Take all passes them by.
func light_pack(m: Member) -> bool:
	return m.def.pack_size < BACKPACK_SIZE


## Make the backpack the size the class carries. What no longer fits goes to the others' packs, then onto the floor.
func fit_pack(m: Member) -> void:
	if m.backpack.size() == m.def.pack_size:
		return
	var held := m.backpack.filter(func(s): return s != null)
	if held.size() <= m.def.pack_size:
		if m.backpack.size() > m.def.pack_size and m.backpack.slice(m.def.pack_size).any(func(s): return s != null):
			m.backpack = held  # (Something sat past the new end: close up.)
		m.backpack.resize(m.def.pack_size)
		return
	m.backpack = held.slice(0, m.def.pack_size)
	for stack in held.slice(m.def.pack_size):
		stow_in_backpack(stack)
		if stack.count > 0:
			get_tree().call_group("dungeon", "place_item", player.cell, stack)


## Who carries loot, in the order the loot pop-up lists them (loot_menu.gd): the living in party order, then the dead (their
## bodies are being dragged anyway, so their packs still take things).
func carry_order() -> Array:
	return members.filter(func(m): return m.is_alive()) + members.filter(func(m): return not m.is_alive())


## Room in a hero's backpack for this stack, as the loot pop-up shows it: "3 FREE" (free slots), "STACKS" (no free slot, but a
## matching stack there has room) or "FULL".
func pack_room_text(m: Member, stack: RefCounted) -> String:
	var free: int = m.backpack.count(null)
	if free > 0:
		return "%d FREE" % free
	if m.backpack.any(func(s): return s != null and s.can_stack_with(stack) and s.room() > 0):
		return "STACKS"
	return "FULL"


## Move as much of `stack` as fits into this hero's backpack (dead or alive): matching stacks first, then a free slot (one new
## stack; a light keeps its burn time, and is put out). Takes it out of `stack` (its count drops). Returns how many moved.
func pack_into(m: Member, stack: RefCounted) -> int:
	var moved := 0
	for s in m.backpack:
		if stack.count <= 0:
			return moved
		if s != null and s.can_stack_with(stack):
			moved += s.merge_from(stack)
	if stack.count <= 0:
		return moved
	var i: int = m.backpack.find(null)
	if i < 0:
		return moved
	m.backpack[i] = stack.copy(stack.count)
	moved += stack.count
	stack.count = 0
	return moved


## Share a pile out among the backpacks (loot pop-up "Take all"): each stack in turn tops up matching stacks first, across the
## heroes in carry_order (a light pack is passed by), then takes free slots in that order. The stacks' counts drop by what was taken. Returns a report:
## "Wren takes the dagger and 2 stale bread. Brannoc takes the bow. The war hammer won't fit."
func share_out(stacks: Array) -> String:
	var order := carry_order().filter(func(m): return not light_pack(m))
	for m in members:
		if light_pack(m) and m.is_alive():
			_banter.call_deferred("loot_refused", m)  # (After the report of who took what.)
	var taken := {}  # Member -> [labels]
	var left_over := []
	for stack in stacks:
		var item: String = stack.def.display_name.to_lower()
		for pass_free in [false, true]:
			for m in order:
				if stack.count <= 0:
					break
				var moved := 0
				if not pass_free:
					for s in m.backpack:
						if s != null and s.can_stack_with(stack) and stack.count > 0:
							moved += s.merge_from(stack)
				elif m.backpack.has(null):
					moved = pack_into(m, stack)
				if moved > 0:
					if not taken.has(m):
						taken[m] = []
					taken[m].append("the %s" % item if moved == 1 else "%d %s" % [moved, item])
		if stack.count > 0:
			left_over.append("the %s" % item)
	var parts := []
	for m in order:
		if taken.has(m):
			parts.append("%s takes %s." % [m.name(), _and_list(taken[m])])
	if not left_over.is_empty():
		var rest := _and_list(left_over)
		parts.append("%s%s won't fit." % [rest.left(1).to_upper(), rest.substr(1)])
	return " ".join(parts) if not parts.is_empty() else "Nothing fits."


func _and_list(items: Array) -> String:
	if items.size() <= 1:
		return "".join(items)
	return ", ".join(items.slice(0, items.size() - 1)) + " and " + items[-1]


## Quick slots take consumables (potions, scrolls), throwables (daggers, darts), traps and lights (torches, candles). (Swapping a light
## in from a quick slot may leave the hand's item there instead: see _swap_with_hand.)
func quick_accepts(item) -> bool:
	var stack := ItemStack.wrap(item)
	return stack != null and (stack.def.type in [ItemDef.Type.CONSUMABLE, ItemDef.Type.TRAP, ItemDef.Type.LIGHT] or stack.def.can_throw())


## Put an item stack (or an ItemDef, or null to empty it) in a quick slot, replacing
## what's there. Returns false, changing nothing, if the slot doesn't exist or the
## item isn't something a quick slot takes (see quick_accepts).
## The stacks of the same item as `like` that a hero carries in the backpack and the quick slots (a stack that can merge with it: `like` itself
## counts), as [{"where": "pack"|"quick", "index": i, "stack": ItemStack}] in that order.
func matching_stacks(slot: int, like: RefCounted) -> Array:
	var out := []
	var m := member(slot)
	if m == null or like == null:
		return out
	for i in m.backpack.size():
		if m.backpack[i] != null and m.backpack[i].can_stack_with(like):
			out.append({"where": "pack", "index": i, "stack": m.backpack[i]})
	for i in m.quick.size():
		if m.quick[i] != null and m.quick[i].can_stack_with(like):
			out.append({"where": "quick", "index": i, "stack": m.quick[i]})
	return out


## COMBINE: merge every stack of the same item as `like` in this hero's backpack and quick slots into as few as possible (each filled up to the
## item's stack limit, the earlier ones first); the emptied cells are cleared. Returns how many stacks that freed.
func combine_stacks(slot: int, like: RefCounted) -> int:
	var found := matching_stacks(slot, like)
	var m := member(slot)
	var freed := 0
	for i in found.size():
		var into: RefCounted = found[i].stack
		for j in range(found.size() - 1, i, -1):
			var from: RefCounted = found[j].stack
			if from.count > 0 and into.room() > 0:
				into.merge_from(from)
	for e in found:
		if e.stack.count <= 0:
			freed += 1
			if e.where == "pack":
				m.backpack[e.index] = null
			else:
				set_quick(slot, e.index, null)
		elif e.where == "quick":
			quick_changed.emit(slot)
	return freed


func set_quick(slot: int, index: int, item) -> bool:
	var m := member(slot)
	if m == null or index < 0 or index >= QUICK_SLOTS:
		return false
	if item != null and not quick_accepts(item):
		return false
	m.quick[index] = ItemStack.wrap(item)
	quick_changed.emit(slot)
	return true


## Click a quick slot while holding an item on the cursor: put it in (it must be
## something quick slots take), top up a matching stack, or swap with what's there (the old
## item goes onto the cursor). Returns "" on success, or why it wasn't done.
func place_in_quick(slot: int, index: int, cursor: Node) -> String:
	var m := member(slot)
	if m == null or index < 0 or index >= QUICK_SLOTS:
		return ""
	if not m.is_alive():
		return "%s is dead." % m.name()
	if m.shape != null:
		return paws_text(m)
	var held: RefCounted = cursor.held
	var here = m.quick[index]
	if here != null and here.def.holds_ammo == held.def:  # Arrows onto a quiver: fill it.
		if here.load_from(held) == 0:
			return "The quiver is full."
		if held.count <= 0:
			cursor.release()
		else:
			cursor.refresh()
		quick_changed.emit(slot)
		return ""
	if here != null and here.can_fuse(held):  # A torch onto a torch: one torch, burning longer.
		_say(here.fuse(held))
		cursor.release()
		quick_changed.emit(slot)
		return ""
	if not quick_accepts(held):
		return "The %s can't go in a quick slot." % held.def.display_name
	if here != null and here.can_stack_with(held) and here.room() > 0:
		merge_quick(slot, index, held)  # The overflow stays on the cursor.
		if held.count <= 0:
			cursor.release()
		else:
			cursor.refresh()
		return ""
	set_quick(slot, index, cursor.release())
	if here != null:
		cursor.hold(here)
	return ""


## Why a hand can't take this stack, or "": the right kind of item, and one at a time
## except a stack of a throwable (darts), so they can be thrown one after another.
func hand_refusal(stack: RefCounted) -> String:
	if not ItemDef.allowed_in_hand(stack.def.type):
		return "The %s doesn't go there." % stack.def.display_name
	if stack.count > 1 and not stack.def.can_throw():
		return "Only one at a time goes there."
	return ""


# --------------------------------------------------------------------------
# Equipping from the cursor or the floor
# --------------------------------------------------------------------------

## Can this hero wear or wield the item (ItemDef.cant_use lists the classes that can't)?
## A spellbook or holy symbol (a FOCUS) only goes in the hand of a hero who casts that kind of magic (CharacterDef.magic): the Fighter
## and the Thief can carry one in a backpack, never hold it.
func can_equip(m: Member, def: Resource) -> bool:
	if m.shape != null and (is_worn(def) or def.type in [ItemDef.Type.WEAPON, ItemDef.Type.SHIELD]):
		return false
	if def.type == ItemDef.Type.FOCUS and def.magic != m.def.magic:
		return false
	if m.def.no_weapons and def.type == ItemDef.Type.WEAPON:
		return false
	if m.def.no_armour and (def.type in [ItemDef.Type.ARMOUR, ItemDef.Type.SHIELD] or (is_worn(def) and def.defence_bonus > 0)):
		return false  # (A hood is only cloth, a ring only a ring.)
	return not (m.class_id() in def.cant_use)


## The line when a hero will not use such a thing on themselves (CharacterDef.refuses).
func refusal_text(m: Member, def: Resource) -> String:
	return "%s won't %s the %s." % [m.name(), "drink" if def.use_kind() == "potion" else "read", def.display_name.to_lower()]


## Why this hero can't hold or wear it (class rules only, dead or alive), or "".
func class_refusal(m: Member, def: Resource) -> String:
	if can_equip(m, def):
		return ""
	if m.shape != null:
		return paws_text(m)
	if def.type == ItemDef.Type.FOCUS:
		return "%s can't make use of the %s." % [m.name(), def.display_name.to_lower()]
	return "%s can't %s that." % [m.name(), "wear" if is_worn(def) else "use"]


## Worn on the body or the head, not held.
func is_worn(def: Resource) -> bool:
	return ItemDef.body_place(def.type) != ""


## Everything this hero wears, empty places too: armour, head, then the rest. Anything that walks what a hero wears must use this.
func body_gear(m: Member) -> Array:
	return [m.armour, m.head] + m.worn.values()


## The place on this hero `def` would go: a ring goes on the first bare finger, else the first.
func worn_place(m: Member, def: Resource) -> String:
	var place := ItemDef.body_place(def.type)
	return ("ring_1" if m.worn.ring_0 != null and m.worn.ring_1 == null else "ring_0") if place == "ring" else place


func worn_at(m: Member, place: String) -> RefCounted:
	return m.armour if place == "armour" else m.head if place == "head" else m.worn[place]


func wear_at(m: Member, place: String, stack: RefCounted) -> void:
	match place:
		"armour": m.armour = stack
		"head": m.head = stack
		_: m.worn[place] = stack


## What this hero wears where `def` would go, or null.
func worn_there(m: Member, def: Resource) -> RefCounted:
	return worn_at(m, worn_place(m, def))


func _wear(m: Member, def: Resource, stack: RefCounted) -> void:
	wear_at(m, worn_place(m, def), stack)


## Armour, weapons, books, symbols and charms can be equipped straight from the cursor (keys and the rest cannot).
func is_equippable(def: Resource) -> bool:
	return is_worn(def) or def.type in [ItemDef.Type.WEAPON, ItemDef.Type.FOCUS, ItemDef.Type.CHARM, ItemDef.Type.INSTRUMENT, ItemDef.Type.TALISMAN]


## What equipping `def` would change for this hero: {"kind": "defence" or "damage", "delta": whole for defence, in halves for damage,
## "blocked": bool, "dead": bool}. Armour is judged by defence; the rest by average damage (a holy symbol's by its healing) against what is
## in the hand it would go to, with this hero's scores, level and the item's quality counted.
func equip_change(m: Member, def: Resource) -> Dictionary:
	var out := {"kind": "defence", "delta": 0, "blocked": not can_equip(m, def), "dead": not m.is_alive()}
	if is_worn(def):
		var on := worn_there(m, def)
		out.delta = def.defence_bonus - (on.def.defence_bonus if on != null else 0)
		return out
	out.kind = "damage"
	if out.blocked:
		return out
	var there = m.hands[_equip_hand(m, def)]
	out.delta = _average_with(m, def) - _average_with(m, there.def if there != null else null, def)
	return out


## The hand Shift+click fills: the one with the same kind of thing for a book, symbol or charm, else an empty one; a weapon's is the main hand.
func _equip_hand(m: Member, def: Resource) -> int:
	if def.type == ItemDef.Type.WEAPON:
		return 0
	for h in m.hands.size():
		if m.hands[h] != null and m.hands[h].def.type == def.type:
			return h
	return maxi(0, m.hands.find(null))


## The average blow, shot or throw of this hero with `def` (null: bare hands); for a book or symbol the average of its first spell that
## hurts or heals, for a charm of what it strengthens. `beside`: the thing it is compared with, when what is in the hand now is another kind.
func _average_with(m: Member, def: Resource, beside: Resource = null) -> float:
	var kind: Resource = beside if beside != null else def
	var s := HeroStats.new()
	s.take(m.base)
	s.apply_scores(m.def)
	var low := 0
	var high := 0
	if kind != null and kind.type in [ItemDef.Type.FOCUS, ItemDef.Type.CHARM]:
		if kind.type == ItemDef.Type.FOCUS and (def == null or def.type != kind.type):
			return 0.0  # Nothing to cast from.
		for spell in kind.spell_list() if kind.type == ItemDef.Type.FOCUS else m.def.abilities:
			if spell.damage_max > 0:
				low = spell.damage_min + s.spell_damage_bonus
				high = spell.damage_max + s.spell_damage_bonus
			elif maxi(spell.heal_max, spell.poultice_heal) > 0:
				low = maxi(spell.heal_min, spell.poultice_heal) + s.heal_bonus
				high = maxi(spell.heal_max, spell.poultice_heal) + s.heal_bonus
			if high > 0:
				break
		if high == 0:  # A Monk's fists.
			s.add_melee_bonus()
			var harder := int(def.gives.get("fist_damage", 0)) if def != null else 0  # Hand wraps.
			low = s.damage_min + harder
			high = s.damage_max + harder
		if def != null and def.type != kind.type:
			def = null  # (What is there now does nothing for this.)
	elif def != null and def.type in [ItemDef.Type.TALISMAN, ItemDef.Type.SHIELD]:
		return 0.0  # (It does no damage: what it gives is in its tooltip.)
	elif kind != null and kind.type == ItemDef.Type.INSTRUMENT:
		var strum := strum_damage(m, def) if def != null and def.type == kind.type else Vector2i.ZERO
		return (strum.x + strum.y) / 2.0
	elif def != null and def.ammo != null:
		var shot := shot_damage(m, def)
		return (shot.x + shot.y) / 2.0
	else:
		if def != null and def.damage_max > 0:
			s.damage_min = def.damage_min
			s.damage_max = def.damage_max
		elif def != null and def.throw_damage_max > 0:
			s.damage_min = def.throw_damage_min
			s.damage_max = def.throw_damage_max
		else:
			def = null  # A bare hand, whatever else is in it.
		s.add_melee_bonus()
		low = s.damage_min
		high = s.damage_max
	var out := Quality.scale(low, high, def)
	return (out.x + out.y) / 2.0


## The class message when a hero can't use the item, or "".
func equip_refusal(m: Member, def: Resource) -> String:
	if not m.is_alive():
		return "%s is dead." % m.name()
	return class_refusal(m, def)


## The item on the cursor, clicked onto a hero's portrait: it goes into that hero's backpack (matching stacks first). What does not fit
## stays on the cursor. Returns {"done": bool, "message": String}. (Equipping it instead is Shift+click: equip_from_cursor.)
func stow_from_cursor(slot: int, cursor: Node) -> Dictionary:
	var m := member(slot)
	var stack: RefCounted = cursor.release()
	var item: String = stack.def.display_name.to_lower()
	if add_to_backpack(slot, stack):
		_cue("pickup")
		return {"done": true, "message": "%s stows the %s." % [m.name(), item]}
	cursor.hold(stack)  # The pack is full (or only part of a stack fitted): the rest stays in hand.
	return {"done": false, "message": "%s's backpack is full." % m.name()}


## An armour piece or weapon on the cursor, clicked onto a hero's portrait: armour goes into the armour slot, a weapon into the
## main hand. If the slot is taken the old piece goes onto the cursor. Returns {"done": bool, "message": String}.
func equip_from_cursor(slot: int, cursor: Node) -> Dictionary:
	var m := member(slot)
	var held: RefCounted = cursor.held
	var why := equip_refusal(m, held.def)
	if why != "":
		return {"done": false, "message": why}
	var name: String = m.name()
	var item: String = held.def.display_name.to_lower()
	var old: RefCounted
	if is_worn(held.def):
		old = worn_there(m, held.def)
		_wear(m, held.def, cursor.release())
	else:
		var refused := hand_refusal(held)
		if refused != "":
			return {"done": false, "message": refused}
		var hand := _equip_hand(m, held.def)
		var beside = m.hands[1 - hand]
		if held.def.two_handed and beside != null:  # What the other hand holds goes in the pack, if there is room.
			if beside.def.is_light() or not add_to_backpack(slot, beside):
				return {"done": false, "message": grip_refusal(m, hand, held.def)}
			m.hands[1 - hand] = null
		var grip := grip_refusal(m, hand, held.def)
		if grip != "":
			return {"done": false, "message": grip}
		old = m.hands[hand]
		var stay = m.hands[hand]
		if stay != null and stay.can_stack_with(held) and stay.room() > 0 and held.def.can_throw():
			stay.merge_from(held)  # Darts onto darts: top up the stack instead of swapping.
			if held.count <= 0:
				cursor.release()
			else:
				cursor.refresh()
			_cue("pickup")
			return {"done": true, "message": "%s takes up the %s." % [name, item]}
		m.hands[hand] = cursor.release()
	var text := "%s %s the %s." % [name, "puts on" if held.def.type in [ItemDef.Type.CLOAK, ItemDef.Type.AMULET, ItemDef.Type.RING] else "straps on", item] if is_worn(held.def) else "%s takes up the %s." % [name, item]
	if old != null:
		cursor.hold(old)
		text += " The %s goes onto the cursor." % old.def.display_name.to_lower()
	_cue("pickup")
	hp_changed.emit(slot)
	_banter("equip", m, held.def)
	return {"done": true, "message": text}


## Armour lying on the floor, shift-clicked: it goes on the hero who gains the most defence (never one who can't wear it, or
## whom it wouldn't help). The piece they were wearing goes into a backpack. Returns the message, or "" if nobody benefits
## (the caller then stows it in a backpack as usual).
func equip_best(stack: RefCounted) -> String:
	if not is_worn(stack.def):
		return ""
	var best: Member = null
	var best_gain := 0
	for m in members:
		var on := worn_there(m, stack.def)
		if not m.is_alive() or not can_equip(m, stack.def) or (on != null and not on.def.gives.is_empty()):
			continue  # (Nobody is talked out of a Bearskin for a point of defence.)
		var gain: int = equip_change(m, stack.def).delta
		if gain > best_gain:
			best_gain = gain
			best = m
	if best == null:
		return ""
	var old := worn_there(best, stack.def)
	if old != null:
		var leftover := ItemStack.of(old.def, old.count)
		if stow_in_backpack(leftover) == "" or leftover.count > 0:
			return ""  # Nowhere to put what they wear now: leave it alone.
	_wear(best, stack.def, ItemStack.of(stack.def, 1))
	stack.count -= 1
	hp_changed.emit(best.slot)
	_cue("pickup")
	_banter("equip", best, stack.def)
	return "%s straps on the %s." % [best.name(), stack.def.display_name.to_lower()]


## Click a hand while holding an item on the cursor: same rules as a quick slot
## (place, top up a matching stack, or swap), for a hand. Returns "" or the reason.
func place_in_hand(slot: int, hand: int, cursor: Node) -> String:
	var m := member(slot)
	if m == null or hand < 0 or hand >= HAND_SLOTS:
		return ""
	if not m.is_alive():
		return "%s is dead." % m.name()
	if m.shape != null:
		return paws_text(m)
	var held: RefCounted = cursor.held
	var quiver = m.hands[hand]
	if quiver != null and quiver.def.holds_ammo == held.def:  # Arrows onto the quiver in this hand: fill it.
		if quiver.load_from(held) == 0:
			return "The quiver is full."
		if held.count <= 0:
			cursor.release()
		else:
			cursor.refresh()
		return ""
	if m.hands[hand] != null and m.hands[hand].can_fuse(held):  # A torch onto the torch in this hand.
		_say(m.hands[hand].fuse(held))
		cursor.release()
		return ""
	var why := hand_refusal(held)
	if why == "":
		why = class_refusal(m, held.def)  # A spellbook won't go in the Fighter's hand.
	if why == "":
		why = grip_refusal(m, hand, held.def)
	if why != "":
		return why
	var here = m.hands[hand]
	if here != null and here.can_stack_with(held) and here.room() > 0 and held.def.can_throw():
		here.merge_from(held)
		if held.count <= 0:
			cursor.release()
		else:
			cursor.refresh()
		return ""
	m.hands[hand] = cursor.release()
	if here != null:
		cursor.hold(here)
	return ""


## A thrown item was picked up off the floor: send it home if it can go. It returns to
## the slot (hand or quick) it was thrown from if that slot is empty, or holds the same
## stack with room for all of it, and the hero is alive. Returns the message to show, or ""
## if it can't go home (the caller puts it on the cursor instead).
func return_to_origin(stack: RefCounted) -> String:
	var o: Dictionary = stack.origin
	if o.is_empty():
		return ""
	var m: Member = null
	for candidate in members:
		if candidate.hero_index == o.hero:
			m = candidate
	if m == null or not m.is_alive():
		return ""
	var slots: Array = m.hands if o.where == "hand" else m.quick
	var here = slots[o.index]
	if o.where == "hand" and grip_refusal(m, o.index, stack.def) != "":
		return ""  # (They have taken up something that needs both hands since.)
	if here == null:
		slots[o.index] = stack
	elif here.can_stack_with(stack) and here.room() >= stack.count:
		here.merge_from(stack)
	else:
		return ""
	stack.origin = {}
	if o.where == "quick":
		quick_changed.emit(m.slot)
	return "%s takes back the %s." % [m.name(), stack.def.display_name.to_lower()]


## Shift-click on a floor item: send as much of the stack as fits to the first free
## matching quick slot in party order (an empty one, or one holding the same item with
## room), then to the first living hero's backpack with room. Moves items out of `stack`
## (its count drops) and returns the message, or "" if nothing fit.
func stow(stack: RefCounted) -> String:
	var message := ""
	var item_name: String = stack.def.display_name.to_lower()
	if quick_accepts(stack):
		for m in members:
			if not m.is_alive():
				continue
			for i in QUICK_SLOTS:
				if stack.count <= 0:
					break
				var here = m.quick[i]
				var moved := 0
				if here == null:
					m.quick[i] = stack.copy(stack.count)
					moved = stack.count
					stack.count = 0
				elif here.can_stack_with(stack) and here.room() > 0:
					moved = here.merge_from(stack)
				if moved > 0:
					quick_changed.emit(m.slot)
					if message == "":
						message = "%s readies the %s." % [m.name(), item_name]
	if stack.count > 0:
		var packed := stow_in_backpack(stack)
		if message == "":
			message = packed
	return message


## Put as much of the stack as fits into the first living hero's backpack with room (party order),
## then the next. What does not fit stays in `stack` (its count reduced). Returns "Fighter stows the key."
## if anything went in, else "". Used by a plain pick-up of a key (it goes straight to a pack, never the
## cursor, unless every pack is full) and by the backpack half of stow().
func stow_in_backpack(stack: RefCounted) -> String:
	var message := ""
	var item_name: String = stack.def.display_name.to_lower()
	for m in members.filter(func(o): return not light_pack(o)) + members.filter(light_pack):  # A light pack last.
		if not m.is_alive() or stack.count <= 0:
			continue
		var before: int = stack.count
		var copy: RefCounted = stack.copy(stack.count)
		if add_to_backpack(m.slot, copy):
			stack.count = 0
		else:
			stack.count = copy.count  # Whatever didn't fit (it may have topped up stacks).
		if stack.count < before and message == "":
			message = "%s stows the %s." % [m.name(), item_name]
	return message


## Top up the stack in a quick slot from `stack` (same stackable item), moving as many
## as fit out of it. Returns how many moved.
func merge_quick(slot: int, index: int, stack: RefCounted) -> int:
	var m := member(slot)
	if m == null or m.quick[index] == null:
		return 0
	var moved: int = m.quick[index].merge_from(stack)
	if moved > 0:
		quick_changed.emit(slot)
	return moved


## Use the item in a member's quick slot, right now. A throwable is thrown at the monster
## ahead (one from the stack; it uses the hero's action cooldown, not the slot's). A potion heals
## them; a scroll casts at the monster ahead (both via use_item). If it was used it
## is spent and the slot starts a cooldown; if it couldn't be (full health, nothing
## to target) nothing is spent and there is no cooldown. Nothing happens for an empty
## slot, a dead member, or a slot that is still cooling down. Returns use_item's
## {used, message, close} dictionary (used is false when nothing happened).
func use_quick(slot: int, index: int) -> Dictionary:
	var nothing := {"used": false, "message": "", "close": false}
	var m := member(slot)
	if m == null or index < 0 or index >= QUICK_SLOTS:
		return nothing
	var stack = m.quick[index]
	if stack == null or not m.is_alive() or m.quick_cooldown[index] > 0.0:
		return nothing
	if is_pinned(m):
		_say(seized_text(m))
		return nothing
	if m.shape != null:
		_say(paws_text(m))
		return nothing
	if stack.def.holds_ammo != null:  # A quiver: nothing to use; it says what it holds.
		_say(quiver_text(m, stack))
		return nothing
	if stack.def.is_light() or not quick_accepts(stack):  # A light, or what a light swapped out of the hand: swap back.
		return {"used": _swap_with_hand(m, index), "message": "", "close": false}
	if stack.def.can_throw():
		if not can_equip(m, stack.def):  # (The Monk throws no daggers.)
			_say(class_refusal(m, stack.def))
			return nothing
		if m.cooldown_left > 0.0:
			return nothing
		return {"used": _do_throw(m, {"where": "quick", "index": index}), "message": "", "close": false}
	if stack.def.type == ItemDef.Type.TRAP:
		if m.cooldown_left > 0.0:
			return nothing
		return {"used": _set_trap(m, {"where": "quick", "index": index}), "message": "", "close": false}
	if stack.def.use_kind() in m.def.refuses:
		_say(refusal_text(m, stack.def))
		_banter("item_refused", m, null, {"kind": stack.def.use_kind()})
		return nothing
	if stack.def.revive_percent > 0:  # Pick who to raise: the HUD enters target mode and calls revive_from_quick.
		if fallen().is_empty():
			_say("The scroll needs the fallen.")
		else:
			revive_requested.emit(slot, index)
		return nothing
	var result := use_item(slot, stack.def)
	if result.used:
		stack.count -= 1  # Uses one item from the stack.
		if stack.count <= 0:
			m.quick[index] = null
		m.quick_cooldown[index] = QUICK_COOLDOWN
		quick_changed.emit(slot)
	if result.message != "":
		_say(result.message)
	return result


## A light in a quick slot, clicked: it goes into a hand (_light_hand), lit, and whatever that hand held takes its place
## in the quick slot, so the next click swaps them back (the shield in, the light out and put out, keeping its time). From a stack of
## several (two candles) one is taken and the hand's item goes into the backpack instead. Returns whether anything moved.
func _swap_with_hand(m: Member, index: int) -> bool:
	var stack: RefCounted = m.quick[index]
	var hand := _light_hand(m)
	var grip := grip_refusal(m, hand, stack.def)
	if grip != "":
		_say(grip)
		return false
	var old = m.hands[hand]
	if stack.count > 1:
		if old != null:
			if not add_to_backpack(m.slot, old):
				_say("%s's backpack is full." % m.name())
				return false
		m.hands[hand] = stack.take_one()
	else:
		m.quick[index] = old
		m.hands[hand] = stack
	var new_item: String = m.hands[hand].def.display_name.to_lower()
	if old != null and old.def.is_light():
		_say("%s puts out the %s and takes up the %s." % [m.name(), old.def.display_name.to_lower(), new_item])
	elif m.hands[hand].def.is_light():
		_say("%s lights the %s." % [m.name(), new_item])
	else:
		_say("%s takes up the %s." % [m.name(), new_item])
	quick_changed.emit(m.slot)
	hp_changed.emit(m.slot)
	_cue("pickup")
	return true


## Which hand a light from a quick slot goes into: the one already holding a light (they swap), else an empty one, else LIGHT_HAND
## (the second hand, so a weapon in the first stays put).
func _light_hand(m: Member) -> int:
	for h in HAND_SLOTS:
		if m.hands[h] != null and m.hands[h].def.is_light():
			return h
	if m.hands[LIGHT_HAND] == null:
		return LIGHT_HAND
	for h in HAND_SLOTS:
		if m.hands[h] == null:
			return h
	return LIGHT_HAND


# --------------------------------------------------------------------------
# Light: torches and candles held in a hand (rules in docs/combat_design.md "Light and darkness")
# --------------------------------------------------------------------------

## The lit lights: every light in a living hero's hand (a dead hero's light goes out with them), but not one a curse zone has put out.
func held_lights() -> Array:
	var out := []
	if holy_light_left > 0.0 and holy_light_stack != null:
		out.append(holy_light_stack)  # Holy Light shines like a torch, and no curse puts it out (its ItemDef is curse_proof).
	for m in members:
		if m.is_alive():
			for stack in m.held():
				if stack != null and stack.def.is_light() and not snuffed(stack):
					out.append(stack)
			if _blade_burns(m):  # The Spellsword's fire: a small light of its own.
				if _blade_light == null:
					_blade_light = ItemStack.of(load(BLADE_GLOW), 1)
				out.append(_blade_light)
	return out


var _blade_light: RefCounted = null


## Holy Light: `light` shines from the party for `seconds` (recasting refreshes it) and the undead keep off its side.
func start_holy_light(light: Resource, seconds: float, quiet := false) -> void:
	holy_light_left = seconds
	holy_light_stack = ItemStack.of(light, 1)
	holy_light_stack.burn_left = seconds
	DungeonMap.holy_light = true
	if not quiet:
		_check_light_level()
	else:
		sync_light_level()


func end_holy_light(quiet := false) -> void:
	var was := holy_light_left > 0.0 or DungeonMap.holy_light
	holy_light_left = 0.0
	holy_light_stack = null
	DungeonMap.holy_light = false
	if quiet:
		sync_light_level()
	elif was:
		_say("The holy light fades.")
		_check_light_level()


## Is this held light out because the party stands in a curse zone (curse_zones.gd sets flames_out once the sputter is over)? A light with
## ItemDef.curse_proof (the Unquenchable) is never put out.
func snuffed(stack: RefCounted) -> bool:
	return flames_out and not stack.def.curse_proof


## Does a living hero hold a flame a curse zone could put out (a light in a hand that is not curse_proof)?
func carries_flame() -> bool:
	for m in members:
		if m.is_alive() and m.held().any(func(s): return s != null and s.def.is_light() and not s.def.curse_proof):
			return true
	return false


## The curse zone has put the party's held flames out (true) or they burn again (false). Light level changes are news.
func set_flames_out(out: bool) -> void:
	if flames_out == out:
		return
	flames_out = out
	_check_light_level()


## The brightest light held (an ItemStack), or null in the dark: what the party's light shines with (party_light.gd).
func brightest_light():
	var best = null
	for stack in held_lights():
		if best == null or stack.def.light_energy > best.def.light_energy:
			best = stack
	return best


## How much light the party holds: 0 in the dark, else the brightest light's energy, plus LightConfig.extra_light_bonus of it for
## each other light held, at most extra_light_cap in all (two torches are a little brighter than one, never twice as bright).
func light_level() -> float:
	var lights := held_lights()
	var best = brightest_light()
	if best == null:
		return 0.0
	var c: Resource = LightConfig.get_config()
	var bonus: float = minf(c.extra_light_cap, c.extra_light_bonus * (lights.size() - 1))
	return snappedf(best.def.light_energy * (1.0 + bonus), 0.01)


## Does any light reach the party's tile beyond the ambient: the party's own light, a wall torch, a flame on the floor, a spell's glow
## (every OmniLight3D in the group "sprite_lights" with a clear line to the tile, whose share there is at least LightConfig.dark_light_min)?
## A party with no player or no lights in the scene (a bare test) counts as lit, so nothing is penalised by accident.
func tile_is_lit() -> bool:
	if player == null or not player.is_inside_tree():
		return true
	var lights := get_tree().get_nodes_in_group("sprite_lights")
	if lights.is_empty():
		return true
	var c: Resource = LightConfig.get_config()
	var here := Vector2(player.global_position.x, player.global_position.z)
	for l in lights:
		if not (l is OmniLight3D) or not l.is_visible_in_tree() or l.light_energy <= 0.0:
			continue
		var at := Vector2(l.global_position.x, l.global_position.z)
		var d := here.distance_to(at)
		if d >= l.omni_range:
			continue
		var lc := Vector2i(roundi(at.x / DungeonMap.TILE_SIZE), roundi(at.y / DungeonMap.TILE_SIZE))
		if lc != player.cell and not DungeonMap.has_line_of_sight(lc, player.cell):
			continue
		if l.light_energy * pow(1.0 - d / l.omni_range, l.omni_attenuation) >= c.dark_light_min:
			return true
	return false


## The to-hit penalty for a weapon attack by the party right now, in percentage points: LightConfig.dark_hit_penalty in the dark, else 0. Weapons only
## (swings, throws, shots): spells and monsters never call it.
func dark_penalty(m: Member = null) -> int:
	if m != null and (perk_value(m, "dark_ok") > 0.0 or (m.shape != null and m.shape.shape_sees_dark)):  # Shadow, or a wolf: the dark is no trouble to her.
		return 0
	if tile_is_lit():
		return 0
	return maxi(0, int(LightConfig.get_config().dark_hit_penalty) - (int(perk_value(m, "dark_aim")) if m != null else 0))  # (A hood helps.)


## The perk side of one weapon attack (a swing, a throw or a shot), so the three paths share it: the crit chance and
## multiplier and the to-hit change. Backstab: a sure crit on a monster that has not struck yet. Shadow: +crit in the dark.
## Brutal: a bigger crit. Dead eye: throws and shots aim better (`ranged`). Every cap still holds.
func _attack_mods(m: Member, target: Node, weapon: Resource, helpless: bool, ranged: bool) -> Dictionary:
	var edge: Resource = weapon if weapon != null else _blow_charm(m)  # (A Keen charm sharpens fists and claws.)
	var crit := CombatRules.crit_chance(stats(m), edge, 0, helpless)
	var cap := CombatRules.crit_cap(edge, helpless)
	if perk_value(m, "dark_crit") > 0.0 and not tile_is_lit():
		crit = maxi(crit, mini(crit + int(perk_value(m, "dark_crit")), cap))
	if finale_left > 0.0:  # Finale.
		crit = maxi(crit, mini(crit + finale_crit, cap))
	if perk_value(m, "slowed_crit") > 0.0 and target.has_status("slowed"):  # Black ice.
		crit = maxi(crit, mini(crit + int(perk_value(m, "slowed_crit")), cap))
	if m.shape != null and m.shape.shape == "wolf" and perk_value(m, "wolf_crit") > 0.0:  # Long teeth.
		crit = maxi(crit, mini(crit + int(perk_value(m, "wolf_crit")), cap))
	if perk_value(m, "backstab") > 0.0 and int(target.get("blows_struck")) == 0:
		crit = 100  # (Only a landed blow can crit: the hit roll is untouched.)
	var mult := minf(CombatRules.CRIT_MULT + perk_value(m, "crit_mult"), CombatRules.CRIT_MULT_CAP)
	var hit := stats(m).hit_bonus - dark_penalty(m) + (int(perk_value(m, "ranged_hit")) if ranged else 0) + _chorus_hit() + (int(perk_value(m, "vow_hit")) if not m.vow_broken else 0)  # Clear conscience.
	return {"crit": crit, "mult": mult, "hit": hit}


## Take the light as it is now without any news (a new run, a loaded save).
func sync_light_level() -> void:
	_light_level = light_level()
	for m in members:
		m.had_light = _holds_light(m)


func _holds_light(m: Member) -> bool:
	return m.is_alive() and m.held().any(func(s): return s != null and s.def.is_light())


func _check_light_level() -> void:
	var level := light_level()
	if not is_equal_approx(level, _light_level):
		_light_level = level
		Events.send(get_tree(), "light_changed", [level])


## Burn down the lights in a living hero's hands. One that burns out is gone: "{name}'s torch gutters out.", GameEvents.light_out and
## a remark. Taking one up (from anywhere) may get a remark too.
## Is the party standing beside a campfire (any of the eight tiles round it)?
func at_campfire() -> bool:
	if player == null:
		return false
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if DungeonMap.is_campfire(player.cell + Vector2i(dx, dy)):
				return true
	return false


## Back at a campfire: every torch and candle in a living hero's hand is made whole again. (One with more time than a fresh one,
## two torches bound together, keeps it.) The log says so only when there was something worth saying.
func recharge_lights() -> void:
	var told := false
	for m in members:
		if not m.is_alive():
			continue
		for stack in m.held():
			if stack == null or not stack.def.is_light() or stack.seconds_left() >= stack.def.burn_seconds:
				continue
			told = told or stack.def.burn_seconds - stack.seconds_left() > 5.0
			stack.burn_left = -1.0  # As good as new.
	if told:
		_say("The campfire renews your lights.")


func _tick_lights(m: Member, delta: float) -> void:
	if not m.is_alive():
		m.had_light = false
		return
	if m.shape != null:  # Put away while she has paws: out, and keeping its time.
		return
	var light: Resource = null
	for h in HAND_SLOTS:
		var stack = m.hands[h]
		if stack == null or not stack.def.is_light():
			continue
		if snuffed(stack):  # Out in a curse zone: no light, no burning, and it still counts as held (no fresh "taken up" remark after).
			light = stack.def
			continue
		if stack.def.everlasting:
			light = stack.def
			continue
		stack.burn_left = stack.seconds_left() - delta
		if stack.burn_left > 0.0:
			light = stack.def
			continue
		m.hands[h] = null  # The stub is gone.
		_say("%s's %s gutters out." % [m.name(), stack.def.display_name.to_lower()])
		Events.send(get_tree(), "light_out", [m.hero_index])
		_banter("light_out", m, stack.def, {"item": stack.def.display_name.to_lower()})
	if light != null and not m.had_light:
		_banter("light_taken", m, light, {"item": light.display_name.to_lower()})
	m.had_light = light != null


## Use a consumable on behalf of a member. Returns {used: bool, message: String,
## close: bool}: `used` means it was spent (the caller removes it from the slot),
## `close` means the inventory screen should close so the result can be seen.
## A potion heals the member holding it; a scroll casts at the monster ahead.
func use_item(slot: int, def: Resource) -> Dictionary:
	var m := member(slot)
	if m == null or def == null or def.type != ItemDef.Type.CONSUMABLE:
		return {"used": false, "message": "", "close": false}
	if def.makes_camp:  # Makes camp for the whole party, so it needs no living user and no target.
		return _bedroll(m)
	if def.opens_camp_zone:  # Takes the whole party to the safe campfire zone: no living user, no target.
		return _hearth_coal(m)
	if def.revive_percent > 0:  # A Scroll of Resurrection is read on a fallen hero's portrait, not by its holder.
		return {"used": false, "close": false, "message": "The scroll needs the fallen." if fallen().is_empty() \
				else "Click a fallen hero's portrait with it."}
	if not m.is_alive():
		return {"used": false, "message": "%s is dead." % m.name(), "close": false}
	if is_pinned(m):
		return {"used": false, "message": seized_text(m), "close": false}
	if m.shape != null:
		return {"used": false, "message": paws_text(m), "close": false}
	if def.use_kind() in m.def.refuses:
		_banter("item_refused", m, null, {"kind": def.use_kind()})
		return {"used": false, "message": refusal_text(m, def), "close": false}
	if def.is_oil:
		return _oil_weapon(m)
	if def.enchants != "":
		return _set_jewel(m, def)
	if def.is_food():
		return eat(slot, def)
	if def.heal_amount > 0:
		return _drink(m, def)
	if def.mana_amount > 0:
		return _drink_mana(m, def)
	if def.spell_damage_max > 0:
		return _read_scroll(m, def)
	if def.scroll_spell != null and def.scroll_spell.light_seconds > 0.0:  # The Scroll of Holy Light: the Cleric's prayer, for anyone.
		start_holy_light(def.scroll_spell.light, def.scroll_spell.light_seconds)
		_cue(def.scroll_spell.sound)
		get_tree().call_group("spell_effects", "holy_pulse")
		_banter("scroll_read", m)
		return {"used": true, "message": "%s reads the %s. The dark draws back." % [m.name(), def.display_name], "close": true}
	return {"used": false, "message": "Nothing happens.", "close": false}


# --------------------------------------------------------------------------
# Item behaviours (Foundations step 11) and legendary items (7g)
# --------------------------------------------------------------------------

## The behaviour of an item kind (an ItemBehaviour), made the first time it is asked for; null for an ordinary item.
func behaviour_of(def: Resource):
	if def == null or def.behaviour == null:
		return null
	if not _behaviours.has(def):
		_behaviours[def] = def.behaviour.new()
	return _behaviours[def]


## The stack in a hand that holds this kind of item (that hand first if `hand` is 0 or 1), or null.
func _stack_for(m: Member, def: Resource, hand := -1):
	if def == null:
		return null
	if hand >= 0 and hand < m.hands.size() and m.hands[hand] != null and m.hands[hand].def == def:
		return m.hands[hand]
	for stack in m.hands:
		if stack != null and stack.def == def:
			return stack
	return null


## A blow was struck with `def`: give a behaviour the landed hit (it may change result.damage). Returns the stack if it has a behaviour.
func _item_hit(m: Member, def: Resource, hand: int, target: Node, result: Dictionary):
	var stack = _stack_for(m, def, hand)
	var behaviour = behaviour_of(def) if stack != null else null
	if behaviour == null:
		return null
	if result.hit:
		behaviour.on_hit(self, m, stack, target, result)
	return stack


## After the blow: if it killed, tell the behaviour.
func _item_kill(m: Member, stack, target: Node) -> void:
	if stack != null and target.hp <= 0:
		behaviour_of(stack.def).on_kill(self, m, stack, target)


## Every frame: who holds which behaviour item and where (worn: a living hero's hands and armour; packed: a backpack), the on_equip /
## on_unequip moves between those, on_tick and on_stowed, and the first sight of a legendary.
func _tick_items(delta: float) -> void:
	var seen := {}
	for m in members:
		for stack in m.hands + body_gear(m):
			if stack != null and stack.def.behaviour != null:
				seen[stack] = {"where": "worn" if m.is_alive() else "dead", "member": m}
		for stack in m.backpack:
			if stack != null and stack.def.behaviour != null:
				seen[stack] = {"where": "pack", "member": m}
	for stack in seen:
		var now: Dictionary = seen[stack]
		var before = _item_where.get(stack)
		var was: String = before.where if before != null else ""
		var behaviour = behaviour_of(stack.def)
		if was != now.where:
			if was == "worn":
				behaviour.on_unequip(self, before.member, stack)
			if now.where == "worn":
				behaviour.on_equip(self, now.member, stack)
		if now.where == "worn":
			behaviour.on_tick(self, now.member, stack, delta)
		elif now.where == "pack":
			behaviour.on_stowed(self, now.member, stack, delta)
		_item_where[stack] = now
	for stack in _item_where.keys():
		if not seen.has(stack):
			var gone: Dictionary = _item_where[stack]
			if gone.where == "worn":
				behaviour_of(stack.def).on_unequip(self, gone.member, stack)
			_item_where.erase(stack)
	_note_legendaries()


## The first time any hero holds a legendary item in a run: GameEvents.legendary_found, once per item (a run flag, so it is saved),
## which pays XP. Hands, armour, quick slots and backpacks all count; the cursor and the floor do not.
func _note_legendaries() -> void:
	for m in members:
		for stack in m.hands + body_gear(m) + m.quick + m.backpack:
			if stack == null or not stack.def.legendary:
				continue
			var key := "legendary.found.%s" % stack.def.resource_path
			if DungeonMap.has_flag(key):
				continue
			DungeonMap.set_flag(key, true)
			Events.send(get_tree(), "legendary_found", [stack.def, m.hero_index])


# --------------------------------------------------------------------------
# Making camp (roadmap 7h.2; the rest itself is camp.gd)
# --------------------------------------------------------------------------

## "" if the party may make camp where it stands, else the line that says why not (narrator voice, 35 characters). The rules
## (docs/combat_design.md "Making camp"): not in a fight, no living monster within CAMP_MONSTER_REACH tiles or in sight, and no armed
## ambush trigger within CAMP_AMBUSH_REACH tiles.
func camp_refusal() -> String:
	if camping:
		return "The party is already resting."
	if fight != null and fight.in_fight:
		return "Not in the middle of a fight."
	if player == null:
		return ""
	var here: Vector2i = player.cell
	if held_fast(false) != "":
		return "Not with that grip on the party."
	if DungeonMap.sealed_in(here):
		return "The doors are sealed."  # No bedroll, coal or campfire gets the party out of a sealed room.
	for monster in get_tree().get_nodes_in_group("monsters"):
		if not is_instance_valid(monster) or monster.dying or monster.hp <= 0:
			continue
		var d: Vector2i = (monster.cell - here).abs()
		if maxi(d.x, d.y) <= CAMP_MONSTER_REACH:
			return "Something is too close to rest."
		if maxi(d.x, d.y) <= CAMP_SIGHT_REACH and DungeonMap.has_line_of_sight(monster.cell, here):
			return "Something is watching."
	if DungeonMap.ambush_trigger_near(here, CAMP_AMBUSH_REACH):
		return "Something waits close by."
	return ""


## A Hearth Coal used by `m`: takes the party to the safe campfire zone if they may (CampZone.refusal). The caller takes one away when
## `used`, and the trip starts at the end of the frame (CampZone.enter), so the coal has left its slot before the party is carried.
func _hearth_coal(_m: Member) -> Dictionary:
	var CampZone = load("res://scripts/camp_zone.gd")   # (Loaded here, not preloaded: it reaches RunState, which preloads this script.)
	var why: String = CampZone.refusal(get_tree())
	if why == "":
		CampZone.go.call_deferred(get_tree())
		return {"used": true, "message": "The party finds a safe fire.", "close": true}
	_say(why)
	return {"used": false, "message": why, "close": false}


## Where the party carries a Hearth Coal: {"m", "list", "index"} (a hero's hands, quick slots or backpack, the living first), or {} if none.
func _find_hearth_coal() -> Dictionary:
	for m in carry_order():
		for list in [m.hands, m.quick, m.backpack]:
			for i in list.size():
				if list[i] != null and list[i].def.opens_camp_zone:
					return {"m": m, "list": list, "index": i}
	return {}


## How many Hearth Coals the party carries (the on-screen campfire button greys out at none).
func hearth_coal_count() -> int:
	var total := 0
	for m in members:
		for list in [m.hands, m.quick, m.backpack]:
			for stack in list:
				if stack != null and stack.def.opens_camp_zone:
					total += stack.count
	return total


## The on-screen campfire button: use a Hearth Coal from wherever the party keeps one, as using the item does. Returns the line to
## say (the log also gets it). Spent only when the party really goes.
func use_hearth_coal() -> String:
	var found := _find_hearth_coal()
	if found.is_empty():
		_say("You carry no Hearth Coal.")
		return "You carry no Hearth Coal."
	var stack = found.list[found.index]
	var result := use_item(found.m.slot, stack.def)
	if result.used:
		stack.count -= 1
		if stack.count <= 0:
			found.list[found.index] = null
		quick_changed.emit(found.m.slot)
	return result.message


## A bedroll used by `m` (from a hand, a quick slot or the pack): makes camp if the party may. Spent only when it does. The caller takes
## one away when `used`; `close` shuts the inventory so the camp shows.
func _bedroll(m: Member) -> Dictionary:
	var why := camp_refusal()
	if why == "":
		var camp = get_tree().get_first_node_in_group("camp")
		if camp == null:
			why = "There is nowhere to rest."
		elif camp.begin():
			return {"used": true, "message": "The party makes camp.", "close": true}
		else:
			why = "Nobody is left to rest."
	_say(why)
	return {"used": false, "message": why, "close": false}


## The heroes at 0 HP.
func fallen() -> Array:
	return members.filter(func(m): return not m.is_alive())


## Read a Scroll of Resurrection on the hero in this position. Returns {used, message}; the caller
## takes one scroll away when `used`. Only the fallen can be raised ("The scroll needs the fallen.");
## they return with ItemDef.revive_percent of their max HP (at least 1) and no mana, keeping their gear,
## quick slots and place in the formation. A divine caster (the Cleric) returns with FULL HP but shaken:
## no mana regeneration and no spells for ItemDef.shaken_seconds. Feedback is the HUD's and spell_effects'.
func revive(slot: int, def: Resource) -> Dictionary:
	var m := member(slot)
	if m == null or def == null or def.revive_percent <= 0:
		return {"used": false, "message": ""}
	if m.is_alive():
		_say("The scroll needs the fallen.")
		return {"used": false, "message": "The scroll needs the fallen."}
	var divine := _prays(m)
	var rites := party_perk_value("revive_full") > 0.0  # Last rites (a perk, while its owner lives): full HP, nobody shaken.
	if rites:
		divine = false
	m.mana = 0.0
	m.buffs.clear()
	m.cooldown_left = 0.0
	m.quick_cooldown = [0.0, 0.0]
	m.shaken_left = def.shaken_seconds if divine else 0.0
	m.food_left = 0.0
	m.sick_left = 0.0
	_end_poultice(m)
	heal(m, stats(m).max_hp if divine or rites else maxi(1, ceili(stats(m).max_hp * def.revive_percent / 100.0)), "revive", true)
	_cue("bless")
	get_tree().call_group("spell_effects", "holy_pulse", 1.6 if divine else 1.0)
	revived.emit(m.slot, divine)
	Events.send(get_tree(), "hero_revived", [m.hero_index, true])
	var text := "%s returns, whole in body but too shaken to pray." % m.name() if divine \
			else "%s returns from the dead." % m.name()
	_say(text)
	return {"used": true, "message": text}


## A Scroll of Resurrection from a quick slot, after the HUD asked "Raise whom?": raise `target_slot`,
## and spend the scroll and start the slot's cooldown only if it worked.
func revive_from_quick(slot: int, index: int, target_slot: int) -> bool:
	var m := member(slot)
	if m == null or not m.is_alive() or is_pinned(m) or index < 0 or index >= QUICK_SLOTS:
		return false
	var stack = m.quick[index]
	if stack == null or stack.def.revive_percent <= 0:
		return false
	var result := revive(target_slot, stack.def)
	if not result.used:
		return false
	stack.count -= 1
	if stack.count <= 0:
		m.quick[index] = null
	m.quick_cooldown[index] = QUICK_COOLDOWN
	quick_changed.emit(slot)
	return true


func _drink(m: Member, def: Resource) -> Dictionary:
	if m.hp >= stats(m).max_hp:
		return {"used": false, "message": "%s is already healthy." % m.name(), "close": false}
	var healed := heal(m, def.heal_amount, "potion")
	_cue("potion")
	return {"used": true, "close": false,
		"message": "%s drinks the %s (+%d HP)." % [m.name(), def.display_name, healed]}


## A mana potion: the hero gets `mana_amount` points back (never above their maximum). A hero with no mana to speak of, or a full
## pool, keeps the potion.
func _drink_mana(m: Member, def: Resource) -> Dictionary:
	if stats(m).max_mana <= 0:
		return {"used": false, "message": "%s has no use for it." % m.name(), "close": false}
	var room: int = stats(m).max_mana - int(floorf(m.mana))
	if m.mana >= float(stats(m).max_mana) or room <= 0:
		return {"used": false, "message": "%s's mana is full." % m.name(), "close": false}
	var gained: int = mini(def.mana_amount, stats(m).max_mana - int(floorf(m.mana)))
	m.mana = minf(float(stats(m).max_mana), m.mana + float(def.mana_amount))
	_cue("potion")
	return {"used": true, "close": false,
		"message": "%s drinks the %s (+%d mana)." % [m.name(), def.display_name, gained]}


## A scroll's missile: it flies straight ahead, stopping at walls and closed doors,
## and hits the first monster in range. It never misses.
func _read_scroll(m: Member, def: Resource) -> Dictionary:
	var target = _first_monster_ahead()
	if target == null:
		return {"used": false, "message": "There is nothing to target.", "close": false}
	var damage := CombatRules.roll_damage(def.spell_damage_min, def.spell_damage_max)
	_cue("zap")
	_fx("missile", target.cell)
	target.take_hit({"hit": true, "damage": damage, "chance": 100, "by": m.hero_index})
	var text := "%s reads the scroll: it hits the %s for %d!" % [m.name(), target.def.display_name, damage]
	if target.hp <= 0:
		text += " It dies!"
	_banter("scroll_read", m)
	return {"used": true, "message": text, "close": true}


## A blast's splash: every other living monster within `radius` tiles (the 8 around, for 1) of
## the target takes `damage` (already worked out: no roll, no hit chance). Returns how many were hit.
## Walls and closed doors hold no monsters, so nothing passes through them; the party is never hurt.
func _splash(target: Node, radius: int, damage: int, by := -1, fire := false) -> int:
	var count := 0
	for other in DungeonMap.occupied.values().duplicate():
		if other == target or not is_instance_valid(other) or other.dying:
			continue
		var d: Vector2i = (other.cell - target.cell).abs()
		if maxi(d.x, d.y) <= radius:
			other.take_hit({"hit": true, "damage": damage, "chance": 100, "by": by, "fire": fire})
			count += 1
	return count


## A chain spell's leaps: from the monster last struck to the nearest other living one within chain_range with nothing solid between,
## up to chain_targets times, each doing chain_percent of the one before. No second roll. Returns the tiles struck, in order.
func _chain(first: Node, spell: Resource, damage: int, by: int, extra := 0) -> Array[Vector2i]:  # extra: Forked (a perk).
	var cells: Array[Vector2i] = []
	var done := [first]
	var from: Vector2i = first.cell
	var share := float(damage)
	for i in spell.chain_targets + extra:
		var next: Node = null
		var best := INF
		for other in DungeonMap.occupied.values():
			if not is_instance_valid(other) or other.dying or other in done:
				continue
			var d: Vector2i = (other.cell - from).abs()
			var away := Vector2(d).length()
			if maxi(d.x, d.y) <= spell.chain_range and away < best and _clear_between(from, other.cell):
				next = other
				best = away
		if next == null:
			break
		share *= spell.chain_percent / 100.0
		from = next.cell
		done.append(next)
		cells.append(from)
		next.take_hit({"hit": true, "damage": maxi(1, ceili(share - 0.001)), "chance": 100, "by": by})
	return cells


## Is there nothing solid (wall, shut door, portcullis) on the straight line between two tiles?
func _clear_between(a: Vector2i, b: Vector2i) -> bool:
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y)) * 4
	for i in range(1, steps):
		var c := Vector2i(Vector2(a).lerp(Vector2(b), float(i) / steps).round())
		if c != a and c != b and DungeonMap.is_blocked(c):
			return false
	return true


## The cracked wall straight ahead if nothing else (a wall, a door, a portcullis) is in the way
## within missile range, else NO_CELL.
func _cracked_wall_ahead() -> Vector2i:
	var dir: Vector2i = player.DIRS[player.facing]
	for i in range(1, MISSILE_RANGE + 1):
		var c: Vector2i = player.cell + dir * i
		if DungeonMap.is_blocked(c):
			return c if DungeonMap.is_destructible(c) else NO_CELL
	return NO_CELL


## The first dark brazier straight ahead that would catch (within missile range, nothing solid before it), else NO_CELL.
func _dark_brazier_ahead() -> Vector2i:
	var dir: Vector2i = player.DIRS[player.facing]
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon == null:
		return NO_CELL
	for i in range(1, MISSILE_RANGE + 1):
		var c: Vector2i = player.cell + dir * i
		if DungeonMap.is_blocked(c):
			break
		if DungeonMap.brazier_lit.get(c, true) == false and not dungeon.flame_blocked(c):
			return c
	return NO_CELL


## The last open tile of the corridor ahead (within missile range), if the wall at its end has an unlit sconce on it, else NO_CELL.
func _unlit_sconce_ahead() -> Vector2i:
	var dir: Vector2i = player.DIRS[player.facing]
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon == null:
		return NO_CELL
	var last: Vector2i = player.cell
	for i in range(1, MISSILE_RANGE + 1):
		var c: Vector2i = player.cell + dir * i
		if DungeonMap.is_blocked(c):
			break
		last = c
	if DungeonMap.is_blocked(last + dir) and dungeon.sconce_at(Vector3i(last.x, last.y, player.facing)) == DungeonMap.SCONCE_UNLIT:
		return last
	return NO_CELL


## The corrupted wall straight ahead if nothing else is in the way within missile range, else NO_CELL.
func _corrupted_wall_ahead() -> Vector2i:
	var dir: Vector2i = player.DIRS[player.facing]
	for i in range(1, MISSILE_RANGE + 1):
		var c: Vector2i = player.cell + dir * i
		if DungeonMap.is_blocked(c):
			return c if DungeonMap.is_corrupted(c) else NO_CELL
	return NO_CELL


## A blow or a blast bounced off a corrupted wall: the party remarks on it (data/banter.json, event corruption_bounce).
func _corruption_bounced(m: Member) -> void:
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "banter", "event", "corruption_bounce", {"actor": m.class_id()})  # After the cast's own line.


## A Bless from a divine caster also goes into a corrupted wall one tile ahead. Returns the sentence to add to the cast's
## message ("" if there is no such wall). One Bless takes a thin wall, two a thick one (DungeonMap.CORRUPTION); the mana is
## spent either way. A shaken cleric never gets here: she cannot cast at all.
func _bless_corruption(m: Member) -> String:
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	if not DungeonMap.is_corrupted(front):
		return ""
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon == null:
		return ""
	var result: Dictionary = dungeon.bless_wall(front)
	if not result.get("ok", false):
		return ""
	var event := "corruption_purified" if result.purified else "corruption_resists"
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "banter", "event", event, {"actor": m.class_id()})
	if m.def.of_the_land:
		return " Roots take the corrupted wall: the veins wither, the stone blackens and crumbles to ash!" if result.purified \
				else " Roots work into the corrupted wall: the veins shrink back, but it holds. It needs reclaiming again."
	if result.purified:
		return " The gold light pours into the corrupted wall: the veins burn away, the stone blackens and crumbles to ash!"
	return " The gold light sinks into the corrupted wall: the veins burn back, but it holds. It needs another blessing."


## Break a cracked wall, timed to land with a projectile that flies from `from` to `at`.
func _break_wall(wall: Vector2i, from: Vector2i, at: Vector2i) -> void:
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon == null:
		return
	var tiles := maxf(1.0, (at - from).length())
	dungeon.break_wall(wall, true, tiles * SpellEffectsConfig.get_config().fire_seconds_per_tile)


## Break every cracked wall within `radius` tiles of a blast. Returns how many.
func _break_walls_near(centre: Vector2i, radius: int) -> int:
	var count := 0
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := centre + Vector2i(dx, dz)
			if DungeonMap.is_destructible(c):
				_break_wall(c, player.cell, centre)
				count += 1
	return count


func _first_monster_ahead() -> Node:
	var dir: Vector2i = player.DIRS[player.facing]
	for i in range(1, MISSILE_RANGE + 1):
		var cell: Vector2i = player.cell + dir * i
		if _stops(cell):
			return null
		var monster = DungeonMap.occupied.get(cell)
		if monster != null and is_instance_valid(monster) and not monster.dying:
			return monster
	return null


## A hero attacks the tile in front of the player with their first weapon. Swinging
## at an empty tile still uses the cooldown (as in Eye of the Beholder). The HUD's hand
## buttons use act() instead, which swings with that hand's weapon.
func attack(slot: int) -> void:
	var m := member(slot)
	if m == null or not m.is_alive() or is_pinned(m) or m.cooldown_left > 0.0 or not can_melee(slot):
		return
	_melee(m, -1)


## A swing that hit no monster: if the tile in front is a cracked wall, a heavy weapon (the war
## hammer) breaks it; anything else just rings off it.
func _swing_at_wall(m: Member, hand: int, front: Vector2i) -> void:
	if DungeonMap.is_corrupted(front):
		_say("The corruption swallows the blow.")  # No weapon does anything to it: only a Bless.
		_cue("bump")
		_corruption_bounced(m)
		return
	if not DungeonMap.is_destructible(front):
		return
	var weapon: Resource = equipped_weapon(m) if hand < 0 else _melee_weapon_in(m, hand)
	if weapon != null and weapon.breaks_walls:
		var dungeon := get_tree().get_first_node_in_group("dungeon")
		if dungeon != null and dungeon.break_wall(front):
			_say("%s smashes the cracked wall with the %s: it crumbles!" % [m.name(), weapon.display_name])
			_cue("hit")
	else:
		_say("%s strikes the cracked wall. It shudders but holds: it needs something heavier." % m.name())


## Swing at the tile in front; hand -1 means "first weapon" (see stats).
func _melee(m: Member, hand: int) -> void:
	var swung: Resource = equipped_weapon(m) if hand < 0 else _melee_weapon_in(m, hand)
	_start_cooldown(m, 1.0 + (swung.wait_more if swung != null else 0.0))  # (A great weapon is slow.)
	_cue("swing")
	var front: Vector2i = player.cell + player.DIRS[player.facing]
	if swung != null and ((swung.is_light() and (not flames_out or swung.curse_proof)) or (_is_blade(swung) and has_enchant(m, "fire"))):  # A lit torch's swing at a slick lights it, hit or miss.
		get_tree().call_group("oil", "ignite", front)
	var target = DungeonMap.occupied.get(front)
	if target == null or not is_instance_valid(target) or target.dying:
		_swing_at_wall(m, hand, front)
		return
	var weapon: Resource = equipped_weapon(m) if hand < 0 else _melee_weapon_in(m, hand)
	var helpless: bool = target.is_helpless()  # Held: it can't dodge or turn (a crit bonus, the Thief's the biggest).
	var mods := _attack_mods(m, target, weapon, helpless, false)  # Dexterity, the dark (-10 to hit), perks.
	var foe: Object = target.scaled()
	var result := CombatRules.resolve_attack(_striker(m, hand, weapon, foe), foe, mods.crit, mods.mult, mods.hit)
	result.fail = not result.hit and CombatRules.roll_fumble()
	result.by = m.hero_index  # Who struck: GameEvents.monster_killed names the killer.
	var raging := m.raging_left > 0.0
	if raging and result.hit:
		result.damage = ceili(result.damage * (1.0 + RAGE_DAMAGE + perk_value(m, "rage_damage")) - 0.001)  # (Berserk adds to it.)
	result.blood = weapon.blood if weapon != null else ""  # A blade cuts, a mace crushes, fists draw none (Monster.take_hit, if it bleeds).
	var fire := 0  # A torch's flame adds a little to a landed blow.
	if result.hit and weapon != null and weapon.is_light() and weapon.fire_damage_max > 0:
		fire = CombatRules.rng().randi_range(weapon.fire_damage_min, weapon.fire_damage_max)
		result.damage += fire
	var plain: int = result.damage
	var enchanted := _enchant_blow(m, weapon, result)
	var judging := _judge_blow(m, target, result)
	var oil_fire := 0  # A weapon with oil on it: its next landed hits burn.
	if result.hit and m.oiled_hits > 0 and weapon != null and not weapon.is_light() and not "fire" in enchanted:  # (Oil and a fire enchantment do not add up: the oil keeps.)
		oil_fire = int(LightConfig.get_config().oiled_bonus)
		result.damage += oil_fire
		m.oiled_hits -= 1
	if fire > 0 or oil_fire > 0 or "fire" in enchanted:
		result.fire = true  # Fire: a doused monster takes the bonus and burns (Monster.take_hit).
	_quality_flare(weapon, result, plain, target)
	var swung_with = _item_hit(m, weapon, hand, target, result)
	var hp_before: int = target.hp
	target.take_hit(result)
	_item_kill(m, swung_with, target)
	if result.hit and target.hp <= 0:
		_cleave.call_deferred(m, target, int(result.damage) - hp_before)  # (After the kill's own line.)
	var wide := maxf(perk_value(m, "rage_splash") if raging else 0.0, weapon.sweep if weapon != null else 0.0)  # (A great axe's sweep and the rage's do not add up.)
	if result.hit and wide > 0.0:
		_wide_swing.call_deferred(m, target, ceili(int(result.damage) * wide - 0.001))
	var recoiled: bool = (fire > 0 or "fire" in enchanted or result.get("recoil", false)) and target.hp > 0 and target.def.fears_fire  # (An item behaviour may ask for the flinch too: result.recoil.)
	if recoiled:
		target.recoil(player.cell)
	if helpless and result.hit:
		_banter("hit_held", m, weapon)
	if result.hit and not result.crit:
		_cue("hit")
	var followed: bool = result.hit and _follow_through(m)
	if result.fail:
		_critical_fail(m, hand, weapon, false, front)
	elif not result.hit:
		_say("%s swings at the %s and misses." % [m.name(), target.def.display_name], "miss")
	elif target.hp <= 0:
		_say_hit("%s kills the %s!" % [m.name(), target.def.display_name], m, weapon, result.crit)
	else:
		_say_hit("%s hits the %s for %d." % [m.name(), target.def.display_name, result.damage], m, weapon, result.crit)
	if recoiled:
		_say("The %s recoils from the flame." % target.def.display_name.to_lower())
	_enchant_bites(m, enchanted, target, result)
	_quality_bites(m, weapon, target, result, hp_before)
	if judging:
		_judged(m, target)
	if m.shape != null and result.hit and perk_value(m, "shape_drain") > 0.0:  # Wild heart.
		var fed := heal(m, ceili(mini(int(result.damage), hp_before) * perk_value(m, "shape_drain") - 0.001), "shape")
		if fed > 0:
			food_tick.emit(m.slot, fed)
	if oil_fire > 0:
		_say("The oil on the %s burns." % weapon.display_name.to_lower() if m.oiled_hits > 0 else "The last of the oil on the %s burns." % weapon.display_name.to_lower())
	if followed:
		_say("%s follows through." % m.name())
	if weapon == null and result.hit:
		_press_point(m, target, result.crit)
	var twice := perk_value(m, "double_strike")  # Two hands: rolled only for a hero who has it.
	if twice > 0.0 and result.hit and target.hp > 0 and CombatRules.rng().randf() < twice:
		_bare_blow(m, target, false)


## This hero's numbers for one blow at this monster. Iron fist: a fist ignores some of its defence (a point of attack undoes one).
func _striker(m: Member, hand: int, weapon: Resource, foe: Object) -> HeroStats:
	var s := stats(m, hand)
	if weapon == null:
		s.attack += mini(int(perk_value(m, "ignore_defence")), maxi(0, foe.defence))
	return s


## A blow with a bare hand that costs no wait and is never fumbled: a counter, or the second of two (Two hands). Its own hit roll.
func _bare_blow(m: Member, target, counter: bool) -> void:
	if not is_instance_valid(target) or target.dying or not m.is_alive() or target.cell != player.cell + player.DIRS[player.facing]:
		return
	var mods := _attack_mods(m, target, null, target.is_helpless(), false)
	var foe: Object = target.scaled()
	var result := CombatRules.resolve_attack(_striker(m, -1, null, foe), foe, mods.crit, mods.mult, mods.hit)
	result.by = m.hero_index
	if counter and result.hit:
		result.damage = ceili(result.damage * (1.0 + perk_value(m, "counter_more")) - 0.001)  # Echo.
	target.take_hit(result)
	var name_of: String = target.def.display_name
	if not result.hit:
		_say("%s strikes %s and misses." % [m.name(), "back" if counter else "again"], "miss")
		return
	if not result.crit:
		_cue("hit")
	if target.hp <= 0:
		_say_hit("%s strikes %s and kills the %s!" % [m.name(), "back" if counter else "again", name_of], m, null, result.crit)
		return
	_say_hit("%s strikes %s for %d." % [m.name(), "back" if counter else "again", result.damage], m, null, result.crit)
	if counter and perk_value(m, "counter_flinch") > 0.0 and target.flinch(player.cell):  # Open hand.
		_say("The %s flinches." % name_of.to_lower())
	_press_point(m, target, result.crit)


## Pressure point (a perk): a critical blow with a bare hand may hold the monster, by its tier, as the Hold Monster spell does.
func _press_point(m: Member, target: Node, crit: bool) -> void:
	var seconds := perk_value(m, "crit_holds")
	if crit and seconds > 0.0 and target.hp > 0 and not target.is_helpless() and target.try_status(HELD, seconds, m.hero_index).outcome == "landed":
		_say("The %s cannot move." % target.def.display_name.to_lower())


## The chance that a monster's landed blow finds nobody there: the class's and the perks'. A Monk held by tentacles has nowhere to go.
func dodge_chance(m: Member) -> float:
	if is_pinned(m) or (m.def.dodge > 0.0 and is_grabbed()):
		return 0.0
	var chance: float = m.def.dodge + perk_value(m, "dodge")
	return 1.0 if sure_dodge and chance > 0.0 else chance


## He dodged it: a class that counters strikes back at once, from the front row at the monster in front, whatever his wait.
func _counter(m: Member, monster) -> void:
	if m.def.counters and m.slot < 2 and not is_grabbed():
		_bare_blow(m, monster, true)
	_banter("dodge", m)


## Follow-through (a perk): with its chance, a landed blow halves the wait before this hero's next action. Rolled only for a
## hero who has it, so nobody else's dice change.
func _follow_through(m: Member) -> bool:
	var chance := perk_value(m, "follow_through")
	if chance <= 0.0 or CombatRules.rng().randf() >= chance:
		return false
	m.cooldown_left *= 0.5
	cooldown_started.emit(m.slot, m.cooldown_left)
	return true


## The line for a landed attack; a crit gets the CRITICAL! prefix and colour, and maybe a remark.
func _say_hit(text: String, m: Member, weapon: Resource, crit: bool) -> void:
	if not crit:
		_say(text)
		return
	_say("CRITICAL! " + text, "crit")
	_banter("crit", m, weapon)


## A missed attack went badly wrong: never harms an ally. Either the hero stumbles and loses their next attack (the
## cooldown runs twice as long), or a melee weapon slips onto the tile in front, from where picking it up sends it back
## to this hand (ItemStack.origin, as for a thrown weapon). A thrown item or fists can only stumble; so can a weapon that
## never_slips. Someone always rubs it in.
func _critical_fail(m: Member, hand: int, weapon: Resource, thrown: bool, cell: Vector2i) -> void:
	var who: String = m.name()
	var index := hand if hand >= 0 else _hand_holding(m, weapon)
	var slip: bool = weapon != null and not thrown and not weapon.never_slips and index >= 0 \
			and m.hands[index] != null and CombatRules.rng().randf() < CombatRules.SLIP_CHANCE
	var text := "%s stumbles." % who
	if slip:
		var stack: RefCounted = m.hands[index]
		m.hands[index] = null
		stack.origin = {"hero": m.hero_index, "where": "hand", "index": index}
		stack.burning = stack.def.is_light()  # A light rolls away still lit (and never merges into a pile while it burns).
		var dungeon := get_tree().get_first_node_in_group("dungeon")
		if dungeon != null:
			dungeon.place_item(player.cell if DungeonMap.is_altar(cell) else cell, stack)
			if stack.burning and dungeon.get("lights") != null:
				dungeon.lights.drop(cell, stack)
		text = "The %s slips from %s's hand!" % [weapon.display_name, who]
		if stack.burning:
			text += " It rolls away, still burning."
	else:
		_start_cooldown(m, 2.0)
		if weapon != null and weapon.never_slips:
			text = "%s stumbles. The %s refuses to let go." % [who, weapon.display_name]
	_cue("fumble")
	_say("CRITICAL FAIL! " + text, "fail")
	critical_fail.emit(m.slot, slip)
	_banter("fail", m, weapon, {"slipped": slip})


func _hand_holding(m: Member, def: Resource) -> int:
	for i in HAND_SLOTS:
		if m.hands[i] != null and m.hands[i].def == def:
			return i
	return -1


## The crit chance with the item in this hand, what the character sheet shows.
func crit_in_hand(m: Member, hand: int) -> int:
	var stack = m.hands[hand]
	var weapon: Resource = stack.def if stack != null and stack.def.type == ItemDef.Type.WEAPON else null
	return CombatRules.crit_chance(stats(m), weapon if weapon != null else _blow_charm(m))


## Ask for a line of banter (group "banter"; a scene without the node is just quiet).
func _banter(event_name: String, m: Member, weapon: Resource = null, extra := {}) -> void:
	var context := {"actor": m.class_id(), "weapon": weapon.display_name if weapon != null else ""}
	context.merge(extra)
	get_tree().call_group("banter", "event", event_name, context)


## A monster next to the party attacks. Who it can reach depends on which side it
## is on: front -> front row, behind -> the rearmost row, left/right -> that column.
## `only` and `share` are take_sweep_from's: whom it strikes, and how much of its damage it does.
func take_hit_from(monster: Node, only: Member = null, share_of := 1.0) -> void:
	var targets := _reachable_from(monster.cell)
	if targets.is_empty() or god_mode:
		return
	var side := side_of(monster.cell)
	last_hit_side = side
	fight.blow(monster)
	var m: Member = only if only != null else _pick_target(targets)
	# The hero's effective stats, so Shield (and later armour) counts.
	var result := CombatRules.resolve_attack(monster.scaled(), stats(m), monster.def.crit_chance, CombatRules.MONSTER_CRIT_MULT)
	if share_of != 1.0:
		result.damage = maxi(1, roundi(result.damage * share_of)) if result.hit else result.damage
	var dodged := false
	var dodge := dodge_chance(m)
	if result.hit and dodge > 0.0 and CombatRules.rng().randf() < dodge:
		result.hit = false  # A light-footed class, or Nimble: the blow finds nobody there.
		result.crit = false
		dodged = true
	var block := perk_value(m, "block") if not is_pinned(m) else 0.0
	var blocked: bool = result.hit and block > 0.0 and CombatRules.rng().randf() < block
	if blocked:  # The Captain's Shield takes it whole.
		result.hit = false
		result.crit = false
	if not result.hit:
		result.damage = 0  # (Dodged or blocked: no number and no flash on the panel.)
	var shielded := 0
	if result.hit:
		if result.crit:
			result.damage = CombatRules.cap_monster_crit(result.damage, m.hp, stats(m).max_hp)
		var soak := perk_value(m, "blow_soak")  # Thick hide.
		if m.shape != null and m.shape.shape == "bear":
			soak += perk_value(m, "bear_soak")  # Thick fur.
		if m.poultice_left > 0.0 and m.poultice_thorns > 0:
			_thorns.call_deferred(monster, m.poultice_thorns, m.poultice_by)  # Thornskin (after the blow's own line).
		if soak > 0.0:
			result.damage = maxi(1, roundi(result.damage * (1.0 - soak)))
		var share := perk_value(m, "mana_shield")
		if share > 0.0 and int(m.mana) > 0:  # Mana shield: part of the blow comes off his mana while he has any.
			shielded = mini(int(m.mana), int(result.damage * share))
			if shielded > 0:
				m.mana -= shielded
				result.damage -= shielded
		var guard := _guard_for(m)  # Stand between: he takes half of a blow on a hero nearly down.
		var guarded := 0
		if guard != null:
			guarded = int(result.damage * perk_value(guard, "guard_weak"))
			result.damage -= guarded
		hurt(m, result.damage, "monster")
		var bitten_sick := false
		if m.hp > 0 and monster.def.sick_chance > 0.0 and CombatRules.rng().randf() < monster.def.sick_chance and not m.is_minion() and perk_value(m, "no_sickness") <= 0.0 and m.cure_left <= 0.0:
			bitten_sick = true  # (Only a monster that can do it rolls, so the seeded dice of every other fight are untouched.)
			m.sick_left = monster.def.sick_seconds
			m.sick_rate = float(monster.def.sick_damage) / monster.def.sick_seconds
			m.sick_acc = 0.0
		if m.hp == 0:
			_cue_from("hero_die", side)
		else:
			_cue_from("crit_hurt" if result.crit else "hero_hurt", side)
		if result.crit:
			_say("CRITICAL! The %s hits %s for %d." % [monster.def.display_name, m.name(), result.damage], "hurt")
			hero_crit.emit(m.slot, result.damage)
		else:
			_say("The %s hits %s for %d." % [monster.def.display_name, m.name(), result.damage])
		if bitten_sick:
			_say("The bite festers: %s feels sick." % m.name())
		if shielded > 0:
			_say("%s's mana takes %d of it." % [m.name(), shielded])
		if guarded > 0:
			_say("%s steps between and takes %d of it." % [guard.name(), guarded])
			hurt(guard, guarded, "monster")
			hero_hit.emit(guard.slot, guarded)
	elif dodged:
		_cue_from("whiff", side)
		_say("%s sways aside." % m.name() if m.def.dodge > 0.0 else "%s slips the %s's blow." % [m.name(), monster.def.display_name.to_lower()], "miss")
		_counter.call_deferred(m, monster)  # (Once the monster's own blow is over.)
	elif blocked:
		_cue_from("shield_block", side)
		_say("%s's shield stops the %s cold." % [m.name(), monster.def.display_name.to_lower()], "miss")
	else:
		_cue_from("whiff", side)
		_say("The %s misses %s." % [monster.def.display_name, m.name()], "miss")
	hero_hit.emit(m.slot, result.damage)
	if result.hit:
		hit_from.emit(side, m.slot, result.damage)
		monster_struck.emit(monster, side, result.damage, result.crit)
		if side == "behind" and not fight.behind_warned and not is_wiped():
			fight.behind_warned = true
			_say("Something's behind you!", "hurt")
			_banter("hit_behind", m)


## A blow that sweeps everyone the monster can reach (a tail: monster_behaviours/burrower.gd), each with a roll of their own.
func take_sweep_from(monster: Node, share_of: float) -> void:
	for m in _reachable_from(monster.cell).duplicate():
		if m.is_alive():
			take_hit_from(monster, m, share_of)


## Which side of the party this tile is on, for the way it faces now: "front", "behind", "left" or "right".
func side_of(cell: Vector2i) -> String:
	var offset: Vector2i = cell - player.cell
	var side := Vector2i(signi(offset.x), signi(offset.y))  # (A caster across the room is still in front, behind or to a side: only the direction counts.)
	var f: int = player.facing
	if side == player.DIRS[f]:
		return "front"
	if side == player.DIRS[(f + 2) % 4]:
		return "behind"
	if side == player.DIRS[(f + 1) % 4]:
		return "left"
	return "right"


## A monster's attack is heard from its side of the party.
func cue_attack_from(monster: Node) -> void:
	_cue_from("monster_attack", side_of(monster.cell))


## Which of the heroes a monster can reach it hits: evenly, unless two of them have spent different amounts on Charisma (each
## point moves 1% of the blows to the other, at most 80 / 20). An untouched party rolls exactly as it always has.
func _pick_target(targets: Array) -> Member:
	if targets.size() == 2:
		for i in 2:  # Draw their eye (a perk): the hero who calls the blows takes most of them; it overrides Charisma.
			var draw := perk_value(targets[i], "draw_blows")
			if draw > 0.0 and perk_value(targets[1 - i], "draw_blows") <= 0.0:
				return targets[i] if CombatRules.rng().randf() < draw else targets[1 - i]
		var gap: int = stats(targets[1]).charm - stats(targets[0]).charm
		var hid := [perk_value(targets[0], "unseen"), perk_value(targets[1], "unseen")]  # The Shadow Cloak.
		if gap != 0 or hid[0] != hid[1]:
			var first := clampf(0.5 + 0.01 * gap, 0.2, 0.8)
			first = 1.0 - (1.0 - first) * (1.0 - hid[1]) if hid[1] > hid[0] else first * (1.0 - hid[0])
			return targets[0] if CombatRules.rng().randf() < first else targets[1]
	return targets[CombatRules.rng().randi_range(0, targets.size() - 1)]


func _reachable_from(monster_cell: Vector2i) -> Array:
	var living := bodies().filter(func(m): return m.is_alive())
	var slots := [1, 3, 5]                    # Right column.
	match side_of(monster_cell):
		"front":
			slots = [0, 1]                    # In front: front row.
		"behind":
			for row in [[4, 5], [2, 3], [0, 1]]:  # Behind: the rearmost row that holds anyone.
				if living.any(func(m): return m.slot in row):
					slots = row
					break
		"left":
			slots = [0, 2, 4]                 # Left column.
	var reachable := living.filter(func(m): return m.slot in slots)
	return reachable if not reachable.is_empty() else living


## Play a spell's lighting through the spell_effects node (group "spell_effects"), if the scene
## has one: a bolt from the party to `at` for "missile", a glow around the party for the others.
func _fx(effect: String, at := Vector2i(-1, -1)) -> void:
	if effect == "":
		return
	if effect == "missile":
		get_tree().call_group("spell_effects", "missile", player.cell, at)
	elif effect == "fireball":
		get_tree().call_group("spell_effects", "fireball", player.cell, at)
	elif effect == "drain":
		get_tree().call_group("spell_effects", "life_drain", at, player.cell)
	else:
		get_tree().call_group("spell_effects", "party_glow", effect)


## Play a sound through the audio node (group "audio"), if the scene has one.
func _cue(sound: String) -> void:
	get_tree().call_group("audio", "play", sound)


## Is the party stuck in a web?
func is_webbed() -> bool:
	return webbed_left > 0.0


## A spider's web lands on the party (walker.gd `_web_lands`): they cannot step for `seconds` (the monster's MonsterDef.web_seconds). A web already on
## them is not made longer.
func web_party(monster: Node, seconds := -1.0) -> void:
	if webbed_left > 0.0 or camping:
		return
	webbed_left = (seconds if seconds >= 0.0 else float(monster.def.web_seconds)) * (1.0 - party_perk_value("web_free"))
	_say("Webbing pins the party in place.")
	_cue("web_stick")
	get_tree().call_group("web_overlay", "show_web", webbed_left)
	Events.send(get_tree(), "party_webbed", [monster])


## Is the party held by a monster's tentacles?
func is_grabbed() -> bool:
	return grabbed_left > 0.0


## A monster's tentacles take hold (walker.gd `_grab_lands`): the party is dragged to `to_cell` (the tile in front of it) and held there for its
## MonsterDef.grab_seconds, and one living front-row hero is crushed for grab_damage_min..max. Refused (false) if the party is already held,
## webbed or camping.
func grab_party(monster: Node, to_cell: Vector2i) -> bool:
	if grabbed_left > 0.0 or webbed_left > 0.0 or camping:
		return false
	var d: Resource = monster.def
	for m in members:
		stop_songs(m)  # Nobody plays on in the grip of that.
	var anchor: Member = null  # Stand fast (a perk), or a raging Barbarian: while its owner lives the tentacles hold the party but cannot drag it.
	for m in members:
		if m.is_alive() and (m.raging_left > 0.0 or perk_value(m, "no_drag") > 0.0):
			anchor = m
	if anchor != null:
		to_cell = DungeonMap.player_cell
	var tiles: int = absi(to_cell.x - DungeonMap.player_cell.x) + absi(to_cell.y - DungeonMap.player_cell.y)
	grabbed_by = monster
	grabbed_left = float(d.grab_seconds) + tiles * float(d.grab_pull_seconds)  # (The hold starts once the party has been hauled in.)
	_say("Tentacles seize the party. %s stands fast." % anchor.name() if anchor != null else "Tentacles seize the party and drag it in.")
	if d.grab_hold_sound != "":
		_cue(d.grab_hold_sound)
	if tiles > 0:
		get_tree().call_group("player", "drag_to", to_cell, float(d.grab_pull_seconds))
	get_tree().call_group("grab_overlay", "show_web", grabbed_left)
	get_tree().call_group("fight_tracker", "blow", monster)
	if d.grab_damage_max > 0:
		var front := bodies().filter(func(m): return m.slot < 2 and m.hp > 0)  # (for m in members: if front row and alive: keep it)
		if not front.is_empty():
			var hero: Member = front[CombatRules.rng().randi_range(0, front.size() - 1)]
			hurt(hero, CombatRules.roll_damage(int(d.grab_damage_min), int(d.grab_damage_max)), "monster")
	Events.send(get_tree(), "party_grabbed", [monster])
	return true


## The giant hand closes on one hero (scripts/monster_behaviours/hand.gd): until let_go they cannot act, change places or dodge.
func seize(monster: Node, m: Member) -> void:
	m.seized_by = monster
	stop_songs(m)
	_say("The hand closes on %s." % m.name(), "hurt")
	Events.send(get_tree(), "hero_seized", [m.hero_index, monster])


func is_seized(m: Member) -> bool:
	return m != null and m.seized_by != null and is_instance_valid(m.seized_by)


## In its fist and helpless. The last one standing still fights there: with nobody left to free them the grip would never end.
func is_pinned(m: Member) -> bool:
	return is_seized(m) and bodies().any(func(other): return other != m and other.is_alive())


## Why the party cannot step (or turn, if `turning`): a living monster keeps it where it stands (MonsterBehaviour.holds: the giant hand,
## the tentacles). "" if it can.
func held_fast(turning: bool) -> String:
	for m in get_tree().get_nodes_in_group("monsters"):
		var why: String = m.behaviour.holds(turning) if not m.dying else ""
		if why != "":
			return why
	return ""


func seized_text(m: Member) -> String:
	return "%s can't move in that grip." % m.name()


## ...and squeezes. It is no blow: nothing is rolled, nobody dodges it or steps between. can_kill false leaves the last HP. The fingers
## close over the view (MonsterDef.hit_effect) only the first time, so the squeezes after it do not hide the fight.
func squeeze(monster: Node, m: Member, amount: int, can_kill: bool, first: bool) -> void:
	if god_mode:
		return
	var side := side_of(monster.cell)
	last_hit_side = side
	fight.blow(monster)
	var lost := hurt(m, amount, "monster", can_kill)
	_cue_from("hero_die" if m.hp == 0 else "hero_hurt", side)
	if lost > 0:
		_say("The hand squeezes %s for %d." % [m.name(), lost])
	hero_hit.emit(m.slot, lost)
	hit_from.emit(side, m.slot, lost)
	if first:
		monster_struck.emit(monster, side, lost, false)


## The fist opens: "broken" (hurt enough), "dead" (it died), "rage" (the hero tore free), "gone" (the hero died in it, or was carried off).
func let_go(monster: Node, m: Member, reason: String) -> void:
	if m == null or m.seized_by != monster:
		return
	m.seized_by = null
	if m.is_alive():
		_say("%s tears free of the hand." % m.name() if reason == "rage" else "The hand lets go of %s." % m.name())
	Events.send(get_tree(), "hero_let_go", [m.hero_index, reason])


## Does this tile stop a shot, a throw or a spell? A wall or a shut door does, unless what lives in that wall faces the party.
func _stops(cell: Vector2i) -> bool:
	if not DungeonMap.is_blocked(cell):
		return false
	var there = DungeonMap.occupied.get(cell)
	return not (there != null and is_instance_valid(there) and not there.dying and there.def.wall_monster \
			and there.behaviour.floor_cell() == cell - player.DIRS[player.facing])


## Where something thrown or shot at this monster comes to rest: `land`, or the floor in front of the wall it lives in.
func _falls_at(target, land: Vector2i) -> Vector2i:
	return target.behaviour.floor_cell() if target != null and target.def.wall_monster else land


## The tentacles let go: "time" (the hold ran out, or the monster was cleared away), "broken" (the party hurt it enough), "dead" (it died),
## "slack" (it was held). Nothing happens if nothing holds the party.
func release_grab(reason := "time") -> void:
	if grabbed_left <= 0.0 and grabbed_by == null:
		return
	grabbed_left = 0.0
	if is_instance_valid(grabbed_by):
		grabbed_by.gripping = false
	grabbed_by = null
	get_tree().call_group("grab_overlay", "clear")
	_say("The tentacles recoil and let go." if reason == "broken" else "The tentacles let go.")
	Events.send(get_tree(), "grab_ended", [reason])


## Play a sound from that side of the party (see Audio.play_from).
func _cue_from(sound: String, side: String) -> void:
	get_tree().call_group("audio", "play_from", sound, side)


## Show a message on the HUD. tone "miss" styles it as a miss (see hud.gd).
func _say(text: String, tone := "") -> void:
	get_tree().call_group("hud", "show_message", text, false, tone)
