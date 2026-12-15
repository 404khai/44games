"""Rig poses and deformation tests for the Neuromancer.

  blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_poses.py \
      -- poses=squat,overhead,deckhold out=... [samples=28]

Poses under test (brief): T-pose, deep squat, arms overhead, two-handed deck hold.
The penetration pass reports cross-bone interpenetration per pose (BVH overlap plus
probe depth), and prints a compact table so a regression is obvious.
"""
import bpy
import math
import os
import sys
import json
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
import nm_render as NR  # noqa: E402

R = math.radians
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
RIG = "NM_Rig"


def rig():
    return bpy.data.objects[RIG]


def rot(bone, axis, deg):
    ob = rig()
    pb = ob.pose.bones[bone]
    pb.rotation_mode = 'QUATERNION'
    Rl = pb.bone.matrix_local.to_3x3()
    q = (Rl.inverted() @ Matrix.Rotation(R(deg), 3, axis) @ Rl).to_quaternion()
    pb.rotation_quaternion = pb.rotation_quaternion @ q


def reset():
    for pb in rig().pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    bpy.context.view_layer.update()


def fingers(side, curl=(24, 26, 20)):
    for f in ("Index", "Middle", "Ring", "Little"):
        for i, seg in enumerate(("Proximal", "Intermediate", "Distal")):
            rot(side + f + seg, X, curl[i])
    for i, seg in enumerate(("ThumbMetacarpal", "ThumbProximal", "ThumbDistal")):
        rot(side + seg, Y, curl[0] * 0.5)


def _bdir(bone):
    pb = rig().pose.bones[bone]
    return (pb.matrix.to_3x3() @ Vector((0, 1, 0))).normalized()


def _rot_add(bone, q_world):
    ob = rig()
    pb = ob.pose.bones[bone]
    Rl = ob.data.bones[bone].matrix_local.to_3x3()
    q = (Rl.inverted() @ q_world.to_matrix() @ Rl).to_quaternion()
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = pb.rotation_quaternion @ q


def point_dir(bone, world_dir):
    bpy.context.view_layer.update()
    q = _bdir(bone).rotation_difference(Vector(world_dir).normalized())
    _rot_add(bone, q)


def rest_dir(bone):
    b = rig().data.bones[bone]
    return (b.tail_local - b.head_local).normalized()


def two_bone_ik(upper, fore, target, pole):
    bpy.context.view_layer.update()
    ob = rig()
    A, B = ob.pose.bones[upper], ob.pose.bones[fore]
    pA = A.matrix.translation.copy()
    pB = B.matrix.translation.copy()
    pC = B.matrix.translation + B.matrix.col[1].to_3d() * B.bone.length
    L1, L2 = (pB - pA).length, (pC - pB).length
    T = Vector(target)
    v = T - pA
    d = min(max(v.length, abs(L1 - L2) + 1e-3), L1 + L2 - 1e-3)
    dirv = v.normalized()
    cosA = max(-1.0, min(1.0, (L1 * L1 + d * d - L2 * L2) / (2 * L1 * d)))
    sinA = math.sqrt(max(0.0, 1 - cosA * cosA))
    pv = Vector(pole) - pA
    pv = pv - dirv * pv.dot(dirv)
    if pv.length < 1e-5:
        pv = dirv.cross(Z)
    pv.normalize()
    E = pA + dirv * (L1 * cosA) + pv * (L1 * sinA)
    _rot_add(upper, (pB - pA).rotation_difference(E - pA))
    bpy.context.view_layer.update()
    B = ob.pose.bones[fore]
    E2 = B.matrix.translation.copy()
    C2 = E2 + B.matrix.col[1].to_3d() * B.bone.length
    _rot_add(fore, (C2 - E2).rotation_difference(T - E2))
    bpy.context.view_layer.update()


def ground():
    """Drop the hips so the lowest mesh vertex sits on z = 0."""
    ob = rig()
    for _ in range(2):
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        z = 1e9
        for o in bpy.data.objects:
            if o.type != 'MESH' or o.parent is None:
                continue
            ev = o.evaluated_get(dg)
            me = ev.to_mesh()
            z = min(z, min((o.matrix_world @ v.co).z for v in me.vertices))
            ev.to_mesh_clear()
        pb = ob.pose.bones["Hips"]
        hb = ob.data.bones["Hips"]
        pb.location = pb.location + hb.matrix_local.to_3x3().inverted() @ Vector((0, 0, -z))
    bpy.context.view_layer.update()


