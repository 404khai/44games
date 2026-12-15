import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix

GRAFT_DIR = "/Users/admin/Library/Application Support/graft/roots/6ada5cd5d934485c84816ba422ee0e06/mounts/sentinel"
RENDER_DIR = os.path.expanduser("~/.capy/artifacts/captain-andre/renders/CAPY-6")
os.makedirs(RENDER_DIR, exist_ok=True)
os.makedirs(os.path.join(GRAFT_DIR, "art/blender"), exist_ok=True)
os.makedirs(os.path.join(GRAFT_DIR, "game/assets/weapons/sword"), exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0

col_sword = bpy.data.collections.new("Sentinel_Sword")
scene.collection.children.link(col_sword)
col_env = bpy.data.collections.new("Render_Setup")
scene.collection.children.link(col_env)

def srgb_to_lin(r, g, b):
    def f(c):
        c /= 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b))

def make_mat(name, color, metallic=0.0, roughness=0.4, emission=None, emission_strength=0.0, coat=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True  # Exports clean doubleSided: false in glTF!
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if coat > 0.0 and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = 0.08
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat

# Tuned PBR colors so white guard facets (~0.56 linear) NEVER blow out and blade bevels pop with metallic contrast!
mat_blade_silver = make_mat("Sword_Blade_Silver",  srgb_to_lin(212, 218, 226), metallic=0.92, roughness=0.18)
mat_blade_bevel  = make_mat("Sword_Blade_Bevel",   srgb_to_lin(116, 126, 140), metallic=0.90, roughness=0.28)
mat_guard_white  = make_mat("Sword_Guard_White",   srgb_to_lin(196, 202, 210), metallic=0.08, roughness=0.40)
mat_hilt_dark    = make_mat("Sword_Hilt_DarkGrey", srgb_to_lin(72, 78, 88),    metallic=0.65, roughness=0.38)
mat_hilt_panel   = make_mat("Sword_Hilt_Panel",    srgb_to_lin(46, 51, 59),    metallic=0.58, roughness=0.46)
mat_ring_grey    = make_mat("Sword_Ring_MedGrey",  srgb_to_lin(136, 144, 154), metallic=0.78, roughness=0.26)
mat_red_gem      = make_mat("Sword_Red_Gem",       (0.88, 0.015, 0.02),        metallic=0.10, roughness=0.06,
                            emission=(0.98, 0.02, 0.025), emission_strength=1.2, coat=1.0)

# Root & Grip marker right at the geometric center of the bare handle (0, 0, 0)!
sword_root = bpy.data.objects.new("SentinelSword_Root", None)
sword_root.empty_display_type = 'PLAIN_AXES'
sword_root.empty_display_size = 0.06
col_sword.objects.link(sword_root)

grip_empty = bpy.data.objects.new("Grip", None)
grip_empty.empty_display_type = 'ARROWS'
grip_empty.empty_display_size = 0.05
grip_empty.location = (0.0, 0.0, 0.0)
grip_empty.parent = sword_root
col_sword.objects.link(grip_empty)

def create_mesh_obj(name, bm, mat, bevel_width=0.0014, bevel_segs=2, parent=sword_root):
    mesh = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    col_sword.objects.link(obj)
    obj.parent = parent
    if isinstance(mat, list):
        for m in mat:
            obj.data.materials.append(m)
    else:
        obj.data.materials.append(mat)
    if bevel_width > 0:
        bev = obj.modifiers.new("Bevel", 'BEVEL')
        bev.width = bevel_width
        bev.segments = bevel_segs
        bev.limit_method = 'ANGLE'
        bev.angle_limit = math.radians(28.0)
    for p in obj.data.polygons:
        p.use_smooth = False
    return obj

def make_yz_prism(name, pts_yz, half_thick, mat, bevel_face_inset=0.0, face_extra_x=0.0, bevel_width=0.0014):
    bm = bmesh.new()
    n = len(pts_yz)
    if bevel_face_inset > 0.0:
        cy = sum(p[0] for p in pts_yz) / n
        cz = sum(p[1] for p in pts_yz) / n
        ring_p_out = [bm.verts.new((+half_thick, y, z)) for (y, z) in pts_yz]
        ring_m_out = [bm.verts.new((-half_thick, y, z)) for (y, z) in pts_yz]
        pts_in = [(cy + (y - cy) * (1.0 - bevel_face_inset), cz + (z - cz) * (1.0 - bevel_face_inset)) for (y, z) in pts_yz]
        x_in = half_thick + face_extra_x
        ring_p_in = [bm.verts.new((+x_in, y, z)) for (y, z) in pts_in]
        ring_m_in = [bm.verts.new((-x_in, y, z)) for (y, z) in pts_in]
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new([ring_p_out[i], ring_p_out[j], ring_m_out[j], ring_m_out[i]])
            bm.faces.new([ring_p_out[i], ring_p_in[i], ring_p_in[j], ring_p_out[j]])
            bm.faces.new([ring_m_out[j], ring_m_in[j], ring_m_in[i], ring_m_out[i]])
        bm.faces.new(ring_p_in)
        bm.faces.new(list(reversed(ring_m_in)))
    else:
        ring_p = [bm.verts.new((+half_thick, y, z)) for (y, z) in pts_yz]
        ring_m = [bm.verts.new((-half_thick, y, z)) for (y, z) in pts_yz]
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new([ring_p[i], ring_p[j], ring_m[j], ring_m[i]])
        bm.faces.new(ring_p)
        bm.faces.new(list(reversed(ring_m)))
    return create_mesh_obj(name, bm, mat, bevel_width=bevel_width)

# Total length L = 1.26 m. Bare grip runs u=0.015..0.200 -> geometric center u=0.108 -> Z0 = -0.108*L = -0.136 m!
L = 1.26
Z0 = -0.136
def uz(u):
    return Z0 + u * L

# ==============================================================================
# 1. STRAIGHT SILVER BLADE — distinct bright central flat panel, crisp stepped darker bevels, lengthened faceted spear tip!
# ==============================================================================
bm_blade = bmesh.new()
def add_blade_ring(z, yc, xc, yg, xg, yb, xb, ye, xe=0.0007):
    # 16-vert profile with crisp recessed step groove between bright central panel and angled darker bevel!
    pts = [
        (+xc, -yc, z), (+xc, +yc, z),   # 0-1: +X bright central flat panel
        (+xg, +yg, z), (+xb, +yb, z),   # 2-3: stepped ridge back
        (+xe, +ye, z), (-xe, +ye, z),   # 4-5: cutting edge back
        (-xb, +yb, z), (-xg, +yg, z),   # 6-7: stepped ridge back (-X)
        (-xc, +yc, z), (-xc, -yc, z),   # 8-9: -X bright central flat panel
        (-xg, -yg, z), (-xb, -yb, z),   # 10-11: stepped ridge front (-X)
        (-xe, -ye, z), (+xe, -ye, z),   # 12-13: cutting edge front
        (+xb, -yb, z), (+xg, -yg, z),   # 14-15: stepped ridge front (+X)
    ]
    return [bm_blade.verts.new(p) for p in pts]

r0 = add_blade_ring(uz(0.255), yc=0.0102, xc=0.0092, yg=0.0120, xg=0.0066, yb=0.0168, xb=0.0062, ye=0.0235)
r1 = add_blade_ring(uz(0.600), yc=0.0102, xc=0.0090, yg=0.0120, xg=0.0064, yb=0.0168, xb=0.0060, ye=0.0235)
r2 = add_blade_ring(uz(0.916), yc=0.0100, xc=0.0086, yg=0.0118, xg=0.0060, yb=0.0166, xb=0.0056, ye=0.0232)
# Lengthened multi-faceted spear point (u=0.916 .. 1.000 = 10.6 cm crisp faceted tip!)
r3 = add_blade_ring(uz(0.948), yc=0.0005, xc=0.0064, yg=0.0032, xg=0.0046, yb=0.0102, xb=0.0042, ye=0.0156, xe=0.0006)
r4 = add_blade_ring(uz(0.978), yc=0.0003, xc=0.0032, yg=0.0014, xg=0.0024, yb=0.0040, xb=0.0020, ye=0.0074, xe=0.0004)
v_tip = bm_blade.verts.new((0.0, 0.0, uz(1.000)))

rings = [r0, r1, r2, r3, r4]
nr = len(r0)
central_quads = {0, 8}
for ri in range(len(rings) - 1):
    a, b = rings[ri], rings[ri + 1]
    for i in range(nr):
        j = (i + 1) % nr
        f = bm_blade.faces.new([a[i], a[j], b[j], b[i]])
        f.material_index = 0 if (i in central_quads and ri < 3) else 1
for i in range(nr):
    j = (i + 1) % nr
    f = bm_blade.faces.new([r4[i], r4[j], v_tip])
    f.material_index = 1
bm_blade.faces.new(list(reversed(r0))).material_index = 1
obj_blade = create_mesh_obj("Sword_Blade", bm_blade, [mat_blade_silver, mat_blade_bevel], bevel_width=0.0)

# ==============================================================================
# 2. GRIP SHAFT, ANGLED POMMEL CAP & FACETED BACK-EDGE WHITE SHARDS
# ==============================================================================
make_yz_prism("Sword_Grip_Shaft", [
    (-0.0125, uz(0.245)), (+0.0125, uz(0.245)), (+0.0125, uz(0.018)),
    (+0.0065, uz(0.000)), (-0.0060, uz(0.000)), (-0.0125, uz(0.018)),
], half_thick=0.0110, mat=mat_hilt_dark, bevel_width=0.0018)

# Crisp angled dark pommel end-cap where the knuckle bow meets the shaft
make_yz_prism("Sword_Pommel_Cap", [
    (-0.0145, uz(0.024)), (+0.0145, uz(0.024)), (+0.0110, uz(0.004)),
    (+0.0040, uz(-0.003)), (-0.0055, uz(-0.003)), (-0.0135, uz(0.009)),
], half_thick=0.0122, mat=mat_hilt_panel, bevel_face_inset=0.22, face_extra_x=0.0022, bevel_width=0.0012)

# Faceted white armor shards along +Y back edge of grip (rich 3D ridge facets!)
make_yz_prism("Sword_Grip_WhiteShard_Top", [
    (+0.009, uz(0.162)), (+0.020, uz(0.168)), (+0.022, uz(0.128)), (+0.013, uz(0.116)), (+0.008, uz(0.128)),
], half_thick=0.0112, mat=mat_guard_white, bevel_face_inset=0.45, face_extra_x=0.0052, bevel_width=0.0014)

make_yz_prism("Sword_Grip_WhiteShard_Mid", [
    (+0.010, uz(0.112)), (+0.021, uz(0.110)), (+0.020, uz(0.094)), (+0.010, uz(0.100)),
], half_thick=0.0112, mat=mat_guard_white, bevel_face_inset=0.42, face_extra_x=0.0046, bevel_width=0.0012)

make_yz_prism("Sword_Grip_WhiteShard_Bot", [
    (+0.009, uz(0.090)), (+0.022, uz(0.086)), (+0.020, uz(0.044)), (+0.024, uz(0.016)),
    (+0.015, uz(0.010)), (-0.002, uz(0.030)), (+0.007, uz(0.054)),
], half_thick=0.0118, mat=mat_guard_white, bevel_face_inset=0.45, face_extra_x=0.0054, bevel_width=0.0014)

make_yz_prism("Sword_Grip_FrontTab", [
    (-0.012, uz(0.218)), (-0.022, uz(0.212)), (-0.018, uz(0.184)), (-0.010, uz(0.194)),
], half_thick=0.0105, mat=mat_guard_white, bevel_face_inset=0.35, face_extra_x=0.0032, bevel_width=0.0010)

# ==============================================================================
# 3. CENTRAL CIRCULAR PIVOT MEDALLION
# ==============================================================================
disc_cy, disc_cz = -0.020, uz(0.248)
def make_x_cylinder(name, cy, cz, radius, half_len, mat, segs=40, bevel_w=0.0018):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=radius, radius2=radius, depth=half_len * 2.0,
        matrix=Matrix.Translation((0.0, cy, cz)) @ Matrix.Rotation(math.radians(90.0), 4, 'Y')
    )
    return create_mesh_obj(name, bm, mat, bevel_width=bevel_w, bevel_segs=2)

