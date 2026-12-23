"""The level-up screen's art (scripts/level_up_screen.gd): the parchment page, the gold tick and the perk icons.

  art/ui/level_up/page.png       360x216, the map's stained sheet (art/ui/map_sheet.png, PixelLab) cut down to sit inside the 3D
                                 view with the dimmed camp round it: a few columns out of the left paper, a band out of the right
                                 one and a band of rows out of the middle, each join hidden by a Bayer-dithered swap, so the torn
                                 edges and the gutter between the two papers stay. The paper is lightened and its stains faded to a
                                 light dither so dark text on it reads.
  art/ui/level_up/tick.png       9x8, the gold tick beside a stat that has landed (drawn here).
  art/ui/perks/<id>.png          32x32, a perk's icon: the PixelLab pieces in tools/art/pieces/perks/ snapped to the palette.
  art/ui/level_up/embers_sheet   81x77 frames, a loop of an ember or two drifting up past the portrait (PixelLab VFX tool,
                                 'Level-up embers'); warm_sheet 50x22 frames, a warm pool of firelight breathing under it
                                 ('Level-up warm pulse'). Each a row of frames + <name>_sheet.json {frames, fps}; drawn additively.

The page and icons are shown 1 art pixel to 1 UI unit, like the map sheet. Run: python tools/art/gen_level_up.py
"""
from pathlib import Path

from PIL import Image

from artio import save_png
from outline import add_outline
from palette import PAL

ART = Path(__file__).parent.parent.parent / "art"
PIECES = Path(__file__).parent / "pieces" / "perks"
CUT_W, CUT_H = 360, 216  # The page cut out of the map's sheet...
PAGE_W, PAGE_H = 520, 300  # ...then widened and deepened to this (the level-up window floats over the whole screen, 23 Dec 2026).
WIDEN = [(130, 80), (250, 80)]  # (x, columns): bands of paper repeated, the seams dithered.
DEEPEN = [(120, 84)]           # (y, rows)
CUT_LEFT = (70, 4)     # (x, width): a few columns out of the left paper.
CUT_RIGHT = (236, 110)  # ...and a band out of the right paper (after the first cut), clear of its printed lines.
CUT_Y = (156, 82)      # The rows go from below the rule line across the papers.
STAIN = {"wood_500": "bone_700", "leather_400": "bone_500", "soil_900": "rust_700", "bone_700": "bone_500"}  # What fades to what.
SEAM = 6        # Pixels each side of a join that mix the two sides.
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def _join(src, size_out, cut, gap, horizontal):
    """Remove `gap` columns (horizontal) or rows from `src` at `cut`, dithering across the join."""
    w, h = src.size
    out = Image.new("RGBA", (w - gap, h) if horizontal else (w, h - gap))
    sp, op = src.load(), out.load()
    ow, oh = out.size
    for y in range(oh):
        for x in range(ow):
            i = x if horizontal else y
            near = i - cut  # Negative: before the join.
            if near < 0:
                pick = 0.0
            else:
                pick = 1.0
            if -SEAM <= near < SEAM:
                pick = (near + SEAM + 0.5) / (2 * SEAM)  # 0 to 1 across the seam.
            take_far = BAYER[y % 4][x % 4] / 16.0 < pick
            if horizontal:
                sx = x + gap if take_far else x
                op[x, y] = sp[min(sx, w - 1), y]
            else:
                sy = y + gap if take_far else y
                op[x, y] = sp[x, min(sy, h - 1)]
    return out


def _grow(src, at, add, horizontal):
    """Insert `add` columns (horizontal) or rows at `at`, repeating the band before it; the one seam is dithered."""
    w, h = src.size
    out = Image.new("RGBA", (w + add, h) if horizontal else (w, h + add))
    sp, op = src.load(), out.load()
    ow, oh = out.size
    for y in range(oh):
        for x in range(ow):
            i = x if horizontal else y
            near = i - at
            pick = 0.0 if near < -SEAM else 1.0 if near >= SEAM else (near + SEAM + 0.5) / (2 * SEAM)
            shifted = BAYER[y % 4][x % 4] / 16.0 < pick
            j = i - add if shifted else i
            limit = w if horizontal else h
            j = max(0, min(j, limit - 1))
            op[x, y] = sp[j, y] if horizontal else sp[x, j]
    return out


