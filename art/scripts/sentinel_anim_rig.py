"""Rig maths, pose evaluation, two-bone IK and cape simulation for the Sentinel animation set.

Everything here works in Blender armature space: +Z up, the character faces -Y, its left is +X.
Rotations are metres and degrees; matrices are 4x4 numpy arrays.

The same module runs inside Blender (where the rig is read straight off the armature) and in a
plain Python session (where the rest pose is read from the exported .glb), so the catalogue can be
unit-tested without opening Blender.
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
    import struct
    import json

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
        # length: distance to the first bone child along the first child
        kids = [c for c in nodes[i].get("children", []) if c in joints]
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

    def move_with_parent(self, name, new_parent_world, old_parent_world):
        """Keep a joint's world orientation while its parent is repositioned (used for hips)."""
        self.set_world(name, new_parent_world @ np.linalg.inv(old_parent_world) @ self.world(name))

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
        """Rotate the bone in armature axes about its own head (pitch about +X, roll about +Y, yaw about +Z)."""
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
    """One authored hand: a wrist target, an orientation, and how hard it closes.

    `grasp` is the weapon grip: when it is above zero the hand closes on the hilt the pose is
    carrying instead of on the authored finger curl, and `station` moves the fist along that
    hilt (0 = the dominant hand's `Grip`, -0.148 m = the rear hand at `Grip_Support`, +0.432 m =
    the half-sword grip on the blade).
    """

    __slots__ = ("pos", "fingers", "palm", "grip", "thumb", "elbow", "twist", "grasp", "station")

    def __init__(self, side, pos, fingers=(0, 0, -1), palm=(0, -1, 0), grip=0.35, thumb=0.3,
                 elbow=None, grasp=0.0, station=None):
        s = 1.0 if side == "L" else -1.0
        self.pos = np.array(pos, float)
        self.fingers = np.array(fingers, float)
        self.palm = np.array(palm, float)
        self.grip = grip
        self.thumb = thumb
        self.elbow = np.array(elbow if elbow is not None else (0.45 * s, 1.0, 0.05), float)
        self.grasp = grasp
        self.station = station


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
        self.hilt = None                    # the weapon's hilt frame once the hand closes on it
        self.cape_wind = np.array([0.0, 0.0, 0.0])
        self.cape_stiff = 0.0
        self.cape_lift = 0.0

    def mirror_hands(self):
        for h in self.hand.values():
            h.pos = np.array([-h.pos[0], h.pos[1], h.pos[2]])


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

    # hips: rotate about the rest hips head, then offset
    hips_name = "Hips"
    hr = rz(body.hips[2]) @ ry(body.hips[1]) @ rx(body.hips[0])
    w = np.eye(4)
    w[:3, :3] = hr @ rig.rest[hips_name][:3, :3]
    w[:3, 3] = rig.rest[hips_name][:3, 3] + vec(body.hips_off)
    poser.set_world(hips_name, w)

    # spine chain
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

    # legs
    for side in ("L", "R"):
        s = 1.0 if side == "L" else -1.0
        upper, lower, foot_b, toes = ("%sUpperLeg" % ("Left" if s > 0 else "Right"),
                                      "%sLowerLeg" % ("Left" if s > 0 else "Right"),
                                      "%sFoot" % ("Left" if s > 0 else "Right"),
                                      "%sToes" % ("Left" if s > 0 else "Right"))
        f = body.foot[side]
        pole = np.array([0.28 * s, -1.0, 0.0])
        poser.ik2(upper, lower, clamp_reach(poser, rig, upper, lower, f.pos, 0.99), pole,
                  twist=rig.axis(upper, 0))
        # the ankle follows the shin's real tail so an over-long stride never detaches the foot
        ankle = poser.head(lower) + norm(poser.world(lower)[:3, 1]) * rig.length.get(lower, 0.0)
        poser.foot_frame(foot_b, ankle, f.yaw, f.pitch, f.roll)
        if abs(f.toe) > 1e-6:
            poser.bend(toes, pitch=f.toe)

    # arms: the dominant hand first, because a weapon's second hand is placed off the hilt the
    # first one is already holding
    for side in ("R", "L"):
        s = 1.0 if side == "L" else -1.0
        upper, lower, hand_b = ("%sUpperArm" % ("Left" if s > 0 else "Right"),
                                "%sLowerArm" % ("Left" if s > 0 else "Right"),
                                "%sHand" % ("Left" if s > 0 else "Right"))
        h = body.hand[side]
        target = h.pos
        hand_world = None
        if h.grasp > 0.0 and h.station is not None and body.hilt is not None:
            # this hand is the second on a weapon: solve it onto the hilt at its own station
            from grip_solve import hand_frame_from_hilt, hilt_in_hand

            hilt = body.hilt.copy()
            hilt[:3, 3] = hilt[:3, 3] + hilt[:3, 2] * float(h.station)
            hand_world = hand_frame_from_hilt(hilt, side)
            target = hand_world[:3, 3]
        poser.ik2(upper, lower, clamp_reach(poser, rig, upper, lower, target, 0.985), h.elbow,
                  twist=rig.axis(upper, 0))
        # the wrist follows the forearm's real tail so an over-reach never detaches the hand
        wrist = poser.head(lower) + norm(poser.world(lower)[:3, 1]) * rig.length.get(lower, 0.0)
        if hand_world is not None:
            hand_world = hand_world.copy()
            hand_world[:3, 3] = wrist
        poser.set_world(hand_b, hand_world if hand_world is not None
                        else poser.hand_frame(wrist, h.fingers, h.palm))
        if side == "R" and h.grasp > 0.0:
            from grip_solve import grasp, hilt_in_hand

            body.hilt = poser.world(hand_b) @ hilt_in_hand("R")
            grasp(poser, rig, "R", body.hilt, wrap=min(h.grasp, 1.0), thumb_wrap=h.thumb)
        elif h.grasp > 0.0 and body.hilt is not None:
            from grip_solve import grasp, section_at_station

            hilt = body.hilt.copy()
            hilt[:3, 3] = hilt[:3, 3] + hilt[:3, 2] * float(h.station or 0.0)
            # the rear hand may be on the blade (half-sword), so it closes on that section
            grasp(poser, rig, "L", hilt, wrap=min(h.grasp, 1.0), thumb_wrap=h.thumb,
                  section=section_at_station(h.station))
        else:
            curl_fingers(poser, side, h.grip, h.thumb)

    # neck and head ride on the chest
    poser.rotate_about_head("Neck", rx(body.neck[0]) @ ry(body.neck[1]) @ rz(body.neck[2]))
    poser.rotate_about_head("Head", rx(body.head[0]) @ ry(body.head[1]) @ rz(body.head[2]))
    return poser


