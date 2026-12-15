"""NEUROMANCER tendril rig: the right-forearm electric-wire launcher.

The Neuromancer's signature attack is a bundle of live cables that shoots out of his right forearm.
This module models the device and the wires as one asset, in his own kit's finish language (dark
green shell, sage plates, brass port, lime faction accents, hazard band) and on the cast's real
scale (`nm_lib` palette; it clamps to the arm `nm_body.arms()` builds).

What it contains, and why each part exists:

  * a two-piece cuff that wraps the right forearm, with the sage top plate and the brass winding
    drum the wires are coiled on;
  * a front face with four bores and a lime charge ring;
  * two shutter flaps on hinge bones that swing open on the react, so the port visibly opens;
  * four wire strands, each a skinned tube on a ten-bone chain, with serrated brass tips. The chain
    is *solved at runtime* along whatever path the cable took (`tendril_bundle.gd`), so the wires
    reach any target inside the ability's range instead of a canned length.

Bone contract (the asset carries its own armature and rides the runner's `RightLowerArm` through a
BoneAttachment3D, whose transform the build report prints):

  Port_Root        the device root, at the middle of the drum
  Port_ShutterA    upper shutter hinge; the bone axis is the hinge axis (+Y)
  Port_ShutterB    lower shutter hinge; same axis
  S1_01 .. S4_10   strand chains, ten bones each, parented to Port_Root

Marker: `Port_Muzzle` (empty), where the bundle leaves the device.

Rebuild:
  blender -b --factory-startup -P art/scripts/neuromancer/build_nm_tendrils.py
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

import nm_lib as NM
from nm_lib import R, box, cyl

# --- the arm it clamps to -----------------------------------------------------
# The rest-pose right forearm runs along -X at this height (art/scripts/enemies/en_lib.py JOINTS).
ARM_Z = 1.545
PORT_X = -0.660          # middle of the cuff, two thirds down the forearm
FACE_X = -0.744          # front face, just short of the wrist
DRUM_R = 0.034
DRUM_Z = ARM_Z + 0.096   # the drum rides on the dorsal side of the forearm

# --- the wires ---------------------------------------------------------------
STRANDS = 4
SEGMENTS = 10
WIRE_LENGTH = 0.62       # rest length of one strand
WIRE_R = 0.0052
TUBE_SIDES = 6
STATIONS = 16
SERRATIONS = 3

# Bore centres in the face's YZ plane (the drum axis is X).
BORES = [(0.0135, 0.0135), (-0.0135, 0.0135), (-0.0135, -0.0135), (0.0135, -0.0135)]

ORIGIN = Vector((PORT_X, 0.0, DRUM_Z))


def strand_point(index, t):
    """Centreline of strand `index` at arc fraction `t` (0 at the muzzle, 1 at the tip).

    The rest shape is a relaxed bundle: straight out of its bore with a slight droop and splay, so
    the .blend reads as hanging wire and the bone chain has a sane rest length to scale from."""
    oy, oz = BORES[index]
    base = Vector((FACE_X - 0.004, oy, DRUM_Z + oz))
    sag = 0.036 * t * t
    splay = 0.022 * t * t
    return base + Vector((-WIRE_LENGTH * t, splay * oy / 0.0135, -sag))


# --- armature ----------------------------------------------------------------


def _bone(eb, name, head, tail, parent):
    b = eb.new(name)
    b.head = head
    b.tail = tail
    b.parent = parent
    b.use_connect = False
    b.use_deform = True
    return b


def build_armature():
    arm = bpy.data.armatures.new("NM_Tendril_Armature")
    rig = bpy.data.objects.new("TendrilRig", arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.edit_bones
    root = _bone(eb, "Port_Root", ORIGIN, ORIGIN + Vector((0, 0, 0.05)), None)
    # Hinges: the bone axis *is* the hinge axis (+Y), so the runtime opens a shutter by rotating
    # that bone about its own Y. The upper flap hangs below its hinge, the lower one above.
    for name, z in (("Port_ShutterA", DRUM_Z + 0.050), ("Port_ShutterB", DRUM_Z - 0.050)):
        head = Vector((FACE_X, 0.0, z))
        _bone(eb, name, head, head + Vector((0, 0.042, 0)), root)
    for i in range(STRANDS):
        parent = root
        for k in range(SEGMENTS):
            parent = _bone(eb, "S%d_%02d" % (i + 1, k + 1),
                           strand_point(i, k / SEGMENTS),
                           strand_point(i, (k + 1) / SEGMENTS), parent)
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig


# --- build helpers ------------------------------------------------------------


def _part(obj, bone):
    obj["bone"] = bone
    return obj


def _mesh_new(name, bm, material):
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    me.materials.append(bpy.data.materials[material])
    for poly in me.polygons:
        poly.material_index = 0
    return obj


def _merge_by_material(objs):
    """Merge parts per (material, bone) so each shell is one draw call and stays rigid.

    `merge_parts` bakes `matrix_world`, and Blender leaves that stale for objects created since the
    last depsgraph update, so the update here is load-bearing: without it every part is merged at
    its local origin and the device collapses into a knot."""
    bpy.context.view_layer.update()
    groups = {}
    for o in objs:
        mat = o.data.materials[0].name if o.data.materials else "NM_Frame"
        groups.setdefault((mat, o["bone"]), []).append(o)
    out = []
    for (mat, bone), lst in sorted(groups.items()):
        name = "Tnd_%s_%s" % (bone, mat.replace("NM_", "").replace("Tendril_", ""))
        out.append(NM.merge_parts(lst, name, mat, bone))
    return out


def _rigid(obj, bone):
    vg = obj.vertex_groups.new(name=bone)
    vg.add(range(len(obj.data.vertices)), 1.0, 'REPLACE')
    return obj


def _bind(obj, rig):
    obj.parent = rig
    obj.matrix_parent_inverse = Matrix.Identity(4)
    mod = obj.modifiers.new("Armature", 'ARMATURE')
    mod.object = rig
    mod.use_vertex_groups = True
    return obj


# --- the device ---------------------------------------------------------------


def _cuff():
    """Two-piece cuff around the forearm: dark under-shell, green upper shell, sage side plates."""
    o = []
    o.append(_part(box("Tnd_CuffLower", "NM_Frame", "Port_Root", (PORT_X, 0.0, ARM_Z - 0.030),
                       (0.148, 0.164, 0.066), bevel=0.005), "Port_Root"))
    o.append(_part(box("Tnd_CuffUpper", "NM_Plate", "Port_Root", (PORT_X, 0.0, ARM_Z + 0.038),
                       (0.150, 0.164, 0.078), taper=(0.96, 0.94), bevel=0.006), "Port_Root"))
    for sgn, tag in ((1, "L"), (-1, "R")):
        o.append(_part(box("Tnd_CuffSeam_%s" % tag, "NM_Sage", "Port_Root",
                           (PORT_X, sgn * 0.082, ARM_Z + 0.010), (0.150, 0.008, 0.030),
                           bevel=0.002), "Port_Root"))
        o.append(_part(box("Tnd_CuffClamp_%s" % tag, "NM_Lime", "Port_Root",
                           (PORT_X + 0.052, sgn * 0.0805, ARM_Z - 0.018),
                           (0.024, 0.006, 0.038), bevel=0.0016), "Port_Root"))
        o.append(_part(cyl("Tnd_CuffBolt_%s" % tag, "NM_Metal", "Port_Root", 0.0065, 0.010,
                           (PORT_X - 0.052, sgn * 0.083, ARM_Z - 0.018), rot=(R(90), 0, 0),
                           seg=8), "Port_Root"))
    # hazard band down the inside face of the cuff: the one loud mark on the device, where a hand
    # would see it, and a power lead running back up the arm into the sleeve
    for piece in NM.hazard_strips("Tnd_Hazard", "Port_Root", (PORT_X, 0.0845, ARM_Z + 0.012),
                                  0.096, 0.016, facing='back', n=5,
                                  mats=("NM_Hazard", "NM_Ink")):
        o.append(_part(piece, "Port_Root"))
    for sgn, tag in ((1, "A"), (-1, "B")):
        o.append(_part(cyl("Tnd_Lead_%s" % tag, "NM_Rubber", "Port_Root", 0.0075, 0.090,
                           (PORT_X + 0.098, sgn * 0.036, ARM_Z + 0.036),
                           rot=(0, R(96), 0), seg=8), "Port_Root"))
        o.append(_part(cyl("Tnd_LeadCap_%s" % tag, "NM_Metal", "Port_Root", 0.0095, 0.012,
                           (PORT_X + 0.140, sgn * 0.036, ARM_Z + 0.044),
                           rot=(0, R(96), 0), seg=10), "Port_Root"))
    o.append(_part(box("Tnd_TopFrame", "NM_Frame", "Port_Root", (PORT_X, 0.0, ARM_Z + 0.078),
                       (0.156, 0.140, 0.014), bevel=0.003), "Port_Root"))
    o.append(_part(box("Tnd_TopPlate", "NM_Sage", "Port_Root", (PORT_X - 0.004, 0.0, ARM_Z + 0.086),
                       (0.132, 0.118, 0.012), bevel=0.003), "Port_Root"))
    o.append(_part(box("Tnd_TopTag", "NM_PlateD", "Port_Root", (PORT_X + 0.048, 0.0, ARM_Z + 0.094),
                       (0.036, 0.030, 0.006), bevel=0.0012), "Port_Root"))
    o.append(_part(box("Tnd_CuffSeamBack", "NM_PlateD", "Port_Root",
                       (PORT_X + 0.030, 0.0, ARM_Z + 0.002), (0.052, 0.166, 0.010),
                       bevel=0.002), "Port_Root"))
    o.append(_part(box("Tnd_CuffMeter", "Tendril_Glow", "Port_Root",
                       (PORT_X + 0.062, -0.056, ARM_Z + 0.010), (0.006, 0.018, 0.026),
                       bevel=0.001), "Port_Root"))
    return o


def _drum():
    """The brass winding drum: the wires are coiled on it and it is the device's silhouette."""
    o = []
    o.append(_part(cyl("Tnd_Drum", "NM_Gold", "Port_Root", DRUM_R, 0.104,
                       (PORT_X - 0.010, 0.0, DRUM_Z), rot=(0, R(90), 0), seg=24), "Port_Root"))
    for i, x in enumerate((PORT_X + 0.036, PORT_X - 0.056)):
        o.append(_part(cyl("Tnd_DrumBand_%d" % i, "NM_Frame", "Port_Root", DRUM_R + 0.004,
                           0.009, (x, 0.0, DRUM_Z), rot=(0, R(90), 0), seg=24), "Port_Root"))
    for i in range(4):
        a = 2.0 * math.pi * i / 4 + 0.6
        o.append(_part(cyl("Tnd_DrumRib_%d" % i, "NM_PlateD", "Port_Root", 0.0045, 0.070,
                           (PORT_X - 0.010, math.cos(a) * (DRUM_R + 0.001),
                            DRUM_Z + math.sin(a) * (DRUM_R + 0.001)),
                           rot=(0, R(90), 0), seg=6, bevel=0.0008), "Port_Root"))
    # shroud cheeks either side of the drum: it reads as a winding mechanism, not a bare spool
    for sgn, tag in ((1, "L"), (-1, "R")):
        o.append(_part(box("Tnd_Shroud_%s" % tag, "NM_Sage", "Port_Root",
                           (PORT_X - 0.010, sgn * 0.038, DRUM_Z - 0.030),
                           (0.126, 0.010, 0.020), taper=(0.94, 0.98), bevel=0.002), "Port_Root"))
    o.append(_part(box("Tnd_Cradle", "NM_PlateD", "Port_Root",
                       (PORT_X - 0.010, 0.0, DRUM_Z - 0.040), (0.132, 0.086, 0.014),
                       bevel=0.002), "Port_Root"))
    # the muzzle: a short brass nose inside the drum's line, one flush cap with the four bores and
    # the charge ring, and nothing else: the front of this device is an aperture, not a stack.
    o.append(_part(cyl("Tnd_Nose", "NM_Gold", "Port_Root", 0.0305, 0.026,
                       (FACE_X - 0.008, 0.0, DRUM_Z), rot=(0, R(90), 0), seg=24), "Port_Root"))
    o.append(_part(cyl("Tnd_NoseFace", "NM_PlateD", "Port_Root", 0.0295, 0.004,
                       (FACE_X - 0.022, 0.0, DRUM_Z), rot=(0, R(90), 0), seg=24,
                       bevel=0.0005), "Port_Root"))
    for i, (oy, oz) in enumerate(BORES):
        o.append(_part(cyl("Tnd_Bore_%d" % i, "NM_Ink", "Port_Root", 0.0052, 0.008,
                           (FACE_X - 0.024, oy * 0.8, DRUM_Z + oz * 0.8), rot=(0, R(90), 0), seg=10,
                           bevel=0.0004), "Port_Root"))
    o.append(_part(cyl("Tnd_ChargeRing", "Tendril_Glow", "Port_Root", 0.0325, 0.005,
                       (FACE_X + 0.006, 0.0, DRUM_Z), rot=(0, R(90), 0), seg=24,
                       bevel=0.0005), "Port_Root"))
    o.append(_part(box("Tnd_NoseKey", "NM_Lime", "Port_Root", (FACE_X - 0.006, 0.0,
                                                               DRUM_Z + 0.039),
                       (0.020, 0.026, 0.006), bevel=0.001), "Port_Root"))
    return o


