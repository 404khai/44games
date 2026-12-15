import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix, Euler

GRAFT_DIR = "/Users/admin/Library/Application Support/graft/roots/6ada5cd5d934485c84816ba422ee0e06/mounts/sentinel"
TEX_DIR = os.path.join(GRAFT_DIR, "art/textures/sentinel")
RENDER_DIR = os.path.expanduser("~/.capy/artifacts/captain-andre/renders/CAPY-6")
os.makedirs(RENDER_DIR, exist_ok=True)
os.makedirs(os.path.join(GRAFT_DIR, "art/blender"), exist_ok=True)
os.makedirs(os.path.join(GRAFT_DIR, "game/assets/characters/sentinel"), exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0

col_char = bpy.data.collections.new("Sentinel")
scene.collection.children.link(col_char)
col_env = bpy.data.collections.new("Render_Setup")
scene.collection.children.link(col_env)

def get_view3d_override():
    wm = bpy.context.window_manager
    for win in wm.windows:
        for area in win.screen.areas:
            if area.type == 'VIEW_3D':
                for region in area.regions:
                    if region.type == 'WINDOW':
                        return {"window": win, "screen": win.screen, "area": area, "region": region}
    return {}

def srgb_to_lin(r, g, b):
    def f(c):
        c /= 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b))

# ==============================================================================
# MATERIALS (Rich Marathon Graphic-Realism PBR + Packed High-Res Textures)
# ==============================================================================
def make_pbr_mat(name, color, metallic=0.1, roughness=0.38, coat=0.0, emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if coat > 0.0 and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = 0.16
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat

def make_tex_mat(name, tex_filename, metallic=0.10, roughness=0.38, coat=0.08):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(os.path.join(TEX_DIR, tex_filename))
    img.pack()
    tex.image = img
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if coat > 0.0 and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = 0.18
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat

mat_cobalt      = make_pbr_mat("Sentinel_Cobalt",      srgb_to_lin(8, 15, 206),   metallic=0.12, roughness=0.36, coat=0.10)
mat_cape_inner  = make_pbr_mat("Sentinel_Cape_Inner",  srgb_to_lin(6, 12, 162),   metallic=0.04, roughness=0.52, coat=0.0)
mat_navy        = make_pbr_mat("Sentinel_DarkNavy",    srgb_to_lin(10, 22, 68),   metallic=0.18, roughness=0.30, coat=0.20)
mat_charcoal    = make_pbr_mat("Sentinel_Charcoal",    srgb_to_lin(14, 18, 24),   metallic=0.32, roughness=0.42, coat=0.08)
mat_joint_dark  = make_pbr_mat("Sentinel_JointDark",   srgb_to_lin(18, 22, 28),   metallic=0.62, roughness=0.34)
mat_joint_grey  = make_pbr_mat("Sentinel_JointGrey",   srgb_to_lin(132, 142, 152),metallic=0.52, roughness=0.32)
mat_yellow      = make_pbr_mat("Sentinel_PaleYellow",  srgb_to_lin(208, 220, 114),metallic=0.06, roughness=0.46)
mat_glove       = make_pbr_mat("Sentinel_GloveGrey",   srgb_to_lin(92, 102, 112), metallic=0.05, roughness=0.56)
mat_red_glow    = make_pbr_mat("Sentinel_RedGlow",     (0.95, 0.012, 0.018),      metallic=0.0,  roughness=0.20,
                               emission=(1.0, 0.018, 0.024), emission_strength=2.1)
mat_red_cable   = make_pbr_mat("Sentinel_RedCable",    (0.82, 0.02, 0.025),       metallic=0.22, roughness=0.30,
                               emission=(0.95, 0.02, 0.025), emission_strength=0.6)

mat_cape_l      = make_tex_mat("Sentinel_Cape_Left",   "cape_left.png",       metallic=0.04, roughness=0.42, coat=0.06)
mat_cape_r      = make_tex_mat("Sentinel_Cape_Right",  "cape_right.png",      metallic=0.04, roughness=0.42, coat=0.06)
mat_helmet      = make_tex_mat("Sentinel_Helmet",      "helmet_tex.png",      metallic=0.22, roughness=0.24, coat=0.30)
mat_backpack    = make_tex_mat("Sentinel_Backpack",    "backpack_tex.png",    metallic=0.06, roughness=0.46, coat=0.02)
mat_torso_atlas = make_tex_mat("Sentinel_TorsoAtlas",  "torso_atlas.png",     metallic=0.14, roughness=0.34, coat=0.12)
mat_limbs_atlas = make_tex_mat("Sentinel_LimbsAtlas",  "limbs_boots_atlas.png",metallic=0.16, roughness=0.36, coat=0.12)

# ==============================================================================
# ARMATURE (Godot SkeletonProfileHumanoid + 30 Finger Bones + 16 Cape Bones)
# ==============================================================================
arm_data = bpy.data.armatures.new("Sentinel_Armature")
arm_data.display_type = 'OCTAHEDRAL'
arm_obj = bpy.data.objects.new("Sentinel_Armature", arm_data)
col_char.objects.link(arm_obj)

ov = get_view3d_override()
with bpy.context.temp_override(**ov):
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')

eb = arm_data.edit_bones
def add_bone(name, head, tail, parent_name=None, roll=0.0, use_connect=False):
    b = eb.new(name)
    b.head = Vector(head)
    b.tail = Vector(tail)
    b.roll = roll
    if parent_name:
        b.parent = eb[parent_name]
        b.use_connect = use_connect
    return b

add_bone("Root",       (0, 0.0, 0.000), (0, 0.0, 0.160))
add_bone("Hips",       (0, 0.0, 0.960), (0, 0.0, 1.080), "Root")
add_bone("Spine",      (0, 0.0, 1.080), (0, 0.0, 1.245), "Hips", use_connect=True)
add_bone("Chest",      (0, 0.0, 1.245), (0, 0.0, 1.430), "Spine", use_connect=True)
add_bone("UpperChest", (0, 0.0, 1.430), (0, 0.0, 1.615), "Chest", use_connect=True)
add_bone("Neck",       (0, 0.0, 1.615), (0, 0.0, 1.715), "UpperChest", use_connect=True)
add_bone("Head",       (0, 0.0, 1.715), (0, 0.0, 1.920), "Neck", use_connect=True)

# Slightly wider athletic shoulders (UpperArm head at +-0.212m, addressing Opus finding #13!)
SH_Z = 1.545
for side, s in [("Left", +1.0), ("Right", -1.0)]:
    add_bone(f"{side}Shoulder", (s*0.058, 0.0, SH_Z), (s*0.212, 0.0, SH_Z), "UpperChest")
    add_bone(f"{side}UpperArm", (s*0.212, 0.0, SH_Z), (s*0.490, 0.0, SH_Z), f"{side}Shoulder", use_connect=True)
    add_bone(f"{side}LowerArm", (s*0.490, 0.0, SH_Z), (s*0.760, 0.0, SH_Z), f"{side}UpperArm", use_connect=True)
    add_bone(f"{side}Hand",     (s*0.760, 0.0, SH_Z), (s*0.858, 0.0, SH_Z), f"{side}LowerArm", use_connect=True)

    t0 = Vector((s*0.785, -0.028, SH_Z - 0.012))
    t1 = t0 + Vector((s*0.032, -0.025, -0.008))
    t2 = t1 + Vector((s*0.028, -0.018, -0.006))
    t3 = t2 + Vector((s*0.023, -0.010, -0.004))
    add_bone(f"{side}ThumbMetacarpal", t0, t1, f"{side}Hand")
    add_bone(f"{side}ThumbProximal",   t1, t2, f"{side}ThumbMetacarpal", use_connect=True)
    add_bone(f"{side}ThumbDistal",     t2, t3, f"{side}ThumbProximal", use_connect=True)

    for fname, fy, l1, l2, l3 in [
        ("Index",  -0.031, 0.038, 0.028, 0.021),
        ("Middle", -0.010, 0.042, 0.030, 0.023),
        ("Ring",   +0.011, 0.039, 0.028, 0.021),
        ("Little", +0.031, 0.032, 0.023, 0.018),
    ]:
        p0 = Vector((s*0.855, fy, SH_Z))
        p1 = p0 + Vector((s*l1, 0, -0.003))
        p2 = p1 + Vector((s*l2, 0, -0.004))
        p3 = p2 + Vector((s*l3, 0, -0.004))
        add_bone(f"{side}{fname}Proximal",     p0, p1, f"{side}Hand")
        add_bone(f"{side}{fname}Intermediate", p1, p2, f"{side}{fname}Proximal", use_connect=True)
        add_bone(f"{side}{fname}Distal",       p2, p3, f"{side}{fname}Intermediate", use_connect=True)

for side, s in [("Left", +1.0), ("Right", -1.0)]:
    add_bone(f"{side}UpperLeg", (s*0.132, 0.000, 0.960), (s*0.146, 0.000, 0.545), "Hips")
    add_bone(f"{side}LowerLeg", (s*0.146, 0.000, 0.545), (s*0.156, 0.008, 0.155), f"{side}UpperLeg", use_connect=True)
    add_bone(f"{side}Foot",     (s*0.156, 0.008, 0.155), (s*0.156, -0.072, 0.024), f"{side}LowerLeg", use_connect=True)
    add_bone(f"{side}Toes",     (s*0.156, -0.072, 0.024),(s*0.156, -0.155, 0.024), f"{side}Foot", use_connect=True)

# 16 Cape Secondary-Motion Bones — hugging closer to body for natural vertical drape!
for tag, s in [("L", +1.0), ("R", -1.0)]:
    pts_in = [
        (s*0.095, 0.128, 1.56), (s*0.125, 0.155, 1.30),
        (s*0.155, 0.180, 1.04), (s*0.185, 0.205, 0.78), (s*0.215, 0.228, 0.54),
    ]
    for i in range(4):
        add_bone(f"Cape_{tag}_{i+1:02d}", pts_in[i], pts_in[i+1],
                 "UpperChest" if i == 0 else f"Cape_{tag}_{i:02d}", use_connect=(i > 0))
    pts_out = [
        (s*0.258, 0.042, 1.56), (s*0.302, 0.068, 1.30),
        (s*0.348, 0.094, 1.04), (s*0.394, 0.120, 0.78), (s*0.440, 0.145, 0.54),
    ]
    for i in range(4):
        add_bone(f"Cape_Outer{tag}_{i+1:02d}", pts_out[i], pts_out[i+1],
                 "UpperChest" if i == 0 else f"Cape_Outer{tag}_{i:02d}", use_connect=(i > 0))

with bpy.context.temp_override(**ov):
    bpy.ops.object.mode_set(mode='OBJECT')

print(f"Created SkeletonProfileHumanoid armature with {len(arm_data.bones)} bones")

# ==============================================================================
# MESH BUILDER & ZERO-LEAKAGE UV HELPERS
# ==============================================================================
all_char_meshes = []

def bind_rigid(obj, bone_name):
    obj.parent = arm_obj
    mod = obj.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm_obj
    vg = obj.vertex_groups.new(name=bone_name)
    all_idx = [v.index for v in obj.data.vertices]
    if all_idx:
        vg.add(all_idx, 1.0, 'REPLACE')

def finish_mesh(name, bm, mats, bone_name, bevel_w=0.003, bevel_segs=2, smooth=False):
    mesh = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    col_char.objects.link(obj)
    if isinstance(mats, list):
        for m in mats:
            obj.data.materials.append(m)
    else:
        obj.data.materials.append(mats)
    if bevel_w > 0:
        bev = obj.modifiers.new("Bevel", 'BEVEL')
        bev.width = bevel_w
        bev.segments = bevel_segs
        bev.limit_method = 'ANGLE'
        bev.angle_limit = math.radians(32.0)
    for p in obj.data.polygons:
        p.use_smooth = smooth
    if bone_name:
        bind_rigid(obj, bone_name)
    all_char_meshes.append(obj)
    return obj

def tile_uv_bounds(col, row, grid=4, pad=0.008):
    step = 1.0 / grid
    return col * step + pad, 1.0 - (row + 1) * step + pad, (col + 1) * step - pad, 1.0 - row * step - pad

def tile_solid_corner(col, row, grid=4):
    u0, v0, u1, v1 = tile_uv_bounds(col, row, grid=grid, pad=0.004)
    return (u0 + 0.006, v1 - 0.006)

def make_uv_box(name, center, dims, mat, bone_name, face_tiles=None, solid_tile=(3,3,4), rot_euler=(0,0,0), bevel_w=0.0035):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = dims
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((sx, sy, sz, 1.0)), verts=bm.verts)
    uv_layer = bm.loops.layers.uv.new("UVMap")
    face_tiles = face_tiles or {}
    solid_uv = tile_solid_corner(*solid_tile)
    for f in bm.faces:
        n = f.normal
        if n.y < -0.5:   key = '-Y'
        elif n.y > 0.5:  key = '+Y'
        elif n.x < -0.5: key = '-X'
        elif n.x > 0.5:  key = '+X'
        elif n.z > 0.5:  key = '+Z'
        else:            key = '-Z'
        if key in face_tiles:
            col, row, grid, flip_u = face_tiles[key]
            u0, v0, u1, v1 = tile_uv_bounds(col, row, grid=grid)
            for loop in f.loops:
                co = loop.vert.co
                if key == '-Y':   pu, pv = (co.x / sx) + 0.5, (co.z / sz) + 0.5
                elif key == '+Y': pu, pv = (-co.x / sx) + 0.5, (co.z / sz) + 0.5
                elif key == '-X': pu, pv = (-co.y / sy) + 0.5, (co.z / sz) + 0.5
                elif key == '+X': pu, pv = (co.y / sy) + 0.5, (co.z / sz) + 0.5
                elif key == '+Z': pu, pv = (co.x / sx) + 0.5, (co.y / sy) + 0.5
                else:             pu, pv = (co.x / sx) + 0.5, (-co.y / sy) + 0.5
                if flip_u:
                    pu = 1.0 - pu
                loop[uv_layer].uv = (u0 + pu * (u1 - u0), v0 + pv * (v1 - v0))
        else:
            for loop in f.loops:
                loop[uv_layer].uv = solid_uv
    rot_m = Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ rot_m, verts=bm.verts)
    return finish_mesh(name, bm, mat, bone_name, bevel_w=bevel_w)

