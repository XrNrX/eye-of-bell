"""PLACEHOLDER art for the floor drain and its tentacle (Stage 1 of the drain tentacles), drawn in code because the PixelLab MCP
was not connected when it was built (listed in docs/asset_log.md; replace with PixelLab pieces of the same file names and frame
counts, then delete this generator's call). Writes, all palette colours only:
  art/drain/drain.png           64x64: a rusted iron grate in a stone rim, dark water under it, a faint green glow, transparent corners.
  art/drain/tentacle_sheet.png  16 frames of 48x64 in a row: emerge 0-5, idle 6-11 (loops), retract 12-15; the base is at the foot.
  art/drain/splash_sheet.png    6 frames of 48x32: a ring and drops thrown up (played on emerge and on retract).
  art/drain/info.json           frame counts and fps, read by scripts/drain_site.gd.
Run: python tools/art/gen_drain.py"""
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw

from artio import save_png
from palette import PAL

OUT = Path(__file__).resolve().parents[2] / "art" / "drain"
FW, FH = 48, 64
EMERGE, IDLE, RETRACT = 6, 6, 4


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


def drain():
    img = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse((2, 2, 61, 61), fill=c("stone_700"))        # The stone rim set into the flagstones.
    d.ellipse((2, 2, 61, 61), outline=c("stone_800"))
    d.arc((4, 4, 59, 59), 200, 290, fill=c("stone_500"))  # Lit top-left edge.
    d.ellipse((9, 9, 54, 54), fill=c("ink"))               # The hole.
    d.ellipse((11, 11, 52, 52), fill=c("stone_900"))       # Dark water under the grate...
    d.ellipse((14, 14, 49, 49), fill=c("moss_900"))
    d.ellipse((20, 20, 43, 43), fill=c("moss_700"))        # ...with the curse glowing up from below.
    d.ellipse((26, 26, 37, 37), fill=c("curse_700"))
    for x, y in ((24, 25), (38, 30), (29, 38), (33, 24)):  # Glints on the water.
        d.point((x, y), fill=c("curse_500"))
    d.point((31, 31), fill=c("curse_300"))
    for x in range(14, 50, 7):                             # Rusted bars.
        d.line((x, 11, x, 52), fill=c("rust_700"))
        d.line((x - 1, 11, x - 1, 52), fill=c("rust_500"))
    for y in (22, 41):
        d.line((10, y, 53, y), fill=c("rust_700"))
        d.line((10, y - 1, 53, y - 1), fill=c("rust_500"))
    d.ellipse((9, 9, 54, 54), outline=c("rust_700"))       # The frame the grate sits in.
    d.arc((9, 9, 54, 54), 200, 290, fill=c("rust_300"))
    for x, y in ((11, 33), (52, 30), (31, 11)):            # Old stains of rust on the stone.
        d.point((x, y), fill=c("rust_500"))
    return img


