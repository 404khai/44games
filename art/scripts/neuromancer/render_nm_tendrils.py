"""Renders the Neuromancer's tendril rig for review: the port stowed and open, and the bundle
extended at a contact point 6 m out.

    blender -b art/blender/neuromancer_tendrils.blend -P art/scripts/neuromancer/render_nm_tendrils.py \
        -- --out /tmp/tendrils --samples 10 --width 620 --height 760

There is no GPU on the cloud machine, so EEVEE at the lowest sample count that still reads, and the
script prints its per-frame cost. The wire chain is solved with the same maths the game uses
(`tendril_bundle.gd`): every bone points at the next point of a sagging curve, scaled so the chain
spans the distance.
"""

import argparse
import math
import os
import sys
import time

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(REPO, "art", "scripts", "enemies"))

# The device's own axes after the build: the muzzle looks down -X, up is +Z, the arm is +Y.
# Each view is (camera position, target position, lens), all in metres from the port origin.
VIEWS = {
    "face": ((-0.44, -0.10, 0.09), (0.0, 0.0, 0.0), 50.0),
    "3q": ((-0.34, -0.30, 0.20), (0.0, 0.0, 0.0), 50.0),
    "side": ((0.02, -0.42, 0.14), (0.0, 0.0, 0.0), 50.0),
    "back": ((0.34, -0.22, 0.22), (0.0, 0.0, 0.0), 50.0),
    "wire": ((-0.55, -0.95, 0.35), (-1.35, -0.10, -0.45), 48.0),
    "wide": ((-1.10, -2.30, 0.95), (-2.20, -0.20, -0.85), 38.0),
}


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


