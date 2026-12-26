"""What the skull arches give (PixelLab, pieces/skull_arch/): the three jewels and the skull lamp, as item icons (48x48, also the floor
sprite) and hand icons (32x32), each put on its own few palette colours by brightness and given the 1 px ink outline; and
art/sprites/arch_skull_cracked.png, the arch's skull with cracks: the one that blows up.
"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from artio import save_png
from gen_fake_outs import by_brightness
from palette import ART_DIR, PAL

PIECES = Path(__file__).parent / "pieces" / "skull_arch"
RAMPS = {
    "blood_stone": [(35, "ink"), (75, "blood_700"), (190, "blood_500"), (256, "bone_300")],
    "ember_stone": [(35, "ink"), (62, "rust_700"), (100, "rust_500"), (150, "torch_700"), (195, "torch_500"), (256, "torch_300")],
    "pale_stone": [(20, "ink"), (90, "stone_500"), (150, "stone_300"), (225, "stone_100"), (256, "bone_300")],
    "skull_lamp": [(40, "ink"), (90, "wood_700"), (140, "bone_700"), (195, "bone_500"), (256, "bone_300")],
}
EYES = {"skull_lamp": [(15, 22, 23, 28), (25, 22, 33, 28)], "skull_lamp_32": [(9, 16, 15, 22), (17, 16, 24, 22)]}
CRACKS = [[(30, 1), (28, 6), (31, 10), (27, 15), (29, 19), (26, 22)], [(29, 8), (35, 12), (37, 17)], [(12, 33), (9, 37), (12, 41), (10, 45)]]


def outlined(im):
    out = im.copy()
    for y in range(im.height):
        for x in range(im.width):
            if im.getpixel((x, y))[3] == 0 and any(0 <= x + dx < im.width and 0 <= y + dy < im.height and im.getpixel((x + dx, y + dy))[3] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out.putpixel((x, y), (*PAL["ink"], 255))
    return out


def coloured(name):
    src = Image.open(PIECES / f"{name}.png").convert("RGBA")
    out = by_brightness(src, RAMPS[name.replace("_32", "")])
    for box in EYES.get(name, []):  # The light in its eyes.
        out.paste(by_brightness(src.crop(box), [(60, "ink"), (110, "rust_500"), (165, "torch_700"), (210, "torch_500"), (256, "torch_300")]), box[:2])
    return outlined(out)


def cracked():
    im = Image.open(ART_DIR / "sprites" / "arch_skull.png").convert("RGBA")
    down = {PAL["bone_300"]: PAL["bone_500"], PAL["bone_500"]: PAL["bone_700"], PAL["bone_700"]: PAL["wood_700"]}
    for y in range(im.height):
        for x in range(im.width):
            p = im.getpixel((x, y))
            if p[3] and ((x * 7 + y * 13) % 5 < 2 or y < 8):  # Scorched, most at the crown.
                im.putpixel((x, y), (*down.get(p[:3], p[:3]), 255))
    for line in CRACKS:
        for (x0, y0), (x1, y1) in zip(line, line[1:]):
            n = max(abs(x1 - x0), abs(y1 - y0))
            for i in range(n + 1):
                at = (round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n))
                if im.getpixel(at)[3]:
                    im.putpixel(at, (*PAL["ink"], 255))
    return im


def build():
    written = [save_png(cracked(), "sprites/arch_skull_cracked.png")]
    for name in RAMPS:
        icon = coloured(name)
        x0, y0, x1, y1 = icon.getbbox()
        cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
        hud = coloured(name + "_32") if name == "skull_lamp" else icon.crop((cx - 16, cy - 16, cx + 16, cy + 16))
        written += [save_png(icon, f"items/{name}.png"), save_png(icon, f"items/{name}_floor.png"), save_png(hud, f"items/{name}_hud.png")]
    return written


if __name__ == "__main__":
    for p in build():
        print(p, Image.open(p).size)
