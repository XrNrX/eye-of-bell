"""The Iron Gauntlet's sheet (Extra step): a giant rusted gauntlet that reaches out of a tunnel.

A PixelLab picture (pieces/glove_picture_a.png, `create_image_pro_from_style`) animated with `animate_image_pixminimax`; the raw 256x256
frames are kept in pieces/monsters_hd/gauntlet_256/ (seeds and jobs are in docs/asset_log.md). Every pixel is put on the palette here: iron
on the stone greys and the rusts, anything green (or white hot) on the curse greens. The frames stay 256x256, twice the detail of the other
monsters, because it fills the view: 92 of them in a grid (MonsterDef.sheet_columns), not one row.

  idle     the fingers flex, the glow pulses            shout  it beckons
  form     `away` played BACKWARDS: out of the dark     grab   it opens wide and snaps shut
  attack   the squeeze: the fist trembles, light bursts  lash   it rears up and smashes the floor
  hurt     a flash in the joints                        death  the light bursts, the empty plates fall in a heap

Also art/monsters/gauntlet/gauntlet_glow.png (the same grid with only the greens: gauntlet.gd lays it on unlit, so it shines in the dark)
, gauntlet_glow_far.png (the same, fatter, for seeing it down a passage)
and art/ui/seized_iron.png (the fist over the portrait of the hero it holds).

    python tools/art/gen_gauntlet.py
"""
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(HERE))
from palette import PAL  # noqa: E402

RAW = HERE / "pieces" / "monsters_hd" / "gauntlet_256"
OUT = HERE / "pieces" / "monsters_hd" / "gauntlet"
KEEP = {
    "idle": ("idle", [0, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13, 14]),  # (1, 2, 9 and 15 flash white.)
    "attack": ("grab", [13, 14, 15, 16, 17, 18, 19, 21]),
    "hurt": ("hurt", range(1, 8)),
    "shout": ("beckon", [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 17, 18, 19]),
    "form": ("away", range(15, 7, -1)),
    "grab": ("grab", [6, 7, 8, 9, 11, 12]),
    "death": ("death", [2, 5, 8, 11, 14, 17, 20, 22] + list(range(23, 37))),
    "lash": ("slam", [2, 3, 4, 5, 7, 9, 13, 14, 15, 16, 17, 18, 19]),
}


def _rgb(names):
    return [tuple(PAL[n][:3]) for n in names]


IRON = _rgb(["ink", "stone_900", "stone_800", "stone_700", "stone_500", "stone_300", "rust_700", "rust_500", "rust_300"])
CURSE = _rgb(["curse_700", "curse_500", "curse_300"])
_known = {}


def _snap(c):
    if c not in _known:
        r, g, b = c
        pool = CURSE if g - max(r, b) >= 13 or min(c) > 190 else IRON  # (White hot is the glow's middle.)
        _known[c] = min(pool, key=lambda p: sum((p[i] - c[i]) ** 2 for i in range(3)))
    return _known[c]


def snap(path):
    im = Image.open(path).convert("RGBA")
    im.putdata([_snap(p[:3]) + (255,) if p[3] >= 128 else (0, 0, 0, 0) for p in im.getdata()])
    return im


def glow():
    """The sheet with only its greens."""
    im = Image.open(ROOT / "art/monsters/gauntlet/gauntlet_sheet.png").convert("RGBA")
    im.putdata([p if p[3] and p[:3] in CURSE else (0, 0, 0, 0) for p in im.getdata()])
    im.save(ROOT / "art/monsters/gauntlet/gauntlet_glow.png")
    # Seen from further off a line one pixel wide is skipped as the picture shrinks: the same greens, one pixel fatter all round.
    shape = im.getchannel("A")
    fat = Image.new("RGBA", im.size, (0, 0, 0, 0))
    fat.paste(CURSE[1] + (255,), (0, 0), shape.filter(ImageFilter.MaxFilter(3)))
    fat.save(ROOT / "art/monsters/gauntlet/gauntlet_glow_far.png")


def seized():
    im = snap(RAW / "grab_15.png")
    im = im.crop(im.getchannel("A").getbbox())
    im = im.resize((104, round(104 * im.height / im.width)), Image.NEAREST)
    im.crop((0, im.height - 76, 104, im.height)).save(ROOT / "art/ui/seized_iron.png")


if __name__ == "__main__":
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    for anim, (source, which) in KEEP.items():
        for n, i in enumerate(which):
            snap(RAW / f"{source}_{i}.png").save(OUT / f"{anim}_{n}.png")
    subprocess.run([sys.executable, str(HERE / "gen_monster_sheets_hd.py"), "gauntlet"], check=True)
    glow()
    seized()
