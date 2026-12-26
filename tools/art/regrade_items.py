"""Free touch-ups to imported PixelLab art, no regeneration: run after importing an item or a monster sheet.

    python tools/art/regrade_items.py

- Stale bread and hard cheese: warm colours swapped for duller bone and browns (grim, not cosy).
- Plain weapons: the curse colours the palette snap left on their steel go back to grey (green means magic).
- Every item and monster frame gets the style guide's 1px ink outline.

The untouched images are copied to tools/art/pieces/regrade_src/ the first time and every run starts from those, so it
can be run again safely. An asset imported later replaces its art/ file but not its copy: delete that copy first.
"""
import shutil
from pathlib import Path

from PIL import Image

from outline import add_outline
from palette import PAL

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "art"
SRC = Path(__file__).parent / "pieces" / "regrade_src"

GRIM_FOOD = {
    "torch_300": "bone_500", "torch_500": "leather_400", "torch_700": "wood_500",
    "rust_300": "wood_500", "rust_500": "wood_700", "rust_700": "soil_900",
}
GRIM_CHEESE = {
    "torch_300": "bone_500", "torch_500": "bone_700", "torch_700": "leather_400",
    "rust_300": "leather_400", "rust_500": "wood_500", "rust_700": "wood_700",
}
PLAIN_STEEL = {"curse_300": "stone_100", "curse_500": "stone_300", "curse_700": "stone_500"}

# The flail's iron ball came out bruise purple: grey it too (purple is the curse's).
FLAIL_STEEL = {**PLAIN_STEEL, "bruise_500": "stone_300", "bruise_700": "stone_500", "bruise_900": "stone_700"}

# The bow came out bruise purple and blood red: back to wood and leather.
BOW_WOOD = {"bruise_900": "soil_900", "bruise_700": "wood_700", "bruise_500": "wood_500", "blood_700": "wood_700", "blood_500": "leather_400"}

# The bear trap is rusted iron: stray curse green and bruise purple back to grey, and on the open trap the torch gold (warm colours
# are for torchlight only) to rust.
RUSTY_TRAP = {**FLAIL_STEEL}
RUSTY_TRAP_ARMED = {**FLAIL_STEEL, "torch_300": "rust_300", "torch_500": "rust_500", "torch_700": "rust_700"}

# The torch and candle: any curse green or bruise purple left is wood and soot (their warm colours stay: they are the light).
TORCH_WOOD = {"curse_300": "bone_500", "curse_500": "wood_500", "curse_700": "wood_700", "bruise_500": "wood_500", "bruise_700": "wood_700", "bruise_900": "soil_900"}

# The mana potion's silvery-blue liquid snapped to curse green (the enemy's colour): it is bruised violet instead (arcane, never the curse's green).
MANA_POTION = {"curse_300": "bruise_500", "curse_500": "bruise_700", "curse_700": "bruise_900"}

# Cooked food (PixelLab drew the meat raw pink-purple and the toast bright orange, and put curse green on both): browns and dull golds.
COOKED_MEAT = {"blood_500": "leather_400", "blood_700": "wood_500", "bruise_700": "wood_700", "bruise_900": "soil_900", "curse_300": "bone_500", "bone_300": "bone_500"}
TOASTED = {"torch_300": "torch_500", "torch_500": "leather_400", "torch_700": "wood_500", "bruise_900": "soil_900", "blood_500": "rust_500", "blood_700": "rust_700", "curse_300": "torch_500"}

# The Azure Brand (a legendary with a blue-glowing blade): its blade is steel grey in the art (add_item_art.py --steel-blue turned the blue to greys: legendaries
# never add colours, its glow is a run-time tint and light); PixelLab also left a few curse-green and bruise-purple pixels on its hilt, which become steel greys.
AZURE_STEEL = {"curse_300": "stone_300", "curse_500": "stone_500", "curse_700": "stone_700", "bruise_500": "stone_500", "bruise_700": "stone_700", "bruise_900": "stone_900"}

# The Wool Robes (the Mage's armour; the files are still named threadbare_robes): dull wool. PixelLab gave the rope belt a mustard-amber colour (warm colours are for torchlight and rot) and left a
# curse-green pixel or two; they become rope brown and greys.
ROBES = {"mustard_500": "wood_500", "torch_300": "wood_500", "torch_500": "wood_500", "torch_700": "wood_700", "curse_300": "bone_500", "curse_500": "stone_500",
         "curse_700": "stone_700", "bruise_500": "stone_500", "bruise_700": "stone_700", "bruise_900": "stone_900"}

# The Charm: a bone disc and grey feathers (PixelLab painted the disc torch gold, which only legendaries and flames may be).
CHARM_BONE = {"torch_300": "bone_300", "torch_500": "bone_500", "mustard_500": "bone_500", "rust_300": "bone_700", "curse_300": "bone_300",
              "bruise_500": "stone_300", "bruise_700": "stone_700"}