make_x_cylinder("Sword_CenterDisc_DarkBezel", disc_cy, disc_cz, radius=0.0380, half_len=0.0185, mat=mat_hilt_dark, bevel_w=0.0016)
make_x_cylinder("Sword_CenterDisc_OuterRing", disc_cy, disc_cz, radius=0.0352, half_len=0.0206, mat=mat_ring_grey, bevel_w=0.0022)
make_x_cylinder("Sword_CenterDisc_InnerWhite",disc_cy, disc_cz, radius=0.0242, half_len=0.0230, mat=mat_guard_white, bevel_w=0.0018)

# ==============================================================================
# 4. UPPER WHITE BLADE HOOK / BEAK CREST (deeply faceted!)
# ==============================================================================
make_yz_prism("Sword_Upper_WhiteHook", [
    (-0.004, uz(0.260)), (+0.006, uz(0.278)), (-0.004, uz(0.312)), (-0.026, uz(0.326)),
    (-0.044, uz(0.314)), (-0.056, uz(0.296)), (-0.048, uz(0.291)), (-0.036, uz(0.303)),
    (-0.028, uz(0.294)), (-0.040, uz(0.276)), (-0.045, uz(0.264)),
], half_thick=0.0120, mat=mat_guard_white, bevel_face_inset=0.45, face_extra_x=0.0068, bevel_width=0.0014)

