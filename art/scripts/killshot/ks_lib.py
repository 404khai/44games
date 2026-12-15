# Shared helpers for the Killshot / weapon build scripts. Executed inside the live Blender session.
import bpy, bmesh, math, os
import numpy as np
from mathutils import Vector, Euler, Matrix
from mathutils.bvhtree import BVHTree
R = math.radians
O = bpy.data.objects
REPO = os.path.realpath(os.environ.get("KS_REPO", os.getcwd()))
RENDERS = os.path.expanduser(os.environ.get("KS_RENDERS", "~/.capy/artifacts/captain-andre/renders/CAPY-23/"))
WORK = os.path.expanduser(os.environ.get("KS_WORK", "~/.capy/work/ks/"))
REF = os.path.join(REPO, "references/")
REF_ROBOT = os.path.expanduser("~/.capy/artifacts/captain-andre/handoffs/robot-reference/")
os.makedirs(RENDERS, exist_ok=True); os.makedirs(WORK, exist_ok=True)

def srgb(h):
    h = h.lstrip('#'); c = [int(h[i:i+2], 16)/255 for i in (0, 2, 4)]
    return tuple(((x+0.055)/1.055)**2.4 if x > 0.04045 else x/12.92 for x in c)

def M(name): return bpy.data.materials[name]

def pbr(name, hexc, rough=0.4, metal=0.0, coat=0.0, emit=None, emit_strength=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    col = srgb(hexc)
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = 0.12
    if emit:
        b.inputs["Emission Color"].default_value = (*srgb(emit), 1)
        b.inputs["Emission Strength"].default_value = emit_strength
    m.diffuse_color = (*col, 1); m.roughness = rough; m.metallic = metal
    return m

def link(o, col):
    (col if col else bpy.context.scene.collection).objects.link(o)

def _bevel(o, width, segments=2, angle=35):
    if width <= 0: return
    bv = o.modifiers.new("Bevel", "BEVEL"); bv.width = width; bv.segments = segments
    bv.limit_method = 'ANGLE'; bv.angle_limit = R(angle); bv.harden_normals = True
    bv.miter_outer = 'MITER_ARC'

def mk(name, bm, m, col, parent=None, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.004, smooth=True, seg=2, angle=35):
    old = O.get(name)
    if old: bpy.data.objects.remove(old, do_unlink=True)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); link(o, col)
    o.parent = parent; o.location = loc; o.rotation_euler = tuple(R(a) for a in rot)
    if isinstance(m, str): m = M(m)
    me.materials.append(m)
    for p in me.polygons: p.use_smooth = smooth
    _bevel(o, bevel, seg, angle)
    return o

def bm_box(size, taper=(1, 1), shift=(0, 0), center=(0, 0, 0)):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        x, y, z = v.co.x*size[0], v.co.y*size[1], v.co.z*size[2]
        if v.co.z > 0: x *= taper[0]; y *= taper[1]; x += shift[0]; y += shift[1]
        v.co = Vector((x+center[0], y+center[1], z+center[2]))
    return bm

def box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), m="Red", parent=None, col=None, bevel=0.004, taper=(1, 1), shift=(0, 0), seg=2):
    return mk(name, bm_box(size, taper, shift), m, col, parent, loc, rot, bevel, seg=seg)