def tentacle(extent, sway, curl, drip=0, whip=0.0):
    """One frame. extent 0..1 of the full length, sway a sideways lean, curl how far the tip has wound over (radians),
    drip how many drops hang below the tip, whip an extra bend for the retract."""
    img = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    segs = 34
    length = 1.25
    n = max(1, int(segs * extent))
    x, y = FW / 2.0, FH - 3.0
    ang = -math.pi / 2
    pts = []
    for i in range(n + 1):
        s = i / segs
        width = 8.5 * (1 - s) ** 0.8 + 1.4
        pts.append((x, y, width, s, ang))
        ang += sway * 0.11 * math.sin(s * 5.5 + curl) * (0.4 + s) + (curl * 0.34 + whip * 0.5) * s * s * 0.5
        x += math.cos(ang) * length
        y += math.sin(ang) * length
    # Body: dark and slick, lit on the left, from the base up.
    for px_, py_, w, s, a in pts:
        r = w / 2
        d.ellipse((px_ - r, py_ - r, px_ + r, py_ + r), fill=c("bruise_700"))
    for px_, py_, w, s, a in pts:
        r = w / 2
        d.ellipse((px_ - r * 0.78 - 0.6, py_ - r * 0.78 - 0.4, px_ + r * 0.5 - 0.6, py_ + r * 0.5 - 0.4), fill=c("bruise_500"))
    for px_, py_, w, s, a in pts[::2]:  # A wet shine on the lit side.
        if w > 3.5:
            d.point((int(px_ - w * 0.22), int(py_ - w * 0.2)), fill=c("stone_100"))
    # Pale suckers on the underside (the side the tip curls toward), then the faint green in the veins.
    for i, (px_, py_, w, s, a) in enumerate(pts):
        if i % 3 == 1 and w > 3.0:
            nx, ny = -math.sin(a), math.cos(a)  # Normal, toward the right of the way it grows.
            sx, sy = px_ + nx * w * 0.28, py_ + ny * w * 0.28
            d.point((int(sx), int(sy)), fill=c("bone_300"))
            if w > 5.5:
                d.point((int(sx + nx * 1.2), int(sy + ny * 1.2)), fill=c("bone_500"))
    for i, (px_, py_, w, s, a) in enumerate(pts):
        if i % 4 == 2 and w > 2.4:
            d.point((int(px_ - w * 0.05), int(py_)), fill=c("curse_700"))
    if len(pts) > 6:  # The tip tastes the air: one pale-green dot at the very end.
        tx, ty = pts[-1][0], pts[-1][1]
        d.point((int(tx), int(ty)), fill=c("curse_500"))
    for k in range(drip):  # Drops hanging off the sides, falling.
        px_, py_, w, s, a = pts[max(0, len(pts) // 2 - 4 * k)]
        d.point((int(px_ + w * 0.55), int(py_ + 4 + 3 * k)), fill=c("curse_500"))
    return outline(img)


def splash(k):
    """Frame k (0..5) of a ring and drops thrown up off the grate."""
    img = Image.new("RGBA", (FW, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    t = k / 5.0
    rx, ry = 6 + 15 * t, 2 + 4 * t
    cx, cy = FW / 2, 26
    col = c("curse_500") if k < 3 else c("stone_300")
    if k < 5:
        d.arc((cx - rx, cy - ry, cx + rx, cy + ry), 0, 360, fill=col)
    for i in range(7):  # Drops flung up and out.
        a = (i / 7.0) * math.pi
        dx = math.cos(a) * (4 + 14 * t)
        dy = -math.sin(a) * (3 + 15 * t) + 9 * t * t * 3
        if k < 5:
            d.point((int(cx + dx), int(cy + dy)), fill=c("curse_300") if i % 2 == 0 else col)
    return img


def build():
    OUT.mkdir(parents=True, exist_ok=True)
    written = []
    save_png(drain(), OUT / "drain.png")
    written.append(OUT / "drain.png")
    frames = []
    for k in range(EMERGE):  # Rises slowly, dripping, the tip still straight.
        frames.append(tentacle(0.16 + 0.84 * (k + 1) / EMERGE * 0.95, 0.4, 0.0 + 0.1 * k, drip=2 if k > 1 else 0))
    for k in range(IDLE):    # Wriggles and curls, the tip tasting the air.
        p = 2 * math.pi * k / IDLE
        frames.append(tentacle(1.0, math.sin(p) * 1.4, 1.0 + 0.9 * math.cos(p), drip=1 if k % 3 == 0 else 0))
    for k, e in enumerate((0.75, 0.45, 0.2, 0.05)):  # Whips back down.
        frames.append(tentacle(e, -1.2, 1.0, whip=2.0 * (4 - k)))
    sheet = Image.new("RGBA", (FW * len(frames), FH), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        sheet.alpha_composite(f, (i * FW, 0))
    save_png(sheet, OUT / "tentacle_sheet.png")
    written.append(OUT / "tentacle_sheet.png")
    sp = Image.new("RGBA", (FW * 6, 32), (0, 0, 0, 0))
    for k in range(6):
        sp.alpha_composite(splash(k), (k * FW, 0))
    save_png(sp, OUT / "splash_sheet.png")
    written.append(OUT / "splash_sheet.png")
    info = {"frame_w": FW, "frame_h": FH, "emerge": EMERGE, "idle": IDLE, "retract": RETRACT, "emerge_fps": 6.0, "idle_fps": 5.0, "retract_fps": 16.0,
            "splash_w": FW, "splash_h": 32, "splash_frames": 6, "splash_fps": 14.0, "placeholder": True}
    (OUT / "info.json").write_text(json.dumps(info, indent=1))
    written.append(OUT / "info.json")
    return written


if __name__ == "__main__":
    for p in build():
        print(p)
