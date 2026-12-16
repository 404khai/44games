#!/usr/bin/env python3
"""Build the VFX contact sheets from a capture set.

One sheet per rig: the first frame of every shot, labelled, in a grid. Plus a strip per effect
(every captured frame of one shot, left to right) so the timing reads as a timeline.

    python3 art/scripts/vfx_contact_sheet.py renders/CAPY-56 [--columns 6]
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

CELL = (320, 180)
LABEL_H = 18
BG = (10, 12, 14)
FG = (200, 255, 40)

SHOT_ORDER = [
    "muzzle_pistol", "muzzle_rifle", "tracer", "clash", "sword", "whiff",
    "impact_metal", "impact_concrete", "impact_glass", "impact_flesh",
    "impact_armor", "impact_foliage", "impact_dirt", "impact_puddle",
    "blast", "dust", "slam", "splash",
]


def font(size=12):
    for candidate in ("/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf",
                      "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
        if Path(candidate).exists():
            return ImageFont.truetype(candidate, size)
    return ImageFont.load_default()


def base(root):
    """The capture set either hangs off <root>/showcase/<rig> or <root>/<rig>."""
    return root / "showcase" if (root / "showcase").is_dir() else root


def frames(directory):
    return sorted(Path(directory).glob("*.png")) if Path(directory).is_dir() else []


def sheet(root, rig, columns=6):
    cells = []
    for shot in SHOT_ORDER:
        files = frames(base(root) / rig / shot)
        if not files:
            continue
        cells.append((shot, files[0]))
    if not cells:
        return None
    rows = (len(cells) + columns - 1) // columns
    width = columns * CELL[0]
    height = rows * (CELL[1] + LABEL_H) + LABEL_H
    canvas = Image.new("RGB", (width, height), BG)
    draw = ImageDraw.Draw(canvas)
    draw.text((6, 3), f"SECTOR 44  VFX  /  rig {rig}", fill=FG, font=font(13))
    for index, (shot, path) in enumerate(cells):
        column = index % columns
        row = index // columns
        x = column * CELL[0]
        y = LABEL_H + row * (CELL[1] + LABEL_H)
        with Image.open(path) as image:
            canvas.paste(image.convert("RGB").resize(CELL, Image.LANCZOS), (x, y))
        draw.text((x + 4, y + CELL[1] + 2), shot, fill=FG, font=font(11))
    return canvas


def closeup(root, rig, shots, zoom=3, columns=4):
    """The impact cards are meant to be read at 300 px, not 20: crop the middle of each frame and
    upscale, so a reviewer can judge the debris per surface."""
    cells = []
    for shot in shots:
        files = frames(base(root) / rig / shot)
        if not files:
            continue
        cells.append((shot, files[min(1, len(files) - 1)]))
    if not cells:
        return None
    side = 120
    cell = (side * zoom, side * zoom)
    rows = (len(cells) + columns - 1) // columns
    canvas = Image.new("RGB", (columns * cell[0], rows * (cell[1] + LABEL_H) + LABEL_H), BG)
    draw = ImageDraw.Draw(canvas)
    draw.text((6, 3), f"impacts, {zoom}x crop  /  rig {rig}", fill=FG, font=font(13))
    for index, (shot, path) in enumerate(cells):
        column = index % columns
        row = index // columns
        x = column * cell[0]
        y = LABEL_H + row * (cell[1] + LABEL_H)
        with Image.open(path) as image:
            image = image.convert("RGB")
            width, height = image.size
            box = ((width - side) // 2, (height - side) // 2,
                   (width + side) // 2, (height + side) // 2)
            canvas.paste(image.crop(box).resize(cell, Image.NEAREST), (x, y))
        draw.text((x + 4, y + cell[1] + 2), shot, fill=FG, font=font(11))
    return canvas


def strip(root, rig, shot):
    files = frames(base(root) / rig / shot)
    if not files:
        return None
    width = CELL[0] * len(files)
    canvas = Image.new("RGB", (width, CELL[1] + LABEL_H), BG)
    draw = ImageDraw.Draw(canvas)
    draw.text((6, 3), f"{shot}  /  rig {rig}  /  frames 0-{len(files) - 1}", fill=FG, font=font(12))
    for index, path in enumerate(files):
        with Image.open(path) as image:
            canvas.paste(image.convert("RGB").resize(CELL, Image.LANCZOS),
                         (index * CELL[0], LABEL_H))
    return canvas


def main():
    root = Path(sys.argv[1])
    columns = 6
    if "--columns" in sys.argv:
        columns = int(sys.argv[sys.argv.index("--columns") + 1])
    made = []
    for rig in ("dark", "fog", "far"):
        image = sheet(root, rig, columns)
        if image:
            out = root / f"contact-{rig}.png"
            image.save(out)
            made.append(out)
    image = closeup(root, "dark", [
        "impact_metal", "impact_concrete", "impact_glass", "impact_flesh",
        "impact_armor", "impact_foliage", "impact_dirt", "impact_puddle"])
    if image:
        out = root / "contact-impacts-closeup.png"
        image.save(out)
        made.append(out)
    for rig in ("dark", "fog", "far"):
        for shot in ("muzzle_rifle", "tracer", "impact_metal", "clash", "blast", "sword"):
            image = strip(root, rig, shot)
            if image:
                out = root / "strips" / f"{rig}-{shot}.png"
                out.parent.mkdir(parents=True, exist_ok=True)
                image.save(out)
                made.append(out)
    for path in made:
        print(path)


if __name__ == "__main__":
    main()
