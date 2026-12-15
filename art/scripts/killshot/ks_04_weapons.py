# Stage 4 (preview): bring the weapons in, solve the aim poses, close the fingers on the grips,
# and report intersections. Everything here is replicated at runtime by Godot (BoneAttachment3D).
import bpy, math
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree
C = bpy.data.collections
PREV = C.get("Weapon_Preview") or bpy.data.collections.new("Weapon_Preview")
if PREV.name not in [c.name for c in bpy.context.scene.collection.children]:
    bpy.context.scene.collection.children.link(PREV)
def append_weapon(blend, colname):
    if C.get(colname): return C[colname]
    with bpy.data.libraries.load(blend, link=False) as (src, dst): dst.collections = [colname]
    col = dst.collections[0]; PREV.children.link(col); return col
PISTOL = append_weapon(REPO + "/art/blender/pistol.blend", "Pistol")
RIFLE = append_weapon(REPO + "/art/blender/rifle.blend", "Rifle")
def wroot(col): return [o for o in col.objects if o.parent is None and o.name.split(".")[0].endswith("_Body")][0]
def child(col, name):
    for o in col.all_objects:
        if o.name.split(".")[0] == name: return o
def weapon_meshes(col): return [o for o in col.all_objects if o.type == 'MESH']
def place_weapon(col, marker, world):
    r = wroot(col); bpy.context.view_layer.update()
    rel = r.matrix_world.inverted() @ child(col, marker).matrix_world
    r.matrix_world = world @ rel.inverted(); bpy.context.view_layer.update()
def hide_weapon(col, hide):
    wroot(col).matrix_world = Matrix.Translation((60 if hide else 0, 0, 0))
    bpy.context.view_layer.update()
def attach(col, side, marker="Grip"):
    place_weapon(col, marker, O[side + "Hand_Grip"].matrix_world)
def socket_shift(side, col, marker, offset_local):
    s = O[side + "Hand_Grip"]; bpy.context.view_layer.update()
    place_weapon(col, marker, s.matrix_world @ Matrix.Translation(offset_local))
def align_hand(side, col, marker="Grip", fwd=(0, -1, 0), up=(0, 0, 1), iters=8, gain=0.45):
    tg = Vector(fwd).normalized(); tu = Vector(up).normalized(); tu = (tu - tg*tu.dot(tg)).normalized()
    hb = RIG.pose.bones[side + "Hand"]
    for _ in range(iters):
        bpy.context.view_layer.update()
        m = child(col, marker).matrix_world.to_3x3()
        f = (-m.col[1]).normalized(); u = m.col[2].normalized()
        q_f = f.rotation_difference(tg)
        u1 = q_f @ u; u1 = (u1 - tg*u1.dot(tg)).normalized()
        Q = u1.rotation_difference(tu) @ q_f
        if Q.angle < R(0.3): break
        Qh = Matrix.Rotation(Q.angle*gain, 3, Q.axis)
        M = hb.matrix.copy()
        hb.matrix = Matrix.Translation(M.translation) @ (Qh @ M.to_3x3()).to_4x4()
        bpy.context.view_layer.update()
        place_weapon(col, marker, O[side + "Hand_Grip"].matrix_world)   # the weapon follows the socket
    bpy.context.view_layer.update()
def hand_for_socket(side, target_world):
    """World matrix the Hand bone needs so its grip socket lands on target_world."""
    s = O[side + "Hand_Grip"]; hb = RIG.pose.bones[side + "Hand"]; bpy.context.view_layer.update()
    hand_w = RIG.matrix_world @ hb.matrix
    rel = hand_w.inverted() @ s.matrix_world
    return target_world @ rel.inverted()
def arm_ik(side, wrist_world, hand_rot, pole):
    """Two-bone IK: wrist onto wrist_world with the elbow toward pole; hand gets hand_rot (3x3 world)."""
    A = RIG.matrix_world; Ai = A.inverted()
    ub, lb, hb = (RIG.pose.bones[side + n] for n in ("UpperArm", "LowerArm", "Hand"))
    l1 = (lb.bone.head_local - ub.bone.head_local).length; l2 = (hb.bone.head_local - lb.bone.head_local).length
    S = Ai @ (A @ ub.head); Wt = Ai @ Vector(wrist_world); p = Ai.to_3x3() @ Vector(pole)
    d = min((Wt - S).length, l1 + l2 - 1e-4); u = (Wt - S).normalized()
    a = (l1*l1 - l2*l2 + d*d)/(2*d); h = math.sqrt(max(l1*l1 - a*a, 0))
    v = (p - p.dot(u)*u).normalized(); E = S + u*a + v*h; W = S + u*d
    n = (E - S).cross(W - E).normalized(); zs = -1 if side == "Left" else 1
    def setm(pb, head, y, z):
        y = y.normalized(); x = y.cross(z).normalized(); z = x.cross(y)
        pb.matrix = Matrix.Translation(head) @ Matrix((x, y, z)).transposed().to_4x4(); bpy.context.view_layer.update()
    setm(ub, S, E - S, n*zs); setm(lb, E, W - E, n*zs)
    hr = Ai.to_3x3() @ hand_rot
    hb.matrix = Matrix.Translation(W) @ hr.to_4x4(); bpy.context.view_layer.update()
