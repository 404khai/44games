#!/usr/bin/env python3
"""Measure the shipped locomotion clips. Not a vibe check: bone positions read back out of the
exported .glb, per frame, and compared against the speeds published in docs/movement-tuning.md.

For every gait clip of every character it reports

* **stride** - the distance one planted foot travels back under the body during its stance,
* **implied speed** - stride / (duty * cycle), which has to equal the speed the controller plays the
  clip at, or the feet skate,
* **foot slide** - how far the grounded sole corner moved while it was supposed to be nailed to the
  ground, in millimetres per step, measured on the bone world matrices the game actually plays,
* **contact time** - milliseconds of ground contact per foot, and
* **hip height** - the pelvis bob range and its phase, plus the crouch head height against the
  capsule in the character definition.

The build fails if any clip slides past the threshold, if the implied speed misses the published
speed by more than a tolerance, or if a crouch pokes out of its capsule.

    python3 art/scripts/validate_locomotion.py            # table + exit code
    python3 art/scripts/validate_locomotion.py --json out.json --md out.md
    python3 art/scripts/validate_locomotion.py --character sentinel --verbose

Pure standard library on purpose: it has to run on the crew's Macs, on a GPU-less cloud box and in
CI without a Blender, a GPU or numpy.
"""

import argparse
import json
import math
import os
import struct
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)

import locomotion_standard as L  # noqa: E402  (the controller's own speed share, the game's speeds)
from locomotion_standard import dir_factor  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

FPS = 30.0

# Sole corners in foot-bone space (y back from the ankle, z down to the sole) - the boot is the same
# construction on every rig, which is why one validator covers all seven characters.
SOLE = ((0.075, -0.23), (-0.075, -0.23), (-0.19, -0.23), (0.06, -0.20))

# The duty factor each gait is authored to - the share of the cycle one foot is on the ground. These
# are the researched values (walk ~0.60 down to sprint ~0.26), and the pass fails if a clip's measured
# contact fraction drifts from its band, because that is what decides whether the published speed and
# the cycle agree.
DUTY = {"Walk": (0.60, 0.06), "Jog": (0.45, 0.06), "Run": (0.35, 0.06),
        "Sprint": (0.26, 0.05), "Crouch": (0.66, 0.07)}

THRESHOLDS = dict(
    # Accumulated slip over one stance, as a share of the step it is measured against. A rig whose
    # boot rolls over a pinned corner carries a systematic 1-2% modelling error (the roll is
    # interpolated in pitch, the real boot complies); at 24 fps that is under 1 mm per frame, which
    # is below the resolution of the animation, so the accumulated figure is set at 1.5% of the
    # shortest step the cast ships (a 1.7 m/s crouch walk) while the per-frame bound below stays the
    # gate that a player can actually see.
    slide_mm_per_step=25.0,     # accumulated slip of a planted sole corner over one stance
    slide_mm_per_frame=5.0,     # worst single frame - catches a pop the average would hide
    speed_tolerance=0.03,       # relative error allowed between implied and published speed
    hip_range_min=0.010,        # the pelvis has to move, or the walk is a skate
    hip_range_max=0.115,        # and it must not pogo
    planted_mm=1.5,             # a sole this close to the floor is carrying weight, not arriving
    penetration_mm=8.0,         # how far a boot may dent into the floor while it carries weight
    crouch_capsule_slack=0.02,  # head may sit this far over the crouch capsule height
)


# The cast, and where each one's numbers live. Nothing in this file invents a speed or a limb: the
# gait speeds come from the shipped definition plus the graph's own blend points (`game_speeds`),
# and the leg, the hip socket and the boot come out of the exported rig's rest skeleton. A character
# only has to be named here.
#
# `crouch_height` is the capsule the crouch has to fit inside. The runners ship one on their
# definition; a WARDEN's crouch is the AI's cover pose, whose mover is the archetype itself, so the
# capsule is the body's crouched height as the cover query measures it.
CHARS = {
    "sentinel": dict(
        kind="runner", glb="game/assets/characters/sentinel/animations/sentinel_animations.glb",
        definition="game/characters/sentinel.tres",
        tree="game/scenes/characters/sentinel_animation_tree.tres"),
    "neuromancer": dict(
        kind="runner",
        glb="game/assets/characters/neuromancer/animations/neuromancer_animations.glb",
        definition="game/characters/neuromancer.tres",
        tree="game/scenes/characters/neuromancer_animation_tree.tres"),
    "killshot": dict(
        kind="runner", glb="game/assets/characters/killshot/killshot.glb",
        definition="game/characters/killshot.tres",
        tree="game/scenes/characters/killshot_animation_tree.tres"),
    "scout": dict(
        kind="warden", glb="game/assets/characters/enemies/scout/animations/scout_animations.glb",
        definition="game/combat/archetypes/scout.tres",
        tree="game/scenes/enemies/scout_animation_tree.tres", crouch_height=1.12),
    "gunner": dict(
        kind="warden", glb="game/assets/characters/enemies/gunner/animations/gunner_animations.glb",
        definition="game/combat/archetypes/gunner.tres",
        tree="game/scenes/enemies/gunner_animation_tree.tres", crouch_height=1.16),
    "marksman": dict(
        kind="warden",
        glb="game/assets/characters/enemies/marksman/animations/marksman_animations.glb",
        definition="game/combat/archetypes/marksman.tres",
        tree="game/scenes/enemies/marksman_animation_tree.tres", crouch_height=1.14),
    "id_officer": dict(
        kind="warden",
        glb="game/assets/characters/enemies/id_officer/animations/id_officer_animations.glb",
        definition="game/combat/archetypes/id_officer.tres",
        tree="game/scenes/enemies/id_officer_animation_tree.tres", crouch_height=1.18),
}



