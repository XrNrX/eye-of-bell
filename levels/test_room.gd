extends RefCounted
## The test room: a level for trying features quickly (debug builds only; excluded from release exports, see export_presets.cfg).
## Same level format as floor 1 (scripts/dungeon_map.gd documents every field). Opened with F12 or the main menu's TEST ROOM
## button (DungeonMap.use_level). Generated once from a layout script, then edited by hand: keep the stations in step with
## the systems that exist, and add a station here whenever a new system lands (CLAUDE.md says so).
##
## A long hall (row 12 to 16) with a station off it at every doorway. North: combat arena, wall types, item table, legendary
## items. South: ambush corridor, puzzle room, campfire, XP and levels, traps; through the XP room, monster pacing (a long
## corridor to back away down, opening into a room for flanking), and south of that the held-monster room (Hold Monster:
## a skeleton, a skeleton guard and a slime, which can't be held), and off the pacing corridor the light room (dark but for one lit sconce; unlit and empty
## sconces, a curse zone at the east end, torches and candles to try, and a slime that fears fire). A sign in the hall and one inside labels each.
## "NOT BUILT YET" stations are empty rooms waiting for their system.
##
## Debug keys (scripts/debug/test_room_tools.gd, H shows them in the game): G god mode, R refill HP and mana, X +500 XP,
## U level up, Z kill all monsters, V spawn a monster in front, T teleport to a station, B banter, N fog, J screen shake,
## and for monster pacing O (which value), [ and ] (lower, raise), Y (reset from the files), ; (a pack of three ahead);
## 9 holds the monster in front (no roll, no mana), 0 frees every held monster; = burns every lit light down to its last seconds.


const MAP := [
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 0
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 6, 1, 7, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 1
	[1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],  # 2
	[1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],  # 3
	[1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],  # 4
	[1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],  # 5
	[1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],  # 6
	[1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],  # 7
	[1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],  # 8
	[1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],  # 9
	[1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1],  # 10
	[1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1],  # 11
	[1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],  # 12
	[1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],  # 13
	[1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],  # 14
	[1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],  # 15
	[1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],  # 16
	[1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1],  # 17
	[1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 1, 1],  # 18
	[1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 1, 1],  # 19
	[1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 1, 1],  # 20
	[1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 1, 1],  # 21
	[1, 1, 6, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 1, 1],  # 22
	[1, 1, 1, 0, 1, 1, 0, 1, 1, 1, 1, 2, 1, 1, 1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 1, 1],  # 23
	[1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 1, 1],  # 24
	[1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1],  # 25
	[1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 0, 2, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1],  # 26
	[1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1],  # 27
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 28
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1],  # 29
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1],  # 30
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 1],  # 31
	[1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1],  # 32
	[1, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1],  # 33
	[1, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1],  # 34
	[1, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 35
	[1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1],  # 36
	[1, 1, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 0, 0, 1],  # 37
	[1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1],  # 38
	[1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1],  # 39
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1],  # 40  The slime swarm: a door down from the held room.
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1],  # 41  The slime swarm (rows 41-49).
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1],  # 42
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1],  # 43
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1],  # 44
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1],  # 45
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1],  # 46  A door (25,46) and a one-tile corridor (31,46): merging stops at both.
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1],  # 47
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1],  # 48
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1],  # 49  The door (11,49) down to the skull slug.
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 50  The skull slug's den (rows 50-57), under the horror's pen.
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1],  # 51
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 5, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1],  # 52
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1],  # 53  A way down (23,53) to the Iron Gauntlet's passage.
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1],  # 54
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 55
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 56  The Iron Gauntlet's passage: its tunnel is the east end.
	[1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 57
	[1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1],  # 58
]

const START_TILE := Vector2i(20, 14)
const START_FACING := 0

# Wall sconces as Vector4i(x, z, side, state): 0 lit, 1 unlit with a torch, 2 an empty bracket (see DungeonMap.TORCHES). The light room's
# are at the end: two of each dark kind and a lit one, for lighting, taking and hanging torches.
const TORCHES := [
	Vector4i(26, 56, 0, 0),   # The Iron Gauntlet's passage.
	Vector4i(35, 5, 1, 0),   # The weapon quality station.
	Vector4i(38, 5, 3, 0),
	Vector4i(36, 30, 1, 0),   # The limbs' room, off the pacing room.
	Vector4i(38, 33, 3, 0),
	Vector4i(37, 39, 2, 0),   # The trap-shut room.
	Vector4i(24, 52, 2, 0),   # The double tap: its corridor and its room.
	Vector4i(33, 51, 0, 0),
	Vector4i(4, 53, 1, 0),   # The skull slug's den.
	Vector4i(18, 53, 3, 0),
	Vector4i(8, 57, 2, 0),
	Vector4i(14, 57, 2, 0),
	Vector4i(8, 50, 0, 0),
	Vector4i(14, 50, 0, 0),
	Vector4i(4, 44, 1, 0),   # The horror's pen (south of the light room): lit, so he can be watched.
	Vector4i(18, 44, 3, 0),
	Vector4i(13, 48, 2, 0),
	Vector4i(3, 12, 0, 0),
	Vector4i(9, 12, 0, 0),
	Vector4i(14, 12, 0, 0),
	Vector4i(20, 12, 0, 0),
	Vector4i(25, 12, 0, 0),
	Vector4i(31, 12, 0, 0),
	Vector4i(5, 16, 2, 0),
	Vector4i(9, 16, 2, 0),
	Vector4i(15, 16, 2, 0),
	Vector4i(20, 16, 2, 0),
	Vector4i(26, 16, 2, 0),
	Vector4i(31, 16, 2, 0),
	Vector4i(36, 16, 2, 0),
	Vector4i(1, 13, 1, 0),
	Vector4i(38, 15, 3, 0),
	Vector4i(9, 2, 0, 0),
	Vector4i(13, 3, 1, 0),
	Vector4i(21, 3, 3, 0),
	Vector4i(24, 2, 0, 0),
	Vector4i(32, 2, 0, 0),
	Vector4i(3, 20, 3, 0),
	Vector4i(3, 25, 3, 0),
	Vector4i(7, 18, 0, 0),
	Vector4i(15, 18, 0, 0),
	Vector4i(6, 25, 1, 0),
	Vector4i(16, 25, 3, 0),
	Vector4i(23, 18, 0, 0),
	Vector4i(18, 22, 1, 0),
	Vector4i(24, 22, 3, 0),
	Vector4i(30, 20, 3, 0),
	Vector4i(31, 26, 0, 0),    # The sealed pen.
	Vector4i(26, 20, 1, 0),
	Vector4i(32, 20, 1, 0),
	Vector4i(36, 20, 3, 0),
	Vector4i(8, 10, 2, 0),
	Vector4i(8, 31, 0, 0),
	Vector4i(16, 31, 2, 0),
	Vector4i(25, 29, 0, 0),
	Vector4i(31, 34, 2, 0),
	Vector4i(25, 36, 0, 0),
	Vector4i(31, 39, 2, 0),
	Vector4i(29, 41, 0, 0),    # The slime swarm.
	Vector4i(33, 49, 2, 0),
	Vector4i(9, 33, 0, 1),    # The light room: unlit, holding a torch.
	Vector4i(6, 36, 1, 1),    # Unlit, holding a torch.
	Vector4i(15, 33, 0, 2),   # An empty bracket.
	Vector4i(19, 36, 3, 2),   # An empty bracket.
	Vector4i(9, 38, 2, 0),    # Lit (far from the zone: a wall torch within 2 tiles of its haze goes out too).
]