# Faceted hard-surface arm segment with chamfered proximal/distal ends (fixes Opus #8 elbow overlap & #13 blocky arms!)
def make_arm_uv_shell(name, center, dims, mat, bone_name, s_sign, front_tile, outer_tile=None, solid_tile=None, end_taper=0.80, bevel_w=0.008):
    bm = bmesh.new()
    sx, sy, sz = dims
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    # 4 lengthwise rings along X: proximal chamfered end -> mid1 -> mid2 -> distal chamfered end
    xs = [-hx, -hx * 0.78, +hx * 0.78, +hx]
    scales = [end_taper, 1.0, 1.0, end_taper]
    # Octagonal hard-surface cross-section (flat front, flat outer, flat back, flat inner + 4 crisp chamfer flats!)
    c = 0.72
    oct_yz = [
        (-hy, -hz*c), (-hy, +hz*c),   # 0-1: FRONT (-Y) flat panel
        (-hy*c, +hz), (+hy*c, +hz),   # 2-3: OUTER (+Z) flat panel
        (+hy, +hz*c), (+hy, -hz*c),   # 4-5: BACK (+Y) flat panel
        (+hy*c, -hz), (-hy*c, -hz),   # 6-7: INNER (-Z) flat panel
    ]
    rings = []
    for xv, sc in zip(xs, scales):
        rings.append([bm.verts.new((xv, y * sc, z * sc)) for (y, z) in oct_yz])
    for ri in range(len(rings) - 1):
        ra, rb = rings[ri], rings[ri + 1]
        for i in range(8):
            j = (i + 1) % 8
            bm.faces.new([ra[i], ra[j], rb[j], rb[i]])
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    uv_layer = bm.loops.layers.uv.new("UVMap")
    solid_uv = tile_solid_corner(*(solid_tile or front_tile))
    for f in bm.faces:
        n = f.normal
        if n.y < -0.75 and front_tile is not None:
            u0, v0, u1, v1 = tile_uv_bounds(*front_tile)
            for lp in f.loops:
                co = lp.vert.co
                pv = max(0.0, min(1.0, 0.5 - s_sign * (co.x / sx)))
                pu = max(0.0, min(1.0, 0.5 + s_sign * (co.z / (sz * c))))
                lp[uv_layer].uv = (u0 + pu * (u1 - u0), v0 + pv * (v1 - v0))
        elif n.z > 0.75 and outer_tile is not None:
            u0, v0, u1, v1 = tile_uv_bounds(*outer_tile)
            for lp in f.loops:
                co = lp.vert.co
                pv = max(0.0, min(1.0, 0.5 - s_sign * (co.x / sx)))
                pu = max(0.0, min(1.0, 0.5 + s_sign * (co.y / (sy * c))))
                lp[uv_layer].uv = (u0 + pu * (u1 - u0), v0 + pv * (v1 - v0))
        else:
            for lp in f.loops:
                lp[uv_layer].uv = solid_uv
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center), verts=bm.verts)
    return finish_mesh(name, bm, mat, bone_name, bevel_w=bevel_w, bevel_segs=2, smooth=False)

# Faceted 8-sided hard-surface leg/thigh/shin armor shell with optional rear-knee clearance recess (fixes Opus #7 & #18!)
def make_faceted_limb(name, p0, p1, r0_xy, r1_xy, mat, bone_name, uv_tile=None, bulge=0.06, rear_cut_top=0.0, rear_cut_bot=0.0, bevel_w=0.003):
    bm = bmesh.new()
    v0, v1 = Vector(p0), Vector(p1)
    z_dir = (v1 - v0).normalized()
    up_ref = Vector((0, -1, 0)) if abs(z_dir.z) > 0.9 else Vector((0, 0, 1))
    x_dir = up_ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized() # points toward -Y (front) when vertical!

    # 8-point faceted armor cross-section (flat-beveled front shin/thigh plane + crisp side armor facets + flat rear!)
    c = 0.70
    oct_pts = [
        (-c,  1.0), (+c,  1.0),   # front face (y_dir = -Y)
        ( 1.0, +c), ( 1.0, -c),   # side 1
        (+c, -1.0), (-c, -1.0),   # rear face (-y_dir = +Y)
        (-1.0, -c), (-1.0, +c),   # side 2
    ]
    n_steps = 6
    rings = []
    for k in range(n_steps + 1):
        t = k / n_steps
        mid_b = 1.0 + bulge * math.sin(t * math.pi)
        rx = (r0_xy[0] * (1 - t) + r1_xy[0] * t) * mid_b
        ry = (r0_xy[1] * (1 - t) + r1_xy[1] * t) * mid_b
        c_pos = v0.lerp(v1, t)
        # Rear-knee flexion relief chamfer!
        rcut = rear_cut_top * ((1.0 - t) ** 2.2) + rear_cut_bot * (t ** 2.2)
        ring = []
        for ox, oy in oct_pts:
            ly = oy * ry
            # If on rear face (oy < 0), pull forward by rcut for clean 125-deg deep squat clearance!
            if oy < -0.5:
                ly += rcut
            ring.append(bm.verts.new(c_pos + x_dir * (ox * rx) + y_dir * ly))
        rings.append(ring)

    uv_layer = bm.loops.layers.uv.new("UVMap")
    solid_uv = tile_solid_corner(*uv_tile) if uv_tile else (0.01, 0.01)
    for k in range(n_steps):
        ra, rb = rings[k], rings[k + 1]
        for i in range(8):
            j = (i + 1) % 8
            f = bm.faces.new([ra[i], ra[j], rb[j], rb[i]])
            if uv_tile is not None and i in (0, 1, 7):
                u0, v0t, u1, v1t = tile_uv_bounds(*uv_tile)
                # Map front + front-side chamfers cleanly across [0..1]
                u_map = {7: (0.0, 0.22), 0: (0.22, 0.78), 1: (0.78, 1.0)}[i]
                tk0, tk1 = 1.0 - (k / n_steps), 1.0 - ((k + 1) / n_steps)
                for lp, (pu, pv) in zip(f.loops, [(u_map[0], tk0), (u_map[1], tk0), (u_map[1], tk1), (u_map[0], tk1)]):
                    lp[uv_layer].uv = (u0 + pu * (u1 - u0), v0t + pv * (v1t - v0t))
            else:
                for lp in f.loops:
                    lp[uv_layer].uv = solid_uv
    for cf in (bm.faces.new(list(reversed(rings[0]))), bm.faces.new(rings[-1])):
        for lp in cf.loops:
            lp[uv_layer].uv = solid_uv
    return finish_mesh(name, bm, mat, bone_name, bevel_w=bevel_w, bevel_segs=2, smooth=False)

