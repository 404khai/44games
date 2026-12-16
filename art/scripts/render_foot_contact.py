#!/usr/bin/env python3
"""Foot-contact overlays: one picture per clip that shows what the validator measured.

A foot slide is hard to argue about in a table. This draws the thing itself, straight out of the
shipped .glb over a whole cycle:

* the ground plane the validator found,
* each boot's lowest corner, frame by frame - so a boot that leaves the floor and comes back is
  obvious, and a stance is the flat part of the trace,
* the distance the planted corner travels along the line of travel, which should be a straight line
  at exactly the speed the controller plays the clip at; the hatched area is the slip, which is the
  number the standard gates (25 mm per step),
* the per-frame error, against the 5 mm one-frame gate.

    python3 art/scripts/render_foot_contact.py --out renders/CAPY-99 \
        --clip scout:Scout_Jog_F:Jog:F --after game/assets/.../scout_animations.glb

No GPU, no Blender, no numpy: an SVG from the same pure-stdlib reader the validator uses, so the
picture and the number can never disagree.
"""

import argparse
import math
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)

import validate_locomotion as V  # noqa: E402
import locomotion_standard as L  # noqa: E402

W, H = 1280, 760
PAD_L, PAD_R, PAD_T, PAD_B = 92, 316, 92, 96


def measure(glb, character, clip, gait, direction):
    skin = V.Skin(glb)
    spec = V.CHARS[character]
    speeds = L.game_speeds(spec["definition"], spec["tree"])
    published = speeds[gait]
    dx, dz = V.GLTF_DIR[direction]
    share = L.dir_factor({"F": 0.0, "B": 180.0, "L": 90.0, "R": -90.0, "FL": 45.0, "FR": -45.0,
                          "BL": 135.0, "BR": -135.0}[direction])
    # a turn in place is played at zero, exactly as the gate measures it
    speed = 0.0 if "Turn" in clip.split("_") else published * share
    m = V.measure_clip(skin, clip, speed, (dx, dz))
    m["turn"] = "Turn" in clip.split("_")
    m["pivot"] = max(m["feet"], key=lambda s: m["feet"][s]["contact_frames"])
    return m, speed