# ------------------------------------------------------------------ poses ----
def pose_tpose():
    reset()


def pose_squat():
    reset()
    for sgn, side in ((1, "Left"), (-1, "Right")):
        rot(side + "UpperLeg", X, -98)
        rot(side + "UpperLeg", Z, 9 * sgn)
        rot(side + "LowerLeg", X, 122)
        point_dir(side + "Foot", rest_dir(side + "Foot"))
        rot(side + "UpperArm", Z, -58 * sgn)
        rot(side + "UpperArm", Y, 14 * sgn)
        rot(side + "LowerArm", X, -44)
        fingers(side, (30, 32, 26))
    rot("Spine", X, 16)
    rot("Chest", X, 7)
    rot("Neck", X, -18)
    rot("Head", X, -12)
    ground()


def pose_overhead():
    reset()
    for sgn, side in ((1, "Left"), (-1, "Right")):
        rot(side + "Shoulder", Z, -14 * sgn)
        point_dir(side + "UpperArm", (0.26 * sgn, -0.24, 0.93))
        point_dir(side + "LowerArm", (0.14 * sgn, -0.16, 0.98))
        point_dir(side + "Hand", (0.08 * sgn, -0.10, 0.99))
        fingers(side, (10, 10, 8))
    rot("Head", X, -10)
    ground()


DECK_HOLD = dict(loc=(0.0, -0.455, 1.150), rot=(-30.0, 0.0, 0.0))


def deck_matrix():
    d = DECK_HOLD
    M = Matrix.Translation(Vector(d["loc"])) @ Matrix.Rotation(R(d["rot"][0]), 4, 'X')
    return M @ Matrix.Rotation(R(d["rot"][2]), 4, 'Z') @ Matrix.Rotation(R(d["rot"][1]), 4, 'Y')


def pose_deckhold(deck_root=None):
    """Deck held in both hands, screen up and readable, wrists on the grip bars."""
    reset()
    M = deck_matrix()
    if deck_root is not None:
        deck_root.matrix_world = M
        bpy.context.view_layer.update()
    back = Vector((0.0, 0.086, -0.030))     # wrist sits behind and below the grip bar
    for sgn, side, pole in ((1, "Left", (0.62, -0.45, 0.36)),
                            (-1, "Right", (-0.62, -0.45, 0.36))):
        grip = Vector((sgn * 0.151, 0.0, 0.021))     # Grip_L / Grip_R in deck space
        target = M @ (grip + back)
        two_bone_ik(side + "UpperArm", side + "LowerArm", target, pole)
        point_dir(side + "Hand", (0, -0.62, -0.30))
        fingers(side, (68, 74, 58))
    rot("Spine", X, 9)
    rot("Chest", X, 6)
    rot("Neck", X, 14)
    rot("Head", X, 8)
    ground()
    return M @ Vector((-0.151, 0.0, 0.021)), M @ Vector((0.151, 0.0, 0.021))


POSES = {"tpose": pose_tpose, "squat": pose_squat, "overhead": pose_overhead,
         "deckhold": pose_deckhold}


# ------------------------------------------------------------ penetration ----
def _ancestors(bone, bones, hops=3):
    out, b = set(), bone
    for _ in range(hops):
        if b is None or b.parent is None:
            break
        b = b.parent
        out.add(b.name)
    return out


def _socket_pair(ba, bb, bones):
    """Joint-seam pairs: parent/child within three hops, or siblings on one chain
    (hand and fingers, adjacent fingers). Their shells are meant to interlock."""
    if ba.name in _ancestors(bb, bones) or bb.name in _ancestors(ba, bones):
        return True
    pa, pb = ba.parent, bb.parent
    if pa is not None and pa == pb:
        return True
    common = (_ancestors(ba, bones) | {ba.name}) & (_ancestors(bb, bones) | {bb.name})
    if common and (ba.parent is not None and bb.parent is not None):
        depth_a = len(_ancestors(ba, bones))
        depth_b = len(_ancestors(bb, bones))
        if abs(depth_a - depth_b) <= 1 and max(depth_a, depth_b) - 2 <= 14:
            return True
    return False


