"""The tentacled horror's sheet (a floor 2 boss candidate): a PixelLab picture (tools/art/pieces/horror_picture.png, 256x256, transparent;
`create_image_pro_from_style` in the style of the Horned Knight picture, seed 11 (horror_picture_a.png), its painted stone floor removed with
`edit_image`) animated with `animate_image_pixminimax` clips (1 generation each, native 256x256 frames kept in pieces/monsters_hd/horror_256/):
idle (input + 8, seed 101: the tentacles writhe, the body breathes, the maw works), attack (input + 8, seed 104, last frame pinned to the
picture: the tentacles fling back, he lunges down at the viewer with the maw gaping, then settles back), walk (input + 8, seed 103: a heavy
heave forward on his arm, tentacles swaying), grab (input + 8, seed 106, last frame pinned to the picture: two tentacles stretch straight at
the viewer, curl shut to grip, then haul back in; seed 107 was the spare), death (input + 12, seed 109, 2 generations: he convulses, the
tentacles burst and spray blood everywhere, then he sags into a heap in a pool of it; seed 108 was the spare). Seeds 102 and 105 (attack) were rejected: the tentacles vanished, he turned, painted smears.

Frames kept: idle 0-7 (played forward and back); attack 1, 3, 4, 5, 6, 7, 8 (frame 2 has painted white slash marks and is skipped: the one
cut from the wind-up to the bite; list position 1, the first gaping frame, is `attack_hit_frame`); walk 0-7; hurt made in code (a lean and a
flash from idle 0, as gen_troll does), so two frames [hurt, flash]. Painted art: no outline pass. Lifted LIFT times before the palette snap,
halved to 128. Death 1-12, the last left lying. Grab 1-8 (`grab_hit_frame` 3: the tentacles close, the party is hauled in over the frames after). gen_monster_sheets_hd.py (spec "horror") writes the sheet and the frame lists, fps and pixel_size into data/monsters/horror.tres.

    python tools/art/gen_horror.py        # 128 px frames
    python tools/art/gen_horror.py 256    # the native 256 px
"""
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
LIFT = 1.2
SRC = HERE / "pieces" / "monsters_hd" / "horror_256"
OUT = HERE / "pieces" / "monsters_hd" / "horror"
KEEP = {"idle": [0, 1, 2, 3, 4, 5, 6, 7], "attack": [1, 3, 4, 5, 6, 7, 8], "walk": [0, 1, 2, 3, 4, 5, 6, 7], "grab": [1, 2, 3, 4, 5, 6, 7, 8], "death": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]}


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
    subprocess.run([sys.executable, str(HERE / "gen_monster_sheets_hd.py"), "horror"], check=True)