def make_limb_tube(name, p0, p1, r0_xy, r1_xy, mat, bone_name, segs=20, uv_tile=None, bulge=0.04, smooth=True):
    bm = bmesh.new()
    v0, v1 = Vector(p0), Vector(p1)
    z_dir = (v1 - v0).normalized()
    up_ref = Vector((0, -1, 0)) if abs(z_dir.z) > 0.9 else Vector((0, 0, 1))
    x_dir = up_ref.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()
    rings, n_steps = [], 5
    for k in range(n_steps + 1):
        t = k / n_steps
        mb = 1.0 + bulge * math.sin(t * math.pi)
        rx, ry = (r0_xy[0]*(1-t) + r1_xy[0]*t)*mb, (r0_xy[1]*(1-t) + r1_xy[1]*t)*mb
        c = v0.lerp(v1, t)
        rings.append([bm.verts.new(c + x_dir*(rx*math.sin(2*math.pi*i/segs)) + y_dir*(ry*math.cos(2*math.pi*i/segs))) for i in range(segs)])
    uv_layer = bm.loops.layers.uv.new("UVMap")
    solid_uv = tile_solid_corner(*uv_tile) if uv_tile else (0.01, 0.01)
    for k in range(n_steps):
        ra, rb = rings[k], rings[k+1]
        for i in range(segs):
            j = (i + 1) % segs
            f = bm.faces.new([ra[i], ra[j], rb[j], rb[i]])
            if uv_tile is not None:
                u0, v0t, u1, v1t = tile_uv_bounds(*uv_tile)
                a0 = ((i / segs) + 0.5) % 1.0 - 0.5
                a1 = (((i + 1) / segs) + 0.5) % 1.0 - 0.5
                if abs(a0) < 0.22 and abs(a1) < 0.22:
                    fa0, fa1 = (a0 / 0.44) + 0.5, (a1 / 0.44) + 0.5
                    tk0, tk1 = 1.0 - (k / n_steps), 1.0 - ((k + 1) / n_steps)
                    for lp, (pu, pv) in zip(f.loops, [(fa0, tk0), (fa1, tk0), (fa1, tk1), (fa0, tk1)]):
                        lp[uv_layer].uv = (u0 + pu * (u1 - u0), v0t + pv * (v1t - v0t))
                else:
                    for lp in f.loops: lp[uv_layer].uv = solid_uv
    for cf in (bm.faces.new(list(reversed(rings[0]))), bm.faces.new(rings[-1])):
        for lp in cf.loops: lp[uv_layer].uv = solid_uv
    return finish_mesh(name, bm, mat, bone_name, bevel_w=0.0, smooth=smooth)

def make_sphere_joint(name, center, radius, mat, bone_name, scale=(1,1,1)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=18, v_segments=12, radius=radius)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ Matrix.Diagonal((*scale, 1.0)), verts=bm.verts)
    return finish_mesh(name, bm, mat, bone_name, bevel_w=0.0, smooth=True)

def make_cylinder(name, center, radius, depth, mat, bone_name, rot_euler=(0,0,0), segs=18, bevel_w=0.0015):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=radius, radius2=radius, depth=depth,
        matrix=Matrix.Translation(center) @ Euler(rot_euler, 'XYZ').to_matrix().to_4x4()
    )
    return finish_mesh(name, bm, mat, bone_name, bevel_w=bevel_w, smooth=True)

# ==============================================================================
# 1. HEAD, HELMET, FLUSH-SEATED NEON-RED FACE GLYPH & RAISED HEAD RIG (Opus #16)
# ==============================================================================
bm_helm = bmesh.new()
bmesh.ops.create_uvsphere(bm_helm, u_segments=48, v_segments=28, radius=1.0)
for v in bm_helm.verts:
    x, y, z = v.co.x, v.co.y, v.co.z
    jaw_taper = 1.0 if z >= 0.0 else (0.80 + 0.20 * (1.0 + z))
    # Contoured recessed front visor pocket so face glyph seats cleanly INSIDE the helmet silhouette!
    if y < -0.52 and -0.45 < z < 0.36:
        y = -0.52 + (y + 0.52) * 0.30
    v.co = Vector((x * 0.078 * jaw_taper, y * 0.094 * jaw_taper, 1.815 + z * 0.105))

uv_h = bm_helm.loops.layers.uv.new("UVMap")
for f in bm_helm.faces:
    fc = f.calc_center_median()
    for lp in f.loops:
        p = lp.vert.co - Vector((0, 0, 1.815))
        ang = math.atan2(p.x, -p.y)
        u = (ang / (2.0 * math.pi)) % 1.0
        if abs(u) < 0.02 or abs(u - 1.0) < 0.02:
            u = 0.0 if fc.x >= 0 else 1.0
        elif fc.y < 0 and fc.x < 0 and u < 0.2:
            u = 1.0
        elif fc.y < 0 and fc.x > 0 and u > 0.8:
            u = 0.0
        lp[uv_h].uv = (u, max(0.01, min(0.99, (p.z / 0.105) * 0.5 + 0.5)))
finish_mesh("Sentinel_Helmet_Shell", bm_helm, mat_helmet, "Head", bevel_w=0.0, smooth=True)

# Flush dark visor seated neatly inside the helmet recess (NOT floating proud!)
make_uv_box("Sentinel_Visor_Housing", (0.0, -0.072, 1.812), (0.086, 0.016, 0.102), mat_charcoal, "Head", bevel_w=0.002)

# Sleek glowing neon-red 3D 丰 face glyph + thin frame seated tightly against the visor!
def build_red_face_glyph():
    bm = bmesh.new()
    y_pos = -0.083
    cz = 1.812
    fw, fh, ft, depth = 0.082, 0.096, 0.0034, 0.0028
    def add_bar(cx, cz_b, w, h, d=depth):
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((cx, y_pos, cz_b)) @ Matrix.Diagonal((w, d, h, 1.0)))
    add_bar(0, cz + fh/2, fw + ft, ft)
    add_bar(0, cz - fh/2, fw + ft, ft)
    add_bar(-fw/2, cz, ft, fh)
    add_bar(+fw/2, cz, ft, fh)
    add_bar(0, cz - fh/2 - 0.014, ft * 1.15, 0.028)
    add_bar(0, cz + 0.002, 0.013, 0.080, depth * 1.3)
    add_bar(0, cz + 0.026, 0.062, 0.0115, depth * 1.3)
    add_bar(0, cz + 0.003, 0.046, 0.0115, depth * 1.3)
    add_bar(0, cz - 0.021, 0.066, 0.0125, depth * 1.3)
    finish_mesh("Sentinel_FaceGlyph_Red", bm, mat_red_glow, "Head", bevel_w=0.0003)
build_red_face_glyph()

# Angled chin respirator + integrated MT. -> chin guard
make_cylinder("Sentinel_Respirator_Snout", (0.0, -0.092, 1.728), radius=0.017, depth=0.064,
              mat=mat_charcoal, bone_name="Head", rot_euler=(math.radians(46), 0, 0), segs=18, bevel_w=0.002)
make_cylinder("Sentinel_Respirator_PortRing", (0.0, -0.116, 1.705), radius=0.011, depth=0.007,
              mat=mat_joint_grey, bone_name="Head", rot_euler=(math.radians(46), 0, 0), segs=18, bevel_w=0.001)
make_uv_box("Sentinel_Chin_Plate", (0.0, -0.058, 1.694), (0.092, 0.032, 0.032),
            mat_torso_atlas, "Head", face_tiles={'-Y': (1, 2, 4, False)}, solid_tile=(3, 3, 4), bevel_w=0.0025)

# ENLARGED & RAISED Rear/Side Head Rig (matches 09_sides_upper.png height while keeping rear ABD unobstructed!)
for h_tag, hs in [("L", +1.0), ("R", -1.0)]:
    make_uv_box(f"Sentinel_HeadRig_Pod_{h_tag}", (hs*0.056, 0.104, 1.832), (0.026, 0.054, 0.142), mat_charcoal, "Head", bevel_w=0.0025)
    make_uv_box(f"Sentinel_HeadRig_Arm_{h_tag}", (hs*0.064, 0.066, 1.820), (0.022, 0.046, 0.052), mat_charcoal, "Head", bevel_w=0.002)
    make_cylinder(f"Sentinel_HeadRig_TopPort_{h_tag}", (hs*0.056, 0.116, 1.886), radius=0.013, depth=0.030,
                  mat=mat_joint_dark, bone_name="Head", rot_euler=(0, math.radians(90), 0), segs=16, bevel_w=0.001)
    make_cylinder(f"Sentinel_HeadRig_LensRim_{h_tag}", (hs*0.056, 0.116, 1.886), radius=0.008, depth=0.033,
                  mat=mat_joint_grey, bone_name="Head", rot_euler=(0, math.radians(90), 0), segs=16, bevel_w=0.0008)
make_uv_box("Sentinel_HeadRig_LowerBridge", (0.0, 0.098, 1.766), (0.116, 0.038, 0.026), mat_charcoal, "Head", bevel_w=0.002)

for s_c in (-1.0, +1.0):
    bm_cab = bmesh.new()
    prev_ring = None
    for k in range(11):
        t = k / 10.0
        cy = 0.122 + 0.024 * math.sin(t * math.pi)
        cz = 1.772 - 0.075 * math.sin(t * math.pi * 0.85) - 0.025 * t
        cx = s_c * (0.018 + 0.008 * t)
        ring = [bm_cab.verts.new((cx + 0.006*math.cos(2*math.pi*i/10), cy + 0.006*math.sin(2*math.pi*i/10), cz)) for i in range(10)]
        if prev_ring:
            for i in range(10):
                j = (i + 1) % 10
                bm_cab.faces.new([prev_ring[i], prev_ring[j], ring[j], ring[i]])
        prev_ring = ring
    finish_mesh(f"Sentinel_HeadRig_Cable_{'L' if s_c>0 else 'R'}", bm_cab, mat_charcoal, "Head", bevel_w=0.0, smooth=True)

# ==============================================================================
# 2. ARMORED GORGET COLLAR & SHORTENED NECK (fixes Opus #13 bottle-neck look!)
# ==============================================================================
make_limb_tube("Sentinel_Neck", (0, 0.005, 1.625), (0, 0.0, 1.725), (0.068, 0.062), (0.052, 0.052),
               mat_navy, "Neck", segs=22, bulge=0.0, smooth=True)
# High sculpted dark-navy armored gorget & angled trapezius shoulder-bridge plates!
make_limb_tube("Sentinel_Collar_Gorget", (0, 0.002, 1.575), (0, 0.004, 1.672), (0.158, 0.088), (0.078, 0.068),
               mat_torso_atlas, "UpperChest", segs=20, uv_tile=(0, 3, 4), bulge=0.03, smooth=True)
