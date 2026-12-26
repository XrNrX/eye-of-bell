"""Builds levels/gauntlet.gd, THE GAUNTLET: a playtest level (debug builds only) of six zones in a line, each ending at a camp.

    python tools/level/gen_gauntlet.py      # writes levels/gauntlet.gd and prints what each zone holds

Each zone is one 22x17 block drawn below, left to right: the way in is the left edge of row 8, a portcullis (P) at column 15 opens once the zone is
cleared, and columns 16 to 20 are its camp. Zones 1 to 3 run along the top; a corridor down the right-hand side leads to 4 to 6, which are mirrored
and run back along the bottom. Hand edits to the level are lost when the script is run again.
How hard each zone is (HP, damage and XP) is NOT here: it is data/debug/gauntlet.tres. The controller is scripts/debug/gauntlet.gd.
"""
from collections import Counter, deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "levels" / "gauntlet.gd"
W, H = 22, 17
MON = {"g": "goblin", "r": "plague_rat", "s": "skeleton", "z": "zombie", "m": "red_shaman", "h": "halberdier", "b": "spider", "k": "skeleton_guard",
       "n": "knight", "w": "swarm_slime", "G": "swarm_gloopocalypse", "q": "slug", "t": "troll", "W": "warden"}
TIER = {"goblin": 1, "plague_rat": 1, "skeleton": 1, "swarm_slime": 1, "zombie": 2, "red_shaman": 2, "halberdier": 2, "spider": 2, "skeleton_guard": 2,
        "knight": 2, "slug": 2, "swarm_gloopocalypse": 3, "troll": 3, "warden": 4}
TILE = {"#": 1, "D": 2, "P": 5, "*": 4}

