import bpy, bmesh, math, os
from mathutils import Vector, Matrix, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
GRAFT_DIR = os.environ.get("GRAFT_DIR", REPO)
RDIR = os.environ.get("SWORD_RENDER_DIR", os.path.expanduser("~/.capy/artifacts/captain-andre/renders"))
os.makedirs(RDIR, exist_ok=True)
os.makedirs(os.path.join(GRAFT_DIR, "art/blender"), exist_ok=True)
os.makedirs(os.path.join(GRAFT_DIR, "game/assets/weapons/sword"), exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
col = bpy.data.collections.new("Sentinel_Sword"); scene.collection.children.link(col)
col_env = bpy.data.collections.new("Render_Setup"); scene.collection.children.link(col_env)

def s2l(r, g, b):
    f = lambda c: (c/255)/12.92 if c/255 <= 0.04045 else (((c/255)+0.055)/1.055)**2.4
    return (f(r), f(g), f(b))

def mk(name, colr, metallic=0.0, rough=0.4, emis=None, es=0.0, coat=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; m.use_backface_culling = True
    nt = m.node_tree; nt.nodes.clear()
    o = nt.nodes.new("ShaderNodeOutputMaterial"); b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Base Color"].default_value = (*colr, 1.0)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    if coat > 0 and "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = 0.07
    if emis is not None and es > 0:
        b.inputs["Emission Color"].default_value = (*emis, 1.0)
        b.inputs["Emission Strength"].default_value = es
    nt.links.new(b.outputs["BSDF"], o.inputs["Surface"])
    return m

# BRIGHT SILVER blade (light, polished) + slightly darker bevel strips + dark fuller groove
M_SILVER = mk("Sw_BladeSilver", s2l(206, 213, 223), metallic=0.15, rough=0.40)
M_BEVEL  = mk("Sw_BladeBevel",  s2l(146, 154, 168), metallic=0.20, rough=0.42)
M_FULLER = mk("Sw_Fuller",      s2l(96, 104, 118), metallic=0.25, rough=0.44)
M_WHITE  = mk("Sw_GuardWhite",  s2l(183, 189, 198), metallic=0.05, rough=0.40)
M_DARK   = mk("Sw_HiltDark",    s2l(74, 80, 90),    metallic=0.62, rough=0.38)
M_PANEL  = mk("Sw_HiltPanel",   s2l(48, 53, 61),    metallic=0.56, rough=0.46)
M_GREY   = mk("Sw_RingGrey",    s2l(138, 146, 156), metallic=0.76, rough=0.26)
M_RED    = mk("Sw_Gem",         (0.90, 0.016, 0.02), metallic=0.10, rough=0.05,
              emis=(0.98, 0.02, 0.025), es=1.1, coat=1.0)

OBJS = []
def finish(name, bm, mat, bev=0.0014, segs=2):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); col.objects.link(o)
    for m_ in (mat if isinstance(mat, list) else [mat]):
        o.data.materials.append(m_)
    if bev > 0:
        bv = o.modifiers.new("Bevel", 'BEVEL'); bv.width = bev; bv.segments = segs
        bv.limit_method = 'ANGLE'; bv.angle_limit = math.radians(28)
    for p in o.data.polygons:
        p.use_smooth = False
    OBJS.append(o)
    return o

root = bpy.data.objects.new("SentinelSword_Root", None)
root.empty_display_type = 'PLAIN_AXES'; root.empty_display_size = 0.06
col.objects.link(root)

# --- grip markers -------------------------------------------------------------
# Every hand on this weapon is solved onto one of these, and the engine mounts the sword with
# the same frames (art/scripts/grip_solve.py). The marker rotation is the hilt frame: +Y up the
# hilt toward the guard, +Z the side the knuckle bow covers, +X across the blade's thickness.
MARKERS = (("Grip", 0.030), ("Grip_Support", -0.118), ("Grip_Blade", 0.520),
           ("Sheathe", 0.200), ("Tip", 1.124))
MARKER_ROT = Matrix(((1.0, 0.0, 0.0), (0.0, 0.0, -1.0), (0.0, 1.0, 0.0)))
marks = []
for name, y in MARKERS:
    m = bpy.data.objects.new(name, None)
    m.empty_display_type = 'ARROWS'; m.empty_display_size = 0.05
    m.parent = root
    # model space is Z-up with the blade along +Z; the shipped .glb is Y-up, where this is
    # translation (0, y, 0) and a rotation whose columns are the hilt frame's axes
    m.location = (0.0, 0.0, y)
    m.rotation_euler = Matrix(((1.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, -1.0, 0.0))).to_euler()
    col.objects.link(m)
    marks.append(m)
grip = marks[0]

L = 1.26
Z0 = -0.136
def uz(u): return Z0 + u*L

def prism(name, pts, half, mat, inset=0.0, extra=0.0, bev=0.0014):
    bm = bmesh.new(); n = len(pts)
    if inset > 0:
        cy = sum(p[0] for p in pts)/n; cz = sum(p[1] for p in pts)/n
        po = [bm.verts.new((+half, y, z)) for y, z in pts]
        mo = [bm.verts.new((-half, y, z)) for y, z in pts]
        pin = [(cy+(y-cy)*(1-inset), cz+(z-cz)*(1-inset)) for y, z in pts]
        xi = half+extra
        ppi = [bm.verts.new((+xi, y, z)) for y, z in pin]
        mmi = [bm.verts.new((-xi, y, z)) for y, z in pin]
        for i in range(n):
            j = (i+1) % n
            bm.faces.new([po[i], po[j], mo[j], mo[i]])
            bm.faces.new([po[i], ppi[i], ppi[j], po[j]])
            bm.faces.new([mo[j], mmi[j], mmi[i], mo[i]])
        bm.faces.new(ppi); bm.faces.new(list(reversed(mmi)))
    else:
        p = [bm.verts.new((+half, y, z)) for y, z in pts]
        m = [bm.verts.new((-half, y, z)) for y, z in pts]
        for i in range(n):
            j = (i+1) % n
            bm.faces.new([p[i], p[j], m[j], m[i]])
        bm.faces.new(p); bm.faces.new(list(reversed(m)))
    return finish(name, bm, mat, bev)

# ---------------- BLADE: bright silver, central bright panel, darker bevels, fuller groove
bm = bmesh.new()
def ring(z, yc, xc, yg, xg, yb, xb, ye, xe=0.0007):
    pts = [(+xc,-yc,z),(+xc,+yc,z),(+xg,+yg,z),(+xb,+yb,z),(+xe,+ye,z),(-xe,+ye,z),
           (-xb,+yb,z),(-xg,+yg,z),(-xc,+yc,z),(-xc,-yc,z),(-xg,-yg,z),(-xb,-yb,z),
           (-xe,-ye,z),(+xe,-ye,z),(+xb,-yb,z),(+xg,-yg,z)]
    return [bm.verts.new(p) for p in pts]
r0 = ring(uz(0.255), 0.0102, 0.0094, 0.0120, 0.0066, 0.0168, 0.0062, 0.0235)
r1 = ring(uz(0.620), 0.0102, 0.0092, 0.0120, 0.0064, 0.0168, 0.0060, 0.0235)
r2 = ring(uz(0.916), 0.0100, 0.0088, 0.0118, 0.0060, 0.0166, 0.0056, 0.0232)
r3 = ring(uz(0.948), 0.0005, 0.0064, 0.0032, 0.0046, 0.0102, 0.0042, 0.0156, 0.0006)
r4 = ring(uz(0.978), 0.0003, 0.0032, 0.0014, 0.0024, 0.0040, 0.0020, 0.0074, 0.0004)
tip = bm.verts.new((0, 0, uz(1.0)))
rings = [r0, r1, r2, r3, r4]
for k in range(len(rings)-1):
    a, b = rings[k], rings[k+1]
    for i in range(16):
        j = (i+1) % 16
        f = bm.faces.new([a[i], a[j], b[j], b[i]])
        f.material_index = 0 if (i in (0, 8) and k < 3) else 1
for i in range(16):
    f = bm.faces.new([r4[i], r4[(i+1) % 16], tip]); f.material_index = 1
bm.faces.new(list(reversed(r0))).material_index = 1
finish("Sw_Blade", bm, [M_SILVER, M_BEVEL], bev=0.0)

# fuller: a long shallow recessed groove inset into each face of the blade
for face_x in (1, -1):
    poly = [(-0.0042, uz(0.290)), (0.0042, uz(0.290)), (0.0018, uz(0.962)), (-0.0018, uz(0.962))]
    bm = bmesh.new()
    a = [bm.verts.new((face_x*0.0093, y, z)) for y, z in poly]
    b = [bm.verts.new((face_x*0.0060, y, z)) for y, z in poly]
    n = len(poly)
    for i in range(n):
        j = (i+1) % n
        bm.faces.new([a[i], a[j], b[j], b[i]])
    bm.faces.new(a); bm.faces.new(list(reversed(b)))
    finish(f"Sw_Fuller_{'R' if face_x>0 else 'L'}", bm, M_FULLER, bev=0.0002)

# ---------------- GRIP + shards + pommel cap
prism("Sw_Grip", [(-0.0125,uz(0.245)),(0.0125,uz(0.245)),(0.0125,uz(0.018)),(0.0065,uz(0.0)),(-0.006,uz(0.0)),(-0.0125,uz(0.018))],
      0.0110, M_DARK, bev=0.0018)
prism("Sw_PommelCap", [(-0.0145,uz(0.024)),(0.0145,uz(0.024)),(0.011,uz(0.004)),(0.004,uz(-0.003)),(-0.0055,uz(-0.003)),(-0.0135,uz(0.009))],
      0.0122, M_PANEL, inset=0.22, extra=0.0022, bev=0.0012)
prism("Sw_ShardTop", [(0.009,uz(0.162)),(0.020,uz(0.168)),(0.022,uz(0.128)),(0.013,uz(0.116)),(0.008,uz(0.128))],
      0.0112, M_WHITE, inset=0.45, extra=0.0052)
prism("Sw_ShardMid", [(0.010,uz(0.112)),(0.021,uz(0.110)),(0.020,uz(0.094)),(0.010,uz(0.100))],
      0.0112, M_WHITE, inset=0.42, extra=0.0046)
prism("Sw_ShardBot", [(0.009,uz(0.090)),(0.022,uz(0.086)),(0.020,uz(0.044)),(0.024,uz(0.016)),(0.015,uz(0.010)),(-0.002,uz(0.030)),(0.007,uz(0.054))],
      0.0118, M_WHITE, inset=0.45, extra=0.0054)
prism("Sw_FrontTab", [(-0.012,uz(0.218)),(-0.022,uz(0.212)),(-0.018,uz(0.184)),(-0.010,uz(0.194))],
      0.0105, M_WHITE, inset=0.35, extra=0.0032)

# ---------------- CENTRAL DISC
def xcyl(name, cy, cz, r, halflen, mat, segs=40, bev=0.0018):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r,
                          depth=halflen*2, matrix=Matrix.Translation((0,cy,cz)) @ Matrix.Rotation(math.radians(90), 4, 'Y'))
    return finish(name, bm, mat, bev=bev)
