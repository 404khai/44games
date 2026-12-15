"""Rig maths for the WARDEN enemy animation set: weapon-driven hands, torso-carried guns.

Same conventions as Sentinel's set (see `sentinel_anim_rig`): everything works in Blender armature
space, +Z up, the character faces -Y, its left is +X, units are metres and degrees.

The WARDEN cast holds a rifle, a heavy gun or a marksman rifle in both hands, so unlike Sentinel the
arms are not posed by hand: a clip says where the *weapon* sits in chest space and where it points,
and both hands are solved off the weapon's own grip sockets (`Grip`, `Grip_Support`, `Mag_Socket`).
That is what keeps the gun in the fist through every clip, including the reload, where the left hand
follows the magazine out of the well and back in.

Sockets come from the weapon .glb markers (see `art/scripts/enemies/en_weapons.py`): the weapon's
local frame is origin at `Grip`, bore along -Y, up +Z.
"""

import math

import numpy as np

from sentinel_anim_rig import (  # noqa: F401  (re-exported for the catalogue and the builds)
    DEG,
    FPS,
    Body,
    Foot,
    clamp,
    clamp_reach,
    curl_fingers,
    ease,
    ease_out,
    frame,
    lerp,
    mat_to_quat,
    norm,
    project,
    quat_to_mat,
    rx,
    ry,
    rz,
    smooth,
    vec,
    vlerp,
)
from sentinel_anim_rig import Poser  # noqa: F401

# --- weapon sockets -----------------------------------------------------------

# Hand frames in weapon space. A hand's bone frame is X = Y x Z, Y along the fingers, Z out of the
# back of the hand (so the palm normal is -Z). Each socket below is the weapon frame expressed in
# the hand's coordinates: `weapon = hand @ inv(socket)`.
#
#   Grip (right)     fist wraps the pistol grip: fingers point at the muzzle, palm to the body's left
#   Grip_Support(L)  support hand under the fore-end: fingers point forward, palm up
#   Mag_Socket (L)   hand on the magazine: fingers down the mag, palm to the rear
def _rot(x_axis, y_axis, z_axis, origin):
    m = np.eye(4)
    m[:3, 0] = vec(x_axis)
    m[:3, 1] = vec(y_axis)
    m[:3, 2] = vec(z_axis)
    m[:3, 3] = vec(origin)
    return m


def _socket(axes, socket, palm=(0.0, 0.050, 0.0)):
    """Weapon-in-hand transform: the weapon frame in the hand's coordinates, `socket` in the palm.

    The hand's origin is the wrist, its +Y runs down the fingers and its +Z out of the back of the
    hand, so a palm point is ~5 cm along +Y. Placing a socket rather than the origin in the palm is
    what puts the support hand on the fore-end instead of on the pistol grip.
    """
    rot = np.column_stack([vec(a) for a in axes])
    return _rot(axes[0], axes[1], axes[2], vec(palm) - rot @ vec(socket))


GRIP_R = _socket(((0.0, 0.0, -1.0), (0.0, -1.0, 0.0), (-1.0, 0.0, 0.0)), (0.0, 0.0, 0.0))
# The support hand sits on the fore-end, but how far forward is a per-archetype choice: the WARDEN
# arms are short (0.55 m), so a hold at the far end of the marker's 0.175 m leave the wrist short of
# its target. Each profile sets its own reachable support distance.
DEFAULT_SUPPORT = 0.125


def support_grip(distance=None):
    d = DEFAULT_SUPPORT if distance is None else distance
    return _socket(((1.0, 0.0, 0.0), (0.0, -1.0, 0.0), (0.0, 0.0, -1.0)), (0.0, -d, 0.010))


GRIP_L = support_grip()
GRIP_BOTH_L = _socket(((1.0, 0.0, 0.0), (0.0, -1.0, 0.0), (0.0, 0.0, -1.0)), (0.012, 0.010, 0.0))
MAG_L = _socket(((-1.0, 0.0, 0.0), (0.0, 0.0, -1.0), (0.0, -1.0, 0.0)), (0.0, 0.030, -0.048))

# Socket positions in weapon space (mirrors the markers the weapon build exports).
# Marker positions read out of the shipped weapon .glb files (enemy_rifle: Muzzle 0.613 m out,
# Grip_Support 0.260 m, Mag_Socket 0.055 m forward and 0.028 m below the grip), not the pistol-grip
# tube: `Grip` is the origin, the bore runs -Y, +Z is up.
SOCKET_SUPPORT = np.array([0.0, -0.260, 0.030])
SOCKET_MAG = np.array([0.0, -0.055, -0.028])
MUZZLE_Z = 0.030


