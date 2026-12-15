"""Shared build library for the 44games prop set (CAPY-7).

Conventions: metres, Z-up, prop forward is -Y (matches characters).
Every asset gets a root empty, a 'Hold'/'Grip' empty where it is carryable,
a .blend in art/blender/props/ and a .glb in game/assets/props/<name>/.
"""
import bpy, bmesh, math, os
import numpy as np
from mathutils import Vector, Matrix

CODE = "CAPY-7"
RENDERS = os.path.expanduser("~/.capy/artifacts/captain-andre/renders/" + CODE)
os.makedirs(RENDERS, exist_ok=True)

# ---------------------------------------------------------------- palette
PAL = {
    # name: (base hex, metallic, roughness, emission hex|None, emission strength, alpha|None)
    "gunmetal":   ("#3A4048", 0.52, 0.48, None, 0.0, None),
    "gunmetal_lt":("#5B636C", 0.50, 0.40, None, 0.0, None),
    "graphite":   ("#191C20", 0.60, 0.50, None, 0.0, None),
    "black":      ("#0A0B0D", 0.22, 0.40, None, 0.0, None),
    "rubber":     ("#18191B", 0.00, 0.80, None, 0.0, None),
    "steel":      ("#7F8891", 0.92, 0.34, None, 0.0, None),
    "chrome":     ("#C9D0D7", 1.00, 0.13, None, 0.0, None),
    "white":      ("#D9D7CC", 0.06, 0.48, None, 0.0, None),
    "warmwhite":  ("#E9E7DD", 0.05, 0.42, None, 0.0, None),
    "offwhite_dk":("#B4B2A7", 0.10, 0.52, None, 0.0, None),
    "orange":     ("#C0501F", 0.12, 0.48, None, 0.0, None),
    "orange_dk":  ("#A24F1C", 0.18, 0.50, None, 0.0, None),
    "amber":      ("#AE8238", 0.22, 0.50, None, 0.0, None),
    "amber_glow": ("#F0A21D", 0.05, 0.36, "#FFB63C", 1.6, None),
    "cobalt":     ("#2233C6", 0.10, 0.40, None, 0.0, None),
    "cobalt_dk":  ("#15207E", 0.22, 0.46, None, 0.0, None),
    "lime":       ("#C4D20E", 0.05, 0.44, None, 0.0, None),
    "teal":       ("#2FBE9F", 0.10, 0.36, None, 0.0, None),
    "magenta":    ("#C81E4E", 0.08, 0.38, None, 0.0, None),
    "magenta_dk": ("#8B1539", 0.12, 0.46, None, 0.0, None),
    "gold":       ("#E2A63C", 1.00, 0.20, None, 0.0, None),
    "blue_glow":  ("#1E7FE0", 0.00, 0.14, "#35B7FF", 1.7, None),
    "cyan_glow":  ("#28B6E8", 0.00, 0.12, "#46D5FF", 1.6, None),
    "green_lcd":  ("#2A5A22", 0.00, 0.28, "#63E84A", 1.7, None),
    "glass":      ("#101318", 0.55, 0.05, None, 0.0, None),
    "glass_lit":  ("#16222E", 0.30, 0.06, "#2FA8D8", 0.5, None),
    "halo":       ("#3FD2FF", 0.00, 0.30, "#3FD2FF", 1.3, 0.18),
    "rust":       ("#7C3D1C", 0.30, 0.68, None, 0.0, None),
    "hazard_y":   ("#E8C21B", 0.10, 0.46, None, 0.0, None),
    "blue_cell":  ("#2E9BFF", 0.00, 0.16, "#5CC8FF", 1.05, None),
    "amber_soft": ("#F0A21D", 0.05, 0.36, "#FFB63C", 0.55, None),
    "pink_lt":    ("#E87A9C", 0.05, 0.40, None, 0.0, None),
}
def _srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    f = lambda v: v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return tuple(f(v) for v in c)