for side, s in [("L", +1.0), ("R", -1.0)]:
    make_uv_box(f"Sentinel_TrapArmor_{side}", (s*0.135, 0.005, 1.608), (0.125, 0.135, 0.056),
                mat_navy, "UpperChest", rot_euler=(0, math.radians(s*14), 0), bevel_w=0.008)

# ==============================================================================
# 3. DENSE HARD-SURFACE TORSO, CHEST BLOCKS, WAIST R—S & SLEEK CURVED HOSE (Opus #13, #17)
# ==============================================================================
# Dense armored faceted chest & waist chassis (NO smooth mannequin bottle!)
make_faceted_limb("Sentinel_Torso_UpperCore", (0, 0.005, 1.38), (0, 0.005, 1.60), (0.172, 0.102), (0.188, 0.098),
                  mat_navy, "UpperChest", bulge=0.04, bevel_w=0.005)
make_faceted_limb("Sentinel_Torso_MidCore", (0, 0.005, 1.21), (0, 0.005, 1.40), (0.140, 0.092), (0.168, 0.098),
                  mat_navy, "Chest", bulge=0.02, bevel_w=0.005)
make_faceted_limb("Sentinel_Torso_WaistCore", (0, 0.008, 1.04), (0, 0.008, 1.22), (0.126, 0.086), (0.136, 0.090),
                  mat_charcoal, "Spine", bulge=0.0, bevel_w=0.005)

# Back mechanical spine column
make_uv_box("Sentinel_Back_SpineStrip", (0.0, 0.118, 1.26), (0.044, 0.030, 0.44), mat_charcoal, "Chest", bevel_w=0.003)
for idx, sz in enumerate([1.36, 1.29, 1.22, 1.15]):
    make_uv_box(f"Sentinel_Back_SpineRib_{idx}", (0.0, 0.132, sz), (0.026, 0.015, 0.022),
                mat_joint_grey if idx == 0 else mat_joint_dark, "Chest", bevel_w=0.0015)

# Chest Armor Blocks
make_uv_box("Sentinel_Chest_Sternum", (0.0, -0.096, 1.462), (0.116, 0.068, 0.164),
            mat_torso_atlas, "UpperChest", face_tiles={'-Y': (0, 0, 4, False)}, solid_tile=(1, 3, 4), bevel_w=0.004)
for i in range(5):
    make_uv_box(f"Sentinel_Chest_RibSlat_{i}", (-0.034 + i*0.017, -0.094, 1.328), (0.011, 0.052, 0.116),
                mat_cobalt, "Chest", bevel_w=0.0015)

make_uv_box("Sentinel_Chest_Pec_R", (-0.110, -0.084, 1.460), (0.104, 0.094, 0.132),
            mat_torso_atlas, "UpperChest",
            face_tiles={'-Y': (1, 0, 4, False), '-X': (3, 2, 4, False)}, solid_tile=(1, 3, 4), bevel_w=0.0045)
make_uv_box("Sentinel_Chest_Pec_L", (+0.110, -0.084, 1.460), (0.104, 0.094, 0.132),
            mat_torso_atlas, "UpperChest",
            face_tiles={'-Y': (2, 0, 4, False), '+X': (3, 2, 4, True)}, solid_tile=(1, 3, 4), bevel_w=0.0045)

make_uv_box("Sentinel_Chest_StrapTab_R", (-0.108, -0.072, 1.566), (0.098, 0.086, 0.076),
            mat_torso_atlas, "UpperChest", face_tiles={'-Y': (3, 0, 4, False)}, solid_tile=(1, 3, 4), bevel_w=0.004)
make_uv_box("Sentinel_Chest_StrapTab_L", (+0.108, -0.072, 1.566), (0.098, 0.086, 0.076),
            mat_torso_atlas, "UpperChest", face_tiles={'-Y': (3, 0, 4, True)}, solid_tile=(1, 3, 4), bevel_w=0.004)

make_uv_box("Sentinel_Ribcage_Plate_R", (-0.096, -0.076, 1.326), (0.110, 0.084, 0.104),
            mat_torso_atlas, "Chest", face_tiles={'-Y': (2, 2, 4, False)}, solid_tile=(1, 3, 4),
            rot_euler=(math.radians(-8), 0, math.radians(-10)), bevel_w=0.012)
make_uv_box("Sentinel_Ribcage_Plate_L", (+0.096, -0.076, 1.326), (0.110, 0.084, 0.104),
            mat_torso_atlas, "Chest", face_tiles={'-Y': (2, 2, 4, False)}, solid_tile=(1, 3, 4),
            rot_euler=(math.radians(-8), 0, math.radians(+10)), bevel_w=0.012)

# Waist Belt Blocks ("R—" / "—S")
make_uv_box("Sentinel_Waist_CenterBridge", (0.0, -0.076, 1.192), (0.084, 0.078, 0.076), mat_cobalt, "Spine", bevel_w=0.004)
make_uv_box("Sentinel_Waist_Block_R", (-0.098, -0.082, 1.192), (0.122, 0.094, 0.082),
            mat_torso_atlas, "Spine",
            face_tiles={'-Y': (0, 1, 4, False), '-X': (2, 1, 4, True)}, solid_tile=(1, 3, 4), bevel_w=0.004)
make_uv_box("Sentinel_Waist_Block_L", (+0.098, -0.082, 1.192), (0.122, 0.094, 0.082),
            mat_torso_atlas, "Spine",
            face_tiles={'-Y': (1, 1, 4, False), '+X': (2, 1, 4, False)}, solid_tile=(1, 3, 4), bevel_w=0.004)

# SLEEK, TUCKED CURVED COBALT WAIST HOSE (half previous thickness: r=0.020m, snug to body, upright "UESC"!)
def build_waist_hose():
    bm = bmesh.new()
    n_path, n_rad, r_tube = 20, 16, 0.020
    rings, path_pts = [], []
    for k in range(n_path + 1):
        t = k / n_path
        ang = -math.pi * 0.92 + t * math.pi * 0.96
        px = 0.066 + 0.068 * math.cos(ang)
        pz = 1.184 + 0.064 * math.sin(ang)
        py = -0.080 - 0.024 * math.sin(t * math.pi)
        path_pts.append(Vector((px, py, pz)))
    for k in range(n_path + 1):
        p = path_pts[k]
        tang = (path_pts[min(k+1, n_path)] - path_pts[max(k-1, 0)]).normalized()
        n_front = Vector((0, -1, 0))
        n_up = n_front.cross(tang).normalized()
        if n_up.z < 0: n_up = -n_up
        n_front = tang.cross(n_up).normalized()
        if n_front.y > 0: n_front = -n_front
        ring = []
        for i in range(n_rad):
            a = -math.pi + 2 * math.pi * i / n_rad
            ring.append(bm.verts.new(p + n_front * (r_tube * math.cos(a)) + n_up * (r_tube * math.sin(a))))
        rings.append(ring)
    uv_l = bm.loops.layers.uv.new("UVMap")
    u0, v0t, u1, v1t = tile_uv_bounds(3, 1, grid=4)
    solid_uv = tile_solid_corner(1, 3, grid=4)
    for k in range(n_path):
        ra, rb = rings[k], rings[k+1]
        for i in range(n_rad):
            j = (i + 1) % n_rad
            f = bm.faces.new([ra[i], ra[j], rb[j], rb[i]])
            a0 = -math.pi + 2 * math.pi * i / n_rad
            a1 = -math.pi + 2 * math.pi * (i + 1) / n_rad
            # Front-facing half of tube: a in [-pi/2, +pi/2] (where a=0 is straight toward -Y!)
            if -math.pi*0.48 <= a0 and a1 <= math.pi*0.48 and 0.16 <= k/n_path <= 0.84:
                pu0 = (k / n_path - 0.16) / 0.68
                pu1 = ((k + 1) / n_path - 0.16) / 0.68
                pv0 = (a0 / (math.pi * 0.96)) + 0.5
                pv1 = (a1 / (math.pi * 0.96)) + 0.5
                for lp, (pu, pv) in zip(f.loops, [(pu0, pv0), (pu0, pv1), (pu1, pv1), (pu1, pv0)]):
                    lp[uv_l].uv = (u0 + pu * (u1 - u0), v0t + pv * (v1t - v0t))
            else:
                for lp in f.loops:
                    lp[uv_l].uv = solid_uv
    finish_mesh("Sentinel_Waist_Hose", bm, mat_torso_atlas, "Spine", bevel_w=0.0, smooth=True)
build_waist_hose()

# Compact Pelvis Core (trimmed slightly narrower at lower hips for clean 105-deg deep squat clearance - Opus #7!)
make_faceted_limb("Sentinel_Pelvis_Core", (0, 0.005, 0.925), (0, 0.005, 1.075), (0.118, 0.072), (0.126, 0.080),
                  mat_charcoal, "Hips", bulge=0.02, bevel_w=0.005)
make_uv_box("Sentinel_Pelvis_Codpiece", (0.0, -0.076, 0.985), (0.064, 0.056, 0.158),
            mat_torso_atlas, "Hips", face_tiles={'-Y': (0, 2, 4, False)}, solid_tile=(1, 3, 4), bevel_w=0.006)
for side, s in [("L", +1.0), ("R", -1.0)]:
    make_sphere_joint(f"Sentinel_HipJoint_{side}", (s*0.132, 0.0, 0.960), 0.044, mat_joint_dark, "Hips")

# ==============================================================================
# 4. PALE-YELLOW BACK / SHOULDER PACK
# ==============================================================================
PACK_ROT = (math.radians(-18), 0, 0)
make_uv_box("Sentinel_Backpack_Center", (0.0, 0.175, 1.495), (0.236, 0.104, 0.250),
            mat_backpack, "UpperChest",
            face_tiles={'+Y': (0, 0, 2, False), '-X': (0, 1, 2, False), '+X': (0, 1, 2, True)},
            solid_tile=(1, 1, 2), rot_euler=PACK_ROT, bevel_w=0.004)
make_uv_box("Sentinel_Backpack_BlueLatch", (0.0, 0.218, 1.452), (0.048, 0.056, 0.104),
            mat_cobalt, "UpperChest", rot_euler=PACK_ROT, bevel_w=0.003)
make_uv_box("Sentinel_Backpack_RedLED", (0.0, 0.248, 1.430), (0.024, 0.010, 0.012),
            mat_red_glow, "UpperChest", rot_euler=PACK_ROT, bevel_w=0.001)
