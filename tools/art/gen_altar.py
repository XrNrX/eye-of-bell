"""PLACEHOLDER art for the offering altar and its offerings (roadmap 7e.5), drawn in code because the PixelLab subscription had expired
(listed in docs/asset_log.md; replace with PixelLab pieces): art/altar/altar.png (64x48, standing on the bottom of its frame) and
art/items/bone.png, skull.png (48x48) with their 24x24 _hud versions. Palette colours only. Run: python tools/art/gen_altar.py"""
from PIL import Image, ImageDraw

from artio import save_png
from palette import PAL


def c(name):
    return PAL[name] + (255,)


def outline(img):
    """A 1 px ink outline round every opaque shape."""
    src = img.load()
    out = img.copy()
    px = out.load()
    for y in range(img.height):
        for x in range(img.width):
            if src[x, y][3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < img.width and 0 <= ny < img.height and src[nx, ny][3]:
                    px[x, y] = c("ink")
                    break
    return out


def altar():
    img = Image.new("RGBA", (64, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle((12, 42, 51, 46), fill=c("stone_700"))   # Foot.
    d.rectangle((17, 20, 46, 41), fill=c("stone_700"))   # Pedestal...
    d.rectangle((17, 20, 21, 41), fill=c("stone_500"))   # ...lit on the left...
    d.rectangle((42, 20, 46, 41), fill=c("stone_800"))   # ...dark on the right.
    d.rectangle((4, 12, 59, 20), fill=c("stone_500"))    # Slab front.
    d.rectangle((4, 19, 59, 20), fill=c("stone_800"))
    d.polygon([(9, 5), (54, 5), (59, 12), (4, 12)], fill=c("stone_300"))  # Slab top.
    d.polygon([(19, 7), (44, 7), (47, 10), (16, 10)], fill=c("stone_800"))  # The hollow.
    for x, y0, y1 in ((10, 12, 17), (11, 12, 14), (50, 12, 19), (36, 20, 26)):  # Old blood.
        d.line((x, y0, x, y1), fill=c("blood_700"))
    d.rectangle((26, 25, 37, 33), fill=c("bone_700"))    # A carved face.
    d.rectangle((28, 34, 35, 36), fill=c("bone_700"))
    d.rectangle((28, 28, 30, 30), fill=c("ink"))
    d.rectangle((33, 28, 35, 30), fill=c("ink"))
    d.point([(29, 29), (34, 29)], fill=c("curse_500"))
    d.line((30, 35, 33, 35), fill=c("ink"))
    d.line([(52, 14), (49, 17), (51, 20)], fill=c("ink"))  # Cracks.
    d.line([(22, 38), (24, 41), (23, 45)], fill=c("ink"))
    return outline(img)


def bone(size):
    img = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.line((6, 17, 17, 6), fill=c("bone_500"), width=3)
    d.line((6, 16, 16, 6), fill=c("bone_300"))
    for x, y in ((3, 16), (6, 19), (15, 3), (18, 6)):  # Knuckled ends.
        d.ellipse((x - 1, y - 1, x + 2, y + 2), fill=c("bone_500"))
        d.point((x, y - 1), fill=c("bone_300"))
    d.point([(11, 13), (12, 12)], fill=c("bone_700"))
    img = outline(img)
    return img.resize((size, size), Image.NEAREST)


def skull(size):
    img = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse((4, 3, 19, 16), fill=c("bone_500"))
    d.ellipse((5, 4, 15, 11), fill=c("bone_300"))
    d.rectangle((8, 14, 15, 20), fill=c("bone_500"))
    d.rectangle((7, 9, 10, 12), fill=c("ink"))
    d.rectangle((13, 9, 16, 12), fill=c("ink"))
    d.point([(11, 14), (12, 14), (11, 13)], fill=c("ink"))
    for x in (9, 11, 13):
        d.line((x, 17, x, 19), fill=c("bone_700"))
    d.line((14, 4, 12, 8), fill=c("bone_700"))
    img = outline(img)
    return img.resize((size, size), Image.NEAREST)


def build():
    return [save_png(altar(), "altar/altar.png"),
            save_png(bone(48), "items/bone.png"), save_png(bone(24), "items/bone_hud.png"),
            save_png(skull(48), "items/skull.png"), save_png(skull(24), "items/skull_hud.png")]


if __name__ == "__main__":
    print("\n".join(str(p) for p in build()))
