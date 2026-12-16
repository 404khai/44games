"""Hands on hilts: the hilt-in-hand contract, a real finger wrap solve, and the weapon's
collision volume.

Why this module exists: a rigid offset between a fist and a weapon reads as a weapon hanging
off a hand, not as a hand closed on a grip. A hand is a chain of four phalanges per finger on a
palm, and it closes on a handle because each finger wraps the handle's *cross-section* with its
own curvature -- the proximal travels to the surface, the intermediate follows the curve, the
distal pad presses on the far side. This module does that arithmetic once, for every weapon.

Frames (all right-handed, metres, degrees):

  hand bone space  X = across the hand (index side -X on the right hand, +X on the left),
                   Y = wrist -> knuckles (down the fingers), Z = out of the back of the hand.
  hilt frame       Z = up the hilt toward the guard (the blade direction),
                   Y = the knuckle-bow side (the side the back of the hand faces),
                   X = Y x Z (the hilt's thin axis).

The grip contract itself is `HILT_IN_HAND`: the hilt frame in each hand's bone space. It is
derived from the hand's own geometry (the palm's heel -> web diagonal, tilted 20 deg distally)
and the longsword grip literature in docs/animation-references/sword-grip.md.
"""

import math

import numpy as np

from sentinel_anim_rig import frame, norm, project, vec

FINGERS = ("Index", "Middle", "Ring", "Little")

# Finger meat radius per digit (the bone is the centre of the finger, not its surface). Measured
# off the Sentinel hand build: 13.6 mm across the three big digits, 11.6 mm on the little finger.
FINGER_R = {"Index": 0.0136, "Middle": 0.0136, "Ring": 0.0136, "Little": 0.0116}
THUMB_R = (0.0134, 0.0122, 0.0108)

# The hilt's own cross-section, from the sword build (Sw_Grip: 22 mm across the thin axis, 25 mm
# across the edge axis). Every weapon in the project is gripped by the first number.
HILT_A = 0.0110
HILT_B = 0.0125

# The palm's diagonal: a hilt crosses the palm from the heel (ulnar-proximal) out through the
# thumb-index web, which is the hand's transverse axis tilted distally. 20 deg is the tilt that
# puts the guard on the index side and the pommel against the heel, both of which are visible in
# every period grip plate in the reference set.
HILT_TILT = 20.0


def hilt_axis_in_hand(side="R"):
    """Blade direction in hand bone space: across the palm, tilted 20 deg distally."""
    t = HILT_TILT * math.pi / 180.0
    s = -1.0 if side == "R" else 1.0          # the index side is -X on the right, +X on the left
    return vec((s * math.cos(t), math.sin(t), 0.0))


def hilt_in_hand(side="R"):
    """The hilt frame in hand bone space: rotation from (hilt axis, bow side) plus the grip point.

    The grip point is where the two hands' fists actually close -- 55 mm up the palm from the
    wrist, 38 mm off the metacarpals on the palm side, so the hilt rides between the palm and
    the curled fingers instead of through either.
    """
    z = norm(hilt_axis_in_hand(side))
    y = norm(project(np.array([0.0, 0.0, 1.0]), z))     # the back of the hand faces the bow
    x = np.cross(y, z)
    m = frame(x, y, z, (0.0, 0.055, -0.038) if side == "R" else (0.0, 0.055, -0.038))
    return m


# --- weapon markers -----------------------------------------------------------

# Marker frames in the sequence's own rig space (blade along +Y, knuckle bow along -Z). The
# sword build writes the same frames into the .glb; see art/scripts/build_sentinel_sword.py.
# The sword ships blade along +Y with the knuckle bow, the wing guard and the guard disc on +Z
# (read off the shipped sword.glb part bounds), so the hilt frame is X = -X_sword,
# Y = +Z_sword (the side the back of the hand faces), Z = +Y_sword (the blade).
MARKER_ROT = np.array([[-1.0, 0.0, 0.0], [0.0, 0.0, 1.0], [0.0, 1.0, 0.0]])
MARKERS = {
    # The wing guard and knuckle bow come down the front of this hilt to y = 0.060, so the fist
    # sits below them: index knuckle clear of the guard, heel of the hand still on the hilt.
    "Grip": 0.030,           # dominant hand
    "Grip_Support": -0.118,  # rear hand on the pommel end
    "Grip_Blade": 0.520,     # half-sword: support hand on the blade's flat
    "Sheathe": 0.200,        # where the blade meets the scabbard's throat
    "Tip": 1.124,
}


