"""Play floor 1 many times with each party and sum it up (tools/playtest/play_floor_1.gd is the player).
   python tools/playtest/run_batch.py --godot PATH --out runs.jsonl [--seeds 20] [--jobs 6] [PARTY ...]
   A PARTY is "" (the ready-made four) or "front=barbarian,caster=necromancer". Runs already in the file are not played again."""
import argparse, collections, json, os, statistics as st, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

SLOTS = ["fighter", "cleric", "thief", "mage"]
ROLE = {"front": 0, "healer": 1, "sneak": 2, "caster": 3}


def play(godot, party, seed):
    cmd = [godot, "--headless", "--fixed-fps", "30", "--path", ".", "-s", "tools/playtest/play_floor_1.gd", "--", *[p for p in party.split(",") if p], f"seed={seed}"]
    try:
        text = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900).stdout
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
        print("   died: " + ", ".join(f"{k} x{v}" for k, v in collections.Counter(d for r in ok for d in r["deaths"]).most_common(8)))
        up = collections.Counter(x for r in ok for x in r["raised"])
        if up:
            print(f"   raised: {dict(up)}, standing {mean('minion_seconds'):.0f} s a run")


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("--godot"); a.add_argument("--out", required=True); a.add_argument("--seeds", type=int, default=20); a.add_argument("--jobs", type=int, default=6)
    a.add_argument("parties", nargs="*")
    a = a.parse_args()
    runs = [json.loads(l) for l in open(a.out, encoding="utf-8")] if os.path.exists(a.out) else []
    have = {(r["setup"], r["seed"]) for r in runs}
    todo = [(p, s) for s in range(1, a.seeds + 1) for p in a.parties if (p, s) not in have]
    with ThreadPoolExecutor(a.jobs) as pool, open(a.out, "a", encoding="utf-8") as f:
        for run in pool.map(lambda t: play(a.godot, *t), todo):
            f.write(json.dumps(run) + "\n"); f.flush()
            runs.append(run)
    report([r for r in runs if not a.parties or r["setup"] in a.parties])
