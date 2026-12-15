"""Rig maths, pose evaluation, two-bone IK and device holds for the Neuromancer animation set.

Same conventions as `sentinel_anim_rig.py`, which this module follows deliberately so all three
runners share one pipeline: Blender armature space, +Z up, the character faces -Y, his left is +X.
Angles are degrees, matrices are 4x4 numpy arrays, and the only thing that moves the body is the
body state (the root bone never translates).

The Neuromancer has no cloth, so there is no cape simulation here. What he has instead is kit the
animation has to respect: a cyberdeck that seats on the `Deck_Dock` forearm socket or on the
`Deck_Deploy` station in front of the chest, a tablet that rides `Tablet_Holster` on the hip, and a
dagger that rides the hand's grip. The device frames below are the same numbers the Godot scene
bakes into its `BoneAttachment3D` children, so a hand posed on a grip in Blender lands on the grip
in engine.
"""

import math

import numpy as np

DEG = math.pi / 180.0
FPS = 30

UP = np.array([0.0, 0.0, 1.0])
FWD = np.array([0.0, -1.0, 0.0])
LEFT = np.array([1.0, 0.0, 0.0])


# --- small matrix helpers ----------------------------------------------------


def rx(a):
    a = a * DEG
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]], float)


def ry(a):
    a = a * DEG
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]], float)


def rz(a):
    a = a * DEG
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]], float)


def frame(x, y, z, origin):
    m = np.eye(4)
    m[:3, 0] = x
    m[:3, 1] = y
    m[:3, 2] = z
    m[:3, 3] = origin
    return m


def basis(rot, origin=(0.0, 0.0, 0.0)):
    m = np.eye(4)
    m[:3, :3] = rot
    m[:3, 3] = origin
    return m


def vec(v):
    return np.asarray(v, float)


def norm(v):
    n = float(np.linalg.norm(v))
    return v / n if n > 1e-9 else np.array([0.0, 0.0, 1.0])


def project(v, axis):
    """Component of v perpendicular to unit axis."""
    return v - axis * float(np.dot(v, axis))


def lerp(a, b, t):
    return a + (b - a) * t


def vlerp(a, b, t):
    return np.asarray(a, float) + (np.asarray(b, float) - np.asarray(a, float)) * t


def clamp(x, lo=0.0, hi=1.0):
    return lo if x < lo else hi if x > hi else x


def smooth(t):
    t = clamp(t)
    return t * t * (3.0 - 2.0 * t)


def ease(t, p=2.0):
    t = clamp(t)
    return t**p


def ease_out(t, p=2.0):
    t = clamp(t)
    return 1.0 - (1.0 - t) ** p


def bell(t):
    t = clamp(t)
    return math.sin(math.pi * t)


