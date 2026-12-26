"""What a fake-out shows (7d.5b; scripts/fake_outs.gd):

  art/sprites/bat_sheet.png            8 frames of 128, a wingbeat: PixelLab, tools/art/pieces/fake_outs/flap_0..7.png
The skull and its arch are gen_skull_arch.py's.
"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from artio import save_png
from palette import PAL

PIECES = Path(__file__).parent / "pieces" / "fake_outs"
BAT = [(28, "ink"), (50, "wood_700"), (78, "wood_500"), (125, "leather_400"), (170, "bone_500"), (256, "bone_300")]


def by_brightness(im, ramp):
    out = im.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            light = (r * 3 + g * 6 + b) // 10
            px[x, y] = (*PAL[next(name for top, name in ramp if light < top)], 255) if a > 127 else (0, 0, 0, 0)
    return out


def build():
    frames = [by_brightness(Image.open(PIECES / f"flap_{i}.png").convert("RGBA"), BAT) for i in range(8)]
    sheet = Image.new("RGBA", (128 * len(frames), 128), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        sheet.paste(f, (128 * i, 0))
    return [save_png(sheet, "sprites/bat_sheet.png")]


if __name__ == "__main__":
    for p in build():
        print(p, Image.open(p).size)
