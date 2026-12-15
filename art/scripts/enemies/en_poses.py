"""Rig tests for the WARDEN cast: deep squat, arms overhead, aim with its own weapon.

Also reports BVH penetration per pose and renders the proof sheets.
"""
import bpy, os, math, json
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

R = math.radians
SHOTS = os.path.expanduser("~/.capy/work/pp1/shots")
os.makedirs(SHOTS, exist_ok=True)

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def rot(rig, bone, axis, deg):
    """Rotate a pose bone about a world axis, relative to its rest pose."""
    pb = rig.pose.bones[bone]
    pb.rotation_mode = 'QUATERNION'
    Rl = pb.bone.matrix_local.to_3x3()
    q = (Rl.inverted() @ Matrix.Rotation(R(deg), 3, axis) @ Rl).to_quaternion()
    pb.rotation_quaternion = pb.rotation_quaternion @ q


def reset(rig):
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)


def fingers(rig, side, curl=(20, 20, 20)):
    B = 'Left' if side == 'L' else 'Right'
    for f in ('Index', 'Middle', 'Ring', 'Little'):
        for i, seg in enumerate(('Proximal', 'Intermediate', 'Distal')):
            rot(rig, "%s%s%s" % (B, f, seg), X, curl[i] * (1 if side == 'L' else 1))


def ground(rig, objs):
    for _ in range(2):
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        z = 1e9
        for o in objs:
            ev = o.evaluated_get(dg)
            me = ev.to_mesh()
            z = min(z, min((o.matrix_world @ v.co).z for v in me.vertices))
            ev.to_mesh_clear()
        pb = rig.pose.bones["Hips"]
        hb = rig.data.bones["Hips"]
        pb.location = pb.location + hb.matrix_local.to_3x3().inverted() @ Vector((0, 0, -z))
    bpy.context.view_layer.update()


POSES = {}


def _bdir(rig, bone):
    pb = rig.pose.bones[bone]
    return (pb.matrix.to_3x3() @ Vector((0, 1, 0))).normalized()


def point_dir(rig, bone, world_dir):
    bpy.context.view_layer.update()
    q = _bdir(rig, bone).rotation_difference(Vector(world_dir).normalized())
    rot_add(rig, bone, q)


def rest_dir(rig, bone):
    b = rig.data.bones[bone]
    return (b.tail_local - b.head_local).normalized()


def pose_squat(rig, S):
    for side, sgn in (('L', 1), ('R', -1)):
        B = 'Left' if sgn > 0 else 'Right'
        rot(rig, B + 'UpperLeg', X, -96)
        rot(rig, B + 'UpperLeg', Z, 8 * sgn)
        rot(rig, B + 'LowerLeg', X, 120)
        point_dir(rig, B + 'Foot', rest_dir(rig, B + 'Foot'))
        rot(rig, B + 'UpperArm', Z, -62 * sgn)
        rot(rig, B + 'LowerArm', X, -34)
        rot(rig, B + 'UpperArm', Y, 16 * sgn)
        fingers(rig, side, (26, 24, 22))
    rot(rig, 'Spine', X, 14)
    rot(rig, 'Chest', X, 6)
    rot(rig, 'Neck', X, -16)
    rot(rig, 'Head', X, -14)


def pose_overhead(rig, S):
    for side, sgn in (('L', 1), ('R', -1)):
        B = 'Left' if sgn > 0 else 'Right'
        rot(rig, B + 'Shoulder', Z, -12 * sgn)
        point_dir(rig, B + 'UpperArm', (0.30 * sgn, -0.30, 0.90))
        point_dir(rig, B + 'LowerArm', (0.16 * sgn, -0.22, 0.96))
        point_dir(rig, B + 'Hand', (0.10 * sgn, -0.16, 0.98))
        fingers(rig, side, (8, 8, 8))
    rot(rig, 'Head', X, -8)