# ==============================================================================
# 5. SWEPT WHITE WINGED GUARD WITH TRUE CUT-OUT CURVED SLOTS (beveled white frame + ribs + recessed dark core!)
# ==============================================================================
# Build as real open beveled ribs + top/bottom/outer white frame bars around a thin recessed dark structural web!
# Thin inner recessed dark mechanical web (half_thick = 0.0055m -> recessed 10mm deep inside the white frame ribs!)
wing_web_pts = [
    (-0.042, uz(0.265)), (-0.118, uz(0.279)), (-0.130, uz(0.242)),
    (-0.134, uz(0.196)), (-0.126, uz(0.184)), (-0.046, uz(0.228)),
]
make_yz_prism("Sword_WingGuard_RecessedWeb", wing_web_pts, half_thick=0.0058, mat=mat_hilt_panel, bevel_width=0.0008)

# Helper: sweep a beveled 3D curved rib/frame bar along an arc in YZ!
def make_swept_faceted_ribbon(name, spine_yz, widths, half_thicks, mat, bevel_w=0.0014):
    # Builds ONE continuous, watertight, faceted 6-sided cross-section tube along spine_yz!
    bm = bmesh.new()
    n = len(spine_yz)
    rings = []
    for i in range(n):
        p = Vector((0.0, spine_yz[i][0], spine_yz[i][1]))
        if i == 0:
            t_vec = (Vector((0.0, spine_yz[1][0], spine_yz[1][1])) - p).normalized()
        elif i == n - 1:
            t_vec = (p - Vector((0.0, spine_yz[i-1][0], spine_yz[i-1][1]))).normalized()
        else:
            t_vec = (Vector((0.0, spine_yz[i+1][0], spine_yz[i+1][1])) - Vector((0.0, spine_yz[i-1][0], spine_yz[i-1][1]))).normalized()
        # In-plane normal perpendicular to tangent in YZ plane
        n_yz = Vector((0.0, -t_vec.z, t_vec.y)).normalized()
        hw = widths[i] * 0.5
        hx = half_thicks[i]
        # Crisp diamond-hex faceted cross section (outer ridge catches strong 3D shading!)
        pts = [
            p + n_yz * (+hw) + Vector((+hx*0.58, 0, 0)),
            p + Vector((+hx, 0, 0)),
            p + n_yz * (-hw) + Vector((+hx*0.58, 0, 0)),
            p + n_yz * (-hw) + Vector((-hx*0.58, 0, 0)),
            p + Vector((-hx, 0, 0)),
            p + n_yz * (+hw) + Vector((-hx*0.58, 0, 0)),
        ]
        rings.append([bm.verts.new(pt) for pt in pts])
    for i in range(n - 1):
        a, b = rings[i], rings[i+1]
        for k in range(6):
            l = (k + 1) % 6
            bm.faces.new([a[k], a[l], b[l], b[k]])
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    return create_mesh_obj(name, bm, mat, bevel_width=bevel_w, bevel_segs=2)

