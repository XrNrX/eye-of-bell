"""The slime level's tiles (theme "slime"): the game's own stone, floor and ceiling smothered in slime.

Pieces are PixelLab `create_image_pro_from_style` pictures in tools/art/pieces/slime_level/ (logged in docs/asset_log.md), each made from a
128 crop of the game's own 256 tile as the style picture, in the game's palette, so one art pixel is one pixel of the 256 stone. Each 128
picture is made to tile (`gen_estate_tiles.seamless`: swapped with itself rolled half a tile over a Bayer band, so every pixel is one of
its own) and repeated 2x2 into a 256 tile.

    art/tiles/slime_wall_1..4.png  256  "thick drips" (style_wall_3): the same picture rolled and mirrored left-right, so faces side by side differ
    art/tiles/slime_floor.png      256  slime in the joints and slug trails (style_floor_1)
    art/tiles/slime_ceiling.png    256  green drips with slugs on it (style_ceiling_0)

Used by levels with THEME = "slime" (scripts/dungeon_map.gd, `theme`; dungeon_builder.gd and wall_decor.gd read it).

    python tools/art/gen_slime_tiles.py
"""
from pathlib import Path

import numpy as np
from PIL import Image

from artio import save_png
from gen_estate_tiles import seamless
from palette import PAL

PIECES = Path(__file__).parent / "pieces" / "slime_level"
WALL = "style_wall_3.png"
FLOOR = "style_floor_1.png"
CEILING = "style_ceiling_0.png"


def tile(img, band=14, x_only=False):
    """A 128 picture made seamless, then repeated 2x2 into 256."""
    s = seamless(img.convert("RGB"), band=band, x_only=x_only)
    out = Image.new("RGB", (256, 256))
    for x in (0, 128):
        for y in (0, 128):
            out.paste(s, (x, y))
    return out


def build():
    wall = Image.open(PIECES / WALL).convert("RGB")
    tiles = {"slime_floor": tile(Image.open(PIECES / FLOOR)), "slime_ceiling": tile(Image.open(PIECES / CEILING))}
    for i in range(1, 5):
        w = Image.fromarray(np.roll(np.asarray(wall), [0, 0, 48, 48][i - 1], axis=1))
        if i % 2 == 0:
            w = w.transpose(Image.FLIP_LEFT_RIGHT)
        tiles[f"slime_wall_{i}"] = tile(w, x_only=True)  # The drips hang from the top, so only the sides are blended.
    written = []
    for name, img in tiles.items():
        written.append(save_png(PAL.snap(img.convert("RGBA")), f"tiles/{name}.png"))
    return written


if __name__ == "__main__":
    for p in build():
        print(p)
