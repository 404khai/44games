# Base stances shared by every clip. The spine and legs are authored as armature-space axis/degree
# pairs; the arms and hands are *solved*: the weapon is seated in world space where the stance wants
# it, then the same two-bone IK + grip-socket solve ks_04 uses seats each hand on its grip and the
# fingers close on it.
#
# The seating is feasibility-corrected. Killshot's arm is 0.494 m (upper 0.278 + lower 0.216) from a
# shoulder at x +-0.301, z 1.553, so a weapon placed by eye lands outside reach: the IK clamps, the
# elbow locks straight and the hand stops short of the grip (the first pass held the arms out
# sideways with the support hand 0.25 m off the handguard). `_seat()` therefore solves the hands,
# measures the residual against the grip markers and slides the weapon back onto them until both
# hands are within a millimetre. Reachability is a property of the *stance* (torso blade, weapon
# length), so the constants below are chosen with the solver, and STANCES records what it produced
# for ks_09_validate.py to check on every rebuild.
from mathutils import Matrix, Quaternion, Vector

_A = lambda v: RIG.matrix_world @ Vector(v)

def _basis(y, x_hint=(1.0, 0.0, 0.0)):
    yv = Vector(y).normalized()
    xv = Vector(x_hint)
    xv = (xv - yv * xv.dot(yv)).normalized()
    return Matrix((xv, yv, xv.cross(yv))).transposed()

HAND_HANGING = _basis((0.0, 0.0, -1.0))
WEAPONS = {"Rifle": "Rifle", "Pistol": "Pistol"}
STANCES = {}

# Each hand carries a grip socket empty. Reading that empty's matrix during a solve returns a stale
# depsgraph value in background mode, which made the first solve look converged while the replayed
# pose was 86 mm off; the offset is pose-independent, so measure it once at rest and transform the
# hand bone by it from then on.
reset_pose()
_SOCKET_REL = {}
for _s in ("Right", "Left"):
    _SOCKET_REL[_s] = (RIG.matrix_world @ RIG.pose.bones[_s + "Hand"].matrix).inverted() @ O[_s + "Hand_Grip"].matrix_world
del _s

def socket_world(side):
    """Where `side`'s grip socket sits for the current pose (the empty is bone-parented, so this is
    the authoritative read: transforming the hand bone by a measured offset drifts by a few cm)."""
    bpy.context.view_layer.update()
    return O[side + "Hand_Grip"].matrix_world.copy()

def hand_for_marker(side, target):
    """The Hand bone matrix that puts the socket frame on `target` (a world matrix)."""
    bpy.context.view_layer.update()
    hand_w = RIG.matrix_world @ RIG.pose.bones[side + "Hand"].matrix
    rel = hand_w.inverted() @ O[side + "Hand_Grip"].matrix_world
    return RIG.matrix_world.inverted() @ target @ rel.inverted()

def _marker_point(col, marker):
    r = wroot(col)
    return r.matrix_world.inverted() @ child(col, marker).matrix_world.translation

def _orient(muzzle, up=(0.0, 0.0, 1.0)):
    """Weapon root rotation with the barrel (local -Y) along `muzzle` and the rail (local +Z) near `up`."""
    yl = -Vector(muzzle).normalized()
    zl = Vector(up)
    zl = (zl - yl * zl.dot(yl)).normalized()
    xl = yl.cross(zl)
    return Matrix((xl, yl, zl)).transposed().to_4x4()

def _seat(col, marker, point, rot):
    """Put the weapon's `marker` origin at `point` with the weapon oriented by `rot`."""
    r = wroot(col)
    r.matrix_world = Matrix.Translation(Vector(point)) @ rot @ Matrix.Translation(-_marker_point(col, marker))
    bpy.context.view_layer.update()
    return r.matrix_world.copy()

def _solve_hand(side, target, pole):
    for _ in range(2):
        hw = hand_for_marker(side, target)
        arm_ik(side, hw.translation, hw.to_3x3(), pole)
        bpy.context.view_layer.update()
    return socket_world(side).translation.copy()

def _residual(col, pairs):
    worst = 0.0
    for side, marker, frame, pole in pairs:
        tgt = child(col, marker).matrix_world.copy()
        if frame is not None:
            tgt = tgt @ frame
        sock = _solve_hand(side, tgt, pole)
        worst = max(worst, (tgt.translation - sock).length)
    return worst