# Top white wing frame rail
make_swept_faceted_ribbon("Sword_WingFrame_Top",
    [(-0.036, uz(0.268)), (-0.075, uz(0.277)), (-0.118, uz(0.285)), (-0.128, uz(0.280))],
    [0.015, 0.014, 0.015, 0.014], [0.016, 0.015, 0.015, 0.014], mat_guard_white)
# Bottom white wing frame rail
make_swept_faceted_ribbon("Sword_WingFrame_Bot",
    [(-0.040, uz(0.226)), (-0.088, uz(0.203)), (-0.128, uz(0.180)), (-0.136, uz(0.184))],
    [0.015, 0.015, 0.016, 0.014], [0.016, 0.015, 0.015, 0.014], mat_guard_white)

# 4 Curved vertical white ribs (outer rim + 2 inner slot dividers + inner rim) -> creates 3 TRUE deep recessed curved slots!
for r_idx, (y_base, u_top, u_bot, rib_w) in enumerate([
    (-0.126, 0.282, 0.182, 0.013), # Outer sweeping frame edge
    (-0.100, 0.277, 0.197, 0.010), # Divider 1 (between slot 1 & slot 2)
    (-0.076, 0.270, 0.210, 0.010), # Divider 2 (between slot 2 & slot 3)
    (-0.053, 0.262, 0.222, 0.011), # Inner frame edge next to circular disc
]):
    segs = 7
    pts = []
    for s in range(segs + 1):
        t = s / segs
        u = u_top + (u_bot - u_top) * t
        bow = -0.010 * math.sin(t * math.pi)
        pts.append((y_base + bow, uz(u)))
    make_swept_faceted_ribbon(f"Sword_WingRib_{r_idx+1}", pts, [rib_w]*(segs+1), [0.0155]*(segs+1), mat_guard_white)

