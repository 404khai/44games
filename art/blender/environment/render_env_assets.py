"""Render the environment set for review: front / side / back turnarounds, a close-up and a hero
three-quarter, for the vegetation species and the facility kit pieces.

EEVEE, 32 samples, one visible Blender session (CREW.md): never a batch render farm.
    /Applications/Blender.app/Contents/MacOS/Blender --python \
        art/blender/environment/render_env_assets.py
"""

import math
import os

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.expanduser("~/.capy/artifacts/captain-andre/renders/CAPY-9")
VEG = os.path.join(ROOT, "game", "assets", "environment", "vegetation")
KIT = os.path.join(ROOT, "game", "assets", "environment", "facility", "facility_kit.glb")


def clear() -> None:
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)


def setup_world(bg=(0.62, 0.72, 0.78)) -> None:
    world = bpy.data.worlds.get("World") or bpy.data.worlds.new("World")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg_node = world.node_tree.nodes["Background"]
    bg_node.inputs[0].default_value = (*bg, 1.0)
    bg_node.inputs[1].default_value = 1.1


def setup_lights() -> None:
    key = bpy.data.lights.new("Key", 'SUN')
    key.energy = 3.2
    key.angle = math.radians(2.0)
    key_obj = bpy.data.objects.new("Key", key)
    key_obj.rotation_euler = (math.radians(58), 0, math.radians(35))
    bpy.context.scene.collection.objects.link(key_obj)

    fill = bpy.data.lights.new("Fill", 'AREA')
    fill.energy = 300
    fill.size = 12
    fill_obj = bpy.data.objects.new("Fill", fill)
    fill_obj.location = (-9, -10, 7)
    fill_obj.rotation_euler = (math.radians(62), 0, math.radians(-40))
    bpy.context.scene.collection.objects.link(fill_obj)


def setup_camera() -> bpy.types.Object:
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 62
    cam = bpy.data.objects.new("Cam", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def aim(cam, target: Vector, distance: float, azimuth_deg: float, elevation_deg: float) -> None:
    az = math.radians(azimuth_deg)
    el = math.radians(elevation_deg)
    cam.location = target + Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el),
                                    math.sin(el))) * distance
    direction = target - cam.location
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()


def render(path: str, width=1400, height=1000) -> None:
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.eevee.taa_render_samples = 32
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.film_transparent = False
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Punchy'
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("rendered " + path)


def import_glb(path: str) -> list:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def ground() -> None:
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    plane = bpy.context.active_object
    mat = bpy.data.materials.new("Ground")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.20, 0.23, 0.22, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.85
    plane.data.materials.append(mat)


def bbox_of(objs) -> tuple:
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for corner in o.bound_box:
            w = o.matrix_world @ Vector(corner)
            lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
            hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
    return lo, hi


def turnaround(name: str, glb: str, lod: str, height: float, close_up: float, samples=None) -> None:
    clear()
    setup_world()
    setup_lights()
    ground()
    cam = setup_camera()
    objs = import_glb(glb)
    keep = [o for o in objs if o.type == 'MESH' and o.name.startswith(samples or "")]
    for o in objs:
        if o.type == 'MESH' and (samples is None or not o.name.startswith(samples)):
            bpy.data.objects.remove(o, do_unlink=True)
    keep = [o for o in keep if o.name in bpy.data.objects]
    if not keep:
        print("no objects for " + name)
        return
    lo, hi = bbox_of(keep)
    size = hi - lo
    centre = (lo + hi) * 0.5
    span = max(size.x, size.y, size.z)
    distance = span * 2.5
    print("%s bounds %.2f x %.2f x %.2f  mats %s" % (name, size.x, size.y, size.z,
          [m.name for m in keep[0].data.materials]))
    target = Vector((centre.x, centre.y, lo.z + size.z * 0.5))
    for label, az in (("front", -90.0), ("side", 0.0), ("back", 90.0)):
        aim(cam, target, distance, az, 6.0)
        render(os.path.join(OUT, "%s_%s.png" % (name, label)))
    aim(cam, target + Vector((0, 0, size.z * 0.08)), distance * 1.05, -55.0, 20.0)
    render(os.path.join(OUT, "%s_hero.png" % name))
    aim(cam, Vector((centre.x, centre.y, lo.z + size.z * 0.62)), span * 0.55, -70.0, 8.0)
    render(os.path.join(OUT, "%s_closeup.png" % name))


def main() -> None:
    os.makedirs(OUT, exist_ok=True)

    turnaround("veg_pine_a", os.path.join(VEG, "pine_a.glb"), "lod0", 10.0, 3.2, samples="pine_a_lod0")
    turnaround("veg_pine_b", os.path.join(VEG, "pine_b.glb"), "lod0", 8.0, 2.6, samples="pine_b_lod0")
    turnaround("veg_pine_c", os.path.join(VEG, "pine_c.glb"), "lod0", 12.0, 3.6, samples="pine_c_lod0")
    turnaround("veg_grass_a", os.path.join(VEG, "grass_a.glb"), "lod0", 1.0, 0.5, samples="grass_a_lod0")
    turnaround("veg_reed_a", os.path.join(VEG, "reed_a.glb"), "lod0", 1.6, 0.6, samples="reed_a_lod0")
    turnaround("veg_shrub_a", os.path.join(VEG, "shrub_a.glb"), "lod0", 1.2, 0.6, samples="shrub_a_lod0")
    turnaround("veg_vine_a", os.path.join(VEG, "vine_a.glb"), "lod0", 3.2, 1.0, samples="vine_a_lod0")
    turnaround("veg_rock_a", os.path.join(VEG, "rock_a.glb"), "lod0", 2.0, 1.0, samples="rock_a_lod0")

    # The kit: every piece in a row, then a hero angle on the doorway and the emplacement.
    clear()
    setup_world()
    setup_lights()
    ground()
    cam = setup_camera()
    objs = [o for o in import_glb(KIT) if o.type == 'MESH']
    names = sorted({o.name for o in objs})
    x = 0.0
    cols = 6
    for i, name in enumerate(names):
        group = [o for o in objs if o.name == name]
        col = i % cols
        row = i // cols
        for o in group:
            o.location = o.location + Vector((col * 5.5, -row * 6.0, 0))
        x = max(x, col * 5.5)
    target = Vector(((cols - 1) * 5.5 * 0.5, -(len(names) // cols) * 3.0, 0.6))
    aim(cam, target, 34.0, -78.0, 26.0)
    render(os.path.join(OUT, "kit_overview.png"), 1920, 1080)
    aim(cam, Vector((1.5, -1.0, 1.2)), 9.0, -62.0, 14.0)
    render(os.path.join(OUT, "kit_hero.png"), 1920, 1080)
    print("env renders done")


if __name__ == "__main__":
    main()