# l lit sconce, u unlit, e empty bracket; C campfire; @ start; letters are monsters (MON); digits are piles (the zone's "items").
ZONES = [
    {"name": "MELEE", "items": {
        1: ["leather_armour", "healing_potion:2", "stale_bread:2"], 2: ["short_sword", "healing_potion:2"], 3: ["mace", "dried_meat:2"],
        4: ["dagger", "torch", "stone:8"], 5: ["healing_potion:2", "mana_potion:2", "torch"], 6: ["hard_cheese:2", "mana_potion"]},
     "map": """
######################
#l...#....l...########
#.g..#..s.....########
#...2D....3...########
#..g.#...s....########
##D#####D#############
#......#.......#.....#
#1....l#..r....#l....#
#@.....#.......P..C...
#......#....z..#.....#
#......#.l....5#.....#
##D#####D#############
#....#........########
#..4.D..r...s.########
#.r..#.....z..########
#l...#..6....l########
######################
"""},
    {"name": "RANGED", "items": {
        1: ["bow", "arrow:12", "slingshot", "stone:12"], 2: ["quiver", "arrow:12"], 3: ["threadbare_robes", "mana_potion:2", "darts:5"],
        4: ["healing_potion:3", "dried_meat:2"], 5: ["leather_armour", "arrow:20", "stone:8"], 6: ["healing_potion:2", "mana_potion", "hard_cheese:2"]},
     "map": """
######################
#l.......g..ml########
#.####.####.#.########
#.#..#.#.2#.#.########
#.#..D.#m.D.#.########
#.####.####.#.########
#1..........#..#.....#
#.......h...l..#l....#
D......g.......P..C...
#.......h......#.....#
#....l......#.5#.....#
#.####.####.#.########
#.#4.D.#h.D.#.########
#.#b.#.#.3#.#.########
#.####.####.#.########
#.g..b..h.g..m########
######################
"""},
    {"name": "GROUPS", "items": {
        1: ["long_sword", "oil_flask:3"], 2: ["war_hammer", "healing_potion:3"], 3: ["flail", "mana_potion:3"], 4: ["oil_flask:3", "torch:1"],
        5: ["healing_potion:3", "dried_meat:3"], 6: ["healing_potion:2", "mana_potion:2", "arrow:20", "arrow:20", "darts:6"], 7: ["dried_meat:3", "stale_bread:3"]},
     "map": """
######################
#l......2#...l########
#..s.s...#.k.h########
#...s..h.D...3########
#..s....6#.k..########
####D#####..##########
#........#.....#.....#
#l.......#..h..#l....#
D1.......D.g...P..C...
#7.......#..g..#.....#
#........#gk..5#.....#
####D#######D#########
#.............########
#....w..w...G.########
#.w...w......4########
#l...........l########
######################
"""},
    {"name": "FROM BEHIND", "items": {
        1: ["shield", "bear_trap:2"], 2: ["healing_potion:4", "mana_potion:3"], 3: ["scroll_resurrection", "dried_meat:3"], 4: ["healing_potion:3", "bear_trap:1"],
        5: ["mana_potion:2", "stale_bread:3", "arrow:20", "arrow:20", "stone:20", "darts:6"], 6: ["torch:1", "candle:2"]},
     "map": """
######################
#6............########
#l###########.########
#.#....h...n..########
#.#.k.........########
#.#l.....1.2..########
#.#.############.....#
#.#.#..l...k..l#l....#
D.#.#..........P..C...
###.#.......h.5#.....#
#...#4.........#.....#
#.######.#############
#.#.....k....l########
#.#...........########
#.....n.....3.########
#l####################
######################
""",
     # Each trigger is a tile the party must cross; its monsters appear behind them.
     "ambushes": [((9, 1), "ggr", [(6, 1), (5, 1), (4, 1)]), ((1, 11), "ssgk", [(2, 10), (3, 10), (3, 9), (3, 8)]),
                  ((8, 10), "nk", [(8, 12), (7, 12)])]},
    {"name": "DARK AND TRAPS", "items": {
        1: ["scroll_holy_light", "candle:3"], 2: ["azure_brand", "healing_potion:2"], 3: ["bear_trap:2", "torch:1"], 4: ["healing_potion:4", "mana_potion:3"],
        5: ["mana_potion:3", "dried_meat:4"], 6: ["scroll_resurrection", "candle:3"], 7: ["healing_potion:3", "arrow:20", "arrow:20", "arrow:20", "stone:20"]},
     "traps": [(5, 5), (9, 11)], "dark": [(1, 11, 6, 5)],
     "map": """
######################
#..e.#.u.....u########
#.###.#.#####.########
#.#3b.D.#b.2D.########
#.#####.#####.########
#....h....z...########
#.##.######.#..#.....#
#.#1...#.u....t#l....#
D......#..k....P..C...
#.#....#..k....#.....#
#.##.######.#..#.....#
#......r......########
#.#####.#####.########
#.#6.sD.#5qzD.########
#.#####.#####.########
#.rs..s.7..q.h########
######################
"""},
    {"name": "THE LAST FIGHT", "items": {
        1: ["healing_potion:4", "mana_potion:4"], 2: ["healing_potion:3", "dried_meat:4"], 3: ["mana_potion:3", "hard_cheese:4"], 4: ["scroll_resurrection", "arrow:20", "arrow:20", "arrow:20", "arrow:20", "stone:20"]},
     "map": """
######################
#l......2....l########
#..#..#..#..#.########
#...n...t...n.########
#..#..#..#.k#.########
####D#################
#......#l......l...###
#4.....#...........###
D......D........W..P**
#1.....#...........###
#......#l......l...###
####D#################
#..#..#..#.n#.########
#...k...t...k.########
#..#..#..#..#.########
#l......3....l########
######################
"""},
]


