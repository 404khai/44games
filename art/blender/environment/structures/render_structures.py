"""Render kit boards for the DROP structure kits: front, side, back, hero and detail close-ups.

Every kit is laid out as a catalogue board (each piece in its own cell, labelled) so the shapes,
the material blocks and the decals can be judged without opening the engine, then rendered with
Cycles on the CPU (there is no GPU on this machine) at a deliberately low sample count.

    blender -b --factory-startup -P art/blender/environment/structures/render_structures.py -- \
        kit=oil out=/path/to/renders views=all

Args after `--`:
    kit=<oil|derelict|facility|future>   which build script to import
    out=<dir>                            where the PNGs go
    views=all|front,side,back,hero       which boards to render
    res=<WxH>                            default 1600x900
    samples=<n>                          default 40
    detail=<piece,piece>                 close-up subjects (defaults per kit)
"""

import importlib
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import kitlib as K  # noqa: E402

STUDIO = dict(sky="#8E9499", horizon="#C6CCD1", sun="#FFF6EA", energy=5.0, sun_dir=(-40, -28),
              fill="#AEB6BC", fog=0.0, ground="#6B7177", exposure=0.0)

MOODS = {
    "oil": dict(sky="#A9C4D3", horizon="#DCE7EC", sun="#FFF0DC", energy=4.2, sun_dir=(-38, -20),
                fill="#9FB9C9", fog=0.0022, ground="#5B6467", exposure=0.2),
    "derelict": dict(sky="#9FB9C9", horizon="#D8E2E8", sun="#FFF4E2", energy=4.6, sun_dir=(-44, 24),
                     fill="#A9B6BF", fog=0.0016, ground="#6B7177", exposure=0.2),
    "facility": dict(sky="#20262C", horizon="#3A4249", sun="#DCE8F2", energy=2.6, sun_dir=(-52, -32),
                     fill="#3A4249", fog=0.004, ground="#2A2E33", exposure=0.8),
    "future": dict(sky="#142630", horizon="#3E5C66", sun="#B9D3DF", energy=2.6, sun_dir=(-60, 40),
                   fill="#46677F", fog=0.005, ground="#1C2226", exposure=1.0),
}

MODULES = {
    "oil": "build_oil_platform_kit",
    "derelict": "build_derelict_tower_kit",
    "facility": "build_facility_tower_kit",
    "future": "build_future_structures_kit",
}

DEFAULT_DETAIL = {
    "oil": ["pump_jack", "wall_cabin_door_4x4", "derrick_crown_4m"],
    "derelict": ["slab_6x6_broken", "window_wall_6x4", "stair_core_flight"],
    "facility": ["server_rack", "wall_antechamber_6x4", "observation_deck_6x6"],
    "future": ["skybridge_8m", "antenna_array", "uplink_interior_8x8"],
}


def arg(key: str, fallback: str = "") -> str:
    for a in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []:
        if a.startswith(key + "="):
            return a.split("=", 1)[1]
    return fallback


