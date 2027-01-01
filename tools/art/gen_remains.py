"""The fallen adventurers (scripts/remains_field.gd): art/remains/<name>.png, 176 px wide, cropped so the lowest row is the floor, from the
PixelLab pieces (each body whole, and `_searched`) in tools/art/pieces/remains/. Old bone, cold iron and rotten cloth: nothing bright, and no curse green.
Run: python tools/art/gen_remains.py"""
from pathlib import Path

from PIL import Image

from artio import save_png
from palette import PAL

ART = Path(__file__).resolve().parents[2] / "art"
PIECES = Path(__file__).parent / "pieces" / "remains"
RAMPS = {  # Darkest to lightest; a pixel goes on the ramp of its kind, by its lightness.
    "bone": ["ink", "stone_900", "soil_900", "wood_700", "bone_700", "bone_500", "bone_300"],
    "iron": ["ink", "stone_900", "stone_800", "stone_700", "stone_500", "stone_300"],
    "cloth": ["ink", "soil_900", "wood_700", "wood_500", "leather_400"],
    "rust": ["ink", "soil_900", "rust_700", "rust_500"],
}
DIM = 0.8  # The pictures come out brighter than anything in the dungeon.


def lum(c):
    return 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]


def kind(r, g, b):
    top, low = max(r, g, b), min(r, g, b)
    if r > 1.9 * b and r > 1.5 * g:
        return "rust"
    if r > 1.6 * b:
        return "cloth"
    if top - low < 24 and b >= r - 4 or b > r:
        return "iron"
    return "bone"


def body(name):
    img = Image.open(PIECES / f"{name}.png").convert("RGBA")
    px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if a < 128:
                px[x, y] = (0, 0, 0, 0)
                continue
            ramp = RAMPS[kind(r, g, b)]
            want = lum((r, g, b)) * DIM
            px[x, y] = (*PAL[min(ramp, key=lambda n: abs(lum(PAL[n]) - want))], 255)
    return img.crop((0, 0, img.width, img.getbbox()[3]))


def note():
    """The paper a note is written on (scripts/note_panel.gd): the corner map's torn sheet without its stains, a dirty rim round it."""
    img = Image.open(ART / "ui/map_parchment.png").convert("RGBA")
    out = img.copy()
    for y in range(img.height):
        for x in range(img.width):
            if img.getpixel((x, y))[3] == 0:
                continue
            near = [(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            rim = any(not (0 <= a < img.width and 0 <= b < img.height) or img.getpixel((a, b))[3] == 0 for a, b in near)
            out.putpixel((x, y), (*PAL["rust_700" if rim else "bone_500"], 255))
    return out


def build():
    return [save_png(note(), "ui/note.png")] + [save_png(body(p.stem), f"remains/{p.stem}.png") for p in sorted(PIECES.glob("body_*.png"))]


if __name__ == "__main__":
    print(*build(), sep="\n")