FINGER_BONES = ("Index", "Middle", "Ring", "Little")
CURL = {"Proximal": -62.0, "Intermediate": -78.0, "Distal": -46.0}


def curl_fingers(poser, side, amount, thumb=0.3):
    pre = "Left" if side == "L" else "Right"
    for finger in FINGER_BONES:
        for seg, ang in CURL.items():
            name = "%s%s%s" % (pre, finger, seg)
            if name in poser.rig.rest:
                poser.bend_local(name, pitch=ang * amount)
    if any("%sThumb%s" % (pre, s) in poser.rig.rest for s in ("Metacarpal", "Proximal", "Distal")):
        poser.bend_local("%sThumbMetacarpal" % pre, pitch=-40.0 * thumb, yaw=18.0 * thumb)
        poser.bend_local("%sThumbProximal" % pre, pitch=-38.0 * thumb)
        poser.bend_local("%sThumbDistal" % pre, pitch=-30.0 * thumb)


# --- sword frames ------------------------------------------------------------

# The sword's rig-space axes: +Y points at the tip, +X is the blade thickness, +Z is the edge
# width, and the knuckle bow sits on -Z. The grip contract itself (where the hilt sits in the
# hand, and how the fingers close on it) lives in `grip_solve`, so the animation, the render
# bridge and Godot's BoneAttachment3D all read the same numbers.


def grip_transform(side="R", marker="Grip"):
    """The sword root in hand-bone space, for the render bridge and Godot's BoneAttachment3D."""
    from grip_solve import sword_in_hand

    return sword_in_hand(side, marker)


def sword_frame(hand_world, side="R"):
    return hand_world @ grip_transform(side)