# ==============================================================================
# 6. ONE CONTINUOUS SWEPT, FACETED WHITE KNUCKLE BOW (ZERO GAPS! From guard to pommel cap!)
# ==============================================================================
bow_spine_pts = [
    (-0.060, uz(0.216)),
    (-0.084, uz(0.196)),
    (-0.098, uz(0.162)),
    (-0.100, uz(0.124)),
    (-0.084, uz(0.090)),
    (-0.062, uz(0.064)),
    (-0.044, uz(0.040)),
    (-0.024, uz(0.020)),
    (-0.008, uz(0.006)),
]
bow_widths  = [0.022, 0.024, 0.026, 0.027, 0.022, 0.017, 0.019, 0.017, 0.013]
bow_thicks  = [0.015, 0.016, 0.017, 0.018, 0.015, 0.013, 0.015, 0.014, 0.012]
make_swept_faceted_ribbon("Sword_KnuckleBow_Continuous", bow_spine_pts, bow_widths, bow_thicks, mat_guard_white, bevel_w=0.0016)

# Subtle dark inner structural trim inset along lower bow elbow (matches 10_sword_hilt.png detail without breaking continuity!)
make_swept_faceted_ribbon("Sword_KnuckleBow_InnerTrim",
    [(-0.070, uz(0.082)), (-0.052, uz(0.058)), (-0.030, uz(0.032)), (-0.012, uz(0.014))],
    [0.010, 0.009, 0.009, 0.008], [0.010, 0.010, 0.010, 0.010], mat_hilt_dark, bevel_w=0.0008)

