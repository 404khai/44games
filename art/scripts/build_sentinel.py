import bpy, bmesh, math, os
from mathutils import Vector, Matrix, Euler

GRAFT_DIR = "/Users/admin/Library/Application Support/graft/roots/6ada5cd5d934485c84816ba422ee0e06/mounts/sentinel-v2"
TEX_DIR = os.path.join(GRAFT_DIR, "art/textures/sentinel")
RDIR = os.path.expanduser("~/.capy/artifacts/captain-andre/renders/CAPY-6")
for p in (RDIR, os.path.join(GRAFT_DIR, "art/blender"), os.path.join(GRAFT_DIR, "game/assets/characters/sentinel")):
    os.makedirs(p, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
col = bpy.data.collections.new("Sentinel"); scene.collection.children.link(col)
col_env = bpy.data.collections.new("Render_Setup"); scene.collection.children.link(col_env)

def ovr():
    for w in bpy.context.window_manager.windows:
        for a in w.screen.areas:
            if a.type == 'VIEW_3D':
                for r in a.regions:
                    if r.type == 'WINDOW':
                        return {"window": w, "screen": w.screen, "area": a, "region": r}
    return {}

def s2l(r, g, b):
    f = lambda c: (c/255)/12.92 if c/255 <= 0.04045 else (((c/255)+0.055)/1.055)**2.4
    return (f(r), f(g), f(b))

def mat_pbr(name, color, metallic=0.1, rough=0.35, coat=0.0, emis=None, emis_s=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; m.use_backface_culling = True
    nt = m.node_tree; nt.nodes.clear()
    o = nt.nodes.new("ShaderNodeOutputMaterial"); b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    if coat > 0 and "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = 0.13
    if emis is not None and emis_s > 0:
        b.inputs["Emission Color"].default_value = (*emis, 1.0)
        b.inputs["Emission Strength"].default_value = emis_s
    nt.links.new(b.outputs["BSDF"], o.inputs["Surface"])
    return m

def mat_tex(name, tex, rough_tex=None, metallic=0.1, rough=0.35, coat=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; m.use_backface_culling = True
    nt = m.node_tree; nt.nodes.clear()
    o = nt.nodes.new("ShaderNodeOutputMaterial"); b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    t = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(os.path.join(TEX_DIR, tex)); img.pack(); t.image = img
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    if rough_tex:
        tr = nt.nodes.new("ShaderNodeTexImage")
        ri = bpy.data.images.load(os.path.join(TEX_DIR, rough_tex)); ri.colorspace_settings.name = 'Non-Color'
        ri.pack(); tr.image = ri
        nt.links.new(tr.outputs["Color"], b.inputs["Roughness"])
    else:
        b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metallic
    if coat > 0 and "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = 0.16
    nt.links.new(b.outputs["BSDF"], o.inputs["Surface"])
    return m

# Glossy armoured cuirass + matte-gloss black segmented parts
M_COBALT   = mat_pbr("S_CobaltGloss", s2l(9, 16, 205), metallic=0.10, rough=0.20, coat=0.55)
M_COBALT2  = mat_pbr("S_CobaltDeep",  s2l(7, 12, 138), metallic=0.14, rough=0.24, coat=0.45)
M_BLACK    = mat_pbr("S_BlackArmor",  s2l(15, 18, 24), metallic=0.42, rough=0.30, coat=0.35)
M_BLACK2   = mat_pbr("S_BlackSeg",    s2l(22, 26, 33), metallic=0.55, rough=0.26, coat=0.40)
M_NAVY     = mat_pbr("S_NavyGloss",   s2l(11, 22, 74), metallic=0.18, rough=0.24, coat=0.45)
M_JOINT    = mat_pbr("S_JointDark",   s2l(11, 13, 18), metallic=0.70, rough=0.33)
M_JOINT_G  = mat_pbr("S_JointGrey",   s2l(126, 136, 148), metallic=0.55, rough=0.30)
M_YELLOW   = mat_pbr("S_PaleYellow",  s2l(208, 220, 114), metallic=0.05, rough=0.45)
M_GLOVE    = mat_pbr("S_GloveGrey",   s2l(96, 106, 116), metallic=0.06, rough=0.52)
M_REDGLOW  = mat_pbr("S_RedGlow", (0.95, 0.012, 0.018), metallic=0.0, rough=0.18,
                     emis=(1.0, 0.018, 0.024), emis_s=2.2)
M_REDCABLE = mat_pbr("S_RedCable", (0.80, 0.02, 0.025), metallic=0.2, rough=0.3,
                     emis=(0.9, 0.02, 0.025), emis_s=0.5)
M_CAPE_L   = mat_tex("S_CapeL",  "cape_left.png",  "cape_left_rough.png",  metallic=0.03, coat=0.10)
M_CAPE_R   = mat_tex("S_CapeR",  "cape_right.png", "cape_right_rough.png", metallic=0.03, coat=0.10)
M_CAPE_IN  = mat_pbr("S_CapeInner", s2l(6, 10, 96), metallic=0.02, rough=0.55)
M_HELMET   = mat_tex("S_Helmet", "helmet_tex.png", "helmet_tex_rough.png", metallic=0.25, coat=0.45)
M_PACK     = mat_tex("S_Backpack", "backpack_tex.png", "backpack_tex_rough.png", metallic=0.05, coat=0.05)
M_TORSO_T  = mat_tex("S_TorsoAtlas", "torso_atlas.png", "torso_atlas_rough.png", metallic=0.12, coat=0.30)
M_LIMB_T   = mat_tex("S_LimbsAtlas", "limbs_boots_atlas.png", "limbs_boots_atlas_rough.png", metallic=0.14, coat=0.25)

# =====================================================================
# ARMATURE — SkeletonProfileHumanoid, reference proportions
# (knee 0.576 m and ankle 0.230 m read from the turnaround: knee just
#  above the cape hem, boot = 0.12 of body height)
# =====================================================================
arm_data = bpy.data.armatures.new("Sentinel_Armature")
arm = bpy.data.objects.new("Sentinel_Armature", arm_data)
col.objects.link(arm)
with bpy.context.temp_override(**ovr()):
    bpy.context.view_layer.objects.active = arm; arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
eb = arm_data.edit_bones
def ab(n, h, t, p=None, conn=False):
    b = eb.new(n); b.head = Vector(h); b.tail = Vector(t)
    if p: b.parent = eb[p]; b.use_connect = conn
    return b

HIP_Z, KNEE_Z, ANK_Z = 0.960, 0.576, 0.230
SH_Z = 1.545
ab("Root", (0,0,0), (0,0,0.16))
ab("Hips", (0,0,HIP_Z), (0,0,1.085), "Root")
ab("Spine", (0,0,1.085), (0,0,1.250), "Hips", True)
ab("Chest", (0,0,1.250), (0,0,1.435), "Spine", True)
ab("UpperChest", (0,0,1.435), (0,0,1.615), "Chest", True)
ab("Neck", (0,0,1.615), (0,0,1.700), "UpperChest", True)
ab("Head", (0,0,1.672), (0,0,1.896), "Neck", True)

for side, s in (("Left", 1.0), ("Right", -1.0)):
    ab(f"{side}Shoulder", (s*0.058,0,SH_Z), (s*0.212,0,SH_Z), "UpperChest")
    ab(f"{side}UpperArm", (s*0.212,0,SH_Z), (s*0.490,0,SH_Z), f"{side}Shoulder", True)
    ab(f"{side}LowerArm", (s*0.490,0,SH_Z), (s*0.760,0,SH_Z), f"{side}UpperArm", True)
    ab(f"{side}Hand", (s*0.760,0,SH_Z), (s*0.858,0,SH_Z), f"{side}LowerArm", True)
    t0 = Vector((s*0.782,-0.028,SH_Z-0.012))
    t1 = t0 + Vector((s*0.032,-0.025,-0.008))
    t2 = t1 + Vector((s*0.028,-0.018,-0.006))
    t3 = t2 + Vector((s*0.023,-0.010,-0.004))
    ab(f"{side}ThumbMetacarpal", t0, t1, f"{side}Hand")
    ab(f"{side}ThumbProximal", t1, t2, f"{side}ThumbMetacarpal", True)
    ab(f"{side}ThumbDistal", t2, t3, f"{side}ThumbProximal", True)
    for fn, fy, l1, l2, l3 in (("Index",-0.031,0.038,0.028,0.021), ("Middle",-0.010,0.042,0.030,0.023),
                               ("Ring",0.011,0.039,0.028,0.021), ("Little",0.031,0.032,0.023,0.018)):
        p0 = Vector((s*0.855, fy, SH_Z))
        p1 = p0 + Vector((s*l1,0,-0.003)); p2 = p1 + Vector((s*l2,0,-0.004)); p3 = p2 + Vector((s*l3,0,-0.004))
        ab(f"{side}{fn}Proximal", p0, p1, f"{side}Hand")
        ab(f"{side}{fn}Intermediate", p1, p2, f"{side}{fn}Proximal", True)
        ab(f"{side}{fn}Distal", p2, p3, f"{side}{fn}Intermediate", True)
    ab(f"{side}UpperLeg", (s*0.132,0,HIP_Z), (s*0.146,0,KNEE_Z), "Hips")
    ab(f"{side}LowerLeg", (s*0.146,0,KNEE_Z), (s*0.156,0.008,ANK_Z), f"{side}UpperLeg", True)
    ab(f"{side}Foot", (s*0.156,0.008,ANK_Z), (s*0.156,-0.075,0.050), f"{side}LowerLeg", True)
    ab(f"{side}Toes", (s*0.156,-0.075,0.050), (s*0.156,-0.158,0.050), f"{side}Foot", True)

CAPE_HEM = 0.512
for tag, s in (("L", 1.0), ("R", -1.0)):
    inn = [(s*0.095,0.128,1.560), (s*0.120,0.150,1.300), (s*0.148,0.172,1.040),
           (s*0.176,0.194,0.790), (s*0.204,0.216,CAPE_HEM)]
    for i in range(4):
        ab(f"Cape_{tag}_{i+1:02d}", inn[i], inn[i+1],
           "UpperChest" if i == 0 else f"Cape_{tag}_{i:02d}", i > 0)
    out = [(s*0.258,0.042,1.560), (s*0.298,0.062,1.300), (s*0.338,0.082,1.040),
           (s*0.378,0.102,0.790), (s*0.418,0.122,CAPE_HEM)]
    for i in range(4):
        ab(f"Cape_Outer{tag}_{i+1:02d}", out[i], out[i+1],
           "UpperChest" if i == 0 else f"Cape_Outer{tag}_{i:02d}", i > 0)

with bpy.context.temp_override(**ovr()):
    bpy.ops.object.mode_set(mode='OBJECT')
print("bones:", len(arm_data.bones))

MESHES = []
def finish(name, bm, mats, bone, bevel=0.0035, segs=2, smooth=False):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); col.objects.link(o)
    for m in (mats if isinstance(mats, list) else [mats]):
        o.data.materials.append(m)
    if bevel > 0:
        bv = o.modifiers.new("Bevel", 'BEVEL'); bv.width = bevel; bv.segments = segs
        bv.limit_method = 'ANGLE'; bv.angle_limit = math.radians(30)
    for p in o.data.polygons:
        p.use_smooth = smooth
    if bone:
        o.parent = arm
        md = o.modifiers.new("Armature", 'ARMATURE'); md.object = arm
        vg = o.vertex_groups.new(name=bone)
        vg.add([v.index for v in o.data.vertices], 1.0, 'REPLACE')
    MESHES.append(o)
    return o

def tub(x0,y0,z0,x1,y1,z1, scale, n=48, pow_e=2.3, nrm2=1.0, dscale=None):
    raise SystemExit

# ---------------------------------------------------------------------
# SCULPTED CUIRASS: lofted glossy body from pelvis to collar
# ---------------------------------------------------------------------
# (z, half-width, front depth, back depth)
TORSO = [
 (0.900, 0.130, 0.092, 0.098), (0.960, 0.139, 0.098, 0.101),
 (1.020, 0.126, 0.095, 0.097), (1.085, 0.112, 0.090, 0.093),
 (1.150, 0.112, 0.091, 0.094), (1.220, 0.124, 0.096, 0.098),
 (1.290, 0.144, 0.104, 0.102), (1.360, 0.167, 0.113, 0.106),
 (1.430, 0.184, 0.118, 0.108), (1.500, 0.195, 0.115, 0.106),
 (1.550, 0.188, 0.106, 0.100), (1.590, 0.160, 0.095, 0.094),
 (1.618, 0.112, 0.080, 0.083),
]
def torso_prof(z):
    z = max(TORSO[0][0], min(TORSO[-1][0], z))
    for i in range(len(TORSO)-1):
        a, b = TORSO[i], TORSO[i+1]
        if a[0] <= z <= b[0]:
            t = (z-a[0])/(b[0]-a[0]); t = t*t*(3-2*t)
            return (a[1]+(b[1]-a[1])*t, a[2]+(b[2]-a[2])*t, a[3]+(b[3]-a[3])*t)
    return TORSO[-1][1:]

def torso_pt(z, th):
    w, df, db = torso_prof(z)
    c, sn = math.cos(th), math.sin(th)
    e = 2.35
    cx = math.copysign(abs(sn)**(2/e), sn)
    cy = math.copysign(abs(c)**(2/e), c)
    # pectoral swell: front bulges more around chest height, tapered at the sternum centre
    zf = max(0.0, min(1.0, (z-1.30)/0.19))
    pec = 1.0 + 0.16*zf*(max(0.0, c)**1.6) - 0.10*zf*(max(0.0, -c)**1.4)
    # abdomen: slight inward crease below the ribcage
    abd = 1.0 - 0.05*max(0.0, 1.0-abs(z-1.13)/0.09)*max(0.0, c)
    y = -(df if c >= 0 else db)*cy*pec*abd
    x = w*cx*(1.0 + 0.02*max(0.0, -c))
    return Vector((x, y, z))

def torso_nrm(z, th, h=0.004):
    p = torso_pt(z, th)
    du = (torso_pt(z, th+h) - torso_pt(z, th-h))
    dv = (torso_pt(z+h, th) - torso_pt(z-h, th))
    n = du.cross(dv)
    if n.length < 1e-9:
        return (p - Vector((0, 0, z))).normalized()
    n.normalize()
    if n.dot(Vector((p.x, p.y, 0.0))) < 0:
        n = -n
    return n

bm = bmesh.new()
ZS = []
z = 0.900
while z <= 1.6185:
    ZS.append(z); z += 0.018
NT = 64
rings = []
for zz in ZS:
    rings.append([bm.verts.new(torso_pt(zz, 2*math.pi*i/NT)) for i in range(NT)])
for k in range(len(rings)-1):
    for i in range(NT):
        j = (i+1) % NT
        bm.faces.new([rings[k][i], rings[k][j], rings[k+1][j], rings[k+1][i]])
bm.faces.new(list(reversed(rings[0])))
bm.faces.new(rings[-1])
finish("Sentinel_Cuirass", bm, M_COBALT, "Spine", bevel=0.0, smooth=True)
# re-bind: split cuirass weights by height so chest/spine/hips deform plausibly
cur = MESHES[-1]
cur.vertex_groups.clear()
vg_c = cur.vertex_groups.new(name="Chest"); vg_u = cur.vertex_groups.new(name="UpperChest")
vg_s = cur.vertex_groups.new(name="Spine"); vg_h = cur.vertex_groups.new(name="Hips")
for v in cur.data.vertices:
    zz = v.co.z
    if zz >= 1.44:   w = min(1.0, (zz-1.44)/0.12); vg_u.add([v.index], w, 'REPLACE'); vg_c.add([v.index], 1-w, 'REPLACE')
    elif zz >= 1.24: w = (zz-1.24)/0.20; vg_c.add([v.index], w, 'REPLACE'); vg_s.add([v.index], 1-w, 'REPLACE')
    elif zz >= 1.06: w = (zz-1.06)/0.18; vg_s.add([v.index], w, 'REPLACE'); vg_h.add([v.index], 1-w, 'REPLACE')
    else:            vg_h.add([v.index], 1.0, 'REPLACE')

def uvsp(nm, mat, bone, r=1.0, loc=(0,0,0), scale=(1,1,1), useg=40, vseg=24, smooth=True, uvfn=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=useg, v_segments=vseg, radius=r)
    if uvfn:
        uvl = bm.loops.layers.uv.new("UVMap")
        for v in bm.verts:
            v.co = Vector((v.co.x*scale[0], v.co.y*scale[1], v.co.z*scale[2]))
        for f in bm.faces:
            fc = f.calc_center_median()
            for lp in f.loops:
                uvfn(lp, lp.vert.co, uvl, fc)
    else:
        for v in bm.verts:
            v.co = Vector((v.co.x*scale[0], v.co.y*scale[1], v.co.z*scale[2]))
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(loc))
    return finish(nm, bm, mat, bone, bevel=0.0, smooth=smooth)

def helmet_uv(lp, co, uvl, fc):
    p = Vector((co.x, co.y, co.z-1.812))
    ang = math.atan2(p.x, -p.y)
    u = (ang/(2*math.pi)) % 1.0
    if u < 0.02 or u > 0.98:
        u = 0.0 if fc.x >= 0 else 1.0
    elif fc.y < 0 and fc.x < 0 and u < 0.2: u = 1.0
    elif fc.y < 0 and fc.x > 0 and u > 0.8: u = 0.0
    lp[uvl].uv = (u, max(0.01, min(0.99, (co.z-1.812)/0.105*0.5+0.5)))


# ---------------------------------------------------------------------

def box(nm, mat, bone, c, d, bev=0.003, rot=(0,0,0), tiles=None, solid=(3,3,4)):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = d
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((sx, sy, sz, 1.0)), verts=bm.verts)
    uvl = bm.loops.layers.uv.new("UVMap")
    u0s, v0s, u1s, v1s = tile_uv(*solid)
    tiles = tiles or {}
    for f in bm.faces:
        n = f.normal
        key = ('-Y' if n.y < -0.5 else '+Y' if n.y > 0.5 else '-X' if n.x < -0.5 else
               '+X' if n.x > 0.5 else '+Z' if n.z > 0.5 else '-Z')
        if key in tiles:
            c_, r_, flip = tiles[key]
            u0, v0, u1, v1 = tile_uv(c_, r_)
            for lp in f.loops:
                co = lp.vert.co
                if key == '-Y': pu, pv = co.x/sx+0.5, co.z/sz+0.5
                elif key == '+Y': pu, pv = -co.x/sx+0.5, co.z/sz+0.5
                elif key == '-X': pu, pv = -co.y/sy+0.5, co.z/sz+0.5
                elif key == '+X': pu, pv = co.y/sy+0.5, co.z/sz+0.5
                elif key == '+Z': pu, pv = co.x/sx+0.5, co.y/sy+0.5
                else: pu, pv = co.x/sx+0.5, -co.y/sy+0.5
                if flip: pu = 1.0-pu
                lp[uvl].uv = (u0+pu*(u1-u0), v0+pv*(v1-v0))
        else:
            for lp in f.loops:
                lp[uvl].uv = (u0s+0.005, v1s-0.005)
    rm = Euler(rot, 'XYZ').to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(c) @ rm, verts=bm.verts)
    return finish(nm, bm, mat, bone, bevel=bev)

