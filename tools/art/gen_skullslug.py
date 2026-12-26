"""The skull slug's sheet: a PixelLab picture (tools/art/pieces/skullslug_picture.png, 256x256, transparent, `create_image_pro_from_style`,
seed 7601) animated with `animate_image_pixminimax` clips (native 256x256 frames kept in pieces/monsters_hd/skullslug_256/, frame 0 the
input; seeds and jobs in docs/asset_log.md).

KEEP says which frames of each clip are used, and in what order: the ones with painted flashes and crescents (attack 6, 7, 10, 11, lash 7,
roar 6 to 10) and the hurt frame with a notch in its neck are left out, and specks floating clear of the beast are wiped. The attack and
the lash both land on list position 7, so one `attack_hit_frame` serves them. The burrow clip played backwards is the `form` animation: it
bursts out of the ground, and its first frame is the hole it waits in. Painted art: no outline pass. Halved to 128.
gen_monster_sheets_hd.py (spec "skullslug") writes the sheet and the frame lists, fps and pixel_size into data/monsters/skullslug.tres.

    python tools/art/gen_skullslug.py
"""
import shutil
import subprocess
import sys

from PIL import Image

from gen_slug import HERE, _half, _lifted
from palette import PAL

SRC = HERE / "pieces" / "monsters_hd" / "skullslug_256"
OUT = HERE / "pieces" / "monsters_hd" / "skullslug"
KEEP = {   # animation: (clip, frames)
    "idle": ("idle", range(0, 16, 2)),
    "attack": ("attack", [1, 2, 3, 4, 5, 8, 9, 12, 13, 14, 15]),
    "lash": ("lash", [1, 2, 3, 3, 4, 5, 6, 8, 9, 10, 11, 12]),
    "hurt": ("hurt", [2, 3, 4, 5, 6]),
    "walk": ("walk", range(0, 16, 2)),
    "shout": ("roar", [1, 2, 3, 4, 5, 11, 12, 13, 14, 15]),
    "form": ("burrow", range(16, -1, -1)),
    # The death, three clips end on end: it vomits acid, crashes into it, and is eaten down to the skull. The last five are the pool
    # bubbling ("death_order" in gen_monster_sheets_hd plays them again).
    "death": [("spew", [1, 2, 4, 6, 7, 8, 9, 10, 12, 13, 14, 16, 18, 20]),
              ("fall", [5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 16, 18]),
              ("melt", [2, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 16, 17, 18, 20, 21, 22, 24, 25, 26, 28, 29, 30, 31, 32, 33] + [34, 35, 36, 37, 38])],
}
SPECKS = 250   # Pixels: a loose piece smaller than this is a fleck of the painted effect.


def _wipe_specks(im):
    px = im.load()
    seen = set()
    for y0 in range(im.height):
        for x0 in range(im.width):
            if (x0, y0) in seen or px[x0, y0][3] < 128:
                continue
            piece, todo = [], [(x0, y0)]
            seen.add((x0, y0))
            while todo:
                x, y = todo.pop()
                piece.append((x, y))
                for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if n not in seen and 0 <= n[0] < im.width and 0 <= n[1] < im.height and px[n][3] >= 128:
                        seen.add(n)
                        todo.append(n)
            if len(piece) < SPECKS:
                for p in piece:
                    px[p] = (0, 0, 0, 0)
    return im


def _acid(im):
    """The acid's neon green onto the palette's greens, by brightness (a plain snap scatters it over moss and bone)."""
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a and g > 70 and g > r * 0.95 and g > b * 1.5:
                light = r * 2 + g * 3 + b
                px[x, y] = (*PAL["curse_300" if light > 1050 else "curse_500" if light > 700 else "curse_700"], 255)
    return im


def _round_pool(im):
    """The melting clip's pool runs off the sides of its picture: cut it to an oval with a pale rim (only its own green is touched)."""
    greens = {(*PAL[n], 255) for n in ("curse_300", "curse_500", "curse_700")}
    px = im.load()
    rows = [y for y in range(im.height) if sum(px[x, y] in greens for x in range(im.width)) > 45]
    if not rows:
        return im
    cy, ry = (rows[0] + rows[-1]) / 2, (rows[-1] - rows[0]) / 2 + 2
    cx, rx = im.width / 2 - 0.5, im.width / 2 - 1

    def inside(x, y):
        return ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0
    for y in range(rows[0], im.height):   # (Above the pool are bubbles and wisps.)
        for x in range(im.width):
            if px[x, y] in greens:
                if not inside(x, y):
                    px[x, y] = (0, 0, 0, 0)
                elif not (inside(x - 1, y) and inside(x + 1, y) and inside(x, y - 1) and inside(x, y + 1)):
                    px[x, y] = (*PAL["curse_300"], 255)
    return im


def prepare():
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)
    for anim, clips in KEEP.items():
        clips = clips if isinstance(clips, list) else [clips]
        for n, (clip, i) in enumerate((c, i) for c, frames in clips for i in frames):
            im = Image.open(SRC / f"{clip}_{i}.png").convert("RGBA")
            if anim in ("attack", "lash", "hurt", "shout"):
                im = _wipe_specks(im)
            im = _half(_lifted(im), 128)
            if anim == "death":
                _acid(im)
                if clip == "melt" and i >= 14:
                    _round_pool(im)
            im.save(OUT / f"{anim}_{n}.png")


if __name__ == "__main__":
    prepare()
    subprocess.run([sys.executable, "-B", str(HERE / "gen_monster_sheets_hd.py"), "skullslug"], check=True)