# The class items: bone, linen and claws that snapped to curse green are bone again; the plain lute's bright torch-gold belly is dull wood (warm
# colours are for torchlight), and the Magic Lute keeps only a tarnished gold rim on black lacquer.
CLEAN_BONE = {"curse_300": "bone_300", "curse_500": "bone_500", "curse_700": "bone_700", "torch_300": "bone_300", "torch_500": "bone_500", "torch_700": "bone_700",
              "mustard_500": "bone_500", "bruise_500": "leather_400", "bruise_700": "wood_500", "bruise_900": "soil_900", "slime_300": "bone_500"}
LUTE_WOOD = {"curse_300": "bone_500", "curse_500": "bone_700", "curse_700": "wood_500", "torch_300": "leather_400", "torch_500": "wood_500", "torch_700": "wood_700",
             "mustard_500": "leather_400", "bone_300": "bone_500", "bruise_500": "wood_500", "bruise_700": "wood_700", "bruise_900": "soil_900"}
MAGIC_LUTE = {"curse_300": "bone_300", "curse_500": "bone_500", "curse_700": "bone_700", "torch_300": "torch_500", "torch_500": "torch_700",
              "bruise_500": "stone_500", "bruise_700": "stone_700", "bruise_900": "stone_900"}

# The other eight: steel and cloth that snapped to curse green or bruise purple are cold grey again; the Captain's stag is dried blood.
COLD_STEEL = {"curse_300": "bone_300", "curse_500": "stone_300", "curse_700": "stone_500", "bruise_500": "stone_500", "bruise_700": "stone_700",
              "bruise_900": "stone_800", "slime_300": "stone_300", "moss_700": "stone_700", "moss_500": "stone_500"}
PLAIN_GOLD = {**COLD_STEEL, "torch_300": "bone_300", "torch_500": "bone_500", "torch_700": "leather_400", "mustard_500": "bone_500"}
CAPTAIN = {**PLAIN_GOLD, "rust_300": "blood_500", "rust_500": "blood_500", "rust_700": "blood_700", "leather_400": "blood_500", "wood_500": "blood_700", "wood_700": "blood_700"}

REMAPS = {
    "buckler": {**COLD_STEEL, "blood_500": "wood_500", "blood_700": "wood_700", "rust_300": "leather_400", "rust_500": "wood_500", "rust_700": "wood_700", "torch_500": "leather_400", "torch_700": "wood_500", "mustard_500": "bone_700"}, "tower_shield": COLD_STEEL,
    **{n: COLD_STEEL for n in ("spear", "greatsword", "great_axe", "rapier", "throwing_axe", "bolt")},
    "crossbow": {**COLD_STEEL, "blood_500": "stone_300", "blood_700": "stone_500"},
    "quarterstaff": {**COLD_STEEL, "torch_300": "stone_100", "torch_500": "stone_300", "torch_700": "stone_500", "blood_500": "stone_300", "blood_700": "stone_500"},
    "leather_cap": {**COLD_STEEL, "blood_500": "wood_500", "blood_700": "wood_700", "rust_300": "bone_700", "rust_500": "wood_500", "rust_700": "wood_700"}, "iron_helm": COLD_STEEL, "hood": COLD_STEEL,
    "studded_leather": COLD_STEEL, "chainmail": {**COLD_STEEL, "blood_500": "rust_500", "blood_700": "rust_700"}, "plate_armour": {**COLD_STEEL, "bone_500": "stone_300", "bone_700": "stone_500"}, "warded_robes": COLD_STEEL,
    "captains_shield": CAPTAIN, "blessed_censer": COLD_STEEL, "antler_staff": PLAIN_GOLD, "oathblade": PLAIN_GOLD, "shadow_cloak": PLAIN_GOLD,
    "long_bow": {**CLEAN_BONE, "bruise_500": "bone_700", "moss_700": "wood_700"}, "wizards_staff": {**PLAIN_GOLD, "bruise_700": "wood_700", "bruise_900": "wood_700"}, "runed_blade": PLAIN_GOLD,
    "lute": LUTE_WOOD, "magic_lute": MAGIC_LUTE, "bone_sceptre": CLEAN_BONE, "bearskin": CLEAN_BONE, "hand_wraps": {**CLEAN_BONE, "blood_700": "soil_900"},
    "charm": CHARM_BONE,
    "threadbare_robes": ROBES,
    "azure_brand": AZURE_STEEL,
    "cooked_rat_meat": COOKED_MEAT, "toasted_bread": TOASTED,
    "stale_bread": GRIM_FOOD, "hard_cheese": GRIM_CHEESE,
    "short_sword": PLAIN_STEEL, "long_sword": PLAIN_STEEL, "flail": FLAIL_STEEL, "bow": BOW_WOOD, "arrow": PLAIN_STEEL, "dagger": PLAIN_STEEL, "mace": PLAIN_STEEL, "war_hammer": PLAIN_STEEL, "darts": PLAIN_STEEL, "darts_single": PLAIN_STEEL,
    "bear_trap": RUSTY_TRAP, "bear_trap_armed": RUSTY_TRAP_ARMED,
    "torch": TORCH_WOOD, "candle": TORCH_WOOD, "mana_potion": MANA_POTION, "bedroll": TORCH_WOOD,
}
# No monsters: all four now use PixelLab animation sets with their own outline (gen_monster_sheets.py), and a second ring would
# double it. (The skeletons used to be listed here; their untouched copies in pieces/regrade_src/monsters are gone.)
MONSTERS = {}
# Hand and quick-slot icons made natively at 32x32 (tools/art/pieces/items32/): already outlined and steel-grey, so left alone.
NATIVE32 = {"short_sword", "long_sword", "flail", "slingshot", "stone", "bow", "arrow", "war_hammer", "mace", "dagger", "darts", "darts_single", "bear_trap", "torch", "candle", "oil_flask", "mana_potion", "bedroll", "threadbare_robes", "cooked_rat_meat", "toasted_bread", "azure_brand", "hearth_coal", "charm", "lute", "magic_lute", "bone_sceptre", "bearskin", "hand_wraps", "captains_shield", "blessed_censer", "antler_staff", "oathblade", "shadow_cloak", "long_bow", "wizards_staff", "runed_blade", "studded_leather", "chainmail", "plate_armour", "warded_robes", "leather_cap", "iron_helm", "hood", "buckler", "tower_shield", "spear", "greatsword", "great_axe", "rapier", "throwing_axe", "crossbow", "bolt", "quarterstaff"}


