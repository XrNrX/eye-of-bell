"""The quiver (an item that holds arrows): art/items/quiver.png and quiver_floor.png (48x48) and quiver_hud.png (24x24).

PLACEHOLDER art, drawn in code (listed in docs/asset_log.md) because the PixelLab subscription has expired: replace with PixelLab
pieces (a 48x48 icon and a native 32x32 hand icon, as for any item).
"""
from PIL import Image

from artio import save_png
from palette import PAL

# 24x24 logical: a leather tube leaning right, a rust strap, three bone-feathered arrow shafts out of the top.
ROWS = [
    "........................",
    "..............K..K......",
    ".............KbK.KbK....",
    "..........K..KbK.KBK....",
    ".........KbK.KBKKBK.....",
    ".........KBK.KwKKw.K....",
    "..........Kw.KwKwK.K....",
    "..........KwKKwKwK......",
    "........KKKKKKKKKKK.....",
    ".......KLLLLLLLLLLK.....",
    ".......KLlllllllLK......",
    "......KLlllllllLLK......",
    "......KRRRRRRRRRRK......",
    "......KLllllllllLK......",
    ".....KLlllllllLLK.......",
    ".....KLllllllllLK.......",
    ".....KLlllllllLLK.......",
    "....KLllllllllLK........",
    "....KRRRRRRRRRRK........",
    "....KLlllllllLLK........",
    "....KLllllllLLK.........",
    ".....KLLLLLLLK..........",
    "......KKKKKKK...........",
    "........................",
]
KEY = {"K": "ink", "L": "wood_700", "l": "leather_400", "R": "rust_500", "b": "bone_300", "B": "bone_500", "w": "wood_500"}


def build(scale=2):
    img = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
    for y, row in enumerate(ROWS):
        for x, c in enumerate(row):
            if c in KEY:
                img.putpixel((x, y), (*PAL[KEY[c]], 255))
    return [save_png(img, "items/quiver.png", scale=2), save_png(img, "items/quiver_floor.png", scale=2),
            save_png(img, "items/quiver_hud.png", scale=1)]


if __name__ == "__main__":
    build()