# Sheathed sword: hilt above the right shoulder, blade raked down across the back and outside the
# mantle. A back scabbard cannot be drawn on a blade longer than the arm -- that is why period
# fighters wore the sword on the hip (docs/animation-references/sword-grip.md, S19-S21) -- but
# Sentinel has no scabbard mesh in the reference and the cape owns the hip line, so the back mount
# is kept as the design call and the draw is authored as an over-the-shoulder pull.
SHEATH_GRIP = np.array([-0.175, 0.345, 1.585])
SHEATH_BLADE = norm(np.array([0.520, 0.050, -0.850]))
SHEATH_FLAT = norm(project(np.array([1.0, 0.0, 0.0]), SHEATH_BLADE))
SHEATH_EDGE = norm(np.cross(SHEATH_FLAT, SHEATH_BLADE))

# The sword model is authored with its blade along local +Z (width on X, flat on Y);
# grip_transform and the sheathed placement above use a +Y blade axis, so the two
# are bridged by this -90 degree turn about X (the same one glTF applies going Y-up).
SWORD_AXIS_FIX = np.array(
    [[1.0, 0.0, 0.0, 0.0], [0.0, 0.0, 1.0, 0.0], [0.0, -1.0, 0.0, 0.0], [0.0, 0.0, 0.0, 1.0]]
)


def sheathed_frame():
    """The sheathed sword's rig-space frame, placing the sword's `Sheathe` marker on the throat."""
    from grip_solve import MARKERS, marker_frame

    y_s = SHEATH_BLADE
    z_s = project(SHEATH_EDGE, y_s)
    x_s = np.cross(y_s, norm(z_s))
    sword = frame(norm(x_s), y_s, norm(z_s), (0.0, 0.0, 0.0))
    # Sheathe the blade so the scabbard's throat sits where the blade leaves the hip mount.
    throat = SHEATH_GRIP - y_s * 0.02
    return frame(norm(x_s), y_s, norm(z_s), throat) @ np.linalg.inv(marker_frame("Sheathe"))


def hand_from_sword(grip_point, blade, edge):
    """Hand world matrix that closes on a hilt at `grip_point` with the blade and edge given."""
    from grip_solve import hand_frame_from_hilt, hilt_frame

    return hand_frame_from_hilt(hilt_frame(grip_point, blade, edge), "R")


# --- cape simulation ---------------------------------------------------------

CAPE_CHAINS = (
    ("Cape_L_01", "Cape_L_02", "Cape_L_03", "Cape_L_04"),
    ("Cape_R_01", "Cape_R_02", "Cape_R_03", "Cape_R_04"),
    ("Cape_OuterL_01", "Cape_OuterL_02", "Cape_OuterL_03", "Cape_OuterL_04"),
    ("Cape_OuterR_01", "Cape_OuterR_02", "Cape_OuterR_03", "Cape_OuterR_04"),
)