# The light room's curse zone: its east end (x 14-19, z 35-38), where the slime waits. Flames die in it: held torches and candles sputter and go
# out, sconces will not light, a torch dropped there fizzles; a Bless makes a 20 s pocket; the backslash key lifts it or puts it back (a puzzle effect
# does the same on a real level).
const CURSE_ZONES := [
	{"id": "light_room", "tiles": [
		Vector2i(14, 35), Vector2i(15, 35), Vector2i(16, 35), Vector2i(17, 35), Vector2i(18, 35), Vector2i(19, 35),
		Vector2i(14, 36), Vector2i(15, 36), Vector2i(16, 36), Vector2i(17, 36), Vector2i(18, 36), Vector2i(19, 36),
		Vector2i(14, 37), Vector2i(15, 37), Vector2i(16, 37), Vector2i(17, 37), Vector2i(18, 37), Vector2i(19, 37),
		Vector2i(14, 38), Vector2i(15, 38), Vector2i(16, 38), Vector2i(17, 38), Vector2i(18, 38), Vector2i(19, 38),
	]},
]

# The corrupted wall of the wall-types station: one Bless burns it away.
const CORRUPTION := {
	Vector2i(18, 1): 1,
}

# The sealed pen (T: Sealed pen): step in and both doors seal; kill what is inside and they open, and a reliquary rises.
const AREAS := [
	{"id": "pen", "rect": Rect2i(30, 26, 5, 2)},
	{"id": "double_room", "rect": Rect2i(30, 51, 5, 4)},  # The double tap (T: Double tap).
	{"id": "shut_room", "rect": Rect2i(36, 36, 3, 4)},  # The trap-shut ambush (T: Trap shut).
]
# The brazier station (T: Braziers): light both and the ward on the closet door east of them breaks.
const BRAZIERS := [
	{"cell": Vector2i(15, 25), "group": "ward", "lit": false},
	{"cell": Vector2i(15, 27), "group": "ward", "lit": false},
	{"cell": Vector2i(2, 33), "group": "rune_room", "lit": true},    # The rune room: snuff both...
	{"cell": Vector2i(4, 35), "group": "rune_room", "lit": true},
]
# ...and put every light away: runes show on the south wall (T: Runes). Touch them and it opens onto a closet.
const RUNES := [
	{"id": "test_runes", "cell": Vector2i(3, 35), "side": 2},
]
# The altars (T: Altars): one takes any bone, one only the skull. Each raises a reliquary.
const REMAINS := [
	# Against the hall's south wall: one of each kind, and two left to chance (F7 makes them all whole again).
	{"cell": Vector2i(13, 16), "side": 2, "look": 1, "kind": "items", "items": [{"def": "res://data/items/healing_potion.tres"}, {"def": "res://data/items/stale_bread.tres", "count": 2}]},
	{"cell": Vector2i(14, 16), "side": 2, "look": 4, "kind": "note", "text": "If you find me, take the boots. They pinch. I should have said so sooner."},
	{"cell": Vector2i(16, 16), "side": 2, "look": 3, "kind": "nothing"},
	{"cell": Vector2i(17, 16), "side": 2, "look": 2, "kind": "bite"},
	{"cell": Vector2i(18, 16), "side": 2, "look": 1},
	{"cell": Vector2i(19, 16), "side": 2, "look": 4},
	{"cell": Vector2i(25, 16), "side": 2, "look": 2, "kind": "sits_up"},
]
const ALTARS := [
	{"cell": Vector2i(9, 27), "tag": "bone"},
	{"cell": Vector2i(13, 27), "def": "res://data/items/skull.tres"},
]

## Both walls at the wall types station count as hiding a room, to try the XP.
const SECRETS := [Vector2i(16, 1), Vector2i(18, 1), Vector2i(20, 1)]
const PUZZLES := [
	{"id": "bone_altar", "when": [{"kind": "item_on_altar", "cell": Vector2i(9, 27), "tag": "bone"}], "then": [
		{"kind": "raise_reliquary", "cell": Vector2i(8, 27), "items": [{"def": "res://data/items/healing_potion.tres"}]},
		{"kind": "sound", "name": "rumble"},
		{"kind": "message", "text": "Stone grinds up beside the altar."},
	]},
	{"id": "skull_altar", "when": [{"kind": "item_on_altar", "cell": Vector2i(13, 27), "def": "res://data/items/skull.tres"}], "then": [
		{"kind": "raise_reliquary", "cell": Vector2i(12, 27), "items": [{"def": "res://data/items/mana_potion.tres"}]},
		{"kind": "sound", "name": "rumble"},
		{"kind": "message", "text": "Stone grinds up beside the altar."},
	]},
	{"id": "rune_reading", "when": [{"kind": "runes_read", "id": "test_runes"}], "then": [
		{"kind": "set_flag", "name": "puzzle.runes.read"},
	]},
	{"id": "brazier_ward", "when": [{"kind": "braziers", "group": "ward", "lit": true}], "then": [
		{"kind": "open_door", "id": "brazier_door"},
		{"kind": "message", "text": "The ward on the door breaks."},
	]},
	{"id": "pen_seal", "quiet": true, "when": [{"kind": "party_in", "area": "pen"}], "then": [
		{"kind": "seal_area", "area": "pen"},
		{"kind": "set_flag", "name": "puzzle.pen.sealed"},
		{"kind": "message", "text": "The doors slam and seal."},
	]},
	{"id": "pen_purged", "when": [{"kind": "flag", "name": "puzzle.pen.sealed"}, {"kind": "monsters_dead", "area": "pen"}], "then": [
		{"kind": "unseal_area", "area": "pen"},
		{"kind": "raise_reliquary", "cell": Vector2i(31, 27), "items": [{"def": "res://data/items/healing_potion.tres", "count": 2}]},
		{"kind": "sound", "name": "rumble"},
		{"kind": "message", "text": "The seals crumble. Stone grinds up."},
	]},
]