def setup(scene, samples, res):
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = samples
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    world = scene.world or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.030, 0.036, 0.042, 1.0)
        bg.inputs[1].default_value = 1.0
    key = bpy.data.lights.new("Light_Key", "SUN")
    key.energy = 3.6
    key.angle = math.radians(4.0)
    key.color = (1.0, 0.96, 0.9)
    obj = bpy.data.objects.new("Light_Key", key)
    obj.rotation_euler = (math.radians(54), 0.0, math.radians(36))
    bpy.context.scene.collection.objects.link(obj)
    rim = bpy.data.lights.new("Light_Rim", "AREA")
    rim.energy = 120.0
    rim.size = 1.6
    rim.color = (0.55, 0.78, 1.0)
    robj = bpy.data.objects.new("Light_Rim", rim)
    robj.location = (-1.2, 1.4, 0.6)
    robj.rotation_euler = (math.radians(64), 0.0, math.radians(-142))
    bpy.context.scene.collection.objects.link(robj)
    fill = bpy.data.lights.new("Light_Fill", "AREA")
    fill.energy = 90.0
    fill.size = 2.0
    fill.color = (0.9, 0.94, 1.0)
    fobj = bpy.data.objects.new("Light_Fill", fill)
    fobj.location = (1.3, -1.1, 0.7)
    fobj.rotation_euler = (math.radians(70), 0.0, math.radians(48))
    bpy.context.scene.collection.objects.link(fobj)
    cam_data = bpy.data.cameras.new("Cam_Shot")
    cam_data.lens = 62.0
    cam = bpy.data.objects.new("Cam_Shot", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def aim(cam, pos, target):
    direction = (Vector(target) - Vector(pos)).normalized()
    cam.location = pos
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()


def set_shutters(rig, opening):
    """opening 0 = sealed, 1 = fully open. The hinge bone's own Y is the hinge axis."""
    for name, sign in (("Port_ShutterA", -1.0), ("Port_ShutterB", 1.0)):
        pb = rig.pose.bones.get(name)
        if pb is None:
            continue
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = Quaternion(Vector((0, 1, 0)), math.radians(104.0) * opening * sign)
        pb.keyframe_insert("rotation_quaternion") if False else None


def solve_wires(rig, reach, splay=0.55, sag=0.34):
    """Point every strand bone at the next point of a sagging curve from the muzzle to `reach`."""
    muzzle = rig.pose.bones.get("Port_Root")
    base = muzzle.matrix.translation if muzzle else Vector((0, 0, 0))
    segments = 0
    for b in rig.pose.bones:
        if b.name.startswith("S1_"):
            segments += 1
    for s in range(1, 5):
        prev = None
        for k in range(segments):
            pb = rig.pose.bones.get("S%d_%02d" % (s, k + 1))
            if pb is None:
                continue
            t0 = k / segments
            t1 = (k + 1) / segments
            p0 = _curve_point(base, reach, splay, sag, t0)
            p1 = _curve_point(base, reach, splay, sag, t1)
            if prev is not None:
                p0 = prev
            direction = (p1 - p0)
            length = direction.length
            if length < 1e-5:
                continue
            rest = pb.bone.length
            m = direction.normalized().to_track_quat('Y', 'Z').to_matrix().to_4x4()
            m.translation = pb.matrix.translation
            pb.matrix = m
            pb.scale = (1.0, length / rest, 1.0)
            prev = p1
    bpy.context.view_layer.update()


def collapse_wires(rig):
    """Every strand bone scaled into nothing at the muzzle: the wires are home in the drum."""
    for pb in rig.pose.bones:
        if pb.name.startswith("S"):
            pb.scale = (0.001, 0.001, 0.001)
            pb.rotation_quaternion = Quaternion()


def _curve_point(base, reach, splay, sag, t):
    forward = Vector((0, -1, 0))
    side = Vector((1, 0, 0))
    return (base + forward * (reach * t) + side * (splay * math.sin(math.pi * t) * t)
            - Vector((0, 0, sag * t * t)))


def main():
    args = argv()
    out = args.get("out", "/tmp/tendrils")
    os.makedirs(out, exist_ok=True)
    scene = bpy.context.scene
    cam = setup(scene, int(args.get("samples", 10)),
                (int(args.get("width", 620)), int(args.get("height", 760))))
    rig = bpy.data.objects.get("TendrilRig")
    ground = bpy.data.meshes.new("Ground")
    ground.from_pydata([(-6, -6, -1.4), (6, -6, -1.4), (6, 6, -1.4), (-6, 6, -1.4)], [],
                       [(0, 1, 2, 3)])
    ground.update()
    gobj = bpy.data.objects.new("Ground", ground)
    bpy.context.scene.collection.objects.link(gobj)
    mat = bpy.data.materials.new("GroundMat")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.14, 0.15, 0.16, 1)
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.78
    ground.materials.append(mat)

    shots = [
        ("stowed", 0.0, 0.0, ("3q", "side", "face", "back")),
        ("open", 1.0, 0.0, ("3q", "face")),
        ("fired", 1.0, 4.4, ("3q", "wire", "wide")),
    ]
    start = time.time()
    count = 0
    for label, opening, reach, views in shots:
        set_shutters(rig, opening)
        for pb in rig.pose.bones:
            pb.rotation_mode = 'QUATERNION'
            pb.rotation_quaternion = Quaternion()
            pb.scale = (1, 1, 1)
        if reach < 0.1:
            collapse_wires(rig)
        else:
            solve_wires(rig, reach)
        bpy.context.view_layer.update()
        for view in views:
            pos, target, lens = VIEWS[view]
            if view in ("wire", "wide"):
                span = 0.30 * reach
                pos = (pos[0], pos[1], pos[2])
                target = (target[0] * span / 1.3, target[1], target[2])
            aim(cam, pos, target)
            cam.data.lens = lens
            path = os.path.join(out, "%s_%s.png" % (label, view))
            scene.render.filepath = path
            bpy.ops.render.render(write_still=True)
            count += 1
            print("shot %s" % path)
    took = time.time() - start
    print("%d shots in %.1fs = %.2f s/frame" % (count, took, took / max(count, 1)))


if __name__ == "__main__":
    main()