def M(key):
    """Material for a palette key. Looked up by name each call: holding RNA
    across a read_factory_settings reset invalidates it."""
    name = "P_" + key
    m = bpy.data.materials.get(name)
    if m is not None:
        return m
    base, metal, rough, emis, es, alpha = PAL[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = alpha is None
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Base Color"].default_value = (*_srgb(base), 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emis:
        b.inputs["Emission Color"].default_value = (*_srgb(emis), 1.0)
        b.inputs["Emission Strength"].default_value = es
    if alpha is not None:
        b.inputs["Alpha"].default_value = alpha
        try:
            m.surface_render_method = 'BLENDED'
        except Exception:
            pass
    nt.links.new(b.outputs["BSDF"], out.inputs["Surface"])
    m.diffuse_color = (*_srgb(base), 1.0)
    return m


# ---------------------------------------------------------------- scene state
G = {"col": None, "env": None, "objs": [], "root": None, "asset": ""}


def _purge():
    """Empty the file without read_factory_settings: that operator invalidates
    RNA still held by the running script (ReferenceError: StructRNA removed)."""
    for coll in (bpy.data.objects, bpy.data.meshes, bpy.data.curves, bpy.data.materials,
                 bpy.data.lights, bpy.data.cameras, bpy.data.collections, bpy.data.worlds,
                 bpy.data.node_groups, bpy.data.armatures, bpy.data.fonts):
        for d in list(coll):
            try:
                coll.remove(d, do_unlink=True)
            except Exception:
                pass


def begin(asset):
    _purge()
    sc = bpy.context.scene
    sc.unit_settings.system = 'METRIC'
    sc.unit_settings.scale_length = 1.0
    G["objs"] = []
    G["asset"] = asset
    G["col"] = bpy.data.collections.new(asset)
    sc.collection.children.link(G["col"])
    G["env"] = bpy.data.collections.new("Render_Setup")
    sc.collection.children.link(G["env"])
    root = bpy.data.objects.new(asset, None)
    root.empty_display_type = 'PLAIN_AXES'
    root.empty_display_size = 0.1
    G["col"].objects.link(root)
    G["root"] = root
    return root


def marker(name, loc, size=0.05, parent=None):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'ARROWS'
    e.empty_display_size = size
    e.location = loc
    e.parent = parent if parent is not None else G["root"]
    G["col"].objects.link(e)
    return e


# ---------------------------------------------------------------- primitives
def _obj(name, bm, mats, bev=0.0, segs=2, smooth=False, ang=30.0, parent=True):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = smooth
    o = bpy.data.objects.new(name, me)
    G["col"].objects.link(o)
    if not isinstance(mats, (list, tuple)):
        mats = [mats]
    for m in mats:
        if m is not None:
            o.data.materials.append(m)
    if bev > 0:
        bv = o.modifiers.new("Bevel", 'BEVEL')
        bv.width = bev
        bv.segments = segs
        bv.limit_method = 'ANGLE'
        bv.angle_limit = math.radians(ang)
    if parent and G["root"] is not None:
        o.parent = G["root"]
    G["objs"].append(o)
    return o


def box(name, c, size, mat, bev=0.002, segs=2, rot=None, smooth=False):
    sx, sy, sz = (s * 0.5 for s in size)
    bm = bmesh.new()
    v = [bm.verts.new((x * sx, y * sy, z * sz))
         for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        bm.faces.new([v[i] for i in f])
    o = _obj(name, bm, mat, bev, segs, smooth)
    if rot is not None:
        o.rotation_euler = rot
    o.location = c
    return o


def _ax(axis, t, u, v, origin):
    ox, oy, oz = origin
    if axis == 'Y':
        return (ox + u, oy + t, oz + v)
    if axis == 'Z':
        return (ox + u, oy + v, oz + t)
    return (ox + t, oy + u, oz + v)


def lathe(name, profile, mat, segs=40, axis='Y', origin=(0, 0, 0), squash=(1.0, 1.0),
          smooth=True, phase=0.0):
    """Solid of revolution. profile = [(t, r), ...] ascending along axis; r==0 -> pole."""
    bm = bmesh.new()
    rings = []
    for t, r in profile:
        if r <= 1e-6:
            rings.append([bm.verts.new(_ax(axis, t, 0.0, 0.0, origin))])
        else:
            ring = []
            for i in range(segs):
                a = phase + 2 * math.pi * i / segs
                ring.append(bm.verts.new(_ax(axis, t, r * math.cos(a) * squash[0],
                                             r * math.sin(a) * squash[1], origin)))
            rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1:
            continue
        if len(a) == 1:
            for i in range(segs):
                bm.faces.new((a[0], b[i], b[(i + 1) % segs]))
        elif len(b) == 1:
            for i in range(segs):
                bm.faces.new((a[i], a[(i + 1) % segs], b[0]))
        else:
            for i in range(segs):
                bm.faces.new((a[i], a[(i + 1) % segs], b[(i + 1) % segs], b[i]))
    for end, ring in ((0, rings[0]), (1, rings[-1])):
        if len(ring) > 2:
            bm.faces.new(ring if end == 0 else list(reversed(ring)))
    return _obj(name, bm, mat, 0.0, 2, smooth)


def cyl(name, c, r, h, mat, axis='Z', segs=32, bev=0.0, smooth=True, r2=None):
    if r2 is None:
        p = [(-h * 0.5, r), (h * 0.5, r)]
    else:
        p = [(-h * 0.5, r), (h * 0.5, r2)]
    o = lathe(name, p, mat, segs=segs, axis=axis, origin=c, smooth=smooth)
    if bev > 0:
        bv = o.modifiers.new("Bevel", 'BEVEL')
        bv.width = bev
        bv.segments = 2
        bv.limit_method = 'ANGLE'
        bv.angle_limit = math.radians(40)
    return o


def ring(name, c, ro, ri, h, mat, axis='Z', segs=40, smooth=True):
    bm = bmesh.new()
    rings = []
    for t, r in ((-h * 0.5, ro), (h * 0.5, ro), (h * 0.5, ri), (-h * 0.5, ri)):
        ring = [bm.verts.new(_ax(axis, t, r * math.cos(2 * math.pi * i / segs),
                                 r * math.sin(2 * math.pi * i / segs), c)) for i in range(segs)]
        rings.append(ring)
    for k in range(4):
        a, b = rings[k], rings[(k + 1) % 4]
        for i in range(segs):
            bm.faces.new((a[i], a[(i + 1) % segs], b[(i + 1) % segs], b[i]))
    return _obj(name, bm, mat, 0.0, 2, smooth)


def prism(name, pts, thick, mat, axis='Y', origin=(0, 0, 0), bev=0.0015, rot=None):
    """Extrude a 2D polygon. axis is the extrusion direction; pts are in the plane
    (axis Y: u=X, v=Z | axis Z: u=X, v=Y | axis X: u=Y, v=Z)."""
    h = thick * 0.5
    bm = bmesh.new()
    a = [bm.verts.new(_ax(axis, -h, u, v, origin)) for u, v in pts]
    b = [bm.verts.new(_ax(axis, h, u, v, origin)) for u, v in pts]
    n = len(pts)
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(n):
        bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    o = _obj(name, bm, mat, bev, 2, False)
    if rot is not None:
        o.rotation_euler = rot
    return o


def text(name, body, size, pos, facing, mat, depth=0.0009, align='CENTER', space=1.0, bold=0.0, rot_z=0.0):
    cu = bpy.data.curves.new(name, 'FONT')
    cu.body = body
    cu.size = size
    cu.extrude = depth * 0.5
    cu.align_x = align
    cu.align_y = 'CENTER'
    cu.space_character = space
    if bold:
        cu.offset = bold
    ob = bpy.data.objects.new(name, cu)
    G["col"].objects.link(ob)
    ob.data.materials.append(mat)
    ob.matrix_world = Matrix.Translation(Vector(pos)) @ face_basis(facing)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob],
                                   selected_editable_objects=[ob]):
        bpy.ops.object.convert(target='MESH')
    ob.select_set(False)
    if rot_z:
        ob.data.transform(Matrix.Rotation(rot_z, 4, 'Z'))
    ob.parent = G["root"]
    G["objs"].append(ob)
    return ob


