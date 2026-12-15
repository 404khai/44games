"""Build the island's vegetation set for DROP.

Authored here, not imported: umbrella pines (the signature silhouette), wind-bent coastal grass,
marsh reeds, a low shrub, a climbing/hanging vine for the facility walls, and two shore rocks.
Each species exports as `game/assets/environment/vegetation/<name>.glb` containing a `_lod0` and a
`_lod1` object, so the level can swap detail by distance with `visibility_range`.

Run (visible Blender window, per CREW.md):
    /Applications/Blender.app/Contents/MacOS/Blender --python \
        art/blender/environment/vegetation/build_vegetation.py
"""

import math
import os
import sys

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
OUT_DIR = os.path.join(ROOT, "game", "assets", "environment", "vegetation")
BLEND_OUT = os.path.join(HERE, "vegetation.blend")

FOLIAGE = (0.184, 0.290, 0.247, 1.0)  # #2F4A3F
FOLIAGE_DEEP = (0.098, 0.169, 0.145, 1.0)
TRUNK = (0.231, 0.247, 0.216, 1.0)  # #3B3F37
GRASS = (0.353, 0.420, 0.306, 1.0)  # #5A6B4E .. #7C8B63
GRASS_DRY = (0.486, 0.545, 0.388, 1.0)
ROCK = (0.243, 0.263, 0.271, 1.0)


# --- scene helpers -----------------------------------------------------------------------------

def reset_scene() -> None:
    clear_scene()


def material(name: str, color, rough=0.85, metal=0.0, emit=None, emit_strength=3.0):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit is not None:
        bsdf.inputs["Emission Color"].default_value = emit
        bsdf.inputs["Emission Strength"].default_value = emit_strength
    return mat


def new_piece(name: str, materials):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for mat in materials:
        mesh.materials.append(mat)
    return obj


def box(bm, size, loc=(0, 0, 0), rot=(0, 0, 0), mat=0, bevel=0.02):
    vbefore = set(bm.verts)
    fbefore = set(bm.faces)
    bmesh.ops.create_cube(bm, size=1.0)
    newv = [v for v in bm.verts if v not in vbefore]
    for v in newv:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    if bevel > 0.0:
        newset = set(newv)
        newe = [e for e in bm.edges if e.verts[0] in newset and e.verts[1] in newset]
        bmesh.ops.bevel(bm, geom=newv + newe, offset=bevel, segments=1, affect='EDGES',
                        profile=0.5, clamp_overlap=True)
    mat_rot = Euler(rot).to_matrix()
    for v in bm.verts:
        if v not in vbefore:
            v.co = mat_rot @ v.co + Vector(loc)
    for f in bm.faces:
        if f not in fbefore:
            f.material_index = mat
    return bm


def taper_cylinder(bm, r_bottom, r_top, height, segments=8, loc=(0, 0, 0), lean=(0.0, 0.0), mat=0):
    """A tapered, slightly leaning trunk. Lean is applied as a quadratic shear, like a real trunk."""
    vbefore = set(bm.verts)
    fbefore = set(bm.faces)
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments,
                          radius1=r_bottom, radius2=r_top, depth=height)
    for v in bm.verts:
        if v in vbefore:
            continue
        t = (v.co.z + height * 0.5) / max(height, 0.001)
        v.co.x += lean[0] * t * t
        v.co.y += lean[1] * t * t
        v.co.z += height * 0.5
        v.co += Vector(loc)
    for f in bm.faces:
        if f not in fbefore:
            f.material_index = mat
    return bm


def canopy_pad(bm, radius, thickness, loc, tilt=0.0, segments=11, seed=0, mat=1, droop=0.35):
    """A flat umbrella pad: a shallow dome with a drooping irregular rim, closed underneath."""
    rng = _rng(seed)
    ring_top = []
    ring_bottom = []
    for i in range(segments):
        a = 2.0 * math.pi * i / segments
        r = radius * (0.82 + 0.36 * rng())
        x = math.cos(a) * r
        y = math.sin(a) * r
        z = -droop * radius * 0.35 - 0.06 * rng()
        ring_top.append(bm.verts.new((x, y, z)))
        ring_bottom.append(bm.verts.new((x * 0.94, y * 0.94, z - thickness)))
    centre_top = bm.verts.new((0.0, 0.06 * rng(), 0.18 * radius))
    centre_inner = []
    for i in range(segments):
        a = 2.0 * math.pi * i / segments
        r = radius * 0.55
        centre_inner.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, 0.10 * radius)))
    centre_bottom = bm.verts.new((0.0, 0.0, -thickness * 0.4))
    faces = []
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((centre_top, centre_inner[i], centre_inner[j]))
        faces.append((centre_inner[i], ring_top[i], ring_top[j], centre_inner[j]))
        faces.append((ring_top[i], ring_bottom[i], ring_bottom[j], ring_top[j]))
        faces.append((centre_bottom, centre_inner[j], centre_inner[i]))
        faces.append((centre_inner[i], centre_inner[j], ring_bottom[j], ring_bottom[i]))
    made = []
    for f in faces:
        try:
            made.append(bm.faces.new(f))
        except ValueError:
            pass
    rot = Euler((tilt * 0.6, tilt, 0.0)).to_matrix()
    unique = {v for f in made for v in f.verts}
    for v in unique:
        v.co = rot @ v.co + Vector(loc)
    for f in made:
        f.material_index = mat
    bm.normal_update()
    return bm


