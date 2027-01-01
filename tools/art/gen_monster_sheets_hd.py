"""Builds a monster's hires sprite sheet (the hires-720 branch) from per-frame PixelLab exports.

Pieces live in tools/art/pieces/monsters_hd/<monster>/<anim>_<i>.png (idle, attack, hurt, walk; one 256x256 frame per file, 192x192 for
the slimes, 128x128 for the swarm slimes). Every pixel is snapped to palette.json, the frames are joined into one row, art/monsters/<monster>/<monster>_sheet.png (+ .json),
and hframes, the frame lists, the fps and `pixel_size` are written into data/monsters/<monster>.tres. `pixel_size` is chosen so the figure
keeps the world height of the old 96x128 art (WORLD_HEIGHT below, measured from the old sheets): the monster is as tall as before and
has about twice the pixels.

    python tools/art/gen_monster_sheets_hd.py skeleton
"""
import json
import re
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(HERE))
from palette import Palette  # noqa: E402

ANIMS = ["idle", "attack", "hurt", "walk", "shout", "roar", "form", "grab", "death", "lash"]  # (shout and roar: only the troll has them, roar straight after shout so a shout order can run on into it;
# form: a merged swarm slime rising out of a puddle, only the three bigger swarm tiers have it, last so the other frames keep their places;
# grab: a tentacle grab, only the tentacled horror has it, after form for the same reason; death: played once as it dies, last again; lash: the skull slug's second attack)

