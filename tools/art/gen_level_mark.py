"""The small warm marks on a portrait: art/ui/level_mark.png (16x12, a 2x chevron: a level waits) and art/ui/points_mark.png
(14x14, a 2x plus: ability points not yet spent).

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
PLUS = [
    "..KKK..",
    "..KHK..",
    "KKKHKKK",
    "KHHHHHK",
    "KKKMKKK",
    "..KMK..",
    "..KKK..",
]
KEY = {"K": "ink", "H": "torch_300", "M": "torch_500"}


def build(scale=2):
    img = Image.new("RGBA", (len(ROWS[0]), len(ROWS)), (0, 0, 0, 0))
    for y, row in enumerate(ROWS):
        for x, c in enumerate(row):
            if c in KEY:
                img.putpixel((x, y), (*PAL[KEY[c]], 255))
    plus = Image.new("RGBA", (len(PLUS[0]), len(PLUS)), (0, 0, 0, 0))
    for y, row in enumerate(PLUS):
        for x, c in enumerate(row):
            if c in KEY:
                plus.putpixel((x, y), (*PAL[KEY[c]], 255))
    return [save_png(img, "ui/level_mark.png", scale=scale), save_png(plus, "ui/points_mark.png", scale=scale)]


if __name__ == "__main__":
    build()