make_uv_box("Sentinel_Backpack_TopBar", (0.0, 0.132, 1.628), (0.195, 0.052, 0.044),
            mat_backpack, "UpperChest",
            face_tiles={'-Y': (0, 0, 2, False), '+Y': (0, 0, 2, False)},
            solid_tile=(1, 1, 2), rot_euler=PACK_ROT, bevel_w=0.003)
make_uv_box("Sentinel_Backpack_TopCenterCap", (0.0, 0.142, 1.646), (0.078, 0.048, 0.036),
            mat_yellow, "UpperChest", rot_euler=PACK_ROT, bevel_w=0.003)

for side, s in [("L", +1.0), ("R", -1.0)]:
    make_uv_box(f"Sentinel_Backpack_Strut_{side}", (s*0.072, 0.162, 1.615), (0.026, 0.028, 0.118),
                mat_yellow, "UpperChest", rot_euler=(math.radians(-24), 0, 0), bevel_w=0.002)
make_uv_box("Sentinel_Backpack_FinBody", (0.0, 0.232, 1.612), (0.138, 0.056, 0.092),
            mat_backpack, "UpperChest", face_tiles={'-Y': (1, 1, 2, False)}, solid_tile=(1, 1, 2),
            rot_euler=(math.radians(22), 0, 0), bevel_w=0.003)
make_cylinder("Sentinel_Backpack_PivotBoss", (0.0, 0.240, 1.635), radius=0.025, depth=0.148,
              mat=mat_yellow, bone_name="UpperChest", rot_euler=(0, math.radians(90), 0), segs=20, bevel_w=0.002)
make_uv_box("Sentinel_Backpack_FinProng", (0.0, 0.254, 1.682), (0.080, 0.018, 0.078),
            mat_yellow, "UpperChest", rot_euler=(math.radians(32), 0, 0), bevel_w=0.002)

for side, s in [("L", +1.0), ("R", -1.0)]:
    make_uv_box(f"Sentinel_Backpack_Wing_{side}", (s * 0.168, 0.206, 1.448), (0.124, 0.048, 0.132),
                mat_backpack, "UpperChest",
                face_tiles={'+Y': (1, 0, 2, False), '-X': (1, 0, 2, False), '+X': (1, 0, 2, False)},
                solid_tile=(1, 1, 2),
                rot_euler=(math.radians(-18), math.radians(s * 7), math.radians(-s * 14)), bevel_w=0.004)

# ==============================================================================
# 5. NATURAL DRAPED SPLIT COBALT CAPE — CLOSE TO BODY, OVER SHOULDERS, BROAD VERTICAL FOLDS (Opus #15!)
# ==============================================================================
def build_cape_panel(side_tag, s_sign, mat_cape):
    nu, nv = 32, 28
    bm = bmesh.new()
    grid_verts = []

    for iv in range(nv + 1):
        v = iv / nv # 0 = bottom hem (Z~0.535), 1 = top shoulder crest wrapping over collarbone!
        if v <= 0.88:
            z = 0.535 + (v / 0.88) * (1.592 - 0.535)
            sh_arch = 0.0
        else:
            tv = (v - 0.88) / 0.12
            # Smooth rounded shoulder-cap drape arching up and curving forward over the shoulder top!
            z = 1.592 + 0.040 * math.sin(tv * math.pi * 0.65)
            sh_arch = tv

        # Gentle natural gravity flare (NOT a rigid bell tent — hugs close in side view!)
        flare = (1.0 - v) ** 1.25
        row_v = []
        for iu in range(nu + 1):
            u = iu / nu # 0 = back spine split, 0.50 = outer side, 1.0 = front outer drape edge
            if u <= 0.48:
                tu = u / 0.48
                x_base = s_sign * (0.014 + tu * (0.245 + 0.140 * flare))
                # Sleek closer-to-body side profile (Y = 0.135 at top -> 0.235 at hem, matching 02_side_r.png!)
                y_base = 0.132 + 0.105 * flare - 0.042 * (tu ** 1.6)
            else:
                tu = (u - 0.48) / 0.52
                x_outer = 0.259 + 0.140 * flare
                x_front = 0.248 + 0.185 * flare
                x_base = s_sign * (x_outer * (1 - tu) + x_front * tu + 0.026 * math.sin(tu * math.pi))
                y_rear_outer = 0.090 + 0.105 * flare
                # Above shoulder (v > 0.90), drapes smoothly OVER top of shoulder to front chest edge (Y = -0.055)!
                # At T-pose arm axis (v in 0.81..0.90), front opening sits cleanly at Y = +0.045 so T-pose arms clear 100%!
                # Below shoulder (v < 0.81), front edge hangs smoothly down beside the arms!
                if v > 0.90:
                    t_top = (v - 0.90) / 0.10
                    y_front_edge = 0.045 * (1 - t_top) - 0.055 * t_top
                elif v > 0.81:
                    y_front_edge = 0.045
                else:
                    y_front_edge = 0.045 - 0.088 * ((0.81 - v) / 0.81) ** 0.70
                y_base = y_rear_outer * (1 - tu) + y_front_edge * tu

            # Top shoulder-cap wrap arching inward over the trapezius/collar!
            if sh_arch > 0.0:
                x_base *= (1.0 - 0.38 * (sh_arch ** 1.2))
                y_base = y_base * (1.0 - 0.58 * sh_arch) - 0.015 * sh_arch

            # Broad, realistic multi-frequency heavy-fabric vertical drapery folds (Opus #15!)
            v_fade = (1.0 - v) ** 1.25
            fold_broad = 0.024 * v_fade * math.sin(u * math.pi * 3.0 + (0.45 if s_sign > 0 else 0.0)) * math.sin(u * math.pi)
            fold_fine  = 0.009 * v_fade * math.sin(u * math.pi * 7.0 + 0.8) * math.sin(u * math.pi)
            fold = fold_broad + fold_fine
            y_base += fold
            x_base += s_sign * fold * 0.35

            # Organic gently sculpted bottom hem undulation (not a ruler-flat edge!)
            hem_wave = (0.020 * math.cos(u * math.pi * 2.5) + 0.008 * math.sin(u * math.pi * 5.0)) * ((1.0 - v) ** 2.0)
            z_cur = z + hem_wave
            row_v.append(bm.verts.new((x_base, y_base, z_cur)))
        grid_verts.append(row_v)

    uv_l = bm.loops.layers.uv.new("UVMap")
    for iv in range(nv):
        for iu in range(nu):
            v00, v10 = grid_verts[iv][iu], grid_verts[iv][iu + 1]
            v11, v01 = grid_verts[iv + 1][iu + 1], grid_verts[iv + 1][iu]
            if s_sign > 0:
                f = bm.faces.new([v00, v01, v11, v10])
                uvs = [(iu/nu, iv/nv), (iu/nu, (iv+1)/nv), ((iu+1)/nu, (iv+1)/nv), ((iu+1)/nu, iv/nv)]
            else:
                f = bm.faces.new([v00, v10, v11, v01])
                uvs = [(iu/nu, iv/nv), ((iu+1)/nu, iv/nv), ((iu+1)/nu, (iv+1)/nv), (iu/nu, (iv+1)/nv)]
            f.material_index = 0
            for lp, uv in zip(f.loops, uvs):
                lp[uv_l].uv = uv

    obj = finish_mesh(f"Sentinel_Cape_{side_tag}", bm, [mat_cape, mat_cape_inner], bone_name=None, bevel_w=0.0, smooth=True)
    sol = obj.modifiers.new("Solidify", 'SOLIDIFY')
    sol.thickness = 0.005
    sol.offset = -1.0
    sol.material_offset = 1
    sol.material_offset_rim = 1

    obj.parent = arm_obj
    arm_mod = obj.modifiers.new("Armature", 'ARMATURE')
    arm_mod.object = arm_obj

    bone_names = ["UpperChest"] + [f"Cape_{side_tag}_{i:02d}" for i in range(1, 5)] + [f"Cape_Outer{side_tag}_{i:02d}" for i in range(1, 5)]
    vgs = {bn: obj.vertex_groups.new(name=bn) for bn in bone_names}

    for iv in range(nv + 1):
        v = iv / nv
        for iu in range(nu + 1):
            u = iu / nu
            vidx = iv * (nu + 1) + iu
            w_chest = max(0.0, min(1.0, (v - 0.84) / 0.12))
            w_cape = 1.0 - w_chest
            w_outer = max(0.0, min(1.0, (u - 0.25) / 0.50))
            w_inner = 1.0 - w_outer

            seg_f = (1.0 - min(1.0, v / 0.88)) * 3.0
            i0 = max(0, min(3, int(math.floor(seg_f))))
            i1 = max(0, min(3, i0 + 1))
            frac = seg_f - i0

            weights = {}
            if w_chest > 0.001: weights["UpperChest"] = w_chest
            if w_cape > 0.001:
                for idx_b, wb in [(i0, 1.0 - frac), (i1, frac)]:
                    if wb > 0.001:
                        if w_inner > 0.001:
                            bn = f"Cape_{side_tag}_{idx_b+1:02d}"
                            weights[bn] = weights.get(bn, 0.0) + w_cape * w_inner * wb
                        if w_outer > 0.001:
                            bn = f"Cape_Outer{side_tag}_{idx_b+1:02d}"
                            weights[bn] = weights.get(bn, 0.0) + w_cape * w_outer * wb
            top4 = sorted(weights.items(), key=lambda kv: kv[1], reverse=True)[:4]
            tot = sum(w for _, w in top4)
            for bn, w in top4:
                vgs[bn].add([vidx], w / tot, 'REPLACE')
    return obj

build_cape_panel("L", +1.0, mat_cape_l)
build_cape_panel("R", -1.0, mat_cape_r)