def marker_frame(name):
    """A weapon marker as a frame in weapon space."""
    return frame(MARKER_ROT[:, 0], MARKER_ROT[:, 1], MARKER_ROT[:, 2],
                 (0.0, MARKERS[name], 0.0))


def sword_in_hand(side="R", marker="Grip"):
    """The sword's root transform in hand bone space, for a BoneAttachment3D child.

    `marker` picks which hand of the grip the socket belongs to: `Grip` for the dominant hand,
    `Grip_Support` for the rear hand, `Grip_Blade` for half-sword.
    """
    return hilt_in_hand(side) @ np.linalg.inv(marker_frame(marker))


def hilt_frame(grip_point, blade, edge):
    """A hilt frame in armature space from an authored blade direction and edge plane."""
    y_s = norm(vec(blade))
    z_s = project(vec(edge), y_s)
    if np.linalg.norm(z_s) < 1e-6:
        z_s = project(np.array([0.0, 0.0, 1.0]), y_s)
    z_s = norm(z_s)
    x_s = np.cross(y_s, z_s)
    # the sword frame (blade +Y, edges +-Z) to the hilt frame (blade +Z, bow -Y_sword)
    return frame(norm(x_s), -z_s, y_s, vec(grip_point))


def hand_frame_from_hilt(hilt_world, side="R"):
    """Hand bone world matrix that closes on `hilt_world`."""
    return hilt_world @ np.linalg.inv(hilt_in_hand(side))


def blade_edge_from_hand(hand_world):
    """(blade direction, edge direction) of the sword carried by this hand frame."""
    hilt = hand_world @ hilt_in_hand("R")
    return norm(hilt[:3, 2]), norm(hilt[:3, 1])


# --- the wrap solve -----------------------------------------------------------


def _ellipse_r(phi):
    """Radius of the hilt's cross-section in direction `phi` (0 = the thin axis)."""
    c, s = math.cos(phi), math.sin(phi)
    return 1.0 / math.sqrt((c / HILT_A) ** 2 + (s / HILT_B) ** 2)


def _wrap_point(hilt, zc, phi, extra):
    c = hilt[:3, 3]
    x = hilt[:3, 0]
    y = hilt[:3, 1]
    z = hilt[:3, 2]
    return c + z * zc + (x * math.cos(phi) + y * math.sin(phi)) * (_ellipse_r(phi) + extra)


def _radial_angle(hilt, point):
    d = project(vec(point) - hilt[:3, 3], hilt[:3, 2])
    return math.atan2(float(np.dot(d, hilt[:3, 1])), float(np.dot(d, hilt[:3, 0])))


def _aim(poser, name, target, roll_axis):
    """Point a bone's +Y at `target`, with its +X as close to `roll_axis` as the aim allows."""
    head = poser.head(name)
    y = norm(vec(target) - head)
    x = project(vec(roll_axis), y)
    if np.linalg.norm(x) < 1e-6:
        x = project(np.array([0.0, 0.0, 1.0]), y)
    x = norm(x)
    poser.set_world(name, frame(x, y, np.cross(x, y), head))


def _spiral(poser, rig, names, start, lengths, hilt, zc, phi0, sign, stop_radius, wrap):
    """Lay a finger chain along a logarithmic spiral onto the hilt and stop on its surface.

    Each bone advances tangentially by its own length at its own radius while the radius drops
    toward `stop_radius` -- the shape a finger makes when it closes on a handle. The radius never
    passes `stop_radius`, so a bone can never be driven through the hilt by its neighbour.
    """
    rho = float(np.linalg.norm(project(start - hilt[:3, 3], hilt[:3, 2])))
    total = sum(lengths)
    drop = max(rho - stop_radius, 0.0)
    sin_in = min(drop / total, math.sin(32.0 * math.pi / 180.0)) if total > 1e-9 else 0.0
    cos_in = math.sqrt(max(1.0 - sin_in * sin_in, 1e-6))
    phi = phi0
    for i, (name, length) in enumerate(zip(names, lengths)):
        dphi = length / (max(rho, 1e-4) * cos_in)
        phi += sign * dphi
        rho = max(rho - length * sin_in, stop_radius)

        target = hilt[:3, 3] + hilt[:3, 2] * zc + (
            hilt[:3, 0] * math.cos(phi) + hilt[:3, 1] * math.sin(phi)) * rho
        if wrap < 1.0:
            free = poser.head(name) + norm(poser.world(name)[:3, 1]) * rig.length.get(name, 0.0)
            target = free + (target - free) * wrap
        _aim(poser, name, target, hilt[:3, 2])