_BASIS = {
    '+Y': ((0, -1, 0), (0, 0, 1), (0, 1, 0)),
    '-Y': ((1, 0, 0), (0, 0, 1), (0, -1, 0)),
    '+X': ((0, 1, 0), (0, 0, 1), (1, 0, 0)),
    '-X': ((0, -1, 0), (0, 0, 1), (-1, 0, 0)),
    '+Z': ((1, 0, 0), (0, 1, 0), (0, 0, 1)),
    '-Z': ((-1, 0, 0), (0, 1, 0), (0, 0, -1)),
}


def face_basis(facing):
    u, v, n = _BASIS[facing]
    return Matrix((
        (u[0], v[0], n[0], 0),
        (u[1], v[1], n[1], 0),
        (u[2], v[2], n[2], 0),
        (0, 0, 0, 1)))


def fpt(facing, origin, u, v, d=0.0):
    ua, va, na = (Vector(x) for x in _BASIS[facing])
    return Vector(origin) + ua * u + va * v + na * d


def rect_on(name, facing, origin, u, v, w, h, thick, mat, bev=0.0008):
    """A flat plate on a face: origin is on the surface, u/v its in-plane offset."""
    c = fpt(facing, origin, u, v, thick * 0.5)
    na = Vector(_BASIS[facing][2])
    pts = ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2))
    if abs(na.y) > 0.5:
        pl = prism(name, pts, thick, mat, axis='Y', bev=bev)
    elif abs(na.z) > 0.5:
        pl = prism(name, pts, thick, mat, axis='Z', bev=bev)
    else:
        pl = prism(name, pts, thick, mat, axis='X', bev=bev)
    pl.location = c
    return pl


