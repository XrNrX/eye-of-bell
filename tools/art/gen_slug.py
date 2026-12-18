"""The giant slug's sheet (the slime level's monster): a PixelLab picture (tools/art/pieces/slug_picture.png, 256x256, transparent;
`create_image_pro_from_style` in the tentacled horror's style, seed 361) animated with `animate_image_pixminimax` clips (native 256x256
frames kept in pieces/monsters_hd/slug_256/, the input frame first): idle (input + 8, seed 401: the body swells and sags, the eye stalks
sway, slime drips), attack (input + 8, seed 402, last frame pinned to the picture: rears back, lunges at the viewer with the mouth gaping
and slime spraying, settles back), walk (input + 8, seed 403: a crawl ripple), death (input + 12, seed 404, 2 generations: it swells,
bursts in a spray of slime and sinks into a puddle; seed 405's clip is the spare, deathB_*).

Frames kept: idle 0-7 (played forward and back), attack 1-8 (list position 3, the lunge with the mouth wide, is `attack_hit_frame`),
walk 0-7, death 1-12 (the last left lying); hurt made in code (a lean and a flash from idle 0, as gen_horror does). Painted art: no
outline pass. Lifted LIFT times before the palette snap, halved to 128. gen_monster_sheets_hd.py (spec "slug") writes the sheet and the
frame lists, fps and pixel_size into data/monsters/slug.tres.

    python tools/art/gen_slug.py        # 128 px frames
"""
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
LIFT = 1.2
SRC = HERE / "pieces" / "monsters_hd" / "slug_256"
OUT = HERE / "pieces" / "monsters_hd" / "slug"
KEEP = {"idle": [0, 1, 2, 3, 4, 5, 6, 7], "attack": [1, 2, 3, 4, 5, 6, 7, 8], "walk": [0, 1, 2, 3, 4, 5, 6, 7], "death": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]}


def _load(anim, i):
    return Image.open(SRC / f"{anim}_{i}.png").convert("RGBA")


def _lifted(im):
    r, g, b, a = im.split()
    return Image.merge("RGBA", [c.point(lambda v: min(255, int(v * LIFT))) for c in (r, g, b)] + [a])


def _half(im, size):
    if size == 256:
        return im
    a = im.getchannel("A").resize((size, size), Image.LANCZOS).point(lambda v: 255 if v > 110 else 0)
    im = im.resize((size, size), Image.LANCZOS)
    im.putalpha(a)
    return im


def make_hurt():
    base = _load("idle", 0)
    out = []
    for flash in (False, True):
        tilted = base.rotate(-4.0, resample=Image.BICUBIC, center=(base.width * 0.5, base.height - 2))
        moved = Image.new("RGBA", tilted.size, (0, 0, 0, 0))
        moved.alpha_composite(tilted, (0, 4))   # Knocked back and down a little.
        if flash:
            r, g, b, a = moved.split()
            moved = Image.merge("RGBA", [c.point(lambda v: v + (255 - v) * 40 // 100) for c in (r, g, b)] + [a])
        out.append(moved)
    return out


def prepare(size=128):
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)
    frames = {anim: [_load(anim, i) for i in idx] for anim, idx in KEEP.items()}
    frames["hurt"] = make_hurt()
    for anim, ims in frames.items():
        for n, im in enumerate(ims):
            _half(_lifted(im), size).save(OUT / f"{anim}_{n}.png")


if __name__ == "__main__":
    size = int(sys.argv[1]) if len(sys.argv) > 1 else 128
    prepare(size)
    subprocess.run([sys.executable, str(HERE / "gen_monster_sheets_hd.py"), "slug"], check=True)
