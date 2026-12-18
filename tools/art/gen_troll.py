"""The Troll's sheet: a PixelLab picture (tools/art/pieces/troll_picture.png, 256x256, transparent; `create_image_pro_from_style`, seed 7, in the
style of the Horned Knight picture) animated with four `animate_image_pixminimax` clips (1 generation each, native 256x256 frames kept in
pieces/monsters_hd/troll_256/): idle (input + 4, seed 81), attack (input + 8, seed 82: the spiked club goes up over the head, then he slams
it down and crouches over it), walk (input + 8, seed 83), hurt (input + 4, seed 84: NOT used, frames 1 and 2 have painted red splashes), shout (input + 8,
seed 85: he rears back and draws a breath over frames 0-6, then 7 and 8 are the open-mouthed roar with the arms flung out; kept 0, 2, 4, 6, 7, 8, played
by the spec's `shout_order` as breath in, roar held, breath out), roar (input shout_8 + 8, seed 86: the roar goes on, head and shoulders heaving; kept 1-8,
played after the shout frames so the roar lasts as long as the sound's bellow).

Frames kept: idle 0-4; attack 3, 4, 5, 6, 7, 8, 0 (the club coming up, held overhead, then the one hard cut to the slam: frame 8 is the first
planted frame, list position 5 = `attack_hit_frame`, then back to standing); walk 0-7 (the 9th is nearly the input again); hurt made in code
(a lean and a flash from idle 0, as gen_spider does), so two frames [hurt, flash]. Painted art: no outline pass. Lifted LIFT times before the
palette snap, halved to 128. gen_monster_sheets_hd.py (spec "troll") writes the sheet and the frame lists, fps and pixel_size into
data/monsters/troll.tres.

    python tools/art/gen_troll.py        # 128 px frames
    python tools/art/gen_troll.py 256    # the native 256 px
"""
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
LIFT = 1.2
SRC = HERE / "pieces" / "monsters_hd" / "troll_256"
OUT = HERE / "pieces" / "monsters_hd" / "troll"
KEEP = {"idle": [0, 1, 2, 3, 4], "attack": [3, 4, 5, 6, 7, 8, 0], "walk": [0, 1, 2, 3, 4, 5, 6, 7], "shout": [0, 2, 4, 6, 7, 8], "roar": [1, 2, 3, 4, 5, 6, 7, 8]}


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
        tilted = base.rotate(4.0, resample=Image.BICUBIC, center=(base.width * 0.5, base.height - 2))
        moved = Image.new("RGBA", tilted.size, (0, 0, 0, 0))
        moved.alpha_composite(tilted, (0, 4))   # Knocked down onto his legs a little.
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
    subprocess.run([sys.executable, str(HERE / "gen_monster_sheets_hd.py"), "troll"], check=True)