# The traps station: one bear trap already armed, and a skeleton at the far end to lure onto it (T: Traps, then step back).
const ARMED_TRAPS := [
	{"cell": Vector2i(34, 20), "def": "res://data/items/bear_trap.tres"},
]

# The puzzle room: the plate and the lever both hold this door open. The war hammer beside the plate is heavy enough to hold it; the
# dagger is not.
const DOOR_IDS := {
	Vector2i(11, 23): "puzzle_door",
	Vector2i(17, 26): "brazier_door",
	Vector2i(29, 52): "double_gate",
}

const PLATES := [
	{"cell": Vector2i(8, 20), "target": "puzzle_door"},
]

const LEVERS := [
	{"cell": Vector2i(16, 19), "side": 3, "target": "puzzle_door"},
	{"cell": Vector2i(28, 52), "side": 0, "target": "double_gate"},
]

const STRUCTURES := [
	{"cell": Vector2i(29, 56), "kind": "tunnel", "side": 3},  # The Iron Gauntlet's.
	{"cell": Vector2i(14, 2), "kind": "alcove", "side": 0},      # An honest skull arch, to compare with...
	{"cell": Vector2i(21, 4), "kind": "skull_jewel", "side": 3, "loot": "res://data/items/blood_stone.tres"},  # The gambling skulls (T: Skulls), along the east wall.
	{"cell": Vector2i(21, 6), "kind": "skull_bomb", "side": 3, "loot": "res://data/items/ember_stone.tres"},
	{"cell": Vector2i(21, 8), "kind": "skull_lamp", "side": 3},
	{"cell": Vector2i(20, 2), "kind": "skull_door", "side": 0},  # ...the secret door (T: Secret door): a closet behind it.
	{"cell": Vector2i(3, 21), "kind": "arch", "axis": "z"},  # In the ambush corridor: cast a spell past it and press P to compare shadows.
	{"cell": Vector2i(21, 21), "kind": "campfire"},  # The campfire station: fire, spit and four bedrolls (scripts/camp_site.gd).
	{"cell": Vector2i(10, 14), "kind": "tentacle_drain", "tentacle": true},  # Floor drains (scripts/drain_site.gd): this one has a tentacle that pokes up when the party is 2 to 4 tiles away and facing it...
	{"cell": Vector2i(30, 14), "kind": "tentacle_drain", "tentacle": false},  # ...and this one is only a drain.
	{"cell": Vector2i(21, 20), "kind": "camp_spot"},  # Old ash where the party rests: a camp here is rarely disturbed (7h.4 will roll for it).
]