def pose_idle(rig, S):
    """Combat idle: weapon-height arms, slight crouch, head turned."""
    for side, sgn in (('L', 1), ('R', -1)):
        B = 'Left' if sgn > 0 else 'Right'
        rot(rig, B + 'UpperLeg', X, -8)
        rot(rig, B + 'LowerLeg', X, 12)
        point_dir(rig, B + 'Foot', rest_dir(rig, B + 'Foot'))
        rot(rig, B + 'UpperArm', Z, -34 * sgn)
        rot(rig, B + 'UpperArm', Y, 58 * sgn)
        rot(rig, B + 'LowerArm', Z, -46 * sgn)
        rot(rig, B + 'LowerArm', X, -18)
        fingers(rig, side, (28, 34, 26))
    rot(rig, 'Spine', X, 5)
    rot(rig, 'Chest', Z, 6)
    rot(rig, 'Head', Z, -16)


def pose_aim(rig, S, weapon_len=0.9):
    # right hand on the grip, left hand supporting the fore-end (IK once the weapon is seated)
    rot(rig, 'RightUpperArm', Z, 84)
    rot(rig, 'RightUpperArm', Y, -6)
    rot(rig, 'RightLowerArm', Z, 26)
    rot(rig, 'RightLowerArm', X, -14)
    rot(rig, 'RightHand', Z, 6)
    fingers(rig, 'R', (30, 46, 34))
    fingers(rig, 'L', (34, 40, 30))
    rot(rig, 'Spine', Z, -10)
    rot(rig, 'Chest', Z, -8)
    rot(rig, 'Neck', Z, 14)
    rot(rig, 'Head', Z, 16)
    rot(rig, 'Head', X, 4)


def support_hand(rig, fore_point, pole=(0.35, -0.55, 0.55)):
    two_bone_ik(rig, 'LeftUpperArm', 'LeftLowerArm', fore_point, pole)


def attach(weapon, rig, side='Right', along=0.050, roll=0.0, grip_local=(0, 0.085, -0.020),
           level=True, pitch=-2.0):
    """Seat the weapon's Grip marker in the palm and level its barrel."""
    hand = rig.pose.bones[side + 'Hand']
    rest = rig.data.bones[side + 'Hand'].matrix_local.to_3x3()
    if side == 'Right':
        desired = Matrix(((0, 1, 0), (-1, 0, 0), (0, 0, 1)))
    else:
        desired = Matrix(((0, -1, 0), (1, 0, 0), (0, 0, 1)))
    off = (rest.inverted() @ desired).to_4x4()
    palm = hand.matrix @ Vector((0, along, 0))
    Rm = (hand.matrix.to_3x3() @ off.to_3x3() @ Matrix.Rotation(R(roll), 3, 'Y')).to_4x4()
    M = Matrix.Translation(palm) @ Rm @ Matrix.Translation(Vector(grip_local) * -1)
    if level:
        fw = (M.to_3x3() @ Vector((0, -1, 0))).normalized()
        flat = Vector((fw.x, fw.y, 0))
        if flat.length > 1e-4:
            flat.normalize()
            ang = math.degrees(fw.angle(flat))
            axis = fw.cross(flat)
            if axis.length > 1e-5:
                axis.normalize()
                L = Matrix.Translation(palm) @ Matrix.Rotation(R(-ang), 4, axis) @ \
                    Matrix.Translation(-palm)
                M = L @ M
        M = Matrix.Translation(palm) @ Matrix.Rotation(R(pitch), 4, Vector((1, 0, 0))) @ \
            Matrix.Translation(-palm) @ M
    weapon.matrix_world = M




def _q_local(rig, bone, q_world):
    Rl = rig.data.bones[bone].matrix_local.to_3x3()
    return (Rl.inverted() @ q_world.to_matrix() @ Rl).to_quaternion()


def rot_add(rig, bone, q_world):
    pb = rig.pose.bones[bone]
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = pb.rotation_quaternion @ _q_local(rig, bone, q_world)