box("Sentinel_Visor", M_BLACK, "Head", (0, -0.070, 1.784), (0.076, 0.014, 0.090), 0.002)
bm = bmesh.new(); yp = -0.079; cz = 1.786
def cyl(nm, mat, bone, c, r, d, rot=(0,0,0), segs=18, bev=0.0015, smooth=True):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r,
                          depth=d, matrix=Matrix.Translation(c) @ Euler(rot, 'XYZ').to_matrix().to_4x4())
    return finish(nm, bm, mat, bone, bevel=bev, smooth=smooth)

cyl("Sentinel_Respirator", M_BLACK, "Head", (0, -0.096, 1.694), 0.017, 0.062, (math.radians(46), 0, 0))
cyl("Sentinel_RespiratorRing", M_JOINT_G, "Head", (0, -0.120, 1.670), 0.011, 0.008, (math.radians(46), 0, 0))
box("Sentinel_ChinPlate", M_TORSO_T, "Head", (0, -0.060, 1.658), (0.092, 0.030, 0.030), 0.0025, tiles={'-Y': (1, 2, False)})

# side head rig pods + lower bridge so the rear ABD stripe stays clear
for tag, hs in (("L", 1.0), ("R", -1.0)):
    box(f"Sentinel_HeadPod_{tag}", M_BLACK, "Head", (hs*0.058, 0.104, 1.800), (0.026, 0.054, 0.140), 0.0025)
    box(f"Sentinel_HeadPodArm_{tag}", M_BLACK, "Head", (hs*0.066, 0.066, 1.788), (0.022, 0.046, 0.052), 0.002)
    cyl(f"Sentinel_HeadPodLens_{tag}", M_JOINT_G, "Head", (hs*0.058, 0.116, 1.854), 0.009, 0.032, (0, math.radians(90), 0), 16)
