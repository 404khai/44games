# Weapon build helpers (Blender, metres, muzzle along -Y, +Z up, gun's left side = +X).
import bpy, bmesh, math, os
from mathutils import Vector, Matrix
exec(compile(open(os.path.realpath(os.path.expanduser("~/.capy/work/ksg")) + "/art/scripts/killshot/ks_lib.py").read(), "ks_lib.py", "exec"), globals())
FONT_DIN = "/System/Library/Fonts/Supplemental/DIN Condensed Bold.ttf"
FONT_DINA = "/System/Library/Fonts/Supplemental/DIN Alternate Bold.ttf"
FONT_MONO = "/System/Library/Fonts/Supplemental/Andale Mono.ttf"
def font(path):
    for f in bpy.data.fonts:
        if f.filepath == path: return f
    return bpy.data.fonts.load(path)
def new_file(name):
    global O
    bpy.ops.wm.read_homefile(use_empty=True)
    O = bpy.data.objects; globals()["O"] = O
    sc = bpy.context.scene; sc.name = name
    sc.unit_settings.system = 'METRIC'; sc.unit_settings.scale_length = 1.0
    return sc
def coll(name, parent=None):
    c = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    if c.name not in [x.name for x in (parent or bpy.context.scene.collection).children]:
        (parent or bpy.context.scene.collection).children.link(c)
    return c
def wbox(name, x, y, z, m, col, bevel=0.0012, taper=None, seg=2, parent=None):
    """Axis-aligned box from ranges x=(x0,x1), y=(y0,y1), z=(z0,z1)."""
    size = (x[1]-x[0], y[1]-y[0], z[1]-z[0]); c = ((x[0]+x[1])/2, (y[0]+y[1])/2, (z[0]+z[1])/2)
    o = box(name, size, c, (0, 0, 0), m, parent, col, bevel, seg=seg)
    return o
def side_prism(name, pts_yz, x, m, col, bevel=0.0012, seg=2):
    """Polygon in the YZ plane (side profile), extruded across x=(x0,x1)."""
    o = prism(name, pts_yz, x[1]-x[0], 'X', ((x[0]+x[1])/2, 0, 0), (0, 0, 0), m, None, col, bevel, seg=seg)
    return o
def top_prism(name, pts_xy, z, m, col, bevel=0.0012):
    o = prism(name, pts_xy, z[1]-z[0], 'Z', (0, 0, (z[0]+z[1])/2), (0, 0, 0), m, None, col, bevel)
    return o
FACES = {  # normal -> (u axis along the reading direction, v up)
    "+X": (Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))),
    "-X": (Vector((-1, 0, 0)), Vector((0, -1, 0)), Vector((0, 0, 1))),
    "+Z": (Vector((0, 0, 1)), Vector((0, 1, 0)), Vector((-1, 0, 0))),
    "-Y": (Vector((0, -1, 0)), Vector((1, 0, 0)), Vector((0, 0, 1))),
    "+Y": (Vector((0, 1, 0)), Vector((-1, 0, 0)), Vector((0, 0, 1))),
}
def frame(face, center, rot_deg=0.0):
    n, u, v = FACES[face]
    if rot_deg:
        q = Matrix.Rotation(math.radians(rot_deg), 3, n); u = q @ u; v = q @ v
    M3 = Matrix((u, v, n)).transposed()
    return Matrix.Translation(Vector(center)) @ M3.to_4x4(), n
def text_decal(name, body, face, center, size, m="Decal_Black", col=None, fnt=FONT_DIN, rot=0.0, align='CENTER', lift=0.0004, spacing=1.0):
    cu = bpy.data.curves.new(name, 'FONT'); cu.body = body; cu.size = size; cu.font = font(fnt)
    cu.align_x = align; cu.align_y = "CENTER"; cu.extrude = 0.00015; cu.space_character = spacing; cu.resolution_u = 3
    o = bpy.data.objects.new(name + "_tmp", cu); bpy.context.scene.collection.objects.link(o)
    mw, n = frame(face, center, rot); o.matrix_world = Matrix.Translation(n*lift) @ mw
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.transform(o.matrix_world); bpy.data.objects.remove(o); bpy.data.curves.remove(cu)
    me.materials.clear(); me.materials.append(M(m))
    ob = bpy.data.objects.new(name, me); link(ob, col); return ob