def solid(name: str, colour: str, rough: float = 0.7, metal: float = 0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = K.srgb(colour)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


def world(mood: dict) -> None:
    w = bpy.data.worlds.new("KitWorld")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    background = nt.nodes["Background"]
    sky = nt.nodes.new("ShaderNodeTexGradient")
    sky.gradient_type = "LINEAR"
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = K.srgb(mood["horizon"])
    ramp.color_ramp.elements[1].color = K.srgb(mood["sky"])
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Rotation"].default_value = (math.radians(90), 0, 0)
    coord = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(coord.outputs["Generated"], mapping.inputs["Vector"])
    nt.links.new(mapping.outputs["Vector"], sky.inputs["Vector"])
    nt.links.new(sky.outputs["Color"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], background.inputs["Color"])
    background.inputs["Strength"].default_value = 1.0

    bpy.ops.mesh.primitive_cube_add(size=300, location=(0, 0, 60))
    volume = bpy.context.object
    volume.name = "Atmosphere"
    m = bpy.data.materials.new("M_Atmosphere")
    m.use_nodes = True
    nt2 = m.node_tree
    nt2.nodes.remove(nt2.nodes["Principled BSDF"])
    scatter = nt2.nodes.new("ShaderNodeVolumePrincipled")
    scatter.inputs["Density"].default_value = mood["fog"]
    scatter.inputs["Color"].default_value = K.srgb(mood["sky"])
    scatter.inputs["Anisotropy"].default_value = 0.35
    nt2.links.new(scatter.outputs["Volume"], nt2.nodes["Material Output"].inputs["Volume"])
    volume.data.materials.append(m)


def sun(mood: dict) -> None:
    light = bpy.data.lights.new("Sun", type="SUN")
    light.energy = mood["energy"]
    light.color = K.srgb(mood["sun"])[:3]
    light.angle = math.radians(3.0)
    obj = bpy.data.objects.new("Sun", light)
    bpy.context.scene.collection.objects.link(obj)
    pitch, yaw = mood["sun_dir"]
    obj.rotation_euler = (math.radians(pitch), 0.0, math.radians(yaw))


def fill_light(mood: dict, bounds=(0.0, 30.0, -10.0, 0.0, 6.0)) -> None:
    light = bpy.data.lights.new("Fill", type="AREA")
    light.energy = 1400.0
    light.size = 24.0
    light.color = K.srgb(mood["fill"])[:3]
    obj = bpy.data.objects.new("Fill", light)
    bpy.context.scene.collection.objects.link(obj)
    x0, x1, y0, y1, zmax = bounds
    obj.location = ((x0 + x1) / 2, y0 - 22.0, zmax + 16.0)
    obj.rotation_euler = (math.radians(52), 0, 0)


def ground(mood: dict) -> None:
    bpy.ops.mesh.primitive_plane_add(size=400)
    plane = bpy.context.object
    plane.name = "Board"
    plane.data.materials.append(solid("M_Board", mood["ground"], 0.85))


def label(text: str, loc: Vector, size: float, colour="#E6E8E3") -> None:
    curve = bpy.data.curves.new(text, type="FONT")
    curve.body = text.upper()
    curve.size = size
    curve.align_x = "CENTER"
    obj = bpy.data.objects.new("L_" + text, curve)
    obj.location = loc
    obj.rotation_euler = (0, 0, 0)
    m = solid("M_Label_" + text, colour, 0.6)
    curve.materials.append(m)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _local_bbox(obj) -> tuple:
    # Read the mesh directly: a freshly created object's bound_box can still be the unit cube
    # until the depsgraph evaluates, which made every cell overlap.
    corners = [v.co for v in obj.data.vertices]
    lo = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    hi = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    return lo, hi


def pack_row(objects, gap: float) -> tuple:
    """Lay one row of pieces out along X and return its bounds."""
    cursor = 0.0
    tallest = 0.0
    deepest = 0.0
    labels = []
    for obj in objects:
        lo, hi = _local_bbox(obj)
        size = Vector((max(hi.x - lo.x, 0.4), max(hi.y - lo.y, 0.4), max(hi.z - lo.z, 0.4)))
        centre = (lo + hi) * 0.5
        obj.hide_render = False
        obj.location = (cursor + size.x / 2 - centre.x, -size.y / 2 - centre.y, -lo.z)
        labels.append(label(obj.name, Vector((cursor + size.x / 2, -size.y / 2 - gap * 0.45, 0.02)),
                            min(0.75, max(0.3, size.x * 0.15))))
        cursor += size.x + gap
        tallest = max(tallest, size.z)
        deepest = max(deepest, size.y)
    return (0.0, cursor, -deepest - gap * 0.7, 0.0, tallest), labels


def camera(name: str, bounds: tuple, res: tuple) -> None:
    cam = bpy.data.objects.get("Cam_" + name)
    if cam is None:
        cam_data = bpy.data.cameras.new("Cam_" + name)
        cam = bpy.data.objects.new("Cam_" + name, cam_data)
        bpy.context.scene.collection.objects.link(cam)
    cam_data = cam.data
    x0, x1, y0, y1, zmax = bounds
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    span_x = (x1 - x0) + 6.0
    span_y = (y1 - y0) + 6.0
    aspect = res[0] / res[1]
    if name in ("front", "back", "side"):
        cam_data.type = "ORTHO"
        if name in ("front", "back"):
            cam_data.ortho_scale = max(span_x, zmax * 1.7 * aspect)
            dist = 160.0
            cam.location = (cx, cy + (-dist if name == "front" else dist), zmax * 0.5)
            cam.rotation_euler = (math.radians(90), 0, 0 if name == "front" else math.pi)
        else:
            cam_data.ortho_scale = max(span_y, zmax * 1.7 * aspect)
            cam.location = (cx + 160.0, cy, zmax * 0.5)
            cam.rotation_euler = (math.radians(90), 0, math.pi / 2)
    else:
        cam_data.type = "PERSP"
        cam_data.lens = 42
        target = Vector((cx, cy, zmax * 0.45))
        dist = max(span_x * 0.82, 9.0)
        cam.location = target + Vector((span_x * 0.40, -dist * 0.80, dist * 0.52))
        direction = target - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam


def detail_camera(subject, res: tuple) -> None:
    cam_data = bpy.data.cameras.new("Cam_detail")
    cam = bpy.data.objects.new("Cam_detail", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    cam_data.type = "PERSP"
    cam_data.lens = 55
    dim = subject.dimensions
    centre = subject.location + Vector((0, 0, dim.z * 0.45))
    reach = max(dim.x, dim.y, dim.z)
    cam.location = centre + Vector((reach * 1.15, -reach * 1.5, reach * 0.80))
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam


def render(path: str, res: tuple, samples: int) -> None:
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.render.filepath = path
    scene.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)
    print("rendered " + path)


def main() -> None:
    kit_name = arg("kit", "oil")
    out = arg("out", os.path.join(K.ROOT, "art", "blender", "environment", "structures", "renders"))
    views = arg("views", "all")
    res_arg = arg("res", "1600x900")
    res = tuple(int(v) for v in res_arg.split("x"))
    samples = int(arg("samples", "40"))
    detail_names = arg("detail", "")
    use_studio = arg("mood", "") == "studio" or "rows" in views or views == "all"
    mood = STUDIO if use_studio else MOODS[kit_name]
    os.makedirs(out, exist_ok=True)

    # Clear first: the build script registers materials as it builds, and purging afterwards
    # would free the materials the pieces already reference.
    K.clear_scene()
    module = importlib.import_module(MODULES[kit_name])
    module.build()
    kit = module.kit
    world(mood)
    sun(mood)
    ground(mood)
    fill_light(mood)
    placed = [piece.object() for piece in kit.pieces if piece.faces > 0]
    bounds = (0.0, 20.0, -20.0, 0.0, 10.0)

    if "rows" in views or views == "all":
        per_row = int(arg("per_row", "5"))
        gap = 2.6
        objects = list(placed)
        for index in range(0, len(objects), per_row):
            for other in objects:
                other.hide_render = True
            bounds, labels = pack_row(objects[index:index + per_row], gap)
            camera("hero", bounds, res)
            render(os.path.join(out, "%s_row%02d.png" % (kit_name, index // per_row + 1)), res,
                   samples)
            for text in labels:
                bpy.data.objects.remove(text, do_unlink=True)
        return

    wanted = [v.strip() for v in views.split(",")] if views != "all" else \
        ["front", "side", "back", "hero"]
    for view in wanted:
        camera(view, bounds, res)
        render(os.path.join(out, "%s_%s.png" % (kit_name, view)), res, samples)

    subjects = [s.strip() for s in detail_names.split(",") if s.strip()] or \
        DEFAULT_DETAIL.get(kit_name, [])
    by_name = {o.name: o for o in placed}
    for name in subjects:
        subject = by_name.get(name)
        if subject is None:
            print("no detail subject " + name)
            continue
        detail_camera(subject, res)
        render(os.path.join(out, "%s_detail_%s.png" % (kit_name, name)), res, samples)


if __name__ == "__main__":
    main()