class CapeSim:
    """Particle-chain cloth over the four cape chains, solved with Verlet + distance constraints."""

    def __init__(self, rig):
        self.rig = rig
        self.chains = [c for c in CAPE_CHAINS if all(b in rig.rest for b in c)]
        self.lens = []
        self.pos = {}
        self.prev = {}
        for chain in self.chains:
            ls = []
            for i in range(len(chain) - 1):
                ls.append(float(np.linalg.norm(rig.head(chain[i + 1]) - rig.head(chain[i]))))
            ls.append(float(rig.length[chain[-1]]))
            self.lens.append(ls)
            nodes = [rig.head(chain[0])]
            for i in range(len(chain) - 1):
                nodes.append(rig.head(chain[i + 1]))
            nodes.append(rig.head(chain[-1]) + rig.axis(chain[-1], 1) * ls[-1])
            self.pos[chain[0]] = [n.copy() for n in nodes]
            self.prev[chain[0]] = [n.copy() for n in nodes]

    def reset(self, poser):
        for ci, chain in enumerate(self.chains):
            root = poser.head(chain[0])
            nodes = [root.copy()]
            for i, ln in enumerate(self.lens[ci]):
                d = norm(self.rig.axis(chain[min(i, len(chain) - 1)], 1))
                nodes.append(nodes[-1] + d * ln)
            self.pos[chain[0]] = nodes
            self.prev[chain[0]] = [n.copy() for n in nodes]

    def sword_capsules(self, poser, body):
        """The sword as a capsule the cloth has to lie over, in the hand or on the hip.

        Without this the cape is simulated through a metre of steel: the blade passes silently
        through the mantle in every swing, which is exactly the sort of thing that reads as a
        game rather than a place.
        """
        from grip_solve import MARKERS

        if body.hilt is not None:
            sword = poser.world("RightHand") @ grip_transform("R")
        else:
            sword = poser.world("Hips") @ np.linalg.inv(self.rig.rest["Hips"]) @ sheathed_frame()
        base = (sword @ np.array([0.0, MARKERS["Grip"], 0.0, 1.0]))[:3]
        tip = (sword @ np.array([0.0, MARKERS["Tip"], 0.0, 1.0]))[:3]
        hand = base + (tip - base) * 0.0
        # The cloth's own chords are a quarter of a metre apart, so the collider has to stand off
        # further than the clearance the validator asks for, or a straight chord between two
        # correctly pushed particles still cuts inside the blade.
        return [(hand, base + (tip - base) * 0.18, 0.085), (base + (tip - base) * 0.18, tip, 0.070)]

    def step(self, poser, body, dt=1.0 / FPS, warm=False):
        """Verlet with distance constraints. Inertia comes from the chest's acceleration, so the
        cloth lags the body instead of being kicked by its velocity."""
        self.obstacles = self.sword_capsules(poser, body)
        g = np.array([0.0, 0.0, -9.81])
        wind = vec(body.cape_wind)
        damp = 0.92
        for ci, chain in enumerate(self.chains):
            key = chain[0]
            nodes = self.pos[key]
            prev = self.prev[key]
            root = poser.head(chain[0])
            rk = key + "_root"
            if rk not in self.prev:
                self.prev[rk] = root.copy()
                self.prev[rk + "_v"] = np.zeros(3)
            root_vel = (root - self.prev[rk]) / dt
            root_acc = (root_vel - self.prev[rk + "_v"]) / dt
            self.prev[rk] = root.copy()
            self.prev[rk + "_v"] = root_vel
            nodes[0] = root.copy()
            prev[0] = root.copy()
            acc = g + wind - np.clip(root_acc, -60.0, 60.0) * 0.35
            for i in range(1, len(nodes)):
                v = (nodes[i] - prev[i]) * damp
                new = nodes[i] + v + acc * dt * dt
                prev[i] = nodes[i].copy()
                nodes[i] = new
            # pulls: keep segment lengths, and keep the hem off the floor
            for _ in range(6):
                for i in range(len(nodes) - 1):
                    d = nodes[i + 1] - nodes[i]
                    ln = float(np.linalg.norm(d))
                    target = self.lens[ci][i]
                    if ln > 1e-6:
                        corr = d * ((ln - target) / ln) * 0.5
                        if i > 0:
                            nodes[i] += corr * 0.6
                        nodes[i + 1] -= corr
                for i in range(1, len(nodes)):
                    if nodes[i][2] < 0.04:
                        nodes[i][2] = 0.04
            for i in range(1, len(nodes)):
                nodes[i] = self._collide(nodes[i], 0.0)
        if not warm:
            self._apply(poser)

    def _collide(self, p, stiffness):
        # torso / pack volume, then the sheathed sword and the head
        chest = np.array([0.0, 0.0, 1.42])
        hips = np.array([0.0, 0.0, 0.98])
        axis = norm(chest - hips)
        rel = p - hips
        t = clamp(float(np.dot(rel, axis)), 0.0, float(np.linalg.norm(chest - hips)))
        closest = hips + axis * t
        radius = 0.235 if t < 0.28 else 0.26
        off = p - closest
        d = float(np.linalg.norm(off))
        if d < radius and d > 1e-6:
            p = closest + off * (radius / d)
        head_c = np.array([0.0, 0.02, 1.79])
        off = p - head_c
        d = float(np.linalg.norm(off))
        if d < 0.30 and d > 1e-6:
            p = head_c + off * (0.30 / d)
        for a, b, r in getattr(self, "obstacles", ()):
            ab = b - a
            t = clamp(float(np.dot(p - a, ab)) / max(float(np.dot(ab, ab)), 1e-9), 0.0, 1.0)
            closest = a + ab * t
            off = p - closest
            d = float(np.linalg.norm(off))
            if d < r and d > 1e-6:
                p = closest + off * (r / d)
        return p

    def _apply(self, poser):
        for ci, chain in enumerate(self.chains):
            nodes = self.pos[chain[0]]
            for i, bone in enumerate(chain):
                poser.aim(bone, nodes[i + 1], twist=self.rig.axis(bone, 0))