def bar_rot(name, facing, origin, u, v, w, h, ang, thick, mat, bev=0.0006):
    """Rotated flat bar in a face plane (hazard stripes, chevrons)."""
    ca, sa = math.cos(ang), math.sin(ang)
    pts = []
    for uu, vv in ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)):
        pts.append((uu * ca - vv * sa, uu * sa + vv * ca))
    na = Vector(_BASIS[facing][2])
    o = fpt(facing, origin, u, v, thick * 0.5)
    if abs(na.y) > 0.5:
        pl = prism(name, pts, thick, mat, axis='Y', bev=bev)
    elif abs(na.z) > 0.5:
        pl = prism(name, pts, thick, mat, axis='Z', bev=bev)
    else:
        pl = prism(name, pts, thick, mat, axis='X', bev=bev)
    pl.location = o
    return pl


def ring_dir(name, origin, direction, ro, ri, h, mat, segs=32):
    o = ring(name, (0, 0, 0), ro, ri, h, mat, axis='Z', segs=segs)
    o.matrix_world = Matrix.Translation(Vector(origin)) @ \
        Vector(direction).to_track_quat('Z', 'Y').to_matrix().to_4x4()
    return o


def bolt(name, origin, direction, r, h, mat):
    o = lathe(name, [(-h / 2, r), (h / 2, r)], mat, segs=6, axis='Z', smooth=False)
    o.matrix_world = Matrix.Translation(Vector(origin)) @ \
        Vector(direction).to_track_quat('Z', 'Y').to_matrix().to_4x4()
    return o


def solidify(o, t, offset=-1.0):
    m = o.modifiers.new("Sol", 'SOLIDIFY')
    m.thickness = t
    m.offset = offset
    bpy.context.view_layer.objects.active = o
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier=m.name)
    return o


def bool_cut(target, cutter):
    m = target.modifiers.new("Cut", 'BOOLEAN')
    m.operation = 'DIFFERENCE'
    m.object = cutter
    m.solver = 'EXACT'
    bpy.context.view_layer.objects.active = target
    with bpy.context.temp_override(object=target, active_object=target, selected_objects=[target]):
        bpy.ops.object.modifier_apply(modifier=m.name)
    if cutter in G["objs"]:
        G["objs"].remove(cutter)
    bpy.data.objects.remove(cutter, do_unlink=True)
    return target