def _fit(col, pairs, world, span):
    """Pattern search over the weapon's world translation: the hands cannot reach a pose chosen by
    eye, so the placement is the one nearest `world` that both grip markers can actually be reached
    from. Coarse steps first, halving until it is within a millimetre."""
    best = (1e9, Vector())
    for _ in range(4):
        centre = best
        for step in [Vector((dx, dy, dz)) * span for dx in (-1, 0, 1) for dy in (-1, 0, 1) for dz in (-1, 0, 1)]:
            wroot(col).matrix_world = Matrix.Translation(centre[1] + step) @ world
            bpy.context.view_layer.update()
            r = _residual(col, pairs)
            if r < best[0]:
                best = (r, centre[1] + step)
        if best[0] < 0.0008:
            break
        span *= 0.5
        if span < 0.002:
            break
    wroot(col).matrix_world = Matrix.Translation(best[1]) @ world
    bpy.context.view_layer.update()
    return _residual(col, pairs)

TORSO_PARTS = ("Chest", "Sternum", "Rib", "Trapezius", "Mid", "Back", "Belly", "Pelvis", "Hip", "Torso")

def torso_contacts(weapon):
    """Torso parts the seated weapon is inside of. Hands may touch it; the chest, ribs and hips may
    not, so a stance that buries the stock in the chest is rejected. Only torso parts are tested, so
    this stays cheap enough to run inside the placement search."""
    col = C[weapon]
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    T = weapon_bvh(col)
    return sorted(o.name for o in body_parts() if o.name.startswith(TORSO_PARTS) and world_bvh(o, dg).overlap(T))

def _hold(name, torso, weapon, muzzle, pairs, anchor, up=(0, 0, 1), relaxed=(), grips=None, tol=0.0015):
    """Torso on, weapon seated at `anchor` ((marker, world point)) pointing along `muzzle`, then every
    listed hand solved onto its marker. The seat is feasibility-corrected first: `_fit` slides the
    weapon to the nearest placement both hands can reach, and the damped loop below polishes it."""
    col = C[weapon]
    hide_weapon(PISTOL, weapon != "Pistol"); hide_weapon(RIFLE, weapon != "Rifle")
    apply(dict(torso))
    world = _seat(col, anchor[0], anchor[1], _orient(muzzle, up))
    worst = _fit(col, pairs, world, 0.10)
    blocked = torso_contacts(weapon)
    for _ in range(4):
        if not blocked:
            break
        # out of the chest plane, then re-fit so the hands still hold the gun
        world = Matrix.Translation(Vector((0.0, -0.045, 0.0))) @ world
        wroot(col).matrix_world = world
        bpy.context.view_layer.update()
        worst = _fit(col, pairs, world, 0.04)
        blocked = torso_contacts(weapon)
    for _ in range(6):
        if worst < tol:
            break
        errs = []
        for side, marker, frame, pole in pairs:
            tgt = child(col, marker).matrix_world.copy()
            if frame is not None:
                tgt = tgt @ frame
            errs.append(tgt.translation - _solve_hand(side, tgt, pole))
        world = Matrix.Translation(-sum(errs, Vector()) / len(errs) * 0.6) @ world
        wroot(col).matrix_world = world
        bpy.context.view_layer.update()
        worst = _residual(col, pairs)
    out = dict(torso)
    for side, marker, frame, pole in pairs:
        for n in ("UpperArm", "LowerArm", "Hand"):
            out[side + n] = RIG.pose.bones[side + n].rotation_quaternion.copy()
    for side, wrist, pole in relaxed:
        arm_ik(side, wrist, HAND_HANGING, pole)
        for n in ("UpperArm", "LowerArm", "Hand"):
            out[side + n] = RIG.pose.bones[side + n].rotation_quaternion.copy()
    if grips:
        for side, pose in grips.items():
            out.update(pose(side))
    STANCES[name] = {
        "weapon": weapon, "world": wroot(col).matrix_world.copy(), "residual": worst,
        "targets": [(side, marker, frame) for side, marker, frame, _ in pairs],
        "muzzle": (child(col, "Muzzle").matrix_world.translation - child(col, "Grip").matrix_world.translation).normalized(),
        "grip": child(col, "Grip").matrix_world.translation.copy(),
        "stock": child(col, "Stock_Shoulder").matrix_world.translation.copy() if child(col, "Stock_Shoulder") else None,
    }
    return out

