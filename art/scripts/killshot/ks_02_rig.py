# Stage 2: T-pose, scale to game size, bake every part to world space (applied transforms),
# build the SkeletonProfileHumanoid armature and rigid-bind each part 100% to one bone.
import bpy, bmesh, math
from mathutils import Vector, Matrix
O = bpy.data.objects; C = bpy.data.collections
SCALE = 0.67
ROOT = O["Robot_Root"]
SIDES = (("R", -1, "Right"), ("L", 1, "Left"))

# ---- thumbs rebuilt as 3 segments (metacarpal / proximal / distal) to match the profile
for s, sx, _ in SIDES:
    rm(f"Thumb_{s}_Base")
    hd = O[f"Hand_{s}_Pivot"]
    b = empty(f"Thumb_{s}_Base", hd, (0.012*sx, -0.060, -0.02), (-42, 0, 0), 0.01, C["Arms"])
    sphere(f"Thumb_Joint_{s}", 0.0165, (0, 0, 0), "Glove", b, C["Arms"])
    box(f"Thumb_{s}_Seg1", (0.026, 0.026, 0.024), (0, 0, -0.016), m="Glove", parent=b, col=C["Arms"], bevel=0.004)
    k2 = empty(f"Thumb_{s}_Knuckle2", b, (0, 0, -0.034), (0, 0, 0), 0.01, C["Arms"])
    box(f"Thumb_{s}_Seg2", (0.023, 0.023, 0.022), (0, 0, -0.016), m="Glove", parent=k2, col=C["Arms"], bevel=0.004)
    sphere(f"Thumb_{s}_Knuckle2_Ball", 0.013, (0, 0, 0), "Charcoal", k2, C["Arms"], seg=16)
    k3 = empty(f"Thumb_{s}_Knuckle3", k2, (0, 0, -0.032), (0, 0, 0), 0.01, C["Arms"])
    box(f"Thumb_{s}_Seg3", (0.021, 0.021, 0.02), (0, 0, -0.014), m="Glove", parent=k3, col=C["Arms"], bevel=0.004)
    sphere(f"Thumb_{s}_Knuckle3_Ball", 0.012, (0, 0, 0), "Charcoal", k3, C["Arms"], seg=16)

# ---- pauldrons ride on their own pivot at the shoulder ball (follows half the arm rotation)
SH_DISPLAY = {}
for s, sx, _ in SIDES:
    sh = O[f"Shoulder_{s}_Pivot"]; SH_DISPLAY[s] = sh.rotation_euler.y
    off = (0, 0.09)  # hinge 9 cm above the shoulder ball
    pp = empty(f"Pauldron_{s}_Pivot", O["Torso_Pivot"], (sh.location.x + off[0]*sx, sh.location.y, sh.location.z + off[1]), (0, math.degrees(sh.rotation_euler.y), 0), 0.05, C["Arms"])
    bpy.context.view_layer.update()
    m = O[f"Pauldron_{s}_Mount"]; mw = m.matrix_world.copy(); m.parent = pp; m.matrix_world = mw
PAULDRON_FOLLOW = 1.0
# ---- T-pose
for s, sx, _ in SIDES:
    O[f"Hip_{s}_Pivot"].rotation_euler = (0, 0, 0)
    O[f"Foot_{s}_Pivot"].rotation_euler = (0, 0, 0)
    O[f"Foot_{s}_Yaw"].rotation_euler = (0, 0, 0)
    O[f"Shoulder_{s}_Pivot"].rotation_euler = (0, R(-90*sx), 0)
    O[f"Pauldron_{s}_Pivot"].rotation_euler = (0, SH_DISPLAY[s] + PAULDRON_FOLLOW*(R(-90*sx) - SH_DISPLAY[s]), 0)
    O[f"Elbow_{s}_Pivot"].rotation_euler = (0, 0, 0)
    for i in range(1, 5):
        for k in ("Base", "Knuckle2", "Knuckle3"):
            e = O.get(f"Finger_{s}_{i}_{k}")
            if e: e.rotation_euler = (0, 0, 0)
O["Head_Pivot"].rotation_euler = (R(10), 0, 0)
ROOT.scale = (SCALE,)*3
bpy.context.view_layer.update()
rob = [o for o in C["Robot"].all_objects if o.type in ('MESH', 'FONT')]
minz = min((o.matrix_world @ Vector(c)).z for o in rob for c in o.bound_box)
ROOT.location.z -= minz
bpy.context.view_layer.update()

