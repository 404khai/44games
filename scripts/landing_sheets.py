#!/usr/bin/env python3
"""Assemble the landing sheets: before over after, per runner, from the capture tool's stills.

  python3 scripts/landing_sheets.py --code CAPY-51

Reads `~/.capy/work/sheets/{before,after}` and writes `renders/<code>/`:
  `<runner>_landing.png`      the cinematic and side frames, touchdown / +0.5 s / +1.0 s
  `<runner>_landing_clips.png` the run-landing and vault clips before and after
Labels are drawn in the image so a sheet stands on its own without the report.
"""
import argparse
import os
from PIL import Image, ImageDraw, ImageFont

HOME = os.path.expanduser("~")
SHEETS = os.path.join(HOME, ".capy", "work", "sheets")
LABEL_H = 26


def _font(size=15):
    for path in ("/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
                 "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"):
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def frame(path, width=470):
    if not os.path.exists(path):
        return None
    image = Image.open(path).convert("RGB")
    height = int(image.height * width / image.width)
    return image.resize((width, height), Image.LANCZOS)


def sheet(rows, out, title):
    """rows: [(label, [image, ...]), ...] — one row per state, one column per time."""
    cell_w = 470
    cell_h = 0
    for _label, images in rows:
        for image in images:
            if image is not None:
                cell_h = max(cell_h, image.height)
    pad, head = 8, 44
    cols = max(len(images) for _label, images in rows)
    width = pad + cols * (cell_w + pad)
    height = head + pad + len(rows) * (cell_h + LABEL_H + pad)
    canvas = Image.new("RGB", (width, height), (16, 18, 20))
    draw = ImageDraw.Draw(canvas)
    draw.text((pad, 12), title, fill=(232, 236, 240), font=_font(18))
    y = head + pad
    for label, images in rows:
        draw.text((pad, y), label, fill=(150, 200, 255), font=_font(15))
        for i, image in enumerate(images):
            x = pad + i * (cell_w + pad)
            if image is not None:
                canvas.paste(image, (x, y + LABEL_H))
            else:
                draw.rectangle([x, y + LABEL_H, x + cell_w, y + LABEL_H + cell_h],
                               outline=(60, 60, 60))
                draw.text((x + 12, y + LABEL_H + 12), "missing", fill=(140, 60, 60),
                          font=_font(15))
        y += cell_h + LABEL_H + pad
    canvas.save(out)
    print("wrote", out, canvas.size)


def landing_sheet(runner, out, code):
    cols = [("cinematic impact", "cinematic", "0000"),
            ("side impact", "side", "0000"),
            ("side +0.5 s", "side", "0050"),
            ("side +1.0 s", "side", "0100"),
            ("3/4 held", "threequarter", "0160")]
    before = [frame(os.path.join(SHEETS, "before", "before_%s_%s_%s.png" % (runner, view, t)))
              for _l, view, t in cols]
    after = [frame(os.path.join(SHEETS, "after", "after_%s_%s_%s.png" % (runner, view, t)))
             for _l, view, t in cols]
    sheet([("BEFORE  " + " | ".join(l for l, _v, _t in cols), before),
           ("AFTER   " + " | ".join(l for l, _v, _t in cols), after)],
          out, "%s landing — touchdown, absorb and the held stance (%s)" % (runner, code))


def clip_sheet(runner, out, code):
    clips = [("land_soft", ["0020", "0045"]), ("land_hard", ["0020", "0045"]),
             ("vault", ["0020", "0045"])]
    rows = []
    for clip, times in clips:
        before = [frame(os.path.join(SHEETS, "before",
                                     "before_%s_%s_back_%s.png" % (runner, clip, t))) for t in times]
        after = [frame(os.path.join(SHEETS, "after",
                                    "after_%s_%s_back_%s.png" % (runner, clip, t))) for t in times]
        rows.append(("BEFORE %s" % clip, before))
        rows.append(("AFTER  %s" % clip, after))
    sheet(rows, out, "%s run-landing and vault clips, back view (%s)" % (runner, code))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--code", default="CAPY-51")
    parser.add_argument("--renders", default=None)
    args = parser.parse_args()
    root = args.renders or os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                                        "renders", args.code)
    os.makedirs(root, exist_ok=True)
    for runner in ("killshot", "sentinel", "neuromancer"):
        landing_sheet(runner, os.path.join(root, "%s_landing.png" % runner), args.code)
        clip_sheet(runner, os.path.join(root, "%s_landing_clips.png" % runner), args.code)


if __name__ == "__main__":
    main()