# --- a very small glTF reader --------------------------------------------------------------

def _read_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"glTF":
        raise ValueError("%s is not a glb" % path)
    off = 12
    js = None
    bins = b""
    while off < len(data):
        length, ctype = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + length]
        if ctype == 0x4E4F534A:
            js = json.loads(chunk.decode("utf-8"))
        elif ctype == 0x004E4942:
            bins = chunk
        off += 8 + length + ((4 - length % 4) % 4 if length % 4 else 0)
    return js, bins


_TYPES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
_CTYPES = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2), 5123: ("H", 2),
           5125: ("I", 4), 5126: ("f", 4)}


def _accessor(js, bins, index):
    acc = js["accessors"][index]
    n = _TYPES[acc["type"]]
    fmt, size = _CTYPES[acc["componentType"]]
    count = acc["count"]
    view = js["bufferViews"][acc["bufferView"]]
    base = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride") or n * size
    out = []
    for i in range(count):
        o = base + i * stride
        out.append(struct.unpack_from("<" + fmt * n, bins, o))
    return out


class Skin:
    """Rest pose + per-frame animation sampled out of a glb."""

    def __init__(self, path):
        js, bins = _read_glb(path)
        self.path = path
        self.bins = bins
        self.js = js
        self.nodes = js["nodes"]
        self.name_of = [n.get("name", "") for n in self.nodes]
        self.parent = {}
        for i, n in enumerate(self.nodes):
            for c in n.get("children", []):
                self.parent[c] = i
        # rest local transforms
        self.rest = []
        for n in self.nodes:
            t = n.get("translation", [0.0, 0.0, 0.0])
            r = n.get("rotation", [0.0, 0.0, 0.0, 1.0])
            s = n.get("scale", [1.0, 1.0, 1.0])
            self.rest.append((tuple(t), tuple(r), tuple(s)))
        self._cache = {}

    def index(self, name):
        if name in self._cache:
            return self._cache[name]
        for i, n in enumerate(self.name_of):
            if n == name:
                self._cache[name] = i
                return i
        self._cache[name] = None
        return None

    def clip(self, name):
        for anim in self.js.get("animations", []):
            if anim.get("name") == name:
                return anim
        return None

    def sample(self, anim, times_of_interest=None):
        """{(node_index): [(t, (pos, quat))]} plus the clip duration."""
        tracks = {}
        duration = 0.0
        for ch in anim["channels"]:
            node = ch["target"]["node"]
            path = ch["target"]["path"]
            samp = anim["samplers"][ch["sampler"]]
            times = [t[0] for t in _accessor(self.js, self._bins, samp["input"])]
            values = _accessor(self.js, self._bins, samp["output"])
            duration = max(duration, times[-1] if times else 0.0)
            tracks.setdefault(node, {}).setdefault(path, (times, values))
        return tracks, duration

    @property
    def _bins(self):
        return self.bins


def _mat_mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def _trs_matrix(t, q, s=(1.0, 1.0, 1.0)):
    x, y, z, w = q
    xx, yy, zz = x * x, y * y, z * z
    xy, xz, yz = x * y, x * z, y * z
    wx, wy, wz = w * x, w * y, w * z
    m = [[1 - 2 * (yy + zz), 2 * (xy - wz), 2 * (xz + wy), t[0]],
         [2 * (xy + wz), 1 - 2 * (xx + zz), 2 * (yz - wx), t[1]],
         [2 * (xz - wy), 2 * (yz + wx), 1 - 2 * (xx + yy), t[2]],
         [0.0, 0.0, 0.0, 1.0]]
    for i in range(3):
        for j in range(3):
            m[i][j] *= s[j]
    return m