box("Sentinel_HeadBridge", M_BLACK, "Head", (0, 0.098, 1.734), (0.116, 0.038, 0.026), 0.002)


# WRAPPED ARMOUR PLATES (sit into the cuirass, follow its curvature)
# ---------------------------------------------------------------------
def tile_uv(col_, row_, grid=4, pad=0.006):
    st = 1.0/grid
    return (col_*st+pad, 1.0-(row_+1)*st+pad, (col_+1)*st-pad, 1.0-row_*st-pad)

def wrap_plate(name, z0, z1, th0, th1, tile, bone, mat, off=-0.007, thick=0.014,
               nth=10, nz=6, bevel=0.004, mirror_u=None):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    u0, v0, u1, v1 = tile_uv(*tile)
    if mirror_u is None:
        mirror_u = abs((th0 + th1) / 2.0) > 1.9
    outer, inner = [], []
    for i in range(nz+1):
        rz = z0 + (z1-z0)*i/nz
        ro, ri = [], []
        for j in range(nth+1):
            rt = th0 + (th1-th0)*j/nth
            p = torso_pt(rz, rt); n = torso_nrm(rz, rt)
            ro.append(bm.verts.new(p + n*(off+thick)))
            ri.append(bm.verts.new(p + n*off))
        outer.append(ro); inner.append(ri)
    for i in range(nz):
        for j in range(nth):
            f = bm.faces.new([outer[i][j], outer[i][j+1], outer[i+1][j+1], outer[i+1][j]])
            for lp, (ju, iv) in zip(f.loops, [(j, i), (j+1, i), (j+1, i+1), (j, i+1)]):
                pu = ju/nth
                if mirror_u: pu = 1.0-pu
                lp[uv].uv = (u0 + pu*(u1-u0), v0 + (iv/nz)*(v1-v0))
    # rim walls
    def rim(a, b, flip=False):
        for j in range(nth):
            q = [a[j], a[j+1], b[j+1], b[j]]
            f = bm.faces.new(list(reversed(q)) if flip else q)
            for lp in f.loops:
                lp[uv].uv = (u0+0.004, v0+0.004)
    for i in (0, nz):
        rim(outer[i], inner[i], flip=(i == 0))
    for j in (0, nth):
        col_o = [outer[i][j] for i in range(nz+1)]
        col_i = [inner[i][j] for i in range(nz+1)]
        for i in range(nz):
            q = [col_o[i], col_o[i+1], col_i[i+1], col_i[i]]
            f = bm.faces.new(list(reversed(q)) if j == 0 else q)
            for lp in f.loops:
                lp[uv].uv = (u0+0.004, v0+0.004)
    return finish(name, bm, mat, bone, bevel=bevel, smooth=False)

FR = 0.0
wrap_plate("Sentinel_ChestSternum", 1.365, 1.545, -FR-0.255, FR+0.255, (0,0), "UpperChest", M_TORSO_T, thick=0.014)
wrap_plate("Sentinel_Pec_R", 1.390, 1.545, 0.290, 0.985, (1,0), "UpperChest", M_TORSO_T, thick=0.015)
wrap_plate("Sentinel_Pec_L", 1.390, 1.545, -0.985, -0.290, (2,0), "UpperChest", M_TORSO_T, thick=0.015)
wrap_plate("Sentinel_Strap_R", 1.545, 1.596, 0.270, 0.930, (3,0), "UpperChest", M_TORSO_T, thick=0.012)
wrap_plate("Sentinel_Strap_L", 1.545, 1.596, -0.930, -0.270, (3,0), "UpperChest", M_TORSO_T, thick=0.012)
wrap_plate("Sentinel_Ribs_R", 1.240, 1.362, 0.255, 1.020, (2,2), "Chest", M_TORSO_T, thick=0.014)
wrap_plate("Sentinel_Ribs_L", 1.240, 1.362, -1.020, -0.255, (2,2), "Chest", M_TORSO_T, thick=0.014)
# shoulder pauldrons carrying the pixel glyph, seated on the yoke
for side, s_ in (("Left", 1.0), ("Right", -1.0)):
    box(f"Sentinel_Pauldron_{side}", M_TORSO_T, "UpperChest", (s_*0.170, 0.002, 1.586),
        (0.104, 0.100, 0.040), 0.006, rot=(0, math.radians(-s_*10), 0),
        tiles={'-Y': (1, 3, False), '+Z': (1, 3, False)}, solid=(3, 3, 4))
# small code tiles and marker squares dotted over the chest, as in the reference
box("Sentinel_CodeTile_R", M_TORSO_T, "UpperChest", (-0.168, -0.062, 1.404), (0.040, 0.016, 0.030), 0.002,
    tiles={'-Y': (1, 0, False)})
box("Sentinel_CodeTile_L", M_TORSO_T, "UpperChest", (0.168, -0.062, 1.404), (0.040, 0.016, 0.030), 0.002,
    tiles={'-Y': (1, 0, True)})
for i, (mx, mz) in enumerate(((-0.052, 1.522), (0.052, 1.522), (-0.150, 1.330), (0.150, 1.330), (0.0, 1.216))):
    box(f"Sentinel_MarkerSquare_{i}", M_TORSO_T, "UpperChest" if mz > 1.43 else "Chest",
        (mx, -0.062 - (0.02 if abs(mx) > 0.14 else 0.0), mz), (0.026, 0.014, 0.026), 0.0015,
        tiles={'-Y': (2, 1, False)})
# T-mark plates flanking the top of the chest
for side, s_ in (("L", 1.0), ("R", -1.0)):
    box(f"Sentinel_TMark_{side}", M_TORSO_T, "UpperChest", (s_*0.062, -0.104, 1.556),
        (0.048, 0.016, 0.040), 0.002, tiles={'-Y': (3, 0, False)})

# abdomen: three glossy black segmented bands
for i, (za, zb) in enumerate(((1.150, 1.232), (1.062, 1.146))):
    wrap_plate(f"Sentinel_Abdomen_{i}", za, zb, -1.05, 1.05, (3,3), "Spine", M_BLACK2, thick=0.011, bevel=0.005)