# ==============================================================================
# 6. BEEFIER FACETED ARMS, SUNKEN ARMORED JOINTS & CHUNKY TACTICAL GLOVES (Opus #8, #13, #18!)
# ==============================================================================
for side, s in [("Left", +1.0), ("Right", -1.0)]:
    ua_bone, la_bone, hd_bone = f"{side}UpperArm", f"{side}LowerArm", f"{side}Hand"

    # Recessed Shoulder Socket + Armored Deltoid Cap (shrunk ball nested INSIDE armor housing!)
    make_sphere_joint(f"Sentinel_ShoulderBall_{side}", (s*0.212, 0.0, SH_Z), 0.036, mat_joint_dark, ua_bone)
    make_arm_uv_shell(f"Sentinel_ShoulderCuff_{side}", (s*0.228, 0.0, SH_Z), (0.072, 0.092, 0.094),
                      mat_charcoal, ua_bone, s, front_tile=None, solid_tile=(0, 0, 4), end_taper=0.86, bevel_w=0.006)

    # Beefy Faceted Octagonal Upper Arm (chamfered ends for clean >120-deg elbow flexion!)
    ua_tile = (1, 0, 4) if side == "Left" else (0, 0, 4)
    make_arm_uv_shell(f"Sentinel_UpperArm_{side}", (s*0.352, 0.0, SH_Z), (0.212, 0.084, 0.086),
                      mat_limbs_atlas, ua_bone, s, front_tile=ua_tile, solid_tile=(0, 0, 4), end_taper=0.76, bevel_w=0.006)

    # Compact Recessed Elbow Joint (light grey on Right, dark mechanical on Left)
    elbow_mat = mat_joint_grey if side == "Right" else mat_joint_dark
    make_sphere_joint(f"Sentinel_ElbowJoint_{side}", (s*0.490, 0.0, SH_Z), 0.031, elbow_mat, la_bone)

    # Beefy Faceted Octagonal Forearm ("N1"+O & outer "UESC" Right; "N2"+O Left)
    fa_tile = (3, 0, 4) if side == "Left" else (2, 0, 4)
    fa_outer = (0, 1, 4) if side == "Right" else None
    fa_solid = (3, 0, 4) if side == "Left" else (2, 0, 4)
    make_arm_uv_shell(f"Sentinel_Forearm_{side}", (s*0.625, 0.0, SH_Z), (0.214, 0.082, 0.084),
                      mat_limbs_atlas, la_bone, s, front_tile=fa_tile, outer_tile=fa_outer, solid_tile=fa_solid, end_taper=0.76, bevel_w=0.006)

    # Compact Recessed Wrist Axle
    make_sphere_joint(f"Sentinel_WristJoint_{side}", (s*0.760, 0.0, SH_Z), 0.022, mat_joint_dark, hd_bone)

    # CHUNKY ARMORED TACTICAL GLOVE PALM + KNUCKLE GUARD + 5 ARTICULATED FINGERS (Opus #18!)
    make_uv_box(f"Sentinel_Hand_{side}", (s*0.808, 0.0, SH_Z), (0.098, 0.086, 0.042), mat_glove, hd_bone, bevel_w=0.010)
    make_uv_box(f"Sentinel_HandKnuckleBar_{side}", (s*0.848, 0.0, SH_Z + 0.008), (0.024, 0.084, 0.028), mat_charcoal, hd_bone, bevel_w=0.004)
    if side == "Left":
        make_arm_uv_shell("Sentinel_HandBackPlate_Left", (s*0.806, 0.0, SH_Z + 0.018), (0.078, 0.074, 0.012),
                          mat_limbs_atlas, hd_bone, s, front_tile=None, outer_tile=(1, 1, 4), solid_tile=(1, 1, 4), end_taper=0.92, bevel_w=0.002)

    for bi, bname in enumerate([f"{side}ThumbMetacarpal", f"{side}ThumbProximal", f"{side}ThumbDistal"]):
        b = arm_data.bones[bname]
        r = 0.0128 - bi * 0.0014
        make_limb_tube(f"Sentinel_Finger_{bname}", b.head_local, b.tail_local, (r, r*0.92), (r*0.90, r*0.85),
                       mat_glove, bname, segs=10, bulge=0.04, smooth=True)
    for fname in ["Index", "Middle", "Ring", "Little"]:
        for si, sname in enumerate(["Proximal", "Intermediate", "Distal"]):
            bname = f"{side}{fname}{sname}"
            b = arm_data.bones[bname]
            r = (0.0112 if fname != "Little" else 0.0096) - si * 0.0012
            f_mat = mat_yellow if (side == "Left" and fname in ("Ring", "Little") and si == 2) else mat_glove
            make_limb_tube(f"Sentinel_Finger_{bname}", b.head_local, b.tail_local, (r, r*0.92), (r*0.90, r*0.85),
                           f_mat, bname, segs=10, bulge=0.04, smooth=True)

# ==============================================================================
# 7. FACETED HARD-SURFACE LEGS, SQUAT-SAFE CLEARANCE & GROUNDED SPLIT-BLOCK BOOTS (Opus #7, #14, #18!)
# ==============================================================================
for side, s in [("Left", +1.0), ("Right", -1.0)]:
    ul_bone, ll_bone, ft_bone, to_bone = f"{side}UpperLeg", f"{side}LowerLeg", f"{side}Foot", f"{side}Toes"

    # Trim tapered matte-black Hip Cuff (angled clearance at inner pelvis so 105-deg squat has ZERO hip-pelvis clipping!)
    make_uv_box(f"Sentinel_HipCuff_{side}", (s*0.138, -0.008, 0.888), (0.128, 0.126, 0.064),
                mat_limbs_atlas if side == "Right" else mat_charcoal, ul_bone,
                face_tiles={'-Y': (2, 1, 4, False)} if side == "Right" else None,
                solid_tile=(0, 0, 4), bevel_w=0.016)

    # FACETED HARD-SURFACE THIGH ARMOR (with rear lower-thigh relief chamfer for clean 125-deg knee squat!)
    thigh_mat = mat_cobalt if side == "Right" else mat_navy
    make_faceted_limb(f"Sentinel_ThighCore_{side}", (s*0.136, 0.0, 0.875), (s*0.146, 0.0, 0.595),
                      (0.080, 0.082), (0.060, 0.062), thigh_mat, ul_bone, bulge=0.06, rear_cut_bot=0.022, bevel_w=0.004)

    if side == "Right":
        make_uv_box("Sentinel_ThighStrap_Right", (-0.140, -0.076, 0.745), (0.098, 0.032, 0.244),
                    mat_limbs_atlas, ul_bone,
                    face_tiles={'-Y': (0, 2, 4, False)}, solid_tile=(0, 2, 4), bevel_w=0.005)
        make_uv_box("Sentinel_ThighPouch_Right", (-0.218, 0.006, 0.790), (0.056, 0.096, 0.134),
                    mat_limbs_atlas, ul_bone,
                    face_tiles={'-X': (3, 1, 4, False), '-Y': (3, 1, 4, False)}, solid_tile=(3, 1, 4), bevel_w=0.012)
    else:
        make_uv_box("Sentinel_ThighStrap_Left", (+0.140, -0.076, 0.740), (0.082, 0.028, 0.256),
                    mat_limbs_atlas, ul_bone,
                    face_tiles={'-Y': (1, 2, 4, False)}, solid_tile=(0, 0, 4), bevel_w=0.004)

    # Compact Recessed Knee Hinge + Contoured Beveled Knee Guard ("N3" / "N4")
    make_cylinder(f"Sentinel_KneeJoint_{side}", (s*0.146, 0.004, 0.545), radius=0.036, depth=0.086,
                  mat=mat_joint_dark, bone_name=ll_bone, rot_euler=(0, math.radians(90), 0), segs=18, bevel_w=0.002)
    knee_tile = (3, 2, 4, False) if side == "Left" else (2, 2, 4, False)
    make_uv_box(f"Sentinel_KneeGuard_{side}", (s*0.147, -0.054, 0.545), (0.098, 0.048, 0.120),
                mat_limbs_atlas, ll_bone,
                face_tiles={'-Y': knee_tile}, solid_tile=(3, 2, 4), bevel_w=0.016)

    # FACETED HARD-SURFACE UPPER SHIN (with top-rear flexion relief chamfer so deep squat stays clean!)
    if side == "Left":
        make_faceted_limb("Sentinel_ShinUpper_Left", (s*0.149, 0.002, 0.498), (s*0.155, 0.006, 0.278),
                          (0.066, 0.066), (0.042, 0.046), mat_limbs_atlas, ll_bone,
                          uv_tile=(0, 3, 4), bulge=0.08, rear_cut_top=0.024, bevel_w=0.004)
    else:
        make_faceted_limb("Sentinel_ShinUpper_Right", (s*0.149, 0.002, 0.498), (s*0.155, 0.006, 0.278),
                          (0.066, 0.066), (0.042, 0.046), mat_navy, ll_bone,
                          bulge=0.08, rear_cut_top=0.024, bevel_w=0.004)

    # Inboard-tucked Rear Calf Hydraulic Chamber + 3 Red Cables (lowered & tucked inboard to eliminate squat clipping - Opus #7!)
    make_uv_box(f"Sentinel_CalfRearBay_{side}", (s*0.151, 0.036, 0.398), (0.054, 0.024, 0.096), mat_charcoal, ll_bone, bevel_w=0.003)
    for ci, cx_off in enumerate([-0.015, 0.0, +0.015]):
        make_cylinder(f"Sentinel_CalfRedCable_{side}_{ci}", (s*0.151 + cx_off, 0.049, 0.398), radius=0.0042, depth=0.084,
                      mat=mat_red_cable, bone_name=ll_bone, segs=10, bevel_w=0.0)
    make_uv_box(f"Sentinel_CalfKneeFin_{side}", (s*0.151, 0.054, 0.422), (0.020, 0.026, 0.018),
                mat_charcoal, ll_bone, rot_euler=(math.radians(28), 0, 0), bevel_w=0.002)

    # Lower Faceted Matte-Black Ankle Shaft
    make_faceted_limb(f"Sentinel_AnkleShaft_{side}", (s*0.155, 0.006, 0.285), (s*0.156, 0.008, 0.148),
                      (0.040, 0.044), (0.036, 0.040), mat_charcoal, ll_bone, bulge=0.0, bevel_w=0.003)

    # Compact Ankle Ball Joint
    make_sphere_joint(f"Sentinel_AnkleBall_{side}", (s*0.156, 0.008, 0.152), 0.030, mat_joint_dark, ft_bone)

    # ==========================================================================
    # GROUNDED, COHESIVE SPLIT-BLOCK CYBER-BOOT (Opus #14 HIGH FIX!)
    # Flat-soled at Z=0.000, ZERO gaps, ZERO rest overlap between Foot and Toes!
    # ==========================================================================
    cx_b = s * 0.156

    # 1) Grounded Front Black Boot Body + Angled Pixel-Marked Instep (one solid flat-soled mesh on Foot bone!)
    #    Bottom sits flat on floor Z=0.000 from Y=-0.070 (flush behind toes!) to Y=+0.042 (flush against heel block!)
    #    Front face slopes gracefully backward from (-0.070, 0.046) up to (-0.038, 0.152) matching 02_side_r.png!
    bm_boot = bmesh.new()
    bx = 0.046
    boot_prof_yz = [
        (-0.070, 0.000),  # 0: front-bottom sole corner (flush with toes!)
        (+0.042, 0.000),  # 1: rear-bottom sole corner (flush with heel block!)
        (+0.042, 0.116),  # 2: rear-upper ankle heel junction
        (+0.024, 0.156),  # 3: top-rear ankle collar
        (-0.034, 0.156),  # 4: top-front instep crest
        (-0.070, 0.046),  # 5: front-lower instep knuckle (meets top of split toes cleanly!)
    ]
    rl = [bm_boot.verts.new((cx_b + bx, y, z)) for (y, z) in boot_prof_yz]
    rr = [bm_boot.verts.new((cx_b - bx, y, z)) for (y, z) in boot_prof_yz]
    nb = len(boot_prof_yz)
    for i in range(nb):
        j = (i + 1) % nb
        bm_boot.faces.new([rl[i], rl[j], rr[j], rr[i]])
    bm_boot.faces.new(rl)
    bm_boot.faces.new(list(reversed(rr)))
    bmesh.ops.recalc_face_normals(bm_boot, faces=bm_boot.faces)

    uv_bt = bm_boot.loops.layers.uv.new("UVMap")
    solid_boot = tile_solid_corner(1, 3, grid=4)
    for f in bm_boot.faces:
        n = f.normal
        # Front angled instep face (between vertices 4 and 5: normal points -Y and slightly +Z!)
        if n.y < -0.75 and n.z > 0.10:
            u0, v0t, u1, v1t = tile_uv_bounds(1, 3, grid=4)
            for lp in f.loops:
                co = lp.vert.co
                pu = max(0.0, min(1.0, 0.5 + (co.x - cx_b) / (2 * bx)))
                pv = max(0.0, min(1.0, (co.z - 0.046) / (0.156 - 0.046)))
                lp[uv_bt].uv = (u0 + pu * (u1 - u0), v0t + pv * (v1t - v0t))
        else:
            for lp in f.loops:
                lp[uv_bt].uv = solid_boot
    finish_mesh(f"Sentinel_BootFront_{side}", bm_boot, mat_limbs_atlas, ft_bone, bevel_w=0.004)

    # 2) Grounded Split-Toe Forefoot Sole (bound to Toes bone, flush from Y=-0.156 to Y=-0.072 -> ZERO overlap!)
    for ti, tx_off in enumerate([-0.0235, +0.0235]):
        bm_toe = bmesh.new()
        tx0, tx1 = cx_b + tx_off - 0.0205, cx_b + tx_off + 0.0205
        # Sleek beveled forefoot sole profile (flat bottom Z=0.000, sloped toe nose!)
        toe_prof = [(-0.156, 0.000), (-0.072, 0.000), (-0.072, 0.046), (-0.118, 0.044), (-0.156, 0.022)]
        tl = [bm_toe.verts.new((tx1, y, z)) for (y, z) in toe_prof]
        tr = [bm_toe.verts.new((tx0, y, z)) for (y, z) in toe_prof]
        for i in range(len(toe_prof)):
            j = (i + 1) % len(toe_prof)
            bm_toe.faces.new([tl[i], tl[j], tr[j], tr[i]])
        bm_toe.faces.new(tl)
        bm_toe.faces.new(list(reversed(tr)))
        finish_mesh(f"Sentinel_BootToe_{side}_{ti}", bm_toe, mat_charcoal, to_bone, bevel_w=0.003)

    make_uv_box(f"Sentinel_BootToeYellowTab_{side}", (cx_b, -0.090, 0.036), (0.014, 0.032, 0.024),
                mat_yellow, to_bone, rot_euler=(math.radians(-18), 0, 0), bevel_w=0.001)

    # 3) Attached Flat-Bottomed Light-Grey Pixel Heel Block (flush at Y=+0.042, Z=0.000..0.120!)
    bm_heel = bmesh.new()
    hx, hy_f, hy_b, hz_t, hz_m, hz_b = 0.047, 0.042, 0.136, 0.120, 0.052, 0.000
    prof_yz = [(hy_f, hz_t), (hy_b, hz_t), (hy_b, hz_m), (hy_b - 0.024, hz_b), (hy_f, hz_b)]
    ring_l = [bm_heel.verts.new((cx_b + hx, y, z)) for (y, z) in prof_yz]
    ring_r = [bm_heel.verts.new((cx_b - hx, y, z)) for (y, z) in prof_yz]
    for i in range(len(prof_yz)):
        j = (i + 1) % len(prof_yz)
        bm_heel.faces.new([ring_l[i], ring_l[j], ring_r[j], ring_r[i]])
    bm_heel.faces.new(ring_l)
    bm_heel.faces.new(list(reversed(ring_r)))
    bmesh.ops.recalc_face_normals(bm_heel, faces=bm_heel.faces)

    uv_hl = bm_heel.loops.layers.uv.new("UVMap")
    solid_heel = tile_solid_corner(3, 3, grid=4)
    for f in bm_heel.faces:
        n = f.normal
        if n.y > 0.45:
            u0, v0t, u1, v1t = tile_uv_bounds(2, 3, grid=4)
            for lp in f.loops:
                co = lp.vert.co
                pu = 0.5 - (co.x - cx_b) / (2 * hx)
                pv = max(0.0, min(1.0, co.z / hz_t))
                lp[uv_hl].uv = (u0 + pu * (u1 - u0), v0t + pv * (v1t - v0t))
        elif abs(n.x) > 0.7:
            u0, v0t, u1, v1t = tile_uv_bounds(3, 3, grid=4)
            for lp in f.loops:
                co = lp.vert.co
                pu = max(0.0, min(1.0, (co.y - hy_f) / (hy_b - hy_f)))
                pv = max(0.0, min(1.0, co.z / hz_t))
                lp[uv_hl].uv = (u0 + pu * (u1 - u0), v0t + pv * (v1t - v0t))
        else:
            for lp in f.loops:
                lp[uv_hl].uv = solid_heel
    finish_mesh(f"Sentinel_BootHeel_{side}", bm_heel, mat_limbs_atlas, ft_bone, bevel_w=0.003)