def bm_prism(pts, depth, axis='Y'):
    """Extrude a 2D polygon (list of (u,v)) by depth, centred. axis = extrusion axis; profile lies in the other two."""
    bm = bmesh.new()
    def P(u, v, w):
        if axis == 'Y': return (u, w, v)
        if axis == 'X': return (w, u, v)
        return (u, v, w)
    vs = [bm.verts.new(P(u, v, -depth/2)) for u, v in pts]
    f = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    nv = [e for e in r['geom'] if isinstance(e, bmesh.types.BMVert)]
    d = {'Y': (0, depth, 0), 'X': (depth, 0, 0), 'Z': (0, 0, depth)}[axis]
    bmesh.ops.translate(bm, vec=d, verts=nv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm

def prism(name, pts, depth, axis='Y', loc=(0, 0, 0), rot=(0, 0, 0), m="Red", parent=None, col=None, bevel=0.004, seg=2):
    return mk(name, bm_prism(pts, depth, axis), m, col, parent, loc, rot, bevel, seg=seg)

def bm_loft(stations, chamfer=0.3, n_round=0):
    """Loft along Z through stations [(z, w, d, cx, cy)], cross-section = chamfered rectangle (octagon)."""
    bm = bmesh.new(); rings = []
    for st in stations:
        z, w, d = st[0], st[1], st[2]; cx = st[3] if len(st) > 3 else 0; cy = st[4] if len(st) > 4 else 0
        hw, hd = w/2, d/2; c = chamfer*min(hw, hd)
        pts = [(hw, -hd+c), (hw, hd-c), (hw-c, hd), (-hw+c, hd), (-hw, hd-c), (-hw, -hd+c), (-hw+c, -hd), (hw-c, -hd)]
        rings.append([bm.verts.new((x+cx, y+cy, z)) for x, y in pts])
    n = 8
    for a, b in zip(rings, rings[1:]):
        for k in range(n): bm.faces.new((a[k], a[(k+1) % n], b[(k+1) % n], b[k]))
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm

def cyl(name, r, h, loc=(0, 0, 0), rot=(0, 0, 0), m="Charcoal", parent=None, col=None, seg=24, bevel=0.003, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
    return mk(name, bm, m, col, parent, loc, rot, bevel)

def sphere(name, r, loc=(0, 0, 0), m="Charcoal", parent=None, col=None, scale=(1, 1, 1), rot=(0, 0, 0), seg=32):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg//2, radius=r)
    for v in bm.verts: v.co = Vector((v.co.x*scale[0], v.co.y*scale[1], v.co.z*scale[2]))
    return mk(name, bm, m, col, parent, loc, rot, 0)

def empty(name, parent=None, loc=(0, 0, 0), rot=(0, 0, 0), size=0.03, col=None):
    e = O.get(name) or bpy.data.objects.new(name, None)
    if not e.users_collection: link(e, col)
    e.empty_display_size = size; e.parent = parent; e.location = loc; e.rotation_euler = tuple(R(a) for a in rot)
    return e

def rm(name):
    o = O.get(name)
    if o:
        for c in list(o.children): rm(c.name)
        bpy.data.objects.remove(o, do_unlink=True)

# decal strokes: thin white boxes in a frame whose -Y is the surface normal
def stroke(name, frame, x0, z0, x1, z1, w, m="White", col=None, t=0.0025):
    dx, dz = x1-x0, z1-z0; L = math.hypot(dx, dz); ang = math.degrees(math.atan2(dx, dz))
    return box(name, (w, t, L), ((x0+x1)/2, 0, (z0+z1)/2), (0, ang, 0), m, frame, col, 0)

def world_bvh(o, dg=None):
    dg = dg or bpy.context.evaluated_depsgraph_get()
    ev = o.evaluated_get(dg); me = ev.to_mesh()
    mw = o.matrix_world
    verts = [mw @ v.co for v in me.vertices]; polys = [tuple(p.vertices) for p in me.polygons]
    ev.to_mesh_clear()
    return BVHTree.FromPolygons(verts, polys)

def overlaps(objs_a, objs_b=None, skip=lambda a, b: False):
    bpy.context.view_layer.update(); dg = bpy.context.evaluated_depsgraph_get()
    T = {}
    def t(o):
        if o.name not in T: T[o.name] = world_bvh(o, dg)
        return T[o.name]
    out = []
    if objs_b is None:
        for i, a in enumerate(objs_a):
            for b in objs_a[i+1:]:
                if not skip(a, b) and t(a).overlap(t(b)): out.append((a.name, b.name))
    else:
        for a in objs_a:
            for b in objs_b:
                if a != b and not skip(a, b) and t(a).overlap(t(b)): out.append((a.name, b.name))
    return out

# --- rendering
def setup_render(engine='BLENDER_EEVEE'):
    sc = bpy.context.scene
    sc.render.engine = engine
    sc.view_settings.view_transform = 'Standard'; sc.view_settings.look = 'None'
    sc.render.film_transparent = False
    try:
        sc.eevee.use_raytracing = True; sc.eevee.taa_render_samples = 64
    except Exception as e: print(e)

def cam(name, loc, target, lens=85, col=None):
    t = O.get(name+"_Target") or bpy.data.objects.new(name+"_Target", None)
    if not t.users_collection: link(t, col)
    t.location = target
    c = O.get(name)
    if not c:
        c = bpy.data.objects.new(name, bpy.data.cameras.new(name)); link(c, col)
        k = c.constraints.new('TRACK_TO'); k.target = t; k.track_axis = 'TRACK_NEGATIVE_Z'; k.up_axis = 'UP_Y'
    c.location = loc; c.data.lens = lens; c.data.clip_start = 0.01
    return c

def snap(path, camobj, rx=1080, ry=1350, pct=100):
    sc = bpy.context.scene
    sc.camera = camobj; sc.render.resolution_x = rx; sc.render.resolution_y = ry; sc.render.resolution_percentage = pct
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path

def _load(p, h):
    im = bpy.data.images.load(p, check_existing=False); w0, h0 = im.size
    im.scale(max(1, int(w0*h/h0)), h)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, im.size[0], 4); bpy.data.images.remove(im); return a

def compare(paths, out, h=900):
    arrs = [_load(p, h) for p in paths]; gap = np.ones((h, 12, 4), np.float32)
    parts = []
    for a in arrs: parts += [a, gap]
    c = np.concatenate(parts[:-1], axis=1)
    img = bpy.data.images.new("cmp", c.shape[1], h, alpha=True)
    img.pixels = c.ravel(); img.filepath_raw = out; img.file_format = 'PNG'; img.save(); bpy.data.images.remove(img)
    return out

def viewport(loc=(0, 0, 1.0), dist=4.0, rot=(82, 0, -30), shading='MATERIAL'):
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            if area.type == 'VIEW_3D':
                sp = area.spaces.active; sp.shading.type = shading
                r3 = sp.region_3d; r3.view_location = loc; r3.view_distance = dist
                r3.view_rotation = Euler(tuple(R(a) for a in rot)).to_quaternion(); r3.view_perspective = 'PERSP'

def screenshot(path):
    win = bpy.context.window_manager.windows[0]
    area = [a for a in win.screen.areas if a.type == 'VIEW_3D'][0]
    with bpy.context.temp_override(window=win, area=area):
        bpy.ops.screen.screenshot(filepath=path)
print("ks_lib loaded")
def ui_override():
    win = bpy.context.window_manager.windows[0]
    area = [a for a in win.screen.areas if a.type == 'VIEW_3D'][0]
    reg = [r for r in area.regions if r.type == 'WINDOW'][0]
    return bpy.context.temp_override(window=win, area=area, region=reg)
