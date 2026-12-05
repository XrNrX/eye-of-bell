"""The small warm mark on a portrait while a hero has a level waiting: art/ui/level_mark.png (16x12, a 2x chevron).

PLACEHOLDER art, drawn in code (listed in docs/asset_log.md): to be replaced with PixelLab art.
"""
from PIL import Image

from artio import save_png
from palette import PAL

ROWS = [
    "...KK...",
    "..KHHK..",
    ".KHHHHK.",
    "KHHKKHHK",
    "KMK..KMK",
    ".K....K.",
]
KEY = {"K": "ink", "H": "torch_300", "M": "torch_500"}


def build(scale=2):
    img = Image.new("RGBA", (len(ROWS[0]), len(ROWS)), (0, 0, 0, 0))
    for y, row in enumerate(ROWS):
        for x, c in enumerate(row):
            if c in KEY:
                img.putpixel((x, y), (*PAL[KEY[c]], 255))
    return [save_png(img, "ui/level_mark.png", scale=scale)]


if __name__ == "__main__":
    build()