# ==============================================================================
# 7. DARK GREY MECHANICAL HILT BLOCK, FACETED TRIANGULAR RED GEM & 3 PROUD EDGE STUDS
# ==============================================================================
make_yz_prism("Sword_HiltBlock_Main", [
    (-0.004, uz(0.228)), (+0.014, uz(0.278)), (+0.030, uz(0.298)), (+0.058, uz(0.286)),
    (+0.084, uz(0.268)), (+0.090, uz(0.256)), (+0.074, uz(0.236)), (+0.048, uz(0.214)),
    (+0.028, uz(0.214)), (+0.010, uz(0.220)),
], half_thick=0.0168, mat=mat_hilt_dark, bevel_face_inset=0.14, face_extra_x=0.0028, bevel_width=0.0014)

make_yz_prism("Sword_HiltBlock_Collar", [
    (-0.022, uz(0.232)), (+0.024, uz(0.228)), (+0.018, uz(0.208)), (-0.004, uz(0.202)), (-0.020, uz(0.216)),
], half_thick=0.0154, mat=mat_hilt_panel, bevel_face_inset=0.18, face_extra_x=0.0020, bevel_width=0.0012)

panel_pts = [
    (+0.020, uz(0.268)), (+0.036, uz(0.276)), (+0.062, uz(0.256)), (+0.054, uz(0.244)), (+0.026, uz(0.244)),
]
make_yz_prism("Sword_HiltBlock_InsetFrame", panel_pts, half_thick=0.0200, mat=mat_ring_grey, bevel_width=0.0007)
p_cy = sum(p[0] for p in panel_pts)/len(panel_pts)
p_cz = sum(p[1] for p in panel_pts)/len(panel_pts)
make_yz_prism("Sword_HiltBlock_InsetCore",
    [(p_cy + (y - p_cy)*0.78, p_cz + (z - p_cz)*0.78) for (y, z) in panel_pts],
    half_thick=0.0208, mat=mat_hilt_panel, bevel_width=0.0005)

# TRUE FACETED TRIANGULAR RUBY GEM (3-vertex pyramid bevel matching 10_sword_hilt.png!)
make_yz_prism("Sword_Red_Gem", [
    (+0.052, uz(0.290)),
    (+0.088, uz(0.271)),
    (+0.054, uz(0.266)),
], half_thick=0.0152, mat=mat_red_gem, bevel_face_inset=0.42, face_extra_x=0.0075, bevel_width=0.0008)

# 3 PROUD, CLEARLY SEPARATED MECHANICAL EDGE STUDS protruding perpendicular to the lower-outer hilt bevel!
# Edge runs from (+0.090, uz(0.256)) to (+0.048, uz(0.214)) -> outward normal is (+Y, -Z) at -45 deg!
for i, (sy, su) in enumerate([(+0.084, 0.244), (+0.071, 0.231), (+0.058, 0.218)]):
    bm_stud = bmesh.new()
    # Cylinder axis pointing outward (+Y, -Z) at 45 deg so each stud projects 10mm cleanly past the edge!
    bmesh.ops.create_cone(
        bm_stud, cap_ends=True, cap_tris=False, segments=14,
        radius1=0.0044, radius2=0.0040, depth=0.022,
        matrix=Matrix.Translation((0.0, sy, uz(su))) @ Matrix.Rotation(math.radians(45.0), 4, 'X')
    )
    create_mesh_obj(f"Sword_HiltStud_{i+1}", bm_stud, mat_hilt_panel, bevel_width=0.0007)

make_x_cylinder("Sword_HiltRivet_1", +0.015, uz(0.258), radius=0.0036, half_len=0.0205, mat=mat_ring_grey, segs=16, bevel_w=0.0004)
make_x_cylinder("Sword_HiltRivet_2", +0.072, uz(0.262), radius=0.0032, half_len=0.0205, mat=mat_ring_grey, segs=16, bevel_w=0.0004)

# EXPORT CLEAN GLB
def get_view3d_override():
    wm = bpy.context.window_manager
    for win in wm.windows:
        for area in win.screen.areas:
            if area.type == 'VIEW_3D':
                for region in area.regions:
                    if region.type == 'WINDOW':
                        return {"window": win, "screen": win.screen, "area": area, "region": region}
    return {}