def conform(o, target, axis='X', offset=0.0):
    """Project a flat plate onto a curved shell (text/markings/window lenses)."""
    m = o.modifiers.new("Conf", 'SHRINKWRAP')
    m.target = target
    m.wrap_method = 'PROJECT'
    m.use_project_x = axis == 'X'
    m.use_project_y = axis == 'Y'
    m.use_project_z = axis == 'Z'
    m.use_negative_direction = True
    m.use_positive_direction = True
    m.offset = offset
    bpy.context.view_layer.objects.active = o
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier=m.name)
    return o


def disc_poly(name, pts, mat, axis='X', origin=(0, 0, 0)):
    """Single-face flat plate (decals, window lenses) meant to be conformed."""
    bm = bmesh.new()
    vs = [bm.verts.new(_ax(axis, 0.0, u, v, origin)) for u, v in pts]
    bm.faces.new(vs)
    return _obj(name, bm, mat, 0.0, 1, False)


def ring_poly(name, outer, inner, mat, axis='X', origin=(0, 0, 0)):
    bm = bmesh.new()
    vo = [bm.verts.new(_ax(axis, 0.0, u, v, origin)) for u, v in outer]
    vi = [bm.verts.new(_ax(axis, 0.0, u, v, origin)) for u, v in inner]
    n = len(outer)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((vo[i], vo[j], vi[j], vi[i]))
    return _obj(name, bm, mat, 0.0, 1, False)


def surface_disc(name, outline, fn, mat, rings=4):
    """Curved patch built as concentric rings so it follows the shell smoothly."""
    bm = bmesh.new()
    n = len(outline)
    cx = sum(p[0] for p in outline) / n
    cy = sum(p[1] for p in outline) / n
    vc = bm.verts.new(fn(cx, cy))
    prev = None
    for k in range(1, rings + 1):
        sc = k / float(rings)
        ring = [bm.verts.new(fn(cx + (u - cx) * sc, cy + (v - cy) * sc)) for u, v in outline]
        if prev is None:
            for i in range(n):
                bm.faces.new((vc, ring[i], ring[(i + 1) % n]))
        else:
            for i in range(n):
                j = (i + 1) % n
                bm.faces.new((prev[i], ring[i], ring[j], prev[j]))
        prev = ring
    o = _obj(name, bm, mat, 0.0, 1, True)
    return o


def surface_ring(name, outline_o, outline_i, fn, mat, rings=3):
    bm = bmesh.new()
    n = len(outline_o)
    prev = [bm.verts.new(fn(u, v)) for u, v in outline_o]
    for k in range(1, rings + 1):
        sc = k / float(rings)
        cur = [bm.verts.new(fn(u + (uu - u) * sc, v + (vv - v) * sc))
               for (u, v), (uu, vv) in zip(outline_o, outline_i)]
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((prev[i], cur[i], cur[j], prev[j]))
        prev = cur
    return _obj(name, bm, mat, 0.0, 1, True)


def surface_fan(name, outline, fn, mat):
    """Curved shell patch: outline points in (s, t) mapped through fn(s, t)."""
    bm = bmesh.new()
    pts = [fn(s, t) for s, t in outline]
    c = sum(pts, Vector((0, 0, 0))) / len(pts)
    vc = bm.verts.new(c)
    vs = [bm.verts.new(p) for p in pts]
    n = len(vs)
    for i in range(n):
        bm.faces.new((vc, vs[i], vs[(i + 1) % n]))
    return _obj(name, bm, mat, 0.0, 1, False)


def surface_band(name, outline_o, outline_i, fn, mat):
    """Curved ring: two closed (s, t) loops mapped through fn."""
    bm = bmesh.new()
    vo = [bm.verts.new(fn(s, t)) for s, t in outline_o]
    vi = [bm.verts.new(fn(s, t)) for s, t in outline_i]
    n = len(vo)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((vo[i], vo[j], vi[j], vi[i]))
    return _obj(name, bm, mat, 0.0, 1, False)


def ellipse_pts(L, W, n=40):
    return [(L * 0.5 * math.cos(2 * math.pi * i / n), W * 0.5 * math.sin(2 * math.pi * i / n))
            for i in range(n)]


