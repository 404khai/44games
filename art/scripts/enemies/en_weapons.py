"""WARDEN enemy weapons: rifle (scout), heavy (gunner), marksman rifle.

Real scale, shared palette, Grip + Muzzle markers, separate magazine object.
Local frame: origin at the Grip, barrel along -Y, up +Z (glTF +Z up on export).
"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

R = math.radians
O = bpy.data.objects
D = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
TEX = os.path.join(D, "art", "textures", "enemies")


def wp_material(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type == 'TEX_IMAGE':
            nt.nodes.remove(n)
    b = nt.nodes.get("Principled BSDF")
    src = os.path.join(TEX, "enemy_wpn_%s_decal.png" % name.replace("EN_WPN_", ""))
    old = bpy.data.images.get(os.path.basename(src))
    if old:
        bpy.data.images.remove(old)
    img = bpy.data.images.load(src, check_existing=False)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.location = (-380, 200)
    nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.40
    return m


def _finish(name, bm, m, bevel=0.003, seg=1):
    old = O.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if isinstance(m, str):
        m = bpy.data.materials[m]
    me.materials.append(m)
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        p.use_smooth = True
    if bevel:
        bv = o.modifiers.new("Bevel", "BEVEL")
        bv.width = bevel
        bv.segments = seg
        bv.limit_method = 'ANGLE'
        bv.angle_limit = R(32)
        bv.harden_normals = True
        bv.miter_outer = 'MITER_ARC'
    return o


def wbox(name, m, center, size, rot=(0, 0, 0), bevel=0.003, taper=(1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        x, y, z = v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]
        if v.co.z > 0:
            x *= taper[0]
            y *= taper[1]
        v.co = Vector((x, y, z))
    o = _finish(name, bm, m, bevel)
    o.location = center
    o.rotation_euler = tuple(R(a) for a in rot)
    return o


def wcyl(name, m, r, h, center, rot=(90, 0, 0), seg=16, bevel=0.0015):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=h)
    o = _finish(name, bm, m, bevel)
    o.location = center
    o.rotation_euler = tuple(R(a) for a in rot)
    return o


def wpanel(name, mat, center, size, facing='left'):
    """Decal panel quad (opaque weapon atlas print)."""
    nx = {'left': Vector((1, 0, 0)), 'right': Vector((-1, 0, 0))}[facing]
    uax = {'left': Vector((0, 1, 0)), 'right': Vector((0, -1, 0))}[facing]
    vax = nx.cross(uax)
    c = Vector(center)
    w, h = size
    bm = bmesh.new()
    vs = [bm.verts.new(c - uax * (w / 2) - vax * (h / 2)),
          bm.verts.new(c + uax * (w / 2) - vax * (h / 2)),
          bm.verts.new(c + uax * (w / 2) + vax * (h / 2)),
          bm.verts.new(c - uax * (w / 2) + vax * (h / 2))]
    f = bm.faces.new(vs)
    uv = bm.loops.layers.uv.new("UVMap")
    for loop, uvv in zip(f.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
        loop[uv].uv = uvv
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(mat)
    return o


def hazard_side(name, center, length, height, facing='left', n=6):
    nx = Vector((1, 0, 0)) if facing == 'left' else Vector((-1, 0, 0))
    uax = Vector((0, -1, 0)) if facing == 'left' else Vector((0, 1, 0))
    seg = length / n
    out = []
    for i in range(n):
        mat = "EN_Hazard" if i % 2 == 0 else "EN_Ink"
        p = Vector(center) + uax * (-length / 2 + seg * (i + 0.5))
        out.append(wbox("%s_%d" % (name, i), mat, tuple(p + nx * 0.0015),
                        (0.003, seg * 0.99, height), bevel=0.0))
    return out


def vents(prefix, x, y0, z, n=3, w=0.026, gap=0.014, depth=0.010, facing='left'):
    out = []
    for i in range(n):
        out.append(wbox("%s_%d" % (prefix, i), "EN_Ink",
                        (x, y0 - i * (w + gap), z), (depth, w, 0.030), bevel=0.0))
    return out


def join_parts(objs, name):
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        if o.modifiers:
            ev = o.evaluated_get(dg)
            me = bpy.data.meshes.new_from_object(ev)
            old = o.data
            o.data = me
            o.modifiers.clear()
            if old.users == 0:
                bpy.data.meshes.remove(old)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    j = bpy.context.view_layer.objects.active
    j.name = name
    bpy.context.view_layer.objects.active = j
    j.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return j


def apply_all(objs):
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        if o.modifiers:
            ev = o.evaluated_get(dg)
            me = bpy.data.meshes.new_from_object(ev)
            old = o.data
            o.data = me
            o.modifiers.clear()
            if old.users == 0:
                bpy.data.meshes.remove(old)


def marker(name, loc):
    old = O.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.02
    bpy.context.scene.collection.objects.link(e)
    e.location = loc
    return e


def assemble(parts, mag_parts, name):
    body = join_parts(parts, name)
    mag = join_parts(mag_parts, name + "_Magazine")
    return body, mag


def parent_to(root, kids):
    for k in kids:
        k.parent = root
        k.matrix_parent_inverse = Matrix.Identity(4)


def origin_to_grip(body, mag, markers, grip_local):
    """Put the Grip inside the grip span at the object origin (Godot BoneAttachment3D)."""
    off = Matrix.Translation(-Vector(grip_local))
    body.data.transform(off)
    mag.data.transform(off)
    for m in markers:
        m.location = Vector(m.location) - Vector(grip_local)


# ------------------------------------------------------------------ rifle ----
def build_rifle():
    mat = wp_material("EN_WPN_rifle")
    P, Mg = [], []
    P.append(wbox("rcv", "EN_Gunmetal", (0, 0.06, 0.045), (0.072, 0.30, 0.096), bevel=0.003))
    P.append(wbox("rcv_cover", "EN_Plate_White", (0, 0.06, 0.096), (0.066, 0.286, 0.014), bevel=0.002))
    P.append(wbox("rcv_top", "EN_Gunmetal", (0, 0.06, 0.100), (0.052, 0.28, 0.024), bevel=0.002))
    P.append(wbox("rail", "EN_Plate_White", (0, -0.10, 0.086), (0.058, 0.26, 0.030), bevel=0.002))
    P.append(wbox("hand_guard", "EN_Plate_White", (0, -0.16, 0.020), (0.062, 0.22, 0.058),
                  bevel=0.003, taper=(1.0, 0.92)))
    P.append(wcyl("barrel", "EN_Gunmetal", 0.0105, 0.30, (0, -0.35, 0.030)))
    P.append(wcyl("brake", "EN_Frame", 0.016, 0.055, (0, -0.50, 0.030)))
    P.append(wbox("stock", "EN_Plate_White", (0, 0.30, 0.030), (0.052, 0.20, 0.086),
                  bevel=0.004, taper=(1.0, 1.06)))
    P.append(wbox("butt", "EN_Rubber", (0, 0.405, 0.030), (0.056, 0.022, 0.096), bevel=0.003))
    P.append(wbox("grip", "EN_Frame", (0, 0.085, -0.062), (0.040, 0.052, 0.110), (-16, 0, 0),
                  bevel=0.003))
    P.append(wbox("trigger_guard", "EN_Gunmetal", (0, 0.010, -0.030), (0.034, 0.070, 0.014),
                  bevel=0.002))
    P.append(wbox("optic_base", "EN_Gunmetal", (0, 0.020, 0.122), (0.044, 0.110, 0.014),
                  bevel=0.002))
    P.append(wbox("optic", "EN_Frame", (0, 0.020, 0.150), (0.040, 0.092, 0.044), bevel=0.003))
    P.append(wbox("optic_glass", "EN_Metal", (0, -0.026, 0.150), (0.034, 0.006, 0.034),
                  bevel=0.001))
    P.append(wbox("acc_band", "EN_Plate_Orange", (0, -0.175, 0.020), (0.066, 0.026, 0.062),
                  bevel=0.002))
    P.append(wpanel("prt_l", mat, (0.0375, 0.09, 0.045), (0.235, 0.059), 'left'))
    P.append(wpanel("prt_r", mat, (-0.0375, 0.09, 0.045), (0.235, 0.059), 'right'))
    P += hazard_side("haz_l", (0.038, -0.24, 0.020), 0.070, 0.030, 'left', 5)
    P.append(wbox("mag_well", "EN_Frame", (0, 0.030, -0.048), (0.046, 0.078, 0.040), bevel=0.002))
    # magazine (separate)
    Mg.append(wbox("mag_body", "EN_Gunmetal", (0, 0.030, -0.115), (0.040, 0.062, 0.130),
                   (-6, 0, 0), bevel=0.003, taper=(1.0, 0.96)))
    Mg.append(wbox("mag_base", "EN_Plate_Orange", (0, 0.038, -0.185), (0.044, 0.070, 0.018),
                   (-6, 0, 0), bevel=0.002))
    body, mag = assemble(P, Mg, "enemy_rifle")
    grip = (0, 0.085, -0.020)
    mk = [marker("Grip", grip), marker("Muzzle", (0, -0.528, 0.030)),
          marker("Grip_Support", (0, -0.175, 0.010)), marker("Mag_Socket", (0, 0.030, -0.048))]
    origin_to_grip(body, mag, mk, grip)
    parent_to(body, mk + [mag])
    return body, mag


# ------------------------------------------------------------------ heavy ----
def build_heavy():
    mat = wp_material("EN_WPN_heavy")
    P, Mg = [], []
    P.append(wbox("rcv", "EN_Gunmetal", (0, 0.045, 0.040), (0.104, 0.34, 0.130), bevel=0.004))
    P.append(wbox("rcv_side_l", "EN_Plate_White", (0.056, 0.070, 0.040), (0.020, 0.26, 0.096),
                  bevel=0.003))
    P.append(wbox("rcv_side_r", "EN_Plate_White", (-0.056, 0.070, 0.040), (0.020, 0.26, 0.096),
                  bevel=0.003))
    P.append(wbox("gas_block", "EN_Gunmetal", (0, -0.155, 0.034), (0.078, 0.120, 0.086),
                  bevel=0.003))
    P.append(wbox("barrel_nut", "EN_Frame", (0, -0.212, 0.030), (0.062, 0.036, 0.062),
                  bevel=0.002))
    P.append(wcyl("shroud", "EN_Gunmetal", 0.026, 0.24, (0, -0.30, 0.030)))
    P.append(wbox("shroud_rib", "EN_Plate_White", (0, -0.30, 0.062), (0.050, 0.22, 0.016),
                  bevel=0.002))
    P.append(wcyl("bore", "EN_Frame", 0.014, 0.060, (0, -0.430, 0.030)))
    P.append(wcyl("bore_tip", "EN_Plate_White", 0.019, 0.060, (0, -0.470, 0.030)))
    P.append(wbox("butt_ext", "EN_Rubber", (0, 0.436, 0.026), (0.070, 0.040, 0.108),
                  bevel=0.003))
    P.append(wbox("pump", "EN_Plate_White", (0, -0.20, -0.020), (0.086, 0.110, 0.062),
                  bevel=0.004))
    P.append(wbox("pump_haz", "EN_Hazard", (0, -0.20, -0.054), (0.070, 0.090, 0.006), bevel=0.0))
    P.append(wbox("stock", "EN_Plate_White", (0, 0.30, 0.026), (0.066, 0.20, 0.100),
                  bevel=0.004, taper=(1.0, 1.04)))
    P.append(wbox("butt", "EN_Rubber", (0, 0.405, 0.026), (0.070, 0.024, 0.110), bevel=0.003))
    P.append(wbox("grip", "EN_Frame", (0, 0.130, -0.070), (0.044, 0.056, 0.116), (-14, 0, 0),
                  bevel=0.003))
    P.append(wbox("trigger_guard", "EN_Gunmetal", (0, 0.060, -0.036), (0.038, 0.078, 0.016),
                  bevel=0.002))
    P.append(wbox("sight", "EN_Frame", (0, 0.010, 0.126), (0.046, 0.070, 0.040), bevel=0.003))
    P.append(wbox("handle", "EN_Gunmetal", (0, -0.060, 0.166), (0.022, 0.150, 0.014), bevel=0.002))
    P.append(wbox("handle_post_a", "EN_Gunmetal", (0, -0.126, 0.146), (0.020, 0.014, 0.036), bevel=0.001))
    P.append(wbox("handle_post_b", "EN_Gunmetal", (0, 0.006, 0.146), (0.020, 0.014, 0.036), bevel=0.001))
    P.append(wbox("shroud_slot_a", "EN_Ink", (0, -0.250, 0.030), (0.056, 0.030, 0.040), bevel=0.0))
    P.append(wbox("shroud_slot_b", "EN_Ink", (0, -0.310, 0.030), (0.056, 0.030, 0.040), bevel=0.0))
    P.append(wbox("shroud_brace", "EN_Gunmetal", (0, -0.280, 0.052), (0.040, 0.020, 0.014), bevel=0.001))
    P += vents("vent_l", 0.058, -0.010, 0.026, 3, 0.022, 0.012, 0.014, 'left')
    P += vents("vent_r", -0.058, -0.010, 0.026, 3, 0.022, 0.012, 0.014, 'right')
    P.append(wpanel("prt_l", mat, (0.0675, 0.075, 0.040), (0.250, 0.0625), 'left'))
    P.append(wpanel("prt_r", mat, (-0.0675, 0.075, 0.040), (0.250, 0.0625), 'right'))
    P += hazard_side("haz_l", (0.0675, -0.06, 0.040), 0.060, 0.080, 'left', 5)
    P.append(wbox("mag_well", "EN_Frame", (0, 0.070, -0.050), (0.076, 0.110, 0.050), bevel=0.003))
    Mg.append(wbox("mag_drum", "EN_Plate_White", (0, 0.070, -0.150), (0.086, 0.130, 0.150),
                   bevel=0.006, taper=(0.94, 0.96)))
    Mg.append(wbox("mag_band", "EN_Plate_Orange", (0, 0.070, -0.216), (0.090, 0.132, 0.020),
                   bevel=0.002))
    body, mag = assemble(P, Mg, "enemy_heavy")
    grip = (0, 0.130, -0.026)
    mk = [marker("Grip", grip), marker("Muzzle", (0, -0.472, 0.030)),
          marker("Grip_Support", (0, -0.200, -0.030)), marker("Mag_Socket", (0, 0.070, -0.050))]
    origin_to_grip(body, mag, mk, grip)
    parent_to(body, mk + [mag])
    return body, mag


# --------------------------------------------------------------- marksman ----
def build_marksman():
    mat = wp_material("EN_WPN_marksman")
    P, Mg = [], []
    P.append(wbox("rcv_plate", "EN_Plate_White", (0, 0.080, 0.048), (0.070, 0.32, 0.086), bevel=0.003))
    P.append(wbox("rcv", "EN_Gunmetal", (0, 0.080, 0.045), (0.064, 0.36, 0.090), bevel=0.003))
    P.append(wcyl("barrel", "EN_Gunmetal", 0.0095, 0.50, (0, -0.37, 0.032)))
    P.append(wcyl("barrel_sleeve", "EN_Plate_White", 0.017, 0.20, (0, -0.24, 0.032)))
    P.append(wcyl("brake", "EN_Frame", 0.017, 0.070, (0, -0.645, 0.032)))
    P.append(wbox("cheek", "EN_Plate_White", (0, 0.180, 0.098), (0.052, 0.140, 0.030),
                  bevel=0.003))
    P.append(wbox("stock_rail", "EN_Gunmetal", (0, 0.290, 0.062), (0.024, 0.180, 0.020),
                  bevel=0.002))
    P.append(wbox("butt", "EN_Plate_White", (0, 0.380, 0.030), (0.048, 0.050, 0.110),
                  bevel=0.004))
    P.append(wbox("stock_brace", "EN_Gunmetal", (0, 0.320, -0.005), (0.018, 0.150, 0.048),
                  (12, 0, 0), bevel=0.002))
    P.append(wbox("grip", "EN_Frame", (0, 0.130, -0.062), (0.040, 0.052, 0.110), (-16, 0, 0),
                  bevel=0.003))
    P.append(wbox("trigger_guard", "EN_Gunmetal", (0, 0.055, -0.030), (0.034, 0.074, 0.014),
                  bevel=0.002))
    P.append(wcyl("scope_tube", "EN_Frame", 0.023, 0.230, (0, 0.010, 0.148)))
    P.append(wcyl("scope_lens", "EN_Metal", 0.021, 0.010, (0, -0.106, 0.148)))
    P.append(wbox("scope_mount", "EN_Gunmetal", (0, 0.020, 0.116), (0.040, 0.090, 0.030),
                  bevel=0.002))
    P.append(wbox("bipod_hub", "EN_Gunmetal", (0, -0.30, -0.004), (0.038, 0.040, 0.028),
                  bevel=0.002))
    for sgn in (1, -1):
        P.append(wbox("truss_rail_%d" % sgn, "EN_Gunmetal", (sgn * 0.024, -0.300, 0.006),
                      (0.010, 0.230, 0.014), bevel=0.001))
        for i, ty in enumerate((-0.220, -0.300, -0.380)):
            P.append(wbox("truss_strut_%d_%d" % (sgn, i), "EN_Gunmetal",
                          (sgn * 0.024, ty, 0.012), (0.010, 0.012, 0.026), bevel=0.001))
    P += vents("vent_l", 0.030, 0.040, 0.030, 3, 0.020, 0.012, 0.012, 'left')
    P += vents("vent_r", -0.030, 0.040, 0.030, 3, 0.020, 0.012, 0.012, 'right')
    P.append(wbox("bipod_l", "EN_Gunmetal", (0.026, -0.33, -0.040), (0.010, 0.016, 0.086),
                  (0, 12, 0), bevel=0.001))
    P.append(wbox("bipod_r", "EN_Gunmetal", (-0.026, -0.33, -0.040), (0.010, 0.016, 0.086),
                  (0, -12, 0), bevel=0.001))
    P.append(wpanel("prt_l", mat, (0.0335, 0.090, 0.045), (0.18, 0.045), 'left'))
    P.append(wpanel("prt_r", mat, (-0.0335, 0.090, 0.045), (0.18, 0.045), 'right'))
    P.append(wbox("mag_well", "EN_Frame", (0, 0.055, -0.040), (0.042, 0.074, 0.036), bevel=0.002))
    Mg.append(wbox("mag_body", "EN_Gunmetal", (0, 0.055, -0.104), (0.036, 0.058, 0.110),
                   (-6, 0, 0), bevel=0.003))
    Mg.append(wbox("mag_base", "EN_Plate_Orange", (0, 0.062, -0.162), (0.040, 0.066, 0.016),
                   (-6, 0, 0), bevel=0.002))
    body, mag = assemble(P, Mg, "enemy_marksman")
    grip = (0, 0.130, -0.020)
    mk = [marker("Grip", grip), marker("Muzzle", (0, -0.684, 0.032)),
          marker("Grip_Support", (0, -0.240, 0.010)), marker("Mag_Socket", (0, 0.055, -0.040))]
    origin_to_grip(body, mag, mk, grip)
    parent_to(body, mk + [mag])
    return body, mag


BUILDERS = {"rifle": build_rifle, "heavy": build_heavy, "marksman": build_marksman}


def build_weapon(name):
    for o in list(bpy.data.objects):
        if o.name.startswith(("rcv", "barrel", "brake", "stock", "butt", "grip", "mag_",
                              "optic", "scope", "rail", "hand_guard", "pump", "cheek",
                              "bipod", "sight", "trigger", "truss_", "vent_", "handle", "sling", "shroud_", "acc_band", "prt_", "haz_",
                              "shroud", "bore",
                              "enemy_rifle", "enemy_heavy", "enemy_marksman",
                              "Grip", "Muzzle")):
            bpy.data.objects.remove(o, do_unlink=True)
    return BUILDERS[name]()
