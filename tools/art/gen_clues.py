"""The clues an ambush leaves (7d.5; scripts/ambush_clues.gd), from PixelLab pieces in tools/art/pieces/clues/:

  art/decals/clue_claws.png   four long gouges in the stone: the one good gash of gash.png, stretched, set four times, its pit made black
                              and its far lip pale (light comes from the top left)
  art/decals/clue_bones.png   the heap of gnawed bones, as drawn
  art/decals/clue_drag.png    the two smeared streaks, dried a shade darker
"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from artio import save_png
from palette import PAL

PIECES = Path(__file__).parent / "pieces" / "clues"
GASHES = [(8, 26, 104), (38, 8, 136), (70, 4, 140), (102, 20, 112)]   # Left, top and length of each.
SLANT = 0.22     # Pixels to the left for each one down.
GASH_W = 18


def claws():
    im = Image.open(PIECES / "gash.png").convert("RGBA")
    im = im.crop((0, 0, 76, 160))   # The left one of its two.
    im = im.crop(im.getbbox())
    out = Image.new("RGBA", (160, 160), (0, 0, 0, 0))
    px = out.load()
    for x0, y0, length in GASHES:
        mask = im.resize((GASH_W, length), Image.NEAREST).getchannel("A").load()
        for y in range(length):
            row = [x for x in range(GASH_W) if mask[x, y] > 127]
            if not row:
                continue
            at = x0 + 30 - round(y * SLANT)
            for x in row:
                px[at + x, y0 + y] = (*PAL["stone_900" if x < row[0] + 2 and len(row) > 5 else "ink"], 255)
            lip = at + row[-1] + 1
            px[lip, y0 + y] = (*PAL["stone_100"], 255)
            if len(row) > 6:
                px[lip + 1, y0 + y] = (*PAL["stone_300"], 255)
    return out.crop(out.getbbox())


def drag():
    im = PAL.snap(Image.open(PIECES / "drag.png").convert("RGBA"))
    names = {"blood_500": "blood_700", "rust_300": "blood_500", "rust_500": "blood_500", "torch_500": "blood_500", "bone_300": "blood_500", "bone_500": "blood_500"}
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            name = PAL.name_of((r, g, b)) if a else None
            if name in names:
                px[x, y] = (*PAL[names[name]], a)
    return im


def bones():
    im = Image.open(PIECES / "bones.png").convert("RGBA")
    ramp = [(40, "ink"), (75, "stone_900"), (115, "stone_700"), (160, "stone_500"), (205, "bone_500"), (256, "bone_300")]
    px = im.load()
    for y in range(im.height):   # By brightness: a plain snap turned its greys green.
        for x in range(im.width):
            r, g, b, a = px[x, y]
            light = (r * 3 + g * 6 + b) // 10
            px[x, y] = (*PAL[next(name for top, name in ramp if light < top)], 255) if a > 127 else (0, 0, 0, 0)
    return im.crop(im.getbbox())


def build():
    return [save_png(claws(), "decals/clue_claws.png"), save_png(bones(), "decals/clue_bones.png"), save_png(drag(), "decals/clue_drag.png")]


if __name__ == "__main__":
    for p in build():
        print(p, Image.open(p).size)