# Height in world units of each monster's standing figure (old bbox height x old pixel_size): what the new pixel_size preserves.
SPECS = {
    "skeleton": {"world_height": 1.484, "fps": {"idle_fps": 5.0, "attack_fps": 10.0, "hurt_fps": 12.0, "walk_fps": 18.0}},
    "skeleton_guard": {"world_height": 1.68, "fps": {"idle_fps": 5.0, "attack_fps": 12.0, "hurt_fps": 12.0, "walk_fps": 18.0}},
    "slime": {"world_height": 1.42, "fps": {"idle_fps": 8.0, "attack_fps": 14.0, "hurt_fps": 14.0, "walk_fps": 16.0}},
    "plague_rat": {"world_height": 0.60, "fps": {"idle_fps": 6.0, "attack_fps": 14.0, "hurt_fps": 12.0, "walk_fps": 18.0}},
    "zombie": {"world_height": 1.55, "fps": {"idle_fps": 4.0, "attack_fps": 10.0, "hurt_fps": 12.0, "walk_fps": 12.0}},
    "halberdier": {"world_height": 1.3, "fps": {"idle_fps": 4.0, "attack_fps": 10.0, "hurt_fps": 12.0, "walk_fps": 12.0}},
    "spider": {"world_height": 1.0, "fps": {"idle_fps": 5.0, "attack_fps": 10.0, "hurt_fps": 12.0, "walk_fps": 16.0}},
    "knight": {"world_height": 1.75, "fps": {"idle_fps": 3.5, "attack_fps": 9.0, "hurt_fps": 10.0, "walk_fps": 8.0}},
    "troll": {"world_height": 1.85, "fps": {"idle_fps": 3.0, "attack_fps": 8.0, "hurt_fps": 10.0, "walk_fps": 6.0, "shout_fps": 10.0},
              # Indexes into the shout frames (0-5) then the roar frames (6-13): breath in (4), the roar (13: 4, 5, then 6-13, then back down 11, 9, 7), breath out (2).
              "shout_order": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 11, 9, 7, 3, 1], "shout_hit_frame": 4, "shout_roar_frames": 13},
    "horror": {"world_height": 1.8, "fps": {"idle_fps": 4.0, "attack_fps": 8.0, "hurt_fps": 10.0, "walk_fps": 7.0, "grab_fps": 8.0, "death_fps": 10.0}, "grab_hit_frame": 3},  # The tentacled horror (floor 2 boss candidate): squat and wide.
    "slug": {"world_height": 1.5, "fps": {"idle_fps": 4.0, "attack_fps": 9.0, "hurt_fps": 10.0, "walk_fps": 6.0, "death_fps": 10.0}},  # The giant slug (the slime level): long and low, its head reared up.
    "skullslug": {"world_height": 1.65, "fps": {"idle_fps": 5.0, "attack_fps": 10.0, "hurt_fps": 11.0, "walk_fps": 22.0, "shout_fps": 10.0, "death_fps": 12.0}, "form_fps": 14.0,
                  "shout_order": [0, 1, 2, 3, 4, 5, 6, 7, 8, 7, 6, 7, 8, 7, 9], "shout_hit_frame": 5, "shout_roar_frames": 9,
                  "death_order": list(range(57)) + list(range(52, 57)) * 2},  # As wide as a tile (gen_skullslug.py).
    "giant_hand": {"world_height": 1.0, "fps": {"idle_fps": 6.0, "attack_fps": 10.0, "hurt_fps": 10.0, "grab_fps": 12.0, "death_fps": 9.0}, "grab_hit_frame": 3, "form_fps": 14.0},  # 7d.3: out of a wall, an arm's length from the camera (gen_ambush_limbs.py).
    # Out of a tunnel (gen_gauntlet.py): 256 px frames in a grid, and the squeeze's loop is one attack_interval long with its flare at the end.
    "gauntlet": {"world_height": 1.35, "columns": 10, "fps": {"idle_fps": 7.0, "attack_fps": 7.34, "hurt_fps": 14.0, "grab_fps": 12.0, "shout_fps": 9.0, "death_fps": 11.0}, "form_fps": 12.0, "grab_hit_frame": 5,
                 "idle_order": list(range(12)), "attack_order": [0, 1, 2, 0, 1, 2, 3, 4, 5, 6, 7], "shout_hit_frame": 5, "lash_order": [0, 1, 2, 3, 4, 5, 4, 5, 6, 7, 8, 9, 10, 11, 12]},
    "tentacle": {"world_height": 1.35, "fps": {"idle_fps": 5.0, "attack_fps": 11.0, "hurt_fps": 10.0, "death_fps": 11.0}, "form_fps": 12.0},
    "goblin": {"world_height": 1.1, "fps": {"idle_fps": 5.0, "attack_fps": 12.0, "hurt_fps": 12.0, "walk_fps": 14.0}},
    "red_shaman": {"world_height": 1.25, "fps": {"idle_fps": 4.0, "attack_fps": 10.0, "hurt_fps": 12.0, "walk_fps": 12.0}},
    "warden": {"world_height": 1.9, "fps": {"idle_fps": 4.0, "attack_fps": 9.0, "hurt_fps": 12.0, "walk_fps": 10.0}},
    "slime_acid": {"world_height": 1.70, "fps": {"idle_fps": 8.0, "attack_fps": 14.0, "hurt_fps": 14.0, "walk_fps": 16.0}},
    # The slime swarm's four tiers (11 Dec 2026, 128px PixelLab frames): each wider than tall, so these heights keep them inside a tile.
    "swarm_slime": {"world_height": 0.6, "fps": {"idle_fps": 8.0, "attack_fps": 14.0, "hurt_fps": 14.0, "walk_fps": 14.0}},
    "swarm_ooze": {"form_fps": 13.0, "world_height": 1.15, "fps": {"idle_fps": 7.0, "attack_fps": 13.0, "hurt_fps": 14.0, "walk_fps": 12.0}},
    "swarm_megaslimezoid": {"form_fps": 12.0, "world_height": 1.6, "fps": {"idle_fps": 6.0, "attack_fps": 12.0, "hurt_fps": 13.0, "walk_fps": 11.0}},
    "swarm_gloopocalypse": {"form_fps": 11.0, "world_height": 1.8, "fps": {"idle_fps": 5.0, "attack_fps": 11.0, "hurt_fps": 12.0, "walk_fps": 10.0}},
}


def load_frames(name, anim):
    folder = HERE / "pieces" / "monsters_hd" / name
    files = sorted(folder.glob(f"{anim}_*.png"), key=lambda p: int(p.stem.split("_")[1]))
    return [Image.open(p).convert("RGBA") for p in files]


