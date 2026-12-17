"""The "damp estate" tiles: a moss-grown housing-estate walkway look (the user's photo collage, tools/art/pieces/reference/dungeonGame.png) as game tiles.

Pieces are the four PixelLab pictures in tools/art/pieces/urban/ (logged in docs/asset_log.md). Each is cut and mirrored so it tiles, then snapped to the palette
(nearest, no dither): the 33 colours have no bright concrete or olive moss, so the result is darker and greener-grey than the pictures.

    art/tiles/estate_floor.png      256  brick pavers, a 128 crop mirrored 2x2 (so it tiles; the mirror hides in the moss and leaves)
    art/tiles/estate_wall_1..4.png  256  breeze-block wall: four different 128-wide strips, each mirrored left-right (a face joins its neighbour
                                         seamlessly; the damp at the top and the moss at the foot stay where they are)
    art/tiles/estate_ceiling.png    256  the wall's clean middle, mirrored 2x2 and dimmed
    art/tiles/estate_drain.png      256  a drain grate in the paving: a whole floor tile laid over a cell's floor (structure kind "drain")
    art/tiles/estate_tunnel.png     256  the underpass: a whole wall face (structure kind "tunnel", a dead-end corridor that goes on into the dark)

Used by levels with THEME = "estate" (scripts/dungeon_map.gd, `theme`; dungeon_builder.gd and wall_decor.gd read it).

    python tools/art/gen_estate_tiles.py
"""
from pathlib import Path

import numpy as np
from PIL import Image

from artio import save_png
from palette import PAL

PIECES = Path(__file__).parent / "pieces" / "urban"


BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], dtype=float) / 16.0 + 1.0 / 32.0


def seamless(img, band=28, x_only=False):
    """Make a 256x256 picture tile. R is the picture rolled by half a tile, whose own edges join; out is the picture in the middle and R at the edges, the
    two swapped over a `band` of pixels by a Bayer pattern (so every pixel is still one of the picture's own, no blended colours)."""
    a = np.asarray(img.convert("RGB"))
    h, w = a.shape[:2]
    r = np.roll(a, (0 if x_only else h // 2, w // 2), axis=(0, 1))
    xs = np.minimum(np.arange(w), w - 1 - np.arange(w)) / band
    ys = np.minimum(np.arange(h), h - 1 - np.arange(h)) / band
    m = np.clip(xs, 0, 1)[None, :] * (1.0 if x_only else np.clip(ys, 0, 1)[:, None])
    m = np.broadcast_to(m, (h, w))
    bayer = np.tile(BAYER, (h // 4, w // 4))
    pick_src = m > bayer
    out = np.where(pick_src[..., None], a, r)
    return Image.fromarray(out.astype(np.uint8), "RGB")


def dim(img, k):
    return img.point(lambda v: int(v * k))


def mossy(img, red=0.7, grey=0.55):
    """Olive moss and weeds (red about as high as green) have no match in the palette (the nearest are rust and mustard), so pull their red down toward green.
    Everything else (the warm brown-grey of the brick and the stains, which would snap to rust and bone) is pulled `grey` of the way to its own grey."""
    a = np.asarray(img.convert("RGB")).astype(float)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    olive = (g >= r * 0.85) & (g > b * 1.18) & (g > 50)
    lum = 0.3 * r + 0.59 * g + 0.11 * b
    out = np.stack([np.where(olive, r * red, r + (lum - r) * grey),
                    np.where(olive, g, g + (lum - g) * grey),
                    np.where(olive, b, b + (lum - b) * grey)], axis=-1)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGB")


def dungeon_style(img, dark=0.9, moss=0.5):
    """Re-colour an estate picture for the cursed dungeon: everything goes to the cold blue-grey of the stone (by brightness, a touch of contrast), the
    olive moss stays only as a dark, dim green (`moss` of its colour kept), so it sits beside the dungeon's own stone without the estate's browns and brights."""
    a = np.asarray(img.convert("RGB")).astype(float)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    lum = (0.3 * r + 0.59 * g + 0.11 * b) / 255.0
    lum = np.clip((lum - 0.5) * 1.15 + 0.5, 0, 1) * dark
    green = (g >= r * 0.85) & (g > b * 1.12)
    grey = np.stack([lum * 0.92, lum * 0.93, lum * 1.0], axis=-1) * 255
    mossy_px = np.stack([lum * 0.62, lum * 0.95, lum * 0.7], axis=-1) * 255
    out = np.where(green[..., None], grey + (mossy_px - grey) * moss * 2, grey)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGB")


def build_dungeon():
    """The grate and the tunnel for the main game's own look (structure kinds "drain" and "tunnel" on a level with no theme)."""
    grate = Image.open(PIECES / "drain_grate.png").convert("RGB").crop((64, 52, 320, 308))
    tunnel = Image.open(PIECES / "underpass_arch.png").convert("RGB")
    written = []
    for name, img in (("drain_grate", dungeon_style(grate)), ("tunnel_arch", dungeon_style(tunnel, 0.85))):
        written.append(save_png(PAL.snap(img.convert("RGBA")), f"tiles/{name}.png"))
    return written


def build():
    pavers = Image.open(PIECES / "pavers_floor.png").convert("RGB")
    wall = Image.open(PIECES / "breeze_block_wall.png").convert("RGB")
    grate = Image.open(PIECES / "drain_grate.png").convert("RGB")
    tunnel = Image.open(PIECES / "underpass_arch.png").convert("RGB")
    tiles = {"estate_floor": seamless(mossy(dim(pavers.crop((64, 64, 320, 320)), 0.8)))}
    for i, x0 in enumerate((0, 0, 0, 0), start=1):
        flip = [None, Image.FLIP_LEFT_RIGHT, None, Image.FLIP_LEFT_RIGHT][i - 1]
        shift = [0, 0, 96, 96][i - 1]
        w = mossy(dim(wall, 0.85))
        w = Image.fromarray(np.roll(np.asarray(w), shift, axis=1))
        if flip is not None:
            w = w.transpose(flip)
        tiles[f"estate_wall_{i}"] = seamless(w, x_only=True)
    tiles["estate_ceiling"] = seamless(dim(mossy(wall.crop((0, 48, 256, 304 - 48 - 0)).resize((256, 256), Image.NEAREST)), 0.5))
    tiles["estate_drain"] = mossy(dim(grate.crop((64, 52, 320, 308)), 0.85), 0.62)
    tiles["estate_tunnel"] = mossy(tunnel, 0.8)
    written = []
    for name, img in tiles.items():
        assert img.size == (256, 256), (name, img.size)
        written.append(save_png(PAL.snap(img.convert("RGBA")), f"tiles/{name}.png"))
    return written + build_dungeon()


if __name__ == "__main__":
    for p in build():
        print(p)
