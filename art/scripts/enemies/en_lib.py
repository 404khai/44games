"""WARDEN enemy cast: shared hard-surface construction kit + skeleton contract.

Runs inside the live Blender 5.3 session (pushed through the pp1 bridge).
Blender conventions: Z up, character faces -Y, feet at z = 0, T-pose rest.
Joint positions are lifted from Sentinel's exported rig so the whole cast shares
one SkeletonProfileHumanoid bone contract (plus Pauldron helpers and hand grips).
"""
import bpy, bmesh, math, os, json
from mathutils import Vector, Matrix, Quaternion

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)) if "__file__" in dir()
                                    else os.path.expanduser("~/Developer/44games"), "..", "..", ".."))
TEX = os.path.join(REPO, "art", "textures", "enemies")
R = math.radians
O = bpy.data.objects

# ---------------------------------------------------------------- palette ----
# One shared palette for the whole cast (style guide §2/§4).
PALETTE = {
    "EN_Plate_Slate":   dict(hexc="#2E343A", rough=0.46),
    "EN_Plate_Steel":   dict(hexc="#5C646B", rough=0.40),
    "EN_Plate_White":   dict(hexc="#D9DCD6", rough=0.44),
    "EN_Scorch":        dict(hexc="#17140F", rough=0.72),
    "EN_Plate_Orange":  dict(hexc="#FF6A1A", rough=0.42),
    "EN_Plate_Magenta": dict(hexc="#FF1E9E", rough=0.40),
    "EN_Frame":         dict(hexc="#1C1E21", rough=0.28, coat=0.5),
    "EN_Gunmetal":      dict(hexc="#34383D", rough=0.34),
    "EN_Metal":         dict(hexc="#8E9499", rough=0.32, metal=1.0),
    "EN_Rubber":        dict(hexc="#141517", rough=0.85),
    "EN_Ink":           dict(hexc="#0A0B0D", rough=0.50),
    "EN_Hazard":        dict(hexc="#FFD21F", rough=0.44),
    "EN_Clearance":     dict(hexc="#FF1E9E", rough=0.35, emit="#FF1E9E", emit_strength=3.0),
    "EN_Sensor":        dict(hexc="#EDDD5C", rough=0.35, emit="#EDDD5C", emit_strength=2.2),
    "EN_Gold":          dict(hexc="#FFD97E", rough=0.25, metal=1.0),
    "EN_Chip_Pink":     dict(hexc="#E64367", rough=0.40),
}


def srgb(h):
    h = h.lstrip('#')
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def palette():
    for name, spec in PALETTE.items():
        m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        col = srgb(spec["hexc"])
        b.inputs["Base Color"].default_value = (*col, 1)
        b.inputs["Roughness"].default_value = spec.get("rough", 0.4)
        b.inputs["Metallic"].default_value = spec.get("metal", 0.0)
        b.inputs["Coat Weight"].default_value = spec.get("coat", 0.0)
        b.inputs["Coat Roughness"].default_value = 0.12
        if spec.get("emit"):
            b.inputs["Emission Color"].default_value = (*srgb(spec["emit"]), 1)
            b.inputs["Emission Strength"].default_value = spec.get("emit_strength", 2.0)
        m.diffuse_color = (*col, 1)
        m.roughness = spec.get("rough", 0.4)
        m.metallic = spec.get("metal", 0.0)


def decal_material(arch):
    name = "EN_Decal_%s" % arch
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes.get("Principled BSDF")
    b.inputs["Roughness"].default_value = 0.44
    b.inputs["Metallic"].default_value = 0.0
    path = os.path.join(TEX, "enemy_%s_decal.png" % arch)
    old = bpy.data.images.get(os.path.basename(path))
    if old:
        bpy.data.images.remove(old)
    img = bpy.data.images.load(path, check_existing=False)
    for n in list(nt.nodes):
        if n.type == 'TEX_IMAGE':
            nt.nodes.remove(n)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = 'Closest'
    tex.location = (-400, 200)
    nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
    m.diffuse_color = (0.7, 0.7, 0.7, 1)
    return m