def main():
    cols = W * 3 + 2
    grid = [[1] * cols for _ in range(H * 2)]
    out = {k: [] for k in ["TORCHES", "ITEMS", "MONSTERS", "AMBUSHES", "STRUCTURES", "SIGNS", "TRAPS", "CURSE", "ZONES", "CAMPS"]}
    doors, start, report = {}, None, []
    dirs = [(0, -1), (-1, 0), (0, 1), (1, 0)]
    for z, zone in enumerate(ZONES):
        rows = zone["map"].strip("\n").split("\n")
        assert len(rows) == H and all(len(r) == W for r in rows), (zone["name"], [len(r) for r in rows])
        mirrored = z >= 3
        ox, oy = (z * W, 0) if not mirrored else ((5 - z) * W, H)

        def at(x, y):
            return (ox + (W - 1 - x if mirrored else x), oy + y)
        found = Counter()
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                gx, gy = at(x, y)
                grid[gy][gx] = TILE.get(ch, 0)
                if ch == "@":
                    start = (gx, gy)
                elif ch == "C":
                    out["STRUCTURES"].append('{"cell": Vector2i(%d, %d), "kind": "campfire"}' % (gx, gy))
                elif ch == "P":
                    doors[(gx, gy)] = "gate_%d" % (z + 1)
                elif ch in "lue":
                    side = next((s for s in range(4) if rows[y + dirs[s][1]][x + dirs[s][0]] == "#"), None)
                    assert side is not None, ("no wall for the sconce", zone["name"], x, y)
                    if mirrored and side in (1, 3):
                        side = 4 - side
                    out["TORCHES"].append("Vector4i(%d, %d, %d, %d)" % (gx, gy, side, "lue".index(ch)))
                elif ch.isdigit():
                    for item in zone["items"][int(ch)] if not found["pile" + ch] else []:
                        name, _, n = item.partition(":")
                        assert (ROOT / "data/items" / (name + ".tres")).exists(), name
                        out["ITEMS"].append('{"cell": Vector2i(%d, %d), "def": "res://data/items/%s.tres"%s}' % (gx, gy, name, ', "count": ' + n if n else ""))
                    found["pile" + ch] += 1
                elif ch in MON:
                    found[MON[ch]] += 1
                    out["MONSTERS"].append('{"def": "res://data/monsters/%s.tres", "cell": Vector2i(%d, %d)}' % (MON[ch], gx, gy))
        for trigger, kinds, cells in zone.get("ambushes", []):
            monsters = []
            for ch, cell in zip(kinds, cells, strict=True):
                assert rows[cell[1]][cell[0]] not in "#DP", cell
                found[MON[ch]] += 1
                monsters.append('{"def": "res://data/monsters/%s.tres", "cell": Vector2i(%d, %d)}' % ((MON[ch],) + at(*cell)))
            out["AMBUSHES"].append('{"id": "gauntlet_%d", "triggers": [Vector2i(%d, %d)], "text": "Something moves behind you.", "build_up": 0.0, "snap": false, "anytime": true, "monsters": [%s]}' % ((len(out["AMBUSHES"]) + 1,) + at(*trigger) + (", ".join(monsters),)))
        for cell in zone.get("traps", []):
            out["TRAPS"].append('{"cell": Vector2i(%d, %d), "def": "res://data/items/bear_trap.tres"}' % at(*cell))
        for x, y, w, h in zone.get("dark", []):
            tiles = [at(i, j) for j in range(y, y + h) for i in range(x, x + w) if rows[j][i] != "#"]
            out["CURSE"].append('{"id": "gauntlet_%d", "tiles": [%s]}' % (z + 1, ", ".join("Vector2i(%d, %d)" % t for t in tiles)))
        out["ZONES"].append('{"name": "%s", "rect": Rect2i(%d, %d, %d, %d)}' % (zone["name"], ox, oy, W, H))
        if z < 5:
            left = at(20, 6)[0] if mirrored else at(16, 6)[0]
            stand = at(18, 9)
            out["CAMPS"].append('{"rect": Rect2i(%d, %d, 5, 5), "stand": Vector2i(%d, %d), "facing": 0}' % (left, oy + 6, *stand))
            sx, sy = at(20, 7)
            out["SIGNS"].append('{"cell": Vector2i(%d, %d), "side": %d, "text": "CAMP %d\\nNEXT:\\n!%s"}' % (sx, sy, 1 if mirrored else 3, z + 1, ZONES[z + 1]["name"].replace(" AND ", "\\n!AND ").replace("FROM ", "FROM\\n!").replace("LAST ", "LAST\\n!")))
        tiers = Counter()
        for name, n in found.items():
            if name in TIER:
                tiers[TIER[name]] += n
        report.append((zone["name"], dict(tiers), len(zone.get("ambushes", [])), {k: v for k, v in found.items() if k in TIER}))
    for y in range(8, H + 9):   # The corridor from camp 3 down to zone 4.
        grid[y][W * 3] = 0
    grid[H + 8][W * 3 - 1] = 2
    out["SIGNS"].append('{"cell": Vector2i(6, 9), "side": 3, "text": "THE\\nGAUNTLET\\n!MELEE"}')
    # Everything can be walked to, gates open.
    seen, queue = {start}, deque([start])
    while queue:
        x, y = queue.popleft()
        for dx, dy in dirs:
            n = (x + dx, y + dy)
            if n not in seen and grid[n[1]][n[0]] != 1:
                seen.add(n)
                queue.append(n)
    lost = [(x, y) for y in range(H * 2) for x in range(cols) if grid[y][x] != 1 and (x, y) not in seen]
    assert not lost, lost
    assert all(1 in (grid[y][0], grid[y][-1]) for y in range(H * 2))

    def block(name, entries):
        return "const %s := [\n%s]\n" % (name, "".join("\t%s,\n" % e for e in entries)) if entries else "const %s := []\n" % name
    puzzles = []
    for z in range(6):
        then = '{"kind": "open_door", "id": "gate_%d"}, {"kind": "message", "text": "The way on grinds open."}' % (z + 1)
        if ZONES[z].get("dark"):
            then += ', {"kind": "clear_curse_zone", "id": "gauntlet_%d"}' % (z + 1)
        puzzles.append('{"id": "gauntlet_%d", "when": [{"kind": "flag", "name": "gauntlet.clear.%d"}], "then": [%s]}' % (z + 1, z + 1, then))
    text = '''extends RefCounted
## THE GAUNTLET, a playtest level (debug builds only; the main menu's GAUNTLET button). MADE BY tools/level/gen_gauntlet.py: edit that, not this.
## Six zones in a line, each testing one thing and ending at a camp: scripts/debug/gauntlet.gd runs it (gates, ambushes, camp saves, the report),
## data/debug/gauntlet.tres says how tough each zone is and how much XP it pays. Floor 1 and the game's balance know nothing of it.

const TUNING := "res://data/debug/gauntlet.tres"   # Not one of DungeonMap.LEVEL_FIELDS: see DungeonMap.tuning.

'''
    text += "const MAP := [\n" + "".join("\t[" + ", ".join(map(str, r)) + "],\n" for r in grid) + "]\n\n"
    text += "const START_TILE := Vector2i(%d, %d)\nconst START_FACING := 3\n\n" % start
    text += "# The zones and the camp at the end of each of the first five (the sixth ends at the stairs). The party stands on `stand`, the fire in front.\n"
    text += block("ZONES", out["ZONES"]) + "\n" + block("CAMPS", out["CAMPS"]) + "\n"
    text += "# scripts/debug/gauntlet.gd sets gauntlet.clear.<zone> when nothing in the zone lives and all its ambushes have sprung.\n"
    text += block("PUZZLES", puzzles) + "\nconst DOOR_IDS := {\n" + "".join('\tVector2i(%d, %d): "%s",\n' % (c + (d,)) for c, d in doors.items()) + "}\n\n"
    text += "\n".join([block("TORCHES", out["TORCHES"]), block("STRUCTURES", out["STRUCTURES"]), block("SIGNS", out["SIGNS"]),
                       block("ARMED_TRAPS", out["TRAPS"]), block("AMBUSHES", out["AMBUSHES"]), block("CURSE_ZONES", out["CURSE"]),
                       block("ITEMS", out["ITEMS"]), block("MONSTERS", out["MONSTERS"])])
    text += "\nconst CORRUPTION := {}\nconst PLATES := []\nconst LEVERS := []\nconst STATIONS := []\nconst AREAS := []\nconst BRAZIERS := []\nconst RUNES := []\nconst ALTARS := []\nconst SECRETS := []\n"
    OUT.write_text(text, encoding="utf-8", newline="\n")
    for z, (name, tiers, ambushes, kinds) in enumerate(report):
        xp = sum({1: 10, 2: 25, 3: 150, 4: 400}[t] * n for t, n in tiers.items()) + 60 * ambushes + 50
        print(z + 1, name, "tiers", dict(sorted(tiers.items())), "ambushes", ambushes, "base XP", xp, kinds)


main()