# The item table: one of every item in data/items, in rows (the third row, y 8, takes what did not fit in two). (Add new items here when they exist.)
const ITEMS := [
	{"cell": Vector2i(20, 1), "def": "res://data/items/healing_potion.tres", "count": 2},  # Behind the secret door.
	{"cell": Vector2i(24, 8), "def": "res://data/items/threadbare_robes.tres"},
	{"cell": Vector2i(24, 4), "def": "res://data/items/dagger.tres"},
	{"cell": Vector2i(25, 4), "def": "res://data/items/darts.tres"},
	{"cell": Vector2i(26, 4), "def": "res://data/items/dried_meat.tres"},
	{"cell": Vector2i(27, 4), "def": "res://data/items/hard_cheese.tres"},
	{"cell": Vector2i(28, 4), "def": "res://data/items/healing_potion.tres"},
	{"cell": Vector2i(29, 4), "def": "res://data/items/holy_symbol.tres"},
	{"cell": Vector2i(30, 4), "def": "res://data/items/key.tres"},
	{"cell": Vector2i(31, 4), "def": "res://data/items/leather_armour.tres"},
	{"cell": Vector2i(32, 4), "def": "res://data/items/mace.tres"},
	{"cell": Vector2i(24, 6), "def": "res://data/items/mouldy_bread.tres"},
	{"cell": Vector2i(25, 6), "def": "res://data/items/scroll.tres"},
	{"cell": Vector2i(26, 6), "def": "res://data/items/scroll_resurrection.tres"},
	{"cell": Vector2i(27, 6), "def": "res://data/items/short_sword.tres"},
	{"cell": Vector2i(28, 6), "def": "res://data/items/spellbook.tres"},
	{"cell": Vector2i(29, 6), "def": "res://data/items/stale_bread.tres"},
	{"cell": Vector2i(30, 6), "def": "res://data/items/war_hammer.tres"},
	{"cell": Vector2i(31, 6), "def": "res://data/items/withered_apple.tres"},
	{"cell": Vector2i(32, 6), "def": "res://data/items/long_sword.tres"},
	{"cell": Vector2i(33, 6), "def": "res://data/items/flail.tres"},
	{"cell": Vector2i(33, 4), "def": "res://data/items/slingshot.tres"},
	{"cell": Vector2i(23, 6), "def": "res://data/items/bow.tres"},
	{"cell": Vector2i(23, 6), "def": "res://data/items/quiver.tres"},
	{"cell": Vector2i(23, 6), "def": "res://data/items/shield.tres"},
	{"cell": Vector2i(23, 6), "def": "res://data/items/scroll_holy_light.tres"},
	{"cell": Vector2i(24, 5), "def": "res://data/items/raw_rat_meat.tres"},
	{"cell": Vector2i(23, 5), "def": "res://data/items/arrow.tres", "count": 20},
	{"cell": Vector2i(23, 4), "def": "res://data/items/stone.tres", "count": 20},
	{"cell": Vector2i(24, 2), "def": "res://data/items/bear_trap.tres", "count": 2},
	{"cell": Vector2i(25, 2), "def": "res://data/items/oil_flask.tres", "count": 3},
	{"cell": Vector2i(26, 2), "def": "res://data/items/mana_potion.tres", "count": 3},
	{"cell": Vector2i(33, 22), "def": "res://data/items/bear_trap.tres", "count": 2},  # The traps station.
	{"cell": Vector2i(11, 26), "def": "res://data/items/healing_potion.tres"},
	{"cell": Vector2i(7, 20), "def": "res://data/items/war_hammer.tres"},   # Heavy enough for the plate...
	{"cell": Vector2i(9, 20), "def": "res://data/items/dagger.tres"},       # ...and this is not.
	{"cell": Vector2i(19, 26), "def": "res://data/items/mana_potion.tres"},  # The warded closet.
	{"cell": Vector2i(3, 37), "def": "res://data/items/healing_potion.tres"},  # Behind the rune wall.
	{"cell": Vector2i(23, 2), "def": "res://data/items/torch.tres"},
	{"cell": Vector2i(27, 2), "def": "res://data/items/bone.tres", "count": 3},
	{"cell": Vector2i(28, 3), "def": "res://data/items/skull.tres"},
	{"cell": Vector2i(10, 26), "def": "res://data/items/bone.tres", "count": 2},   # The altars' offerings, beside them.
	{"cell": Vector2i(12, 26), "def": "res://data/items/skull.tres"},
	{"cell": Vector2i(23, 3), "def": "res://data/items/candle.tres"},
	{"cell": Vector2i(24, 9), "def": "res://data/items/skull_lamp.tres"},
	{"cell": Vector2i(25, 9), "def": "res://data/items/blood_stone.tres"},
	{"cell": Vector2i(26, 9), "def": "res://data/items/ember_stone.tres"},
	{"cell": Vector2i(27, 9), "def": "res://data/items/pale_stone.tres"},
	{"cell": Vector2i(26, 3), "def": "res://data/items/charm.tres"},
	# The class items (T: Class items): each works for one class only. F3 puts that class in the party, with its item in the pack.
	{"cell": Vector2i(29, 3), "def": "res://data/items/lute.tres"},
	{"cell": Vector2i(30, 3), "def": "res://data/items/magic_lute.tres"},
	{"cell": Vector2i(31, 3), "def": "res://data/items/bone_sceptre.tres"},
	{"cell": Vector2i(32, 3), "def": "res://data/items/bearskin.tres"},
	{"cell": Vector2i(33, 3), "def": "res://data/items/hand_wraps.tres"},
	# ...and the other eight, behind the station (turn round).
	{"cell": Vector2i(26, 5), "def": "res://data/items/captains_shield.tres"},
	{"cell": Vector2i(27, 5), "def": "res://data/items/blessed_censer.tres"},
	{"cell": Vector2i(28, 5), "def": "res://data/items/antler_staff.tres"},
	{"cell": Vector2i(29, 5), "def": "res://data/items/oathblade.tres"},
	{"cell": Vector2i(30, 5), "def": "res://data/items/shadow_cloak.tres"},
	{"cell": Vector2i(31, 5), "def": "res://data/items/long_bow.tres"},
	{"cell": Vector2i(32, 5), "def": "res://data/items/wizards_staff.tres"},
	{"cell": Vector2i(33, 5), "def": "res://data/items/runed_blade.tres"},
	# Armour, light to heavy (T: Armour).
	{"cell": Vector2i(30, 8), "def": "res://data/items/studded_leather.tres"},
	{"cell": Vector2i(31, 8), "def": "res://data/items/chainmail.tres"},
	{"cell": Vector2i(32, 8), "def": "res://data/items/plate_armour.tres"},
	{"cell": Vector2i(33, 8), "def": "res://data/items/warded_robes.tres"},
	# The shared weapons (T: Shared weapons).
	{"cell": Vector2i(24, 7), "def": "res://data/items/spear.tres"},
	{"cell": Vector2i(25, 7), "def": "res://data/items/greatsword.tres"},
	{"cell": Vector2i(26, 7), "def": "res://data/items/great_axe.tres"},
	{"cell": Vector2i(27, 7), "def": "res://data/items/rapier.tres"},
	{"cell": Vector2i(28, 7), "def": "res://data/items/throwing_axe.tres", "count": 3},
	{"cell": Vector2i(29, 7), "def": "res://data/items/crossbow.tres"},
	{"cell": Vector2i(30, 7), "def": "res://data/items/quarterstaff.tres"},
	{"cell": Vector2i(29, 8), "def": "res://data/items/bolt.tres", "count": 20},
	{"cell": Vector2i(26, 8), "def": "res://data/items/buckler.tres"},  # The shields: to the left of the Shared weapons station.
	{"cell": Vector2i(25, 8), "def": "res://data/items/tower_shield.tres"},
	# Something for the head (T: Armour, the row behind).
	{"cell": Vector2i(31, 7), "def": "res://data/items/leather_cap.tres"},
	{"cell": Vector2i(32, 7), "def": "res://data/items/iron_helm.tres"},
	{"cell": Vector2i(33, 7), "def": "res://data/items/hood.tres"},
	# The rest of the body, in one pile (T: Worn gear. I: the inventory shows it as the floor in front).
	{"cell": Vector2i(32, 10), "def": "res://data/items/chain_leggings.tres"},
	{"cell": Vector2i(32, 10), "def": "res://data/items/hobnailed_boots.tres"},
	{"cell": Vector2i(32, 10), "def": "res://data/items/iron_gauntlets.tres"},
	{"cell": Vector2i(32, 10), "def": "res://data/items/rat_fur_cloak.tres"},
	{"cell": Vector2i(32, 10), "def": "res://data/items/quartz_pendant.tres"},
	{"cell": Vector2i(32, 10), "def": "res://data/items/moonstone_ring.tres"},
	{"cell": Vector2i(32, 10), "def": "res://data/items/bone_ring.tres"},
	{"cell": Vector2i(32, 10), "def": "res://data/items/copper_ring.tres"},
	{"cell": Vector2i(31, 10), "def": "res://data/items/leather_leggings.tres"},
	{"cell": Vector2i(31, 10), "def": "res://data/items/leather_boots.tres"},
	{"cell": Vector2i(31, 10), "def": "res://data/items/leather_gloves.tres"},
	{"cell": Vector2i(31, 10), "def": "res://data/items/travel_cloak.tres"},
	{"cell": Vector2i(31, 10), "def": "res://data/items/tooth_necklace.tres"},
	{"cell": Vector2i(31, 10), "def": "res://data/items/iron_ring.tres"},
	{"cell": Vector2i(31, 10), "def": "res://data/items/iron_ring.tres"},
	# Weapon quality (T: Weapon quality): Rusted, Plain and Fine nearest, then the four enchantments, the three curses, and what casters and the Monk hold.
	{"cell": Vector2i(35, 6), "def": "res://data/items/mace.tres", "quality": "rusted"},
	{"cell": Vector2i(36, 6), "def": "res://data/items/mace.tres"},
	{"cell": Vector2i(37, 6), "def": "res://data/items/mace.tres", "quality": "fine"},
	{"cell": Vector2i(38, 6), "def": "res://data/items/bow.tres", "quality": "rusted"},
	{"cell": Vector2i(35, 5), "def": "res://data/items/mace.tres", "quality": "enchanted", "effect": "burning"},
	{"cell": Vector2i(36, 5), "def": "res://data/items/mace.tres", "quality": "enchanted", "effect": "keen"},
	{"cell": Vector2i(37, 5), "def": "res://data/items/mace.tres", "quality": "enchanted", "effect": "chilling"},
	{"cell": Vector2i(38, 5), "def": "res://data/items/mace.tres", "quality": "enchanted", "effect": "thirsty"},
	{"cell": Vector2i(35, 4), "def": "res://data/items/mace.tres", "quality": "fine", "curse": "baleful"},
	{"cell": Vector2i(36, 4), "def": "res://data/items/mace.tres", "quality": "fine", "curse": "grasping"},
	{"cell": Vector2i(37, 4), "def": "res://data/items/mace.tres", "quality": "enchanted", "effect": "keen", "curse": "stifling"},
	{"cell": Vector2i(35, 3), "def": "res://data/items/spellbook.tres", "quality": "fine"},
	{"cell": Vector2i(36, 3), "def": "res://data/items/holy_symbol.tres", "quality": "enchanted", "effect": "thrifty"},
	{"cell": Vector2i(37, 3), "def": "res://data/items/charm.tres", "quality": "enchanted", "effect": "keen"},
	{"cell": Vector2i(38, 3), "def": "res://data/items/charm.tres", "quality": "fine"},
	# A pile right in front of the Item table station (T), for the loot pop-up's "Take all" (right-click it).
	{"cell": Vector2i(28, 9), "def": "res://data/items/healing_potion.tres", "count": 2},
	{"cell": Vector2i(28, 9), "def": "res://data/items/stale_bread.tres", "count": 3},
	{"cell": Vector2i(28, 9), "def": "res://data/items/dagger.tres"},
	{"cell": Vector2i(35, 9), "def": "res://data/items/azure_brand.tres"},  # The Azure Brand: a real legendary (fighter or thief), to look at and use.
	{"cell": Vector2i(36, 9), "def": "res://data/debug/test_legendary.tres"},  # The legendary station: a framework test item (data/debug, debug builds only).
	{"cell": Vector2i(21, 19), "def": "res://data/items/hearth_coal.tres", "count": 3},  # Hearth Coals in the pile in front of the T teleport (with the bedrolls): use one to go to the safe campfire zone (BREAK CAMP at its fire brings the party back).
	{"cell": Vector2i(21, 19), "def": "res://data/items/bedroll.tres", "count": 3},  # The camp survival station: a bedroll right in front of the T teleport.
	{"cell": Vector2i(19, 19), "def": "res://data/items/bedroll.tres"},
	{"cell": Vector2i(22, 19), "def": "res://data/items/raw_rat_meat.tres", "count": 5},  # Camp cooking: raw food to cook on the fire (COOK, or hold it on the cursor and click the fire)...
	{"cell": Vector2i(20, 19), "def": "res://data/items/mouldy_bread.tres", "count": 3},
	{"cell": Vector2i(24, 3), "def": "res://data/items/cooked_rat_meat.tres", "count": 3},  # ...and what it becomes, on the item table.
	{"cell": Vector2i(25, 3), "def": "res://data/items/toasted_bread.tres", "count": 3},
	{"cell": Vector2i(10, 34), "def": "res://data/items/torch.tres", "count": 3},  # The light room.
	{"cell": Vector2i(14, 34), "def": "res://data/items/candle.tres", "count": 5},
	{"cell": Vector2i(12, 35), "def": "res://data/items/oil_flask.tres", "count": 3},  # Flasks of oil: throw at the floor, at the slime, or use on a weapon; light them with a torch, a swing or a Fireball.
	{"cell": Vector2i(9, 36), "def": "res://data/items/bear_trap.tres"},               # ...and a trap, for the best trick: a held monster on a slick.
]

