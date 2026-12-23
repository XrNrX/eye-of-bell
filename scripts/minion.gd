extends RefCounted
## MINIONS (roadmap C.5; rules in docs/combat_design.md "Minions and the third row"): a corpse on its feet, on the party's side.
## A minion is a Party.Member with no class: `Party.minions` holds them (never `Party.members`, which is the heroes, so nothing that
## asks the heroes for keys, torches, levels or a living soul ever finds one). `make_class` gives it a CharacterDef of its own made
## from the monster it was, so Party.stats and the party panel read it like anybody else's.

const Levelling := preload("res://scripts/levelling.gd")
const CharacterDefScript := preload("res://scripts/character_def.gd")

const MOST := 2          # The two spare panels.
const SECONDS := 90.0    # How long one stands.
const HP_SHARE := 0.5    # Of the HP it had at the party's level.
const NAMES := ["Gerald", "Maud", "Edwin", "Agnes", "Tom", "Pip", "Hilda", "Nell", "Bertram", "Ysolde", "Duncan", "Ida"]
const PORTRAIT := "res://art/portraits/minion/portrait%s.png"


## Its numbers as a class: the monster's at the party's level now, with `hp` hit points at the most.
static func make_class(was: Resource, hp: int) -> Resource:
	var d: Resource = CharacterDefScript.new()
	d.display_name = was.display_name
	d.class_id = "minion"
	d.role = ""
	var s := Levelling.monster_stats(was)
	d.max_hp = hp
	d.attack = s.attack
	d.defence = s.defence
	d.damage_min = s.damage_min
	d.damage_max = s.damage_max
	d.portrait = load(PORTRAIT % "")
	d.portrait_hurt = load(PORTRAIT % "_hurt")
	d.portrait_dead = load(PORTRAIT % "_dead")
	return d


## The HP one raised from this monster has.
static func hp_for(was: Resource, share := HP_SHARE) -> int:
	return maxi(1, ceili(Levelling.monster_max_hp(was) * share - 0.001))


## A name nobody in the party has.
static func pick_name(taken: Array) -> String:
	var free := NAMES.filter(func(n): return not n in taken)
	return free.pick_random() if not free.is_empty() else NAMES[0]
