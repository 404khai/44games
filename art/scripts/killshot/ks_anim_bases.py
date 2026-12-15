# Base stances shared by every clip. The spine and legs are authored as armature-space
# axis/degree pairs; the arms and hands are *solved*: the weapon is placed where the stance wants
# it, then the same two-bone IK + grip-socket solve ks_04 uses seats each hand on its grip. Euler
# guesses for the arms swung them out sideways, because a rest-space Z rotation yaws the arm
# horizontally instead of raising it in front of the chest.

def _basis(y, x_hint=(1.0, 0.0, 0.0)):
    yv = Vector(y).normalized()
    xv = Vector(x_hint)
    xv = (xv - yv * xv.dot(yv)).normalized()
    return Matrix((xv, yv, xv.cross(yv))).transposed()

HAND_HANGING = _basis((0.0, 0.0, -1.0))

def _place(col, grip_at, muzzle_dir):
    """Put `col`'s Grip node at grip_at with its barrel pointing along muzzle_dir."""
    r, g, mz = wroot(col), child(col, "Grip"), child(col, "Muzzle")
    bpy.context.view_layer.update()
    cur = (mz.matrix_world.translation - g.matrix_world.translation).normalized()
    Q = cur.rotation_difference(Vector(muzzle_dir).normalized()).to_matrix().to_4x4()
    gp = g.matrix_world.translation.copy()
    r.matrix_world = Matrix.Translation(Vector(grip_at)) @ Q @ Matrix.Translation(-gp) @ r.matrix_world
    bpy.context.view_layer.update()

def _place_rifle_aim():
    a = pec_anchor()
    place_weapon(RIFLE, "Stock_Shoulder",
                 Matrix.Translation(a + Vector((0.02, 0.0, 0.02))) @ Matrix.Rotation(R(45), 4, 'Z'))

def _hold(torso, weapon, placer, pairs=(), relaxed=()):
    """Apply the torso, place the weapon, solve the listed hands onto their grips, and return a
    stance dict the clip builder can feed straight into apply()."""
    apply(dict(torso))
    placer()
    out = dict(torso)
    for side, marker, pole in pairs:
        tgt = child(weapon, marker).matrix_world.copy()
        for _ in range(2):
            hw = hand_for_socket(side, tgt)
            arm_ik(side, hw.translation, hw.to_3x3(), pole)
        for n in ("UpperArm", "LowerArm", "Hand"):
            out[side + n] = RIG.pose.bones[side + n].rotation_quaternion.copy()
    for side, wrist, pole in relaxed:
        arm_ik(side, wrist, HAND_HANGING, pole)
        for n in ("UpperArm", "LowerArm", "Hand"):
            out[side + n] = RIG.pose.bones[side + n].rotation_quaternion.copy()
    return out

_RIFLE_POLES = [("Right", "Grip", (-0.7, 0.4, -0.9)), ("Left", "Grip_Support", (0.9, 0.5, -0.6))]
_A = lambda v: RIG.matrix_world @ Vector(v)

# torsos only; every arm bone is replaced by the solve below
_TORSO_RIFLE_LOW = {"Spine": [(X, 4)], "Chest": [(X, 2)], "Neck": [(X, -3)], "Head": [(X, -3)]}
_TORSO_RIFLE_AIM = {"Spine": [(Z, 10)], "UpperChest": [(Z, 8)], "Head": [(X, 8), (Z, -6)], "Neck": [(X, 2)]}
_TORSO_PISTOL_LOW = {"Spine": [(X, 3)], "Neck": [(X, -2)], "Head": [(X, -2)]}
_TORSO_PISTOL_AIM = {"Head": [(X, 4), (Z, -8)], "Neck": [(X, 2)], "Spine": [(Z, 8)], "UpperChest": [(Z, 6)]}

# rifle carried low-ready across the body, muzzle down and forward
RIFLE_LOW = _hold(_TORSO_RIFLE_LOW, RIFLE,
                  lambda: _place(RIFLE, _A((0.22, -0.30, 1.02)), (0.06, -0.60, -0.80)), _RIFLE_POLES)
# long arm braced at the shoulder
RIFLE_AIM = _hold(_TORSO_RIFLE_AIM, RIFLE, _place_rifle_aim, _RIFLE_POLES)
# high ready: butt at the shoulder, muzzle up, both hands on the gun
RIFLE_HIGH = _hold(_TORSO_RIFLE_AIM, RIFLE,
                   lambda: _place(RIFLE, _A((0.17, -0.24, 1.26)), (0.04, -0.55, 0.84)), _RIFLE_POLES)
# pistol two-handed at chest height, muzzle down and forward
PISTOL_LOW = _hold(_TORSO_PISTOL_LOW, PISTOL,
                   lambda: _place(PISTOL, _A((0.15, -0.34, 1.10)), (0.02, -0.86, -0.51)),
                   [("Right", "Grip", (-0.7, 0.4, -0.9))],
                   [("Left", _A((0.19, -0.26, 1.04)), (0.9, 0.5, -0.6))])
# one-handed aim, arm out in front of the chest
PISTOL_AIM = _hold(_TORSO_PISTOL_AIM, PISTOL,
                   lambda: _place(PISTOL, _A((0.12, -0.46, 1.34)), (0.0, -1.0, 0.03)),
                   [("Right", "Grip", (-0.7, 0.4, -0.9))],
                   [("Left", _A((0.28, -0.10, 0.96)), (0.9, 0.5, -0.6))])
# pistol high ready: elbows in, muzzle up beside the helmet
PISTOL_HIGH = _hold(_TORSO_PISTOL_LOW, PISTOL,
                    lambda: _place(PISTOL, _A((0.14, -0.26, 1.30)), (0.02, -0.48, 0.88)),
                    [("Right", "Grip", (-0.7, 0.4, -0.9))],
                    [("Left", _A((0.20, -0.24, 1.12)), (0.9, 0.5, -0.6))])
# relaxed idle, no weapon in hand
UNARMED = _hold({"Spine": [(X, 2)]}, PISTOL, lambda: None,
                [("Right", "Grip", (-0.7, 0.4, -0.9))],
                [("Left", _A((0.30, -0.04, 0.94)), (0.9, 0.5, -0.6)),
                 ("Right", _A((-0.30, -0.04, 0.94)), (-0.9, 0.5, -0.6))])
UNARMED.update({"RightShoulder": [(Z, 3)], "LeftShoulder": [(Z, -3)],
                "RightHand": [(Y, -4)], "LeftHand": [(Y, 4)], **RELAXED("Right"), **RELAXED("Left")})

def legs(l_thigh=0, r_thigh=0, l_knee=0, r_knee=0, l_ankle=0, r_ankle=0, l_abd=0, r_abd=0, l_foot_yaw=6, r_foot_yaw=-6):
    return {
        "LeftUpperLeg": [(X, l_thigh), (Z, l_abd), (Y, l_abd*0.3)],
        "RightUpperLeg": [(X, r_thigh), (Z, r_abd), (Y, r_abd*0.3)],
        "LeftLowerLeg": [(X, l_knee)], "RightLowerLeg": [(X, r_knee)],
        "LeftFoot": [(X, l_ankle), (Z, l_foot_yaw)], "RightFoot": [(X, r_ankle), (Z, r_foot_yaw)],
    }
