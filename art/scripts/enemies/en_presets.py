"""Preset looks for validation renders: exterior haze and facility interior.

Values mirror docs/style-guide.md §3.2 (AgX, contrast, fog, sun) so the cast is judged
in the light it ships in, not on a black turntable.
"""
import bpy, os
from mathutils import Vector

R = __import__("math").radians


def srgb(h):
    h = h.lstrip('#')
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def _clear(names):
    for n in names:
        o = bpy.data.objects.get(n)
        if o:
            bpy.data.objects.remove(o, do_unlink=True)


def _mat(name, hexc, rough=0.6, metal=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*srgb(hexc), 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


def _ground(hexc, size=120):
    _clear(["EN_Ground"])
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, 0))
    g = bpy.context.active_object
    g.name = "EN_Ground"
    g.data.materials.append(_mat("EN_GroundMat", hexc, 0.72))


def _volume(density, colour, aniso=0.45, size=(90, 90, 34)):
    _clear(["EN_Fog"])
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, size[2] / 2 - 1))
    v = bpy.context.active_object
    v.name = "EN_Fog"
    v.scale = size
    m = bpy.data.materials.get("EN_FogMat") or bpy.data.materials.new("EN_FogMat")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != 'OUTPUT_MATERIAL':
            nt.nodes.remove(n)
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Density"].default_value = density
    vol.inputs["Color"].default_value = (*srgb(colour), 1)
    vol.inputs["Anisotropy"].default_value = aniso
    out = nt.nodes.get("Material Output")
    nt.links.new(vol.outputs["Volume"], out.inputs["Volume"])
    v.data.materials.append(m)
    v.visible_shadow = False
    return v


def _world(top, horizon, ground, strength=0.6):
    w = bpy.data.worlds.get("EN_PresetWorld") or bpy.data.worlds.new("EN_PresetWorld")
    w.use_nodes = True
    nt = w.node_tree
    for n in list(nt.nodes):
        if n.type != 'OUTPUT_WORLD':
            nt.nodes.remove(n)
    coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    bg = nt.nodes.new("ShaderNodeBackground")
    out = nt.nodes.get("World Output")
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[0].color = (*srgb(ground), 1)
    ramp.color_ramp.elements[1].position = 0.52
    ramp.color_ramp.elements[1].color = (*srgb(horizon), 1)
    e = ramp.color_ramp.elements.new(0.85)
    e.color = (*srgb(top), 1)
    nt.links.new(coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = strength
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    bpy.context.scene.world = w


def _cam(lens=50):
    _clear(["EN_ShotCam"])
    cd = bpy.data.cameras.new("EN_ShotCam")
    cd.lens = lens
    cam = bpy.data.objects.new("EN_ShotCam", cd)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def _sun(energy, hexc, pitch, yaw=0.0):
    _clear(["EN_Sun"])
    lt = bpy.data.lights.new("EN_Sun", 'SUN')
    lt.energy = energy
    lt.color = srgb(hexc)
    lt.angle = R(2.0)
    o = bpy.data.objects.new("EN_Sun", lt)
    bpy.context.scene.collection.objects.link(o)
    o.rotation_euler = (R(pitch), 0, R(yaw))
    return o


def _grade(exposure, contrast=1.35):
    sc = bpy.context.scene
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.exposure = exposure
    sc.view_settings.look = 'AgX - Medium High Contrast' if 'AgX - Medium High Contrast' in \
        [l.name for l in sc.view_settings.bl_rna.properties['look'].enum_items] else 'None'
    try:
        sc.eevee.use_volumetric_shadows = True
        sc.eevee.volumetric_tile_size = '8'
        sc.eevee.volumetric_samples = 48
        sc.eevee.use_raytracing = True
    except Exception:
        pass


def exterior_haze():
    """Island by day: marine haze, cool key from behind-left, teal sky."""
    _world("#4F7690", "#A9C4D3", "#26343D", 0.6)
    _ground("#6B7177")
    _volume(0.0085, "#D3E0E8", 0.45, (120, 120, 16))
    _sun(2.8, "#FFF0DC", -34, -20)
    _grade(0.92)
    return _cam(50)


def interior_facility():
    """Dark interior: no sun, hard practical downlights, heavy haze."""
    _world("#050607", "#0A0F12", "#050607", 0.25)
    _ground("#34383D")
    _volume(0.020, "#E1E8EC", 0.6, (80, 80, 14))
    _clear(["EN_Practical_A", "EN_Practical_B", "EN_Practical_C"])
    # white work light over the line, one saturated cyan practical for the graphic kick
    for name, loc, rot, energy, size, colour in (
            ("EN_Practical_A", (0, -2.0, 4.4), (0, 0, 0), 900, 3.0, "#EAF2F5"),
            ("EN_Practical_B", (-3.2, 1.4, 3.6), (R(24), 0, R(-28)), 420, 2.0, "#22E0D6"),
            ("EN_Practical_C", (3.4, 1.0, 3.2), (R(20), 0, R(34)), 260, 2.0, "#3A4249")):
        lt = bpy.data.lights.new(name, 'AREA')
        lt.energy = energy
        lt.size = size
        lt.color = srgb(colour)
        o = bpy.data.objects.new(name, lt)
        bpy.context.scene.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = rot
    _grade(1.2)
    return _cam(50)


def frame(cam, pos, target, lens=50):
    cam.location = Vector(pos)
    d = Vector(target) - Vector(pos)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