def _head(pb):
    return pb.matrix.translation.copy()


def _tail(pb):
    return pb.matrix.translation + pb.matrix.col[1].to_3d() * pb.bone.length


def two_bone_ik(rig, upper, fore, target, pole):
    """Analytic 2-bone IK in world space; pole steers the joint plane."""
    bpy.context.view_layer.update()
    A, B = rig.pose.bones[upper], rig.pose.bones[fore]
    pA, pB, pC = _head(A), _head(B), _tail(B)
    L1, L2 = (pB - pA).length, (pC - pB).length
    T = Vector(target)
    v = T - pA
    d = min(max(v.length, abs(L1 - L2) + 1e-3), L1 + L2 - 1e-3)
    dirv = v.normalized()
    # elbow position by law of cosines
    cosA = (L1 * L1 + d * d - L2 * L2) / (2 * L1 * d)
    cosA = max(-1.0, min(1.0, cosA))
    sinA = math.sqrt(max(0.0, 1 - cosA * cosA))
    pv = (Vector(pole) - pA)
    pv = pv - dirv * pv.dot(dirv)
    if pv.length < 1e-5:
        pv = dirv.cross(Vector((0, 0, 1)))
    pv.normalize()
    E = pA + dirv * (L1 * cosA) + pv * (L1 * sinA)
    q1 = (pB - pA).rotation_difference(E - pA)
    rot_add(rig, upper, q1)
    bpy.context.view_layer.update()
    B = rig.pose.bones[fore]
    pC2 = _tail(B)
    E2 = _head(B)
    q2 = (pC2 - E2).rotation_difference(T - E2)
    rot_add(rig, fore, q2)
    bpy.context.view_layer.update()

def report_penetration(rig, objs):
    """Cross-bone penetration report (evaluated pose)."""
    dg = bpy.context.evaluated_depsgraph_get()
    data = []
    for o in objs:
        if "Decal" in o.name:
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        vs = [o.matrix_world @ v.co for v in me.vertices]
        ps = [tuple(p.vertices) for p in me.polygons]
        ev.to_mesh_clear()
        data.append((o, vs, ps))
    bones = rig.data.bones
    hits = []
    for i in range(len(data)):
        for j in range(i + 1, len(data)):
            a, va, pa = data[i]
            b, vb, pb = data[j]
            if a["bone"] == b["bone"]:
                continue
            # joint balls may touch the bones whose heads they share
            ok = False
            for src, dst in ((a, b), (b, a)):
                bn = src["bone"]
                if bn in bones:
                    B = bones[bn]
                    allowed = {B.name}
                    if B.parent:
                        allowed.add(B.parent.name)
                    allowed |= {x.name for x in bones if (x.head_local - B.head_local).length < 1e-4}
                    if dst["bone"] in allowed and ("Ball" in src.name or "Cup" in src.name
                                                   or "Joint" in src.name):
                        ok = True
            if ok:
                continue
            # parent/child overlap that sits inside the shared joint is allowed
            ba, bb = bones.get(a["bone"]), bones.get(b["bone"])
            if ba and bb and (ba.parent == bb or bb.parent == ba):
                kid = ba if ba.parent == bb else bb
                jp = kid.head_local
                near = min(min((p - jp).length for p in va[::4]),
                           min((p - jp).length for p in vb[::4]))
                if near < 0.13:
                    continue
            ta = BVHTree.FromPolygons(va, pa, epsilon=0.0)
            tb = BVHTree.FromPolygons(vb, pb, epsilon=0.0)
            ov = ta.overlap(tb)
            if ov:
                depth = 0.0
                for pt in vb[::3]:
                    loc, n, idx, d = ta.find_nearest(pt)
                    if loc is not None and (pt - loc).dot(n) < 0:
                        depth = max(depth, d)
                if depth > 0.0015:
                    hits.append((a.name, b.name, round(depth * 1000, 1)))
    return hits