# The combat arena. (V spawns more.)
const MONSTERS := [
	{"cell": Vector2i(30, 56), "def": "res://data/monsters/gauntlet.tres"},  # In the wall at the end of its passage, behind the tunnel.
	{"cell": Vector2i(4, 4), "def": "res://data/monsters/skeleton.tres"},
	{"cell": Vector2i(8, 4), "def": "res://data/monsters/slime.tres"},
	{"cell": Vector2i(5, 7), "def": "res://data/monsters/skeleton_guard.tres"},
	{"cell": Vector2i(9, 7), "def": "res://data/monsters/slime_acid.tres"},
	{"cell": Vector2i(11, 5), "def": "res://data/monsters/plague_rat.tres"},
	{"cell": Vector2i(7, 5), "def": "res://data/monsters/zombie.tres"},
	{"cell": Vector2i(9, 5), "def": "res://data/monsters/goblin.tres"},  # Fodder: weak, quick, a spear jab.
	{"cell": Vector2i(6, 8), "def": "res://data/monsters/halberdier.tres"},  # Reach: it stabs from two tiles away down a clear line.
	{"cell": Vector2i(3, 8), "def": "res://data/monsters/spider.tres"},  # Fast, a venomous bite (the food sickness, 25%).
	{"cell": Vector2i(10, 3), "def": "res://data/monsters/knight.tres"},  # The heavy one: slow, armoured (defence 5), a greatsword chop.
	{"cell": Vector2i(10, 8), "def": "res://data/monsters/troll.tres"},  # The Troll: a huge club, slow; he shouts when he sees the party (T "Troll" faces him from 2 tiles), and at a quarter health his belly bursts and sprays acid.

	{"cell": Vector2i(7, 3), "def": "res://data/monsters/red_shaman.tres"},
	{"cell": Vector2i(4, 9), "def": "res://data/monsters/goblin.tres", "holds": true},  # Blood on hits (T "Blood" faces him): a blade marks the floor and wall, a mace splashes the view.  # A caster: a bolt from up to 4 tiles away down a clear line.
	# The held-monster room: different hold resistances (skeleton 35%, guard 45%, slime immune).
	{"cell": Vector2i(25, 39), "def": "res://data/monsters/skeleton.tres"},
	{"cell": Vector2i(28, 39), "def": "res://data/monsters/skeleton_guard.tres"},
	{"cell": Vector2i(31, 39), "def": "res://data/monsters/slime.tres"},
	{"cell": Vector2i(34, 24), "def": "res://data/monsters/skeleton.tres", "holds": true},  # The traps station: lure it onto the armed trap. (It holds its ground: left to wander it walked onto the trap by itself.)
	{"cell": Vector2i(34, 27), "def": "res://data/monsters/skeleton.tres", "holds": true},  # The sealed pen.
	# The slime swarm (scripts/slime_swarm.gd): three touching slimes (they merge into a Megaslimezoid, the SUPER slime, as soon as
	# the party comes near), three Oozes in the south room (a Gloopocalypse), and two lines split by the door and the corridor.
	{"cell": Vector2i(23, 42), "def": "res://data/monsters/swarm_slime.tres", "holds": true},
	{"cell": Vector2i(24, 42), "def": "res://data/monsters/swarm_slime.tres", "holds": true},
	{"cell": Vector2i(23, 43), "def": "res://data/monsters/swarm_slime.tres", "holds": true},
	# The three Oozes start apart (they used to touch and merged into a Gloopocalypse half a second in): they regroup and merge only once the party is near.
	{"cell": Vector2i(23, 49), "def": "res://data/monsters/swarm_ooze.tres", "holds": true},
	{"cell": Vector2i(29, 47), "def": "res://data/monsters/swarm_ooze.tres", "holds": true},
	{"cell": Vector2i(35, 49), "def": "res://data/monsters/swarm_ooze.tres", "holds": true},
	{"cell": Vector2i(25, 45), "def": "res://data/monsters/swarm_slime.tres", "holds": true},
	{"cell": Vector2i(26, 45), "def": "res://data/monsters/swarm_slime.tres", "holds": true},
	{"cell": Vector2i(25, 47), "def": "res://data/monsters/swarm_slime.tres", "holds": true},
	{"cell": Vector2i(31, 45), "def": "res://data/monsters/swarm_slime.tres", "holds": true},
	{"cell": Vector2i(31, 46), "def": "res://data/monsters/swarm_slime.tres", "holds": true},
	{"cell": Vector2i(31, 47), "def": "res://data/monsters/swarm_slime.tres", "holds": true},
	{"cell": Vector2i(18, 38), "def": "res://data/monsters/slime.tres"},
	{"cell": Vector2i(8, 44), "def": "res://data/monsters/horror.tres", "holds": true},  # The tentacled horror, alone in his pen behind the door (8,39), away from the arena's crowd: from up to 3 tiles down a clear line his tentacles drag the party in and hold it (T "Tentacled horror" faces him from 3 tiles).
	{"cell": Vector2i(11, 55), "def": "res://data/monsters/skullslug.tres", "holds": true},  # The skull slug, in its hole in the den's floor: two tiles from it, it bursts out.
	{"cell": Vector2i(15, 45), "def": "res://data/monsters/slug.tres", "holds": true},  # The giant slug (the slime level's monster), at the far end of the horror's pen (T "Giant slug" faces him from 3 tiles).  # The light room: it fears fire (a torch's hit makes it recoil).
]

