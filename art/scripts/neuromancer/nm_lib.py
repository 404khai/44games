"""NEUROMANCER shared library: palette, rig, print decals and device primitives.

Built on the WARDEN kit (art/scripts/enemies/en_lib.py) so the third runner shares
the cast's construction language and its SkeletonProfileHumanoid bone contract:

  * hard-surface shells pushed into a dark frame, joint cups flared on the child bone
    so every pivot stays closed, rigid 100 % binding, one bone per part
  * flat colour blocks that change at panel seams, prints as opaque quads off one atlas
  * real scale, metres, Z up, facing -Y, feet at z = 0, T-pose rest

The Neuromancer adds two non-deform gameplay bones on top of the shared skeleton:
`Deck_Dock` (a socket on the left forearm the cyberdeck clamps into) and `Deck_Deploy`
(the projected station in front of the chest the deck flies to when deployed), plus
`LeftHand_Grip` / `RightHand_Grip` for weapon-style BoneAttachment3D grips and
`Tablet_Holster` on the right hip.
"""
import bpy
import bmesh
import json
import math
import os
import sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
TEX = os.path.join(REPO, "art", "textures", "neuromancer")
sys.path.insert(0, os.path.join(REPO, "art", "scripts", "enemies"))
import en_lib as L  # noqa: E402  (generic primitives + skeleton contract)

R = math.radians
O = bpy.data.objects
mk, box, cyl, ball, loft, loft_pts = L.mk, L.box, L.cyl, L.ball, L.loft, L.loft_pts
srgb = L.srgb

# ------------------------------------------------------------------ palette ---
# Deep violet is the Neuromancer's own accent (style guide §2.2 `violet`); the
# Wardens keep orange, the officer magenta, Killshot crimson, Sentinel cobalt.
PALETTE = {
    # --- runner shell (sampled from references/neuromancer.jpeg) ---------
    "NM_Plate":    dict(hexc="#26392B", rough=0.40),   # main dark green paint
    "NM_PlateD":   dict(hexc="#121A14", rough=0.48),   # deep green, shadow panels
    "NM_PlateL":   dict(hexc="#33503B", rough=0.38),   # raised / lit green
    "NM_Sage":     dict(hexc="#97A392", rough=0.42),   # pale green-grey glyph plates
    "NM_SageD":    dict(hexc="#6E7C6C", rough=0.46),
    "NM_Grey":     dict(hexc="#AEB9BE", rough=0.40),   # boot / instep cream-grey
    "NM_GreyD":    dict(hexc="#98A4AA", rough=0.44),
    "NM_Lime":     dict(hexc="#CDD63C", rough=0.38),   # faction chartreuse: the pack
    "NM_LimeL":    dict(hexc="#DFE456", rough=0.36),
    "NM_LimeD":    dict(hexc="#A8B22E", rough=0.44),   # olive-chartreuse shoulder pads
    "NM_Khaki":    dict(hexc="#6B7A5C", rough=0.44),   # helmet crown
    "NM_Mesh":     dict(hexc="#1A2620", rough=0.70),   # under-suit weave
    "NM_MeshD":    dict(hexc="#101812", rough=0.78),
    "NM_Ink":      dict(hexc="#090C0A", rough=0.46),   # black joints, visor well
    "NM_Frame":    dict(hexc="#14181A", rough=0.24, coat=0.55),
    "NM_Metal":    dict(hexc="#8E9499", rough=0.28, metal=1.0),
    "NM_Gold":     dict(hexc="#B98B4A", rough=0.26, metal=1.0),   # brass port
    "NM_BladeSteel": dict(hexc="#CDD3D8", rough=0.20, metal=0.92),  # dagger blade
    "NM_Rubber":   dict(hexc="#101113", rough=0.86),
    "NM_Hazard":   dict(hexc="#E8C93C", rough=0.42),
    "NM_White":    dict(hexc="#E6E8E3", rough=0.42),
    "NM_RedGlow":  dict(hexc="#DC3F3A", rough=0.22, emit="#FF3A2E", emit_strength=5.0),
    "NM_RedCable": dict(hexc="#8E2222", rough=0.38, emit="#7A1A16", emit_strength=0.25),
    "NM_GreenGlow": dict(hexc="#7BD64A", rough=0.26, emit="#7BD64A", emit_strength=2.6),
    "NM_Amber":    dict(hexc="#F2B33D", rough=0.30, emit="#FFB43C", emit_strength=3.0),
    # --- cyberdeck / tablet (brief-written spec) -------------------------
    "NM_Deck_Shell": dict(hexc="#1B1E22", rough=0.50),
    "NM_Deck_Side":  dict(hexc="#282D33", rough=0.44),
    "NM_Deck_Rubber": dict(hexc="#0E0F11", rough=0.88),
    "NM_Deck_Brass": dict(hexc="#B98B4A", rough=0.34, metal=1.0),
    "NM_Cyan":     dict(hexc="#22E0D6", rough=0.30, emit="#22E0D6", emit_strength=2.8),
    "NM_Orange":   dict(hexc="#FF6A1A", rough=0.44),
    "NM_Rib_Red":    dict(hexc="#E23A2E", rough=0.42),
    "NM_Rib_Orange": dict(hexc="#FF6A1A", rough=0.42),
    "NM_Rib_Amber":  dict(hexc="#F2B33D", rough=0.42),
    "NM_Rib_Cyan":   dict(hexc="#22E0D6", rough=0.42),
    "NM_Rib_Violet": dict(hexc="#7A2CFF", rough=0.42),
    "NM_Rib_Green":  dict(hexc="#7BD64A", rough=0.42),
    "NM_Rib_White":  dict(hexc="#D9DCD6", rough=0.42),
}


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