_seeds = {}


def _rng(seed):
    state = _seeds.get(seed, 0)

    def nxt():
        nonlocal state
        state = (state * 1103515245 + 12345 + seed * 7919) % 2147483648
        return state / 2147483648.0

    _seeds[seed] = state
    return nxt


# --- species ------------------------------------------------------------------------------------

def pine(variant: str, lod: int):
    mats = [material("M_Trunk", TRUNK, 0.9), material("M_Foliage", FOLIAGE, 0.85)]
    if lod == 0 and variant in ("b", "c"):
        mats.append(material("M_FoliageDeep", FOLIAGE_DEEP, 0.88))
    obj = new_piece("pine_%s_lod%d" % (variant, lod), mats)
    bm = bmesh.new()
    seed = {"a": 3, "b": 7, "c": 11}[variant]

    if variant == "a":
        height, lean = 9.4, (0.9, 0.35)
        pads = [(4.6, 4.3, 0.0), (3.6, 6.4, 0.7), (2.7, 8.1, -0.4), (1.7, 9.2, 0.2)]
        tilt = 0.10
    elif variant == "b":
        height, lean = 7.6, (-0.7, 0.5)
        pads = [(5.2, 3.9, 0.0), (4.1, 5.5, 0.5), (2.9, 6.9, -0.5)]
        tilt = -0.12
    else:
        height, lean = 11.6, (1.6, -0.4)
        pads = [(3.4, 4.8, 0.0), (3.0, 6.6, 0.6), (2.4, 8.4, -0.5), (1.9, 10.1, 0.3), (1.2, 11.2, 0.0)]
        tilt = 0.16

    if lod == 0:
        taper_cylinder(bm, 0.32, 0.10, height, segments=8, lean=lean, mat=0)
        # A few branch stubs into the pads, so the silhouette has structure under the canopy.
        for i, (pr, pz, off) in enumerate(pads):
            a = 0.8 + i * 2.1
            length = pr * 0.55
            cx = lean[0] * (pz / height) ** 2 + math.cos(a) * length * 0.5 + off * 0.4
            cy = lean[1] * (pz / height) ** 2 + math.sin(a) * length * 0.5
            box(bm, (length, 0.09, 0.09), (cx, cy, pz - 0.2), (0.0, 0.12 * math.cos(a), a), mat=0, bevel=0.01)
        for i, (pr, pz, off) in enumerate(pads):
            px = lean[0] * (pz / height) ** 2 + off * 0.6
            py = lean[1] * (pz / height) ** 2 + off * 0.5
            canopy_pad(bm, pr, 0.16, (px, py, pz), tilt=tilt, seed=seed + i * 13,
                       mat=2 if (i % 2 and len(mats) > 2) else 1)
    else:
        taper_cylinder(bm, 0.30, 0.12, height, segments=5, lean=lean, mat=0)
        for i, (pr, pz, off) in enumerate(pads):
            px = lean[0] * (pz / height) ** 2 + off * 0.6
            py = lean[1] * (pz / height) ** 2 + off * 0.5
            canopy_pad(bm, pr * 1.02, 0.2, (px, py, pz), tilt=tilt, segments=7,
                       seed=seed + i * 13, mat=1 if len(mats) < 3 else (2 if i % 2 else 1))

    bm.to_mesh(obj.data)
    bm.free()
    return obj


