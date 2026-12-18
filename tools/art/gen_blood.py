"""Blood on hits (ItemDef.blood, MonsterDef.bleeds):

- art/blood/splash_sheet.png (+ .json): red splashed over the 3D view by a crushing blow (blood_splash.gd). Sliced from the PixelLab
  VFX tool's export "Blood splash on the view" (tools/art/pieces/blood/blood-splash-on-the-view.png + .json; 208x130 frames, shown
  at 2x over the 416x260 view): four splats thrown onto the edges of the view, drips running down.
- art/blood/splash_small_sheet.png (+ .json): the same with each quarter of the frame shrunk toward its own corner, so the splats
  stay at the edges and cover less of the view (Settings.reduce_flashing).
- art/blood/splat_1..3.png and pool.png: the still decals a cut leaves on the floor and the nearest wall (blood_marks.gd), drawn
  here like the Fireball's scorch mark (static marks, not animated effects).

Run: python tools/art/gen_blood.py
"""
import json
import math
from pathlib import Path

from PIL import Image

from artio import save_png
from noise import hash01
from palette import ART_DIR, PAL

PIECES = Path(__file__).parent / "pieces" / "blood"
EXPORT = "blood-splash-on-the-view"
SMALL = 0.6  # The reduced splash: each quarter shrunk to this share, toward its corner.


def _frames():
    atlas = Image.open(PIECES / f"{EXPORT}.png").convert("RGBA")
    meta = json.loads((PIECES / f"{EXPORT}.json").read_text())
    frames, durations = [], []
    for f in meta["frames"]:
        r = f["frame"]
        frames.append(atlas.crop((r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"])))
        durations.append(f.get("duration", 83))
    fps = round(1000.0 / (sum(durations) / len(durations)), 2)
    return frames, fps


def _shrink_to_corners(frame):
    """Each quarter of the frame shrunk toward its own corner (nearest), so the splats keep to the edges."""
    w, h = frame.size
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    hw, hh = w // 2, h // 2
    for qx in (0, 1):
        for qy in (0, 1):
            quarter = frame.crop((qx * hw, qy * hh, qx * hw + hw, qy * hh + hh))
            sw, sh = max(1, round(hw * SMALL)), max(1, round(hh * SMALL))
            small = quarter.resize((sw, sh), Image.NEAREST)
            out.alpha_composite(small, (0 if qx == 0 else w - sw, 0 if qy == 0 else h - sh))
    return out


def _sheet(frames, fps, name):
    w, h = frames[0].size
    sheet = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        sheet.paste(f, (i * w, 0))
    sheet = PAL.snap(sheet)
    written = [save_png(sheet, f"blood/{name}_sheet.png")]
    path = ART_DIR / "blood" / f"{name}_sheet.json"
    path.write_text(json.dumps({"frames": len(frames), "fps": fps, "frame_w": w, "frame_h": h}, indent=2))
    written.append(path)
    return written


def splat(seed, size=32, reach=9.0, drops=9):
    """A blood splat seen from above: a lumpy blob, dark at its rim, with droplets thrown out round it."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = img.load()
    c = (size - 1) / 2.0
    lobes = [hash01(seed, i, 7) for i in range(7)]

    def edge(a):  # The blob's radius at this angle: a few lobes so it is never a circle.
        r = reach
        for i, k in enumerate(lobes):
            r += (k - 0.5) * 3.2 * math.cos((i + 2) * a + k * 6.0)
        return r

    for y in range(size):
        for x in range(size):
            dx, dy = x - c, y - c
            d = math.hypot(dx, dy)
            r = edge(math.atan2(dy, dx))
            if d > r:
                continue
            t = d / max(r, 0.1)
            if t > 0.8:
                colour = PAL["blood_700"]
            elif t < 0.35 and hash01(seed + 3, x, y) < 0.25:
                colour = PAL["blood_700"]  # A darker clot in the middle.
            else:
                colour = PAL["blood_500"]
            px[x, y] = (*colour, 255)
    for i in range(drops):  # Droplets flung out round it.
        a = hash01(seed, i, 1) * math.tau
        r = edge(a) + 1.5 + hash01(seed, i, 2) * (size / 2.0 - edge(a) - 2.5)
        x, y = int(round(c + math.cos(a) * r)), int(round(c + math.sin(a) * r))
        big = hash01(seed, i, 3) > 0.6
        for ox, oy in ([(0, 0), (1, 0), (0, 1), (1, 1)] if big else [(0, 0)]):
            if 0 <= x + ox < size and 0 <= y + oy < size:
                px[x + ox, y + oy] = (*PAL["blood_500" if big and (ox, oy) == (0, 0) else "blood_700"], 255)
    return img


def pool(seed=40, size=48):
    """A pool of blood: wide and flat, dark at the edge, a dull sheen off-centre."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = img.load()
    c = (size - 1) / 2.0
    lobes = [hash01(seed, i, 7) for i in range(6)]
    for y in range(size):
        for x in range(size):
            dx, dy = x - c, (y - c) * 1.15
            d = math.hypot(dx, dy)
            a = math.atan2(dy, dx)
            r = 18.0 + sum((k - 0.5) * 4.0 * math.cos((i + 2) * a + k * 6.0) for i, k in enumerate(lobes))
            if d > r:
                continue
            t = d / r
            colour = PAL["blood_700"] if t > 0.82 else PAL["blood_500"]
            if t < 0.82 and math.hypot(dx + 5, dy + 6) < 3.0 and hash01(seed, x, y) > 0.3:
                colour = PAL["rust_500"]  # A dull sheen where the light catches it.
            px[x, y] = (*colour, 255)
    return img


def build(scale=None):
    written = []
    (ART_DIR / "blood").mkdir(parents=True, exist_ok=True)
    if (PIECES / f"{EXPORT}.png").exists():
        frames, fps = _frames()
        written += _sheet(frames, fps, "splash")
        written += _sheet([_shrink_to_corners(f) for f in frames], fps, "splash_small")
    for i, seed in enumerate((11, 23, 37)):
        written.append(save_png(splat(seed), f"blood/splat_{i + 1}.png"))
    written.append(save_png(pool(), "blood/pool.png"))
    return written


if __name__ == "__main__":
    for p in build():
        print(p)
