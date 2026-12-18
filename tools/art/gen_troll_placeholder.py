"""PLACEHOLDER art for the Troll (data/monsters/troll.tres), made because the PixelLab MCP was not connected when it was built: the Horned
Knight's sheet (same 24-frame layout: idle 5, attack 7, hurt 4, walk 8) recoloured to troll greens by brightness. Flagged in docs/asset_log.md.
Replace art/monsters/troll/troll_sheet.png with the PixelLab troll (a hulking club-wielder with a swollen belly) and re-run
`python tools/art/gen_monster_sheets_hd.py troll` once a spec and per-frame pieces exist; the frame lists in troll.tres then follow it.
Run: python tools/art/gen_troll_placeholder.py"""
from pathlib import Path

from PIL import Image

from artio import save_png
from palette import PAL

ROOT = Path(__file__).resolve().parents[2]
RAMP = ["ink", "moss_900", "moss_700", "moss_500", "slime_300", "bone_500"]
LIFT = 2.4


def build():
    src = Image.open(ROOT / "art" / "monsters" / "knight" / "knight_sheet.png").convert("RGBA")
    out = Image.new("RGBA", src.size, (0, 0, 0, 0))
    sp, op = src.load(), out.load()
    for y in range(src.height):
        for x in range(src.width):
            r, g, b, a = sp[x, y]
            if a < 110:
                continue
            lum = min(1.0, (0.3 * r + 0.59 * g + 0.11 * b) / 255.0 * LIFT)
            idx = min(len(RAMP) - 1, int(lum ** 0.8 * len(RAMP)))
            op[x, y] = PAL[RAMP[idx]] + (255,)
    dest = ROOT / "art" / "monsters" / "troll" / "troll_sheet.png"
    dest.parent.mkdir(parents=True, exist_ok=True)
    save_png(out, dest)
    return [dest]


if __name__ == "__main__":
    for p in build():
        print(p)