def build(name, snap=True):
    spec = SPECS[name]
    pal = Palette.load()
    frames, starts, counts = [], {}, {}
    for anim in ANIMS:
        fs = load_frames(name, anim)
        starts[anim], counts[anim] = len(frames), len(fs)
        frames += [pal.snap(f) if snap else f for f in fs]
    w = max(f.width for f in frames)
    h = max(f.height for f in frames)
    cols = spec.get("columns", len(frames))  # One row, unless the frames are too many or too big for it (MonsterDef.sheet_columns).
    sheet = Image.new("RGBA", (w * cols, h * -(-len(frames) // cols)), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        sheet.paste(f, (i % cols * w + (w - f.width) // 2, i // cols * h + h - f.height))
    out = ROOT / "art" / "monsters" / name
    out.mkdir(parents=True, exist_ok=True)
    sheet.save(out / f"{name}_sheet.png")
    names = {}
    for anim in ANIMS:
        for i in range(counts[anim]):
            names[f"{anim}_{i}"] = starts[anim] + i
    info = {"frame_size": [w, h],
            "frames": {k: {"x": v % cols * w, "y": v // cols * h, "w": w, "h": h} for k, v in names.items()},
            "animations": {a: [f"{a}_{i}" for i in range(counts[a])] for a in ANIMS}}
    (out / f"{name}_sheet.json").write_text(json.dumps(info))
    idle = frames[starts["idle"]:starts["idle"] + counts["idle"]]
    heights = [f.getchannel("A").getbbox()[3] - f.getchannel("A").getbbox()[1] for f in idle]
    pixel_size = spec["world_height"] / (sum(heights) / len(heights))
    patch_tres(name, spec, starts, counts, len(frames), pixel_size)
    print(name, len(frames), "frames", sheet.size, "pixel_size %.5f" % pixel_size)


def patch_tres(name, spec, starts, counts, total, pixel_size):
    path = ROOT / "data" / "monsters" / f"{name}.tres"
    text = path.read_text(encoding="utf-8")

    def arr(values):
        return "PackedInt32Array(%s)" % ", ".join(str(v) for v in values)
    n = counts["idle"]
    idle_order = spec.get("idle_order") or list(range(n)) + list(range(n - 2, 0, -1))  # Forward, then back: a loop with no jump.
    fields = {
        "hframes": str(total),
        "idle_frames": arr([starts["idle"] + i for i in idle_order]),
        "attack_frames": arr([starts["attack"] + i for i in spec.get("attack_order", range(counts["attack"]))]),
        "hurt_frames": arr([starts["hurt"] + i for i in range(counts["hurt"])]),
        "walk_frames": arr([starts["walk"] + i for i in range(counts["walk"])]),
        "pixel_size": "%.5f" % pixel_size,
    }
    if "columns" in spec:
        fields["sheet_columns"] = str(spec["columns"])
    if counts.get("shout"):  # A shout animation: the listed order of its frames (breath in, roar held, breath out) and the frame the roar starts on.
        order = spec.get("shout_order", list(range(counts["shout"] + counts.get("roar", 0))))
        fields["shout_roar_frames"] = str(spec.get("shout_roar_frames", 0))
        fields["shout_frames"] = arr([starts["shout"] + i for i in order])
        fields["shout_hit_frame"] = str(spec.get("shout_hit_frame", len(order) // 2))
    if counts.get("form"):  # A forming animation (a swarm slime rising out of a puddle after a merge): played in order.
        fields["form_frames"] = arr([starts["form"] + i for i in range(counts["form"])])
        fields["form_fps"] = str(spec.get("form_fps", 12.0))
    if counts.get("grab"):  # A tentacle grab: played in order, the party seized on `grab_hit_frame`.
        fields["grab_frames"] = arr([starts["grab"] + i for i in range(counts["grab"])])
        fields["grab_hit_frame"] = str(spec.get("grab_hit_frame", counts["grab"] // 2))
    if counts.get("lash"):  # A second attack animation, landing on the same position as the first (burrower.gd).
        fields["lash_frames"] = arr([starts["lash"] + i for i in spec.get("lash_order", range(counts["lash"]))])
    if counts.get("death"):  # A death animation: played once, the last frame left lying (Monster._die).
        fields["death_frames"] = arr([starts["death"] + i for i in spec.get("death_order", range(counts["death"]))])
    fields.update({k: str(v) for k, v in spec["fps"].items()})
    for key, value in fields.items():
        if re.search(rf"^{key} = ", text, re.M):
            text = re.sub(rf"^{key} = .*$", f"{key} = {value}", text, flags=re.M)
        else:
            text = text.replace("\npixel_size", f"\n{key} = {value}\npixel_size", 1)
    path.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    for n in [a for a in sys.argv[1:] if not a.startswith("--")] or SPECS:
        build(n, snap="--no-snap" not in sys.argv)