def weapon_bvh(col):
    dg = bpy.context.evaluated_depsgraph_get(); vs = []; ps = []
    for o in weapon_meshes(col):
        ev = o.evaluated_get(dg); me = ev.to_mesh(); off = len(vs)
        vs += [o.matrix_world @ v.co for v in me.vertices]; ps += [tuple(i + off for i in p.vertices) for p in me.polygons]; ev.to_mesh_clear()
    return BVHTree.FromPolygons(vs, ps)
def parts_of(bones): return [o for o in body_parts() if o["bone"] in bones]
def close_fingers(side, col, step=3, limits=((95, 100, 80), (60, 70, 60)), margin=1):
    """Curl each joint from the fist downward until the segment would enter the weapon."""
    T = weapon_bvh(col); s = 1 if side == "Left" else -1
    def hits(bones):
        bpy.context.view_layer.update(); dg = bpy.context.evaluated_depsgraph_get()
        return any(world_bvh(o, dg).overlap(T) for o in parts_of(bones))
    for F in ("Index", "Middle", "Ring", "Little"):
        chain = [side + F + k for k in ("Proximal", "Intermediate", "Distal")]
        for i, bn in enumerate(chain):
            pb = RIG.pose.bones[bn]; inv = pb.bone.matrix_local.to_3x3().inverted(); a = limits[0][i]
            while a > 0:
                pb.rotation_quaternion = Quaternion(inv @ Vector(Y), R(s*a))
                if not hits(chain[i:]): break
                a -= step
            pb.rotation_quaternion = Quaternion(inv @ Vector(Y), R(s*max(a - margin, 0)))
    chain = [side + k for k in ("ThumbMetacarpal", "ThumbProximal", "ThumbDistal")]
    for i, bn in enumerate(chain):
        pb = RIG.pose.bones[bn]; inv = pb.bone.matrix_local.to_3x3().inverted(); a = limits[1][i]
        while a > 0:
            pb.rotation_quaternion = Quaternion(inv @ Vector(X), R(a))
            if not hits(chain[i:]): break
            a -= step
        pb.rotation_quaternion = Quaternion(inv @ Vector(X), R(max(a - margin, 0)))
    bpy.context.view_layer.update()
def weapon_contacts(col):
    T = weapon_bvh(col); dg = bpy.context.evaluated_depsgraph_get()
    return [o.name for o in body_parts() if world_bvh(o, dg).overlap(T)]
def pec_anchor():
    o = O["Chest_Pec_Plate_R"]; bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for v in o.data.vertices]
    return Vector((sum(p.x for p in pts)/len(pts), min(p.y for p in pts), sum(p.z for p in pts)/len(pts)))
PISTOL_AIM = {"Head": [(X, 6), (Z, -8)], "Neck": [(X, 2)], "Spine": [(Z, 8)], "UpperChest": [(Z, 6)],
              "RightShoulder": [(Z, 6)], "RightUpperArm": [(Z, 58), (Y, -16)], "RightLowerArm": [(Z, 22)],
              "LeftUpperArm": [(Y, 66), (Z, -14)], "LeftLowerArm": [(Z, -38)],
              "LeftUpperLeg": [(Y, -8)], "RightUpperLeg": [(Y, 8)], "LeftFoot": [(Y, 8)], "RightFoot": [(Y, -8)]}
def pose_pistol_aim():
    p = dict(PISTOL_AIM); p.update(RELAX("Left")); set_pose(p); ground()
    hide_weapon(RIFLE, True); attach(PISTOL, "Right")
    align_hand("Right", PISTOL); attach(PISTOL, "Right")
    close_fingers("Right", PISTOL)
    return "Right"
RIFLE_AIM = {"Spine": [(Z, 10)], "UpperChest": [(Z, 8)], "Head": [(X, 8), (Z, -6)], "Neck": [(X, 2)],
             "LeftShoulder": [(Z, -10)], "RightShoulder": [(Z, 0)], "RightUpperArm": [(Z, 58), (Y, -14)], "RightLowerArm": [(Z, 40)],
             "LeftUpperLeg": [(Y, -10), (X, -4)], "RightUpperLeg": [(Y, 10), (X, 6)],
             "LeftFoot": [(Y, 10)], "RightFoot": [(Y, -10)], "LeftLowerLeg": [(X, 6)], "RightLowerLeg": [(X, 4)]}
def pose_rifle_aim():
    """Rifle across the chest, stock at the right shoulder, support hand on the handguard."""
    set_pose(RIFLE_AIM); ground()
    hide_weapon(PISTOL, True); hide_weapon(RIFLE, False)
    child(RIFLE, "Grip_Support").location.y = (700 - 735)*0.0011
    a = pec_anchor()
    place_weapon(RIFLE, "Stock_Shoulder", Matrix.Translation(a + Vector((0.02, 0.0, 0.02))) @ Matrix.Rotation(R(45), 4, 'Z'))
    for side, m, pole in (("Right", "Grip", (-0.7, 0.4, -0.9)), ("Left", "Grip_Support", (0.9, 0.5, -0.6))):
        tgt = child(RIFLE, m).matrix_world.copy()
        for _ in range(2):
            hw = hand_for_socket(side, tgt)
            arm_ik(side, hw.translation, hw.to_3x3(), pole)
        close_fingers(side, RIFLE)
    return "Left"