def grasp(poser, rig, side, hilt_world, wrap=1.0, thumb_wrap=1.0, section=None):
    """Close the hand on the hilt in `hilt_world` (armature space).

    Each finger wraps the hilt's cross-section at its own station along the hilt: the proximal
    travels from the knuckle to the surface, the intermediate follows the curve, the distal pad
    presses on the far side. `wrap` fades the whole solve out (0 = the authored curl), which is
    how a hand is authored *opening* or *sliding* rather than gripping.
    """
    pre = "Left" if side == "L" else "Right"
    hilt = np.asarray(hilt_world, float)
    axis = hilt[:3, 2]
    # a hand that is almost shut is shut: blending the last few percent of a wrap drags the
    # fingertips through the hilt instead of onto it
    wrap = 1.0 if wrap >= 0.85 else wrap

    # The fingers wrap from the knuckles round the far side and back into the palm, so the wrap
    # runs from the back of the hand (+Y of the hilt frame, the side the knuckle bow covers)
    # toward the palm (-Y). Pick the handedness that gets there: the other one would drive the
    # fingers into the bow.
    knuckle = poser.head(pre + "MiddleProximal")
    phi0 = _radial_angle(hilt, knuckle)
    palm = -hilt[:3, 1]

    def end_dir(sign):
        phi = phi0 + sign * 1.2
        return hilt[:3, 0] * math.cos(phi) + hilt[:3, 1] * math.sin(phi)

    s = 1.0 if float(np.dot(end_dir(1.0), palm)) >= float(np.dot(end_dir(-1.0), palm)) else -1.0

    for finger in FINGERS:
        names = ["%s%s%s" % (pre, finger, seg) for seg in ("Proximal", "Intermediate", "Distal")]
        if names[0] not in rig.rest:
            continue
        lengths = [rig.length.get(n, 0.0) for n in names]
        base = poser.head(names[0])
        zc = float(np.dot(base - hilt[:3, 3], axis))
        phi0 = _radial_angle(hilt, base)
        pad = FINGER_R.get(finger, 0.0136)
        # a blade's flats are wider than the hilt, and a fist opened to them can still sit a
        # millimetre into the steel under the sampling, so the off-blade wrap keeps more room
        clear = 0.0022 if section is None or max(section) <= HILT_B else 0.0038
        stop = pad + (max(section) if section is not None else HILT_B) + clear
        _spiral(poser, rig, names, base, lengths, hilt, zc, phi0, s, stop, wrap)

    # thumb: opposes the fingers, lying across them on the near side and into the guard side
    thumb = ["%sThumb%s" % (pre, seg) for seg in ("Metacarpal", "Proximal", "Distal")]
    if all(n in rig.rest for n in thumb):
        lengths = [rig.length.get(n, 0.0) for n in thumb]
        base = poser.head(thumb[0])
        zc = float(np.dot(base - hilt[:3, 3], axis)) + 0.010
        phi0 = _radial_angle(hilt, base)
        stop = (THUMB_R[2] + FINGER_R["Index"]
                + (max(section) if section is not None else HILT_B) + 0.0022)
        _spiral(poser, rig, thumb, base, lengths, hilt, zc, phi0, -s * thumb_wrap, stop, wrap)


# --- the weapon's collision volume -------------------------------------------

# The sword as the checks see it: the hilt's cross-section, the guard disc, the knuckle bow's
# tube, the wing plate, and the blade's tapered box. Numbers read off the sword build
# (art/scripts/build_sentinel_sword.py) and the shipped sword.glb's part bounds.
GRIP_Y = (-0.136, 0.1727)
POMMEL_R = 0.0144
GUARD_DISC = dict(y=0.1765, z=0.020, r=0.038, half_x=0.0185)
# the knuckle bow: spine points (y, z) in the sword's own frame, swept 34 mm across the thin axis
BOW_SPINE = ((-0.135, 0.010), (-0.100, 0.036), (-0.060, 0.062), (-0.020, 0.086),
             (0.020, 0.104), (0.058, 0.114), (0.096, 0.118), (0.126, 0.140), (0.146, 0.050))