dcy, dcz = -0.020, uz(0.248)
xcyl("Sw_DiscBezel", dcy, dcz, 0.0380, 0.0185, M_DARK)
xcyl("Sw_DiscRing",  dcy, dcz, 0.0352, 0.0208, M_GREY)
xcyl("Sw_DiscFace",  dcy, dcz, 0.0244, 0.0232, M_WHITE)

# ---------------- UPPER HOOK + WING GUARD with real cut-out slots
prism("Sw_UpperHook", [(-0.004,uz(0.260)),(0.006,uz(0.278)),(-0.004,uz(0.312)),(-0.026,uz(0.326)),
                       (-0.044,uz(0.314)),(-0.056,uz(0.296)),(-0.048,uz(0.291)),(-0.036,uz(0.303)),
                       (-0.028,uz(0.294)),(-0.040,uz(0.276)),(-0.045,uz(0.264))],
      0.0120, M_WHITE, inset=0.45, extra=0.0068)
web = [(-0.042,uz(0.265)),(-0.118,uz(0.279)),(-0.130,uz(0.242)),(-0.134,uz(0.196)),(-0.126,uz(0.184)),(-0.046,uz(0.228))]
prism("Sw_WingWeb", web, 0.0058, M_PANEL, bev=0.0008)

def ribbon(name, spine, widths, thicks, mat, bev=0.0014):
    bm = bmesh.new(); n = len(spine); rings = []
    for i in range(n):
        p = Vector((0.0, spine[i][0], spine[i][1]))
        if i == 0: t = (Vector((0, spine[1][0], spine[1][1]))-p).normalized()
        elif i == n-1: t = (p-Vector((0, spine[i-1][0], spine[i-1][1]))).normalized()
        else: t = (Vector((0, spine[i+1][0], spine[i+1][1]))-Vector((0, spine[i-1][0], spine[i-1][1]))).normalized()
        nyz = Vector((0.0, -t.z, t.y)).normalized()
        hw = widths[i]*0.5; hx = thicks[i]
        pts = [p+nyz*hw+Vector((hx*0.6,0,0)), p+Vector((hx,0,0)), p+nyz*(-hw)+Vector((hx*0.6,0,0)),
               p+nyz*(-hw)+Vector((-hx*0.6,0,0)), p+Vector((-hx,0,0)), p+nyz*hw+Vector((-hx*0.6,0,0))]
        rings.append([bm.verts.new(q) for q in pts])
    for i in range(n-1):
        for k in range(6):
            l = (k+1) % 6
            bm.faces.new([rings[i][k], rings[i][l], rings[i+1][l], rings[i+1][k]])
    bm.faces.new(list(reversed(rings[0]))); bm.faces.new(rings[-1])
    return finish(name, bm, mat, bev=bev)

