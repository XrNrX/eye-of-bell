"""The 128x128 party portraits (hires-720 branch) from PixelLab pieces in tools/art/pieces/portraits_hd/<hero>.png.

Each piece is the old 64x64 portrait doubled and redrawn by PixelLab (img2img, init strength 130: same face and pose, far finer drawing).
PixelLab flattens the old transparent background onto a flat grey, so every pixel of exactly that colour (the corner pixel's) becomes
transparent again. The picture is snapped to the palette and saved as portrait.png; the hurt and dead pictures are derived from it as
before (gen_portraits.hurt_variant / cursed_dead_variant), now at 128. party_hud scales a portrait to its 64x64 box
(`ignore_texture_size`), so no code depends on the size.

A class's other portraits (the party screen's arrows, scripts/portraits.gd) are <hero>_2.png, <hero>_3.png...: PixelLab pictures made
with the four originals as the style reference, already transparent. They become portrait_2.png, portrait_2_hurt.png, portrait_2_dead.png.

    python tools/art/gen_portraits_hd.py
"""
import json
import os
from pathlib import Path

import numpy as np
from PIL import Image

from artio import save_png
from gen_portraits import cursed_dead_variant, hurt_variant
from palette import PAL

PIECES = Path(__file__).parent / "pieces" / "portraits_hd"
HEROES = ["fighter", "cleric", "thief", "mage"]


# Pale steel and skin snap onto the palette's greens, which belong to the curse: the later portraits get the grey as light instead.
UNGREEN = {"curse_300": "stone_100", "curse_500": "stone_100", "slime_300": "stone_300", "curse_700": "stone_500", "moss_500": "stone_500",
           "moss_700": "stone_700", "moss_900": "stone_900"}


def ungreen(img):
    names = {c["name"]: tuple(int(c["hex"][i:i + 2], 16) for i in (1, 3, 5))
             for c in json.loads((Path(__file__).parent / "palette.json").read_text())["colors"]}
    a = np.asarray(img.convert("RGBA")).copy()
    old = a.copy()
    for green, grey in UNGREEN.items():
        a[(old[..., :3] == names[green]).all(axis=2), :3] = names[grey]
    return Image.fromarray(a, "RGBA")


def keyed(path):
    img = Image.open(path).convert("RGBA")
    a = np.asarray(img).copy()
    if a[0, 0, 3] == 0:
        return img  # Already transparent (the later portraits).
    bg = a[0, 0, :3].copy()
    same = (a[..., :3] == bg).all(axis=2)
    a[same, 3] = 0
    return Image.fromarray(a, "RGBA")


def build():
    os.environ["ART_OVERWRITE_IMPORTED"] = "1"  # The portraits are listed as imported art; this replaces them on purpose.
    written = []
    for h in HEROES:
        living = PAL.snap(keyed(PIECES / f"{h}.png"))
        written.append(save_png(living, f"portraits/{h}/portrait.png"))
        written.append(save_png(hurt_variant(living), f"portraits/{h}/portrait_hurt.png"))
        written.append(save_png(cursed_dead_variant(living), f"portraits/{h}/portrait_dead.png"))
        for piece in sorted(PIECES.glob(f"{h}_[2-9].png")):
            name = f"portraits/{h}/portrait_{piece.stem[-1]}"
            living = ungreen(PAL.snap(keyed(piece)))
            written.append(save_png(living, f"{name}.png"))
            written.append(save_png(hurt_variant(living), f"{name}_hurt.png"))
            written.append(save_png(cursed_dead_variant(living), f"{name}_dead.png"))
    return written


if __name__ == "__main__":
    for p in build():
        print(p)