def weapon_matrix(pos, aim, up, scale=1.0):
    """Weapon world matrix from a grip point, a muzzle direction and the weapon's up."""
    y_w = -norm(vec(aim))
    z_w = vec(up) - y_w * float(np.dot(vec(up), y_w))
    if np.linalg.norm(z_w) < 1e-6:
        z_w = np.array([0.0, 0.0, 1.0]) - y_w * y_w[2]
    z_w = norm(z_w)
    x_w = np.cross(y_w, z_w)
    return frame(norm(x_w), y_w, norm(z_w), vec(pos) * scale)


def hand_from_socket(weapon_world, socket):
    """Hand bone world matrix that puts the given socket in the fist."""
    return weapon_world @ np.linalg.inv(socket)


# --- body ---------------------------------------------------------------------


class WBody(Body):
    """A frame of WARDEN animation: the shared Body plus the gun it is carrying."""

    def __init__(self, scale=1.0):
        super().__init__()
        self.scale = scale
        self.weapon = None          # (pos, aim, up) in upright-torso body space
        self.left_mode = "support"  # support | grip | mag | free | none
        self.mag = 0.0              # 0 = seated in the well, 1 = out and down in the left hand
        self.free_left = None       # (pos, fingers, palm) in armature space
        self.grip_r = 0.9
        self.grip_l = 0.85
        self.thumb_r = 0.75
        self.thumb_l = 0.6
        self.elbow_r = np.array([-0.45, 1.0, -0.35])
        self.elbow_l = np.array([0.55, 0.55, -0.75])
        self.reach_error = {"L": 0.0, "R": 0.0}
        self.fit_shift = 0.0         # metres the weapon had to be pulled in to stay in both hands
        self.wrist = {"L": np.zeros(3), "R": np.zeros(3)}


_chest_inv = {}


def chest_inv(rig):
    key = id(rig)
    m = _chest_inv.get(key)
    if m is None:
        m = np.linalg.inv(rig.rest["Chest"])
        _chest_inv[key] = m
    return m


SPINE_WEIGHTS = (0.34, 0.36, 0.30)


def _limb_names(side):
    pre = "Left" if side == "L" else "Right"
    return "%sUpperLeg" % pre, "%sLowerLeg" % pre, "%sFoot" % pre, "%sToes" % pre


def _arm_names(side):
    pre = "Left" if side == "L" else "Right"
    return "%sUpperArm" % pre, "%sLowerArm" % pre, "%sHand" % pre


def apply_warden(poser, rig, body):
    """Turn a WBody into bone transforms: torso, legs, then the gun and both hands off it."""
    poser.reset()
    s = body.scale

    hips_name = "Hips"
    hr = rz(body.hips[2]) @ ry(body.hips[1]) @ rx(body.hips[0])
    w = np.eye(4)
    w[:3, :3] = hr @ rig.rest[hips_name][:3, :3]
    w[:3, 3] = rig.rest[hips_name][:3, 3] + vec(body.hips_off) * s
    poser.set_world(hips_name, w)

    for i, name in enumerate(("Spine", "Chest", "UpperChest")):
        p, r, y = body.spine
        cp, cr, cy = body.chest_extra
        wt = SPINE_WEIGHTS[i]
        extra = (cp, cr, cy) if i == 2 else (0.0, 0.0, 0.0)
        poser.rotate_about_head(name, rx(p * wt + extra[0]) @ ry(r * wt + extra[1]) @ rz(y * wt + extra[2]))

    for name, lift in (("LeftShoulder", body.shoulders[0]), ("RightShoulder", body.shoulders[1])):
        if abs(lift) > 1e-6:
            side = 1.0 if name.startswith("Left") else -1.0
            poser.rotate_about_head(name, rz(-lift * 2.2 * side))

    for side in ("L", "R"):
        side_sign = 1.0 if side == "L" else -1.0
        upper, lower, foot_b, toes = _limb_names(side)
        f = body.foot[side]
        pole = np.array([0.30 * side_sign, -1.0, 0.0])
        poser.ik2(upper, lower, clamp_reach(poser, rig, upper, lower, f.pos, 0.99), pole,
                  twist=rig.axis(upper, 0))
        ankle = poser.head(lower) + norm(poser.world(lower)[:3, 1]) * rig.length.get(lower, 0.0)
        poser.foot_frame(foot_b, ankle, f.yaw + body.hips[2] * 0.35, f.pitch, f.roll)
        if abs(f.toe) > 1e-6:
            poser.bend(toes, pitch=f.toe)

    # the gun rides the chest, so leaning and breathing carry it the way a held rifle does
    weapon_world = None
    if body.weapon is not None:
        pos, aim, up = body.weapon
        pos = vec(pos) * s
        chest_world = poser.world("Chest")
        anchor = chest_world[:3, 3]
        # A pose can ask for the gun further out than the arms reach. Pull it back toward the chest
        # until both hands are on it rather than let a wrist fall short of the fore-end: the weapon
        # staying in the hands is the invariant every clip has to hold.
        for _ in range(4):
            weapon_world = chest_world @ (chest_inv(rig) @ weapon_matrix(pos / s, aim, up, s))
            _place_arm(poser, rig, body, "R", hand_from_socket(weapon_world, GRIP_R),
                       body.elbow_r, body.grip_r, body.thumb_r)
            weapon_world = poser.world("RightHand") @ np.linalg.inv(GRIP_R)
            _place_left(poser, rig, body, weapon_world)
            err = body.reach_error["R"]
            if body.left_mode in ("support", "grip", "mag"):
                err = max(err, body.reach_error["L"])
            if err <= 0.004:
                break
            step = anchor - weapon_world[:3, 3]
            dist = float(np.linalg.norm(step))
            if dist < 1e-4:
                break
            move = step / dist * min(err * 1.15, 0.06)
            pos = pos + move
            body.fit_shift += float(np.linalg.norm(move))
    else:
        _place_left(poser, rig, body, None)

    poser.rotate_about_head("Neck", rx(body.neck[0]) @ ry(body.neck[1]) @ rz(body.neck[2]))
    poser.rotate_about_head("Head", rx(body.head[0]) @ ry(body.head[1]) @ rz(body.head[2]))
    return poser