def stadium_pts(L, W, n=7):
    """Rounded-rectangle outline: L along u, W along v."""
    r = W * 0.5
    d = max(0.0, (L - W) * 0.5)
    pts = []
    for i in range(n + 1):
        a = -math.pi / 2 + math.pi * i / n
        pts.append((d + r * math.cos(a), r * math.sin(a)))
    for i in range(n + 1):
        a = math.pi / 2 + math.pi * i / n
        pts.append((-d + r * math.cos(a), r * math.sin(a)))
    return pts


def stadium(name, L, W, thick, mat, axis='X', origin=(0, 0, 0), bev=0.001, rot=None, n=7):
    return prism(name, stadium_pts(L, W, n), thick, mat, axis=axis, origin=origin, bev=bev, rot=rot)


def stadium_ring(name, Lo, Wo, Li, Wi, thick, mat, axis='X', origin=(0, 0, 0), rot=None, n=7):
    po, pi = stadium_pts(Lo, Wo, n), stadium_pts(Li, Wi, n)
    h = thick * 0.5
    bm = bmesh.new()
    ao = [bm.verts.new(_ax(axis, -h, u, v, origin)) for u, v in po]
    bo = [bm.verts.new(_ax(axis, h, u, v, origin)) for u, v in po]
    ai = [bm.verts.new(_ax(axis, -h, u, v, origin)) for u, v in pi]
    bi = [bm.verts.new(_ax(axis, h, u, v, origin)) for u, v in pi]
    m = len(po)
    for i in range(m):
        j = (i + 1) % m
        bm.faces.new((ao[i], ao[j], bo[j], bo[i]))
        bm.faces.new((ai[i], ai[j], bi[j], bi[i]))
        bm.faces.new((ao[i], ao[j], ai[j], ai[i]))
        bm.faces.new((bo[i], bo[j], bi[j], bi[i]))
    o = _obj(name, bm, mat, 0.0, 2, False)
    if rot is not None:
        o.rotation_euler = rot
    return o


def tube_path(name, pts, radius, mat, segs=10, caps=True):
    """Sweep a circular section along a polyline of Vectors."""
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(pts):
        p = Vector(p)
        if i == 0:
            t = (Vector(pts[1]) - p).normalized()
        elif i == len(pts) - 1:
            t = (p - Vector(pts[-2])).normalized()
        else:
            t = (Vector(pts[i + 1]) - Vector(pts[i - 1])).normalized()
        up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        u = t.cross(up).normalized()
        v = t.cross(u).normalized()
        rings.append([bm.verts.new(p + u * radius * math.cos(2 * math.pi * k / segs) +
                                  v * radius * math.sin(2 * math.pi * k / segs))
                      for k in range(segs)])
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            bm.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]))
    if caps:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return _obj(name, bm, mat, 0.0, 2, True)


# ---------------------------------------------------------------- render
def _render_mats(rgb, rough=0.5):
    key = "REN_%.2f_%.2f_%.2f_%.2f" % (rgb[0], rgb[1], rgb[2], rough)
    m = bpy.data.materials.get(key)
    if m is None:
        m = bpy.data.materials.new(key)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*rgb, 1.0)
        b.inputs["Roughness"].default_value = rough
    return m


def env_obj(o):
    for c in list(o.users_collection):
        c.objects.unlink(o)
    G["env"].objects.link(o)
    o.parent = None
    return o