def decal_rects(arch):
    p = os.path.join(TEX, "enemy_decal_rects.json")
    return json.load(open(p))[arch]


# ------------------------------------------------------------ primitives ----
def _link(o, col):
    (col if col else bpy.context.scene.collection).objects.link(o)


def _bevel(o, width, segments=2, angle=32):
    if width <= 0:
        return
    bv = o.modifiers.new("Bevel", "BEVEL")
    bv.width = width
    bv.segments = segments
    bv.limit_method = 'ANGLE'
    bv.angle_limit = R(angle)
    bv.harden_normals = True
    bv.miter_outer = 'MITER_ARC'


def mk(name, bm, m, bone, bevel=0.004, seg=2, smooth=True):
    old = O.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    _link(o, None)
    if isinstance(m, str):
        m = bpy.data.materials[m]
    me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = smooth
    _bevel(o, bevel, seg)
    o["bone"] = bone
    return o


def ring_pts(center, w, d, u, v, ch=0.30):
    hw, hd = w / 2, d / 2
    c = ch * min(hw, hd)
    pts = [(hw, -hd + c), (hw, hd - c), (hw - c, hd), (-hw + c, hd),
           (-hw, hd - c), (-hw, -hd + c), (-hw + c, -hd), (hw - c, -hd)]
    cv = Vector(center)
    return [cv + Vector(u) * x + Vector(v) * y for x, y in pts]