# ---- joint positions (world, final scale)
def W(name, local=(0, 0, 0)): return O[name].matrix_world @ Vector(local)
TP = "Torso_Pivot"
J = {
    "Root": (Vector((0, 0, 0)), Vector((0, 0, 0.25))),
    "Hips": (W("Pelvis_Pivot"), W(TP, (0, 0, -0.08))),
    "Spine": (W(TP, (0, 0, -0.08)), W(TP, (0, 0, 0.075))),
    "Chest": (W(TP, (0, 0, 0.075)), W(TP, (0, 0, 0.10))),
    "UpperChest": (W(TP, (0, 0, 0.075)), W("Neck_Pivot")),
    "Neck": (W("Neck_Pivot"), W("Head_Pivot")),
    "Head": (W("Head_Pivot"), W("Head_Pivot", (0, 0, 0.3))),
}
for s, sx, P in SIDES:
    J[P+"Shoulder"] = (W(TP, (0.07*sx, -0.01, 0.50)), W(f"Shoulder_{s}_Pivot"))
    J[P+"UpperArm"] = (W(f"Shoulder_{s}_Pivot"), W(f"Elbow_{s}_Pivot"))
    J[P+"Pauldron"] = (W(f"Pauldron_{s}_Pivot"), W(f"Pauldron_{s}_Pivot") + (W(f"Shoulder_{s}_Pivot", (0, 0, -0.2)) - W(f"Shoulder_{s}_Pivot")))
    J[P+"LowerArm"] = (W(f"Elbow_{s}_Pivot"), W(f"Wrist_{s}_Pivot"))
    J[P+"Hand"] = (W(f"Wrist_{s}_Pivot"), W(f"Finger_{s}_2_Base"))
    for i, F in enumerate(("Index", "Middle", "Ring", "Little")):
        lens = [o.dimensions.z for o in (O[f"Finger_{s}_{i+1}_Seg{j}"] for j in (1, 2, 3))]
        J[P+F+"Proximal"] = (W(f"Finger_{s}_{i+1}_Base"), W(f"Finger_{s}_{i+1}_Knuckle2"))
        J[P+F+"Intermediate"] = (W(f"Finger_{s}_{i+1}_Knuckle2"), W(f"Finger_{s}_{i+1}_Knuckle3"))
        J[P+F+"Distal"] = (W(f"Finger_{s}_{i+1}_Knuckle3"), W(f"Finger_{s}_{i+1}_Knuckle3", (0, 0, -lens[2])))
    J[P+"ThumbMetacarpal"] = (W(f"Thumb_{s}_Base"), W(f"Thumb_{s}_Knuckle2"))
    J[P+"ThumbProximal"] = (W(f"Thumb_{s}_Knuckle2"), W(f"Thumb_{s}_Knuckle3"))
    J[P+"ThumbDistal"] = (W(f"Thumb_{s}_Knuckle3"), W(f"Thumb_{s}_Knuckle3", (0, 0, -0.024)))
    J[P+"UpperLeg"] = (W(f"Hip_{s}_Pivot"), W(f"Knee_{s}_Pivot"))
    J[P+"LowerLeg"] = (W(f"Knee_{s}_Pivot"), W(f"Ankle_{s}_Pivot"))
    toe = W(f"Foot_{s}_Yaw", (0, -0.12, -0.118))
    J[P+"Foot"] = (W(f"Ankle_{s}_Pivot"), toe)
    J[P+"Toes"] = (toe, W(f"Foot_{s}_Yaw", (0, -0.25, -0.118)))
PARENT = {"Hips": "Root", "Spine": "Hips", "Chest": "Spine", "UpperChest": "Chest", "Neck": "UpperChest", "Head": "Neck"}
for _, _, P in SIDES:
    PARENT.update({P+"Shoulder": "UpperChest", P+"UpperArm": P+"Shoulder", P+"Pauldron": P+"Shoulder", P+"LowerArm": P+"UpperArm", P+"Hand": P+"LowerArm",
                   P+"UpperLeg": "Hips", P+"LowerLeg": P+"UpperLeg", P+"Foot": P+"LowerLeg", P+"Toes": P+"Foot",
                   P+"ThumbMetacarpal": P+"Hand", P+"ThumbProximal": P+"ThumbMetacarpal", P+"ThumbDistal": P+"ThumbProximal"})
    for F in ("Index", "Middle", "Ring", "Little"):
        PARENT.update({P+F+"Proximal": P+"Hand", P+F+"Intermediate": P+F+"Proximal", P+F+"Distal": P+F+"Intermediate"})

