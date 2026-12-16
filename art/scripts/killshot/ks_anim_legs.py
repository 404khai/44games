# Leg IK for Killshot, so his feet plant instead of skating.
#
# Killshot's clips are authored as euler FK: `legs(l_thigh=..., l_knee=...)`. That reads fine in a
# pose and skates the moment the body moves, because nothing in it knows where the floor is. This
# module solves the legs backwards from an ankle target instead - the same contract the other two
# runners' rigs have had all along - and writes the result straight onto the pose bones before the
# clip keys them.
#
# Everything here runs in the armature's own space, on the live posed rig: the caller applies the
# torso/hips/arms first, then asks for the feet, so the solve sees the real hip position for that
# exact frame.
import math

from mathutils import Matrix, Quaternion, Vector

FPS = 30


def _bone(side, part):
    return ("Left" if side == "L" else "Right") + part


def leg_ik(rig, side, ankle, foot_pitch, toe_deg=0.0, knee_out=0.22):
    """Place one foot: `ankle` is a world/armature-space point, `foot_pitch` the sole angle (negative
    = toe up, heel strike). Returns the three bone matrices it solved."""
    thigh = rig.pose.bones[_bone(side, "UpperLeg")]
    shin = rig.pose.bones[_bone(side, "LowerLeg")]
    foot = rig.pose.bones[_bone(side, "Foot")]
    toes = rig.pose.bones.get(_bone(side, "Toes"))

    hip = thigh.head.copy()
    l1 = thigh.length
    l2 = shin.length
    target = Vector(ankle)
    vec = target - hip
    dist = vec.length
    if dist < 1e-5:
        return None
    reach = (l1 + l2) * 0.998
    if dist > reach:
        target = hip + vec.normalized() * reach
        vec = target - hip
        dist = vec.length
    dirn = vec.normalized()

    # knee angle by the law of cosines, then swing the thigh off the hip->ankle line by the
    # angle that puts the knee on it
    cos_hip = (l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist)
    cos_hip = max(-1.0, min(1.0, cos_hip))
    a_hip = math.acos(cos_hip)

    # the knee breaks forward, so pick a bend plane from the forward axis and the leg line
    s = 1.0 if side == "L" else -1.0
    forward = Vector((knee_out * s, -1.0, 0.0)).normalized()
    side_axis = dirn.cross(forward)
    if side_axis.length < 1e-4:
        side_axis = dirn.cross(Vector((1.0, 0.0, 0.0)))
    side_axis.normalize()
    knee_dir = (dirn * math.cos(a_hip)) + (side_axis * math.sin(a_hip))
    knee = hip + knee_dir * l1

    def frame(y_axis, origin, ref_z):
        y = y_axis.normalized()
        z = ref_z - y * ref_z.dot(y)
        if z.length < 1e-4:
            z = Vector((0.0, 0.0, 1.0)) - y * y.z
        z.normalize()
        x = y.cross(z)
        m = Matrix(((x.x, y.x, z.x, origin.x),
                    (x.y, y.y, z.y, origin.y),
                    (x.z, y.z, z.z, origin.z),
                    (0.0, 0.0, 0.0, 1.0)))
        return m

    # keep each bone's own roll by reusing its rest Z axis as the reference
    rest_t = thigh.bone.matrix_local.to_3x3()
    rest_s = shin.bone.matrix_local.to_3x3()
    rest_f = foot.bone.matrix_local.to_3x3()
    ref_t = (rig.matrix_world.to_3x3() @ rest_t.col[2]).normalized()
    ref_s = ref_t
    ref_f = (rig.matrix_world.to_3x3() @ rest_f.col[2]).normalized()

    # Each assignment reads its parent's matrix, and a pose matrix is only re-evaluated when the
    # depsgraph runs: writing thigh, shin and foot back to back solves the shin off the *old* thigh
    # and the foot off the old shin, which lands the boot half a metre from its target. Update
    # between the three or the solve is fiction.
    thigh.matrix = frame(knee - hip, hip, ref_t)
    bpy.context.view_layer.update()
    shin.matrix = frame(target - knee, knee, ref_s)
    bpy.context.view_layer.update()
    # the foot points along the sole: its rest Y is the ankle->toe line, pitched by foot_pitch
    # (positive = toe down). The ankle-height arithmetic above trusts this sign, so getting it
    # backwards plants the boot through the floor by whatever the roll angle is worth - 29 mm at a
    # heel strike, 40 mm at a toe-off.
    p = math.radians(foot_pitch)
    rest_fwd = (rest_f.col[1]).normalized()
    up = (rest_f.col[2]).normalized()
    fwd = (rest_fwd * math.cos(p)) - (up * math.sin(p))
    fwd = (rig.matrix_world.to_3x3() @ fwd).normalized()
    foot.matrix = frame(fwd, target, ref_f)
    bpy.context.view_layer.update()
    if toes is not None:
        toes.rotation_mode = 'QUATERNION'
        toes.rotation_quaternion = Quaternion((1.0, 0.0, 0.0), math.radians(toe_deg))
    return thigh.matrix.copy(), shin.matrix.copy(), foot.matrix.copy()


def sole_height(rig, side):
    """Lowest point of a boot's sole in armature space - the check that the IK put it on the floor."""
    foot = rig.pose.bones[_bone(side, "Foot")]
    m = foot.matrix
    # the boot's sole corners relative to the ankle, in the foot bone's own space
    pts = []
    for y, z in ((0.075, -0.23), (-0.075, -0.23), (-0.19, -0.23), (0.06, -0.20)):
        p = m @ Vector((0.0, -y, z))
        pts.append(p.z)
    return min(pts)


# The sole the standard places feet for is four points on the floor - 7.5 cm behind the ankle, 2 cm
# behind, 13 cm ahead and 19 cm ahead - measured off the boot in its own rest pose. `sole_floor()`
# reports the same four points on the live pose, which is what a probe (and the validator, out of the
# exported .glb) needs to prove a planted boot is actually on the floor.
SOLE_FORE = (-0.075, -0.02, 0.13, 0.19)


def sole_floor(rig, side):
    """Lowest of the boot's four sole points, in world height above the floor, for the current pose."""
    foot = rig.pose.bones[_bone(side, "Foot")]
    rest = foot.bone.matrix_local
    ankle = rest.translation
    toes = rig.data.bones.get(_bone(side, "Toes"))
    tip = toes.head_local if toes is not None else (ankle + Vector((0.0, -0.10, 0.0)))
    u = Vector((tip.x - ankle.x, tip.y - ankle.y, 0.0))
    u = u.normalized() if u.length > 1e-6 else Vector((0.0, -1.0, 0.0))
    posed = rig.matrix_world @ foot.matrix @ rest.inverted()
    return min((posed @ Vector((ankle.x + u.x * f, ankle.y + u.y * f, 0.0))).z for f in SOLE_FORE)
