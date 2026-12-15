"""Composite: my render next to the reference sheet, matched in height."""
import os
import sys
from PIL import Image, ImageDraw

SHEET = "references/neuromancer.jpeg"
VIEWS = {  # sheet crop for each view name
    "front": (55, 45, 275, 570),
    "side": (330, 45, 560, 570),
    "sideA": (330, 45, 560, 570),
    "sideB": (545, 45, 730, 570),
    "back": (760, 45, 1030, 570),
    "hero": (1110, 15, 1493, 620),
}


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/ref/compare.png"
    pairs = sys.argv[2] if len(sys.argv) > 2 else "front:front,side:side,back:back,f34:hero"
    src = os.environ.get("SHOT_DIR", "/home/user/.capy/work/nm/render")
    tiles = []
    sheet = Image.open(SHEET).convert("RGB")
    for spec in pairs.split(","):
        mine, ref = spec.split(":")
        a = Image.open(os.path.join(src, "%s.png" % mine)).convert("RGB")
        b = sheet.crop(VIEWS[ref])
        H = 760
        a = a.resize((int(a.width * H / a.height), H), Image.LANCZOS)
        b = b.resize((int(b.width * H / b.height), H), Image.LANCZOS)
        tiles.append((a, b))
    W = sum(a.width + b.width + 24 for a, b in tiles) + 12
    c = Image.new("RGB", (W, 800), (24, 24, 26))
    d = ImageDraw.Draw(c)
    x = 12
    for a, b in tiles:
        c.paste(b, (x, 20))
        x += b.width + 6
        c.paste(a, (x, 20))
        x += a.width + 18
    c.save(out)
    print("compare ->", out, c.size)


main()