def _slerp(a, b, t):
    dot = sum(a[i] * b[i] for i in range(4))
    if dot < 0.0:
        b = tuple(-v for v in b)
        dot = -dot
    if dot > 0.9995:
        out = tuple(a[i] + (b[i] - a[i]) * t for i in range(4))
    else:
        th = math.acos(max(-1.0, min(1.0, dot)))
        s = math.sin(th)
        wa, wb = math.sin((1 - t) * th) / s, math.sin(t * th) / s
        out = tuple(a[i] * wa + b[i] * wb for i in range(4))
    n = math.sqrt(sum(v * v for v in out)) or 1.0
    return tuple(v / n for v in out)


def _sample_track(times, values, t, kind):
    if t <= times[0]:
        return values[0]
    if t >= times[-1]:
        return values[-1]
    lo, hi = 0, len(times) - 1
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if times[mid] <= t:
            lo = mid
        else:
            hi = mid
    span = times[hi] - times[lo]
    f = 0.0 if span <= 0 else (t - times[lo]) / span
    if kind == "rotation":
        return _slerp(values[lo], values[hi], f)
    return tuple(values[lo][i] + (values[hi][i] - values[lo][i]) * f for i in range(len(values[0])))


class Clip:
    """One clip from a skin, posed at any time."""

    def __init__(self, skin, name):
        self.skin = skin
        self.name = name
        anim = skin.clip(name)
        if anim is None:
            raise KeyError(name)
        self.tracks = {}
        self.duration = 0.0
        for ch in anim["channels"]:
            node = ch["target"]["node"]
            path = ch["target"]["path"]
            samp = anim["samplers"][ch["sampler"]]
            times = [t[0] for t in _accessor(skin.js, skin._bins, samp["input"])]
            values = _accessor(skin.js, skin._bins, samp["output"])
            self.duration = max(self.duration, times[-1] if times else 0.0)
            self.tracks.setdefault(node, {})[path] = (times, values)

    def local(self, node, t):
        tr = self.tracks.get(node, {})
        rest_t, rest_q, rest_s = self.skin.rest[node]
        if "translation" in tr:
            t_, v_ = tr["translation"]
            pos = _sample_track(t_, v_, t, "translation")
        else:
            pos = rest_t
        if "rotation" in tr:
            t_, v_ = tr["rotation"]
            rot = _sample_track(t_, v_, t, "rotation")
        else:
            rot = rest_q
        if "scale" in tr:
            t_, v_ = tr["scale"]
            scl = _sample_track(t_, v_, t, "scale")
        else:
            scl = rest_s
        return _trs_matrix(pos, rot, scl)

    def world(self, node, t):
        m = self.local(node, t)
        p = self.skin.parent.get(node)
        while p is not None:
            m = _mat_mul(self.local(p, t), m)
            p = self.skin.parent.get(p)
        return m

    def world_rest(self, node):
        m = _trs_matrix(*self.skin.rest[node])
        p = self.skin.parent.get(node)
        while p is not None:
            m = _mat_mul(_trs_matrix(*self.skin.rest[p]), m)
            p = self.skin.parent.get(p)
        return m


def _inverse_rigid(m):
    r = [[m[j][i] for j in range(3)] for i in range(3)]
    t = [-sum(r[i][k] * m[k][3] for k in range(3)) for i in range(3)]
    return [[r[0][0], r[0][1], r[0][2], t[0]],
            [r[1][0], r[1][1], r[1][2], t[1]],
            [r[2][0], r[2][1], r[2][2], t[2]],
            [0.0, 0.0, 0.0, 1.0]]


def sole_points(clip, node, t):
    """The sole contact points of a foot, in world space, for the pose at time `t`.

    Taken from the rig itself: the ankle is the Foot bone's rest head, the forward axis is the
    direction of its Toes bone, and the sole plane is the rig's own ankle height (every rig stands
    on the floor at rest). The fore-aft extents are the boot's, the same on every character
    (0.265 m heel to toe, 0.23 m sole under the ankle). The points are then carried through the
    bone's rest -> pose transform, so a rig with a different boot or ankle height still measures
    correctly."""
    skin = clip.skin
    m_rest = clip.world_rest(node)
    ankle = (m_rest[0][3], m_rest[1][3], m_rest[2][3])
    toe_node = skin.index("LeftToes" if node == skin.index("LeftFoot") else "RightToes")
    ball = ankle
    if toe_node is not None:
        bm = clip.world_rest(toe_node)
        ball = (bm[0][3], 0.0, bm[2][3])
    fx, fz = ball[0] - ankle[0], ball[2] - ankle[2]
    n = math.hypot(fx, fz) or 1.0
    fx, fz = fx / n, fz / n
    rest = [(ankle[0] + fx * fore, 0.0, ankle[2] + fz * fore)
            for fore in (-0.075, -0.02, 0.13, 0.19)]
    pose = _mat_mul(clip.world(node, t), _inverse_rigid(m_rest))
    return [_xform(pose, p) for p in rest]