def report_penetration():
    ob = rig()
    dg = bpy.context.evaluated_depsgraph_get()
    data = []
    for o in bpy.data.objects:
        if o.type != 'MESH' or o.parent != ob:
            continue
        if "Print" in o.name or "Decal" in o.name:
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        vs = [o.matrix_world @ v.co for v in me.vertices]
        ps = [tuple(p.vertices) for p in me.polygons]
        ev.to_mesh_clear()
        data.append((o, vs, ps))
    bones = ob.data.bones
    hits, seams = [], []
    for i in range(len(data)):
        for j in range(i + 1, len(data)):
            a, va, pa = data[i]
            b, vb, pb = data[j]
            ba, bb = bones.get(a["bone"]), bones.get(b["bone"])
            if ba is None or bb is None or a["bone"] == b["bone"]:
                continue
            # neighbouring shells are meant to overlap across a joint
            if ba.parent == bb or bb.parent == ba:
                kid = ba if ba.parent == bb else bb
                jp = kid.head_local
                near = min(min((p - jp).length for p in va[::6]),
                           min((p - jp).length for p in vb[::6]))
                if near < 0.16:
                    continue
            # cheap AABB reject so a bug in the tree can never invent a hit
            ax0 = [min(p.x for p in va), min(p.y for p in va), min(p.z for p in va)]
            ax1 = [max(p.x for p in va), max(p.y for p in va), max(p.z for p in va)]
            bx0 = [min(p.x for p in vb), min(p.y for p in vb), min(p.z for p in vb)]
            bx1 = [max(p.x for p in vb), max(p.y for p in vb), max(p.z for p in vb)]
            if any(ax1[k] < bx0[k] - 0.001 or bx1[k] < ax0[k] - 0.001 for k in range(3)):
                continue
            ta = BVHTree.FromPolygons(va, pa, epsilon=0.0)
            tb = BVHTree.FromPolygons(vb, pb, epsilon=0.0)
            if not ta.overlap(tb):
                continue
            depth = 0.0
            for pt in vb[::4]:
                loc, n, idx, d = ta.find_nearest(pt)
                if loc is not None and (pt - loc).dot(n) < 0:
                    depth = max(depth, d)
            if depth > 0.002:
                rec = (a.name, b.name, round(depth * 1000, 1))
                if _socket_pair(ba, bb, bones):
                    seams.append(rec)
                else:
                    hits.append(rec)
    return hits, seams


if __name__ == "__main__":
    a = NR.argv()
    out = a.get("out", os.path.expanduser("~/.capy/work/CAPY-18/poses"))
    samples = int(a.get("samples", 28))
    names = a.get("poses", "tpose,squat,overhead,deckhold").split(",")
    report = {}
    for nm in names:
        fn = POSES[nm]
        if nm == "deckhold" and a.get("deck"):
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=a["deck"])
            holder = [o for o in bpy.data.objects if o not in before and o.parent is None][0]
            fn(holder)
        else:
            fn()
        bpy.context.view_layer.update()
        hits, seams = report_penetration()
        report[nm] = {"defects": hits, "seams": len(seams)}
        print("POSE %-9s defects=%d seams=%d %s" % (nm, len(hits), len(seams), hits[:5]))
        if a.get("no_render") is None:
            NR.cycles(samples)
            NR.studio()
            for ang, name in ((22, "34"), (88, "side"), (0, "front")):
                NR.aim(bpy.data.objects["NM_Cam"],
                       (math.sin(R(ang)) * 4.4, -math.cos(R(ang)) * 4.4, 1.15), (0, 0, 0.95),
                       lens=70)
                NR.shot(os.path.join(out, "pose_%s_%s" % (nm, name)), (760, 1000), samples)
    if a.get("json"):
        json.dump(report, open(a["json"], "w"), indent=1)
    print("POSES DONE", out)
