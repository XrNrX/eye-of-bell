"""The chicken a polymorphed monster turns into (data/statuses/polymorphed.tres, Polymorph All, test room only).

From the PixelLab picture pieces/chicken/chicken_raw.png (create_image_pixflux, 96x96, 2026-12-11; see docs/asset_log.md).
PixelLab stood it on a dark stone disc with pale scraps on it: everything from the disc down is cut away except the orange
legs and feet, the 1px ink outline is put back round them, and the colours are snapped to the palette WITHOUT the curse
greens, moss, slime or bruise purples (green is the curse's colour, and a plain snap turned the white feathers green).

    python tools/art/gen_chicken.py
Writes art/monsters/chicken/chicken.png (one frame, cropped to the bird) and the spell's menu icon
art/spells/icons/polymorph_all.png (16x16, the bird shrunk to fit; a stand-in until a PixelLab icon is made).
"""
from pathlib import Path

from PIL import Image

from artio import save_png
from outline import add_outline
from palette import PAL

HERE = Path(__file__).resolve().parent
RAW = HERE / "pieces" / "chicken" / "chicken_raw.png"
DISC_TOP = 75  # The first row of the stone disc in the raw picture; above it everything is the bird.


ALLOWED = [rgb for name, rgb in PAL.colors.items() if PAL.groups[name] not in ("curse", "green", "purple")]


def snap(img):
    """Every opaque pixel to its nearest allowed palette colour."""
    out = img.convert("RGBA")
    px = out.load()
    cache = {}
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a:
                c = cache.get((r, g, b))
                if c is None:
                    c = cache[(r, g, b)] = min(ALLOWED, key=lambda q: (q[0] - r) ** 2 + (q[1] - g) ** 2 + (q[2] - b) ** 2)
                px[x, y] = (*c, 255)
            else:
                px[x, y] = (0, 0, 0, 0)
    return out


def _is_leg(rgb):
    r, g, b = rgb
    return r > 120 and r - b > 60 and g > 60  # The orange-yellow legs and feet.


def bird():
    src = Image.open(RAW).convert("RGBA")
    out = Image.new("RGBA", src.size, (0, 0, 0, 0))
    sp, op = src.load(), out.load()
    for y in range(src.height):
        for x in range(src.width):
            p = sp[x, y]
            if p[3] < 128:
                continue
            if y < DISC_TOP or _is_leg(p[:3]):
                op[x, y] = (p[0], p[1], p[2], 255)
    # Above the disc the picture's own background was removed; below it only the legs are left, so outline them again.
    legs = Image.new("RGBA", src.size, (0, 0, 0, 0))
    legs.paste(out.crop((0, DISC_TOP - 2, src.width, src.height)), (0, DISC_TOP - 2))
    ringed = add_outline(legs, PAL["ink"])
    lp, rp = out.load(), ringed.load()
    for y in range(DISC_TOP - 1, src.height):
        for x in range(src.width):
            if lp[x, y][3] == 0 and rp[x, y][3]:
                lp[x, y] = rp[x, y]
    out = snap(out)
    return out.crop(out.getbbox())


def build():
    chicken = bird()
    written = [save_png(chicken, "monsters/chicken/chicken.png")]
    icon = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    small = chicken.copy()
    small.thumbnail((16, 16), Image.NEAREST)
    icon.paste(small, ((16 - small.width) // 2, 16 - small.height))
    written.append(save_png(snap(icon), "spells/icons/polymorph_all.png"))
    return written


if __name__ == "__main__":
    for path in build():
        print(path)
