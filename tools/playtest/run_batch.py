"""Play floor 1 many times with each party and sum it up (tools/playtest/play_floor_1.gd is the player).
   python tools/playtest/run_batch.py --godot PATH --out runs.jsonl [--seeds 20] [--jobs 6] [PARTY ...]
   --level gauntlet plays THE GAUNTLET instead (play_gauntlet.gd; a PARTY may then also hold counters=0, perks=1, start=N).
   --level demo_basic plays the basic demo (play_demo_basic.gd).
   A PARTY is "" (the ready-made four) or "front=barbarian,caster=necromancer". Runs already in the file are not played again."""
import argparse, collections, json, os, statistics as st, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

SLOTS = ["fighter", "cleric", "thief", "mage"]
ROLE = {"front": 0, "healer": 1, "sneak": 2, "caster": 3}


def play(godot, party, seed, level="floor_1"):
    cmd = [godot, "--headless", "--fixed-fps", "30", "--path", ".", "-s", f"tools/playtest/play_{level}.gd", "--", *[p for p in party.split(",") if p], f"seed={seed}"]
    try:
        text = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=1500).stdout
    except subprocess.TimeoutExpired:
        text = ""
    line = next((l for l in text.splitlines() if l.startswith("RUN ")), None)
    run = json.loads(line[4:]) if line else {"end": "crashed"}
    run.update(setup=party, seed=seed, errors=text.count("SCRIPT ERROR"))
    return run


def report(runs):
    by = collections.OrderedDict()
    for r in runs:
        by.setdefault(r["setup"], []).append(r)
    for setup, rs in by.items():
        ok = [r for r in rs if r["end"] != "crashed"]
        ends = collections.Counter(r["end"].split(":")[0] for r in rs)
        mean = lambda key: st.mean(r[key] for r in ok)
        total = lambda key: {k: st.mean(r[key].get(k, 0) for r in ok) for k in {k for r in ok for k in r[key]}}
        dealt, taken = total("dealt"), total("taken")
        every = sum(dealt.values())
        print(f"\n== {setup or 'ready-made'}: {len(rs)} runs, {dict(ends)}, script errors {sum(r['errors'] for r in rs)}")
        print(f"   minutes {mean('minutes'):.1f}, fighting {mean('fought'):.0f} s, waiting {mean('waited'):.0f} s, lowest HP {mean('low')*100:.0f}%, potions {mean('potions'):.1f}, rests {mean('rests'):.1f}, deaths a run {st.mean(len(r['deaths']) for r in ok):.2f}, level {mean('level'):.1f}")
        print("   damage: " + ", ".join(f"{k} {v/every*100:.0f}%" for k, v in sorted(dealt.items(), key=lambda x: -x[1])))
        print("   HP lost: " + ", ".join(f"{k} {v:.0f}" for k, v in sorted(taken.items(), key=lambda x: -x[1])))
        for name in ok[0].get("ambushes", {}):
            each = [r["ambushes"][name] for r in ok if name in r["ambushes"]]
            print(f"   ambush {name}: {len(each)} runs, HP lost {st.mean(e[0] for e in each)*100:.0f}% (most {max(e[0] for e in each)*100:.0f}%), {st.mean(e[1] for e in each):.0f} s, mana {st.mean(e[2] for e in each):.1f}")
        if "said" in ok[0]:
            print(f"   lines said {mean('said'):.0f} a run, longest silence {max(r['silence'] for r in ok)} s, Vow broken {mean('vow_out'):.0f} s, by " + ", ".join(f"{k} {v:.0f}" for k, v in total("said_by").items()))
        print("   died: " + ", ".join(f"{k} x{v}" for k, v in collections.Counter(d for r in ok for d in r["deaths"]).most_common(8)))
        up = collections.Counter(x for r in ok for x in r["raised"])
        if up:
            print(f"   raised: {dict(up)}, standing {mean('minion_seconds'):.0f} s a run")


def report_gauntlet(runs):
    by = collections.OrderedDict()
    for r in runs:
        by.setdefault(r["setup"], []).append(r)
    for setup, rs in by.items():
        ok = [r for r in rs if r["end"] != "crashed"]
        ends = collections.Counter(r["end"].split(":")[0] for r in rs)
        falls = collections.Counter(z for r in ok for z in r["falls"])
        print(f"\n== {setup or 'ready-made'}: {len(rs)} runs, {dict(ends)}, script errors {sum(r['errors'] for r in rs)}, minutes {st.mean(r['minutes'] for r in ok):.1f}, whole party fell {sum(falls.values())} ({dict(falls)})")
        if ok and "said" in ok[0]:
            print(f"   lines said {st.mean(r['said'] for r in ok):.0f}, longest silence {max(r['silence'] for r in ok)} s, Vow broken {st.mean(r['vow_out'] for r in ok):.0f} s")
        for z in range(1, 7):
            zs = [x for r in ok for x in r["zones"] if x["zone"] == z]
            if not zs:
                continue
            dealt = {k: sum(x["dealt"].get(k, 0) for x in zs) for k in {k for x in zs for k in x["dealt"]}}
            print(f"   zone {z} level {zs[0]['level']:2}: {st.mean(x['seconds'] for x in zs):4.0f} s, lowest HP {st.mean(x['low'] for x in zs)*100:3.0f}%, potions {st.mean(x['potions'] for x in zs):.1f}, deaths {st.mean(x['deaths'] for x in zs):.1f}, damage "
                  + ", ".join(f"{k} {v / len(zs):.0f} ({v / max(1, sum(dealt.values())) * 100:.0f}%)" for k, v in sorted(dealt.items(), key=lambda x: -x[1])))


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("--godot"); a.add_argument("--out", required=True); a.add_argument("--seeds", type=int, default=20); a.add_argument("--jobs", type=int, default=6)
    a.add_argument("--level", choices=["floor_1", "gauntlet", "demo_basic"], default="floor_1")
    a.add_argument("parties", nargs="*")
    a = a.parse_args()
    runs = [json.loads(l) for l in open(a.out, encoding="utf-8")] if os.path.exists(a.out) else []
    have = {(r["setup"], r["seed"]) for r in runs}
    todo = [(p, s) for s in range(1, a.seeds + 1) for p in a.parties if (p, s) not in have]
    with ThreadPoolExecutor(a.jobs) as pool, open(a.out, "a", encoding="utf-8") as f:
        for run in pool.map(lambda t: play(a.godot, *t, a.level), todo):
            f.write(json.dumps(run) + "\n"); f.flush()
            runs.append(run)
    (report_gauntlet if a.level == "gauntlet" else report)([r for r in runs if not a.parties or r["setup"] in a.parties])