BOW_R = 0.017
BOW_HALF_X = 0.0225
# the wing guard and the hilt block sit in the same plane as the bow, ahead of the fist
WING = dict(y=(0.083, 0.232), z=(0.034, 0.146), half_x=0.0166)
HLT_BLOCK = dict(y=(0.128, 0.239), z=(-0.090, 0.004), half_x=0.0198)
BLADE_Y = (0.1853, 1.124)
BLADE_HALF_Z = ((0.1853, 0.0235), (0.620, 0.0235), (0.916, 0.0232), (1.124, 0.0074))
BLADE_HALF_X = ((0.1853, 0.0094), (0.916, 0.0088), (1.124, 0.0032))


def _seg_dist(p, a, b):
    ab = b - a
    t = float(np.dot(p - a, ab)) / max(float(np.dot(ab, ab)), 1e-12)
    t = 0.0 if t < 0.0 else 1.0 if t > 1.0 else t
    return float(np.linalg.norm(p - (a + ab * t)))


def _bow_world(sword):
    return [sword @ np.array([0.0, y, z, 1.0]) for y, z in BOW_SPINE]


def _ellipse_radius(radial):
    """Radius of the hilt's elliptical cross-section along `radial` (a vector, any length)."""
    n = math.hypot(radial[0], radial[2])
    if n < 1e-9:
        return HILT_A
    ux, uz = radial[0] / n, radial[2] / n
    return 1.0 / math.sqrt((ux / HILT_A) ** 2 + (uz / HILT_B) ** 2)


def _blade_halves(axial):
    """The blade's half-thickness and half-width at `axial` metres up the hilt axis."""
    def interp(table):
        for (ya, va), (yb, vb) in zip(table, table[1:]):
            if ya <= axial <= yb:
                return va + (vb - va) * (axial - ya) / max(yb - ya, 1e-9)
        return table[0][1] if axial < table[0][0] else table[-1][1]
    return interp(BLADE_HALF_X), interp(BLADE_HALF_Z)


def section_at_station(station):
    """(half-thickness, half-width) of what a hand at `station` is closing on.

    Past the ricasso the hand is on the blade, not on the hilt: 47 mm across the flats and 19 mm
    through them, tapering to the point, so a half-sword fist has to open to that section.
    """
    axial = MARKERS["Grip"] + float(station or 0.0)
    if axial >= BLADE_Y[0]:
        hx, hz = _blade_halves(axial)
        return hx, hz
    return HILT_A, HILT_B


def weapon_depth(sword, point, radius):
    """Sphere-vs-weapon penetration in metres: the hilt, the guard disc, the bow, the wing plate.

    Positive means the sphere's surface sits inside the weapon. The checks pass a finger bone's
    own meat radius, so a finger lying *on* the grip reads as zero and one pressed through it
    reads as the depth of the intrusion.
    """
    p = vec(point)
    x_ax, y_ax, z_ax = sword[:3, 0], sword[:3, 1], sword[:3, 2]
    depth = 0.0
    # the hilt: an elliptical column from the pommel to the guard
    axial = float(np.dot(p - sword[:3, 3], y_ax))
    if GRIP_Y[0] - 0.004 <= axial <= GRIP_Y[1]:
        radial = project(p - sword[:3, 3], y_ax)
        rr = _ellipse_radius(radial)
        depth = max(depth, radius + rr - float(np.linalg.norm(radial)))
    # guard disc: a short cylinder about the hilt's thin axis
    centre = (sword @ np.array([0.0, GUARD_DISC["y"], GUARD_DISC["z"], 1.0]))[:3]
    rel = p - centre
    off = float(np.dot(rel, x_ax))
    if abs(off) <= GUARD_DISC["half_x"] + radius:
        in_plane = float(np.linalg.norm(project(rel, x_ax)))
        gap = math.hypot(max(in_plane - GUARD_DISC["r"], 0.0),
                         max(abs(off) - GUARD_DISC["half_x"], 0.0))
        depth = max(depth, radius - gap)
    # knuckle bow: a tube along its spine
    if abs(float(np.dot(p - sword[:3, 3], x_ax))) <= BOW_HALF_X + radius:
        spine = _bow_world(sword)
        dmin = min(_seg_dist(p, spine[i][:3], spine[i + 1][:3]) for i in range(len(spine) - 1))
        depth = max(depth, radius - (dmin - BOW_R))
    # wing guard and hilt block: plates in the bow's plane
    # the blade: a tapered box from the ricasso to the point
    if BLADE_Y[0] <= axial <= BLADE_Y[1]:
        bx, bz = _blade_halves(axial)
        bl = (np.linalg.inv(sword) @ np.array([p[0], p[1], p[2], 1.0]))[:3]
        gap = math.hypot(max(abs(bl[0]) - bx, 0.0), max(abs(bl[2]) - bz, 0.0))
        depth = max(depth, radius - gap)
    local = (np.linalg.inv(sword) @ np.array([p[0], p[1], p[2], 1.0]))[:3]
    for plate in (WING, HLT_BLOCK):
        if plate["y"][0] <= local[1] <= plate["y"][1] and plate["z"][0] <= local[2] <= plate["z"][1]:
            depth = max(depth, radius - max(abs(local[0]) - plate["half_x"], 0.0))
    return depth


