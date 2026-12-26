"""The skull arch's pictures (scripts/skull_arch.gd builds the rest out of the wall's own stone):

  art/sprites/arch_skull.png   the skull (PixelLab, pieces/skull_arch/skull.png) in bone colours; the game rounds it into a solid
  art/decals/arch_grit.png     grit and scratches along the foot of a wall that moves: a secret door's tell
"""
import random
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from artio import save_png
from gen_fake_outs import by_brightness
from palette import PAL

PIECE = Path(__file__).parent / "pieces" / "skull_arch" / "skull.png"
BONE = [(30, "ink"), (90, "wood_700"), (150, "bone_700"), (205, "bone_500"), (256, "bone_300")]


def grit():
    rng = random.Random(77)
    im = Image.new("RGBA", (240, 96), (0, 0, 0, 0))  # The wall is along the top edge.
    px = im.load()
    for _ in range(900):  # Crumbs, thick by the wall.
        x, y = rng.randrange(240), int(abs(rng.gauss(0, 20)))
        if y < 96:
            c = PAL[rng.choice(["stone_300", "stone_300", "stone_100", "bone_500", "stone_500"])]
            for dx, dy in [(0, 0), (1, 0), (1, 1), (0, 1)][:rng.choice([1, 2, 4])]:
                if x + dx < 240 and y + dy < 96:
                    px[x + dx, y + dy] = (*c, 255)
    for _ in range(16):  # Short scratches out from the wall.
        x = rng.randrange(8, 232)
        for y in range(rng.randrange(2, 10), rng.randrange(40, 92)):
            if rng.random() < 0.8:
                px[x + (y // 17), y] = (*PAL["stone_100"], 255)
    return im


def build():
    skull = by_brightness(Image.open(PIECE).convert("RGBA"), BONE)
    x0, y0, x1, y1 = skull.getbbox()
    return [save_png(skull.crop((x0 - 1, y0 - 1, x1 + 1, y1 + 1)), "sprites/arch_skull.png"), save_png(grit(), "decals/arch_grit.png")]


if __name__ == "__main__":
    for p in build():
        print(p, Image.open(p).size)
