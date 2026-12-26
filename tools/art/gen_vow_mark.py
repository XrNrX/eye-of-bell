"""The mark of a Paladin's Vow on his portrait: art/ui/vow_mark.png (32x32, shown at 16 units; party_hud dims it when the Vow is broken).

From the PixelLab medallion tools/art/pieces/spell_menu/vow.png (docs/asset_log.md): cropped and centred.
"""
from pathlib import Path

from PIL import Image

from artio import save_png

PIECE = Path(__file__).parent / "pieces" / "spell_menu" / "vow.png"


def build(scale=None):
    piece = Image.open(PIECE).convert("RGBA")
    piece = piece.crop(piece.getbbox())
    out = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    out.paste(piece, ((32 - piece.width) // 2, (32 - piece.height) // 2))
    return [save_png(out, "ui/vow_mark.png", scale=1)]


if __name__ == "__main__":
    build()