# ==============================================================================
# PACK ALL TEXTURES & EXPORT CLEAN T-POSE GLB
# ==============================================================================
bpy.ops.file.pack_all()

glb_path = os.path.join(GRAFT_DIR, "game/assets/characters/sentinel/sentinel.glb")
with bpy.context.temp_override(**ov):
    bpy.ops.object.select_all(action='DESELECT')
    arm_obj.select_set(True)
    for m in all_char_meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials='EXPORT',
        export_skins=True,
        export_all_influences=False,
        export_def_bones=True,
    )
print("Exported Pass 4 sentinel GLB:", glb_path, os.path.getsize(glb_path), "bytes")

# ==============================================================================
# STUDIO RENDER SETUP
# ==============================================================================
scene.render.engine = 'BLENDER_EEVEE'
scene.view_settings.view_transform = 'Standard'
scene.view_settings.exposure = -0.32

world = bpy.data.worlds.new("SentinelStudioWorld")
scene.world = world
world.use_nodes = True
wn = world.node_tree.nodes
wl = world.node_tree.links
wn.clear()
wout = wn.new("ShaderNodeOutputWorld")
mix_bg = wn.new("ShaderNodeMixShader")
lp = wn.new("ShaderNodeLightPath")
bg_cam = wn.new("ShaderNodeBackground")
bg_cam.inputs["Color"].default_value = srgb_to_lin(228, 232, 236) + (1.0,)
bg_cam.inputs["Strength"].default_value = 1.25
bg_env = wn.new("ShaderNodeBackground")
bg_env.inputs["Color"].default_value = (0.30, 0.33, 0.38, 1.0)
bg_env.inputs["Strength"].default_value = 0.58
wl.new(lp.outputs["Is Camera Ray"], mix_bg.inputs["Fac"])
wl.new(bg_env.outputs["Background"], mix_bg.inputs[1])
wl.new(bg_cam.outputs["Background"], mix_bg.inputs[2])
wl.new(mix_bg.outputs["Shader"], wout.inputs["Surface"])

def add_area_light(name, loc, target, energy, size, color=(1.0, 1.0, 1.0)):
    ld = bpy.data.lights.new(name, 'AREA')
    ld.energy = energy
    ld.size = size
    ld.color = color
    lo = bpy.data.objects.new(name, ld)
    lo.location = loc
    lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    col_env.objects.link(lo)
    return lo

add_area_light("KeyLight",   (-2.4, -3.4, 2.5), (0, 0, 1.0), 215.0, 2.0, (1.0, 0.99, 0.97))
add_area_light("FillLight",  ( 2.8, -2.6, 1.8), (0, 0, 1.0), 115.0, 2.6, (0.90, 0.95, 1.0))
add_area_light("BackKey",    ( 1.4,  3.4, 2.2), (0, 0, 1.0), 190.0, 2.0, (0.96, 0.98, 1.0))
add_area_light("BackFill",   (-2.0,  2.8, 1.4), (0, 0, 1.0),  95.0, 2.4, (0.92, 0.96, 1.0))

cam_data = bpy.data.cameras.new("RenderCam")
cam_obj = bpy.data.objects.new("RenderCam", cam_data)
col_env.objects.link(cam_obj)
scene.camera = cam_obj

def render_view(filename, loc, target, ortho=False, ortho_scale=2.10, lens=62, res=(900, 1500)):
    scene.render.resolution_x = res[0]
    scene.render.resolution_y = res[1]
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    cam_obj.location = loc
    cam_obj.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    if ortho:
        cam_data.type = 'ORTHO'
        cam_data.ortho_scale = ortho_scale
    else:
        cam_data.type = 'PERSP'
        cam_data.lens = lens
    out_path = os.path.join(RENDER_DIR, filename)
    scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    print("Rendered:", out_path)

# Save clean T-pose .blend FIRST (and delete any .blend1 backup!)
blend_path = os.path.join(GRAFT_DIR, "art/blender/sentinel.blend")
bpy.ops.wm.save_as_mainfile(filepath=blend_path)
if os.path.exists(blend_path + "1"):
    os.remove(blend_path + "1")
print("Saved Pass 4 sentinel blend:", blend_path, os.path.getsize(blend_path), "bytes")

# ==============================================================================
# POSE & RENDER SUITE (T-Pose + Turnaround + Closeups + Realistic Squat + Arms Overhead + Sword Swing + Sword Grip Closeup!)
# ==============================================================================
def reset_pose():
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.scale = (1, 1, 1)
    bpy.context.view_layer.update()

def move_w(bname, delta_world):
    pb = arm_obj.pose.bones[bname]
    pb.location = pb.bone.matrix_local.to_3x3().inverted() @ Vector(delta_world)