ribbon("Sw_WingTop", [(-0.036,uz(0.268)),(-0.075,uz(0.277)),(-0.118,uz(0.285)),(-0.128,uz(0.280))],
       [0.017,0.016,0.017,0.016],[0.017,0.016,0.016,0.015], M_WHITE)
ribbon("Sw_WingBot", [(-0.040,uz(0.226)),(-0.088,uz(0.203)),(-0.128,uz(0.180)),(-0.136,uz(0.184))],
       [0.017,0.017,0.018,0.016],[0.017,0.016,0.016,0.015], M_WHITE)
for i, (yb, ut, ub, rw) in enumerate([(-0.126,0.282,0.182,0.014),(-0.100,0.277,0.197,0.011),
                                      (-0.076,0.270,0.210,0.011),(-0.053,0.262,0.222,0.012)]):
    pts = []
    for s in range(8):
        t = s/7.0
        pts.append((yb - 0.010*math.sin(t*math.pi), uz(ut+(ub-ut)*t)))
    ribbon(f"Sw_WingRib{i+1}", pts, [rw]*8, [0.016]*8, M_WHITE)

# ---------------- CHUNKY SEGMENTED KNUCKLE BOW + top curl
bow = [(-0.060,uz(0.216)),(-0.084,uz(0.196)),(-0.098,uz(0.162)),(-0.100,uz(0.124)),
       (-0.084,uz(0.090)),(-0.062,uz(0.064)),(-0.044,uz(0.040)),(-0.024,uz(0.020)),(-0.008,uz(0.006))]