ov = get_view3d_override()
glb_path = os.path.join(GRAFT_DIR, "game/assets/weapons/sword/sword.glb")
with bpy.context.temp_override(**ov):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in col_sword.objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = obj_blade
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials='EXPORT',
    )
print("Exported polished sword GLB:", glb_path, os.path.getsize(glb_path), "bytes")

# STUDIO RENDERING (Balanced exposure so white facets show crisp 3D shading!)
scene.render.engine = 'BLENDER_EEVEE'
scene.view_settings.view_transform = 'Standard'
scene.view_settings.exposure = -0.35

world = bpy.data.worlds.new("StudioWorld")
scene.world = world
world.use_nodes = True
wn = world.node_tree.nodes
wl = world.node_tree.links
wn.clear()
wout = wn.new("ShaderNodeOutputWorld")
mix_bg = wn.new("ShaderNodeMixShader")
lp = wn.new("ShaderNodeLightPath")
bg_cam = wn.new("ShaderNodeBackground")
bg_cam.inputs["Color"].default_value = srgb_to_lin(226, 230, 236) + (1.0,)
bg_cam.inputs["Strength"].default_value = 1.25
bg_env = wn.new("ShaderNodeBackground")
tc = wn.new("ShaderNodeTexCoord")
sep = wn.new("ShaderNodeSeparateXYZ")
ramp = wn.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].position = 0.0
ramp.color_ramp.elements[0].color = (0.06, 0.08, 0.12, 1.0)
e1 = ramp.color_ramp.elements.new(0.45)
e1.color = (0.58, 0.62, 0.68, 1.0)
e2 = ramp.color_ramp.elements.new(0.65)
e2.color = (0.12, 0.15, 0.20, 1.0)
ramp.color_ramp.elements[1].position = 0.92
ramp.color_ramp.elements[1].color = (0.78, 0.82, 0.88, 1.0)
bg_env.inputs["Strength"].default_value = 0.92

wl.new(tc.outputs["Generated"], sep.inputs["Vector"])
wl.new(sep.outputs["Z"], ramp.inputs["Fac"])
wl.new(ramp.outputs["Color"], bg_env.inputs["Color"])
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

center_z = uz(0.45)
add_area_light("KeyLight",  ( 1.1, -1.2, center_z + 0.9), (0, 0, center_z), 105.0, 0.7, (1.0, 0.99, 0.97))
add_area_light("FillLight", ( 1.4,  1.2, center_z - 0.4), (0, 0, center_z),  38.0, 1.4, (0.80, 0.88, 1.0))
add_area_light("RimLight",  (-1.3, -0.5, center_z + 0.7), (0, 0, center_z),  85.0, 1.0, (0.95, 0.98, 1.0))

cam_data = bpy.data.cameras.new("RenderCam")
cam_obj = bpy.data.objects.new("RenderCam", cam_data)
col_env.objects.link(cam_obj)
scene.camera = cam_obj

def render_view(filename, loc, target, lens=62, ortho=False, ortho_scale=1.36, res=(736, 1600)):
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

render_view("sword_profile.png",      (2.0, -0.02, uz(0.50)),  (0.0, -0.02, uz(0.50)),  ortho=True, ortho_scale=1.36, res=(736, 1600))
render_view("sword_hilt_closeup.png", (1.2, -0.015, uz(0.17)), (0.0, -0.015, uz(0.17)), ortho=True, ortho_scale=0.50, res=(1000, 1200))
render_view("sword_3q.png",           (1.65, -0.95, uz(0.52)), (0.0, -0.01, uz(0.50)),  lens=50, ortho=False, res=(900, 1500))

blend_path = os.path.join(GRAFT_DIR, "art/blender/sentinel_sword.blend")
bpy.ops.wm.save_as_mainfile(filepath=blend_path)
# Clean any .blend1 backup
b1 = blend_path + "1"
if os.path.exists(b1):
    os.remove(b1)
print("FINAL SWORD POLISH COMPLETE")