def guard_depth(sword, point, radius):
    """Sphere against the guard furniture only: the disc, the wing web, the hilt block.

    The knuckle bow is deliberately not in here. It is a loop that closes past the back of the
    hand, so its lower end sits beside the wrist by design; what must never happen is the guard
    plate or the pommel block growing through the forearm.
    """
    p = vec(point)
    x_ax = sword[:3, 0]
    depth = 0.0
    centre = (sword @ np.array([0.0, GUARD_DISC["y"], GUARD_DISC["z"], 1.0]))[:3]
    rel = p - centre
    off = float(np.dot(rel, x_ax))
    if abs(off) <= GUARD_DISC["half_x"] + radius:
        in_plane = float(np.linalg.norm(project(rel, x_ax)))
        gap = math.hypot(max(in_plane - GUARD_DISC["r"], 0.0),
                         max(abs(off) - GUARD_DISC["half_x"], 0.0))
        depth = max(depth, radius - gap)
    local = (np.linalg.inv(sword) @ np.array([p[0], p[1], p[2], 1.0]))[:3]
    for plate in (WING, HLT_BLOCK):
        if plate["y"][0] <= local[1] <= plate["y"][1] and plate["z"][0] <= local[2] <= plate["z"][1]:
            depth = max(depth, radius - max(abs(local[0]) - plate["half_x"], 0.0))
    return depth


def blade_samples(sword, step=0.02):
    """Points along the blade: the spine and both edges, enough to catch the body and the cape."""
    out = []
    y0, y1 = BLADE_Y
    n = max(int((y1 - y0) / step), 2)
    for i in range(n + 1):
        y = y0 + (y1 - y0) * i / n
        half_z = 0.0
        for (ya, za), (yb, zb) in zip(BLADE_HALF_Z, BLADE_HALF_Z[1:]):
            if ya <= y <= yb:
                half_z = za + (zb - za) * (y - ya) / max(yb - ya, 1e-9)
                break
        for zz in (0.0, half_z, -half_z):
            out.append((sword @ np.array([0.0, y, zz, 1.0]))[:3])
    return out


def finger_samples(poser, rig, side):
    """World-space sample points down every finger bone, with the finger's meat radius."""
    pre = "Left" if side == "L" else "Right"
    out = []
    for finger in FINGERS:
        for seg in ("Proximal", "Intermediate", "Distal"):
            name = "%s%s%s" % (pre, finger, seg)
            if name not in rig.rest:
                continue
            head = poser.head(name)
            tail = head + norm(poser.world(name)[:3, 1]) * rig.length.get(name, 0.0)
            for t in (0.15, 0.5, 0.85):
                out.append((head + (tail - head) * t, FINGER_R.get(finger, 0.0136), name))
    for i, seg in enumerate(("Metacarpal", "Proximal", "Distal")):
        name = "%sThumb%s" % (pre, seg)
        if name not in rig.rest:
            continue
        head = poser.head(name)
        tail = head + norm(poser.world(name)[:3, 1]) * rig.length.get(name, 0.0)
        for t in (0.2, 0.6):
            out.append((head + (tail - head) * t, THUMB_R[i], name))
    return out