const SIGNS := [
	{"cell": Vector2i(34, 30), "side": 3, "text": "AMBUSH
LIMBS"},
	{"cell": Vector2i(34, 38), "side": 3, "text": "TRAP SHUT"},
	{"cell": Vector2i(22, 52), "side": 0, "text": "DOUBLE TAP
WALK EAST, THEN
PULL THE LEVER"},
	{"cell": Vector2i(1, 14), "side": 1, "text": "TEST ROOM
H = HELP
F12 = LEAVE"},
	{"cell": Vector2i(38, 14), "side": 3, "text": "T = TELEPORT
V = SPAWN"},
	{"cell": Vector2i(7, 12), "side": 0, "text": "COMBAT ARENA"},
	{"cell": Vector2i(10, 10), "side": 2, "text": "THE TROLL
HE SHOUTS WHEN HE SEES YOU"},
	{"cell": Vector2i(18, 12), "side": 0, "text": "WALL TYPES"},
	{"cell": Vector2i(10, 12), "side": 0, "text": "FLOOR DRAINS
STAND BACK AND FACE IT"},
	{"cell": Vector2i(30, 12), "side": 0, "text": "A PLAIN DRAIN"},
	{"cell": Vector2i(29, 12), "side": 0, "text": "ITEM TABLE"},
	{"cell": Vector2i(35, 12), "side": 0, "text": "LEGENDARY ITEMS
AZURE BRAND: FLAME BLADE
(FIGHTER OR THIEF)
TEST BLADE: THE HOOKS
V FOR A TARGET"},
	{"cell": Vector2i(4, 16), "side": 2, "text": "AMBUSH
CORRIDOR"},
	{"cell": Vector2i(12, 16), "side": 2, "text": "PUZZLE ROOM"},
	{"cell": Vector2i(22, 16), "side": 2, "text": "CAMP SURVIVAL
USE A BEDROLL TO CAMP
RAW FOOD NEARBY: COOK IT
, WOUNDS THE PARTY
V SPAWNS A MONSTER:
THAT REFUSES THE CAMP"},
	{"cell": Vector2i(29, 16), "side": 2, "text": "XP AND LEVELS
U: +1 LEVEL
. : CAMP, SPEND"},
	{"cell": Vector2i(35, 16), "side": 2, "text": "TRAPS
BEAR TRAP"},
	{"cell": Vector2i(4, 2), "side": 0, "text": "COMBAT ARENA
V SPAWNS MONSTERS"},
	{"cell": Vector2i(15, 2), "side": 0, "text": "< NORMAL
NOTHING HAPPENS"},
	{"cell": Vector2i(17, 2), "side": 0, "text": "< DESTRUCTIBLE
HAMMER OR FIRE"},
	{"cell": Vector2i(19, 2), "side": 0, "text": "< CORRUPTED
ONLY A BLESS"},
	{"cell": Vector2i(21, 2), "side": 0, "text": "< SECRET DOOR
TOUCH THE SKULL"},
	{"cell": Vector2i(21, 9), "side": 3, "text": "SKULLS: JEWEL,
BANG, LAMP.
TOUCH THEM"},
	{"cell": Vector2i(28, 2), "side": 0, "text": "ITEM TABLE
ONE OF EACH
RIGHT-CLICK: WHO TAKES IT"},
	{"cell": Vector2i(31, 2), "side": 0, "text": "CLASS ITEMS
F3: A CLASS WITH
ITS OWN IN THE PACK.
MORE BEHIND YOU"},
	{"cell": Vector2i(36, 2), "side": 0, "text": "WEAPON QUALITY
PICK ONE UP AND
HOVER TO READ IT"},
	{"cell": Vector2i(3, 19), "side": 1, "text": "AMBUSH TILE
AHEAD"},
	{"cell": Vector2i(3, 26), "side": 1, "text": "DEAD END"},
	{"cell": Vector2i(8, 18), "side": 0, "text": "PLATE OPENS THE
DOOR. SO DOES
THE LEVER."},
	{"cell": Vector2i(9, 22), "side": 2, "text": "BRAZIERS: LIGHT
BOTH WITH FIRE OR
A WALL TORCH"},
	{"cell": Vector2i(9, 27), "side": 2, "text": "WHAT THE EARTH
KEEPS, GIVE BACK."},
	{"cell": Vector2i(13, 27), "side": 2, "text": "HE WANTS HIS
FACE AGAIN."},
	{"cell": Vector2i(19, 18), "side": 0, "text": "CAMPFIRE SPOT"},
	{"cell": Vector2i(21, 24), "side": 2, "text": "BEDROLLS BY THE DOOR
. CAMPS WITHOUT ONE
CLICK A BED ON THE
CAMP SCREEN: ITS PACK"},
	{"cell": Vector2i(27, 18), "side": 0, "text": "XP AND LEVELS
U: +1 LEVEL
. : CAMP AND SPEND"},
	{"cell": Vector2i(33, 18), "side": 0, "text": "BEAR TRAP: SET
IT FROM A HAND.
LURE ONE ON."},
	{"cell": Vector2i(28, 27), "side": 3, "text": "SEALED PEN
STEP IN: IT SEALS
KILL TO GET OUT"},
	{"cell": Vector2i(2, 34), "side": 1, "text": "WHAT THE LIGHT
HIDES."},
	{"cell": Vector2i(4, 31), "side": 1, "text": "MONSTER PACING
; = PACK AHEAD
O [ ] Y = TUNE"},
	{"cell": Vector2i(26, 29), "side": 0, "text": "OPEN ROOM
FLANKING"},
	{"cell": Vector2i(36, 42), "side": 3, "text": "SLIME SWARM
NEAR SLIMES REGROUP
TOUCHING ONES MERGE
DOORS STOP IT"},
	{"cell": Vector2i(10, 50), "side": 0, "text": "SKULL SLUG
WAITS IN ITS HOLE
CRUSH THE SKULL"},
	{"cell": Vector2i(22, 37), "side": 1, "text": "HELD MONSTER
9 = HOLD AHEAD
0 = FREE ALL"},
	{"cell": Vector2i(30, 24), "side": 3, "text": "PACING
SOUTH"},
	{"cell": Vector2i(13, 31), "side": 2, "text": "LIGHT AND DARK
SOUTH"},
	{"cell": Vector2i(14, 38), "side": 2, "text": "CURSE ZONE
FLAMES DIE HERE
BLESS: 20 S POCKET
\\ LIFTS IT"},
	{"cell": Vector2i(8, 33), "side": 0, "text": "LIGHT AND DARK
SCONCES: RIGHT-CLICK
LIGHTS, CLICK TAKES
OR HANGS A TORCH
= BURNS LIGHTS DOWN"},
]

# An ambush (the format is in scripts/ambush_field.gd): the cracked wall beside the trigger bursts. The test room's tools arm it again
# when it is beaten and the party has left the corridor, and F11 springs it.
const AMBUSHES := [
	{"id": "test_corridor", 
		"clues": [{"kind": "claws", "cell": Vector2i(3, 23), "side": 3}, {"kind": "mortar", "cell": Vector2i(3, 22), "side": 1}, {"kind": "scrape"}],
		"triggers": [Vector2i(3, 22)], "wall": Vector2i(2, 22), "text": "The wall bursts. Something steps out.", "monsters": [
		{"cell": Vector2i(2, 22), "def": "res://data/monsters/skeleton.tres"},
		{"cell": Vector2i(3, 24), "def": "res://data/monsters/slime.tres"},
	]},
	# The two ambush monsters (7d.3), a room each end: the giant hand out of the north wall, three tentacles round the party in the south.
	{"id": "test_hand", 
		"clues": [{"kind": "claws", "cell": Vector2i(37, 29), "side": 0}, {"kind": "drag", "cell": Vector2i(37, 29), "axis": "z"}, {"kind": "mortar", "cell": Vector2i(37, 29), "side": 0}, {"kind": "scrape"}],
		"triggers": [Vector2i(37, 29)], "wall": Vector2i(37, 28), "lock": "grab", "text": "The wall gives way. A hand reaches out.", "monsters": [
		{"cell": Vector2i(37, 28), "def": "res://data/monsters/giant_hand.tres"},
	]},
	# Trap shut (7d.4): its one door slams and takes the curse seal until both rats are dead.
	{"id": "test_shut", 
		"clues": [{"kind": "bones", "cell": Vector2i(38, 37), "side": 3}, {"kind": "scrape"}],
		"triggers": [Vector2i(37, 37)], "lock": "shut", "area": "shut_room", "text": "The door slams. Something scurries.", "monsters": [
		{"cell": Vector2i(38, 39), "def": "res://data/monsters/plague_rat.tres"},
		{"cell": Vector2i(38, 36), "def": "res://data/monsters/plague_rat.tres"},
	]},
	# The double tap (7d.5b): a fake-out in the corridor, then, through the gate, the real one with no warning. Each time it is armed again
	# the bang is the next kind (test_room_tools.gd): skull, bat, wall.
	{"id": "test_fake", "triggers": [Vector2i(26, 52)], "fake": "skull", "at": {"cell": Vector2i(26, 52), "side": 0}, "monsters": []},
	{"id": "test_double", "after": "test_fake",
		"clues": [{"kind": "bones", "cell": Vector2i(34, 53), "side": 3}, {"kind": "drag", "cell": Vector2i(31, 53), "axis": "x"}, {"kind": "mortar", "cell": Vector2i(31, 51), "side": 0}, {"kind": "scrape"}],
		"triggers": [Vector2i(32, 51), Vector2i(32, 52), Vector2i(32, 53), Vector2i(32, 54)], "lock": "shut", "area": "double_room", "text": "The gate drops. The floor heaves.", "monsters": [
		{"beside": "front", "def": "res://data/monsters/tentacle.tres"},
		{"beside": "left", "def": "res://data/monsters/tentacle.tres"},
		{"beside": "right", "def": "res://data/monsters/tentacle.tres"},
	]},
	{"id": "test_tentacles", 
		"clues": [{"kind": "bones", "cell": Vector2i(37, 34), "side": 2}, {"kind": "drag", "cell": Vector2i(37, 33), "axis": "x"}, {"kind": "mortar", "cell": Vector2i(37, 34), "side": 2}, {"kind": "scrape"}],
		"triggers": [Vector2i(37, 33)], "text": "The floor heaves. Things come up.", "monsters": [
		{"beside": "front", "def": "res://data/monsters/tentacle.tres"},
		{"beside": "left", "def": "res://data/monsters/tentacle.tres"},
		{"beside": "right", "def": "res://data/monsters/tentacle.tres"},
	]},
]

const STATIONS := [
	{"name": "Hall", "cell": Vector2i(20, 14), "facing": 0},
	{"name": "Remains", "cell": Vector2i(16, 14), "facing": 2},  # Step on and click. Along the wall from the west: items, a note, nothing, a bite, two left to chance; further east, by the camp's sign, one that sits up.
	{"name": "Combat arena", "cell": Vector2i(6, 10), "facing": 0},
	{"name": "Troll", "cell": Vector2i(10, 10), "facing": 0},  # Two tiles south of the Troll, facing him: his shout, then his club.
	{"name": "Tentacled horror", "cell": Vector2i(8, 41), "facing": 2},  # In his pen, just inside the door, three tiles north of him and facing him: his grab drags the party in.
	{"name": "Giant slug", "cell": Vector2i(15, 42), "facing": 2},  # In the horror's pen, three tiles north of the slug and facing him.
	{"name": "Skull slug", "cell": Vector2i(11, 51), "facing": 2},  # In its den, facing the hole four tiles away: two steps forward and it bursts out. A mace or the war hammer cracks its skull; blades lose 2.
	{"name": "Blood", "cell": Vector2i(4, 10), "facing": 0},  # Facing a goblin that holds its ground: hit it with a sword (blood on the floor and wall) or the mace (red over the view); the packs hold both.
	{"name": "Wall types", "cell": Vector2i(17, 10), "facing": 0},
	{"name": "Secret door", "cell": Vector2i(20, 3), "facing": 0},  # One step on, click the skull. The arch at (14,2) is an honest one.
	{"name": "Skulls", "cell": Vector2i(20, 6), "facing": 3},  # In front: the one that blows. Left of it a jewel, right of it a lamp.
	{"name": "Item table", "cell": Vector2i(28, 10), "facing": 0},
	{"name": "Class items", "cell": Vector2i(31, 4), "facing": 0},  # The item table's far end: the lutes, the sceptre, the bearskin and the hand wraps. F3 gives a class its own, V puts a target in front.
	{"name": "Shared weapons", "cell": Vector2i(27, 8), "facing": 0},  # A row from the spear to the quarterstaff; the crossbow's bolts lie to the right.
	{"name": "Worn gear", "cell": Vector2i(31, 9), "facing": 2},  # The rest of the body in one pile: leggings, boots, gloves, a cloak, a necklace, two rings. The second of each in the pile to its left.
	{"name": "Armour", "cell": Vector2i(31, 9), "facing": 0},  # Studded leather, chainmail, plate and warded robes in a row. (The class items are further on.)
	{"name": "Weapon quality", "cell": Vector2i(36, 7), "facing": 0},  # The same room, past the legendaries: one of each quality, enchantment and curse. Pick one up and hover to read it, V for a target.
	{"name": "Legendary items", "cell": Vector2i(36, 10), "facing": 0},
	{"name": "Ambush corridor", "cell": Vector2i(3, 18), "facing": 2},
	{"name": "Giant hand", "cell": Vector2i(37, 30), "facing": 0},  # One step forward springs it.
	{"name": "Iron Gauntlet", "cell": Vector2i(25, 56), "facing": 3},  # Down its passage, facing the tunnel: two steps on and it reaches out.
	{"name": "Trap shut", "cell": Vector2i(34, 37), "facing": 3},  # Open the door and go in: the third step springs it.
	{"name": "Double tap", "cell": Vector2i(22, 52), "facing": 3},  # Four steps on a fake-out, then the lever, the gate, and three steps in the real thing.
	{"name": "Tentacles", "cell": Vector2i(37, 32), "facing": 2},  # One step forward springs them.
	{"name": "Puzzle room", "cell": Vector2i(11, 18), "facing": 2},
	{"name": "Campfire", "cell": Vector2i(21, 18), "facing": 2},
	{"name": "XP and levels", "cell": Vector2i(28, 18), "facing": 2},
	{"name": "Traps", "cell": Vector2i(34, 18), "facing": 2},
	{"name": "Monster pacing", "cell": Vector2i(10, 31), "facing": 3},
	{"name": "Floor drains", "cell": Vector2i(6, 14), "facing": 3},
	{"name": "Held monster", "cell": Vector2i(28, 36), "facing": 2},
	{"name": "Abilities", "cell": Vector2i(28, 36), "facing": 2},  # The held monsters' room: click the round mark by the Fighter's name for the test ability.
	{"name": "Corpses", "cell": Vector2i(28, 36), "facing": 2},  # The same room: Z kills everything, and the skeletons leave corpses.
	{"name": "Tracking", "cell": Vector2i(12, 33), "facing": 2},  # The light room, in the dark: F3 makes the Thief a Ranger, Insert fills the quiver and puts a skeleton two tiles ahead.
	{"name": "Songs", "cell": Vector2i(8, 41), "facing": 2},  # The same pen: F3 makes the Thief a Bard, Home plays his next song. The horror's grab stops it.
	{"name": "Rage", "cell": Vector2i(8, 41), "facing": 2},  # The horror's pen: F3 makes the Fighter a Barbarian, F4 fills his rage bar: no tentacle drags the party while it burns, and it breaks a grip.
	{"name": "Judgement and the Vow", "cell": Vector2i(28, 36), "facing": 2},  # The same room: F3 makes the Cleric a Paladin, F1 readies Judgement, then breaks his Vow.
	{"name": "Shapes", "cell": Vector2i(28, 36), "facing": 2},  # The same room: F3 makes the Cleric a Druid, Delete goes through her shapes.
	{"name": "Enchant", "cell": Vector2i(28, 36), "facing": 2},  # The same room: F3 makes the Mage a Spellsword, End enchants his blade.
	{"name": "Dodge", "cell": Vector2i(28, 36), "facing": 2},  # The same room: F3 makes the Fighter a Monk, Page Down puts a goblin in front and makes every dodge sure.
	{"name": "Raise the dead", "cell": Vector2i(28, 36), "facing": 2},  # The same room: F3 makes the Mage a Necromancer, Page Up lays a corpse in front and fills his mana.
	{"name": "Minions", "cell": Vector2i(28, 36), "facing": 2},  # The same room: F2 raises the corpse in front (or a skeleton) as a minion.
	{"name": "Slime swarm", "cell": Vector2i(34, 41), "facing": 1},
	{"name": "Light and dark", "cell": Vector2i(12, 33), "facing": 2},
	{"name": "Sealed pen", "cell": Vector2i(28, 26), "facing": 3},
	{"name": "Braziers", "cell": Vector2i(13, 26), "facing": 3},
	{"name": "Runes", "cell": Vector2i(3, 34), "facing": 2},
	{"name": "Altars", "cell": Vector2i(11, 25), "facing": 2},
]
