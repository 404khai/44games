"""Sight geometry for the two Killshot weapons, applied to the shipped .blend and re-exported.

The aim camera seats the eye on the line the `Sight_Rear` and `Sight_Front` empties define, so those
two empties are the whole sight picture: wherever they point is what the centre pixel looks at. This
step makes both weapons' markers sit on a line that is actually an optic:

* rifle: the optic is a raised, open-screened scope. The markers go onto the screen's own axis, the
  screen is cut through so the world is visible through the combiner (a transparent panel over a
  solid box shows the player a black rectangle, not the world), and the optic carries a real
  reticle on the glass — the reference's own mark, thin dark strokes with corner triangles, a cross
  and a ticked range bar on a pale tape — instead of the black cross decal drawn on the receiver's
  top cover, which read as a reticle from a surface the optic is not. The glass is a 30 % pale tint
  rather than the blue it used to glow: an emission strong enough to read as a screen also replaced
  the world behind it, and the sight picture came out as a blue panel with the ground brighter than
  the sky.
* pistol: a dark rear-sight riser brings the notch up to the shroud's top plane, so the front of the
  shroud sits in the notch, and the same two empties mark that line. The pistol's own line is sound;
  where its *eye* ends up is a stance question, answered in `ks_anim_bases.PISTOL_AIM` (the grip
  target comes up to the eye line) and in `game/combat/weapons/pistol.tres` (`sight_relief`).

Why the optic is raised. Measured from the screen's axis, the front sight's white tab sits 7.7 mm
above the optic's centre on the shipped model, so on the unraised optic its opaque face covers the
middle of the screen — a white block across the reticle. `OPTIC_RISE` lifts the whole optic on its
mount until the tab's top edge is ~1.8 deg below the sight line (25 px at 720p over a 52 deg field),
which is the real relationship between a tall optic and a mechanical front sight: the post shows at
the bottom of the window, well clear of the reticle. The mount is stretched to meet the raised scope,
so the optic still looks bolted down rather than floating.

Run it from the repo root, then rebuild nothing else:

  blender -b --python art/scripts/weapons/wp_sights.py

It edits the two .blend files in place, re-exports `game/assets/weapons/{rifle,pistol}/*.glb`, and
drops the character file's appended weapon previews so the next animation build re-appends these
copies instead of solving the stances against the old markers.
Idempotent: a second run finds its optic and its markers and changes nothing.
"""
import bpy, bmesh, math, os
from mathutils import Matrix, Vector

REPO = os.path.realpath(os.environ.get("KS_REPO", os.getcwd()))

RIFLE = "art/blender/rifle.blend"
PISTOL = "art/blender/pistol.blend"
SIGHT_REAR = "Sight_Rear"
SIGHT_FRONT = "Sight_Front"
RETICLE = "Optic_Reticle"
## How far the optic comes up on its mount, metres (see the module docstring).
OPTIC_RISE = 0.030
## The reference's screen is a light LCD with thin *dark* marks on it, not a lit blue pane with white
## ones: the panel is a pale tint opaque enough to stay pale over a dark interior, and the whole mark
## is one dark material drawn on it.
RETICLE_INK_MAT = "Reticle_Ink"
RETICLE_INK = "08090a"
## The pale the mark sits on: the reference's screen colour, carried by the stroke rather than by
## the whole pane, so the glass itself can stay a window.
RETICLE_TAPE_MAT = "Reticle_Tape"
RETICLE_TAPE = "9aa0a2"
WALL = 0.0040


def _collection(name):
    return bpy.data.collections.get(name)


def _objects(col):
    return [o for o in _collection(col).all_objects]


def _marker(col, body, name, loc, rot=(0.0, 0.0, 0.0), size=0.02):
    e = bpy.data.objects.get(name)
    if e is None:
        e = bpy.data.objects.new(name, None)
        e.empty_display_type = 'SINGLE_ARROW'
        e.empty_display_size = size
        _collection(col).objects.link(e)
        if body:
            e.parent = body
    # The marker *is* the sight line, so a re-run has to move an existing one: returning early left
    # the old height in place and re-exported a weapon whose markers disagreed with its optic.
    e.location = loc
    e.rotation_euler = tuple(math.radians(a) for a in rot)
    return e


