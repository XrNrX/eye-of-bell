"""The 128x128 party portraits (hires-720 branch) from PixelLab pieces in tools/art/pieces/portraits_hd/<hero>.png.

Every piece is a PixelLab picture (create_image_pro_from_style, 128x128, transparent). The first pieces were img2img of the old 64x64
portraits; they were redrawn on 23 Dec 2026 in the style of the later ones so that all twelve match (the old ones are in git before that).
The picture is snapped to the palette, its greens are turned to grey (`ungreen`) and it is saved as portrait.png; the hurt and dead
pictures are derived from it (gen_portraits.hurt_variant / cursed_dead_variant). party_hud scales a portrait to its box
(`ignore_texture_size`), so no code depends on the size.

A class's other portraits (the party screen's arrows, scripts/portraits.gd) are <hero>_2.png, <hero>_3.png...: they become
portrait_2.png, portrait_2_hurt.png, portrait_2_dead.png. The Druid's beast shapes (FORMS) go beside her own as bear.png and wolf.png.
The minion's skull keeps the one green thing in it, the spark in its eye.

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
HEROES = ["fighter", "cleric", "thief", "mage", "barbarian", "monk", "druid", "paladin", "ranger", "bard", "necromancer", "spellsword", "minion"]
FORMS = {"druid_bear": "druid/bear", "druid_wolf": "druid/wolf"}


# Pale steel and skin snap onto the palette's greens, which belong to the curse: the portraits get the grey as light instead.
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
        return img  # Already transparent.
    bg = a[0, 0, :3].copy()
    same = (a[..., :3] == bg).all(axis=2)
    a[same, 3] = 0
    return Image.fromarray(a, "RGBA")


def keep_spark(img):
    """The brightest pixel in the skull's right-hand eye socket and its neighbours go to the curse greens."""
    a = np.asarray(img).copy()
    box = a[45:66, 70:95, :3].astype(int).sum(axis=2) * (a[45:66, 70:95, 3] > 0)
    dark = [(box[max(0, y - 6):y + 7, max(0, x - 6):x + 7].mean(), y, x) for y, x in zip(*np.where(box >= np.percentile(box, 90)))]
    _, y, x = min(dark)  # Bright, with the darkest surroundings.
    y, x = y + 45, x + 70
    for dy in range(-3, 4):  # A diamond of light big enough to read at the panel's size.
        for dx in range(-3, 4):
            far = abs(dy) + abs(dx)
            if far <= 3:
                a[y + dy, x + dx, :3] = PAL["curse_300" if far <= 1 else "curse_500" if far == 2 else "curse_700"]
    return Image.fromarray(a, "RGBA")


def build():
    os.environ["ART_OVERWRITE_IMPORTED"] = "1"  # The portraits are listed as imported art; this replaces them on purpose.
    written = []
    for h in HEROES:
        living = ungreen(PAL.snap(keyed(PIECES / f"{h}.png")))
        if h == "minion":
            living = keep_spark(living)
        written.append(save_png(living, f"portraits/{h}/portrait.png"))
        written.append(save_png(hurt_variant(living), f"portraits/{h}/portrait_hurt.png"))
        written.append(save_png(cursed_dead_variant(living), f"portraits/{h}/portrait_dead.png"))
        for piece in sorted(PIECES.glob(f"{h}_[2-9].png")):
            name = f"portraits/{h}/portrait_{piece.stem[-1]}"
            living = ungreen(PAL.snap(keyed(piece)))
            written.append(save_png(living, f"{name}.png"))
            written.append(save_png(hurt_variant(living), f"{name}_hurt.png"))
            written.append(save_png(cursed_dead_variant(living), f"{name}_dead.png"))
    for piece, name in FORMS.items():
        living = ungreen(PAL.snap(keyed(PIECES / f"{piece}.png")))
        written.append(save_png(living, f"portraits/{name}.png"))
        written.append(save_png(hurt_variant(living), f"portraits/{name}_hurt.png"))
        written.append(save_png(cursed_dead_variant(living), f"portraits/{name}_dead.png"))
    return written


if __name__ == "__main__":
    for p in build():
        print(p)