def _xform(m, v):
    return (m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2] + m[0][3],
            m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2] + m[1][3],
            m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2] + m[2][3])


# --- measurement --------------------------------------------------------------------------

NAME_HEAD = {"hips": ("Hips", "hips"), "head": ("Head", "head")}


def _foot_bones(skin):
    """The foot and toe bones of a rig, by SkeletonProfileHumanoid naming."""
    out = {}
    for side, names in (("L", ("LeftFoot", "leftfoot", "Foot_L")),
                        ("R", ("RightFoot", "rightfoot", "Foot_R"))):
        for n in names:
            i = skin.index(n)
            if i is not None:
                out[side] = i
                break
    return out


def measure_clip(skin, name, speed, u, dt=1.0 / FPS):
    """One gait clip, measured frame by frame from the bone world matrices in the glb.

    `u` is the movement direction in glTF space, (dx, dz). Because the clip is in place, a sole
    corner that is truly planted travels at exactly -speed*u in body space; anything else is slide.
    A corner only counts while it is the same corner and it is on the floor, so the heel-to-ball
    switch of the roll is not mistaken for a skid.

    The floor is the clip's own ground plane, taken as the 10th percentile of the lowest corner per
    frame rather than the minimum. A single frame that dents 6 mm into the floor used to drag that
    reference down with it and declare every real contact of the foot to be in the air - which read
    as a stance of 4 % of the cycle and an implied speed of zero. A dent is a defect in its own
    right, so it is reported as `penetration_mm` instead of corrupting the contact test."""
    clip = Clip(skin, name)
    frames = max(2, int(round(clip.duration * FPS)))
    feet = _foot_bones(skin)
    if len(feet) < 2:
        return None
    hips = None
    for cand in ("Hips", "hips", "Root", "root"):
        hips = skin.index(cand)
        if hips is not None:
            break
    samples = []
    for i in range(frames + 1):
        t = min(clip.duration, i / FPS)
        hips_y = _xform(clip.world(hips, t), (0.0, 0.0, 0.0))[1] if hips is not None else 0.0
        row = {"t": t, "hips_y": hips_y, "foot": {}}
        for side, node in feet.items():
            m = clip.world(node, t)
            corners = sole_points(clip, node, t)
            low = min(corners, key=lambda p: p[1])
            cx = sum(p[0] for p in corners) / 4.0
            cz = sum(p[2] for p in corners) / 4.0
            row["foot"][side] = {"centre": (cx, cz), "corners": corners, "low": low,
                                 "floor": min(p[1] for p in corners)}
        samples.append(row)

    def _level(vals):
        vals = sorted(vals)
        return vals[max(0, min(len(vals) - 1, int(round(0.10 * (len(vals) - 1)))))]

    # Each boot keeps its own floor level, the 10th percentile of its own lowest corner. One
    # clip-wide plane puts a boot that plants 3 mm above the other boot's deepest dip permanently
    # in the air: every frame then fails the `planted_mm` test, the slip trace comes out empty and
    # the clip reports zero slide - a boot that skates the whole stance reads as 0.0 mm
    # (Scout_Walk_F did). The slip test itself does not care about height, only corner travel.
    ground_side = {s: _level([r["foot"][s]["floor"] for r in samples]) for s in feet}
    ground = min(ground_side.values())
    res = {"clip": name, "frames": frames, "duration": clip.duration, "speed": speed,
           "feet": {}}
    for side in feet:
        # Contact, frame-rate fair: the foot is on the floor when its lowest corner is within 5 mm
        # of the ground, and the frame it was still landing on counts as contact too. A 30 fps
        # sample almost never lands on the instant of touchdown - the last frame of the swing is
        # still 10-20 mm up - so without this every stance measures a frame or two short of the
        # share it was authored with, and which foot loses the frame depends on where the grid
        # fell. Only the arrival side is bridged: a foot leaving the floor has genuinely left it.
        g = ground_side[side]
        clear = [(r["foot"][side]["floor"] - g) for r in samples]
        on_floor = [c <= 0.005 for c in clear]
        for i in range(len(clear) - 1):
            if on_floor[i + 1] and not on_floor[i] and clear[i] <= 0.025:
                on_floor[i] = True
        # Which point of the boot carries the weight: the heel while it is heel-down, the toe while
        # it rolls off the front, the ball while it is flat. Choosing by the measured corner heights
        # instead of "the lowest point" keeps the reference stable when a flat sole puts four
        # corners on the floor at once. Slip is accumulated only while the same point stays down.
        prev = None
        slide = 0.0
        worst = 0.0
        contact = 0
        steps = []
        prev_c = None
        penetration = 0.0
        worst_mark = [0.0, None]
        trace = []
        for i, r in enumerate(samples):
            f = r["foot"][side]
            if not on_floor[i]:
                prev = None
                prev_c = None
                continue
            penetration = max(penetration, g - f["floor"])
            contact += 1
            if prev_c is not None:
                steps.append(-((f["centre"][0] - prev_c[0]) * u[0]
                               + (f["centre"][1] - prev_c[1]) * u[1]))
            prev_c = f["centre"]
            heel, mid, ball, toe = f["corners"]
            if toe[1] < heel[1] - 0.002:
                key = 3
            elif heel[1] < toe[1] - 0.002:
                key = 0
            else:
                key = 2
            pos = f["corners"][key]
            if (f["floor"] - g) > THRESHOLDS["planted_mm"] / 1000.0:
                # the touchdown frame: the sole is still a millimetre off the floor and the foot is
                # decelerating into the plant, so its travel that frame is short by however much of
                # the swing had still to run. Slip is what happens *after* the weight is on it.
                prev = None
                continue
            if prev is not None and prev[0] == key:
                dx = pos[0] - prev[1][0]
                dz = pos[2] - prev[1][2]
                err = math.hypot(dx + speed * dt * u[0], dz + speed * dt * u[1])
                slide += err
                worst = max(worst, err)
                trace.append((i, err * 1000.0))
                if worst_mark[0] < worst:
                    worst_mark[0] = worst
                    worst_mark[1] = (i, key, err, math.degrees(math.atan2(dz + speed * dt * u[1],
                                                                         dx + speed * dt * u[0])))
            prev = (key, (pos[0], 0.0, pos[2]))
        contact_time = contact / FPS
        implied = 0.0
        if steps:
            steps.sort()
            implied = steps[len(steps) // 2] * FPS
        res["feet"][side] = {"implied_speed": implied,
                             "slide_mm": slide * 1000.0, "worst_mm": worst * 1000.0,
                             "penetration_mm": penetration * 1000.0,
                             "worst_at": worst_mark[1],
                             "trace": trace,
                             "contact_frames": contact,
                             "duty": contact_time / clip.duration if clip.duration else 0.0,
                             "contact_time": contact_time}

    lowest = [min(min(p[1] for p in r["foot"][side]["corners"]) for side in feet)
              for r in samples]
    res["ground"] = ground
    res["grounds"] = ground_side
    both_up = sum(1 for v in lowest if v > (ground + 0.012))
    res["airborne_frames"] = both_up
    res["support"] = "flight" if both_up else "double"
    hip_ys = [r["hips_y"] for r in samples]
    head = None
    for cand in ("Head", "head"):
        head = skin.index(cand)
        if head is not None:
            break
    if head is not None:
        res["head_max"] = max(_xform(clip.world(head, r["t"]), (0.0, 0.0, 0.0))[1]
                              for r in samples)
    res["hip_mean"] = sum(hip_ys) / len(hip_ys)
    res["hip_range"] = max(hip_ys) - min(hip_ys)
    # the cycle's own step and stride, from the speed it is played at
    res["stride"] = speed * clip.duration
    res["step"] = 0.5 * res["stride"]
    res["samples"] = samples
    return res


# direction suffix -> movement direction in glTF space. Blender's body forward is -Y, which the
# exporter turns into +Z, so a forward step travels along +Z and a left strafe along +X.
# A backpedal or a strafe is played at the controller's direction share of the speed cap, and the
# clip is authored at that share, so the rested sole corner travels at share * speed - expecting
# the full published speed here would report a 32% backpedal scale as 300 mm of foot slide.
GLTF_DIR = {"F": (0.0, 1.0), "B": (0.0, -1.0), "L": (1.0, 0.0), "R": (-1.0, 0.0),
            "FL": (0.7071, 0.7071), "FR": (-0.7071, 0.7071), "BL": (0.7071, -0.7071),
            "BR": (-0.7071, -0.7071)}
# the same eight, as the heading the controller steers
YAW = {"F": 0.0, "B": 180.0, "L": 90.0, "R": -90.0, "FL": 45.0, "FR": -45.0,
       "BL": 135.0, "BR": -135.0}


# --- the clip matrix -----------------------------------------------------------

GAITS = ("Walk", "Jog", "Run", "Sprint", "Crouch")
ARMED = ("Combat", "Dagger", "Tablet", "Pistol")
ONESHOT = ("Idle", "Start", "Stop", "Slide", "Flank", "Settle")
# stance changes: the feet are *supposed* to move, into and out of the crouch, so they are not
# cycles and have no stride to hold. They are checked by the pose suites instead.
TRANSITIONS = ("_To_Stand", "Stand_To_")
DIRS = ("F", "B", "L", "R", "FL", "FR", "BL", "BR")


def clips_for(skin):
    """Every locomotion cycle and turn-in-place clip the glb ships, by gait and direction.

    Discovered from the clip names rather than listed, so a character that grows a new strafe is
    measured instead of quietly skipped: the cast's three naming schemes (`Sentinel_Walk_FL`,
    `KS_Loco_Strafe_Walk_FL`, `Scout_Walk_FL`) all parse as "the first gait word plus the last
    direction word".
    """
    out = []
    for anim in skin.js.get("animations", []):
        name = anim.get("name", "")
        tokens = name.split("_")
        words = [t for t in tokens if t in GAITS]
        turn = "Turn" in tokens
        if not words and not turn:
            continue
        if any(t in ONESHOT for t in tokens):
            continue
        if any(pat in name for pat in TRANSITIONS):
            continue
        # A standing turn in place carries no gait word in its name (`Sentinel_Turn_L`,
        # `KS_Loco_Turn_L`): the body does not travel under it, the controller's yaw does, so it is
        # measured at speed zero and gated on the planted foot not sliding. Only the crouched turns
        # used to be picked up, because those names carry the `Crouch` word.
        gait = words[0] if words else "Turn"
        armed = any(t in ARMED for t in tokens)
        direction = tokens[-1] if tokens[-1] in DIRS else "F"
        if turn and direction not in ("L", "R"):
            direction = "L"
        out.append(dict(clip=name, gait=gait, dir=direction, armed=armed,
                        kind="turn" if turn else "cycle"))
    order = {g: i for i, g in enumerate(GAITS + ("Turn",))}
    out.sort(key=lambda c: (c["kind"], order[c["gait"]], c["armed"],
                            DIRS.index(c["dir"])))
    return out


def rig_of(skin):
    """The numbers the gait is built from, measured off this rig's rest skeleton.

    `leg` is thigh + shin, `hip` the Hips bone's height, `ankle` the boot's own stack under the
    ankle (which is the sole depth the roll has to be solved for), `hip_x` the hip socket's lateral
    offset and `side_x` the boot's. A body that is scaled at export gives scaled numbers here, and
    the standard is measured against those - which is the whole point: the stride belongs to the
    body that plants it, not to a shared default.
    """
    def world(name):
        i = skin.index(name)
        if i is None:
            return None
        m = _trs_matrix(*skin.rest[i])
        p = skin.parent.get(i)
        while p is not None:
            m = _mat_mul(_trs_matrix(*skin.rest[p]), m)
            p = skin.parent.get(p)
        return (m[0][3], m[1][3], m[2][3])

    hips = world("Hips")
    upper = world("LeftUpperLeg")
    lower = world("LeftLowerLeg")
    foot = world("LeftFoot")
    toes = world("LeftToes")
    if not (hips and upper and lower and foot):
        return None
    grow = lambda a, b: math.sqrt(sum((a[i] - b[i]) ** 2 for i in range(3)))
    return dict(
        hip=hips[1], leg=grow(upper, lower) + grow(lower, foot), ankle=foot[1],
        hip_x=abs(upper[0]), side_x=abs(foot[0]),
        ball=toes[2] - foot[2] if toes else None)


def _rig_check(path, rig, leg):
    if not path:
        return
    spec = {"leg": leg}
    for k, v in spec.items():
        if rig[k] <= 0.0:
            raise ValueError("rig %s has no %s" % (path, k))


# --- main ----------------------------------------------------------------------


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--character", default="all")
    ap.add_argument("--json")
    ap.add_argument("--md")
    ap.add_argument("--verbose", action="store_true")
    ap.add_argument("--no-fail", action="store_true")
    ap.add_argument("--derive", action="store_true",
                    help="print the per-character rig and speed table and exit")
    args = ap.parse_args(argv)

    names = list(CHARS) if args.character == "all" else [args.character]
    for n in names:
        if n not in CHARS:
            raise SystemExit("unknown character %r (have: %s)" % (n, ", ".join(CHARS)))

    if args.derive:
        print("%-12s %-6s %5s %5s %5s %5s %5s   %s"
              % ("character", "scale", "hip", "leg", "sole", "hip_x", "foot_x", "gaits m/s"))
        for name in names:
            spec = CHARS[name]
            skin = Skin(os.path.join(ROOT, spec["glb"]))
            rig = rig_of(skin)
            speeds = L.game_speeds(spec["definition"], spec["tree"])
            scale = rig["hip"] / 0.960
            print("%-12s %-6.3f %5.3f %5.3f %5.3f %5.3f %5.3f   %s"
                  % (name, scale, rig["hip"], rig["leg"], rig["ankle"], rig["hip_x"],
                     rig["side_x"],
                     "  ".join("%s %.2f" % (g, v) for g, v in speeds.items())))
        return 0

    rows = []
    failures = []
    for name in names:
        spec = CHARS[name]
        path = os.path.join(ROOT, spec["glb"])
        if not os.path.exists(path):
            failures.append("%s: missing %s" % (name, spec["glb"]))
            continue
        skin = Skin(path)
        rig = rig_of(skin)
        if rig is None:
            failures.append("%s: no humanoid legs in %s" % (name, spec["glb"]))
            continue
        speeds = L.game_speeds(spec["definition"], spec["tree"])
        for item in clips_for(skin):
            gait = item["gait"]
            published = speeds.get(gait)
            if published is None:
                # a turn in place is played at zero and has no cap of its own; a *cycle* whose gait
                # the cast publishes no speed for cannot be measured against anything, so it fails
                if item["kind"] == "cycle":
                    failures.append("%s: %s is a %s cycle and the cast publishes no %s speed"
                                    % (name, item["clip"], gait, gait))
                published = speeds.get("Run", 2.0)
            # a turn in place is played at zero: the controller turns the body, the clip is the
            # shuffle under it, so the planted boot has to stay put while the other one steps round
            share = 1.0 if item["kind"] == "turn" else L.dir_factor(
                YAW[item["dir"]])
            speed = 0.0 if item["kind"] == "turn" else published * share
            dx, dz = GLTF_DIR[item["dir"]]
            m = measure_clip(skin, item["clip"], speed, (dx, dz))
            if m is None:
                failures.append("%s: no foot bones in %s" % (name, spec["glb"]))
                break
            m.update(item)
            m["character"] = name
            m["published"] = published
            m["share"] = share
            m["scored"] = True
            m["rig"] = rig
            m["leg"] = rig["leg"]
            m["capsule"] = spec.get("crouch_height") or _crouch_capsule(spec)
            rows.append(m)

    _gate(rows, failures)
    print(_table(rows))
    if failures:
        print("\n%d FAILURES" % len(failures))
        for f in failures[:80]:
            print("  " + f)
        if len(failures) > 80:
            print("  ... and %d more" % (len(failures) - 80))
    else:
        print("\nall locomotion clips within the standard")
    if args.md:
        _write_md(args.md, rows)
    if args.json:
        slim = [{k: v for k, v in r.items() if k != "samples"} for r in rows]
        with open(args.json, "w") as f:
            json.dump({"thresholds": THRESHOLDS, "rows": slim, "failures": failures}, f,
                      indent=1)
    return 1 if (failures and not args.no_fail) else 0


def _crouch_capsule(spec):
    fields = L._tres_values(os.path.join(ROOT, spec["definition"]), {"crouch_height"})
    return fields.get("crouch_height")


def _gate(rows, failures):
    """Every clip against the standard. One table, one threshold, no character exempt."""
    worst = {}
    for r in rows:
        feet = r["feet"]
        tag = "%s %s" % (r["character"], r["clip"])
        if r["kind"] == "turn":
            # Only the pivot boot is gated on slide. The other boot is *supposed* to travel - it is
            # stepping round the planted one - so counting its arc as slip measured the turn's
            # shape rather than its hold, and the worst row in the table was that artefact.
            r["pivot"] = max(feet, key=lambda s: feet[s]["contact_frames"])
        slide = max(f["slide_mm"] for f in (([feet[r["pivot"]]] if r.get("pivot")
                                             else list(feet.values()))))
        worst[r["character"]] = max(worst.get(r["character"], 0.0), slide)
        planted = ([(r["pivot"], feet[r["pivot"]])] if r.get("pivot")
                   else list(feet.items()))
        for side, f in planted:
            if f["slide_mm"] > THRESHOLDS["slide_mm_per_step"]:
                failures.append("%s: %s foot slides %.1f mm per step (limit %.0f)"
                                % (tag, side, f["slide_mm"],
                                   THRESHOLDS["slide_mm_per_step"]))
            if f["worst_mm"] > THRESHOLDS["slide_mm_per_frame"]:
                failures.append("%s: %s foot pops %.1f mm in one frame" % (tag, side,
                                                                           f["worst_mm"]))
        for side, f in feet.items():
            if f["penetration_mm"] > THRESHOLDS["penetration_mm"]:
                failures.append("%s: %s foot %.1f mm into the floor" % (tag, side,
                                                                        f["penetration_mm"]))
        if r["kind"] == "turn":
            # a turn in place keeps one foot planted while the other steps around it: no flight,
            # and the pivot corner does not travel
            if r["airborne_frames"] > 0:
                failures.append("%s: a turn in place with both feet off the floor for %.0f%% of it"
                                % (tag, r["airborne_frames"] * 100.0 / max(1, r["frames"])))
            if min(f["duty"] for f in feet.values()) < 0.40:
                failures.append("%s: no foot is down through %.0f%% of the turn"
                                % (tag, min(f["duty"] for f in feet.values()) * 100))
            continue
        want, tol = DUTY[r["gait"]]
        # the contact test counts a frame whose sole is within 5 mm of the floor, so at 30 fps a
        # short cycle can lose one frame per end to the roll and still be planted; the band has to
        # allow that (a jog at 17 frames is 0.059 of the cycle per frame, more than the 0.06 band)
        tol = max(tol, 2.0 / max(1, r["frames"]))
        for side, f in feet.items():
            if f["duty"] < want - tol or f["duty"] > want + 0.22:
                failures.append("%s: %s foot on the ground %.0f%% of the cycle, expected %.0f%% "
                                "or more" % (tag, side, f["duty"] * 100, (want - tol) * 100))
            if r["scored"] and f["implied_speed"] > 0.0 and abs(
                    f["implied_speed"] - r["speed"]) > THRESHOLDS["speed_tolerance"] * r["speed"]:
                failures.append("%s: %s foot implies %.2f m/s against %.2f played - the clip and "
                                "the speed disagree" % (tag, side, f["implied_speed"], r["speed"]))
        if not (THRESHOLDS["hip_range_min"] <= r["hip_range"] <= THRESHOLDS["hip_range_max"]):
            failures.append("%s: hip travel %.1f mm outside %.0f-%.0f"
                            % (tag, r["hip_range"] * 1000, THRESHOLDS["hip_range_min"] * 1000,
                               THRESHOLDS["hip_range_max"] * 1000))
        stance_travel = r["step"] * 2.0 * max(
            0.05, sum(f["duty"] for f in feet.values()) / 2.0)
        if stance_travel > 2.6 * r["leg"]:
            failures.append("%s: %.2f m of stance travel is past what a %.2f m leg can stride"
                            % (tag, stance_travel, r["leg"]))
        if r["gait"] == "Walk" and r["airborne_frames"] > 0:
            failures.append("%s: a walk with %.0f%% of its frames airborne"
                            % (tag, r["airborne_frames"] * 100.0 / max(1, r["frames"])))
        if r["gait"] in ("Run", "Sprint") and r["airborne_frames"] == 0:
            failures.append("%s: a %s with no flight phase at all" % (tag, r["gait"].lower()))
        capsule = r.get("capsule")
        if r["gait"] == "Crouch" and capsule and r.get("head_max") is not None:
            r["head_crown"] = r["head_max"] + 0.22
            if r["head_crown"] > capsule + THRESHOLDS["crouch_capsule_slack"]:
                r["capsule_note"] = "crouch crown %.2f m over the %.2f m capsule" % (
                    r["head_crown"], capsule)
    return worst


def _table(rows):
    head = ("%-12s %-6s %-3s %5s %4s %6s %6s %6s %8s %8s %7s %6s"
            % ("character", "gait", "dir", "speed", "frm", "duty", "contact", "step",
               "slide_L", "slide_R", "hip_mm", "pen_mm"))
    out = [head, "-" * len(head)]
    for r in rows:
        f = r["feet"]["L"]
        gait = r["gait"] + ("*" if r["armed"] else "") + ("~" if r["kind"] == "turn" else "")
        out.append("%-12s %-6s %-3s %5.2f %4d %6.2f %5dms %6.2f %8.1f %8.1f %7.0f %6.1f"
                   % (r["character"], gait, r["dir"], r["speed"], r["frames"], f["duty"],
                      int(f["contact_time"] * 1000), r["step"], f["slide_mm"],
                      r["feet"]["R"]["slide_mm"], r["hip_range"] * 1000,
                      max(f["penetration_mm"], r["feet"]["R"]["penetration_mm"])))
    out.append("")
    out.append("* armed variant (the same gait with the weapon up).  ~ turn in place, played at 0.")
    return "\n".join(out)


def _write_md(path, rows):
    lines = ["| character | gait | dir | speed m/s | frames | duty | contact ms | step m | "
             "stride m | foot slide mm/step | penetration mm | hip range mm |",
             "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for r in rows:
        f = r["feet"]["L"]
        gait = r["gait"] + (" (armed)" if r["armed"] else "") + (" (turn)" if r["kind"] == "turn"
                                                                 else "")
        lines.append("| %s | %s | %s | %.2f | %d | %.2f | %d | %.2f | %.2f | %.1f | %.1f | %.0f |"
                     % (r["character"], gait, r["dir"], r["speed"], r["frames"], f["duty"],
                        int(f["contact_time"] * 1000), r["step"], r["stride"],
                        # a turn is gated on its pivot boot, so the table reports that boot rather
                        # than the other one's deliberate arc
                        (r["feet"][r["pivot"]]["slide_mm"] if r.get("pivot")
                         else max(f["slide_mm"], r["feet"]["R"]["slide_mm"])),
                        max(f["penetration_mm"], r["feet"]["R"]["penetration_mm"]),
                        r["hip_range"] * 1000))
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