bw = [0.030,0.034,0.036,0.038,0.032,0.026,0.028,0.026,0.020]
bt = [0.019,0.021,0.022,0.023,0.020,0.017,0.019,0.018,0.015]
ribbon("Sw_Bow", bow, bw, bt, M_WHITE, bev=0.0018)
# three chunky faceted segments clamped along the bow
seg = [((-0.090,uz(0.172)),(-0.098,uz(0.150))), ((-0.098,uz(0.126)),(-0.090,uz(0.102))), ((-0.070,uz(0.070)),(-0.050,uz(0.048)))]
for i, (p0, p1) in enumerate(seg):
    ribbon(f"Sw_BowSeg{i+1}", [p0, p1], [0.046, 0.046], [0.027, 0.027], M_WHITE, bev=0.0022)
# top curl: a short spiral hooking back off the top of the bow
curl = [(-0.062,uz(0.218)),(-0.048,uz(0.236)),(-0.028,uz(0.242)),(-0.012,uz(0.234)),(-0.010,uz(0.220))]
ribbon("Sw_BowCurl", curl, [0.026,0.024,0.022,0.020,0.016], [0.018,0.017,0.016,0.015,0.013], M_WHITE, bev=0.0016)
ribbon("Sw_BowTrim", [(-0.070,uz(0.082)),(-0.052,uz(0.058)),(-0.030,uz(0.032)),(-0.012,uz(0.014))],
       [0.011,0.010,0.010,0.009],[0.011,0.011,0.011,0.011], M_DARK, bev=0.0008)