def svg(m, speed, title, subtitle):
    frames = m["frames"]
    samples = m["samples"]
    ux, uz = 0.0, 1.0

    def travel(p):
        return p[0] * ux + p[2] * uz

    # per foot: clearance and the corner travel
    traces = {}
    for side in ("L", "R"):
        level = m["grounds"][side] if m.get("grounds") else m["ground"]
        clear = [(r["foot"][side]["floor"] - level) * 1000.0 for r in samples]
        damp = 0.0
        for c in clear[1:]:
            damp = max(damp, abs(c))
        traces[side] = clear

    plot_w = W - PAD_L - PAD_R
    plot_h = (H - PAD_T - PAD_B) * 0.52
    y0 = PAD_T
    y1 = y0 + plot_h
    step = plot_w / max(1, frames)

    def X(i):
        return PAD_L + step * (i + 0.5)

    # clearance panel: 0 at the floor, up to the tallest arch
    top = max(20.0, max(max(t) for t in traces.values()) * 1.15)

    def Y(cl):
        return y1 - (cl / top) * plot_h

    out = []
    out.append('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
               'viewBox="0 0 %d %d" font-family="Inter, Helvetica, Arial, sans-serif">' % (W, H, W, H))
    out.append('<rect width="%d" height="%d" fill="#12141a"/>' % (W, H))
    out.append('<text x="%d" y="40" fill="#eef1f6" font-size="23" font-weight="600">%s</text>'
               % (PAD_L - 44, title))
    out.append('<text x="%d" y="66" fill="#9aa3b2" font-size="15">%s</text>' % (PAD_L - 44, subtitle))

    # floor + gridlines
    for mm in range(0, int(top) + 1, 10 if top > 60 else 5):
        y = Y(mm)
        out.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="#22262f" stroke-width="1"/>'
                   % (PAD_L, y, PAD_L + plot_w, y))
        out.append('<text x="%d" y="%.1f" fill="#68707e" font-size="11" text-anchor="end">%d</text>'
                   % (PAD_L - 10, y + 4, mm))
    out.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="#4b5262" stroke-width="2"/>'
               % (PAD_L, y1, PAD_L + plot_w, y1))
    out.append('<text x="%d" y="%.1f" fill="#9aa3b2" font-size="12">sole clearance above the '
               'floor, mm</text>' % (PAD_L, y0 - 12))

    colours = {"L": "#69a7ff", "R": "#ffb454"}
    for side in ("L", "R"):
        pts = " ".join("%.1f,%.1f" % (X(i), Y(c)) for i, c in enumerate(traces[side]))
        out.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="2.4" '
                   'stroke-linejoin="round"/>' % (pts, colours[side]))
        f = m["feet"][side]
        pri = "%s foot   %5.1f mm / step   %d ms down" % (side, f["slide_mm"],
                                                          int(f["contact_time"] * 1000))
        out.append('<text x="%d" y="%d" fill="%s" font-size="13">%s</text>'
                   % (PAD_L + plot_w + 18, y0 + (6 if side == "L" else 34), colours[side], pri))

    # lower panel: the planted corner's travel against the straight line it should be
    py0 = y1 + 60
    py1 = H - PAD_B + 24
    ph = py1 - py0
    # the slip series the validator itself accumulated - the picture and the number are the same
    # measurement, not two readings of the same clip
    # a turn is gated on its pivot boot: the other one is stepping round it, and its arc is the
    # shape of the turn, not slip
    shown = (m["pivot"],) if m.get("turn") else ("L", "R")
    slips = [(i, side, e) for side in shown for i, e in m["feet"][side]["trace"]]
    errs = [abs(s[2]) for s in slips] or [0.0]
    emax = max(5.0, max(errs) * 1.2)

    def EY(e):
        return py0 + ph * 0.5 - (e / emax) * (ph * 0.44)

    out.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="#22262f" stroke-width="1"/>'
               % (PAD_L, EY(0.0), PAD_L + plot_w, EY(0.0)))
    for e in (-emax, -emax / 2, emax / 2, emax):
        out.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="#1b1f27" stroke-width="1"/>'
                   % (PAD_L, EY(e), PAD_L + plot_w, EY(e)))
        out.append('<text x="%d" y="%.1f" fill="#68707e" font-size="11" text-anchor="end">%+.0f'
                   '</text>' % (PAD_L - 10, EY(e) + 4, e))
    for i, side, e in slips:
        out.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" opacity="0.75"/>'
                   % (X(i) - step * 0.32, EY(e) if e >= 0 else EY(0.0), step * 0.64,
                      abs(EY(e) - EY(0.0)) or 1.0, colours[side]))
    out.append('<text x="%d" y="%.1f" fill="#9aa3b2" font-size="12">slip per frame, mm '
               '(the bar is the error, the line is zero)</text>' % (PAD_L, py0 - 14))
    out.append('<text x="%d" y="%d" fill="#9aa3b2" font-size="11" text-anchor="middle">frame 0'
               '</text>' % (PAD_L, H - 42))
    out.append('<text x="%d" y="%d" fill="#9aa3b2" font-size="11" text-anchor="middle">%d</text>'
               % (PAD_L + plot_w, H - 42, frames))
    gated = max(m["feet"][s]["slide_mm"] for s in shown)
    verdict = ("within the standard" if gated <= 25.0 else "OUTSIDE the 25 mm standard")
    if m.get("turn"):
        verdict += " (turn: pivot boot %s)" % m["pivot"]
    colour = "#6ee7a0" if verdict.startswith("within") else "#ff6b6b"
    out.append('<text x="%d" y="%d" fill="%s" font-size="15" font-weight="600">%s</text>'
               % (PAD_L, H - 16, colour, verdict))
    out.append('<text x="%d" y="%d" fill="#68707e" font-size="12">played at %.2f m/s  ·  '
               '%.3f s cycle  ·  %d frames  ·  duty %.2f</text>'
               % (PAD_L + 320, H - 16, speed, m["duration"], frames,
                  m["feet"]["L"]["duty"]))
    out.append("</svg>")
    return "\n".join(out)


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--clip", action="append", required=True,
                    help="character:clip:gait:direction[:label[:glb]]")
    args = ap.parse_args(argv)
    os.makedirs(args.out, exist_ok=True)
    for spec in args.clip:
        parts = spec.split(":")
        character, clip, gait, direction = parts[:4]
        label = parts[4] if len(parts) > 4 else "after"
        glb = parts[5] if len(parts) > 5 else os.path.join(V.ROOT, V.CHARS[character]["glb"])
        m, speed = measure(glb, character, clip, gait, direction)
        title = "%s %s  (%s)" % (character, clip, label)
        sub = ("%s, %s - the boot's trace over one cycle and the slip of the planted corner"
               % (gait, direction))
        path = os.path.join(args.out, "%s_%s_%s.svg" % (character, clip, label))
        with open(path, "w") as f:
            f.write(svg(m, speed, title, sub))
        print(path)


if __name__ == "__main__":
    main(sys.argv[1:])
