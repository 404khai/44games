"""Compose side-by-side comparison sheets and contact sheets (PIL only).

    python3 art/scripts/neuromancer/compose_sheets.py [renders_dir]

Renders live outside the repo in the crew artifacts folder; references are read
from references/ in the repo.
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.expanduser("~/.capy/artifacts/captain-andre/renders/CAPY-18")
FONTS = os.path.join(REPO, "game", "assets", "ui", "fonts")


def font(size, bold=True):
    name = "SairaExtraCondensed-Bold.ttf" if bold else "SairaExtraCondensed-SemiBold.ttf"
    return ImageFont.truetype(os.path.join(FONTS, name), size)


def label(img, text, size=34):
    d = ImageDraw.Draw(img)
    d.rectangle([0, img.height - size - 18, img.width, img.height], fill=(10, 11, 13))
    d.text((12, img.height - size - 12), text, font=font(size), fill=(214, 220, 214))
    return img


def fit(img, w, h):
    r = min(w / img.width, h / img.height)
    return img.resize((max(1, int(img.width * r)), max(1, int(img.height * r))), Image.LANCZOS)


def pair(left_path, right_path, out_name, labels=("BUILD", "REFERENCE"), pad=16,
         bg=(18, 20, 23), height=1000):
    """Side by side: our render on the left, the reference on the right."""
    imgs = []
    for p in (left_path, right_path):
        if not os.path.exists(p):
            print("skip (missing)", p)
            return None
        imgs.append(Image.open(p).convert("RGB"))
    cols = [fit(i, height, height) for i in imgs]
    W = sum(c.width for c in cols) + pad * 3
    H = height + pad * 2
    canvas = Image.new("RGB", (W, H), bg)
    x = pad
    for c, lab in zip(cols, labels):
        c = label(c.copy(), lab)
        canvas.paste(c, (x, pad))
        x += c.width + pad
    path = os.path.join(OUT, out_name)
    canvas.save(path)
    print("->", path)
    return path


def sheet(paths, out_name, cols=4, cell=(460, 620)):
    tiles = []
    for p in paths:
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGB")
        im = fit(im, cell[0] - 20, cell[1] - 60)
        tiles.append((os.path.basename(p).replace(".png", ""), im))
    if not tiles:
        return None
    rows = (len(tiles) + cols - 1) // cols
    canvas = Image.new("RGB", (cols * cell[0], rows * cell[1]), (16, 18, 21))
    for i, (name, im) in enumerate(tiles):
        cx = (i % cols) * cell[0]
        cy = (i // cols) * cell[1]
        canvas.paste(im, (cx + 10, cy + 10))
        d = ImageDraw.Draw(canvas)
        d.text((cx + 12, cy + cell[1] - 42), name.upper(), font=font(26),
               fill=(206, 214, 206))
    path = os.path.join(OUT, out_name)
    canvas.save(path)
    print("->", path)
    return path


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    REFS = os.path.join(REPO, "references")
    pair(os.path.join(out, "front.png"), os.path.join(REFS, "neuromancer.jpeg"),
         "compare_character_vs_reference.png")
    pair(os.path.join(out, "deck_34.png"), os.path.join(REFS, "neuromancer-cyberdeck.jpeg"),
         "compare_deck_vs_reference.png")
    pair(os.path.join(out, "tablet_34.png"), os.path.join(REFS, "neuromancer-tablet.jpeg"),
         "compare_tablet_vs_reference.png")
    dagger = os.path.join(REFS, "neuromancer-dagger.png")
    if os.path.exists(dagger):
        pair(os.path.join(out, "dagger_34.png"), dagger, "compare_dagger_vs_reference.png")
    sheet([os.path.join(out, n) for n in
           ("front.png", "side.png", "back.png", "f34.png", "b34.png", "head.png",
            "torso.png", "closeup.png")], "sheet_character.png")
    sheet([os.path.join(out, n) for n in
           ("pose_tpose_34.png", "pose_tpose_side.png", "pose_squat_34.png",
            "pose_squat_side.png", "pose_overhead_34.png", "pose_overhead_side.png",
            "pose_deckhold_34.png", "pose_deckhold_side.png")], "sheet_poses.png")
    sheet([os.path.join(out, n) for n in
           ("deck_34.png", "deck_top.png", "deck_front.png", "deck_screen.png",
            "deck_closed.png", "tablet_34.png", "tablet_top.png", "tablet_front.png",
            "dagger_34.png", "dagger_side.png", "dagger_grip.png")],
          "sheet_devices.png", cols=4)
    sheet([os.path.join(out, n) for n in
           ("lineup_front.png", "lineup_34.png")], "sheet_lineup.png", cols=2,
          cell=(1100, 560))