def flat_decal(name, rects, face, center, m="Decal_Black", col=None, rot=0.0, lift=0.0004, t=0.0003):
    """rects: list of (u0, v0, u1, v1) in the face frame around center; merged into one thin mesh."""
    mw, n = frame(face, center, rot); bm = bmesh.new()
    for (u0, v0, u1, v1) in rects:
        t_ = bmesh.new(); bmesh.ops.create_cube(t_, size=1.0)
        bmesh.ops.scale(t_, vec=(u1-u0, v1-v0, t), verts=t_.verts)
        bmesh.ops.translate(t_, vec=((u0+u1)/2, (v0+v1)/2, t/2), verts=t_.verts)
        me_ = bpy.data.meshes.new("t"); t_.to_mesh(me_); t_.free(); bm.from_mesh(me_); bpy.data.meshes.remove(me_)
    bm.transform(Matrix.Translation(n*lift) @ mw)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(M(m))
    for p in me.polygons: p.use_smooth = False
    o = bpy.data.objects.new(name, me); link(o, col); return o
def line_rects(points, w):
    """Polyline in face coords -> thin rects (axis-aligned segments only)."""
    out = []
    for (a, b) in zip(points, points[1:]):
        if abs(a[0]-b[0]) < 1e-6: out.append((a[0]-w/2, min(a[1], b[1])-w/2, a[0]+w/2, max(a[1], b[1])+w/2))
        else: out.append((min(a[0], b[0])-w/2, a[1]-w/2, max(a[0], b[0])+w/2, a[1]+w/2))
    return out
def stroke_mesh(name, segs, w, face, center, m="Decal_Black", col=None, lift=0.0004, t=0.0003, rot=0.0):
    """Arbitrary-angle line segments [(u0,v0,u1,v1)] in a face frame."""
    mw, n = frame(face, center, rot); bm = bmesh.new()
    for (u0, v0, u1, v1) in segs:
        d = Vector((u1-u0, v1-v0)); L = d.length; a = math.atan2(d.y, d.x)
        t_ = bmesh.new(); bmesh.ops.create_cube(t_, size=1.0)
        bmesh.ops.scale(t_, vec=(L+w, w, t), verts=t_.verts)
        bmesh.ops.rotate(t_, verts=t_.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(a, 3, 'Z'))
        bmesh.ops.translate(t_, vec=((u0+u1)/2, (v0+v1)/2, t/2), verts=t_.verts)
        me_ = bpy.data.meshes.new("t"); t_.to_mesh(me_); t_.free(); bm.from_mesh(me_); bpy.data.meshes.remove(me_)
    bm.transform(Matrix.Translation(n*lift) @ mw)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(M(m))
    for p in me.polygons: p.use_smooth = False
    o = bpy.data.objects.new(name, me); link(o, col); return o
def ring_mesh(name, r, w, face, center, m="Decal_Black", col=None, seg=24, lift=0.0004, t=0.0003):
    mw, n = frame(face, center); bm = bmesh.new()
    vs = []
    for i in range(seg):
        a = 2*math.pi*i/seg; c, s = math.cos(a), math.sin(a)
        vs.append([bm.verts.new(((r+w/2)*c, (r+w/2)*s, z)) for z in (0, t)] + [bm.verts.new(((r-w/2)*c, (r-w/2)*s, z)) for z in (0, t)])
    for i in range(seg):
        A, B = vs[i], vs[(i+1) % seg]
        bm.faces.new((A[1], B[1], B[3], A[3])); bm.faces.new((A[0], A[2], B[2], B[0]))
        bm.faces.new((A[0], B[0], B[1], A[1])); bm.faces.new((A[2], A[3], B[3], B[2]))
    bm.transform(Matrix.Translation(n*lift) @ mw)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(M(m))
    o = bpy.data.objects.new(name, me); link(o, col); return o
def disc_mesh(name, r, face, center, m, col=None, seg=24, lift=0.0004, t=0.0004):
    mw, n = frame(face, center); bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=t)
    bmesh.ops.translate(bm, vec=(0, 0, t/2), verts=bm.verts)
    bm.transform(Matrix.Translation(n*lift) @ mw)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(M(m))
    o = bpy.data.objects.new(name, me); link(o, col); return o
