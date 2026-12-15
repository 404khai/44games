"""Studio render rig + turntable/pose shots for the WARDEN cast (EEVEE only)."""
import bpy, os, math
from mathutils import Vector, Euler

R = math.radians
OUT = os.path.expanduser("~/.capy/work/pp1/shots")
os.makedirs(OUT, exist_ok=True)


def engine():
    for e in ('BLENDER_EEVEE_NEXT', 'BLENDER_EEVEE'):
        try:
            bpy.context.scene.render.engine = e
            return e
        except Exception:
            continue
    return bpy.context.scene.render.engine


def srgb(h):
    h = h.lstrip('#')
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def studio():
    sc = bpy.context.scene
    engine()
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'
    sc.render.film_transparent = False
    try:
        sc.eevee.use_raytracing = True
        sc.eevee.ray_tracing_options.resolution_scale = '2'
    except Exception:
        pass
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.look = 'AgX - Punchy' if 'AgX - Punchy' in [l.name for l in bpy.data.scenes[0].view_settings.bl_rna.properties['look'].enum_items] else 'None'
    sc.view_settings.exposure = -0.45
    # world
    w = bpy.data.worlds.get("EN_World") or bpy.data.worlds.new("EN_World")
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (*srgb("#12161A"), 1)
    bg.inputs[1].default_value = 0.32
    sc.world = w
    # floor
    old = bpy.data.objects.get("EN_Floor")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    fl = bpy.context.active_object
    fl.name = "EN_Floor"
    m = bpy.data.materials.get("EN_FloorMat") or bpy.data.materials.new("EN_FloorMat")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*srgb("#2A2F35"), 1)
    b.inputs["Roughness"].default_value = 0.55
    fl.data.materials.append(m)
    # lights
    for name, loc, rot, energy, size, colour in (
            ("EN_Key", (-2.6, -3.4, 3.6), (R(52), 0, R(-37)), 420, 2.6, "#FFF3E2"),
            ("EN_Fill", (3.4, -2.6, 1.9), (R(74), 0, R(52)), 130, 3.2, "#B9D3DF"),
            ("EN_Rim", (1.4, 3.6, 3.0), (R(122), 0, R(160)), 210, 2.0, "#9FD9E8")):
        o = bpy.data.objects.get(name)
        if o:
            bpy.data.objects.remove(o, do_unlink=True)
        lt = bpy.data.lights.new(name, 'AREA')
        lt.energy = energy
        lt.size = size
        lt.color = srgb(colour)
        o = bpy.data.objects.new(name, lt)
        bpy.context.scene.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = rot
    cam = bpy.data.objects.get("EN_Cam")
    if cam:
        bpy.data.objects.remove(cam, do_unlink=True)
    cd = bpy.data.cameras.new("EN_Cam")
    cd.lens = 85
    cam = bpy.data.objects.new("EN_Cam", cd)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def aim(cam, pos, target, ortho=None, lens=85):
    cam.location = Vector(pos)
    d = (Vector(target) - Vector(pos))
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    cam.data.type = 'ORTHO' if ortho else 'PERSP'
    if ortho:
        cam.data.ortho_scale = ortho


def shot(path, res=(900, 1300), samples=24):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    try:
        sc.eevee.taa_render_samples = samples
    except Exception:
        pass
    bpy.ops.render.render(write_still=True)
    return path


def orbit(name, target_z=1.02, dist=4.4, angle=0.0, height=1.15, ortho=None, res=(900, 1300), lens=85):
    cam = bpy.data.objects["EN_Cam"]
    a = R(angle)
    pos = (math.sin(a) * dist, -math.cos(a) * dist, height)
    aim(cam, pos, (0, 0, target_z), ortho, lens)
    return shot(os.path.join(OUT, name), res)