def _shutters():
    """Two shutter flaps on the face, each rigid to its hinge bone. Closed, they seal the bores."""
    o = []
    for name, bone, sign in (("Tnd_ShutterA", "Port_ShutterA", -1.0),
                             ("Tnd_ShutterB", "Port_ShutterB", 1.0)):
        z_hinge = DRUM_Z + sign * 0.0175
        z_centre = z_hinge - sign * 0.0105
        o.append(_part(box(name, "NM_Plate", bone, (FACE_X - 0.021, 0.0, z_centre),
                           (0.009, 0.052, 0.022), taper=(1.0, 0.96), bevel=0.0014), bone))
        o.append(_part(box(name + "Lip", "NM_Lime", bone,
                           (FACE_X - 0.026, 0.0, z_centre - sign * 0.008),
                           (0.003, 0.040, 0.004), bevel=0.0005), bone))
        o.append(_part(cyl(name + "Hinge", "NM_Metal", bone, 0.0028, 0.058,
                           (FACE_X - 0.016, 0.0, z_hinge), rot=(R(90), 0, 0), seg=8), bone))
    return o


# --- the wires ----------------------------------------------------------------


def _strand_tube(index):
    """One strand: a tapered hex tube swept along `strand_point`, skinned along its chain.

    Vertices are created station by station, so each one knows its arc fraction `t` without any
    lookup: that is what lets one mesh deform cleanly across ten bones."""
    bm = bmesh.new()
    weights = []
    sides = TUBE_SIDES
    rings = []
    for s in range(STATIONS + 1):
        t = float(s) / STATIONS
        c = strand_point(index, t)
        axis = (strand_point(index, min(1.0, t + 0.004))
                - strand_point(index, max(0.0, t - 0.004))).normalized()
        side = axis.cross(Vector((0, 0, 1)))
        if side.length < 1e-4:
            side = axis.cross(Vector((0, 1, 0)))
        side.normalize()
        up = side.cross(axis).normalized()
        r = WIRE_R * (1.0 - 0.22 * t)
        ring = []
        for k in range(sides):
            a = 2.0 * math.pi * k / sides
            ring.append(bm.verts.new(c + side * (math.cos(a) * r) + up * (math.sin(a) * r)))
            weights.append(t)
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((a[k], b[k], b[(k + 1) % sides], a[(k + 1) % sides]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _mesh_new("Tendril_Wire%d" % (index + 1), bm, "Tendril_Wire")
    groups = {}
    for vertex_index, t in enumerate(weights):
        x = t * SEGMENTS - 0.5
        lo = max(0, min(SEGMENTS - 1, int(math.floor(x))))
        hi = max(0, min(SEGMENTS - 1, lo + 1))
        f = max(0.0, min(1.0, x - lo))
        groups.setdefault("S%d_%02d" % (index + 1, lo + 1), []).append((vertex_index, 1.0 - f))
        if hi != lo:
            groups.setdefault("S%d_%02d" % (index + 1, hi + 1), []).append((vertex_index, f))
    for name, pairs in groups.items():
        vg = obj.vertex_groups.new(name=name)
        for vi, w in pairs:
            vg.add([vi], w, 'REPLACE')
    return obj


def _serrations(index):
    """Serrated tip: three brass barbs in the last 4 cm, biting back toward the port."""
    bm = bmesh.new()
    axis = (strand_point(index, 1.0) - strand_point(index, 0.90)).normalized()
    for k in range(SERRATIONS):
        a = 2.0 * math.pi * k / SERRATIONS + 0.4
        base = strand_point(index, 0.935)
        side = axis.cross(Vector((0, 0, 1))).normalized()
        up = side.cross(axis).normalized()
        outward = side * math.cos(a) + up * math.sin(a)
        ring_at = base + outward * (WIRE_R * 0.55)
        ring_pts = []
        for j in range(3):
            ang = 2.0 * math.pi * j / 3
            ring_pts.append(ring_at + axis * 0.012
                            + (outward * math.cos(ang) + side.cross(outward) * math.sin(ang))
                            * (WIRE_R * 0.62))
        verts = [bm.verts.new(p) for p in ring_pts]
        tip = bm.verts.new(ring_at + (-axis * 0.80 + outward * 0.45).normalized() * 0.026)
        for j in range(3):
            bm.faces.new((verts[j], verts[(j + 1) % 3], tip))
        bm.faces.new(verts[::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _mesh_new("Tendril_Tip%d" % (index + 1), bm, "NM_Gold")
    return _rigid(obj, "S%d_%02d" % (index + 1, SEGMENTS))


def _collar(index, at, radius):
    """An insulator riding its own wire: weighted to the strand bone it sits on, so it travels and
    collapses with the cable instead of hanging in the air where the wire used to be."""
    c = strand_point(index, at)
    bone = "S%d_%02d" % (index + 1, max(1, min(SEGMENTS, int(round(at * SEGMENTS)))))
    return cyl("Tendril_Collar%d_%d" % (index + 1, int(at * 100)), "NM_Frame", bone,
               radius, 0.012, tuple(c), rot=(0, R(90), 0), seg=10, bevel=0.0008)


# --- assembly -----------------------------------------------------------------


def build():
    """Build the device and the wires, bind them to their own armature, return (rig, objects)."""
    rig = build_armature()
    shells = _merge_by_material(_cuff() + _drum())
    shutters = _merge_by_material(_shutters())
    rigids = shells + shutters
    for o in rigids:
        _rigid(o, o["bone"])

    wires = []
    collars = []
    for i in range(STRANDS):
        wires.append(_strand_tube(i))
        wires.append(_serrations(i))
        collars.append(_collar(i, 0.22, 0.0086))
        collars.append(_collar(i, 0.62, 0.0078))
    for collar in collars:
        rigids.append(_rigid(collar, collar["bone"]))
    wires.extend(collars)

    out = rigids + wires
    for o in out:
        _bind(o, rig)
    NM.marker("Port_Muzzle", (FACE_X - 0.020, 0.0, DRUM_Z), 0.02, rig)
    return rig, out


def recentre(rig, objs, offset):
    """Move the geometry so the asset's origin is the port itself.

    The build works in the runner's rest space (so the cuff hugs the arm it was measured on); the
    exported asset is then a device sitting at its own origin, and the BoneAttachment3D numbers in
    the build report are simply `inv(bone_rest) @ port_world`."""
    for obj in objs:
        obj.data.transform(Matrix.Translation(-offset))
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    for b in rig.data.edit_bones:
        b.head = b.head - offset
        b.tail = b.tail - offset
    bpy.ops.object.mode_set(mode='OBJECT')
    for empty in bpy.data.objects:
        if empty.type == 'EMPTY':
            empty.location = Vector(empty.location) - offset


def attach_transform(rig):
    """The BoneAttachment3D transform for `RightLowerArm` in the character's rest pose.

    Same computation as `neuromancer_attachments.py`: `inv(bone_rest) @ device_world_rest`, which
    survives the glTF axis conversion because both terms carry it."""
    char = bpy.data.objects.get("NM_Rig")
    if char is None:
        return None
    bone = char.data.bones.get("RightLowerArm")
    if bone is None:
        return None
    rel = bone.matrix_local.inverted() @ Matrix.Translation(ORIGIN)
    return [round(v, 6) for row in rel for v in row]
