"""What a fake-out shows (7d.5b; scripts/fake_outs.gd):

  art/sprites/bat_sheet.png            8 frames of 128, a wingbeat: PixelLab, tools/art/pieces/fake_outs/flap_0..7.png
  art/sprites/niche_skull.png          the skull out of the wall niche (art/decals/niche.png), in plain bone colours
  art/decals/niche_bare.png, _out.png  the niche without it, its candle lit and put out, and their normal maps

Run it after gen_wall_decor.py or gen_niche_out.py redraws the niche, and after gen_normal_maps.py.
"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from artio import save_png
from palette import ART_DIR, PAL

PIECES = Path(__file__).parent / "pieces" / "fake_outs"
SKULL_BOX = (52, 78, 92, 114)     # Where the skull sits in the 128 px niche.
BONE = [(60, "ink"), (100, "stone_900"), (150, "bone_500"), (256, "bone_300")]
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
    niche = Image.open(ART_DIR / "decals" / "niche.png").convert("RGBA")
    written = [save_png(sheet, "sprites/bat_sheet.png"), save_png(by_brightness(niche.crop(SKULL_BOX), BONE), "sprites/niche_skull.png")]
    for name in ("niche", "niche_out"):
        bare = Image.open(ART_DIR / "decals" / f"{name}.png").convert("RGBA")
        bare.paste((0, 0, 0, 0), SKULL_BOX)
        to = name.replace("niche", "niche_bare")
        written.append(save_png(bare, f"decals/{to}.png"))
        normal = Image.open(ART_DIR / "normals" / "decals" / f"{name}_n.png").convert("RGB")
        normal.paste((128, 128, 255), SKULL_BOX)
        path = ART_DIR / "normals" / "decals" / f"{to}_n.png"
        normal.save(path)
        written.append(path)
    return written


if __name__ == "__main__":
    for p in build():
        print(p, Image.open(p).size)
