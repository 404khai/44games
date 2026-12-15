"""Composes animation review media inside Blender (Khai's ffmpeg install has a broken libx265, so
Blender's own encoder does the work).

    # tile a frame sequence into one contact sheet
    blender --background --python art/scripts/compose_animation_sheets.py -- \
        tile --in <dir> --pattern "3q_%02d.png" --count 6 --out sheet.png [--cols 6] [--label X]

    # mux a frame sequence into an MP4 (H.264, 30 fps)
    blender --background --python art/scripts/compose_animation_sheets.py -- \
        movie --in <dir> --pattern "f%04d.png" --out reel.mp4 --fps 30
"""

import argparse
import glob
import os
import sys

import bpy
import numpy as np


def load_frames(folder, pattern, count=None):
    if "%" in pattern:
        out = []
        i = 0
        while not count or i < count:
            path = os.path.join(folder, pattern % i)
            if not os.path.exists(path):
                break
            out.append(path)
            i += 1
        if out:
            return out
    files = sorted(glob.glob(os.path.join(folder, pattern)))
    return files[:count] if count else files


def tile(args):
    files = load_frames(args.in_dir, args.pattern, args.count)
    if not files:
        print("no frames for", args.pattern, "in", args.in_dir)
        return 1
    imgs = []
    for path in files:
        img = bpy.data.images.load(path)
        w, h = img.size
        px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
        imgs.append(px)
        bpy.data.images.remove(img)
    h, w = imgs[0].shape[:2]
    cols = max(1, min(args.cols, len(imgs)))
    rows = (len(imgs) + cols - 1) // cols
    sheet = np.ones((rows * h, cols * w, 4), dtype=np.float32)
    sheet[:, :, :3] = 0.02
    for i, px in enumerate(imgs):
        r, c = divmod(i, cols)
        # Blender images are bottom-up: place rows from the bottom
        row = rows - 1 - r
        sheet[row * h:(row + 1) * h, c * w:(c + 1) * w] = px
    out = bpy.data.images.new(os.path.basename(args.out), cols * w, rows * h, alpha=True)
    out.pixels = sheet.ravel().tolist()
    out.filepath_raw = args.out
    out.file_format = "PNG"
    out.save()
    print("sheet", args.out, "%dx%d" % (cols * w, rows * h), "%d frames" % len(imgs))
    return 0


def movie(args):
    files = load_frames(args.in_dir, args.pattern, args.count)
    if not files:
        print("no frames for", args.pattern, "in", args.in_dir)
        return 1
    scene = bpy.context.scene
    if scene.sequence_editor is None:
        scene.sequence_editor_create()
    seq = scene.sequence_editor
    for strip in list(seq.strips_all if hasattr(seq, "strips_all") else seq.sequences_all):
        seq.strips.remove(strip) if hasattr(seq, "strips") else seq.sequences.remove(strip)
    container = seq.strips if hasattr(seq, "strips") else seq.sequences
    strip = container.new_image(name="frames", filepath=files[0], channel=1, frame_start=1)
    for path in files[1:]:
        strip.elements.append(os.path.basename(path))
    strip.frame_final_duration = len(files)
    scene.frame_start = 1
    scene.frame_end = len(files)
    scene.render.fps = args.fps
    scene.render.resolution_x = args.width
    scene.render.resolution_y = args.height
    scene.render.resolution_percentage = 100
    scene.render.use_sequencer = True
    scene.render.image_settings.file_format = "FFMPEG"
    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"
    scene.render.ffmpeg.constant_rate_factor = "HIGH"
    scene.render.filepath = args.out
    bpy.ops.render.render(animation=True)
    print("movie", args.out, len(files), "frames")
    return 0


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=["tile", "movie"])
    parser.add_argument("--in", dest="in_dir", required=True)
    parser.add_argument("--pattern", default="f%04d.png")
    parser.add_argument("--count", type=int, default=0)
    parser.add_argument("--out", required=True)
    parser.add_argument("--cols", type=int, default=6)
    parser.add_argument("--fps", type=int, default=30)
    parser.add_argument("--width", type=int, default=1280)
    parser.add_argument("--height", type=int, default=720)
    args = parser.parse_args(argv)
    sys.exit(tile(args) if args.mode == "tile" else movie(args))


if __name__ == "__main__":
    main()
