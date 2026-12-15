"""Cycles-CPU studio and shot list for the Neuromancer assets.

  blender -b <file.blend> -P art/scripts/neuromancer/nm_render.py -- shots=hero,turntable out=/path
  blender -b --factory-startup -P art/scripts/neuromancer/nm_render.py -- lineup out=/path

No GPU on the cloud machine, so everything renders with Cycles on CPU at a
sensible sample count (denoised), matching the crew's low-noise rule.
"""
import bpy
import math
import os
import sys

R = math.radians
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))


def srgb(h):
    h = h.lstrip('#')
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def argv():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    d = {}
    for x in a:
        if "=" in x:
            k, v = x.split("=", 1)
            d[k] = v
        else:
            d[x] = True
    return d


def cycles(samples=48):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.denoiser = 'OPENIMAGEDENOISE'
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.adaptive_threshold = 0.02
    sc.cycles.max_bounces = 6
    sc.cycles.diffuse_bounces = 3
    sc.cycles.glossy_bounces = 3
    sc.cycles.transmission_bounces = 4
    sc.cycles.caustics_reflective = False
    sc.cycles.caustics_refractive = False
    sc.render.threads_mode = 'AUTO'
    sc.render.image_settings.file_format = 'PNG'
    sc.render.film_transparent = False
    sc.view_settings.view_transform = 'AgX'
    try:
        sc.view_settings.look = 'AgX - Punchy'
    except Exception:
        pass
    sc.view_settings.exposure = -0.18


def world(top="#1B242C", bottom="#060809", strength=0.6):
    w = bpy.data.worlds.get("NM_World") or bpy.data.worlds.new("NM_World")
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (*srgb(top), 1)
    bg.inputs["Strength"].default_value = strength
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    bpy.context.scene.world = w


def floor(colour="#20262B", rough=0.52):
    old = bpy.data.objects.get("NM_Floor")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, 0))
    fl = bpy.context.active_object
    fl.name = "NM_Floor"
    m = bpy.data.materials.get("NM_FloorMat") or bpy.data.materials.new("NM_FloorMat")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*srgb(colour), 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = 0.0
    fl.data.materials.append(m)
    return fl


def light(name, kind, loc, rot, energy, size, colour, shape=None):
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    lt = bpy.data.lights.new(name, kind)
    lt.energy = energy
    lt.color = srgb(colour)
    if kind == 'AREA':
        lt.size = size
        if shape:
            lt.shape = shape
    o = bpy.data.objects.new(name, lt)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    return o


def studio(key=900, fill=260, rim=420, back=120):
    world(strength=0.75)
    floor(colour="#252C31", rough=0.5)
    light("NM_Key", 'AREA', (-2.6, -3.4, 3.7), (R(50), 0, R(-37)), key, 2.6, "#FFF3E2")
    light("NM_Fill", 'AREA', (3.4, -2.8, 1.9), (R(76), 0, R(52)), fill, 3.4, "#B9D3DF")
    light("NM_Rim", 'AREA', (1.5, 3.4, 3.1), (R(126), 0, R(158)), rim, 2.0, "#9FD9E8")
    if back:
        light("NM_Back", 'AREA', (-0.4, 3.2, 1.5), (R(100), 0, R(184)), back, 2.4, "#CFE2EA")
    cam = bpy.data.objects.get("NM_Cam")
    if cam:
        bpy.data.objects.remove(cam, do_unlink=True)
    cd = bpy.data.cameras.new("NM_Cam")
    cd.lens = 85
    cam = bpy.data.objects.new("NM_Cam", cd)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def aim(cam, pos, target, ortho=None, lens=85):
    from mathutils import Vector
    cam.location = Vector(pos)
    d = (Vector(target) - Vector(pos))
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    cam.data.type = 'ORTHO' if ortho else 'PERSP'
    if ortho:
        cam.data.ortho_scale = ortho


def shot(path, res=(900, 1240), samples=48):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.filepath = path
    sc.cycles.samples = samples
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    print("SHOT", path)
    return path


def orbit(name, out, res=(800, 1120), samples=48, target_z=1.00, dist=4.3, angle=0.0,
          height=1.10, lens=85, ortho=None):
    cam = bpy.data.objects["NM_Cam"]
    a = R(angle)
    pos = (math.sin(a) * dist, -math.cos(a) * dist, height)
    aim(cam, pos, (0, 0, target_z), ortho, lens)
    return shot(os.path.join(out, name), res, samples)


def turntable(prefix, out, n=6, angles=None, res=(680, 980), samples=40, **kw):
    angles = angles or [0, 60, 120, 180, 240, 300]
    paths = []
    for a in angles:
        p = orbit("%s_%03d" % (prefix, a), out, res, samples, angle=a, **kw)
        paths.append(p)
    return paths


def import_glb(path, name=None, loc=(0, 0, 0), rot_z=0.0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    # the importer leaves a placeholder icosphere for un-named primitives: drop it
    for o in list(new):
        if o.type != 'MESH':
            continue
        mats = [m.name for m in o.data.materials]
        placeholder = (not mats) or mats == ["Material"]
        # authoring leftovers in some cast GLBs: unparented unit-shape placeholders
        if placeholder and (o.name.startswith(("Icosphere", "Cube", "Sphere"))):
            bpy.data.objects.remove(o, do_unlink=True)
    new = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new if o.parent is None]
    holder = bpy.data.objects.new(name or os.path.basename(path), None)
    holder.empty_display_size = 0.3
    bpy.context.scene.collection.objects.link(holder)
    for r in roots:
        r.parent = holder
    holder.location = loc
    holder.rotation_euler = (0, 0, rot_z)
    return holder, new


# name -> (angle, height, distance, target z, lens, ortho scale or None)
SHOT_TABLE = {
    "front":  (0, 0.95, 6.0, 0.96, 85, 2.32),
    "side":   (90, 0.95, 6.0, 0.96, 85, 2.32),
    "back":   (180, 0.95, 6.0, 0.96, 85, 2.32),
    "f34":    (34, 1.10, 4.6, 0.98, 85, None),
    "b34":    (148, 1.10, 4.6, 0.98, 85, None),
    "34":     (34, 1.10, 4.6, 0.98, 85, None),
    "top34":  (38, 2.20, 4.0, 1.05, 85, None),
    "head":   (24, 1.76, 0.80, 1.79, 85, None),
    "headside": (80, 1.78, 0.78, 1.79, 85, None),
    "cowl":   (14, 1.80, 0.60, 1.80, 100, None),
    "feet":   (20, 0.30, 0.90, 0.16, 85, None),
    "hands":  (26, 1.52, 0.90, 1.50, 85, None),
    "torso":  (20, 1.44, 1.60, 1.42, 85, None),
}

if __name__ == "__main__":
    a = argv()
    default_out = os.path.expanduser("~/.capy/artifacts/captain-andre/renders/CAPY-18")
    out = a.get("out", default_out)
    shots = a.get("shots", "front,side,back,f34")
    samples = int(a.get("samples", 40))
    cycles(samples)
    studio()
    for s in shots.split(","):
        ang, h, dist, tz, lens, ortho = SHOT_TABLE.get(s, SHOT_TABLE["f34"])
        orbit(s, out, samples=samples, angle=ang, height=h, dist=dist, target_z=tz,
              lens=lens, ortho=ortho)
    print("DONE", out)