def rot_w(bname, axis_world, deg):
    pb = arm_obj.pose.bones[bname]
    axis_local = pb.bone.matrix_local.to_3x3().inverted() @ Vector(axis_world)
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = Matrix.Rotation(math.radians(deg), 3, axis_local).to_quaternion() @ pb.rotation_quaternion

# 1. T-Pose Rest Verification
reset_pose()
render_view("sentinel_tpose_front.png", (0, -4.2, 0.96), (0, 0, 0.96), ortho=True, ortho_scale=2.20, res=(1100, 1300))

# 2. Turnaround Standing Pose matching sentinel.webp
reset_pose()
rot_w("LeftUpperArm",  (0, 1, 0), +82)
rot_w("RightUpperArm", (0, 1, 0), -82)
rot_w("LeftLowerArm",  (1, 0, 0), +6)
rot_w("RightLowerArm", (1, 0, 0), +6)
for side, s in [("Left", +1.0), ("Right", -1.0)]:
    for fname in ["Index", "Middle", "Ring", "Little"]:
        rot_w(f"{side}{fname}Proximal",     (0, 1, 0), -s * 18)
        rot_w(f"{side}{fname}Intermediate", (0, 1, 0), -s * 24)
        rot_w(f"{side}{fname}Distal",       (0, 1, 0), -s * 18)
    rot_w(f"{side}ThumbProximal", (0, 1, 0), -s * 14)
    rot_w(f"{side}ThumbDistal",   (0, 1, 0), -s * 18)
rot_w("Cape_OuterL_01", (1, 0, 0), -16)
rot_w("Cape_OuterR_01", (1, 0, 0), -16)
rot_w("Cape_OuterL_02", (1, 0, 0), +8)
rot_w("Cape_OuterR_02", (1, 0, 0), +8)
bpy.context.view_layer.update()

render_view("sentinel_front.png",  ( 0.0, -4.5, 0.96), (0, 0, 0.96), ortho=True, ortho_scale=2.10, res=(760, 1450))
render_view("sentinel_side_r.png", (-4.5,  0.0, 0.96), (0, 0, 0.96), ortho=True, ortho_scale=2.10, res=(680, 1450))
render_view("sentinel_side_l.png", (+4.5,  0.0, 0.96), (0, 0, 0.96), ortho=True, ortho_scale=2.10, res=(680, 1450))
render_view("sentinel_back.png",   ( 0.0, +4.5, 0.96), (0, 0, 0.96), ortho=True, ortho_scale=2.10, res=(760, 1450))
render_view("sentinel_closeup_head_chest.png", (-0.95, -1.65, 1.58), (0.0, 0.0, 1.46), lens=68, ortho=False, res=(1000, 1250))
render_view("sentinel_closeup_boots.png",      (-0.90, -1.28, 0.34), (0.0, 0.0, 0.22), lens=62, ortho=False, res=(1000, 950))

# 3A. DEEP SQUAT — true deep ~115-deg knee flexion with cape HANGING NATURALLY behind crouched thighs (Opus #7!)
reset_pose()
move_w("Hips", (0.0, 0.09, -0.44))
rot_w("Spine",         (1, 0, 0), +18)
rot_w("Chest",         (1, 0, 0), +12)
rot_w("Head",          (1, 0, 0), -22)
rot_w("LeftUpperLeg",  (1, 0, 0), -106)
rot_w("RightUpperLeg", (1, 0, 0), -106)
rot_w("LeftUpperLeg",  (0, 0, 1), +14)
rot_w("RightUpperLeg", (0, 0, 1), -14)
rot_w("LeftLowerLeg",  (1, 0, 0), +124)
rot_w("RightLowerLeg", (1, 0, 0), +124)
rot_w("LeftFoot",      (1, 0, 0), -18)
rot_w("RightFoot",     (1, 0, 0), -18)
rot_w("LeftUpperArm",  (0, 1, 0), +64)
rot_w("RightUpperArm", (0, 1, 0), -64)
rot_w("LeftUpperArm",  (0, 0, 1), -32)
rot_w("RightUpperArm", (0, 0, 1), +32)
rot_w("LeftLowerArm",  (1, 0, 0), -48)
rot_w("RightLowerArm", (1, 0, 0), -48)
# Natural downward cape drape behind the squat (gentle gravity hang, NOT lifted horizontally!)
for tag in ("L", "R"):
    rot_w(f"Cape_{tag}_01",      (1, 0, 0), -12) # cancels torso forward lean so cape hangs naturally down-back!
    rot_w(f"Cape_{tag}_02",      (1, 0, 0), -14)
    rot_w(f"Cape_{tag}_03",      (1, 0, 0), +10)
    rot_w(f"Cape_Outer{tag}_01", (1, 0, 0), -10)
    rot_w(f"Cape_Outer{tag}_02", (1, 0, 0), -10)
bpy.context.view_layer.update()
render_view("pose_deep_squat.png", (-2.05, -2.25, 1.00), (0.0, 0.06, 0.66), lens=50, ortho=False, res=(1050, 1250))

# 3B. ARMS OVERHEAD
reset_pose()
rot_w("Chest",         (1, 0, 0), +6)
rot_w("LeftShoulder",  (0, 1, 0), -18)
rot_w("RightShoulder", (0, 1, 0), +18)
rot_w("LeftUpperArm",  (0, 1, 0), -66)
rot_w("RightUpperArm", (0, 1, 0), +66)
rot_w("LeftLowerArm",  (0, 1, 0), -14)
rot_w("RightLowerArm", (0, 1, 0), +14)
for tag in ("L", "R"):
    rot_w(f"Cape_{tag}_01",      (1, 0, 0), +8)
    rot_w(f"Cape_Outer{tag}_01", (1, 0, 0), +10)
bpy.context.view_layer.update()
render_view("pose_arms_overhead.png", (-1.50, -3.55, 1.38), (0.0, 0.0, 1.18), lens=50, ortho=False, res=(1050, 1350))

# 3C. SWORD SWING + DEDICATED SWORD GRIP CLOSE-UP (Opus #9!)
reset_pose()
sword_glb = os.path.join(GRAFT_DIR, "game/assets/weapons/sword/sword.glb")
before_objs = set(bpy.data.objects)
with bpy.context.temp_override(**ov):
    bpy.ops.import_scene.gltf(filepath=sword_glb)
sword_objs = list(set(bpy.data.objects) - before_objs)
for sr in [o for o in sword_objs if o.parent is None]:
    sr.parent = arm_obj
    sr.parent_type = 'BONE'
    sr.parent_bone = "RightHand"
    # Seat dark grip shaft right inside the curled fingers, with swept white knuckle bow protecting the back of the knuckles!
    sr.location = (0.0, 0.088, -0.036)
    sr.rotation_mode = 'XYZ'
    sr.rotation_euler = (math.radians(90), math.radians(0), math.radians(90))

move_w("Hips", (0.0, -0.06, -0.15))
rot_w("Hips",          (0, 0, 1), -26)
rot_w("Spine",         (0, 0, 1), +18)
rot_w("Chest",         (0, 0, 1), +28)
rot_w("Chest",         (1, 0, 0), -10)
rot_w("Head",          (0, 0, 1), -22)
rot_w("Head",          (1, 0, 0), +8)
rot_w("RightUpperArm", (0, 1, 0), -16)
rot_w("RightUpperArm", (0, 0, 1), +56)
rot_w("RightLowerArm", (0, 0, 1), +24)
rot_w("RightHand",     (0, 1, 0), -18)
for fname in ["Index", "Middle", "Ring", "Little"]:
    rot_w(f"Right{fname}Proximal",     (0, 1, 0), +76)
    rot_w(f"Right{fname}Intermediate", (0, 1, 0), +84)
    rot_w(f"Right{fname}Distal",       (0, 1, 0), +52)
rot_w("RightThumbMetacarpal", (0, 0, 1), -32)
rot_w("RightThumbProximal",   (0, 1, 0), +48)
rot_w("RightThumbDistal",     (0, 1, 0), +42)
rot_w("LeftUpperArm",  (0, 1, 0), +48)
rot_w("LeftUpperArm",  (0, 0, 1), +36)
rot_w("LeftLowerArm",  (1, 0, 0), -36)
rot_w("RightUpperLeg", (1, 0, 0), -42)
rot_w("RightLowerLeg", (1, 0, 0), +46)
rot_w("RightFoot",     (1, 0, 0), -4)
rot_w("LeftUpperLeg",  (1, 0, 0), +24)
rot_w("LeftLowerLeg",  (1, 0, 0), +20)
rot_w("LeftFoot",      (1, 0, 0), -30)
for tag in ("L", "R"):
    rot_w(f"Cape_{tag}_01",      (1, 0, 0), +24)
    rot_w(f"Cape_{tag}_02",      (0, 0, 1), -24)
    rot_w(f"Cape_{tag}_03",      (1, 0, 0), +16)
    rot_w(f"Cape_Outer{tag}_01", (1, 0, 0), +26)
    rot_w(f"Cape_Outer{tag}_02", (0, 0, 1), -20)
bpy.context.view_layer.update()

render_view("pose_sword_swing.png", (-2.05, -3.35, 1.38), (-0.12, 0.0, 1.05), lens=48, ortho=False, res=(1150, 1350))
# Compute exact world position of RightHand for dedicated Sword Grip Close-Up!
hand_wpos = arm_obj.matrix_world @ arm_obj.pose.bones["RightHand"].tail
render_view("pose_sword_grip_closeup.png",
            (hand_wpos.x - 0.35, hand_wpos.y - 0.45, hand_wpos.z + 0.16),
            (hand_wpos.x, hand_wpos.y, hand_wpos.z), lens=75, ortho=False, res=(950, 950))

# Remove temporary sword import, restore clean T-pose & capture viewport screenshot!
for o in sword_objs:
    if o.name in bpy.data.objects:
        bpy.data.objects.remove(o, do_unlink=True)

reset_pose()
if ov:
    for space in ov["area"].spaces:
        if space.type == 'VIEW_3D':
            space.shading.type = 'MATERIAL'
    with bpy.context.temp_override(**ov):
        bpy.ops.object.select_all(action='DESELECT')
        arm_obj.select_set(True)
        for m in all_char_meshes:
            m.select_set(True)
        bpy.ops.view3d.view_selected()
        bpy.ops.screen.screenshot(filepath=os.path.join(RENDER_DIR, "blender_viewport.png"))

print("PASS 4 FINAL SENTINEL BUILD COMPLETE")