def bm_rings(rings, cap0=True, cap1=True):
    bm = bmesh.new()
    vr = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    for a, b in zip(vr, vr[1:]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    if cap0:
        bm.faces.new(vr[0][::-1])
    if cap1:
        bm.faces.new(vr[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def loft(name, m, bone, stations, axis='Z', bevel=0.004, ch=0.30, seg=2):
    """stations: [(t, w, d, ou, ov)] laid along axis. t is the coordinate along the axis."""
    u, v = {'Z': ((1, 0, 0), (0, 1, 0)), 'X': ((0, 1, 0), (0, 0, 1)),
            'Y': ((1, 0, 0), (0, 0, 1))}[axis]
    rings = []
    for st in stations:
        t, w, d = st[0], st[1], st[2]
        ou, ov = (st[3], st[4]) if len(st) > 4 else (0, 0)
        c = {'Z': (ou, ov, t), 'X': (t, ou, ov), 'Y': (ou, t, ov)}[axis]
        rings.append(ring_pts(c, w, d, u, v, ch))
    return mk(name, bm_rings(rings), m, bone, bevel, seg)


def loft_pts(name, m, bone, sections, bevel=0.004, seg=2, cap0=True, cap1=True, ch=0.30):
    """sections: [(center, w, d, u, v)] explicit frames."""
    rings = [ring_pts(c, w, d, u, v, ch) for c, w, d, u, v in sections]
    return mk(name, bm_rings(rings, cap0, cap1), m, bone, bevel, seg)


def box(name, m, bone, center, size, rot=(0, 0, 0), bevel=0.004, taper=(1, 1), shift=(0, 0), seg=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for vv in bm.verts:
        x, y, z = vv.co.x * size[0], vv.co.y * size[1], vv.co.z * size[2]
        if vv.co.z > 0:
            x *= taper[0]
            y *= taper[1]
            x += shift[0]
            y += shift[1]
        vv.co = Vector((x, y, z))
    o = mk(name, bm, m, bone, bevel, seg)
    o.location = center
    o.rotation_euler = tuple(R(a) for a in rot)
    return o


def cyl(name, m, bone, r, h, center, rot=(0, 0, 0), seg=20, bevel=0.002, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r,
                          radius2=r if r2 is None else r2, depth=h)
    o = mk(name, bm, m, bone, bevel)
    o.location = center
    o.rotation_euler = tuple(R(a) for a in rot)
    return o


def ball(name, m, bone, r, center, scale=(1, 1, 1), seg=20):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
    o = mk(name, bm, m, bone, 0.0)
    o.location = center
    return o


def bolt(name, m, bone, center, r=0.006, h=0.008, rot=(0, 0, 0)):
    return cyl(name, m, bone, r, h, center, rot, seg=6, bevel=0.0008)


def decal(name, arch, bone, rect, center, size, facing='front', tilt=0.0, off=0.0025):
    """Opaque printed panel quad. facing: front(-Y) back(+Y) left(+X) right(-X) up(+Z)."""
    u0, v0, u1, v1 = decal_rects(arch)[rect]
    m = decal_material(arch)
    w, h = size
    c = Vector(center)
    n = {'front': Vector((0, -1, 0)), 'back': Vector((0, 1, 0)),
         'left': Vector((1, 0, 0)), 'right': Vector((-1, 0, 0)),
         'up': Vector((0, 0, 1))}[facing]
    uax = {'front': Vector((1, 0, 0)), 'back': Vector((-1, 0, 0)),
           'left': Vector((0, 1, 0)), 'right': Vector((0, -1, 0)),
           'up': Vector((1, 0, 0))}[facing]
    vax = n.cross(uax).normalized()
    if tilt:
        q = Matrix.Rotation(R(tilt), 3, uax)
        vax = q @ vax
        n = q @ n
    c = c + n * off
    bm = bmesh.new()
    vs = [bm.verts.new(c - uax * (w / 2) - vax * (h / 2)),
          bm.verts.new(c + uax * (w / 2) - vax * (h / 2)),
          bm.verts.new(c + uax * (w / 2) + vax * (h / 2)),
          bm.verts.new(c - uax * (w / 2) + vax * (h / 2))]
    f = bm.faces.new(vs)
    uv = bm.loops.layers.uv.new("UVMap")
    for loop, uvv in zip(f.loops, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]):
        loop[uv].uv = uvv
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    _link(o, None)
    me.materials.append(m)
    o["bone"] = bone
    return o


def strip(name, m, bone, pts, w=0.006, h=0.0025, facing='front'):
    """Thin printed strip / crack polyline."""
    return None


def plate(name, m, bone, center, size, rot=(0, 0, 0), bevel=0.005, taper=(1, 1), shift=(0, 0)):
    return box(name, m, bone, center, size, rot, bevel, taper, shift)


# --------------------------------------------------------------- skeleton ----
JOINTS = {
    'Root': ('', (0, 0, 0)),
    'Hips': ('Root', (0.0, 0.0, 0.96)),
    'Spine': ('Hips', (0.0, 0.0, 1.085)),
    'Chest': ('Spine', (0.0, 0.0, 1.25)),
    'UpperChest': ('Chest', (0.0, 0.0, 1.435)),
    'Neck': ('UpperChest', (0.0, 0.0, 1.615)),
    'Head': ('Neck', (0.0, 0.0, 1.70)),
    'LeftShoulder': ('UpperChest', (0.058, 0.0, 1.545)),
    'LeftUpperArm': ('LeftShoulder', (0.212, 0.0, 1.545)),
    'LeftLowerArm': ('LeftUpperArm', (0.49, 0.0, 1.545)),
    'LeftHand': ('LeftLowerArm', (0.76, 0.0, 1.545)),
    'LeftIndexProximal': ('LeftHand', (0.855, -0.031, 1.545)),
    'LeftIndexIntermediate': ('LeftIndexProximal', (0.893, -0.031, 1.542)),
    'LeftIndexDistal': ('LeftIndexIntermediate', (0.921, -0.031, 1.538)),
    'LeftMiddleProximal': ('LeftHand', (0.855, -0.010, 1.545)),
    'LeftMiddleIntermediate': ('LeftMiddleProximal', (0.897, -0.010, 1.542)),
    'LeftMiddleDistal': ('LeftMiddleIntermediate', (0.927, -0.010, 1.538)),
    'LeftRingProximal': ('LeftHand', (0.855, 0.011, 1.545)),
    'LeftRingIntermediate': ('LeftRingProximal', (0.894, 0.011, 1.542)),
    'LeftRingDistal': ('LeftRingIntermediate', (0.922, 0.011, 1.538)),
    'LeftLittleProximal': ('LeftHand', (0.855, 0.031, 1.545)),
    'LeftLittleIntermediate': ('LeftLittleProximal', (0.887, 0.031, 1.542)),
    'LeftLittleDistal': ('LeftLittleIntermediate', (0.910, 0.031, 1.538)),
    'LeftThumbMetacarpal': ('LeftHand', (0.782, -0.028, 1.533)),
    'LeftThumbProximal': ('LeftThumbMetacarpal', (0.814, -0.053, 1.525)),
    'LeftThumbDistal': ('LeftThumbProximal', (0.842, -0.071, 1.519)),
    'RightShoulder': ('UpperChest', (-0.058, 0.0, 1.545)),
    'RightUpperArm': ('RightShoulder', (-0.212, 0.0, 1.545)),
    'RightLowerArm': ('RightUpperArm', (-0.49, 0.0, 1.545)),
    'RightHand': ('RightLowerArm', (-0.76, 0.0, 1.545)),
    'RightIndexProximal': ('RightHand', (-0.855, -0.031, 1.545)),
    'RightIndexIntermediate': ('RightIndexProximal', (-0.893, -0.031, 1.542)),
    'RightIndexDistal': ('RightIndexIntermediate', (-0.921, -0.031, 1.538)),
    'RightMiddleProximal': ('RightHand', (-0.855, -0.010, 1.545)),
    'RightMiddleIntermediate': ('RightMiddleProximal', (-0.897, -0.010, 1.542)),
    'RightMiddleDistal': ('RightMiddleIntermediate', (-0.927, -0.010, 1.538)),
    'RightRingProximal': ('RightHand', (-0.855, 0.011, 1.545)),
    'RightRingIntermediate': ('RightRingProximal', (-0.894, 0.011, 1.542)),
    'RightRingDistal': ('RightRingIntermediate', (-0.922, 0.011, 1.538)),
    'RightLittleProximal': ('RightHand', (-0.855, 0.031, 1.545)),
    'RightLittleIntermediate': ('RightLittleProximal', (-0.887, 0.031, 1.542)),
    'RightLittleDistal': ('RightLittleIntermediate', (-0.910, 0.031, 1.538)),
    'RightThumbMetacarpal': ('RightHand', (-0.782, -0.028, 1.533)),
    'RightThumbProximal': ('RightThumbMetacarpal', (-0.814, -0.053, 1.525)),
    'RightThumbDistal': ('RightThumbProximal', (-0.842, -0.071, 1.519)),
    'LeftUpperLeg': ('Hips', (0.132, 0.0, 0.96)),
    'LeftLowerLeg': ('LeftUpperLeg', (0.146, 0.0, 0.576)),
    'LeftFoot': ('LeftLowerLeg', (0.156, 0.008, 0.23)),
    'LeftToes': ('LeftFoot', (0.156, -0.075, 0.05)),
    'RightUpperLeg': ('Hips', (-0.132, 0.0, 0.96)),
    'RightLowerLeg': ('RightUpperLeg', (-0.146, 0.0, 0.576)),
    'RightFoot': ('RightLowerLeg', (-0.156, 0.008, 0.23)),
    'RightToes': ('RightFoot', (-0.156, -0.075, 0.05)),
}

FINGERS = ['Index', 'Middle', 'Ring', 'Little']
TAILS = {
    'Root': (0, 0, 0.2),
    'Head': (0, 0, 0.22),
    'LeftToes': (0, -0.10, 0),
    'RightToes': (0, -0.10, 0),
    'LeftHand': (1, 0, 0),
    'RightHand': (-1, 0, 0),
}


def J(name, s=1.0):
    """Joint position scaled (uniform) — world space in Blender coords."""
    return Vector(JOINTS[name][1]) * s


def build_rig(arch, s):
    name = "EN_%s_Rig" % arch.upper()
    old = O.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    arm = bpy.data.armatures.new(name)
    arm.display_type = 'OCTAHEDRAL'
    ob = bpy.data.objects.new(name, arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.edit_bones

    def make(bname, parent, head, tail):
        b = eb.new(bname)
        b.head = head
        b.tail = tail
        b.use_deform = True
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
        return b

    for bname, (parent, head) in JOINTS.items():
        h = Vector(head) * s
        child = [k for k, (p, _) in JOINTS.items() if p == bname]
        if bname in TAILS:
            t = h + Vector(TAILS[bname]) * (s if bname not in ('LeftHand', 'RightHand') else 1)
            if bname in ('LeftHand', 'RightHand'):
                t = Vector(((0.855 if bname == 'LeftHand' else -0.855) * s, 0, 1.545 * s))
        elif child:
            t = Vector(JOINTS[child[0]][1]) * s
        else:
            t = h + Vector((0, 0, 0.03)) * s
        make(bname, parent if parent in JOINTS else 'Root', h, t)
    # pauldron helpers (rigid to the shoulder, outside SkeletonProfileHumanoid)
    for side, sgn in (('Left', 1), ('Right', -1)):
        b = eb.new(side + 'Pauldron')
        b.head = Vector((sgn * 0.212, 0, 1.545)) * s
        b.tail = Vector((sgn * 0.33, 0, 1.56)) * s
        b.parent = eb[side + 'UpperArm']
        b.use_deform = True
    # grip sockets for BoneAttachment3D
    for side, sgn in (('Left', 1), ('Right', -1)):
        g = eb.new(side + 'Hand_Grip')
        g.head = Vector((sgn * 0.80, 0, 1.545)) * s
        g.tail = g.head + Vector((sgn * 0.05, 0, 0))
        g.parent = eb[side + 'Hand']
        g.use_deform = False
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.show_in_front = True
    ob["scale"] = s
    return ob


def bake_modifiers(objs):
    """Bake each part's bevel with the depsgraph (no operators, no scene state)."""
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        if not o.name or o.name not in bpy.data.objects:
            continue
        if not o.modifiers:
            continue
        ev = o.evaluated_get(dg)
        me = bpy.data.meshes.new_from_object(ev)
        old = o.data
        o.data = me
        o.modifiers.clear()
        if old.users == 0:
            bpy.data.meshes.remove(old)


def bind_and_join(objs, rig, arch):
    """Weight every part rigidly to its bone, then join per (material, bone)."""
    objs = [o for o in objs if o.name in bpy.data.objects]
    bpy.context.view_layer.update()
    bake_modifiers(objs)
    groups = {}
    for o in objs:
        bone = o["bone"]
        vg = o.vertex_groups.new(name=bone)
        vg.add(range(len(o.data.vertices)), 1.0, 'REPLACE')
        key = (o.data.materials[0].name if o.data.materials else "none", bone)
        groups.setdefault(key, []).append(o)
    out = []
    for (matname, bone), lst in groups.items():
        lst = [o for o in lst if o.name in bpy.data.objects]
        if not lst:
            continue
        bpy.ops.object.select_all(action='DESELECT')
        for o in lst:
            o.select_set(True)
        bpy.context.view_layer.objects.active = lst[0]
        if len(lst) > 1:
            bpy.ops.object.join()
        j = bpy.context.view_layer.objects.active
        j.name = "EN_%s_%s_%s" % (arch.upper(), bone, matname.replace("EN_", ""))
        j["bone"] = bone
        j.select_set(False)
        out.append(j)
    for o in out:
        o.parent = rig
        o.matrix_parent_inverse = Matrix.Identity(4)
        md = o.modifiers.new("Armature", 'ARMATURE')
        md.object = rig
        md.use_vertex_groups = True
    return out
