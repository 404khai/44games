#!/usr/bin/env python3
"""Compose the transition captures into a strip and a clip per seam.

    python3 art/scripts/compose_transition_strips.py <capture dir> <out dir> [--fps 30]

The capture tool (`game/tools/capture_transitions.gd`) writes `f%03d.png` per seam into
`<capture dir>/<n>_<runner>_<label>/`. This writes, beside them in `<out dir>`:

  * `<label>.png`  — one horizontal strip of every captured frame, each labelled with its index, so a
    pop can be pointed at rather than described;
  * `<label>.mp4`  — the same frames at the animation's own 30 fps (a seam is 10-16 frames, so the
    clip is half a second: long enough to see, short enough to loop).

ffmpeg on this machine is built without libx265, so the clip is filmed in H.264.
"""
from __future__ import annotations

import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FRAME_W = 320
PAD = 4
LABEL_H = 18


def font() -> ImageFont.ImageFont:
    for candidate in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ):
        if Path(candidate).exists():
            return ImageFont.truetype(candidate, 13)
    return ImageFont.load_default()


def strip(frames: list[Path], out: Path, title: str) -> None:
    if not frames:
        return
    first = Image.open(frames[0])
    scale = FRAME_W / first.width
    frame_h = int(first.height * scale)
    sheet = Image.new("RGB", (FRAME_W * len(frames) + PAD * (len(frames) - 1),
                             frame_h + LABEL_H + 22), (18, 19, 21))
    draw = ImageDraw.Draw(sheet)
    f = font()
    draw.text((6, 4), title, fill=(232, 236, 240), font=f)
    for i, path in enumerate(frames):
        img = Image.open(path).convert("RGB").resize((FRAME_W, frame_h), Image.LANCZOS)
        x = i * (FRAME_W + PAD)
        sheet.paste(img, (x, 22 + LABEL_H))
        draw.text((x + 4, 20), f"f{i:02d}", fill=(150, 160, 170), font=f)
    sheet.save(out)


def clip(frames: list[Path], out: Path, fps: int) -> None:
    if not frames:
        return
    pattern = str(frames[0].parent / "f%03d.png")
    start = int(frames[0].stem[1:])
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-start_number", str(start),
        "-framerate", str(fps),
        "-i", pattern,
        "-frames:v", str(len(frames)),
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20",
        "-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2",
        str(out),
    ]
    subprocess.run(cmd, check=False)


def main(argv: list[str]) -> int:
    if len(argv) < 3:
        print(__doc__)
        return 2
    src = Path(argv[1])
    dst = Path(argv[2])
    fps = 30
    if "--fps" in argv:
        fps = int(argv[argv.index("--fps") + 1])
    dst.mkdir(parents=True, exist_ok=True)
    made = 0
    for folder in sorted(p for p in src.iterdir() if p.is_dir()):
        frames = sorted(folder.glob("f*.png"))
        if not frames:
            continue
        name = folder.name
        title = name.split("_", 1)[1].replace("-", " ") if "_" in name else name
        strip(frames, dst / f"{name}.png", title)
        clip(frames, dst / f"{name}.mp4", fps)
        made += 1
        print(f"{name}: {len(frames)} frames")
    print(f"wrote {made} strips and clips to {dst}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
