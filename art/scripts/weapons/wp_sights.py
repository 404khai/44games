"""Sight geometry for the two Killshot weapons, applied to the shipped .blend and re-exported.

The weapons were modelled with their optics as art: the rifle's scope screen was an opaque glowing
panel and its reticle decal sat 20 mm above the front sight's own blue panel, and the pistol's rear
notch sat 35 mm below the front of its shroud. Neither can be aimed down, so this step makes the
sights optical:

* rifle: `Glass_Screen` becomes a blue combiner (transparent, emissive) so the world is visible
  through the optic, the reticle decal drops onto the same optical line as the front blue panel, and
  `Sight_Rear` / `Sight_Front` empties mark that line. `Grip_Support` moves 118 mm -> 292 mm forward
  of the firing grip, onto the handguard, which is where a support hand actually goes: the old marker
  sat beside the magazine well, so every clip held the fore-end with the hands touching.
* pistol: a dark rear-sight riser brings the notch up to the shroud's top plane, so the front of the
  shroud sits in the notch, and the same two empties mark the line.

Run it from the repo root, then rebuild nothing else:

  blender -b --python art/scripts/weapons/wp_sights.py

It edits the two .blend files in place, re-exports `game/assets/weapons/{rifle,pistol}/*.glb`, and
drops the character file's appended weapon previews so the next animation build re-appends these
copies instead of solving the stances against the old markers.
Idempotent: a second run finds its markers and does nothing.
"""
import bpy, os, sys, math
from mathutils import Vector

REPO = os.path.realpath(os.environ.get("KS_REPO", os.getcwd()))

RIFLE = "art/blender/rifle.blend"
PISTOL = "art/blender/pistol.blend"
SIGHT_REAR = "Sight_Rear"
SIGHT_FRONT = "Sight_Front"


def _collection(name):
    return bpy.data.collections.get(name)


def _objects(col):
    return [o for o in _collection(col).all_objects]


def _body(col):
    for o in _collection(col).objects:
        if o.type == 'MESH' and o.parent is None:
            return o
    for o in _objects(col):
        if o.type == 'MESH':
            return o
    return None


def _marker(col, body, name, loc, rot=(0.0, 0.0, 0.0), size=0.02):
    if name in bpy.data.objects:
        return bpy.data.objects[name]
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'SINGLE_ARROW'
    e.empty_display_size = size
    e.location = loc
    e.rotation_euler = tuple(math.radians(a) for a in rot)
    _collection(col).objects.link(e)
    if body:
        e.parent = body
    return e


def _combiner(material_name, hexc="1b6cff", emissive="2a55ff"):
    """A see-through optic element: transparent in the middle of the frame, still readable as glass
    from the side because the emission stays in its own colour."""
    m = bpy.data.materials.get(material_name)
    if m is None:
        return None
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    col = tuple(int(hexc[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    emi = tuple(int(emissive[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Roughness"].default_value = 0.08
    b.inputs["Metallic"].default_value = 0.0
    b.inputs["Alpha"].default_value = 0.28
    b.inputs["Emission Color"].default_value = (*emi, 1)
    b.inputs["Emission Strength"].default_value = 0.55
    # 4.2+ renamed the blend switch; keep working on both.
    for attr, value in (("surface_render_method", 'BLENDED'), ("blend_method", 'BLEND')):
        if hasattr(m, attr):
            try:
                setattr(m, attr, value)
            except Exception:
                pass
    m.use_backface_culling = False
    m.diffuse_color = (*col, 0.28)
    return m


def _reticle_vertices(body, box):
    """The reticle decal's vertices, from the merged decals mesh, by a bounding box around the
    optic's shooter-facing face (y, x, z) in the body's own space."""
    (ylo, yhi), (xlo, xhi), (zlo, zhi) = box
    out = []
    for v in body.data.vertices:
        co = v.co
        if ylo <= co.y <= yhi and xlo <= co.x <= xhi and zlo <= co.z <= zhi:
            out.append(v)
    return out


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
decs = bpy.data.objects.get("Rifle_Decals")
body = bpy.data.objects.get("Rifle_Body")
# The reticle sits on the scope's shooter-facing face at y = -0.0924, spanning 0.152-0.191 m up.
verts = _reticle_vertices(decs, ((-0.0950, -0.0905), (-0.022, 0.022), (0.150, 0.195)))
print("rifle reticle vertices:", len(verts))
target_z = (235 - 97) * 0.0011   # the front sight's blue panel centre
authored_z = (235 - 79) * 0.0011  # where the reticle was drawn (its own crossing point)
if verts:
    drop = target_z - authored_z
    for v in verts:
        v.co.z += drop
    print("reticle moved %.4f m onto the front sight line at z=%.4f" % (drop, target_z))
support = bpy.data.objects.get("Grip_Support")
if support is not None:
    # onto the handguard's underside, 292 mm forward of the firing grip (was 118 mm, beside the mag)
    support.location = (0.0, (735 - 470) * -0.0011, (235 - 182) * 0.0011 - 0.012)
    print("support grip at", tuple(round(v, 4) for v in support.location))
_combiner("Glass_Screen")
_marker("Rifle", body, SIGHT_REAR, (0.0, (651 - 735) * 0.0011, target_z))
_marker("Rifle", body, SIGHT_FRONT, (0.0, (122 - 735) * 0.0011, target_z))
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
    prev = bpy.data.collections.get("Weapon_Preview")
    dropped.append(name)
if dropped:
    bpy.ops.wm.save_as_mainfile(filepath=REPO + "/art/blender/killshot.blend")
print("previews dropped:", dropped)
print("SIGHTS DONE")
