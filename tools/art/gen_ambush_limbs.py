"""The two ambush monsters' sheets (7d.3): the giant hand out of a wall and the tentacles out of the floor.

Both are PixelLab pictures (pieces/hand_picture_a.png, pieces/tentacle_picture.png: `create_image_pro_from_style`) animated with
`animate_image_pixminimax`, native 256x256 frames kept in pieces/monsters_hd/giant_hand_256/ and tentacle_256/ (seeds and jobs are in
docs/asset_log.md). Every pixel is put on the palette here by `greys` before the frames are halved: skin on the cold greys, veins on the
curse greens, and the tentacle's suckers on the bones (the raw frames are purple and brown).

Frames kept:
  giant_hand  idle 0-4 (the fingers close half way; played forward and back), grab 1-4 (it snaps shut on a hero), attack 5-12 (the
              shut fist trembling: the squeeze, looped while it holds), form (it shrinks into the wall, played BACKWARDS: it reaches out),
              death 1-12 (a spasm, then it hangs limp)
  tentacle    idle 0-4 (it sways), attack 1-8 (it rears, frame 4 is the lash landing, list position 3), form (it sinks into its hole, played
              BACKWARDS: it sprouts), death 1-12 (it falls into a heap of coils)
Hurt is made in code (a tilt and a flash from idle 0, as gen_horror does). No walk frames: neither can move. The hole the hand comes through
(art/monsters/giant_hand/hole.png) is drawn here: a ragged black hole with cracked stone round it, laid on the wall behind the wrist.

    python tools/art/gen_ambush_limbs.py
"""
import colorsys
import math
import random
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from palette import PAL, Palette  # noqa: E402

PIECES = HERE / "pieces" / "monsters_hd"
KEEP = {
    "giant_hand": {"idle": range(0, 5), "attack": range(5, 13), "form": range(8, 0, -1), "grab": range(1, 5), "death": range(1, 13)},
    "tentacle": {"idle": range(0, 5), "attack": range(1, 9), "form": range(8, 0, -1), "death": range(1, 13)},
}
SOURCE = {("giant_hand", "attack"): "grab"}  # The squeeze is the end of the grab clip.
GREYS = ["ink", "stone_900", "stone_800", "stone_700", "stone_500", "stone_300", "stone_100"]
BONES = ["bone_700", "bone_500", "bone_300"]
VEINS = ["curse_700", "curse_500", "curse_300"]
BLOODS = ["blood_700", "blood_500"]


def _rgb(names):
    return [tuple(PAL[n][:3]) for n in names]


def _lum(c):
    return 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]


def greys(im, bones):
    skin, veins, blood = _rgb(GREYS + (BONES if bones else [])), _rgb(VEINS), _rgb(BLOODS)
    im = im.convert("RGBA")
    px = im.load()
    known = {}
    for y in range(im.height):
        for x in range(im.width):
            c = px[x, y]
            if c[3] < 128:
                px[x, y] = (0, 0, 0, 0)
                continue
            if c not in known:
                r, g, b = c[:3]
                hue = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)[0] * 360
                ramp = skin
                if g - max(r, b) >= 13 and 80 < hue < 175:
                    ramp = veins
                elif r - max(g, b) >= 22 and (hue < 18 or hue > 345):
                    ramp = blood
                key = (lambda p: sum((p[i] - c[i]) ** 2 for i in range(3))) if bones else (lambda p: abs(_lum(p) - _lum(c)))
                known[c] = min(ramp, key=key) + (255,)
            px[x, y] = known[c]
    return im


def _half(im):
    a = im.getchannel("A").resize((128, 128), Image.LANCZOS).point(lambda v: 255 if v > 110 else 0)
    im = im.resize((128, 128), Image.LANCZOS)
    im.putalpha(a)
    return im


def _hurt(base):
    out = []
    for flash in (False, True):
        im = base.rotate(-5.0, resample=Image.BICUBIC, center=(base.width * 0.3, base.height - 6))
        if flash:
            r, g, b, a = im.split()
            im = Image.merge("RGBA", [c.point(lambda v: v + (255 - v) * 40 // 100) for c in (r, g, b)] + [a])
        out.append(im)
    return out


def prepare(name):
    out = PIECES / name
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    load = lambda anim, i: greys(Image.open(PIECES / f"{name}_256" / f"{SOURCE.get((name, anim), anim)}_{i}.png"), name == "tentacle")
    frames = {anim: [load(anim, i) for i in which] for anim, which in KEEP[name].items()}
    frames["hurt"] = _hurt(frames["idle"][0])
    for anim, ims in frames.items():
        for n, im in enumerate(ims):
            _half(im).save(out / f"{anim}_{n}.png")


def hole(size=64, seed=5):
    """A ragged hole through the stone: black inside, a rim of broken edges, a few cracks running out of it."""
    rng = random.Random(seed)
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = im.load()
    ink, dark, mid = [tuple(PAL[n][:3]) + (255,) for n in ("ink", "stone_900", "stone_700")]
    spokes = [rng.uniform(0.72, 1.0) for _ in range(13)]
    c = size / 2

    def edge(angle):
        t = (angle / math.tau % 1.0) * len(spokes)
        a, b = spokes[int(t) % len(spokes)], spokes[(int(t) + 1) % len(spokes)]
        return (a + (b - a) * (t % 1.0)) * size * 0.36
    for y in range(size):
        for x in range(size):
            d, a = math.hypot(x - c, y - c), math.atan2(y - c, x - c)
            if d < edge(a) - 2:
                px[x, y] = ink
            elif d < edge(a):
                px[x, y] = dark if y < c else mid  # The lit lower lip.
    for k in range(7):
        a = math.tau * k / 7 + rng.uniform(-0.3, 0.3)
        d = edge(a)
        while d < size * rng.uniform(0.40, 0.56):
            x, y = int(c + math.cos(a) * d), int(c + math.sin(a) * d)
            if 0 <= x < size and 0 <= y < size:
                px[x, y] = ink
            d += 0.7
            a += rng.uniform(-0.07, 0.07)
    im.save(HERE.parent.parent / "art" / "monsters" / "giant_hand" / "hole.png")


def seized():
    """The fist laid over the portrait of the hero it holds (party_hud.gd): the squeeze's middle frame, 104 px wide (shown at 52 units)."""
    im = greys(Image.open(PIECES / "giant_hand_256" / "grab_8.png"), False)
    im = im.crop(im.getchannel("A").getbbox())
    size = (104, round(104 * im.height / im.width))
    a = im.getchannel("A").resize(size, Image.LANCZOS).point(lambda v: 255 if v > 110 else 0)
    im = Palette.load().snap(im.resize(size, Image.LANCZOS))
    im.putalpha(a)
    im = im.crop((0, 0, 104, 76))
    im.save(HERE.parent.parent / "art" / "ui" / "seized.png")


if __name__ == "__main__":
    for n in KEEP:
        prepare(n)
        subprocess.run([sys.executable, str(HERE / "gen_monster_sheets_hd.py"), n], check=True)
    hole()
    seized()
