"""The Fighter's shield: art/items/shield.png and shield_floor.png (48x48) and shield_hud.png (24x24).

PLACEHOLDER art, drawn in code (listed in docs/asset_log.md) because the PixelLab subscription has expired: replace with PixelLab
pieces (a 48x48 icon and a native 32x32 hand icon, as for any item).
"""
from PIL import Image

from artio import save_png
from palette import PAL

# 24x24 logical: a battered round-topped wooden shield, rust-iron rim and boss.
ROWS = [
    "........................",
    "......KKKKKKKKKKKK......",
    ".....KRRRRRRRRRRRRK.....",
    "....KRWWWWWWWWWWWWRK....",
    "....KRWwwwwwwwwwwWRK....",
    "....KRWwwwwKwwwwwWRK....",
    "....KRWwwwwKwwwwwWRK....",
    "....KRWwwwwKwwwwwWRK....",
    "....KRWwwwKKKwwwwWRK....",
    "....KRWwwKRrRKwwwWRK....",
    "....KRWKKRrrrRKKKWRK....",
    "....KRWwwKRrRKwwwWRK....",
    "....KRWwwwKKKwwwwWRK....",
    "....KRWwwwwKwwwwwWRK....",
    ".....KRWwwwKwwwwWRK.....",
    ".....KRWwwwKwwwwWRK.....",
    "......KRWwwKwwwWRK......",
    "......KRWwwKwwwWRK......",
    ".......KRWwKwwWRK.......",
    "........KRWKwWRK........",
    ".........KRWWRK.........",
    "..........KRRK..........",
    "...........KK...........",
    "........................",
]
KEY = {"K": "ink", "R": "rust_700", "r": "rust_300", "W": "wood_700", "w": "wood_500"}


def build(scale=2):
    img = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
    for y, row in enumerate(ROWS):
        for x, c in enumerate(row):
            if c in KEY:
                img.putpixel((x, y), (*PAL[KEY[c]], 255))
    return [save_png(img, "items/shield.png", scale=2), save_png(img, "items/shield_floor.png", scale=2),
            save_png(img, "items/shield_hud.png", scale=1)]


if __name__ == "__main__":
    build()
