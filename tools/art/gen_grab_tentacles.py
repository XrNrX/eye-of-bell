"""The tentacles laid over the 3D view while a monster's grab holds the party (art/ui/grab_tentacles.png, drawn by scripts/web_overlay.gd made
with GRAB_PATH; Party.grab_party).

Source: pieces/spells/grab/grab_tentacles_raw.png, a 208x128 PixelLab picture (create_image_pixflux, seed 24, 1 generation, colours forced from
the tentacled horror's picture) of sucker-lined tentacles curling in from the edges. Its top-right tentacle ends in a snake's head, so the clean
left half is mirrored onto the right and the original bottom tentacles are laid back over it; specks under SPECK pixels are dropped. Snapped to
the horror's own darker colours only (COLOURS: a plain palette snap made the highlights a glaring curse green, brighter than he is). Shown at 2x over the dungeon view (a 416x256 block, 208x128 art pixels), the middle left open so the monster stays in sight.
"""
from pathlib import Path

from PIL import Image, ImageOps

from artio import save_png
from palette import Palette

SRC = Path(__file__).resolve().parent / "pieces" / "spells" / "grab" / "grab_tentacles_raw.png"
SPECK = 20   # Opaque clumps smaller than this many pixels are dropped.
# The colours of the horror's sheet that cover 1% of it or more, less its three brightest (stone_100, curse_300, bone_300), so the overlay stays dim.
COLOURS = ["ink", "soil_900", "stone_800", "stone_700", "wood_700", "wood_500", "moss_900", "moss_700", "moss_500", "bone_700", "bone_500", "stone_300"]


def _compose(im):
    w, h = im.size
    half = w // 2
    left = im.crop((0, 0, half, h))
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.paste(left, (0, 0))
    out.paste(ImageOps.mirror(left), (half, 0))
    out.paste(Image.new("RGBA", (66, h - 82), (0, 0, 0, 0)), (half, 82))   # (The mirrored bottom: the original's own goes back below.)
    out.alpha_composite(im.crop((80, 82, 170, h)), (80, 82))
    return out


def _drop_specks(im):
    px = im.load()
    w, h = im.size
    seen = set()
    for y in range(h):
        for x in range(w):
            if px[x, y][3] < 128 or (x, y) in seen:
                continue
            clump, todo = [], [(x, y)]
            seen.add((x, y))
            while todo:
                cx, cy = todo.pop()
                clump.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in seen and px[nx, ny][3] >= 128:
                        seen.add((nx, ny))
                        todo.append((nx, ny))
            if len(clump) < SPECK:
                for cx, cy in clump:
                    px[cx, cy] = (0, 0, 0, 0)
    for y in range(h):
        for x in range(w):
            if px[x, y][3] < 128:
                px[x, y] = (0, 0, 0, 0)
    return im


def build(scale=None):
    img = _drop_specks(_compose(Image.open(SRC).convert("RGBA")))
    pal = Palette.load()
    allowed = [pal.colors[n] for n in COLOURS]
    px = img.load()
    cache = {}
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if a:
                c = cache.setdefault((r, g, b), min(allowed, key=lambda q: (q[0] - r) ** 2 + (q[1] - g) ** 2 + (q[2] - b) ** 2))
                px[x, y] = (*c, 255)
    return [save_png(img, "ui/grab_tentacles.png")]


if __name__ == "__main__":
    for p in build():
        print(p)
