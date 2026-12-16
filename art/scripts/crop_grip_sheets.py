"""Cuts the hand-on-hilt proof crops out of the portrait renders and tiles the sheets.

    python3 art/scripts/crop_grip_sheets.py --dir /tmp/proof3 --out renders/CAPY-XX

`render_sword_grip.py` writes `<render>.crop.json` next to each portrait frame, holding the
fractional position of the hilt marker in the frame, so the crop lands on the fist whatever the
pose is doing.
"""

import argparse
import glob
import json
import os

from PIL import Image, ImageDraw

LABEL = {
    "portrait": "grip",
}


def crop_one(path, size=760, zoom=2.6):
    meta = path + ".crop.json"
    if not os.path.exists(meta):
        return None
    with open(meta) as fh:
        m = json.load(fh)
    img = Image.open(path).convert("RGB")
    W, H = img.size
    cx, cy = m["cx"] * W, (1.0 - m["cy"]) * H
    if not (0.0 <= m["cx"] <= 1.0 and 0.0 <= m["cy"] <= 1.0):
        print("hilt projection off-frame for", path, m)
        return None
    half = min(W, H) / zoom / 2.0
    box = (int(max(0, cx - half)), int(max(0, cy - half)),
           int(min(W, cx + half)), int(min(H, cy + half)))
    if box[2] <= box[0] + 4 or box[3] <= box[1] + 4:
        print("degenerate crop for", path, m)
        return None
    return img.crop(box).resize((size, size), Image.LANCZOS)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--tag", default="grip")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    tiles = []
    for path in sorted(glob.glob(os.path.join(args.dir, "*_portrait_*.png"))):
        name = os.path.basename(path).replace("_portrait_", " / ").replace(".png", "")
        tile = crop_one(path)
        if tile is None:
            continue
        out = os.path.join(args.out, "%s_%s.png" % (os.path.basename(path)[:-4], args.tag))
        tile.save(out)
        tiles.append((name, tile))
        print("crop", out)
    if not tiles:
        print("no crops: is --crop on and did the portraits render?")
        return
    sheet = Image.new("RGB", (760 * len(tiles), 830), (18, 20, 24))
    draw = ImageDraw.Draw(sheet)
    for i, (name, tile) in enumerate(tiles):
        sheet.paste(tile, (760 * i, 70))
        draw.text((760 * i + 14, 24), name, fill=(220, 226, 235))
    path = os.path.join(args.out, "sheet_%s.png" % args.tag)
    sheet.save(path)
    print("sheet", path)


if __name__ == "__main__":
    main()