def grass_clump(name: str, blades: int, height: float, spread: float, lod: int, seed: int, reed=False):
    greens = [material("M_Grass", GRASS, 0.9), material("M_GrassDry", GRASS_DRY, 0.9)]
    obj = new_piece(name, greens)
    bm = bmesh.new()
    rng = _rng(seed)

    count = blades if lod == 0 else max(3, blades // 3)
    for b in range(count):
        a = 2.0 * math.pi * rng()
        r = spread * rng()
        base = Vector((math.cos(a) * r, math.sin(a) * r, 0.0))
        h = height * (0.65 + 0.55 * rng())
        width = (0.045 if not reed else 0.03) * (0.7 + 0.7 * rng())
        bend = (0.28 + 0.5 * rng()) * h * (0.55 if not reed else 0.22)
        dirv = Vector((math.cos(a), math.sin(a), 0.0))
        segments = 3 if lod == 0 else 1
        rings = []
        for s in range(segments + 1):
            t = s / segments
            # wind-bent profile: leans harder near the tip
            offset = dirv * bend * (t ** 1.7)
            w = width * (1.0 - 0.85 * t)
            ring = []
            for side in (-1.0, 1.0):
                perp = Vector((-dirv.y, dirv.x, 0.0)) * w * side
                ring.append(bm.verts.new(base + offset + perp + Vector((0.0, 0.0, h * t))))
            rings.append(ring)
        for s in range(segments):
            try:
                f = bm.faces.new((rings[s][0], rings[s][1], rings[s + 1][1], rings[s + 1][0]))
                f.material_index = 0 if rng() > 0.3 else 1
            except ValueError:
                pass
    if reed and lod == 0:
        # seed heads: small crossed quads at the tip of a few stalks
        for i in range(3):
            a = 2.0 * math.pi * rng()
            base = Vector((math.cos(a) * spread * 0.4, math.sin(a) * spread * 0.4, height * 0.92))
            for rot in (0.0, math.pi * 0.5):
                vs = []
                for sx, sz in ((-0.05, -0.10), (0.05, -0.10), (0.05, 0.10), (-0.05, 0.10)):
                    local = Vector((sx * math.cos(rot) - sz * math.sin(rot) * 0.0 + sx * 0.0, sx, sz))
                    vs.append(bm.verts.new(base + Vector((local.x + sx * math.cos(rot), sx * math.sin(rot), sz))))
                try:
                    f = bm.faces.new(vs)
                    f.material_index = 1
                except ValueError:
                    pass
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def shrub(name: str, lod: int, seed: int):
    mats = [material("M_Foliage", FOLIAGE, 0.85), material("M_Grass", GRASS, 0.9)]
    obj = new_piece(name, mats)
    bm = bmesh.new()
    rng = _rng(seed)
    blobs = 5 if lod == 0 else 2
    for i in range(blobs):
        a = 2.0 * math.pi * rng()
        r = 0.55 * rng()
        loc = Vector((math.cos(a) * r, math.sin(a) * r, 0.45 + 0.35 * rng()))
        size = 0.55 + 0.35 * rng()
        vbefore = set(bm.verts)
        fbefore = set(bm.faces)
        segs = 7 if lod == 0 else 5
        bmesh.ops.create_icosphere(bm, subdivisions=1 if lod == 0 else 0, radius=size)
        for v in bm.verts:
            if v in vbefore:
                continue
            v.co.x *= 0.9 + 0.3 * rng()
            v.co.y *= 0.9 + 0.3 * rng()
            v.co.z *= 0.55
            v.co += loc
        for f in bm.faces:
            if f not in fbefore:
                f.material_index = 0 if rng() > 0.25 else 1
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def vine(name: str, lod: int, seed: int, drape=3.2):
    mats = [material("M_Foliage", FOLIAGE, 0.85), material("M_FoliageDeep", FOLIAGE_DEEP, 0.88)]
    obj = new_piece(name, mats)
    bm = bmesh.new()
    rng = _rng(seed)
    strands = 9 if lod == 0 else 4
    for s in range(strands):
        x = (rng() - 0.5) * 1.6
        length = drape * (0.55 + 0.6 * rng())
        root = Vector((x, 0.0, 0.0))
        segments = 6 if lod == 0 else 2
        prev = [bm.verts.new(root + Vector((-0.035, 0.0, 0.0))), bm.verts.new(root + Vector((0.035, 0.0, 0.0)))]
        for i in range(1, segments + 1):
            t = i / segments
            sway = math.sin(t * 3.0 + s) * 0.16 * t
            z = -length * t
            y = 0.10 * t + sway * 0.4
            w = 0.035 * (1.0 - 0.4 * t)
            cur = [bm.verts.new(Vector((x + sway - w, y, z))), bm.verts.new(Vector((x + sway + w, y, z)))]
            try:
                f = bm.faces.new((prev[0], prev[1], cur[1], cur[0]))
                f.material_index = 0 if rng() > 0.3 else 1
            except ValueError:
                pass
            if lod == 0 and i % 2 == 0:
                # A leaf pair, flat, so the vine has mass against the wall.
                for side in (-1.0, 1.0):
                    lx = x + sway + side * 0.16
                    leaf = [
                        bm.verts.new(Vector((lx, y, z))),
                        bm.verts.new(Vector((lx + side * 0.10, y + 0.05, z - 0.05))),
                        bm.verts.new(Vector((lx + side * 0.06, y + 0.02, z - 0.16))),
                    ]
                    try:
                        f = bm.faces.new(leaf)
                        f.material_index = 1
                    except ValueError:
                        pass
            prev = cur
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def rock(name: str, lod: int, seed: int, radius=1.4):
    obj = new_piece(name, [material("M_Rock", ROCK, 0.75)])
    bm = bmesh.new()
    rng = _rng(seed)
    bmesh.ops.create_icosphere(bm, subdivisions=2 if lod == 0 else 1, radius=radius)
    for v in bm.verts:
        n = 1.0 + 0.45 * (rng() - 0.5)
        v.co.x *= n * 1.3
        v.co.y *= n * 0.95
        v.co.z *= 0.72 if v.co.z > 0 else 1.0
        v.co.z = max(v.co.z, -0.35)
    bm.to_mesh(obj.data)
    bm.free()
    for poly in obj.data.polygons:
        poly.use_smooth = False
    return obj


# --- export -------------------------------------------------------------------------------------

def export(objs, name: str) -> None:
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(OUT_DIR, name + ".glb")
    os.makedirs(OUT_DIR, exist_ok=True)
    export_glb(path, True)
    tris = sum(len(o.data.loop_triangles) for o in objs if o.data.loop_triangles or True)
    print("exported %s (%d objects)" % (path, len(objs)))
    for obj in objs:
        bpy.context.view_layer.objects.active = obj
        obj.data.calc_loop_triangles()
        print("   %-18s %5d tris  %5d verts" % (obj.name, len(obj.data.loop_triangles), len(obj.data.vertices)))




def clear_scene() -> None:
    """Empty the file without a factory-settings reload, which disturbs a live session."""
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for item in list(block):
            if item.users == 0:
                block.remove(item)

def export_glb(filepath: str, use_selection: bool = True) -> None:
    """glTF export that also works from a timer-driven session (Blender 5.x needs a full context)."""
    win = bpy.context.window_manager.windows[0]
    screen = win.screen
    area = next((a for a in screen.areas if a.type == 'VIEW_3D'), screen.areas[0])
    region = area.regions[-1]
    objs = [o for o in bpy.context.scene.objects if o.select_get()]
    ctx = dict(window=win, screen=screen, area=area, region=region, scene=bpy.context.scene,
               view_layer=bpy.context.view_layer, collection=bpy.context.scene.collection)
    if objs:
        ctx.update(object=objs[0], active_object=objs[0], selected_objects=objs,
                   selected_editable_objects=objs)
    with bpy.context.temp_override(**ctx):
        bpy.ops.export_scene.gltf(filepath=filepath, export_format='GLB',
                                  use_selection=use_selection, export_apply=True,
                                  export_yup=True)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    for old in os.listdir(OUT_DIR):
        if old.endswith(".glb") or old.endswith(".blend1"):
            os.remove(os.path.join(OUT_DIR, old))

    reset_scene()
    for variant in ("a", "b", "c"):
        _seeds.clear()
        objs = [pine(variant, 0), pine(variant, 1)]
        export(objs, "pine_" + variant)
        for obj in objs:
            bpy.data.objects.remove(obj, do_unlink=True)

    for name, blades, height, spread, seed, reed in (
            ("grass_a", 9, 0.85, 0.30, 21, False),
            ("grass_b", 7, 1.15, 0.26, 37, False),
            ("reed_a", 7, 1.55, 0.22, 53, True)):
        _seeds.clear()
        objs = [grass_clump(name + "_lod0", blades, height, spread, 0, seed, reed),
                grass_clump(name + "_lod1", blades, height, spread, 1, seed, reed)]
        export(objs, name)
        for obj in objs:
            bpy.data.objects.remove(obj, do_unlink=True)

    _seeds.clear()
    objs = [shrub("shrub_a_lod0", 0, 91), shrub("shrub_a_lod1", 1, 91)]
    export(objs, "shrub_a")
    for obj in objs:
        bpy.data.objects.remove(obj, do_unlink=True)

    _seeds.clear()
    objs = [vine("vine_a_lod0", 0, 113), vine("vine_a_lod1", 1, 113)]
    export(objs, "vine_a")
    for obj in objs:
        bpy.data.objects.remove(obj, do_unlink=True)

    for name, seed, radius in (("rock_a", 131, 1.5), ("rock_b", 149, 2.4)):
        _seeds.clear()
        objs = [rock(name + "_lod0", 0, seed, radius), rock(name + "_lod1", 1, seed, radius)]
        export(objs, name)
        for obj in objs:
            bpy.data.objects.remove(obj, do_unlink=True)

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print("saved " + BLEND_OUT)


if __name__ == "__main__":
    main()