def marker_local(weapon, marker):
    """A marker's offset in the weapon's own space (constant, independent of where it is seated)."""
    col = C[weapon]
    return wroot(col).matrix_world.inverted() @ child(col, marker).matrix_world.translation

def weapon_frame(stance, marker, offset=(0, 0, 0), spin=0.0):
    """A world frame on a built stance's weapon: the marker's frame, nudged by `offset` in weapon
    space and rolled `spin` radians about the barrel. Reloads aim the support hand with this."""
    meta = STANCES[stance]
    frame = meta["world"] @ Matrix.Translation(marker_local(meta["weapon"], marker)) @ Matrix.Rotation(spin, 4, 'Y')
    return Matrix.Translation(Vector(offset)) @ frame

def mag_axis(stance):
    """Unit vector the magazine leaves its well along, in world space."""
    meta = STANCES[stance]
    col = C[meta["weapon"]]
    mag = child(col, "*Magazine") or child(col, ("Rifle" if meta["weapon"] == "Rifle" else "Pistol") + "_Magazine")
    d = marker_local(meta["weapon"], mag.name) - marker_local(meta["weapon"], "Magazine_Socket")
    return (meta["world"].to_3x3() @ d).normalized()

def support_to(stance, target_frame):
    """Left arm solved onto a world frame while the stance's grip hand keeps holding the weapon.
    Reloads need the support hand to leave the handguard and travel to the magazine well."""
    meta = STANCES[stance]
    apply(dict(globals()[stance]))
    hide_weapon(PISTOL, meta["weapon"] != "Pistol"); hide_weapon(RIFLE, meta["weapon"] != "Rifle")
    wroot(C[meta["weapon"]]).matrix_world = meta["world"]
    bpy.context.view_layer.update()
    _solve_hand("Left", target_frame, (0.9, 0.5, -0.6))
    return {("Left" + n): RIG.pose.bones["Left" + n].rotation_quaternion.copy() for n in ("UpperArm", "LowerArm", "Hand")}

# Elbow poles: the firing elbow hangs down and slightly out, the support elbow drives forward and
# down. A pole that points out and *up* is what wings the elbows; these are the ones whose solve
# lands the firing elbow at 20-40 degrees of flexion instead of locked straight.
_RP = [("Right", "Grip", None, (-0.85, 0.05, -0.55)), ("Left", "Grip_Support", None, (0.6, -0.5, -0.35))]
_PP = [("Right", "Grip", None, (-0.7, 0.2, -0.7))]

# Torsos: the chest blades toward the weapon so the support shoulder comes forward to the handguard
# (with a 0.494 m arm and a 1.01 m rifle, blade is the only reach there is), the support shoulder
# protracts onto the fore-end, and the head turns far enough that the eye sits behind the sights
# instead of beside them: `ks_13_hold_report.py` measures gaze-vs-bore at 5-6 degrees from these.
_TORSO_RIFLE_LOW = {"Spine": [(Z, -26), (X, 5)], "UpperChest": [(Z, -12)], "LeftShoulder": [(Z, -22)],
                    "RightShoulder": [(Z, 4)], "Neck": [(X, -11), (Z, 10)], "Head": [(X, -14), (Z, 56)]}
_TORSO_RIFLE_AIM = {"Spine": [(Z, -34), (X, 3)], "UpperChest": [(Z, -14)], "LeftShoulder": [(Z, -26)],
                    "RightShoulder": [(Z, 6)], "Neck": [(X, -8), (Z, 12)], "Head": [(X, -12), (Z, 66)]}
_TORSO_PISTOL_LOW = {"Spine": [(Z, -12), (X, 4)], "LeftShoulder": [(Z, -10)], "Neck": [(X, -7)], "Head": [(X, -12), (Z, 6)]}
_TORSO_PISTOL_AIM = {"Spine": [(Z, -16), (X, 2)], "UpperChest": [(Z, -6)], "LeftShoulder": [(Z, -14)], "Neck": [(X, -7)], "Head": [(X, -10), (Z, 4)]}

# rifle carried across the chest, muzzle down and forward, both hands on it
RIFLE_LOW = _hold("RIFLE_LOW", _TORSO_RIFLE_LOW, "Rifle", (0.55, -0.79, -0.27),
                  _RP, ("Stock_Shoulder", (-0.15, -0.27, 1.44)), grips={"Right": RIFLE_GRIP, "Left": RIFLE_GRIP})
