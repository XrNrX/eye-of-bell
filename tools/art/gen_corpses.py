"""The heaps slain monsters leave (scripts/corpse_field.gd): art/monsters/corpses/<name>.png, 128 px wide, cropped so the lowest row is the
floor, from PixelLab pieces in tools/art/pieces/corpses/. `bones` for the skeletons, `body` for everything with flesh on it.
Run: python tools/art/gen_corpses.py"""
from pathlib import Path

from PIL import Image

from artio import save_png
from palette import PAL

PIECES = Path(__file__).parent / "pieces" / "corpses"


RAMPS = {  # Darkest to lightest: every pixel is put on one of these by its lightness, reds apart, so nothing comes out torch-gold or green.
    "bones": ["ink", "stone_900", "stone_800", "stone_700", "bone_500", "bone_300"],
    "body": ["ink", "stone_900", "stone_800", "stone_700", "stone_500", "bone_500"],
}
RED = ["ink", "blood_700", "blood_500"]


def lum(c):
    return 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]


def nearest(ramp, value):
    return min(ramp, key=lambda n: abs(lum(PAL[n]) - value))


def heap(name):
    img = Image.open(PIECES / f"{name}.png").convert("RGBA")
    src = img.copy().load()
    px = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = src[x, y]
            if a < 128:
                px[x, y] = (0, 0, 0, 0)
                continue
            edge = any(not (0 <= i < w and 0 <= j < h) or src[i, j][3] < 128 for i, j in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)))
            if edge:
                pick = "ink"
            elif name == "body" and b >= g and lum((r, g, b)) > 90:  # The pool came out a pale pinkish grey: wet blood.
                pick = "blood_500"
            else:
                pick = nearest(RED if r > 1.5 * max(g, b) else RAMPS[name], lum((r, g, b)))
            px[x, y] = (*PAL[pick], 255)
    return img.crop((0, 0, w, img.getbbox()[3]))


def build():
    return [save_png(heap(n), f"monsters/corpses/{n}.png") for n in ("bones", "body")]


if __name__ == "__main__":
    print(*build(), sep="\n")
