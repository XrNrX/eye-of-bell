"""PLACEHOLDER: the one portrait every minion wears (scripts/minion.gd), made by script from the skull on the bone heap
(tools/art/pieces/corpses/bones.png by way of gen_corpses.heap), with one green spark in an eye socket. The real picture is roadmap C.6's.

    python tools/art/gen_minion_portrait.py
"""
from PIL import Image

from artio import save_png
from gen_corpses import heap
from gen_portraits import cursed_dead_variant, hurt_variant
from palette import PAL

SKULL = (50, 4, 74, 29)  # On the heap.
SCALE = 5
SPARK = [(13, 13, "curse_500"), (14, 13, "curse_300"), (13, 14, "curse_700"), (14, 14, "curse_500")]


def build():
    skull = heap("bones").crop(SKULL)
    px = skull.load()
    for y in range(20, skull.height):  # Below the jaw is only the heap: keep what is under the teeth.
        for x in range(skull.width):
            if x < 9 or (y > 23 and x < 11):
                px[x, y] = (0, 0, 0, 0)
    for x, y, name in SPARK:
        px[x, y] = (*PAL[name], 255)
    big = skull.resize((skull.width * SCALE, skull.height * SCALE), Image.NEAREST)
    img = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    img.paste(big, ((128 - big.width) // 2, 128 - big.height), big)
    return [save_png(img, "portraits/minion/portrait.png"), save_png(hurt_variant(img), "portraits/minion/portrait_hurt.png"),
            save_png(cursed_dead_variant(img), "portraits/minion/portrait_dead.png")]


if __name__ == "__main__":
    for p in build():
        print(p)