def setup_render(samples=48, bg=(0.84, 0.86, 0.88), floor_z=0.0, floor=True, exposure=-0.2, glare=1.6):
    sc = bpy.context.scene
    for eng in ('BLENDER_EEVEE_NEXT', 'BLENDER_EEVEE'):
        try:
            sc.render.engine = eng
            break
        except Exception:
            continue
    for attr, val in (("taa_render_samples", samples), ("use_raytracing", True),
                      ("use_shadows", True), ("use_gtao", True)):
        try:
            setattr(sc.eevee, attr, val)
        except Exception:
            pass
    try:
        sc.view_settings.view_transform = 'Standard'
        sc.view_settings.look = 'None'
    except Exception:
        pass
    sc.view_settings.exposure = exposure
    sc.render.film_transparent = False
    w = bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    nt, nl = w.node_tree.nodes, w.node_tree.links
    nt.clear()
    wo = nt.new("ShaderNodeOutputWorld")
    mix = nt.new("ShaderNodeMixShader")
    lp = nt.new("ShaderNodeLightPath")
    bc = nt.new("ShaderNodeBackground")
    bc.inputs["Color"].default_value = (*bg, 1.0)
    bc.inputs["Strength"].default_value = 1.0
    be = nt.new("ShaderNodeBackground")
    be.inputs["Color"].default_value = (0.62, 0.66, 0.72, 1.0)
    be.inputs["Strength"].default_value = 0.9
    nl.new(lp.outputs["Is Camera Ray"], mix.inputs["Fac"])
    nl.new(be.outputs["Background"], mix.inputs[1])
    nl.new(bc.outputs["Background"], mix.inputs[2])
    nl.new(mix.outputs["Shader"], wo.inputs["Surface"])
    if glare:
        try:
            sc.use_nodes = True
            nt2 = sc.node_tree
            nt2.nodes.clear()
            rl = nt2.nodes.new("CompositorNodeRLayers")
            gl = nt2.nodes.new("CompositorNodeGlare")
            gl.glare_type = 'FOG_GLOW'
            gl.quality = 'HIGH'
            gl.threshold = glare
            gl.size = 7
            cp = nt2.nodes.new("CompositorNodeComposite")
            nt2.links.new(rl.outputs["Image"], gl.inputs["Image"])
            nt2.links.new(gl.outputs["Image"], cp.inputs["Image"])
        except Exception as ex:
            print("glare skipped:", ex)
    if floor:
        f = box("RenderFloor", (0, 0, floor_z - 0.05), (80, 80, 0.1),
                _render_mats(tuple(c * 0.55 for c in bg), 0.75), 0.0)
        G["objs"].pop()
        env_obj(f)
    return sc


def lights(center=(0, 0, 0), scale=1.0):
    def area(nm, loc, tgt, e, sz, c_=(1, 1, 1)):
        ld = bpy.data.lights.new(nm, 'AREA')
        ld.energy = e
        ld.size = sz
        ld.color = c_
        lo = bpy.data.objects.new(nm, ld)
        lo.location = loc
        lo.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        G["env"].objects.link(lo)
        return lo
    c = Vector(center)
    s = scale
    area("Key", c + Vector((2.4, -2.8, 2.6)) * s, c, 170 * s * s, 2.4 * s, (1.0, 0.98, 0.94))
    area("Fill", c + Vector((-3.2, -1.8, 1.0)) * s, c, 70 * s * s, 3.2 * s, (0.84, 0.90, 1.0))
    area("Rim", c + Vector((-0.8, 3.4, 2.4)) * s, c, 120 * s * s, 2.2 * s, (0.92, 0.96, 1.0))
    area("Under", c + Vector((0.4, -0.8, -1.6)) * s, c, 26 * s * s, 2.0 * s, (0.86, 0.88, 0.92))


def scale_figure(height=1.78, loc=(0, 0, 0), mat=None):
    """Neutral 1.78 m human silhouette for scale reference in renders only."""
    mm = mat if mat is not None else _render_mats((0.12, 0.125, 0.135), 0.62)
    h = height
    parts = [
        ((0, 0, 0.86), (0.34, 0.20, 0.60)),
        ((0, 0, 1.47), (0.20, 0.20, 0.24)),
        ((0, 0, 1.24), (0.14, 0.14, 0.12)),
        ((-0.22, 0, 0.98), (0.11, 0.13, 0.58)),
        ((0.22, 0, 0.98), (0.11, 0.13, 0.58)),
        ((-0.10, 0, 0.30), (0.15, 0.16, 0.58)),
        ((0.10, 0, 0.30), (0.15, 0.16, 0.58)),
        ((-0.10, 0.03, 0.03), (0.13, 0.26, 0.07)),
        ((0.10, 0.03, 0.03), (0.13, 0.26, 0.07)),
    ]
    out = []
    for i, (c, s) in enumerate(parts):
        o = box("ScaleRef_%d" % i,
                (loc[0] + c[0] * h / 1.78, loc[1] + c[1] * h / 1.78, loc[2] + c[2] * h / 1.78),
                (s[0] * h / 1.78, s[1] * h / 1.78, s[2] * h / 1.78), mm, 0.012)
        G["objs"].pop()
        env_obj(o)
        out.append(o)
    return out