def _img(path):
    if path in _IMG_CACHE and _IMG_CACHE[path].name in bpy.data.images:
        return _IMG_CACHE[path]
    img = bpy.data.images.load(path, check_existing=True)
    img.pack()
    _IMG_CACHE[path] = img
    return img


def print_material(name, stem, strength=2.4, rough=0.44, metallic=0.0):
    """Atlas material: albedo + emissive pass from <stem>_glow.png."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = _img(os.path.join(TEX, stem + ".png"))
    t.interpolation = 'Closest'
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    g = nt.nodes.new("ShaderNodeTexImage")
    g.image = _img(os.path.join(TEX, stem + "_glow.png"))
    g.interpolation = 'Closest'
    nt.links.new(g.outputs["Color"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = strength
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metallic
    nt.links.new(b.outputs["BSDF"], out.inputs["Surface"])
    m.diffuse_color = (0.6, 0.6, 0.6, 1)
    return m


def glow_only_material(name, stem, strength=4.0, rough=0.18):
    """Black base with the atlas glow pass as pure emission (face glyph, LEDs)."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Base Color"].default_value = (0.004, 0.004, 0.005, 1)
    b.inputs["Roughness"].default_value = rough
    g = nt.nodes.new("ShaderNodeTexImage")
    g.image = _img(os.path.join(TEX, stem + "_glow.png"))
    g.interpolation = 'Closest'
    nt.links.new(g.outputs["Color"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = strength
    nt.links.new(b.outputs["BSDF"], out.inputs["Surface"])
    return m


def print_materials():
    print_material("NM_Print", "nm_prints", 2.2, rough=0.46)
    glow_only_material("NM_Face", "nm_prints", 2.2, 0.16)
    # one family atlas drives every screen on the deck and the tablet
    print_material("NM_Deck_Print", "nm_deck", 3.0, rough=0.22)
    print_material("NM_Tablet_Print", "nm_deck", 3.0, rough=0.22)


def all_materials():
    palette()
    print_materials()


# ------------------------------------------------------------------- prints ---
_IMG_CACHE = {}
_RECTS = {}


def rects(stem):
    if stem not in _RECTS:
        _RECTS[stem] = json.load(open(os.path.join(TEX, stem + "_rects.json")))
    return _RECTS[stem]


def print_quad(name, bone, rect, center, size, facing='front', tilt=0.0,
               off=0.0022, stem="nm_prints", mat=None):
    """Opaque printed quad (single face). facing: front(-Y) back(+Y) left(+X)
    right(-X) up(+Z) down(-Z) or a Vector normal."""
    u0, v0, u1, v1 = rects(stem)[rect]
    m = bpy.data.materials[mat or {"nm_prints": "NM_Print",
                                   "nm_deck": "NM_Deck_Print",
                                   "nm_tablet": "NM_Tablet_Print"}[stem]]
    w, h = size
    c = Vector(center)
    if isinstance(facing, Vector):
        n = facing.normalized()
    else:
        n = {'front': Vector((0, -1, 0)), 'back': Vector((0, 1, 0)),
             'left': Vector((1, 0, 0)), 'right': Vector((-1, 0, 0)),
             'up': Vector((0, 0, 1)), 'down': Vector((0, 0, -1))}[facing]
    uax = {'front': Vector((1, 0, 0)), 'back': Vector((-1, 0, 0)),
           'left': Vector((0, 1, 0)), 'right': Vector((0, -1, 0)),
           'up': Vector((1, 0, 0)), 'down': Vector((1, 0, 0))}.get(facing)
    if uax is None:
        uax = n.cross(Vector((0, 0, 1)))
        if uax.length < 1e-4:
            uax = Vector((1, 0, 0))
        uax.normalize()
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
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(m)
    o["bone"] = bone
    return o


def print_quad_n(name, bone, rect, center, size, normal=(0, -1, 0), u_axis=None,
                 up=(0, 0, 1), off=0.0022, stem="nm_prints", mat=None):
    """Opaque printed quad on any plane: normal + optional explicit text-right.

    Text never mirrors: `u` (text right) is derived from world up unless given, so
    the same panel reads correctly on both sides of the body."""
    u0, v0, u1, v1 = rects(stem)[rect]
    m = bpy.data.materials[mat or {"nm_prints": "NM_Print",
                                   "nm_deck": "NM_Deck_Print",
                                   "nm_tablet": "NM_Tablet_Print"}[stem]]
    w, h = size
    n = Vector(normal).normalized()
    if u_axis is None:
        v = Vector(up) - n * Vector(up).dot(n)
        if v.length < 1e-5:
            v = Vector((0, 1, 0)) - n * Vector((0, 1, 0)).dot(n)
        v.normalize()
        u = v.cross(n).normalized()
    else:
        u = Vector(u_axis) - n * Vector(u_axis).dot(n)
        u.normalize()
        v = n.cross(u).normalized()
    c = Vector(center) + n * off
    bm = bmesh.new()
    vs = [bm.verts.new(c - u * (w / 2) - v * (h / 2)),
          bm.verts.new(c + u * (w / 2) - v * (h / 2)),
          bm.verts.new(c + u * (w / 2) + v * (h / 2)),
          bm.verts.new(c - u * (w / 2) + v * (h / 2))]
    f = bm.faces.new(vs)
    uv = bm.loops.layers.uv.new("UVMap")
    for loop, uvv in zip(f.loops, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]):
        loop[uv].uv = uvv
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(m)
    o["bone"] = bone
    return o


def hazard_strips(name, bone, center, length, height, facing='front', n=5, mats=None):
    """Modelled hazard band: n alternating blocks, painted, not printed."""
    nx = {'front': Vector((0, -1, 0)), 'back': Vector((0, 1, 0)),
          'left': Vector((1, 0, 0)), 'right': Vector((-1, 0, 0)),
          'up': Vector((0, 0, 1))}[facing]
    uax = {'front': Vector((1, 0, 0)), 'back': Vector((-1, 0, 0)),
           'left': Vector((0, 1, 0)), 'right': Vector((0, -1, 0)),
           'up': Vector((1, 0, 0))}[facing]
    c = Vector(center)
    seg = length / n
    out = []
    for i in range(n):
        mat = (mats or ("NM_Lime", "NM_Ink"))[i % 2]
        p = c + uax * (-length / 2 + seg * (i + 0.5)) + nx * 0.0016
        out.append(box("%s_%d" % (name, i), mat, bone, tuple(p),
                       (seg * 0.98, 0.003, height), (0, 0, 0), bevel=0.0, seg=1))
    return out


# ---------------------------------------------------------------------- rig ---
JOINTS = L.JOINTS
SCALE = 1.0

# gameplay sockets, in rest-space metres (Blender coords)
DOCK_POS = (0.640, 0.0, 1.600)       # left forearm, outside of the arm, above
DEPLOY_POS = (0.0, -0.300, 1.330)    # projected station in front of the chest
HOLSTER_POS = (-0.185, 0.055, 0.905)  # right hip, rear


def build_rig(s=SCALE):
    rig = L.build_rig("neuromancer", s)
    rig.name = "NM_Rig"
    rig.data.name = "NM_Armature"
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    eb = rig.data.edit_bones
    # deck clamp socket on the outside of the left forearm
    b = eb.new("Deck_Dock")
    b.head = Vector(DOCK_POS) * s
    b.tail = b.head + Vector((0, 0, 0.06)) * s
    b.parent = eb["LeftLowerArm"]
    b.use_deform = False
    # where a deployed deck flies to (chest height, in front, tilted up)
    b = eb.new("Deck_Deploy")
    b.head = Vector(DEPLOY_POS) * s
    b.tail = b.head + Vector((0, -0.06, 0)) * s
    b.parent = eb["UpperChest"]
    b.use_deform = False
    # hip holster for the tablet
    b = eb.new("Tablet_Holster")
    b.head = Vector(HOLSTER_POS) * s
    b.tail = b.head + Vector((0, 0.05, 0)) * s
    b.parent = eb["Hips"]
    b.use_deform = False
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig


# --------------------------------------------------------------- device kit ---
def hex_grille(name, mat, bone, center, w, d, cell=0.0075, thick=0.0022, axis='Z',
               origin=None, parent_col=None):
    """Honeycomb gold mesh: a bed of hexagonal cells with gold walls.

    Built in a local frame (u,v) on the plane whose normal is `axis`, extruded by
    `thick`. `origin` shifts the whole grille (device-local builds)."""
    bm = bmesh.new()
    du, dv = (w / (cell * 1.74), d / (cell * 1.5))
    cols, rows = max(1, int(du)), max(1, int(dv))
    r_out = cell / math.sqrt(3)
    r_in = r_out * 0.72

    def ring(cx, cy, r, z):
        pts = []
        for i in range(6):
            a = R(60 * i + 30)
            pts.append(Vector((cx + math.cos(a) * r, cy + math.sin(a) * r, z)))
        return pts

    for j in range(rows):
        for i in range(cols):
            cx = (i - (cols - 1) / 2) * cell * 1.74
            cy = (j - (rows - 1) / 2) * cell * 1.5
            if j % 2:
                cx += cell * 0.87
            ro = ring(cx, cy, r_out, 0.0)
            ri = ring(cx, cy, r_in, 0.0)
            rot = ring(cx, cy, r_out, thick)
            vdo = [bm.verts.new(p) for p in ro]
            vdi = [bm.verts.new(p) for p in ri]
            vdt = [bm.verts.new(p) for p in rot]
            for k in range(6):
                k2 = (k + 1) % 6
                bm.faces.new((vdo[k], vdo[k2], vdi[k2], vdi[k]))
                bm.faces.new((vdo[k], vdt[k], vdt[k2], vdo[k2]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = mk(name, bm, mat, bone, 0.0, smooth=False)
    o.location = center
    if axis == 'X':
        o.rotation_euler = (0, R(90), 0)
    elif axis == 'Y':
        o.rotation_euler = (R(90), 0, 0)
    return o


def ribbed_bar(name, mat, bone, center, radius, length, ribs=9, rot=(0, 0, 0), axis='Z'):
    """Grip bar with real rib loops (alternating radii lofted along the axis)."""
    st = []
    n = ribs * 2 + 1
    for i in range(n):
        t = -length / 2 + length * i / (n - 1)
        r = radius if i % 2 == 0 else radius * 0.86
        st.append((t, 2 * r, 2 * r))
    st.insert(0, (-length / 2 - 0.002, 2 * radius * 0.94, 2 * radius * 0.94))
    st.append((length / 2 + 0.002, 2 * radius * 0.94, 2 * radius * 0.94))
    o = loft(name, mat, bone, st, axis, bevel=0.0008, ch=0.42, seg=1)
    o.location = center
    o.rotation_euler = tuple(R(a) for a in rot)
    return o


def helix_cable(name, mat, bone, center, drum_r, wire_r, turns, drum_w, rot=(0, 0, 0),
                layers=2, seg=16, arc=1.0):
    """Spooled cable: a helix (or two coaxial layers) wound along a drum axis."""
    bm = bmesh.new()
    rings = []
    steps = max(6, int(turns * seg))
    for layer in range(layers):
        r = drum_r + wire_r + layer * wire_r * 2.0
        for i in range(steps * layer, steps * (layer + 1) + 1):
            k = i - steps * layer
            a = R(360 * k / seg) + layer * math.pi
            z = -drum_w / 2 + drum_w * (k / steps) * arc
            n = Vector((math.cos(a), math.sin(a), 0))
            c = n * r + Vector((0, 0, z))
            rings.append([c + n * wire_r * math.cos(R(45 * q)) + Vector((0, 0, wire_r * math.sin(R(45 * q))))
                          for q in range(8)])
    vr = [[bm.verts.new(p) for p in rg] for rg in rings]
    for a, b in zip(vr, vr[1:]):
        for k in range(8):
            bm.faces.new((a[k], a[(k + 1) % 8], b[(k + 1) % 8], b[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = mk(name, bm, mat, bone, 0.0)
    o.location = center
    o.rotation_euler = tuple(R(a) for a in rot)
    return o


def ribbon(name, mat, bone, pts, width, thick=0.0016):
    """Flat ribbon cable through world points (rainbow bundle)."""
    bm = bmesh.new()
    secs = []
    for i, p in enumerate(pts):
        p = Vector(p)
        if i == 0:
            d = (Vector(pts[1]) - p).normalized()
        elif i == len(pts) - 1:
            d = (p - Vector(pts[-2])).normalized()
        else:
            d = (Vector(pts[i + 1]) - Vector(pts[i - 1])).normalized()
        up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((0, 1, 0))
        u = d.cross(up).normalized() * (width / 2)
        v = d.cross(u).normalized() * (thick / 2)
        secs.append([p + u + v, p - u + v, p - u - v, p + u - v])
    vr = [[bm.verts.new(p) for p in s] for s in secs]
    for a, b in zip(vr, vr[1:]):
        for k in range(4):
            bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]))
    bm.faces.new(vr[0][::-1])
    bm.faces.new(vr[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return mk(name, bm, mat, bone, 0.0, smooth=False)


def marker(name, loc, size=0.02, parent=None):
    """glTF-friendly empty marker (Grip / Deploy / Muzzle style)."""
    old = O.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'PLAIN_AXES'
    e.empty_display_size = size
    bpy.context.scene.collection.objects.link(e)
    e.location = loc
    if parent:
        e.parent = parent
    return e


# -------------------------------------------------------------------- build ---
def clear_scene():
    _IMG_CACHE.clear()
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    for im in list(bpy.data.images):
        if im.name.endswith("_glow.png") or im.name.startswith("nm_"):
            bpy.data.images.remove(im)


def export_glb(path, objs):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for o in bpy.data.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(
        filepath=path, export_format='GLB', use_selection=True,
        export_yup=True, export_apply=False, export_animations=False,
        export_skins=True, export_all_influences=False,
        export_cameras=False, export_lights=False,
        export_rest_position_armature=True,
        export_texcoords=True, export_normals=True, export_materials='EXPORT',
        export_extras=True)
    return path


def report_glb(path):
    import struct
    data = open(path, 'rb').read()
    off, j = 12, None
    while off < len(data):
        clen, ctype = struct.unpack('<II', data[off:off + 8])
        if ctype == 0x4E4F534A:
            j = json.loads(data[off + 8:off + 8 + clen].decode('utf-8'))
            break
        off += 8 + clen
    tris = 0
    for m in j.get('meshes', []):
        for pr in m['primitives']:
            if 'indices' in pr:
                tris += j['accessors'][pr['indices']]['count'] // 3
    names = [n.get('name') for n in j['nodes']]
    return dict(file=os.path.relpath(path, REPO), kb=round(len(data) / 1024, 1),
                nodes=len(j['nodes']), meshes=len(j.get('meshes', [])),
                materials=len(j.get('materials', [])), images=len(j.get('images', [])),
                tris=tris, joints=[names[i] for i in j['skins'][0]['joints']] if j.get('skins') else [],
                names=names)



def merge_parts(objs, name, material, bone=None):
    """Merge parts into one mesh deterministically (no operator/selection state).

    Each part's object transform is baked into its vertices first, so the merged
    mesh lands in world space with an identity object transform."""
    bm = bmesh.new()
    for o in objs:
        me = o.data.copy()
        me.transform(o.matrix_world)
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    new = bpy.data.meshes.new(name)
    bm.to_mesh(new)
    bm.free()
    obj = bpy.data.objects.new(name, new)
    bpy.context.scene.collection.objects.link(obj)
    if material:
        new.materials.append(bpy.data.materials[material] if isinstance(material, str) else material)
    for p in new.polygons:
        p.material_index = 0
    obj["bone"] = bone
    for o in objs:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    return obj

def bind_and_join(objs, rig, prefix="NM"):
    """Rigid-bind every part 100 % to its bone, then merge per (material, bone)."""
    objs = [o for o in objs if o.name in bpy.data.objects]
    bpy.context.view_layer.update()
    L.bake_modifiers(objs)
    groups = {}
    for o in objs:
        bone = o["bone"]
        key = (o.data.materials[0].name if o.data.materials else "none", bone)
        groups.setdefault(key, []).append(o)
    out = []
    for (matname, bone), lst in groups.items():
        lst = [o for o in lst if o.name in bpy.data.objects]
        if not lst:
            continue
        j = merge_parts(lst, "%s_%s_%s" % (prefix, bone, matname.replace("NM_", "")),
                        matname if matname != "none" else None, bone)
        vg = j.vertex_groups.new(name=bone)
        vg.add(range(len(j.data.vertices)), 1.0, 'REPLACE')
        out.append(j)
    for o in out:
        o.parent = rig
        o.matrix_parent_inverse = Matrix.Identity(4)
        md = o.modifiers.new("Armature", 'ARMATURE')
        md.object = rig
        md.use_vertex_groups = True
    return out