def quat_to_mat(w, x, y, z):
    return np.array(
        [
            [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
            [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
            [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
        ],
        float,
    )


def mat_to_quat(m):
    """Rotation matrix (3x3 or 4x4) to quaternion (w, x, y, z), Blender order."""
    r = np.asarray(m)[:3, :3]
    tr = r[0, 0] + r[1, 1] + r[2, 2]
    if tr > 0.0:
        s = math.sqrt(tr + 1.0) * 2.0
        w = 0.25 * s
        x = (r[2, 1] - r[1, 2]) / s
        y = (r[0, 2] - r[2, 0]) / s
        z = (r[1, 0] - r[0, 1]) / s
    elif r[0, 0] > r[1, 1] and r[0, 0] > r[2, 2]:
        s = math.sqrt(1.0 + r[0, 0] - r[1, 1] - r[2, 2]) * 2.0
        w = (r[2, 1] - r[1, 2]) / s
        x = 0.25 * s
        y = (r[0, 1] + r[1, 0]) / s
        z = (r[0, 2] + r[2, 0]) / s
    elif r[1, 1] > r[2, 2]:
        s = math.sqrt(1.0 + r[1, 1] - r[0, 0] - r[2, 2]) * 2.0
        w = (r[0, 2] - r[2, 0]) / s
        x = (r[0, 1] + r[1, 0]) / s
        y = 0.25 * s
        z = (r[1, 2] + r[2, 1]) / s
    else:
        s = math.sqrt(1.0 + r[2, 2] - r[0, 0] - r[1, 1]) * 2.0
        w = (r[1, 0] - r[0, 1]) / s
        x = (r[0, 2] + r[2, 0]) / s
        y = (r[1, 2] + r[2, 1]) / s
        z = 0.25 * s
    q = np.array([w, x, y, z], float)
    return q / np.linalg.norm(q)


def quat_slerp(q0, q1, t):
    d = float(np.dot(q0, q1))
    if d < 0.0:
        q1 = -q1
        d = -d
    if d > 0.9995:
        return norm4(q0 + (q1 - q0) * t)
    th = math.acos(min(d, 1.0))
    s = math.sin(th)
    return norm4(q0 * (math.sin((1.0 - t) * th) / s) + q1 * (math.sin(t * th) / s))


def norm4(q):
    n = float(np.linalg.norm(q))
    return q / n if n > 1e-9 else np.array([1.0, 0.0, 0.0, 0.0])


def frame_lerp(a, b, t):
    """Blend two world frames: linear on the origin, slerp on the rotation."""
    if t <= 0.0:
        return np.array(a, float)
    if t >= 1.0:
        return np.array(b, float)
    q = quat_slerp(mat_to_quat(a), mat_to_quat(b), t)
    m = np.eye(4)
    m[:3, :3] = quat_to_mat(*q)
    m[:3, 3] = vlerp(a[:3, 3], b[:3, 3], t)
    return m


# --- rig ---------------------------------------------------------------------


class Rig:
    """Rest transforms in Blender armature space.

    rest[name]   : 4x4 armature-space rest matrix of the bone (columns X, Y, Z, origin = head)
    parent[name]: parent bone name or None
    length[name]: bone length in metres
    """

    def __init__(self, rest, parent, length, meta=None):
        self.rest = {k: np.asarray(v, float) for k, v in rest.items()}
        self.parent = dict(parent)
        self.length = dict(length)
        self.meta = dict(meta or {})
        self._rel = {}
        self._children = {}
        for name, p in self.parent.items():
            self._children.setdefault(p, []).append(name)
        for name in self.rest:
            self._children.setdefault(name, [])

    def names(self):
        return list(self.rest)

    def rest_rel(self, name):
        """Rest of the bone relative to its parent's rest."""
        if name not in self._rel:
            p = self.parent.get(name)
            self._rel[name] = (np.linalg.inv(self.rest[p]) @ self.rest[name]) if p else self.rest[name].copy()
        return self._rel[name]

    def children(self, name):
        return self._children.get(name, [])

    def head(self, name):
        return self.rest[name][:3, 3].copy()

    def axis(self, name, i):
        return norm(self.rest[name][:3, i].copy())

    def tail(self, name):
        return self.head(name) + self.axis(name, 1) * self.length.get(name, 0.0)

    def chain(self, name):
        out = [name]
        while self.parent.get(out[-1]):
            out.append(self.parent[out[-1]])
        return out

    def subtree(self, name):
        out = [name]
        for c in self.children(name):
            out.extend(self.subtree(c))
        return out


def rig_from_bones(bones):
    """bones: list of (name, parent, matrix_local 4x4, length)."""
    rest, parent, length = {}, {}, {}
    for name, par, mat, ln in bones:
        rest[name] = mat
        parent[name] = par
        length[name] = ln
    return Rig(rest, parent, length)


def rig_from_glb(path):
    """Read the rest pose out of an exported .glb (used for offline tooling and tests)."""
    import json
    import struct

    data = open(path, "rb").read()
    off = 12
    js = None
    while off < len(data):
        clen, ctype = struct.unpack("<II", data[off : off + 8])
        if ctype == 0x4E4F534A:
            js = json.loads(data[off + 8 : off + 8 + clen])
        off += 8 + clen
    nodes = js["nodes"]
    parent_index = {}
    for i, n in enumerate(nodes):
        for c in n.get("children", []):
            parent_index[c] = i

    def local(i):
        n = nodes[i]
        if "matrix" in n:
            return np.array(n["matrix"], float).reshape(4, 4).T
        t = np.array(n.get("translation", [0, 0, 0]), float)
        q = n.get("rotation", [0, 0, 0, 1])
        s = np.array(n.get("scale", [1, 1, 1]), float)
        x, y, z, w = q
        rot = np.array(
            [
                [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
            ],
            float,
        )
        m = np.eye(4)
        m[:3, :3] = rot * s
        m[:3, 3] = t
        return m

    def glob(i):
        m = local(i)
        return (glob(parent_index[i]) @ m) if i in parent_index else m

    conv = np.eye(4)
    conv[:3, :3] = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)

    joints = set(js["skins"][0]["joints"]) if js.get("skins") else set(range(len(nodes)))
    rest, parent, length = {}, {}, {}
    name_of = {i: nodes[i].get("name", "Node%d" % i) for i in range(len(nodes))}
    bones = [i for i in range(len(nodes)) if i in joints]
    for i in bones:
        name = name_of[i]
        g = glob(i)
        rest[name] = conv @ g
        par = parent_index.get(i)
        parent[name] = name_of[par] if par in bones else None
        sockets = ("Dock", "Deploy", "Holster", "Hand_Grip", "Pauldron")
        kids = [c for c in nodes[i].get("children", [])
                if c in joints and not any(k in name_of[c] for k in sockets)]
        if kids:
            length[name] = float(np.linalg.norm(glob(kids[0])[:3, 3] - g[:3, 3]))
        else:
            length[name] = 0.04
    return Rig(rest, parent, length)


# --- pose evaluation ---------------------------------------------------------


class Poser:
    """Forward kinematics for one frame. All matrices are armature space."""

    def __init__(self, rig):
        self.rig = rig
        self.basis = {n: np.eye(4) for n in rig.names()}
        self._world = {}

    def reset(self):
        for n in self.basis:
            self.basis[n] = np.eye(4)
        self._world.clear()

    def _dirty(self, name):
        self._world.pop(name, None)
        for c in self.rig.children(name):
            self._dirty(c)

    def world(self, name):
        w = self._world.get(name)
        if w is not None:
            return w
        p = self.rig.parent.get(name)
        rel = self.rig.rest_rel(name)
        w = (self.world(p) @ rel @ self.basis[name]) if p else (rel @ self.basis[name])
        self._world[name] = w
        return w

    def head(self, name):
        return self.world(name)[:3, 3].copy()

    def set_basis(self, name, m):
        self.basis[name] = m
        self._dirty(name)

    def set_world(self, name, target):
        p = self.rig.parent.get(name)
        rel = self.rig.rest_rel(name)
        pre = (self.world(p) @ rel) if p else rel
        self.set_basis(name, np.linalg.inv(pre) @ target)

    def aim(self, name, target, twist=None):
        """Point the bone's +Y at target, keeping the twist as close to the rest (or `twist`)."""
        head = self.head(name)
        y = norm(vec(target) - head)
        if twist is None:
            twist = self.world(name)[:3, 0]
        x = project(vec(twist), y)
        if np.linalg.norm(x) < 1e-6:
            x = project(np.array([0.0, 0.0, 1.0]), y)
        x = norm(x)
        z = np.cross(x, y)
        self.set_world(name, frame(x, y, z, head))

    def bend(self, name, pitch=0.0, roll=0.0, yaw=0.0):
        """Rotate the bone in armature axes about its own head."""
        self.rotate_about_head(name, rz(yaw) @ ry(roll) @ rx(pitch))

    def rotate_about_head(self, name, rot3):
        w = self.world(name)
        out = np.eye(4)
        out[:3, :3] = rot3 @ w[:3, :3]
        out[:3, 3] = w[:3, 3]
        self.set_world(name, out)

    def bend_local(self, name, pitch=0.0, yaw=0.0, roll=0.0):
        """Rotate about the bone's own axes (X, Y along the bone, Z)."""
        rot = np.eye(4)
        rot[:3, :3] = rz(yaw) @ ry(roll) @ rx(pitch)
        self.set_basis(name, self.basis[name] @ rot)

    def translate(self, name, delta):
        w = self.world(name)
        out = w.copy()
        out[:3, 3] = w[:3, 3] + vec(delta)
        self.set_world(name, out)

    # --- two-bone IK ------------------------------------------------------

    def ik2(self, upper, lower, target, pole, twist=None, stretch_ok=False):
        """Place the lower bone's tail on `target`; the knee/elbow bends toward `pole`."""
        base = self.head(upper)
        l1 = self.rig.length.get(upper, 0.0)
        l2 = self.rig.length.get(lower, 0.0)
        t = vec(target) - base
        dist = float(np.linalg.norm(t))
        if dist < 1e-6:
            return
        maxd = l1 + l2
        mind = abs(l1 - l2) + 1e-3
        dist_c = clamp(dist, mind, maxd - 1e-4)
        d = t / dist
        a = (l1 * l1 - l2 * l2 + dist_c * dist_c) / (2.0 * dist_c)
        h = math.sqrt(max(l1 * l1 - a * a, 0.0))
        p = project(vec(pole), d)
        if np.linalg.norm(p) < 1e-6:
            p = project(np.array([0.0, -1.0, 0.0]), d)
        p = norm(p)
        joint = base + d * a + p * h
        self.aim(upper, joint, twist)
        self.aim(lower, target, None)

    def hand_frame(self, wrist, fingers, palm):
        """Hand world matrix from the finger direction and palm normal."""
        y = norm(vec(fingers))
        z = norm(vec(-vec(palm)))
        x = np.cross(y, z)
        z = np.cross(x, y)
        return frame(norm(x), y, norm(z), vec(wrist))

    def foot_frame(self, name, ankle, yaw, pitch, roll=0.0):
        """Foot world matrix: rest orientation rotated by yaw/pitch/roll, placed at ankle."""
        rest_r = self.rig.rest[name][:3, :3]
        rot = rz(yaw) @ ry(roll) @ rx(pitch) @ rest_r
        m = np.eye(4)
        m[:3, :3] = rot
        m[:3, 3] = vec(ankle)
        self.set_world(name, m)

    def wrist(self, side):
        """The forearm's real tail: where the hand bone actually starts this frame."""
        lower = "LeftLowerArm" if side == "L" else "RightLowerArm"
        return self.head(lower) + norm(self.world(lower)[:3, 1]) * self.rig.length.get(lower, 0.0)


def dump_pose(poser, rig, out):
    """Write {bone: (quat wxyz, loc xyz)} in bone-local space, ready for Blender actions."""
    for name in rig.names():
        b = poser.basis[name]
        q = mat_to_quat(b)
        loc = b[:3, 3].copy()
        out[name] = (q, loc)
    return out


# --- body driver -------------------------------------------------------------


class Foot:
    __slots__ = ("pos", "yaw", "pitch", "toe", "roll")

    def __init__(self, side, pos=None, yaw=4.0, pitch=0.0, toe=0.0, roll=0.0):
        s = 1.0 if side == "L" else -1.0
        self.pos = np.array(pos if pos is not None else (0.132 * s, 0.0, 0.23), float)
        self.yaw = yaw * s
        self.pitch = pitch
        self.toe = toe
        self.roll = roll


class Hand:
    __slots__ = ("pos", "fingers", "palm", "grip", "thumb", "elbow", "twist")

    def __init__(self, side, pos, fingers=(0, 0, -1), palm=(0, -1, 0), grip=0.35, thumb=0.3,
                 elbow=None):
        s = 1.0 if side == "L" else -1.0
        self.pos = np.array(pos, float)
        self.fingers = np.array(fingers, float)
        self.palm = np.array(palm, float)
        self.grip = grip
        self.thumb = thumb
        self.elbow = np.array(elbow if elbow is not None else (0.45 * s, 1.0, 0.05), float)


class Body:
    """Everything an animation sets, per frame, in armature space."""

    def __init__(self):
        self.hips_off = np.array([0.0, 0.0, 0.0])
        self.hips = [0.0, 0.0, 0.0]          # pitch, roll, yaw
        self.spine = [0.0, 0.0, 0.0]         # pitch, roll, yaw through Spine/Chest/UpperChest
        self.chest_extra = [0.0, 0.0, 0.0]
        self.neck = [0.0, 0.0, 0.0]
        self.head = [0.0, 0.0, 0.0]
        self.shoulders = [0.0, 0.0]          # lift L, R
        self.foot = {"L": Foot("L"), "R": Foot("R")}
        self.hand = {
            "L": Hand("L", (0.245, 0.01, 0.98), fingers=(0.1, 0.25, -1), palm=(-1, 0, 0)),
            "R": Hand("R", (-0.245, 0.01, 0.98), fingers=(-0.1, 0.25, -1), palm=(1, 0, 0)),
        }
        # devices: deck travels dock -> station, hands engage its grips, right hand taps
        self.deck_pos = 0.0
        self.deck_hl = 0.0
        self.deck_hr = 0.0
        self.deck_tap = 0.0
        self.deck_tap_dx = 0.0
        self.deck_tap_dy = 0.0
        # tablet rides the hip holster (0) to the left hand (1)
        self.tablet_blend = 0.0
        # cloak shell rigidity, drives the render of his plates only
        self.shimmer = 0.0


SPINE_WEIGHTS = (0.34, 0.36, 0.30)


def clamp_reach(poser, rig, upper, lower, target, margin=0.985):
    """Pull a limb target onto the reachable sphere so the joint never locks dead straight."""
    reach = (rig.length.get(upper, 0.0) + rig.length.get(lower, 0.0)) * margin
    root = poser.head(upper)
    d = np.asarray(target, float) - root
    dist = float(np.linalg.norm(d))
    if dist <= reach or dist < 1e-6:
        return target
    return root + d * (reach / dist)


def apply_body(poser, rig, body):
    """Turn a Body into bone transforms."""
    poser.reset()

    hips_name = "Hips"
    hr = rz(body.hips[2]) @ ry(body.hips[1]) @ rx(body.hips[0])
    w = np.eye(4)
    w[:3, :3] = hr @ rig.rest[hips_name][:3, :3]
    w[:3, 3] = rig.rest[hips_name][:3, 3] + vec(body.hips_off)
    poser.set_world(hips_name, w)

    for i, name in enumerate(("Spine", "Chest", "UpperChest")):
        p, r, y = body.spine
        cp, cr, cy = body.chest_extra
        wt = SPINE_WEIGHTS[i]
        extra = (cp, cr, cy) if i == 2 else (0.0, 0.0, 0.0)
        poser.rotate_about_head(name, rx(p * wt + extra[0]) @ ry(r * wt + extra[1]) @ rz(y * wt + extra[2]))

    for name, lift in (("LeftShoulder", body.shoulders[0]), ("RightShoulder", body.shoulders[1])):
        if abs(lift) > 1e-6:
            s = 1.0 if name.startswith("Left") else -1.0
            poser.rotate_about_head(name, rz(-lift * 2.2 * s) @ rx(0.0))

    for side in ("L", "R"):
        s = 1.0 if side == "L" else -1.0
        pre = "Left" if s > 0 else "Right"
        upper, lower = pre + "UpperLeg", pre + "LowerLeg"
        f = body.foot[side]
        pole = np.array([0.28 * s, -1.0, 0.0])
        poser.ik2(upper, lower, clamp_reach(poser, rig, upper, lower, f.pos, 0.99), pole,
                  twist=rig.axis(upper, 0))
        ankle = poser.head(lower) + norm(poser.world(lower)[:3, 1]) * rig.length.get(lower, 0.0)
        poser.foot_frame(pre + "Foot", ankle, f.yaw + body.hips[2] * 0.35, f.pitch, f.roll)
        if abs(f.toe) > 1e-6:
            poser.bend(pre + "Toes", pitch=f.toe)

    for side in ("L", "R"):
        s = 1.0 if side == "L" else -1.0
        pre = "Left" if s > 0 else "Right"
        upper, lower, hand_b = pre + "UpperArm", pre + "LowerArm", pre + "Hand"
        h = body.hand[side]
        poser.ik2(upper, lower, clamp_reach(poser, rig, upper, lower, h.pos, 0.985), h.elbow,
                  twist=rig.axis(upper, 0))
        poser.set_world(hand_b, poser.hand_frame(poser.wrist(side), h.fingers, h.palm))
        curl_fingers(poser, side, h.grip, h.thumb)

    poser.rotate_about_head("Neck", rx(body.neck[0]) @ ry(body.neck[1]) @ rz(body.neck[2]))
    poser.rotate_about_head("Head", rx(body.head[0]) @ ry(body.head[1]) @ rz(body.head[2]))
    return poser


FINGER_BONES = ("Index", "Middle", "Ring", "Little")
CURL = {"Proximal": -62.0, "Intermediate": -78.0, "Distal": -46.0}


def curl_fingers(poser, side, amount, thumb=0.3, curl=None):
    pre = "Left" if side == "L" else "Right"
    curl = curl or CURL
    for finger in FINGER_BONES:
        for seg, ang in curl.items():
            name = "%s%s%s" % (pre, finger, seg)
            if name in poser.rig.rest:
                poser.bend_local(name, pitch=ang * amount)
    if any("%sThumb%s" % (pre, s) in poser.rig.rest for s in ("Metacarpal", "Proximal", "Distal")):
        poser.bend_local("%sThumbMetacarpal" % pre, pitch=-40.0 * thumb, yaw=18.0 * thumb)
        poser.bend_local("%sThumbProximal" % pre, pitch=-38.0 * thumb)
        poser.bend_local("%sThumbDistal" % pre, pitch=-30.0 * thumb)


# --- devices -----------------------------------------------------------------
#
# Prop frames, all in armature rest space, all measured off the modelled props:
#   deck   origin at the base's bottom centre, +X across its width (0.330), +Y out of its front
#          edge (0.255 deep), +Z out of the screens (0.042 base thick)
#   tablet origin at the slab's centre, +X across (0.318), +Y 0.232 deep, +Z out of the screen
#   dagger origin at the guard, +Y back along the hilt, -Y is the blade, +Z is the edge width
#
DECK_W, DECK_D, DECK_T = 0.330, 0.255, 0.042
DECK_GRIP = {"L": np.array([0.151, 0.0, 0.021]), "R": np.array([-0.151, 0.0, 0.021])}
# key field on the base, in front of the lid hinge: where the tapping hand lands
DECK_KEY = np.array([0.012, 0.092, 0.046])

# Station: the deck hovering in front of the chest, screen tilted back toward his face.
STATION_TILT = 44.0
STATION_OFFSET = np.array([0.0, -0.105, 0.075])


def _station_world(rig):
    """Rest-space frame of the deployed deck: on Deck_Deploy, screen up and back to the face."""
    bone = "Deck_Deploy"
    origin = rig.head(bone) + STATION_OFFSET
    # The deck's lid hinges on its +Y edge and opens back over +Y, so the operator stands on the +Y
    # side: +Y points up and back toward his chest, and the screens (+Z) catch his eye line.
    z = norm(np.array([0.0, math.sin(STATION_TILT * DEG), math.cos(STATION_TILT * DEG)]))
    x = norm(project(np.array([1.0, 0.0, 0.0]), z))
    y = np.cross(z, x)
    return frame(x, y, z, origin)


def _dock_world(rig):
    """Rest-space frame of the deck clamped to the forearm cradle, screen out of the arm."""
    bone = "Deck_Dock"
    origin = rig.head(bone) + np.array([0.0, -0.005, 0.024])
    z = np.array([0.0, 0.0, 1.0])          # screen faces up the dock's own axis
    x = np.array([0.0, 1.0, 0.0])
    y = np.cross(z, x)
    return frame(x, y, z, origin)


def _tablet_holster_world(rig):
    """Rest-space frame of the tablet seated in the hip holster, screen out of the right hip."""
    bone = "Tablet_Holster"
    origin = rig.head(bone) + np.array([-0.004, -0.012, 0.0])
    z = norm(np.array([-1.0, 0.18, 0.0]))
    x = norm(project(np.array([0.0, 0.0, 1.0]), z))
    y = np.cross(z, x)
    return frame(x, y, z, origin)


def deck_rel(rig):
    """Deck frame as a child transform of its two sockets (the numbers Godot bakes)."""
    return (np.linalg.inv(rig.rest["Deck_Dock"]) @ _dock_world(rig),
            np.linalg.inv(rig.rest["Deck_Deploy"]) @ _station_world(rig))


def tablet_rel(rig):
    """Tablet frame as a child transform of its two mounts."""
    return (np.linalg.inv(rig.rest["Tablet_Holster"]) @ _tablet_holster_world(rig),
            tablet_grip("L"))


def deck_world(poser, rig, blend):
    """Where the deck is this frame: dock (0) to station (1)."""
    dock_rel, station_rel = deck_rel(rig)
    dock = poser.world("Deck_Dock") @ dock_rel
    station = poser.world("Deck_Deploy") @ station_rel
    return frame_lerp(dock, station, blend)


# Tablet grip in hand-bone space: the slab lies across the palm, screen out of it, long axis along
# the knuckles. The hand is posed from the slab (tablet_hand), so this is the only number needed.
TABLET_ROT = np.array([[1.0, 0.0, 0.0], [0.0, -1.0, 0.0], [0.0, 0.0, 1.0]])
TABLET_POS = np.array([0.0, -0.022, 0.024])


def tablet_grip(side="L"):
    m = np.eye(4)
    m[:3, :3] = TABLET_ROT
    p = TABLET_POS.copy()
    if side == "R":
        p[0] = -p[0]
    m[:3, 3] = p
    return m


def tablet_hand(st, centre, screen, along, side="L", grip=0.68, thumb=0.42):
    """Pose a hand so the tablet's centre sits at `centre` with its screen along `screen`."""
    z_s = norm(vec(screen))
    x_s = project(vec(along), z_s)
    if np.linalg.norm(x_s) < 1e-6:
        x_s = project(np.array([0.0, 0.0, 1.0]), z_s)
    x_s = norm(x_s)
    y_s = np.cross(z_s, x_s)
    tab_rot = np.column_stack([x_s, y_s, z_s])
    hand_rot = tab_rot @ TABLET_ROT.T
    wrist = np.array(centre, float) - hand_rot @ TABLET_POS
    pre = "hl" if side == "L" else "hr"
    st[pre + "x"], st[pre + "y"], st[pre + "z"] = wrist
    st[pre + "fx"], st[pre + "fy"], st[pre + "fz"] = hand_rot[:, 1]
    st[pre + "px"], st[pre + "py"], st[pre + "pz"] = -hand_rot[:, 2]
    st[pre + "g"] = grip
    st[pre + "t"] = thumb
    return st


def tablet_world(poser, rig, blend):
    """Where the tablet is this frame: hip holster (0) to the off hand (1)."""
    holster_rel, hand_rel = tablet_rel(rig)
    holster = poser.world("Tablet_Holster") @ holster_rel
    held = poser.world("LeftHand") @ hand_rel
    return frame_lerp(holster, held, blend)


# Dagger grip in hand-bone space: blade out of the index side of the fist, edge up, like the
# sword's grip but rotated so a raked revolver hilt sits in the palm.
DAGGER_ROT = np.array([[0.0, -1.0, 0.0], [0.0, 0.0, -1.0], [1.0, 0.0, 0.0]])
DAGGER_POS = np.array([0.0, 0.055, 0.020])


def dagger_grip(side="R"):
    m = np.eye(4)
    m[:3, :3] = DAGGER_ROT
    p = DAGGER_POS.copy()
    if side == "L":
        p[0] = -p[0]
    m[:3, 3] = p
    return m


# The modelled hip scabbard sits on the Hips bone, angled down the right hip. These are its
# rest-space numbers, so a stow clip can pose the hand into it exactly.
SHEATH_ROT = rz(4.0) @ rx(-7.0)
SHEATH_GRIP = np.array([-0.204, 0.030, 0.958])
SHEATH_BLADE = norm(SHEATH_ROT @ np.array([0.0, 0.0, -1.0]))
SHEATH_EDGE = norm(project(np.array([0.0, -1.0, 0.0]), SHEATH_BLADE))


def sheath_hand(st, grip=0.9):
    """Pose the right hand so the dagger slides into its hip scabbard."""
    return dagger_hand(st, SHEATH_GRIP, SHEATH_BLADE, SHEATH_EDGE, grip=grip, thumb=0.62)


def dagger_world(poser, side="R"):
    pre = "Left" if side == "L" else "Right"
    return poser.world(pre + "Hand") @ dagger_grip(side)


def dagger_hand(st, grip_point, blade, edge, side="R", grip=0.95, thumb=0.7):
    """Pose a hand so the dagger's grip sits at `grip_point` with the blade along `blade`."""
    y_s = norm(vec(blade))
    z_s = project(vec(edge), y_s)
    if np.linalg.norm(z_s) < 1e-6:
        z_s = project(np.array([0.0, 0.0, 1.0]), y_s)
    z_s = norm(z_s)
    x_s = np.cross(y_s, z_s)
    dagger_rot = np.column_stack([x_s, y_s, z_s])
    hand_rot = dagger_rot @ DAGGER_ROT.T
    wrist = np.array(grip_point, float) - hand_rot @ DAGGER_POS
    pre = "hl" if side == "L" else "hr"
    st[pre + "x"], st[pre + "y"], st[pre + "z"] = wrist
    st[pre + "fx"], st[pre + "fy"], st[pre + "fz"] = hand_rot[:, 1]
    st[pre + "px"], st[pre + "py"], st[pre + "pz"] = -hand_rot[:, 2]
    st[pre + "g"] = grip
    st[pre + "t"] = thumb
    return st


# --- device holds -------------------------------------------------------------


def _blend_hand(poser, rig, side, goal, amount, grip, thumb):
    """Pull a hand onto a device grip: blend the IK target and the hand orientation."""
    if amount <= 1e-4:
        return
    pre = "Left" if side == "L" else "Right"
    upper, lower, hand_b = pre + "UpperArm", pre + "LowerArm", pre + "Hand"
    wrist = vlerp(poser.wrist(side), goal[:3, 3], amount)
    pole = vec(np.array([0.55 if side == "L" else -0.55, 0.75, -0.35]))
    poser.ik2(upper, lower, clamp_reach(poser, rig, upper, lower, wrist, 0.985), pole,
              twist=rig.axis(upper, 0))
    target = np.array(goal, float)
    target[:3, 3] = poser.wrist(side)
    if amount < 1.0:
        now = poser.world(hand_b).copy()
        now[:3, 3] = target[:3, 3]
        q = quat_slerp(mat_to_quat(now), mat_to_quat(target), amount)
        out = np.eye(4)
        out[:3, :3] = quat_to_mat(*q)
        out[:3, 3] = target[:3, 3]
        target = out
    poser.set_world(hand_b, target)
    curl_fingers(poser, side, grip, thumb)


def hand_on_deck(frame, side, back=0.070, out=0.012):
    """Hand world frame that grips the deck's bar on his own side, palms facing each other."""
    bars = [(sign, (frame @ np.append(DECK_GRIP[sign], 1.0))[:3]) for sign in ("L", "R")]
    left_bar = max(bars, key=lambda b: b[1][0])
    sign, grip = left_bar if side == "L" else min(bars, key=lambda b: b[1][0])
    inward = 1.0 if DECK_GRIP[sign][0] < 0.0 else -1.0      # toward the deck's own centre line
    y = norm(frame[:3, 1] + frame[:3, 2] * 0.14)            # fingers along the deck's front edge
    palm = norm(frame[:3, 0] * inward + frame[:3, 2] * 0.10)
    z = norm(-palm)
    x = np.cross(y, z)
    z = np.cross(x, y)
    m = np.eye(4)
    m[:3, :3] = np.column_stack([norm(x), y, norm(z)])
    m[:3, 3] = grip - y * back - palm * out
    return m


def tap_frame(frame, dx=0.0, dy=0.0):
    """Hand world frame for the tapping hand on the deck's key field."""
    key = (frame @ np.append(DECK_KEY + np.array([dx, dy, 0.0]), 1.0))[:3]
    y = norm(-(frame[:3, 2] * 0.9 - frame[:3, 1] * 0.45))      # fingers down onto the keys
    palm = norm(frame[:3, 1] + frame[:3, 2] * 0.75)            # palm faces the chest
    z = norm(-palm)
    x = np.cross(y, z)
    z = np.cross(x, y)
    m = np.eye(4)
    m[:3, :3] = np.column_stack([norm(x), y, norm(z)])
    m[:3, 3] = key - y * 0.078
    return m


def solve_devices(poser, rig, body):
    """Second pass: put the hands where the deck actually is this frame."""
    frame = deck_world(poser, rig, body.deck_pos)
    if body.deck_hl > 1e-4:
        _blend_hand(poser, rig, "L", hand_on_deck(frame, "L"), body.deck_hl, 0.92, 0.75)
    if body.deck_hr > 1e-4:
        # the right hand either holds its bar or comes off the deck to tap the key field
        goal = frame_lerp(hand_on_deck(frame, "R"),
                          tap_frame(frame, body.deck_tap_dx, body.deck_tap_dy),
                          clamp(body.deck_tap))
        _blend_hand(poser, rig, "R", goal, body.deck_hr, 0.72 if body.deck_tap > 0.5 else 0.92,
                    0.6)
    return poser


def device_frames(poser, rig, body):
    """Everything the renderer needs to draw the kit against the pose."""
    out = {"deck": deck_world(poser, rig, body.deck_pos)}
    out["tablet"] = tablet_world(poser, rig, body.tablet_blend)
    out["dagger_hand"] = dagger_world(poser, "R")
    return out