# ---------------- ANGLED HILT BLOCK + pentagon panel + red gem + round buttons + studs
prism("Sw_HiltBlock", [(-0.004,uz(0.228)),(0.014,uz(0.278)),(0.030,uz(0.298)),(0.058,uz(0.286)),
                       (0.084,uz(0.268)),(0.090,uz(0.256)),(0.074,uz(0.236)),(0.048,uz(0.214)),
                       (0.028,uz(0.214)),(0.010,uz(0.220))], 0.0170, M_DARK, inset=0.14, extra=0.0028)
prism("Sw_HiltCollar", [(-0.022,uz(0.232)),(0.024,uz(0.228)),(0.018,uz(0.208)),(-0.004,uz(0.202)),(-0.020,uz(0.216))],
      0.0154, M_PANEL, inset=0.18, extra=0.0020, bev=0.0012)
pent = [(0.020,uz(0.268)),(0.036,uz(0.276)),(0.062,uz(0.256)),(0.054,uz(0.244)),(0.026,uz(0.244))]
prism("Sw_HiltPanelFrame", pent, 0.0200, M_GREY, bev=0.0007)
pc = (sum(p[0] for p in pent)/5, sum(p[1] for p in pent)/5)
prism("Sw_HiltPanelCore", [(pc[0]+(y-pc[0])*0.78, pc[1]+(z-pc[1])*0.78) for y, z in pent], 0.0208, M_PANEL, bev=0.0005)
prism("Sw_Gem", [(0.052,uz(0.290)),(0.088,uz(0.271)),(0.054,uz(0.266))], 0.0152, M_RED, inset=0.42, extra=0.0075, bev=0.0008)
# round control buttons on the hilt face
for i, (by, bz, br) in enumerate(((0.030, uz(0.278), 0.0092), (0.050, uz(0.270), 0.0072), (0.070, uz(0.256), 0.0058))):
    xcyl(f"Sw_Button{i+1}", by, bz, br, 0.0222, M_GREY, segs=20, bev=0.0006)
    xcyl(f"Sw_ButtonDot{i+1}", by, bz, br*0.55, 0.0230, M_PANEL, segs=16, bev=0.0004)
for i, (sy, su) in enumerate(((0.084, uz(0.244)), (0.071, uz(0.231)), (0.058, uz(0.218)))):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=14, radius1=0.0046, radius2=0.0042,
                          depth=0.023, matrix=Matrix.Translation((0, sy, su)) @ Matrix.Rotation(math.radians(45), 4, 'X'))
    finish(f"Sw_Stud{i+1}", bm, M_PANEL, bev=0.0007)

for o in OBJS:
    o.parent = root

# ---------------- EXPORT
def ovr():
    for w in bpy.context.window_manager.windows:
        for a in w.screen.areas:
            if a.type == 'VIEW_3D':
                for r in a.regions:
                    if r.type == 'WINDOW':
                        return {"window": w, "screen": w.screen, "area": a, "region": r}
    return {}