# ---- part -> bone map: walk up to the nearest pivot, with explicit overrides
PIV = {"Pelvis_Pivot": "Hips", "Neck_Pivot": "Neck", "Head_Pivot": "Head"}
for s, sx, P in SIDES:
    PIV.update({f"Shoulder_{s}_Pivot": P+"UpperArm", f"Pauldron_{s}_Pivot": P+"Pauldron", f"Elbow_{s}_Pivot": P+"LowerArm", f"Wrist_{s}_Pivot": P+"LowerArm",
                f"Hand_{s}_Pivot": P+"Hand", f"Hip_{s}_Pivot": P+"UpperLeg", f"Knee_{s}_Pivot": P+"LowerLeg",
                f"Ankle_{s}_Pivot": P+"Foot", f"Thumb_{s}_Base": P+"ThumbMetacarpal", f"Thumb_{s}_Knuckle2": P+"ThumbProximal",
                f"Thumb_{s}_Knuckle3": P+"ThumbDistal"})
    for i, F in enumerate(("Index", "Middle", "Ring", "Little")):
        PIV.update({f"Finger_{s}_{i+1}_Base": P+F+"Proximal", f"Finger_{s}_{i+1}_Knuckle2": P+F+"Intermediate",
                    f"Finger_{s}_{i+1}_Knuckle3": P+F+"Distal"})
def bone_for(o):
    n = o.name
    for s, sx, P in SIDES:
        if n == f"Wrist_Joint_{s}": return P+"Hand"
        if n == f"Foot_Toe_{s}": return P+"Toes"
    p = o.parent
    while p is not None:
        if p.name == TP:
            if n.startswith(("Spine_Rod", "Spine_Core", "Spine_Joint_Upper")): return "Spine"
            if n == "Spine_Joint_Lower": return "Hips"
            return "UpperChest"
        if n == "Neck_Joint_Lower": return "UpperChest"
        if p.name in PIV: return PIV[p.name]
        p = p.parent
    raise RuntimeError("no bone for " + n)

# ---- bake: decal frames merged into one mesh each, everything else baked in place
dg = bpy.context.evaluated_depsgraph_get()
decal_frames = [e for e in C["Decals"].all_objects if e.type == 'EMPTY']
baked = []  # (name, mesh, bone, collection, modifiers-from)
def bake_obj(o):
    mw = o.matrix_world.copy(); s = sum(mw.to_scale())/3
    if o.type == 'FONT':
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
        n = o.name; col = o.users_collection[0]; bone = bone_for(o)
        bpy.data.objects.remove(o, do_unlink=True)
        no = bpy.data.objects.new(n, me); col.objects.link(no); o = no
        o.data.transform(mw); o.matrix_world = Matrix.Identity(4)
        return o, bone
    bone = bone_for(o)
    if o.data.users > 1: o.data = o.data.copy()
    o.data.transform(mw)
    if mw.determinant() < 0: o.data.flip_normals()
    for md in o.modifiers:
        if md.type == 'BEVEL': md.width *= s
        if md.type == 'SOLIDIFY': md.thickness *= s
    o.parent = None; o.matrix_world = Matrix.Identity(4)
    return o, bone
parts = []
for f in decal_frames:
    kids = [c for c in f.children if c.type == 'MESH']
    if not kids: continue
    bone = bone_for(kids[0]); bm = bmesh.new()
    for k in kids:
        t = bmesh.new(); t.from_mesh(k.data); t.transform(k.matrix_world)
        tm = bpy.data.meshes.new("tmp"); t.to_mesh(tm); t.free(); bm.from_mesh(tm); bpy.data.meshes.remove(tm)
    me = bpy.data.meshes.new(f.name); bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = False
    me.materials.append(M("White"))
    for k in kids: bpy.data.objects.remove(k, do_unlink=True)
    o = bpy.data.objects.new(f.name + "_Decal", me); C["Decals"].objects.link(o)
    parts.append((o, bone))
for o in [o for o in C["Robot"].all_objects if o.type in ('MESH', 'FONT')]:
    if o.name.endswith("_Decal"): continue
    parts.append(bake_obj(o))
for e in [o for o in C["Robot"].all_objects if o.type == 'EMPTY']: bpy.data.objects.remove(e, do_unlink=True)
for e in [o for o in O if o.type == 'EMPTY' and o.name in ("Robot_Root",)]: bpy.data.objects.remove(e, do_unlink=True)

