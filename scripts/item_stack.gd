extends RefCounted
## A stack of identical items in one slot: an ItemDef plus how many. Every place an
## item can sit (hand, armour, backpack, quick slot, the cursor, a floor tile) holds
## an ItemStack or null. The ItemDef (a shared .tres) is never changed; only `count` is.
##
## Never put one ItemStack in two places: moving items moves the object, splitting
## makes a new one (take_one).

var def: Resource  # Shared by every such item; one with a quality holds that quality's copy (scripts/quality.gd), so two qualities never stack.
var count := 1

## Only set on a thrown item lying on the floor: where it was thrown from, so picking
## it up can send it home. {"hero": hero_index, "where": "hand" or "quick", "index": n},
## or {} for "nowhere in particular". Cleared as soon as it is picked up.
var origin := {}

## A light (ItemDef.is_light): seconds of burning left, or -1 for a fresh one (all of ItemDef.burn_seconds). It only counts down while
## the light is lit, so a light put away keeps its time. A used light never stacks with fresh ones.
var burn_left := -1.0
## A light lying lit on a floor tile (it slipped from a hand): light_field.gd keeps it burning there until it is picked up.
var burning := false
## A torch taken out of a wall sconce (Dungeon.take_sconce_torch). With a Fireball, the only flame that lights a brazier. Saved.
var from_wall := false
## A quiver (ItemDef.holds_ammo): how many it holds. Saved.
var loaded := 0


## A torch put onto a torch (by hand, in any slot) doesn't stack: the two become one that burns for both their times.
func can_fuse(other: RefCounted) -> bool:
	return other != null and other != self and other.def == def and def.fits_sconce and not burning and not other.burning


## Bind every torch of `other` into this one: its time is added, `other` is left empty. Returns the log line.
func fuse(other: RefCounted) -> String:
	var total: float = seconds_left() * count + other.seconds_left() * other.count
	count = 1
	other.count = 0
	burn_left = total
	from_wall = from_wall or other.from_wall
	origin = {}
	var minutes := maxi(1, roundi(total / 60.0))
	return "One torch now, with %d minute%s of light." % [minutes, "" if minutes == 1 else "s"]


## The number drawn on the slot: a quiver shows what it holds.
func shown_count() -> int:
	return loaded if def.holds_ammo != null else count


## Put as much of `ammo` (a stack on the cursor) in this quiver as fits; returns how many moved.
func load_from(ammo: RefCounted) -> int:
	if def.holds_ammo == null or ammo == null or ammo.def != def.holds_ammo:
		return 0
	var moved := mini(def.ammo_capacity - loaded, ammo.count)
	loaded += moved
	ammo.count -= moved
	return moved


static func of(item_def: Resource, n := 1) -> RefCounted:
	var s := new()
	s.def = item_def
	s.count = n
	return s


## One stack of a class's starting kit: for a quiver, `n` is the arrows in it (CharacterDef.start_hand_counts).
static func of_kit(item_def: Resource, n: int) -> RefCounted:
	var s := of(item_def, 1 if item_def.holds_ammo != null else maxi(1, n))
	if item_def.holds_ammo != null:
		s.loaded = clampi(n, 0, item_def.ammo_capacity)
	return s


## Accepts an ItemDef (wrapped as a stack of 1), an ItemStack (returned as is) or
## null, so callers can pass whichever they have.
static func wrap(item) -> RefCounted:
	if item is Resource:  # An ItemDef (a Resource is also a RefCounted, so test this first).
		return of(item)
	return item


## Same kind of item, and a kind that stacks at all (max_stack > 1).
func can_stack_with(other: RefCounted) -> bool:
	if other == null or other.def != def or def.max_stack <= 1:
		return false
	return burn_left < 0.0 and other.burn_left < 0.0 and not burning and not other.burning  # Only fresh lights stack.


## A light's seconds of burning left (all of them if it is fresh).
func seconds_left() -> float:
	return def.burn_seconds if burn_left < 0.0 or def.everlasting else burn_left


func room() -> int:
	return maxi(0, def.max_stack - count)


## Move as many of `other` into this stack as fit; returns how many moved.
func merge_from(other: RefCounted) -> int:
	if not can_stack_with(other):
		return 0
	var moved := mini(room(), other.count)
	count += moved
	other.count -= moved
	if origin != other.origin:
		origin = {}  # Pieces from different places: no single home any more.
	return moved


## A new stack of `n` of these, with the light's time and where it came from (not `origin`: that is for a piece lying thrown).
func copy(n: int) -> RefCounted:
	var s := of(def, n)
	s.burn_left = burn_left
	s.from_wall = from_wall
	s.loaded = loaded
	return s


## Split one item off into a new stack of 1. The caller empties its slot if count hits 0.
func take_one() -> RefCounted:
	count -= 1
	return copy(1)  # A used torch keeps the time it has left (and its wall mark) when it is thrown.


func label() -> String:
	if def.holds_ammo != null:
		return "%s (%d %s)" % [def.display_name, loaded, def.holds_ammo.display_name.to_lower() + ("" if loaded == 1 else "s")]
	return def.display_name if count <= 1 else "%s x%d" % [def.display_name, count]