def _place_arm(poser, rig, body, side, hand_matrix, elbow, grip, thumb):
    upper, lower, hand_b = _arm_names(side)
    target = clamp_reach(poser, rig, upper, lower, hand_matrix[:3, 3], 0.985)
    poser.ik2(upper, lower, target, elbow, twist=rig.axis(upper, 1))
    wrist = poser.head(lower) + norm(poser.world(lower)[:3, 1]) * rig.length.get(lower, 0.0)
    out = hand_matrix.copy()
    out[:3, 3] = wrist
    body.reach_error[side] = float(np.linalg.norm(hand_matrix[:3, 3] - wrist))
    body.wrist[side] = wrist
    poser.set_world(hand_b, out)
    curl_fingers(poser, side, grip, thumb)
    return out


def _place_left(poser, rig, body, weapon_world):
    if body.left_mode == "none":
        return
    if body.left_mode == "free" and body.free_left is not None:
        pos, fingers, palm = body.free_left
        hand = poser.hand_frame(vec(pos) * body.scale, fingers, palm)
        _place_arm(poser, rig, body, "L", hand, body.elbow_l, body.grip_l, body.thumb_l)
        return
    if weapon_world is None:
        return
    if body.left_mode == "mag":
        socket = _mag_socket(body.mag)
    elif body.left_mode == "grip":
        socket = GRIP_BOTH_L
    else:
        socket = support_grip(body.support)
    hand = hand_from_socket(weapon_world, socket)
    _place_arm(poser, rig, body, "L", hand, body.elbow_l, body.grip_l, body.thumb_l)


def _mag_socket(t):
    """Where the left hand holds the magazine: seated, out of the well, or on its way back in."""
    m = np.eye(4)
    m[:3, 0] = (-1.0, 0.0, 0.0)
    m[:3, 1] = (0.0, 0.0, -1.0)
    m[:3, 2] = (0.0, -1.0, 0.0)
    t = clamp(t)
    m[:3, 3] = SOCKET_MAG + np.array([0.0, 0.050 * t, -0.105 * t])
    return m


def mag_transform(t):
    """Magazine frame relative to the weapon for a reload: seated at t = 0, out at t = 1."""
    out = np.eye(4)
    out[:3, 3] = SOCKET_MAG + np.array([0.0, 0.030 * clamp(t), -0.145 * clamp(t)])
    return out


# --- foot helpers -------------------------------------------------------------

SOLE = np.array([[0.075, -0.23], [-0.075, -0.23], [-0.19, -0.23], [0.06, -0.20]])


def ankle_height(pitch):
    """Ankle height that keeps the lowest sole corner on z = 0 for a foot pitched by `pitch`."""
    p = pitch * DEG
    best = 0.0
    for y, z in SOLE:
        best = max(best, -(y * math.sin(p) + z * math.cos(p)))
    return best


def foot_target(side, x, y, pitch=0.0, lift=0.0, yaw=4.0, toe=0.0):
    f = Foot(side)
    f.pos = np.array([x, y, ankle_height(pitch) + lift])
    f.pitch = pitch
    f.yaw = yaw * (1.0 if side == "L" else -1.0)
    f.toe = toe
    return f