wrap_plate("Sentinel_Waist_R", 1.098, 1.196, 0.300, 1.140, (1,1), "Spine", M_TORSO_T, thick=0.015)
wrap_plate("Sentinel_Waist_L", 1.098, 1.196, -1.140, -0.300, (0,1), "Spine", M_TORSO_T, thick=0.015)
wrap_plate("Sentinel_WaistSide_R", 1.090, 1.200, 1.200, 2.050, (2,1), "Spine", M_TORSO_T, thick=0.013)
wrap_plate("Sentinel_WaistSide_L", 1.090, 1.200, -2.050, -1.200, (2,1), "Spine", M_TORSO_T, thick=0.013)
wrap_plate("Sentinel_Codpiece", 0.930, 1.058, -0.42, 0.42, (0,2), "Hips", M_TORSO_T, thick=0.016, bevel=0.005)
# upper-back plate under the pack
wrap_plate("Sentinel_BackPlate", 1.300, 1.560, 2.30, 3.98, (3,3), "UpperChest", M_BLACK2, thick=0.012)
# fluted rib bands on the abdomen shell (under the chest plates, above the belt)
for i, (za, zb) in enumerate(((1.246, 1.286), (1.296, 1.336))):
    wrap_plate(f"Sentinel_RibBand_{i}", za, zb, -1.02, 1.02, (3,3), "Chest", M_NAVY, off=-0.004, thick=0.010, bevel=0.003)
# dark spine channel so no bright strip shows between the cape halves
box("Sentinel_SpineChannel", M_BLACK, "Chest", (0, 0.112, 1.180), (0.052, 0.030, 0.560), 0.004)

def torus_arrow(*a, **k):
    return None
print("cuirass + wrapped plates built")

# ---------------------------------------------------------------------
# HEAD: shorter neck, helmet seated as in the reference
# ---------------------------------------------------------------------
bmh = bmesh.new()
bmesh.ops.create_uvsphere(bmh, u_segments=48, v_segments=28, radius=1.0)
for v in bmh.verts:
    x, y, z = v.co
    taper = 1.0 if z >= 0 else (0.80+0.20*(1.0+z))
    if y < -0.52 and -0.45 < z < 0.36:
        y = -0.52 + (y+0.52)*0.30
    v.co = Vector((x*0.074*taper, y*0.090*taper, 1.780+z*0.126))
uvl = bmh.loops.layers.uv.new("UVMap")
for f in bmh.faces:
    fc = f.calc_center_median()
    for lp in f.loops:
        p = Vector((lp.vert.co.x, lp.vert.co.y, lp.vert.co.z-1.782))
        ang = math.atan2(p.x, -p.y); u = (ang/(2*math.pi)) % 1.0
        if u < 0.02 or u > 0.98: u = 0.0 if fc.x >= 0 else 1.0
        elif fc.y < 0 and fc.x < 0 and u < 0.2: u = 1.0
        elif fc.y < 0 and fc.x > 0 and u > 0.8: u = 0.0
        lp[uvl].uv = (u, max(0.01, min(0.99, (p.z)/0.112*0.5+0.5)))
finish("Sentinel_Helmet", bmh, M_HELMET, "Head", bevel=0.0, smooth=True)

# short thick neck, mostly tucked inside the gorget (reference: helmet sits on the collar)
def loft_circle(nm, mat, bone, z0, z1, r0, r1, segs=24, smooth=True, yscale=1.0):
    bm = bmesh.new(); rings = []
    for k in range(5):
        t = k/4.0; z = z0+(z1-z0)*t
        rr = r0+(r1-r0)*t
        rings.append([bm.verts.new((rr*math.cos(2*math.pi*i/segs), rr*yscale*math.sin(2*math.pi*i/segs), z))
                      for i in range(segs)])
    for k in range(4):
        for i in range(segs):
            j = (i+1) % segs
            bm.faces.new([rings[k][i], rings[k][j], rings[k+1][j], rings[k+1][i]])
    bm.faces.new(list(reversed(rings[0]))); bm.faces.new(rings[-1])
    return finish(nm, bm, mat, bone, bevel=0.0, smooth=smooth)

loft_circle("Sentinel_Neck", M_BLACK2, "Neck", 1.628, 1.724, 0.056, 0.050, segs=24, yscale=0.94)
loft_circle("Sentinel_Gorget", M_NAVY, "UpperChest", 1.596, 1.664, 0.104, 0.070, segs=28, yscale=0.88)

# front visor recess + glowing face glyph + respirator + chin plate
def bar(cx, czb, w, h, dep=0.0030):
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((cx, yp, czb)) @ Matrix.Diagonal((w, dep, h, 1.0)))
fw, fh, ft = 0.062, 0.074, 0.0030
bar(0, cz+fh/2, fw+ft, ft); bar(0, cz-fh/2, fw+ft, ft)
bar(-fw/2, cz, ft, fh); bar(+fw/2, cz, ft, fh)
bar(0, cz-fh/2-0.012, ft*1.15, 0.024)
bar(0, cz+0.002, 0.011, 0.062, 0.0038); bar(0, cz+0.020, 0.048, 0.0100, 0.0038)
bar(0, cz+0.002, 0.036, 0.0100, 0.0038); bar(0, cz-0.017, 0.052, 0.0110, 0.0038)
finish("Sentinel_FaceGlyph", bm, M_REDGLOW, "Head", bevel=0.0003)

# ---------------------------------------------------------------------
# JOINTS THAT STAY CLOSED: a ball centred exactly on each pivot, plus
# armour segments that start inside its radius
# ---------------------------------------------------------------------
def joint_ball(nm, bone, pivot, r, mat=M_JOINT, scale=(1, 1, 1)):
    # interior filler (kept just under the armour caps so a bent joint never shows through)
    uvsp(nm, mat, bone, r=r, loc=pivot, scale=scale, useg=24, vseg=16)
    uvsp(nm + "_Filler", mat, bone, r=r*0.90, loc=pivot, scale=scale, useg=18, vseg=12)

joint_ball("Joint_Shoulder_L", "LeftUpperArm", (0.212, 0, SH_Z), 0.040, M_BLACK2)
joint_ball("Joint_Shoulder_R", "RightUpperArm", (-0.212, 0, SH_Z), 0.040, M_BLACK2)
joint_ball("Joint_Elbow_L", "LeftLowerArm", (0.490, 0, SH_Z), 0.043, M_BLACK2)
joint_ball("Joint_Elbow_R", "RightLowerArm", (-0.490, 0, SH_Z), 0.043, M_BLACK2)
joint_ball("Joint_Wrist_L", "LeftHand", (0.760, 0, SH_Z), 0.030, M_JOINT)
joint_ball("Joint_Wrist_R", "RightHand", (-0.760, 0, SH_Z), 0.030, M_JOINT)
for side, s in (("Left", 1.0), ("Right", -1.0)):
    joint_ball(f"Joint_Hip_{side}", f"{side}UpperLeg", (s*0.132, 0, HIP_Z-0.018), 0.036, M_JOINT)
    joint_ball(f"Joint_Knee_{side}", f"{side}LowerLeg", (s*0.146, 0, KNEE_Z), 0.038, M_BLACK2)
    joint_ball(f"Joint_Ankle_{side}", f"{side}Foot", (s*0.156, 0.008, ANK_Z), 0.033, M_JOINT)

# ---------------------------------------------------------------------
# SEGMENTED FACETED LIMB (octagonal, grooves between segments)
# ---------------------------------------------------------------------
def facet_limb(nm, bone, p0, p1, r0, r1, mat, tile=None, solid=(3,3,4), taper_end=1.0, bev=0.004):
    bm = bmesh.new()
    v0, v1 = Vector(p0), Vector(p1)
    dz = (v1-v0).normalized()
    ref = Vector((0, -1, 0)) if abs(dz.z) > 0.9 else Vector((0, 0, 1))
    xd = ref.cross(dz).normalized(); yd = dz.cross(xd).normalized()
    cth = 0.66
    prof = [(-cth, 1.0), (cth, 1.0), (1.0, cth), (1.0, -cth),
            (cth, -1.0), (-cth, -1.0), (-1.0, -cth), (-1.0, cth)]
    n = 4
    rings = []
    for k in range(n+1):
        t = k/n
        rx = r0[0]+(r1[0]-r0[0])*t; ry = r0[1]+(r1[1]-r0[1])*t
        if k == 0 or k == n:
            rx *= taper_end; ry *= taper_end
        c = v0.lerp(v1, t)
        rings.append([bm.verts.new(c + xd*(px*rx) + yd*(py*ry)) for px, py in prof])
    uvl = bm.loops.layers.uv.new("UVMap")
    u0s, v0s, u1s, v1s = tile_uv(*solid)
    for k in range(n):
        for i in range(8):
            j = (i+1) % 8
            f = bm.faces.new([rings[k][i], rings[k][j], rings[k+1][j], rings[k+1][i]])
            if tile and i in (0, 7, 1):
                u0, v0, u1, v1 = tile_uv(*tile)
                umap = {7: (0.0, 0.20), 0: (0.20, 0.80), 1: (0.80, 1.0)}[i]
                k0, k1 = k/n, (k+1)/n
                for lp, (pu, pv) in zip(f.loops, [(umap[0], 1-k0), (umap[1], 1-k0), (umap[1], 1-k1), (umap[0], 1-k1)]):
                    lp[uvl].uv = (u0+pu*(u1-u0), v0+pv*(v1-v0))
            else:
                for lp in f.loops:
                    lp[uvl].uv = (u0s+0.005, v1s-0.005)
    for cf in (bm.faces.new(list(reversed(rings[0]))), bm.faces.new(rings[-1])):
        for lp in cf.loops:
            lp[uvl].uv = (u0s+0.005, v1s-0.005)
    return finish(nm, bm, mat, bone, bevel=bev)


