"""Assemble the structure kits' review sheets: kit boards, in-engine captures and side-by-side
comparisons against the Marathon stills in docs/style-refs.

The crew rule is that visual work is reviewed next to the reference, so every kit gets one sheet
pairing its own render and its own in-engine captures with the still from `docs/style-refs/` whose
language it is meant to share. The sheets are composited here rather than in Blender so the labels
and the reference are in the same file.

    python3 art/scripts/environment/make_structure_sheets.py <renders-dir>

`<renders-dir>` holds `*_row*.png` (Blender kit boards) and `*_hero.png`-style in-engine captures.
"""

import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
FONTS = os.path.join(ROOT, "game", "assets", "ui", "fonts")
REF_DIR = os.path.join(ROOT, "docs", "style-refs")

DISPLAY = os.path.join(FONTS, "SairaExtraCondensed-Bold.ttf")
MONO = os.path.join(FONTS, "SpaceMono-Bold.ttf")

BONE = (230, 232, 227)
ACID = (200, 255, 30)
STEEL = (142, 148, 153)
VOID = (10, 11, 13)
PANEL = (17, 19, 22)

KITS = [
    {
        "id": "oil_platform",
        "title": "OIL PLATFORM // 4 M DECK GRID, 3.6 M LEVELS",
        "note": "rusted deck plate on steel lattice, hazard striping, cabins, derrick, sea fog",
        "stills": ["oil_platform_hero.png", "oil_platform_deck.png"],
        "refs": ["exterior-seal-band-haze.jpg", "waterline-cyan-signal.jpg"],
    },
    {
        "id": "derelict_tower",
        "title": "ABANDONED TOWERS // 6 M BAY, 3.6 M FLOORS",
        "note": "collapsed slabs and exposed rebar, broken curtain wall, stair core, roof plant",
        "stills": ["derelict_tower_hero.png", "derelict_tower_deck.png"],
        "refs": ["interior-cobalt-floor.jpg", "decal-typography-closeup.jpg"],
    },
    {
        "id": "facility_tower",
        "title": "FACILITY TOWERS // 6 M BAY, 4.5 M FLOORS",
        "note": "server hall, control room, observation deck, antechamber doors, Warden stencils",
        "stills": ["facility_tower_hero.png", "facility_tower_interior.png"],
        "refs": ["facility-green-accent.jpg", "interior-dark-signage.jpg"],
    },
    {
        "id": "future_structures",
        "title": "FUTURE STRUCTURES // 8 M SPAN",
        "note": "free-span trusses, masts, skybridges, antenna arrays and the uplink interior",
        "stills": ["future_structures_hero.png", "future_structures_sky.png"],
        "refs": ["marsh-runners-haze.jpg", "vehicles-numbers-fog.jpg"],
    },
]


def font(path: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(path, size)


def tracked(draw: ImageDraw.ImageDraw, text: str, f, x: int, y: int, fill, spacing: int) -> None:
    for ch in text:
        draw.text((x, y), ch, font=f, fill=fill)
        x += draw.textlength(ch, font=f) + spacing


def cell(image: Image.Image, box_w: int, box_h: int) -> Image.Image:
    scale = min(box_w / image.width, box_h / image.height)
    size = (max(1, int(image.width * scale)), max(1, int(image.height * scale)))
    return image.convert("RGB").resize(size, Image.LANCZOS)


def label(draw: ImageDraw.ImageDraw, x: int, y: int, text: str, size: int, fill) -> None:
    tracked(draw, text, font(MONO, size), x, y, fill, 2)


def kit_sheet(kit: dict, renders: str, out_dir: str) -> str:
    stills = []
    for name in kit["stills"]:
        path = os.path.join(renders, name)
        if os.path.exists(path):
            stills.append((Image.open(path), name))
    refs = []
    for name in kit["refs"]:
        path = os.path.join(REF_DIR, name)
        if os.path.exists(path):
            refs.append((Image.open(path), name))
    width, cell_w, cell_h = 1600, 760, 430
    rows = max(len(stills), len(refs))
    height = 150 + rows * (cell_h + 58) + 40
    sheet = Image.new("RGB", (width, height), VOID)
    draw = ImageDraw.Draw(sheet)
    draw.rectangle([0, 0, width, 8], fill=ACID)
    label(draw, 40, 34, kit["title"], 22, BONE)
    label(draw, 40, 66, kit["note"], 17, STEEL)
    label(draw, 40, 100, "LEFT: OUR RENDER + IN-ENGINE CAPTURES   RIGHT: MARATHON STILL", 15, ACID)
    for i in range(rows):
        y = 140 + i * (cell_h + 58)
        draw.rectangle([40, y, 40 + cell_w, y + cell_h], outline=(42, 46, 51), width=2)
        draw.rectangle([40 + cell_w + 40, y, 40 + cell_w * 2 + 40, y + cell_h],
                       outline=(42, 46, 51), width=2)
        if i < len(stills):
            image, name = stills[i]
            thumb = cell(image, cell_w, cell_h)
            sheet.paste(thumb, (40 + (cell_w - thumb.width) // 2, y + (cell_h - thumb.height) // 2))
            label(draw, 44, y + cell_h + 8, name.replace(".png", "").upper(), 15, STEEL)
        if i < len(refs):
            image, name = refs[i]
            thumb = cell(image, cell_w, cell_h)
            sheet.paste(thumb, (80 + cell_w + (cell_w - thumb.width) // 2,
                                y + (cell_h - thumb.height) // 2))
            label(draw, 84 + cell_w, y + cell_h + 8, "REF: " + name.replace(".jpg", "").upper(),
                  15, STEEL)
    path = os.path.join(out_dir, "sheet_%s.png" % kit["id"])
    sheet.save(path)
    print("wrote " + path)
    return path


def board_sheet(renders: str, out_dir: str) -> None:
    """One contact sheet of every kit board row, for a fast skim of all four kits."""
    rows = sorted(glob.glob(os.path.join(renders, "*_row*.png")))
    if not rows:
        return
    thumbs = [(Image.open(path), os.path.basename(path)) for path in rows]
    cols = 2
    cell_w, cell_h = 900, 380
    height = 120 + ((len(thumbs) + cols - 1) // cols) * (cell_h + 34)
    sheet = Image.new("RGB", (cols * cell_w + 60, height), VOID)
    draw = ImageDraw.Draw(sheet)
    draw.rectangle([0, 0, sheet.width, 8], fill=ACID)
    label(draw, 30, 34, "STRUCTURE KITS // PIECE CATALOGUE (CYCLES CPU)", 22, BONE)
    for index, (image, name) in enumerate(thumbs):
        x = 30 + (index % cols) * cell_w
        y = 90 + (index // cols) * (cell_h + 34)
        thumb = cell(image, cell_w - 12, cell_h)
        sheet.paste(thumb, (x, y))
        label(draw, x + 6, y + cell_h + 6, name.replace(".png", "").upper(), 14, STEEL)
    path = os.path.join(out_dir, "sheet_kit_catalogue.png")
    sheet.save(path)
    print("wrote " + path)


def main() -> None:
    renders = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.expanduser("~"), ".capy", "artifacts", "captain-andre", "renders", "CAPY-20")
    os.makedirs(renders, exist_ok=True)
    for kit in KITS:
        kit_sheet(kit, renders, renders)
    board_sheet(renders, renders)


if __name__ == "__main__":
    main()