# ---- armature
C["Robot"].name = "Killshot"
arm = bpy.data.armatures.new("Killshot_Skeleton"); ao = bpy.data.objects.new("Killshot_Rig", arm)
C["Killshot"].objects.link(ao); arm.display_type = 'OCTAHEDRAL'; ao.show_in_front = True
win = bpy.context.window_manager.windows[0]; area = [a for a in win.screen.areas if a.type == 'VIEW_3D'][0]
reg = [r for r in area.regions if r.type == 'WINDOW'][0]
bpy.context.view_layer.objects.active = ao
with bpy.context.temp_override(window=win, area=area, region=reg, active_object=ao, object=ao, selected_objects=[ao]):
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.edit_bones
    order = ["Root"] + [b for b in J if b != "Root"]
    for b in order:
        h, t = J[b]
        if (t - h).length < 1e-4: t = h + Vector((0, 0, 0.05))
        e = eb.new(b); e.head = h; e.tail = t
    for b, p in PARENT.items(): eb[b].parent = eb[p]; eb[b].use_connect = False
    for e in eb:
        d = (e.tail - e.head).normalized()
        e.align_roll(Vector((0, -1, 0)) if abs(d.y) < 0.9 else Vector((0, 0, 1)))
        if "Arm" in e.name or "Hand" in e.name or "Pauldron" in e.name or any(f in e.name for f in ("Index", "Middle", "Ring", "Little", "Thumb")):
            e.align_roll(Vector((0, 0, 1)))
    bpy.ops.object.mode_set(mode='OBJECT')

for o, bone in parts:
    o.parent = ao; o.matrix_parent_inverse = Matrix.Identity(4)
    vg = o.vertex_groups.new(name=bone); vg.add(list(range(len(o.data.vertices))), 1.0, 'REPLACE')
    md = o.modifiers.new("Armature", "ARMATURE"); md.object = ao
    o["bone"] = bone
# ---- ball/axle joints: rotationally invariant parts centred on a bone head (see ks_check.py)
JOINTS = {"Spine_Joint_Lower": "Spine", "Spine_Joint_Upper": "Chest", "Neck_Joint_Lower": "Neck", "Neck_Joint_Upper": "Head"}
for s, sx, P in SIDES:
    JOINTS.update({f"Hip_Joint_{s}": P+"UpperLeg", f"Knee_Joint_{s}": P+"LowerLeg", f"Knee_Axle_{s}": P+"LowerLeg",
                   f"Ankle_Joint_{s}": P+"Foot", f"Shoulder_Joint_{s}": P+"UpperArm", f"Elbow_Joint_{s}": P+"LowerArm",
                   f"Elbow_Axle_{s}": P+"LowerArm", f"Wrist_Joint_{s}": P+"Hand", f"Thumb_Joint_{s}": P+"ThumbMetacarpal"})
for s, sx, P in SIDES:
    JOINTS.update({f"Thumb_{s}_Knuckle2_Ball": P+"ThumbProximal", f"Thumb_{s}_Knuckle3_Ball": P+"ThumbDistal"})
for n, b in JOINTS.items():
    o = O[n]; o["joint_of"] = b
    c = sum((v.co for v in o.data.vertices), Vector())/len(o.data.vertices)
    d = (c - arm.bones[b].head_local).length
    if d > 0.002: print("WARN joint not centred", n, b, round(d, 4))
# pauldron bones share the upper-arm rest frame (head on a hinge above the shoulder ball) and copy only
# its abduction (local X) rotation, so the plate lifts with a raised arm but stays put when the arm swings
# forward. In Godot: CopyTransformModifier3D (rotation X only, relative, amount = PAULDRON_FOLLOW).
for _, _, P in SIDES:
    pb = ao.pose.bones[P+"Pauldron"]
    for c in list(pb.constraints): pb.constraints.remove(c)
    c = pb.constraints.new('COPY_ROTATION'); c.name = "Follow_UpperArm_Abduction"; c.target = ao; c.subtarget = P+"UpperArm"
    c.owner_space = 'LOCAL'; c.target_space = 'LOCAL'; c.mix_mode = 'REPLACE'; c.influence = PAULDRON_FOLLOW
    ax = "XYZ"; c.use_x = "X" in ax; c.use_y = "Y" in ax; c.use_z = "Z" in ax
    c.euler_order = 'YXZ'  # twist (local Y) is factored out first, so only the abduction angle is copied
    ao.data.bones[P+"Pauldron"]["follow_bone"] = P+"UpperArm"; ao.data.bones[P+"Pauldron"]["follow_amount"] = PAULDRON_FOLLOW
    ao.data.bones[P+"Pauldron"]["follow_axes"] = ax; ao.data.bones[P+"Pauldron"]["follow_euler_order"] = "YXZ"
for pb in ao.pose.bones: pb.rotation_mode = 'QUATERNION'
print("rig ok:", len(parts), "parts,", len(arm.bones), "bones")
from collections import Counter
print(Counter(b for _, b in parts))