def source(rel):
    """The untouched copy of art/<rel>, made the first time."""
    copy = SRC / rel
    if not copy.exists():
        copy.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(ART / rel, copy)
    return Image.open(copy).convert("RGBA")


def remap(img, mapping):
    table = {PAL[a]: PAL[b] for a, b in mapping.items()}
    px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if a and (r, g, b) in table:
                px[x, y] = (*table[(r, g, b)], a)
    return img


def outlined(img):
    return add_outline(img, PAL["ink"])


# Floor sprites of the items that were hard to see on a dark floor (under about 2.3:1 at two tiles): their dark pixels are lifted
# one step and the lit top-left edge gets a pale rim just inside the outline.
LIFT_FLOOR = {"cooked_rat_meat", "toasted_bread", "bedroll", "mace", "key", "darts", "darts_single", "spellbook", "dried_meat", "raw_rat_meat", "withered_apple", "holy_symbol", "war_hammer", "leather_armour"}
LIFT = {"stone_800": "stone_700", "stone_700": "stone_500", "stone_500": "stone_300", "wood_700": "wood_500", "wood_500": "leather_400",
        "rust_700": "rust_500", "rust_500": "rust_300", "moss_700": "moss_500", "soil_900": "wood_700", "bruise_700": "bruise_500",
        "blood_700": "blood_500", "curse_700": "curse_500"}


def lift_and_rim(img):
    px = img.load()
    w, h = img.size
    table = {PAL[a]: PAL[b] for a, b in LIFT.items()}
    ink = PAL["ink"]
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a and (r, g, b) in table:
                px[x, y] = (*table[(r, g, b)], a)
    rim = PAL["bone_500"]
    for y in range(1, h):
        for x in range(1, w):
            if px[x, y][3] and px[x, y][:3] != ink:
                up, left = px[x, y - 1], px[x - 1, y]
                if (up[3] and up[:3] == ink) or (left[3] and left[:3] == ink):
                    px[x, y] = (*rim, 255)
    return img


def build():
    written = []
    for path in sorted((ART / "items").glob("*.png")) + [ART / "sprites" / "key.png"]:
        if path.stem.endswith("_glow"):
            continue
        rel = path.relative_to(ART).as_posix()
        name = path.stem.removesuffix("_floor").removesuffix("_hud")
        if path.stem.endswith("_hud") and name in NATIVE32:
            continue
        img = source(rel)
        if name in REMAPS:
            remap(img, REMAPS[name])
        img = outlined(img)
        if name in LIFT_FLOOR and (path.stem.endswith("_floor") or path.name == "key.png" and path.parent.name == "sprites"):
            img = lift_and_rim(img)
        img.save(path)
        written.append(rel)
    for name, count in MONSTERS.items():
        for path in sorted((ART / "monsters" / name).glob("*.png")):
            rel = path.relative_to(ART).as_posix()
            img = source(rel)
            if path.stem.endswith("_sheet"):  # Frame by frame, so an outline can't bleed into the next frame.
                w = img.width // count
                out = Image.new("RGBA", img.size)
                for i in range(count):
                    out.paste(outlined(img.crop((i * w, 0, (i + 1) * w, img.height))), (i * w, 0))
                out.save(path)
            else:
                outlined(img).save(path)
            written.append(rel)
    return written


if __name__ == "__main__":
    print(len(build()), "files written")