def _hexcode(value, alpha=1.0):
    return tuple(int(value[i:i + 2], 16) / 255.0 for i in (0, 2, 4)) + (alpha,)


def _blended(m, alpha):
    """Put a material in the transparent queue at `alpha`. A blended surface is drawn after every
    opaque one whatever their depths, so anything that has to sit *in front of* the glass — the
    reticle — has to be blended too, or the screen veils it to within a shade of the world behind."""
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Alpha"].default_value = alpha
    # 4.2+ renamed the blend switch; keep working on both.
    for attr, value in (("surface_render_method", 'BLENDED'), ("blend_method", 'BLEND')):
        if hasattr(m, attr):
            try:
                setattr(m, attr, value)
            except Exception:
                pass
    return m


def _screen_panel(material_name, hexc="b7bec0", alpha=0.35, strength=0.35):
    """The optic's screen: the reference's pale LCD, flat and see-through.

    Its colour is emission over a black base rather than a lit pale surface, because the panel is
    10 cm from the eye in a bright world: a lit pale pane renders at three times the sky's own
    radiance, so blending it at 15 % still buried the view behind it (measured — the ground inside
    the glass came out level with the sky). Emitting the colour flat and blending at 22 % keeps the
    screen pale and the world's own ordering intact, which is what an optic is for."""
    m = bpy.data.materials.get(material_name)
    if m is None:
        return None
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = _hexcode("000000")
    b.inputs["Roughness"].default_value = 0.62
    b.inputs["Metallic"].default_value = 0.0
    b.inputs["Alpha"].default_value = alpha
    b.inputs["Emission Color"].default_value = _hexcode(hexc)
    b.inputs["Emission Strength"].default_value = strength
    for slot in ("Coat Weight", "Sheen Weight", "Specular IOR Level"):
        if slot in b.inputs:
            b.inputs[slot].default_value = 0.0
    _blended(m, alpha)
    m.use_backface_culling = False
    m.diffuse_color = _hexcode(hexc, alpha)
    return m


def _emitter(name, hexc, emissive, strength):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = _hexcode(hexc)
    b.inputs["Roughness"].default_value = 0.35
    b.inputs["Metallic"].default_value = 0.0
    b.inputs["Emission Color"].default_value = _hexcode(emissive)
    b.inputs["Emission Strength"].default_value = strength
    m.diffuse_color = _hexcode(emissive)
    return m