def camera():
    cd = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cd)
    G["env"].objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def shot(fn, loc, tgt, lens=60, ortho=None, res=(1100, 1100), hide=None, samples=None):
    sc = bpy.context.scene
    cam = sc.camera
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'
    if samples:
        try:
            sc.eevee.taa_render_samples = samples
        except Exception:
            pass
    cam.location = loc
    cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    cam.data.type = 'ORTHO' if ortho else 'PERSP'
    if ortho:
        cam.data.ortho_scale = ortho
    else:
        cam.data.lens = lens
    for o in (hide or []):
        o.hide_render = True
    sc.render.filepath = os.path.join(RENDERS, fn)
    bpy.ops.render.render(write_still=True)
    for o in (hide or []):
        o.hide_render = False
    print("rendered", fn)
    return os.path.join(RENDERS, fn)


# ---------------------------------------------------------------- output
def _root_dir():
    d = os.path.dirname(os.path.abspath(G["_script"]))
    for _ in range(6):
        if os.path.isdir(os.path.join(d, "game")) and os.path.isdir(os.path.join(d, "art")):
            return d
        d = os.path.dirname(d)
    return d


def export_glb(relpath, extra=()):
    path = os.path.join(_root_dir(), relpath)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    sel = [o for o in G["objs"] if o.name in bpy.data.objects] + [G["root"]]
    for e in extra:
        sel.append(e)
    for o in sel:
        o.select_set(True)
    bpy.context.view_layer.objects.active = sel[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_yup=True, export_apply=True, export_texcoords=True,
                              export_normals=True, export_materials='EXPORT',
                              export_extras=True)
    print("GLB", path, os.path.getsize(path))
    return path


def save_blend(relpath):
    path = os.path.join(_root_dir(), relpath)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=path)
    if os.path.exists(path + "1"):
        os.remove(path + "1")
    print("BLEND", path)
    return path


def stats():
    dg = bpy.context.evaluated_depsgraph_get()
    tris = 0
    for o in G["objs"]:
        if o.type == 'MESH':
            me = o.evaluated_get(dg).to_mesh()
            me.calc_loop_triangles()
            tris += len(me.loop_triangles)
            o.evaluated_get(dg).to_mesh_clear()
    print("TRIS", tris, "OBJS", len(G["objs"]))
    return tris


# ---------------------------------------------------------------- side-by-side
def _load_rgba(path):
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(img)
    return px[::-1]


def _resize(px, w, h):
    sh, sw = px.shape[:2]
    yi = (np.arange(h) * (sh / h)).astype(np.int32).clip(0, sh - 1)
    xi = (np.arange(w) * (sw / w)).astype(np.int32).clip(0, sw - 1)
    return px[yi][:, xi]


def sbs(ref_path, render_path, out_name):
    a = _load_rgba(ref_path)
    b = _load_rgba(render_path)
    H = 820

    def fit(p):
        s = H / p.shape[0]
        return _resize(p, max(1, int(p.shape[1] * s)), H)
    a, b = fit(a), fit(b)
    gap = np.zeros((H, 14, 4), dtype=np.float32)
    gap[..., 3] = 1.0
    gap[..., :3] = 0.05
    out = np.concatenate([a, gap, b], axis=1)
    oh, ow = out.shape[:2]
    img = bpy.data.images.new("sbs", ow, oh, alpha=True, float_buffer=True)
    img.pixels = out[::-1].ravel().tolist()
    img.file_format = 'PNG'
    p = os.path.join(RENDERS, out_name)
    img.filepath_raw = p
    img.save()
    bpy.data.images.remove(img)
    print("SBS", p)
    return p