def capped_limb(nm, bone, pivot, far, r_pivot, r_far, mat, tile=None, solid=(3,3,4), bev=0.004, cap_end=False):
    """Limb segment whose proximal end is a sphere concentric with the joint pivot:
    however the child bone rotates, the surface stays sealed against the joint."""
    bm = bmesh.new()
    v0, v1 = Vector(pivot), Vector(far)
    axis = (v1-v0); L = axis.length
    dz = axis.normalized()
    ref = Vector((0, -1, 0)) if abs(dz.z) > 0.9 else Vector((0, 0, 1))
    xd = ref.cross(dz).normalized(); yd = dz.cross(xd).normalized()
    cth = 0.66
    prof = [(-cth, 1.0), (cth, 1.0), (1.0, cth), (1.0, -cth),
            (cth, -1.0), (-cth, -1.0), (-1.0, -cth), (-1.0, cth)]
    rmed = max(r_pivot[0], r_pivot[1])
    cap_L = min(rmed*1.02, L*0.45)
    steps = []
    for phi in (0.0, 34.0, 62.0, 90.0):
        pr = math.radians(phi)
        steps.append((math.sin(pr)*cap_L, math.cos(pr)))
    rem = [(cap_L + (L-cap_L)*t, None) for t in (0.0, 0.34, 0.67, 1.0)]
    rings, kinds = [], []
    for off, scale in steps:
        rings.append(off); kinds.append(('cap', scale))
    if cap_end:
        for off, _ in rem[:-1]:
            rings.append(off); kinds.append(('lin', None))
        for pr_deg in (62.0, 34.0, 0.0):
            pr = math.radians(pr_deg)
            rings.append(L - math.sin(pr)*cap_L); kinds.append(('endcap', math.cos(pr)))
    else:
        for off, _ in rem:
            rings.append(off); kinds.append(('lin', None))
    verts = []
    for off, kind in zip(rings, kinds):
        if kind[0] == 'cap':
            f0 = kind[1]
            rx = r_pivot[0]*f0; ry = r_pivot[1]*f0
        elif kind[0] == 'endcap':
            f0 = kind[1]
            rx = r_far[0]*f0; ry = r_far[1]*f0
        else:
            t = (off-cap_L)/(L-cap_L) if L > cap_L else 1.0
            rx = r_pivot[0]+(r_far[0]-r_pivot[0])*t
            ry = r_pivot[1]+(r_far[1]-r_pivot[1])*t
        c = v0 + dz*off
        verts.append([bm.verts.new(c + xd*(px*rx) + yd*(py*ry)) for px, py in prof])
    uvl = bm.loops.layers.uv.new("UVMap")
    u0s, v0s, u1s, v1s = tile_uv(*solid)
    nseg = len(verts)-1
    for k in range(nseg):
        for i in range(8):
            j = (i+1) % 8
            f = bm.faces.new([verts[k][i], verts[k][j], verts[k+1][j], verts[k+1][i]])
            if tile and i in (0, 1, 7) and k >= 3:
                u0, v0, u1, v1 = tile_uv(*tile)
                umap = {7: (0.0, 0.20), 0: (0.20, 0.80), 1: (0.80, 1.0)}[i]
                k0 = (k-3)/max(1, nseg-3); k1 = (k-2)/max(1, nseg-3)
                for lp, (pu, pv) in zip(f.loops, [(umap[0], 1-k0), (umap[1], 1-k0), (umap[1], 1-k1), (umap[0], 1-k1)]):
                    lp[uvl].uv = (u0+pu*(u1-u0), v0+pv*(v1-v0))
            else:
                for lp in f.loops:
                    lp[uvl].uv = (u0s+0.005, v1s-0.005)
    for cf in (bm.faces.new(list(reversed(verts[0]))), bm.faces.new(verts[-1])):
        for lp in cf.loops:
            lp[uvl].uv = (u0s+0.005, v1s-0.005)
    return finish(nm, bm, mat, bone, bevel=bev)

for side, s_ in (("Left", 1.0), ("Right", -1.0)):
    xcyl = None
    cyl(f"ElbowRing_{side}", M_JOINT, "{}LowerArm".format(side), (s_*0.490, 0, SH_Z), 0.049, 0.020,
        (0, math.radians(90), 0), 24, 0.002)
    cyl(f"KneeRing_{side}", M_JOINT, "{}LowerLeg".format(side), (s_*0.146, 0, KNEE_Z), 0.062, 0.026,
        (0, math.radians(90), 0), 24, 0.002)
# shoulder yoke binding torso to the arm sockets
for side, s in (("Left", 1.0), ("Right", -1.0)):
    box(f"Sentinel_Yoke_{side}", M_BLACK, "UpperChest",
        (s*0.146, 0.002, 1.552), (0.140, 0.116, 0.058), 0.010,
        rot=(0, math.radians(-s*9), 0))

# ---- ARMS ----
for side, s in (("Left", 1.0), ("Right", -1.0)):
    ua, la, hd = f"{side}UpperArm", f"{side}LowerArm", f"{side}Hand"
    capped_limb(f"UpperArm_{side}", ua, (s*0.212, 0, SH_Z), (s*0.490, 0, SH_Z), (0.048, 0.051), (0.044, 0.047),
                M_BLACK, tile=(1, 0) if side == "Left" else (0, 0), bev=0.005, cap_end=True)

    capped_limb(f"Forearm_{side}", la, (s*0.490, 0, SH_Z), (s*0.744, 0, SH_Z), (0.053, 0.055), (0.040, 0.042),
                M_BLACK, tile=(3, 0) if side == "Left" else (2, 0), bev=0.005)
    # forearm joint cup: sits outside the upper-arm cap so no seam can open
    cyl(f"ElbowCup_{side}", M_BLACK, la, (s*0.496, 0, SH_Z), 0.0605, 0.052, (0, math.radians(90), 0), 32, 0.005)
    box(f"WristCuff_{side}", M_BLACK2, hd, (s*0.762, 0, SH_Z), (0.030, 0.078, 0.076), 0.006)
    # gloved palm: rounded palmar pad + back-of-hand shell + knuckle ridge
    uvsp(f"Hand_{side}", M_GLOVE, hd, r=1.0, loc=(s*0.806, 0.0, SH_Z),
         scale=(0.054, 0.050, 0.026), useg=24, vseg=14)
    box(f"HandBack_{side}", M_BLACK2, hd, (s*0.806, 0, SH_Z+0.016), (0.084, 0.078, 0.016), 0.006)
    for kf in (-0.030, -0.010, 0.011, 0.030):
        uvsp(f"Knuckle_{side}_{kf:+.3f}", M_BLACK, hd, r=0.0128,
             loc=(s*0.848, kf, SH_Z+0.004), scale=(1.0, 1.0, 0.9), useg=12, vseg=8)
    if side == "Left":
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.transform(bm, matrix=Matrix.Diagonal((0.078, 0.074, 0.012, 1.0)), verts=bm.verts)
        uvl = bm.loops.layers.uv.new("UVMap")
        u0, v0, u1, v1 = tile_uv(1, 1)
        for f in bm.faces:
            for lp in f.loops:
                if f.normal.z > 0.5:
                    lp[uvl].uv = (u0+(lp.vert.co.y/0.074+0.5)*(u1-u0), v0+(lp.vert.co.x/0.078+0.5)*(v1-v0))
                else:
                    lp[uvl].uv = (u0+0.01, v0+0.01)
        bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((0.808, 0, SH_Z+0.019)))
        finish("HandPlate_Left", bm, M_LIMB_T, hd, bevel=0.002)
    for bn, r0 in ((f"{side}ThumbMetacarpal", 0.0134), (f"{side}ThumbProximal", 0.0122), (f"{side}ThumbDistal", 0.0108)):
        b = arm_data.bones[bn]
        capped_limb(f"Finger_{bn}", bn, b.head_local, b.tail_local, (r0, r0*0.96), (r0*0.92, r0*0.90),
                    M_GLOVE, bev=0.0, cap_end=(bn.endswith("Distal")))
    for fn in ("Index", "Middle", "Ring", "Little"):
        for i, seg in enumerate(("Proximal", "Intermediate", "Distal")):
            bn = f"{side}{fn}{seg}"
            b = arm_data.bones[bn]
            r0 = (0.0136 if fn != "Little" else 0.0116) - i*0.0006
            m = M_YELLOW if (side == "Left" and fn in ("Ring", "Little") and i == 2) else M_GLOVE
            capped_limb(f"Finger_{bn}", bn, b.head_local, b.tail_local, (r0, r0*0.96), (r0*0.92, r0*0.90),
                        m, bev=0.0, cap_end=(i == 2))