# --- mesh surgery -----------------------------------------------------------
def _islands(me):
    """Vertex indices per connected shell: every part of these weapons was a separate prism before it
    was joined, so a shell is a part and a part can be moved or cut as one."""
    parent = list(range(len(me.vertices)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[a] = b
    groups = {}
    for i in range(len(me.vertices)):
        groups.setdefault(find(i), []).append(i)
    return list(groups.values())


def _bounds(me, idx):
    co = [me.vertices[i].co for i in idx]
    return (min(c.x for c in co), max(c.x for c in co), min(c.y for c in co),
            max(c.y for c in co), min(c.z for c in co), max(c.z for c in co))


def _inside(box, region):
    """True when a shell lies wholly inside a region given as ((x0,x1),(y0,y1),(z0,z1))."""
    (x0, x1, y0, y1, z0, z1) = box
    (rx0, rx1), (ry0, ry1), (rz0, rz1) = region
    return (x0 >= rx0 - 1e-6 and x1 <= rx1 + 1e-6 and y0 >= ry0 - 1e-6 and y1 <= ry1 + 1e-6
            and z0 >= rz0 - 1e-6 and z1 <= rz1 + 1e-6)


def _move_islands(me, region, dz):
    moved = 0
    for idx in _islands(me):
        if _inside(_bounds(me, idx), region):
            for i in idx:
                me.vertices[i].co.z += dz
            moved += 1
    return moved


def _delete_verts(me, idx):
    """Delete vertex indices in one pass: deleting shell by shell renumbers the mesh under the
    indices still to come, which is an IndexError on the second shell."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in sorted(set(idx))], context='VERTS')
    bm.to_mesh(me)
    bm.free()
    me.update()


def _delete_shells(me, region):
    doomed = [i for idx in _islands(me) if _inside(_bounds(me, idx), region) for i in idx]
    if doomed:
        _delete_verts(me, doomed)
    return len(doomed)


def _bar(name, col, material, box, bevel=0.0005):
    """An axis-aligned box built into `col`, in weapon space."""
    (x0, x1), (y0, y1), (z0, z1) = box
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(x1 - x0, y1 - y0, z1 - z0), verts=bm.verts)
    bmesh.ops.translate(bm, vec=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), verts=bm.verts)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.verts[:] + bm.edges[:], offset=bevel, segments=2,
                        profile=0.5, affect='EDGES', clamp_overlap=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material)
    o = bpy.data.objects.new(name, me)
    col.objects.link(o)
    for p in me.polygons:
        p.use_smooth = True
    return o


def _segments(bm, segs, width, thickness, y):
    """Append flat bars to `bm` on the y plane, segments as (x0, z0, x1, z1) around the origin. The
    rotation is about Y because the marks live in the x/z plane, and it is negated because +Y's own
    right-handed turn takes +X toward -Z."""
    for (u0, v0, u1, v1) in segs:
        d = Vector((u1 - u0, v1 - v0))
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        bmesh.ops.scale(tmp, vec=(d.length + width, thickness, width), verts=tmp.verts)
        bmesh.ops.rotate(tmp, verts=tmp.verts, cent=(0, 0, 0),
                         matrix=Matrix.Rotation(-math.atan2(d.y, d.x), 3, 'Y'))
        bmesh.ops.translate(tmp, vec=((u0 + u1) / 2, y, (v0 + v1) / 2), verts=tmp.verts)
        me = bpy.data.meshes.new("t")
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)


def _triangles(bm, tris, thickness, y):
    """Append filled triangles to `bm` on the y plane, each as (apex_x, apex_z, base_x, base_z,
    half_base): the base is centred on the base point and square to the apex->base axis."""
    for (ax_, az, bx_, bz_, half) in tris:
        d = Vector((bx_ - ax_, bz_ - az))
        if d.length < 1e-9:
            continue
        n = Vector((-d.y, d.x)).normalized() * half
        tmp = bmesh.new()
        vs = [tmp.verts.new(v) for v in ((ax_, y, az),
                                         (bx_ + n.x, y, bz_ + n.y),
                                         (bx_ - n.x, y, bz_ - n.y))]
        tmp.faces.new(vs)
        bmesh.ops.solidify(tmp, geom=tmp.faces[:], thickness=thickness)
        me = bpy.data.meshes.new("t")
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)


def _multi_mesh(name, col, materials, layers):
    """One object, one material slot per layer: the mark and its tape have to switch together,
    because the game shows and hides the reticle as a single node."""
    bm = bmesh.new()
    for layer in layers:
        before = len(bm.faces)
        if layer.get("tris"):
            _triangles(bm, layer["tris"], layer["t"], layer["y"])
        else:
            _segments(bm, layer["segs"], layer["w"], layer["t"], layer["y"])
        bm.faces.ensure_lookup_table()
        for f in bm.faces[before:]:
            f.material_index = layer["slot"]
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in materials:
        me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    col.objects.link(o)
    for p in me.polygons:
        p.use_smooth = False
    return o


def _export(col, path):
    for o in bpy.data.objects:
        o.select_set(o.name in [x.name for x in _collection(col).all_objects])
    bpy.context.view_layer.objects.active = _objects(col)[0]
    bpy.ops.export_scene.gltf(
        filepath=REPO + "/" + path, export_format='GLB', use_selection=True, export_apply=True,
        export_yup=True, export_animations=False, export_cameras=False, export_lights=False,
        export_extras=True, export_materials='EXPORT', export_image_format='AUTO')
    print("exported", path, os.path.getsize(REPO + "/" + path))


# --- rifle ------------------------------------------------------------------
bpy.ops.wm.open_mainfile(filepath=REPO + "/" + RIFLE)
G = _collection("Rifle")
body = bpy.data.objects.get("Rifle_Body")
decs = bpy.data.objects.get("Rifle_Decals")

# The optic's measurements, read off the glass panel rather than restated: the screen's centre is the
# sight line and the screen's rectangle is the aperture.
glass_mat = [i for i, m in enumerate(body.data.materials) if m and m.name == "Glass_Screen"]
gidx = sorted({k for p in body.data.polygons if p.material_index in glass_mat for k in p.vertices})
gco = [body.data.vertices[k].co for k in gidx]
GX = (min(c.x for c in gco), max(c.x for c in gco))
GY = (min(c.y for c in gco), max(c.y for c in gco))
GZ = (min(c.z for c in gco), max(c.z for c in gco))
print("glass x %.4f..%.4f y %.4f..%.4f z %.4f..%.4f" % (*GX, *GY, *GZ))

def _reticle_layout(GX, GY, GZ):
    """The mark on the glass, in the reference's own language: an inset border with corner triangles,
    a thin centre cross, a bracket above it and a ticked range bar below."""
    hx = (GX[1] - GX[0]) * 0.5
    hz = (GZ[1] - GZ[0]) * 0.5
    bx, bz = hx - 0.0022, hz - 0.0022
    segs = [(-bx, bz, bx, bz), (bx, bz, bx, -bz), (bx, -bz, -bx, -bz), (-bx, -bz, -bx, bz)]
    segs += [(-0.0085, 0.0, 0.0085, 0.0), (0.0, -0.0085, 0.0, 0.0085)]
    segs += [(-0.0055, 0.0180, 0.0055, 0.0180), (0.0, 0.0180, 0.0, 0.0160)]
    bar = -0.0165
    segs += [(-0.0110, bar, 0.0110, bar), (-0.0110, bar, -0.0110, bar - 0.0024),
             (0.0110, bar, 0.0110, bar - 0.0024), (-0.0110, bar - 0.0024, 0.0110, bar - 0.0024)]
    for sx in (-1, 1):
        segs += [(0.0135 * sx, bar - 0.0026, 0.0135 * sx, bar + 0.0026),
                 (0.0085 * sx, bar, 0.0085 * sx, bar + 0.0018),
                 (bx * sx, -0.0026, bx * sx, 0.0026)]
    tris = []
    for sx in (-1, 1):
        for sz in (-1, 1):
            tris.append((bx * sx - 0.0060 * sx, bz * sz - 0.0060 * sz, bx * sx, bz * sz, 0.0016))
    return segs, tris


def _build_reticle(body, GX, GY, GZ):
    """Rebuilt on every run — the optic's look is art direction, and a re-run exists to redo it — so
    the previous mark is deleted rather than kept."""
    old = bpy.data.objects.get(RETICLE)
    if old is not None:
        old_mesh = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        if old_mesh.users == 0:
            bpy.data.meshes.remove(old_mesh)
    segs, tris = _reticle_layout(GX, GY, GZ)
    w = 0.00038
    layers = [
        {"segs": segs, "w": w * 1.55, "t": 0.00010, "y": 0.00012, "slot": 0},
        {"tris": tris, "w": w * 1.45, "t": 0.00010, "y": 0.00012, "slot": 0},
        {"segs": segs, "w": w, "t": 0.00022, "y": 0.00026, "slot": 1},
        {"tris": tris, "w": w, "t": 0.00022, "y": 0.00026, "slot": 1},
    ]
    tape = _emitter(RETICLE_TAPE_MAT, "101214", RETICLE_TAPE, 1.0)
    ink = _emitter(RETICLE_INK_MAT, RETICLE_INK, RETICLE_INK, 0.0)
    ret = _multi_mesh(RETICLE, G, [_blended(tape, 0.999), _blended(ink, 0.999)], layers)
    ## The object's origin is the reticle's centre — the aiming point itself — 0.7 mm in front of the
    ## glass so the combiner's own blend does not fight it.
    ret.location = ((GX[0] + GX[1]) * 0.5, GY[1] + 0.0007, (GZ[0] + GZ[1]) * 0.5)
    ret.parent = body
    ret["role"] = "optic_reticle"
    print("optic reticle: %d strokes + %d triangles, %.2f mm ink at x %.4f z %.4f" % (
        len(segs), len(tris), w * 1000.0, ret.location.x, ret.location.z))


if bpy.data.objects.get("Optic_Frame_T") is None:
    # The optic body is the shell the glass is set into: taller than the glass on both sides.
    scope, scope_box = None, None
    for idx in _islands(body.data):
        (x0, x1, y0, y1, z0, z1) = _bounds(body.data, idx)
        if (abs(x0 + 0.024) < 2e-3 and abs(x1 - 0.024) < 2e-3 and y0 > -0.175 and y1 < -0.093
                and z0 < GZ[0] and z1 > GZ[1]):
            scope, scope_box = idx, (x0, x1, y0, y1, z0, z1)
    assert scope is not None, "no optic body shell found around the glass"
    print("optic body x %.4f..%.4f y %.4f..%.4f z %.4f..%.4f" % scope_box)

    # 1. the optic comes up on its mount, and its own decals with it
    for i in scope:
        body.data.vertices[i].co.z += OPTIC_RISE
    for i in gidx:
        body.data.vertices[i].co.z += OPTIC_RISE
    moved = _move_islands(decs.data, ((-0.030, 0.030), (-0.180, -0.090), (0.130, 0.215)),
                          OPTIC_RISE)
    GZ = (GZ[0] + OPTIC_RISE, GZ[1] + OPTIC_RISE)
    scope_box = scope_box[:4] + (scope_box[4] + OPTIC_RISE, scope_box[5] + OPTIC_RISE)
    print("optic raised %.3f m (+%d decal shells) to z %.4f..%.4f" % (
        OPTIC_RISE, moved, scope_box[4], scope_box[5]))

    # 2. the mount is stretched up to the raised scope, so the optic still looks bolted down
    mount_top = scope_box[4] + 0.0012
    stretched = 0
    for idx in _islands(body.data):
        (x0, x1, y0, y1, z0, z1) = _bounds(body.data, idx)
        if (y0 >= -0.1650 and y1 <= -0.0970 and 0.1300 <= z1 <= 0.1400 and x1 - x0 <= 0.034):
            for i in idx:
                if body.data.vertices[i].co.z > 0.1370:
                    body.data.vertices[i].co.z = mount_top
            stretched += 1
    print("optic mount stretched to %.4f (%d shells)" % (mount_top, stretched))

    # 3. the screen is a window, not a panel over a solid box: the optic body becomes four bars
    _delete_verts(body.data, scope)
    material = bpy.data.materials.get("Polymer_Black")
    xs, ys, zs = (scope_box[0], scope_box[1]), (scope_box[2], scope_box[3]), (scope_box[4], scope_box[5])
    frame = [
        ("Optic_Frame_L", ((xs[0], GX[0]), ys, zs)),
        ("Optic_Frame_R", ((GX[1], xs[1]), ys, zs)),
        ("Optic_Frame_B", ((GX[0], GX[1]), ys, (zs[0], GZ[0]))),
        ("Optic_Frame_T", ((GX[0], GX[1]), ys, (GZ[1], zs[1]))),
    ]
    for name, box in frame:
        _bar(name, G, material, box).parent = body

    # 4. the sight line is the screen's own axis: rear at the glass, front at the optic's front lens
    zc = (GZ[0] + GZ[1]) * 0.5
    xc = (GX[0] + GX[1]) * 0.5
    y_rear = GY[1]
    y_front = GY[0] - 0.0704
    _marker("Rifle", body, SIGHT_REAR, (xc, y_rear, zc))
    _marker("Rifle", body, SIGHT_FRONT, (xc, y_front, zc))

    # 5. the mark on the glass goes in after this block: it is rebuilt on every run
    zc = (GZ[0] + GZ[1]) * 0.5
    xc = (GX[0] + GX[1]) * 0.5
    print("optic: aperture x %.3f..%.3f z %.3f..%.3f, sight line z=%.4f" % (
        GX[0], GX[1], GZ[0], GZ[1], zc))

    # 6. the black cross that was drawn on the receiver's cover goes: it read as a reticle from a
    #    surface the optic is not, 13 px under the middle of a screen it was not on
    gone = _delete_shells(decs.data, ((-0.0210, 0.0210), (-0.0935, -0.0900),
                                      (0.1200, 0.1950)))
    print("stale cover decal vertices removed:", gone)
else:
    print("optic already built; markers at", tuple(round(v, 4) for v in
                                                   bpy.data.objects[SIGHT_REAR].location))

_build_reticle(body, GX, GY, GZ)

support = bpy.data.objects.get("Grip_Support")
if support is not None:
    # onto the handguard's underside, 292 mm forward of the firing grip (was 118 mm, beside the mag)
    support.location = (0.0, (735 - 470) * -0.0011, (235 - 182) * 0.0011 - 0.012)
_screen_panel("Glass_Screen", alpha=0.10, strength=0.12)
print("rifle markers rear", tuple(round(v, 4) for v in bpy.data.objects[SIGHT_REAR].location),
      "front", tuple(round(v, 4) for v in bpy.data.objects[SIGHT_FRONT].location),
      "radius %.4f" % (bpy.data.objects[SIGHT_FRONT].location
                       - bpy.data.objects[SIGHT_REAR].location).length)
bpy.ops.wm.save_as_mainfile(filepath=REPO + "/" + RIFLE)
_export("Rifle", "game/assets/weapons/rifle/rifle.glb")

# --- pistol -----------------------------------------------------------------
bpy.ops.wm.open_mainfile(filepath=REPO + "/" + PISTOL)
pbody = bpy.data.objects.get("Pistol_Body")
S = 0.00075
top = (270 - 45) * S              # the shroud's top plane: the pistol's front sight rests on it
notch = (270 - 92) * S            # the existing rear sight's top
print("pistol shroud top %.4f, rear sight top %.4f" % (top, notch))
if "Rear_Sight_Riser_L" not in bpy.data.objects and pbody is not None:
    # Two darkened blocks with a notch between them, carrying the rear sight up to the shroud
    # plane, so the front of the shroud sits in the notch the way a front blade sits in irons.
    m = bpy.data.materials.get("Polymer_Charcoal")
    y0, y1 = -0.040, 0.006
    z0, z1 = notch - 0.002, top
    for sx in (-1, 1):
        x0, x1 = (0.0035, 0.016) if sx > 0 else (-0.016, -0.0035)
        me = bpy.data.meshes.new("Rear_Sight_Riser")
        vs = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
              (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]
        fs = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        me.from_pydata(vs, [], fs)
        me.update()
        o = bpy.data.objects.new("Rear_Sight_Riser_%s" % ("L" if sx > 0 else "R"), me)
        _collection("Pistol").objects.link(o)
        o.data.materials.append(m)
        o.parent = pbody
_marker("Pistol", pbody, SIGHT_REAR, (0.0, (511 - 535) * S, top))
_marker("Pistol", pbody, SIGHT_FRONT, (0.0, (244 - 535) * S, top))
print("pistol markers rear", tuple(round(v, 4) for v in bpy.data.objects[SIGHT_REAR].location),
      "front", tuple(round(v, 4) for v in bpy.data.objects[SIGHT_FRONT].location),
      "radius %.4f" % (bpy.data.objects[SIGHT_FRONT].location
                       - bpy.data.objects[SIGHT_REAR].location).length)
bpy.ops.wm.save_as_mainfile(filepath=REPO + "/" + PISTOL)
_export("Pistol", "game/assets/weapons/pistol/pistol.glb")

# --- the character file's own copies of the two weapons ----------------------
# ks_04 appends these once and never refreshes them, so a marker moved here has to drop them or the
# clips keep being solved against the old geometry.
bpy.ops.wm.open_mainfile(filepath=REPO + "/art/blender/killshot.blend")
dropped = []
for name in ("Pistol", "Rifle"):
    col = bpy.data.collections.get(name)
    if col is None:
        continue
    for o in list(col.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.collections.remove(col)
    dropped.append(name)
if dropped:
    bpy.ops.wm.save_as_mainfile(filepath=REPO + "/art/blender/killshot.blend")
print("previews dropped:", dropped)
print("SIGHTS DONE")