def join(name, objs):
    """Join a list of objects into the first one (applies modifiers)."""
    dg = bpy.context.evaluated_depsgraph_get(); bm = bmesh.new(); mats = []
    for o in objs:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); me.transform(o.matrix_world)
        remap = []
        for m in me.materials:
            if m not in mats: mats.append(m)
            remap.append(mats.index(m))
        for p in me.polygons: p.material_index = remap[p.material_index] if remap else 0
        bm.from_mesh(me); bpy.data.meshes.remove(me)
    col = objs[0].users_collection[0]
    for o in objs: bpy.data.objects.remove(o, do_unlink=True)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for m in mats: me.materials.append(m)
    o = bpy.data.objects.new(name, me); col.objects.link(o); return o
def weapon_materials():
    pbr("Polymer_LightGray", "a7afb5", 0.6)
    pbr("Polymer_Charcoal", "232427", 0.5)
    pbr("Polymer_Black", "121214", 0.45)
    pbr("Metal_Black", "17181a", 0.35, 0.85)
    pbr("Accent_Orange", "ff4d17", 0.45)
    pbr("Accent_Green", "a6f01c", 0.4)
    pbr("Accent_White", "ececea", 0.5)
    pbr("Tape_Gray", "8e9399", 0.6)
    pbr("Glass_Screen", "dfe6ea", 0.15, 0, 0, "dfe6ea", 0.6)
    pbr("Emitter_Blue", "2a2fe8", 0.3, 0, 0, "3b44ff", 2.5)
    pbr("Decal_Black", "141416", 0.55)
    pbr("Decal_White", "f2f2f0", 0.5)
    pbr("Decal_Orange", "ff4d17", 0.5)
    pbr("Decal_Gray", "6b7076", 0.55)
print("wp_lib loaded")
def uv_box(o, scale=1.0):
    """Box-projected UVs from vertex positions (per face, by dominant normal axis)."""
    me = o.data
    if not me.uv_layers: me.uv_layers.new(name="UVMap")
    uv = me.uv_layers.active.data
    for p in me.polygons:
        n = p.normal; ax = max(range(3), key=lambda i: abs(n[i]))
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            u, v = [(co[1], co[2]), (co[0], co[2]), (co[0], co[1])][ax]
            uv[li].uv = (u*scale, v*scale)
def speckle_material(name, size=256, seed=7):
    """Charcoal foam with light speckles (image texture so it survives glTF export)."""
    import numpy as np
    m = bpy.data.materials.get(name)
    if m: return m
    rng = np.random.default_rng(seed)
    base = np.full((size, size), 0.035, np.float32)
    n = rng.random((size, size)); base[n > 0.93] = 0.16; base[n > 0.985] = 0.32
    img = bpy.data.images.new(name + "_Albedo", size, size, alpha=False)
    px = np.ones((size, size, 4), np.float32); px[..., 0] = base; px[..., 1] = base; px[..., 2] = base*1.05
    img.pixels = px.ravel(); img.pack()
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img; t.interpolation = 'Closest'
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = 0.85
    m.diffuse_color = (0.04, 0.04, 0.045, 1)
    return m
def ring_rounded(name, face, center, L, H, w, m, col=None, seg=10, lift=0.0004, t=0.0003):
    """Rounded-rectangle outline (stadium) of length L, height H, stroke w, in a face frame."""
    r = H/2; pts = []
    for i in range(seg+1):
        a = math.pi/2 + math.pi*i/seg; pts.append((-L/2 + r + r*math.cos(a), r*math.sin(a)))
    for i in range(seg+1):
        a = -math.pi/2 + math.pi*i/seg; pts.append((L/2 - r + r*math.cos(a), r*math.sin(a)))
    segs = [(pts[i][0], pts[i][1], pts[(i+1) % len(pts)][0], pts[(i+1) % len(pts)][1]) for i in range(len(pts))]
    return stroke_mesh(name, segs, w, face, center, m, col, lift, t)
def chevrons(name, face, center, h, n, w, gap, direction, m, col=None):
    segs = []
    for k in range(n):
        x0 = k*gap*direction
        segs += [(x0, h/2, x0 + direction*h/2, 0), (x0 + direction*h/2, 0, x0, -h/2)]
    return stroke_mesh(name, segs, w, face, center, m, col)
