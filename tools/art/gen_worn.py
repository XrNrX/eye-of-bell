"""The worn gear of the inventory's body slots (PixelLab, pieces/worn/<name>.png, 48x48): put on the palette by brightness, outlined, and
written as the inventory and floor picture and a 32x32 hand-size one (what the inventory's slots show); and art/ui/slot_<place>.png, the
faint silhouette in an empty slot.
And the full-length figures behind the slots: pieces/figures/<class>.png -> art/figures/<class>.png (snapped to the palette, trimmed).
"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from artio import save_png
from gen_fake_outs import by_brightness
from gen_skull_gifts import outlined
from palette import ART_DIR, PAL

PIECES = Path(__file__).parent / "pieces"
LEATHER = [(30, "ink"), (62, "wood_700"), (95, "wood_500"), (140, "leather_400"), (195, "bone_700"), (256, "bone_500")]
IRON = [(35, "ink"), (70, "stone_700"), (110, "stone_500"), (160, "stone_300"), (256, "stone_100")]
RAMPS = {"leather_leggings": LEATHER, "leather_boots": LEATHER, "leather_gloves": LEATHER, "travel_cloak": [(35, "ink"), (75, "stone_800"), (105, "stone_700"), (140, "stone_500"), (256, "stone_300")],
         "tooth_necklace": [(35, "ink"), (62, "wood_700"), (95, "wood_500"), (165, "bone_500"), (256, "bone_300")], "iron_ring": IRON,
         "chain_leggings": IRON, "iron_gauntlets": IRON, "quartz_pendant": IRON, "moonstone_ring": [(35, "ink"), (90, "stone_500"), (140, "stone_300"), (215, "stone_100"), (256, "bone_300")],
         "hobnailed_boots": LEATHER[:4] + [(165, "stone_300"), (256, "stone_100")], "rat_fur_cloak": LEATHER,
         "bone_ring": [(35, "ink"), (85, "bone_700"), (165, "bone_500"), (256, "bone_300")], "copper_ring": [(35, "ink"), (70, "rust_700"), (125, "rust_500"), (256, "rust_300")]}
PLACES = {"legs": "leather_leggings", "boots": "leather_boots", "gloves": "leather_gloves", "cloak": "travel_cloak", "neck": "tooth_necklace", "ring": "iron_ring",
          "hand": "short_sword", "armour": "leather_armour", "head": "leather_cap"}
FIGURE = (200, 280)  # The most a figure may be: twice its place in the inventory (inventory_screen.gd).


def small(im):
    """The picture in 32x32, its longest side 30: nearest, so no colour is mixed."""
    im = im.crop(im.getbbox())
    k = min(1.0, 30 / max(im.size))
    im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.NEAREST)
    out = Image.new("RGBA", (32, 32))
    out.paste(im, ((32 - im.width) // 2, (32 - im.height) // 2))
    return out


def silhouette(im):
    out = Image.new("RGBA", im.size)
    for y in range(im.height):
        for x in range(im.width):
            if im.getpixel((x, y))[3]:
                out.putpixel((x, y), (*PAL["stone_300"], 255))
    return out


def snap(im, purple=False, lift=False, steel=False):
    """Each pixel to the nearest palette colour, greens left out (the curse's), and purple but for the Thief's hood. `lift` brightens the
    darkest parts below the head (the Necromancer's coat was lost against the window)."""
    allowed = [PAL[n] for n in PAL.names if not n.startswith(("curse", "moss", "slime") if purple else ("curse", "moss", "slime", "bruise"))]
    seen = {}
    out = Image.new("RGBA", im.size)
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = im.getpixel((x, y))
            if a < 128:
                continue
            if lift and y > 44 and max(r, g, b) < 90:
                r, g, b = (min(255, int(v * 1.35) + 9) for v in (r, g, b))
            elif steel and min(r, g, b) > 130 and max(r, g, b) - min(r, g, b) < 30:  # White cloth and bright steel: by brightness only, or the bone colours make yellow streaks of them.
                r = g = b = (r + g + b) // 3
                out.putpixel((x, y), (*PAL["stone_300" if r < 155 else "stone_100"], 255))
                continue
            if (r, g, b) not in seen:
                seen[(r, g, b)] = min(allowed, key=lambda c: 2 * (c[0] - r) ** 2 + 4 * (c[1] - g) ** 2 + 3 * (c[2] - b) ** 2)
            out.putpixel((x, y), (*seen[(r, g, b)], 255))
    return out


def build():
    written = []
    for name, ramp in RAMPS.items():
        plain = by_brightness(Image.open(PIECES / "worn" / f"{name}.png").convert("RGBA"), ramp)
        icon = outlined(plain)
        written += [save_png(icon, f"items/{name}.png"), save_png(icon, f"items/{name}_floor.png"), save_png(outlined(small(plain)), f"items/{name}_hud.png")]
    written.append(save_png(small(Image.open(ART_DIR / "items/key.png").convert("RGBA")), "items/key_hud.png"))  # (The key had no small picture, and its big one does not fit a slot.)
    for place, item in PLACES.items():
        written.append(save_png(silhouette(small(Image.open(ART_DIR / "items" / f"{item}.png").convert("RGBA"))), f"ui/slot_{place}.png"))
    for piece in sorted((PIECES / "figures").glob("*.png")):
        im = Image.open(piece).convert("RGBA")
        im = im.crop(im.getchannel("A").point(lambda a: 255 if a >= 128 else 0).getbbox())
        assert im.width <= FIGURE[0] and im.height <= FIGURE[1], (piece.name, im.size)
        written.append(save_png(snap(im, piece.stem == "thief", piece.stem == "necromancer", piece.stem in ("paladin", "spellsword")), f"figures/{piece.stem}.png"))
    return written


if __name__ == "__main__":
    for p in build():
        print(p, Image.open(p).size)