# ---- LEGS ----
for side, s in (("Left", 1.0), ("Right", -1.0)):
    ul, ll, ft, to = f"{side}UpperLeg", f"{side}LowerLeg", f"{side}Foot", f"{side}Toes"
    aspect = 0
    # hip cuff
    box(f"HipCuff_{side}", M_LIMB_T if side == "Right" else M_BLACK, ul,
        (s*0.134, -0.004, 0.908), (0.150, 0.140, 0.100), 0.014,
        tiles={'-Y': (2, 1, False)} if side == "Right" else None)
    # thigh
    capped_limb(f"Thigh_{side}", ul, (s*0.132, 0, HIP_Z), (s*0.146, 0, KNEE_Z),
                (0.090, 0.092), (0.062, 0.064), M_COBALT2 if side == "Right" else M_NAVY,
                tile=(0, 2) if side == "Right" else (1, 2), bev=0.005, cap_end=True)
    if side == "Right":
        box("ThighPouch_R", M_LIMB_T, ul, (-0.216, 0.006, 0.790), (0.056, 0.094, 0.130), 0.012,
            tiles={'-X': (3, 1, False), '-Y': (3, 1, False)})
    # knee guard
    box(f"KneeGuard_{side}", M_LIMB_T, ll, (s*0.147, -0.052, KNEE_Z-0.006), (0.096, 0.050, 0.118), 0.016,
        tiles={'-Y': (3, 2, False) if side == "Left" else (2, 2, False)})
    # shin
    capped_limb(f"Shin_{side}", ll, (s*0.146, 0, KNEE_Z), (s*0.156, 0.006, 0.250),
                (0.058, 0.060), (0.042, 0.044),
                M_LIMB_T if side == "Left" else M_NAVY,
                tile=(0, 3) if side == "Left" else None, solid=(0, 3), bev=0.004)
    # calf hydraulics, tucked inboard
    box(f"CalfBay_{side}", M_BLACK2, ll, (s*0.152, 0.046, 0.430), (0.050, 0.026, 0.088), 0.003)
    for ci, dx in enumerate((-0.014, 0.0, 0.014)):
        cyl(f"CalfCable_{side}_{ci}", M_REDCABLE, ll, (s*0.152+dx, 0.058, 0.430), 0.0040, 0.080, segs=10, bev=0.0)
    # ankle collar
    box(f"AnkleCollar_{side}", M_BLACK2, ft, (s*0.156, 0.006, 0.238), (0.070, 0.084, 0.040), 0.005)
    # ---- BOOT: one grounded assembly, flat sole at z=0 ----
    cxb = s*0.156
    bm = bmesh.new(); bx = 0.056
    bprof = [(-0.078, 0.000), (0.050, 0.000), (0.050, 0.140), (0.030, 0.226),
             (-0.040, 0.226), (-0.078, 0.070)]
    l_ = [bm.verts.new((cxb+bx, y, z)) for y, z in bprof]
    r_ = [bm.verts.new((cxb-bx, y, z)) for y, z in bprof]
    for i in range(6):
        j = (i+1) % 6
        bm.faces.new([l_[i], l_[j], r_[j], r_[i]])
    bm.faces.new(l_); bm.faces.new(list(reversed(r_)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uvl = bm.loops.layers.uv.new("UVMap")
    u0s, v0s, u1s, v1s = tile_uv(1, 3)
    for f in bm.faces:
        if f.normal.y < -0.75 and f.normal.z > 0.10:
            for lp in f.loops:
                co = lp.vert.co
                lp[uvl].uv = (u0s + max(0, min(1, (co.x-cxb)/(2*bx)+0.5))*(u1s-u0s),
                              v0s + max(0, min(1, (co.z-0.070)/(0.226-0.070)))*(v1s-v0s))
        else:
            for lp in f.loops:
                lp[uvl].uv = (u0s+0.006, v1s-0.006)
    finish(f"BootFront_{side}", bm, M_LIMB_T, ft, bevel=0.004)
    for ti, dx in enumerate((-0.0235, 0.0235)):
        bm = bmesh.new()
        x0, x1 = cxb+dx-0.0205, cxb+dx+0.0205
        tp = [(-0.160, 0.000), (-0.076, 0.000), (-0.076, 0.070), (-0.120, 0.066), (-0.160, 0.030)]
        tl = [bm.verts.new((x1, y, z)) for y, z in tp]
        tr = [bm.verts.new((x0, y, z)) for y, z in tp]
        for i in range(5):
            j = (i+1) % 5
            bm.faces.new([tl[i], tl[j], tr[j], tr[i]])
        bm.faces.new(tl); bm.faces.new(list(reversed(tr)))
        finish(f"BootToe_{side}_{ti}", bm, M_BLACK, to, bevel=0.003)
    box(f"BootToeTab_{side}", M_YELLOW, to, (cxb, -0.092, 0.052), (0.014, 0.032, 0.024), 0.001,
        rot=(math.radians(-18), 0, 0))
    # light-grey heel block, flush to the sole
    bm = bmesh.new()
    hx, hf, hb, ht, hm = 0.058, 0.054, 0.156, 0.162, 0.064
    hp = [(hf, ht), (hb, ht), (hb, hm), (hb-0.026, 0.0), (hf, 0.0)]
    rl = [bm.verts.new((cxb+hx, y, z)) for y, z in hp]
    rr = [bm.verts.new((cxb-hx, y, z)) for y, z in hp]
    for i in range(5):
        j = (i+1) % 5
        bm.faces.new([rl[i], rl[j], rr[j], rr[i]])
    bm.faces.new(rl); bm.faces.new(list(reversed(rr)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uvl = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        if f.normal.y > 0.45:
            u0, v0, u1, v1 = tile_uv(2, 3)
            for lp in f.loops:
                co = lp.vert.co
                lp[uvl].uv = (u0+(0.5-(co.x-cxb)/(2*hx))*(u1-u0), v0+max(0, min(1, co.z/ht))*(v1-v0))
        elif abs(f.normal.x) > 0.7:
            u0, v0, u1, v1 = tile_uv(3, 3)
            for lp in f.loops:
                co = lp.vert.co
                lp[uvl].uv = (u0+max(0, min(1, (co.y-hf)/(hb-hf)))*(u1-u0), v0+max(0, min(1, co.z/ht))*(v1-v0))
        else:
            u0, v0, u1, v1 = tile_uv(3, 3)
            for lp in f.loops:
                lp[uvl].uv = (u0+0.01, v0+0.01)
    finish(f"BootHeel_{side}", bm, M_LIMB_T, ft, bevel=0.003)
print("head, arms, legs, boots built")

# ---------------------------------------------------------------------
# BACK / SHOULDER PACK (pale yellow, C-1 / chg. / Div. / hazard chevrons)
# ---------------------------------------------------------------------
PROT = (math.radians(-18), 0, 0)
box("Pack_Center", M_PACK, "UpperChest", (0, 0.176, 1.492), (0.236, 0.104, 0.250), 0.004,
    rot=PROT, tiles={'+Y': (0, 0, False)}, solid=(1, 1, 2))
box("Pack_Latch", M_COBALT, "UpperChest", (0, 0.218, 1.450), (0.048, 0.056, 0.102), 0.003, rot=PROT)
box("Pack_LED", M_REDGLOW, "UpperChest", (0, 0.248, 1.428), (0.024, 0.010, 0.012), 0.001, rot=PROT)
box("Pack_TopBar", M_PACK, "UpperChest", (0, 0.132, 1.626), (0.196, 0.052, 0.044), 0.003,
    rot=PROT, tiles={'-Y': (0, 0, False), '+Y': (0, 0, False)}, solid=(1, 1, 2))
box("Pack_TopCap", M_YELLOW, "UpperChest", (0, 0.142, 1.644), (0.078, 0.048, 0.034), 0.003, rot=PROT)
for side, s in (("L", 1.0), ("R", -1.0)):
    box(f"Pack_Strut_{side}", M_YELLOW, "UpperChest", (s*0.072, 0.162, 1.612), (0.026, 0.028, 0.116), 0.002,
        rot=(math.radians(-24), 0, 0))
    box(f"Pack_Wing_{side}", M_PACK, "UpperChest", (s*0.170, 0.208, 1.446), (0.124, 0.048, 0.132), 0.004,
        rot=(math.radians(-18), math.radians(s*7), math.radians(-s*14)),
        tiles={'+Y': (1, 0, False)}, solid=(1, 1, 2))
box("Pack_Fin", M_PACK, "UpperChest", (0, 0.232, 1.610), (0.138, 0.056, 0.092), 0.003,
    rot=(math.radians(22), 0, 0), tiles={'-Y': (1, 1, False)}, solid=(1, 1, 2))
cyl("Pack_Pivot", M_YELLOW, "UpperChest", (0, 0.240, 1.632), 0.025, 0.148, (0, math.radians(90), 0), 20)
box("Pack_Prong", M_YELLOW, "UpperChest", (0, 0.254, 1.680), (0.080, 0.018, 0.076), 0.002,
    rot=(math.radians(32), 0, 0))

# ---------------------------------------------------------------------
# SPLIT CAPE — close to the body, wrapping the shoulders, hem at 0.557
# ---------------------------------------------------------------------
def cape_panel(tag, s_sign, mat):
    nu, nv = 34, 30
    bm = bmesh.new(); grid = []
    for iv in range(nv+1):
        v = iv/nv
        if v <= 0.88:
            z = CAPE_HEM + (v/0.88)*(1.590-CAPE_HEM); arch = 0.0
        else:
            tv = (v-0.88)/0.12
            z = 1.590 + 0.042*math.sin(tv*math.pi*0.62); arch = tv
        flare = (1.0-v)**1.22
        row = []
        for iu in range(nu+1):
            u = iu/nu
            if u <= 0.48:
                tu = u/0.48
                x = s_sign*(0.014 + tu*(0.268 + 0.268*flare))
                y = 0.132 + 0.120*flare - 0.040*(tu**1.6)
            else:
                tu = (u-0.48)/0.52
                xo = 0.284 + 0.268*flare
                xf = 0.268 + 0.250*flare
                x = s_sign*(xo*(1-tu) + xf*tu + 0.024*math.sin(tu*math.pi))
                yr = 0.094 + 0.120*flare
                if v > 0.90:
                    tt = (v-0.90)/0.10; yf = 0.044*(1-tt) - 0.056*tt
                elif v > 0.81:
                    yf = 0.044
                else:
                    yf = 0.044 - 0.052*((0.81-v)/0.81)**0.70
                y = yr*(1-tu) + yf*tu
            if arch > 0:
                x *= (1.0 - 0.34*(arch**1.2))
                y = y*(1.0 - 0.52*arch) - 0.016*arch
            # stiff shoulder-cap volume: the mantle stands out over the deltoids
            capv = max(0.0, min(1.0, (v - 0.78) / 0.22))
            x += s_sign * 0.062 * (capv ** 1.5)
            y += 0.026 * (capv ** 1.5) * (1.0 if u > 0.45 else 0.4)
            fade = (1.0-v)**1.25
            fold = (0.034*math.sin(u*math.pi*2.6 + (0.4 if s_sign > 0 else 0.0)) +
                    0.013*math.sin(u*math.pi*6.4 + 0.7))*fade*math.sin(u*math.pi)
            y += fold; x += s_sign*fold*0.34
            zc = z + (0.020*math.cos(u*math.pi*2.5) + 0.008*math.sin(u*math.pi*5.0))*((1.0-v)**2.0)
            row.append(bm.verts.new((x, y, zc)))
        grid.append(row)
    uvl = bm.loops.layers.uv.new("UVMap")
    for iv in range(nv):
        for iu in range(nu):
            a, b, c, d2 = grid[iv][iu], grid[iv][iu+1], grid[iv+1][iu+1], grid[iv+1][iu]
            if s_sign > 0:
                f = bm.faces.new([a, d2, c, b])
                uvs = [(iu/nu, iv/nv), (iu/nu, (iv+1)/nv), ((iu+1)/nu, (iv+1)/nv), ((iu+1)/nu, iv/nv)]
            else:
                f = bm.faces.new([a, b, c, d2])
                uvs = [(iu/nu, iv/nv), ((iu+1)/nu, iv/nv), ((iu+1)/nu, (iv+1)/nv), (iu/nu, (iv+1)/nv)]
            f.material_index = 0
            for lp, uv in zip(f.loops, uvs):
                lp[uvl].uv = uv
    o = finish(f"Cape_{tag}", bm, [mat, M_CAPE_IN], None, bevel=0.0, smooth=True)
    so = o.modifiers.new("Solidify", 'SOLIDIFY')
    so.thickness = 0.005; so.offset = -1.0; so.material_offset = 1; so.material_offset_rim = 1
    o.parent = arm
    md = o.modifiers.new("Armature", 'ARMATURE'); md.object = arm
    names = ["UpperChest"] + [f"Cape_{tag}_{i:02d}" for i in range(1, 5)] + [f"Cape_Outer{tag}_{i:02d}" for i in range(1, 5)]
    vgs = {n: o.vertex_groups.new(name=n) for n in names}
    for iv in range(nv+1):
        v = iv/nv
        for iu in range(nu+1):
            u = iu/nu
            vi = iv*(nu+1)+iu
            wc = max(0.0, min(1.0, (v-0.84)/0.12)); wcap = 1.0-wc
            wo = max(0.0, min(1.0, (u-0.25)/0.50)); wi = 1.0-wo
            sf = (1.0-min(1.0, v/0.88))*3.0
            i0 = max(0, min(3, int(sf))); i1 = max(0, min(3, i0+1)); fr = sf-i0
            w = {}
            if wc > 0.001: w["UpperChest"] = wc
            if wcap > 0.001:
                for ib, wb in ((i0, 1-fr), (i1, fr)):
                    if wb > 0.001:
                        if wi > 0.001:
                            k = f"Cape_{tag}_{ib+1:02d}"; w[k] = w.get(k, 0)+wcap*wi*wb
                        if wo > 0.001:
                            k = f"Cape_Outer{tag}_{ib+1:02d}"; w[k] = w.get(k, 0)+wcap*wo*wb
            top = sorted(w.items(), key=lambda kv: kv[1], reverse=True)[:4]
            tot = sum(x[1] for x in top)
            for k, wv in top:
                vgs[k].add([vi], wv/tot, 'REPLACE')
    return o

cape_panel("L", 1.0, M_CAPE_L)
cape_panel("R", -1.0, M_CAPE_R)
print("pack + cape built")

# ---------------------------------------------------------------------
# EXPORT
# ---------------------------------------------------------------------
bpy.ops.file.pack_all()
glb = os.path.join(GRAFT_DIR, "game/assets/characters/sentinel/sentinel.glb")
with bpy.context.temp_override(**ovr()):
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    for m in MESHES:
        m.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', use_selection=True, export_yup=True,
                              export_apply=True, export_texcoords=True, export_normals=True,
                              export_materials='EXPORT', export_skins=True, export_def_bones=True)
print("exported", glb, os.path.getsize(glb))

# ---------------------------------------------------------------------
# STUDIO + RENDERS
# ---------------------------------------------------------------------
scene.render.engine = 'BLENDER_EEVEE'
scene.view_settings.view_transform = 'Standard'
scene.view_settings.exposure = -0.30
world = bpy.data.worlds.new("W"); scene.world = world; world.use_nodes = True
nt = world.node_tree.nodes; nl = world.node_tree.links; nt.clear()
wo = nt.new("ShaderNodeOutputWorld"); mix = nt.new("ShaderNodeMixShader"); lp = nt.new("ShaderNodeLightPath")
bgc = nt.new("ShaderNodeBackground"); bgc.inputs["Color"].default_value = s2l(228, 232, 236)+(1.0,)
bgc.inputs["Strength"].default_value = 1.25
bge = nt.new("ShaderNodeBackground"); bge.inputs["Color"].default_value = (0.32, 0.35, 0.40, 1.0)
bge.inputs["Strength"].default_value = 0.60
nl.new(lp.outputs["Is Camera Ray"], mix.inputs["Fac"])
nl.new(bge.outputs["Background"], mix.inputs[1]); nl.new(bgc.outputs["Background"], mix.inputs[2])
nl.new(mix.outputs["Shader"], wo.inputs["Surface"])

def area(nm, loc, tgt, e, sz, colr=(1, 1, 1)):
    ld = bpy.data.lights.new(nm, 'AREA'); ld.energy = e; ld.size = sz; ld.color = colr
    lo = bpy.data.objects.new(nm, ld); lo.location = loc
    lo.rotation_euler = (Vector(tgt)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    col_env.objects.link(lo)
area("Key", (-2.4, -3.4, 2.5), (0, 0, 1.0), 215, 2.0, (1.0, 0.99, 0.97))
area("Fill", (2.8, -2.6, 1.8), (0, 0, 1.0), 115, 2.6, (0.90, 0.95, 1.0))
area("BackKey", (1.4, 3.4, 2.2), (0, 0, 1.0), 190, 2.0, (0.96, 0.98, 1.0))
area("BackFill", (-2.0, 2.8, 1.4), (0, 0, 1.0), 95, 2.4, (0.92, 0.96, 1.0))
cd = bpy.data.cameras.new("Cam"); cam = bpy.data.objects.new("Cam", cd); col_env.objects.link(cam)
scene.camera = cam

def render(fn, loc, tgt, ortho=False, oscale=2.10, lens=62, res=(900, 1500)):
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.image_settings.file_format = 'PNG'
    cam.location = loc
    cam.rotation_euler = (Vector(tgt)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    cd.type = 'ORTHO' if ortho else 'PERSP'
    if ortho: cd.ortho_scale = oscale
    else: cd.lens = lens
    scene.render.filepath = os.path.join(RDIR, fn)
    bpy.ops.render.render(write_still=True)
    print("rendered", fn)

blend = os.path.join(GRAFT_DIR, "art/blender/sentinel.blend")
bpy.ops.wm.save_as_mainfile(filepath=blend)
if os.path.exists(blend+"1"): os.remove(blend+"1")

def reset():
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'; pb.location = (0,0,0)
        pb.rotation_quaternion = (1,0,0,0); pb.scale = (1,1,1)
    bpy.context.view_layer.update()
def mv(bn, dv):
    pb = arm.pose.bones[bn]; pb.location = pb.bone.matrix_local.to_3x3().inverted() @ Vector(dv)
def rt(bn, axis, deg):
    pb = arm.pose.bones[bn]
    al = pb.bone.matrix_local.to_3x3().inverted() @ Vector(axis)
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = Matrix.Rotation(math.radians(deg), 3, al).to_quaternion() @ pb.rotation_quaternion

reset()
render("sentinel_tpose_front.png", (0, -4.2, 0.96), (0, 0, 0.96), True, 2.20, res=(1100, 1300))

def stand():
    reset()
    rt("LeftUpperArm", (0,1,0), 82); rt("RightUpperArm", (0,1,0), -82)
    rt("LeftLowerArm", (1,0,0), 6); rt("RightLowerArm", (1,0,0), 6)
    for side, s in (("Left",1.0), ("Right",-1.0)):
        for fn in ("Index","Middle","Ring","Little"):
            rt(f"{side}{fn}Proximal", (0,1,0), -s*18)
            rt(f"{side}{fn}Intermediate", (0,1,0), -s*24)
            rt(f"{side}{fn}Distal", (0,1,0), -s*18)
        rt(f"{side}ThumbProximal", (0,1,0), -s*14); rt(f"{side}ThumbDistal", (0,1,0), -s*18)
    for tag in ("L","R"):
        rt(f"Cape_Outer{tag}_01", (1,0,0), -16); rt(f"Cape_Outer{tag}_02", (1,0,0), 8)
    bpy.context.view_layer.update()
stand()
render("sentinel_front.png",  (0, -4.5, 0.96), (0, 0, 0.96), True, 2.10, res=(760, 1450))
render("sentinel_side_r.png", (-4.5, 0, 0.96), (0, 0, 0.96), True, 2.10, res=(680, 1450))
render("sentinel_side_l.png", (4.5, 0, 0.96), (0, 0, 0.96), True, 2.10, res=(680, 1450))
render("sentinel_back.png",   (0, 4.5, 0.96), (0, 0, 0.96), True, 2.10, res=(760, 1450))
render("sentinel_closeup_head_chest.png", (-0.95, -1.65, 1.58), (0, 0, 1.46), lens=68, res=(1000, 1250))
render("sentinel_closeup_torso.png", (-1.15, -1.85, 1.30), (0, 0, 1.20), lens=72, res=(1000, 1150))
render("sentinel_closeup_boots.png", (-0.90, -1.28, 0.34), (0, 0, 0.22), lens=62, res=(1000, 950))

# DEEP SQUAT
reset()
mv("Hips", (0.0, 0.09, -0.42))
rt("Spine", (1,0,0), 18); rt("Chest", (1,0,0), 12); rt("Head", (1,0,0), -22)
for side, s in (("Left",1.0), ("Right",-1.0)):
    rt(f"{side}UpperLeg", (1,0,0), -100); rt(f"{side}UpperLeg", (0,0,1), s*13)
    rt(f"{side}LowerLeg", (1,0,0), 118); rt(f"{side}Foot", (1,0,0), -18)
    rt(f"{side}UpperArm", (0,1,0), s*64); rt(f"{side}UpperArm", (0,0,1), -s*32)
    rt(f"{side}LowerArm", (1,0,0), -48)
for tag in ("L","R"):
    rt(f"Cape_{tag}_01", (1,0,0), -10); rt(f"Cape_{tag}_02", (1,0,0), -12)
    rt(f"Cape_Outer{tag}_01", (1,0,0), -8)
bpy.context.view_layer.update()
render("pose_deep_squat.png", (-2.05, -2.25, 1.00), (0, 0.06, 0.66), lens=50, res=(1050, 1250))

# ARMS OVERHEAD
reset()
rt("Chest", (1,0,0), 6)
for side, s in (("Left",1.0), ("Right",-1.0)):
    rt(f"{side}Shoulder", (0,1,0), -s*18); rt(f"{side}UpperArm", (0,1,0), -s*66)
    rt(f"{side}LowerArm", (0,1,0), -s*14)
bpy.context.view_layer.update()
render("pose_arms_overhead.png", (-1.50, -3.55, 1.38), (0, 0, 1.18), lens=50, res=(1050, 1350))
render("pose_arms_overhead_closeup.png", (-0.85, -1.35, 1.72), (-0.24, 0, 1.80), lens=80, res=(980, 980))

# SWORD SWING
reset()
swglb = os.path.join(GRAFT_DIR, "game/assets/weapons/sword/sword.glb")
before = set(bpy.data.objects)
with bpy.context.temp_override(**ovr()):
    bpy.ops.import_scene.gltf(filepath=swglb)
sword = [o for o in set(bpy.data.objects)-before]
mv("Hips", (0, -0.06, -0.15)); rt("Hips", (0,0,1), -26)
rt("Spine", (0,0,1), 18); rt("Chest", (0,0,1), 28); rt("Chest", (1,0,0), -10)
rt("Head", (0,0,1), -22); rt("Head", (1,0,0), 8)
rt("RightUpperArm", (0,1,0), -16); rt("RightUpperArm", (0,0,1), 56)
rt("RightLowerArm", (0,0,1), 24); rt("RightHand", (0,1,0), -18)
for fn in ("Index","Middle","Ring","Little"):
    rt(f"Right{fn}Proximal", (0,1,0), 78); rt(f"Right{fn}Intermediate", (0,1,0), 86); rt(f"Right{fn}Distal", (0,1,0), 56)
rt("RightThumbMetacarpal", (0,0,1), -32); rt("RightThumbProximal", (0,1,0), 48); rt("RightThumbDistal", (0,1,0), 42)
rt("LeftUpperArm", (0,1,0), 48); rt("LeftUpperArm", (0,0,1), 36); rt("LeftLowerArm", (1,0,0), -36)
rt("RightUpperLeg", (1,0,0), -42); rt("RightLowerLeg", (1,0,0), 46); rt("RightFoot", (1,0,0), -4)
rt("LeftUpperLeg", (1,0,0), 24); rt("LeftLowerLeg", (1,0,0), 20); rt("LeftFoot", (1,0,0), -30)
for tag in ("L","R"):
    rt(f"Cape_{tag}_01", (1,0,0), 24); rt(f"Cape_{tag}_02", (0,0,1), -24); rt(f"Cape_{tag}_03", (1,0,0), 16)
    rt(f"Cape_Outer{tag}_01", (1,0,0), 26); rt(f"Cape_Outer{tag}_02", (0,0,1), -20)
bpy.context.view_layer.update()
pmp = arm.matrix_world @ arm.pose.bones["RightMiddleProximal"].head
pmd = arm.matrix_world @ arm.pose.bones["RightMiddleDistal"].tail
fist = (pmp+pmd)*0.5
p_idx = arm.matrix_world @ arm.pose.bones["RightIndexProximal"].head
p_lit = arm.matrix_world @ arm.pose.bones["RightLittleProximal"].head
blade = (p_idx - p_lit).normalized()
outw = (arm.matrix_world @ arm.pose.bones["RightMiddleProximal"].tail - arm.matrix_world @ arm.pose.bones["RightHand"].head).normalized()
kn = (outw - blade*outw.dot(blade)).normalized()
sy = -kn; sz = blade; sx = sy.cross(sz).normalized(); sy = sz.cross(sx).normalized()
MW = Matrix(((sx.x, sy.x, sz.x, fist.x), (sx.y, sy.y, sz.y, fist.y), (sx.z, sy.z, sz.z, fist.z), (0,0,0,1)))
for o in sword:
    if o.parent is None:
        o.matrix_world = MW
bpy.context.view_layer.update()
render("pose_sword_swing.png", (-2.05, -3.35, 1.38), (-0.12, 0, 1.05), lens=48, res=(1150, 1350))
render("pose_sword_grip_closeup.png", (fist.x-0.34, fist.y-0.44, fist.z+0.16), (fist.x, fist.y, fist.z), lens=72, res=(950, 950))
for o in sword:
    if o.name in bpy.data.objects:
        bpy.data.objects.remove(o, do_unlink=True)

reset()
if ovr():
    o_ = ovr()
    for sp in o_["area"].spaces:
        if sp.type == 'VIEW_3D': sp.shading.type = 'MATERIAL'
    with bpy.context.temp_override(**o_):
        bpy.ops.object.select_all(action='DESELECT')
        arm.select_set(True)
        for m in MESHES: m.select_set(True)
        bpy.ops.view3d.view_selected()
        bpy.ops.screen.screenshot(filepath=os.path.join(RDIR, "blender_viewport.png"))
print("SENTINEL v3 BUILD COMPLETE")