# long arm braced at the shoulder, bore on the gaze
RIFLE_AIM = _hold("RIFLE_AIM", _TORSO_RIFLE_AIM, "Rifle", (0.53, -0.84, 0.06),
                  _RP, ("Stock_Shoulder", (-0.16, -0.25, 1.46)), grips={"Right": RIFLE_GRIP, "Left": RIFLE_GRIP})
# high ready: butt at the shoulder, muzzle up, both hands on the gun
RIFLE_HIGH = _hold("RIFLE_HIGH", _TORSO_RIFLE_AIM, "Rifle", (0.48, -0.52, 0.71),
                   _RP, ("Stock_Shoulder", (-0.18, -0.28, 1.42)), grips={"Right": RIFLE_GRIP, "Left": RIFLE_GRIP})
# pistol carried two-handed at chest height, muzzle down and forward
PISTOL_LOW = _hold("PISTOL_LOW", _TORSO_PISTOL_LOW, "Pistol", (0.04, -0.86, -0.51),
                   _PP + [("Left", "Grip", Matrix.Rotation(R(200), 4, 'X') @ Matrix.Translation((0.02, -0.10, -0.03)), (0.9, 0.5, -0.6))],
                   ("Grip", (0.05, -0.33, 1.16)), grips={"Right": PISTOL_GRIP, "Left": PISTOL_GRIP})
# Two-handed aim, arms pushed out at the eye line. The grip sits at the height the *eye* is at
# (shoulder 1.553 + the pistol's 0.172 m sight height), not at the 1.44 the first pass used, because
# the sight camera seats itself on the weapon's optical line and relief behind it: a pistol presented
# at chest height puts that seat inside the chest, where the centre pixel is the player's own armour.
# `_fit` slides the pistol back to whatever the two arms can reach, so the anchor only asks.
PISTOL_AIM = _hold("PISTOL_AIM", _TORSO_PISTOL_AIM, "Pistol", (0.0, -1.0, -0.03),
                   _PP + [("Left", "Grip", Matrix.Rotation(R(200), 4, 'X') @ Matrix.Translation((0.02, -0.10, -0.03)), (0.9, 0.5, -0.6))],
                   ("Grip", (-0.06, -0.32, 1.60)), grips={"Right": PISTOL_GRIP, "Left": PISTOL_GRIP})
# pistol high ready: elbows in, muzzle up beside the helmet
PISTOL_HIGH = _hold("PISTOL_HIGH", _TORSO_PISTOL_LOW, "Pistol", (0.30, -0.52, 0.80),
                    _PP + [("Left", "Grip", Matrix.Rotation(R(200), 4, 'X') @ Matrix.Translation((0.02, -0.10, -0.03)), (0.9, 0.5, -0.6))],
                    ("Grip", (0.00, -0.31, 1.46)), grips={"Right": PISTOL_GRIP, "Left": PISTOL_GRIP})
# relaxed idle, nothing in hand
UNARMED = dict(_TORSO_PISTOL_LOW)
for _side, _pole in (("Right", (-0.9, 0.5, -0.6)), ("Left", (0.9, 0.5, -0.6))):
    arm_ik(_side, _A(((0.30 if _side == "Left" else -0.30), -0.04, 0.94)), HAND_HANGING, _pole)
    for _n in ("UpperArm", "LowerArm", "Hand"):
        UNARMED[_side + _n] = RIG.pose.bones[_side + _n].rotation_quaternion.copy()
UNARMED.update({"RightShoulder": [(Z, 3)], "LeftShoulder": [(Z, -3)], **RELAXED("Right"), **RELAXED("Left")})
STANCES["UNARMED"] = {"weapon": None, "residual": 0.0}

def legs(l_thigh=0, r_thigh=0, l_knee=0, r_knee=0, l_ankle=0, r_ankle=0, l_abd=0, r_abd=0, l_foot_yaw=6, r_foot_yaw=-6):
    return {
        "LeftUpperLeg": [(X, l_thigh), (Z, l_abd), (Y, l_abd*0.3)],
        "RightUpperLeg": [(X, r_thigh), (Z, r_abd), (Y, r_abd*0.3)],
        "LeftLowerLeg": [(X, l_knee)], "RightLowerLeg": [(X, r_knee)],
        "LeftFoot": [(X, l_ankle), (Z, l_foot_yaw)], "RightFoot": [(X, r_ankle), (Z, r_foot_yaw)],
    }