glb = os.path.join(GRAFT_DIR, "game/assets/weapons/sword/sword.glb")
with bpy.context.temp_override(**ovr()):
    bpy.ops.object.select_all(action='DESELECT')
    for o in OBJS + [root] + marks:
        o.select_set(True)
    bpy.context.view_layer.objects.active = OBJS[0]
    bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', use_selection=True, export_yup=True,
                              export_apply=True, export_texcoords=True, export_normals=True, export_materials='EXPORT')
print("sword exported", os.path.getsize(glb))

# ---------------- RENDER
scene.render.engine = 'BLENDER_EEVEE'
scene.view_settings.view_transform = 'Standard'
scene.view_settings.exposure = -0.34
w = bpy.data.worlds.new("W"); scene.world = w; w.use_nodes = True
nt = w.node_tree.nodes; nl = w.node_tree.links; nt.clear()
wo = nt.new("ShaderNodeOutputWorld"); mix = nt.new("ShaderNodeMixShader"); lp = nt.new("ShaderNodeLightPath")
bgc = nt.new("ShaderNodeBackground"); bgc.inputs["Color"].default_value = s2l(228, 232, 236)+(1.0,)
bgc.inputs["Strength"].default_value = 1.3
bge = nt.new("ShaderNodeBackground"); bge.inputs["Color"].default_value = (0.78, 0.82, 0.88, 1.0)
bge.inputs["Strength"].default_value = 1.15
nl.new(lp.outputs["Is Camera Ray"], mix.inputs["Fac"])
nl.new(bge.outputs["Background"], mix.inputs[1]); nl.new(bgc.outputs["Background"], mix.inputs[2])
nl.new(mix.outputs["Shader"], wo.inputs["Surface"])
def area(nm, loc, tgt, e, sz, c_=(1,1,1)):
    ld = bpy.data.lights.new(nm, 'AREA'); ld.energy = e; ld.size = sz; ld.color = c_
    lo = bpy.data.objects.new(nm, ld); lo.location = loc
    lo.rotation_euler = (Vector(tgt)-Vector(loc)).to_track_quat('-Z','Y').to_euler()
    col_env.objects.link(lo)
cz = uz(0.45)
area("K", (1.1, -1.2, cz+0.9), (0,0,cz), 78, 0.75, (1.0, 0.99, 0.97))
area("F", (1.4, 1.2, cz-0.4), (0,0,cz), 45, 1.4, (0.82, 0.90, 1.0))
area("R", (-1.3, -0.5, cz+0.7), (0,0,cz), 62, 1.0, (0.95, 0.98, 1.0))
cd = bpy.data.cameras.new("Cam"); cam = bpy.data.objects.new("Cam", cd); col_env.objects.link(cam)
scene.camera = cam
def render(fn, loc, tgt, lens=62, ortho=False, osc=1.36, res=(736, 1600)):
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.image_settings.file_format = 'PNG'
    cam.location = loc
    cam.rotation_euler = (Vector(tgt)-Vector(loc)).to_track_quat('-Z','Y').to_euler()
    cd.type = 'ORTHO' if ortho else 'PERSP'
    if ortho: cd.ortho_scale = osc
    else: cd.lens = lens
    scene.render.filepath = os.path.join(RDIR, fn)
    bpy.ops.render.render(write_still=True)
    print("rendered", fn)
render("sword_profile.png", (2.0, -0.02, uz(0.50)), (0, -0.02, uz(0.50)), ortho=True, osc=1.36, res=(736, 1600))
render("sword_hilt_closeup.png", (1.2, -0.015, uz(0.17)), (0, -0.015, uz(0.17)), ortho=True, osc=0.50, res=(1000, 1200))
render("sword_3q.png", (1.55, -0.90, uz(0.50)), (0, -0.01, uz(0.48)), lens=50, res=(900, 1500))
bp = os.path.join(GRAFT_DIR, "art/blender/sentinel_sword.blend")
bpy.ops.wm.save_as_mainfile(filepath=bp)
if os.path.exists(bp+"1"): os.remove(bp+"1")
print("SWORD v3 COMPLETE")