def page():
    sheet = Image.open(ART / "ui" / "map_sheet.png").convert("RGBA")
    img = _join(sheet, None, CUT_LEFT[0], CUT_LEFT[1], True)
    img = _join(img, None, CUT_RIGHT[0], CUT_RIGHT[1], True)
    img = _join(img, None, CUT_Y[0], CUT_Y[1], False)
    assert img.size == (CUT_W, CUT_H), img.size
    for at, add in WIDEN:
        img = _grow(img, at, add, True)
    for at, add in DEEPEN:
        img = _grow(img, at, add, False)
    assert img.size == (PAGE_W, PAGE_H), img.size
    img = PAL.snap(img)
    px = img.load()
    fade = {PAL[k]: PAL[v] for k, v in STAIN.items()}
    for y in range(PAGE_H):
        for x in range(PAGE_W):
            c = px[x, y]
            if c[3] and c[:3] in fade and BAYER[y % 4][x % 4] < (13 if c[:3] == PAL["bone_700"] else 14):  # Lighter paper, fainter stains.
                px[x, y] = (*fade[c[:3]], c[3])
    return save_png(img, "ui/level_up/page.png")



FX = {"embers": "level-up-embers", "warm": "level-up-warm-pulse"}  # Our name -> the export in tools/art/pieces/level_up/.


def effects():
    """Slice each VFX-tool export along its JSON into one row of frames, snapped to the palette."""
    import json
    out = []
    src_dir = Path(__file__).parent / "pieces" / "level_up"
    for name, src in FX.items():
        atlas = Image.open(src_dir / f"{src}.png").convert("RGBA")
        info = json.loads((src_dir / f"{src}.json").read_text())
        frames = info["frames"] if isinstance(info["frames"], list) else list(info["frames"].values())
        w, h = frames[0]["frame"]["w"], frames[0]["frame"]["h"]
        sheet = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
        for i, f in enumerate(frames):
            r = f["frame"]
            sheet.paste(atlas.crop((r["x"], r["y"], r["x"] + w, r["y"] + h)), (i * w, 0))
        out.append(save_png(PAL.snap(sheet), f"ui/level_up/{name}_sheet.png"))
        fps = round(1000.0 / max(1, frames[0].get("duration", 100)))
        (ART / "ui" / "level_up" / f"{name}_sheet.json").write_text(json.dumps({"frames": len(frames), "fps": fps}))
    return out


TICK = [
    "........#",
    ".......#o",
    "......#o#",
    "#....#o#.",
    "o#..#o#..",
    "#o##o#...",
    ".#oo#....",
    "..##.....",
]


def tick():
    img = Image.new("RGBA", (len(TICK[0]), len(TICK)), (0, 0, 0, 0))
    for y, row in enumerate(TICK):
        for x, c in enumerate(row):
            if c == "o":
                img.putpixel((x, y), (*PAL["torch_300"], 255) if y < 4 else (*PAL["torch_500"], 255))
            elif c == "#":
                img.putpixel((x, y), (*PAL["ink"], 255))
    return save_png(img, "ui/level_up/tick.png")


def icons():
    out = []
    for piece in sorted(PIECES.glob("*.png")):
        img = PAL.snap(Image.open(piece).convert("RGBA"))
        img = add_outline(img, PAL["ink"])
        if img.size != (32, 32):
            img = img.crop((0, 0, 32, 32))
        out.append(save_png(img, f"ui/perks/{piece.stem}.png"))
    return out


STAT_PIECES = PIECES.parent / "level_up" / "stats"
BUTTON_PIECES = PIECES.parent / "level_up" / "buttons"


def stat_icons():
    """The 20x20 PixelLab icons for the six scores and the gains rows (HP, attack, defence, mana): shown in 10-unit boxes."""
    out = []
    for piece in sorted(STAT_PIECES.glob("*.png")):
        img = PAL.snap(Image.open(piece).convert("RGBA"))
        out.append(save_png(add_outline(img, PAL["ink"]), f"ui/level_up/stats/{piece.stem}.png"))
    return out


def buttons():
    """The stone + and - tiles (24x24, cut from their 32x32 pieces) and the stone plate the text buttons stretch (a nine-patch)."""
    out = []
    for name in ("plus", "minus"):
        img = PAL.snap(Image.open(BUTTON_PIECES / f"{name}.png").convert("RGBA")).crop((4, 4, 28, 28))
        out.append(save_png(img, f"ui/level_up/{name}.png"))
    plate = PAL.snap(Image.open(BUTTON_PIECES / "plate.png").convert("RGBA"))
    out.append(save_png(plate.crop(plate.getbbox()), "ui/level_up/plate.png"))
    return out


def build(scale=None):
    return [page(), tick()] + icons() + stat_icons() + buttons() + effects()


if __name__ == "__main__":
    for p in build():
        print(p)
