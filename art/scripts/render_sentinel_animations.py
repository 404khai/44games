"""Renders Sentinel's animation set from the built .blend: pose contact sheets, silhouettes and
the sword attachment, all in EEVEE at low sample counts.

    blender --python art/scripts/render_sentinel_animations.py -- \
        --blend art/blender/sentinel_animations.blend --out /tmp/sheets \
        --clips "Sentinel_Walk_F,Sentinel_Run_F" --frames 8 --views 3q,side

Each frame is written as <out>/<clip>/<view>_<frame>.png; contact sheets are tiled afterwards with
ffmpeg (see art/scripts/render_sheets.sh).
"""

import argparse
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from sentinel_anim_catalogue import manifest as catalogue_manifest  # noqa: E402
from sentinel_anim_rig import (  # noqa: E402
    SHEATH_BLADE,
    SHEATH_EDGE,
    SHEATH_GRIP,
    SWORD_AXIS_FIX,
    grip_transform,
)

ROOT = os.path.dirname(os.path.dirname(HERE))

VIEWS = {
    "front": (0.0, 6.0),
    "3q": (38.0, 4.3),
    "side": (90.0, 4.6),
    "back": (180.0, 4.8),
    "3q_back": (140.0, 4.4),
}


def clear_helpers():
    for obj in list(bpy.data.objects):
        if obj.name.startswith(("Rig_", "Sword_", "Cam_", "Light_")):
            bpy.data.objects.remove(obj, do_unlink=True)


def setup_scene(scene, samples=16, res=(440, 620)):
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = samples
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.render.fps = 30
    world = scene.world or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.055, 0.065, 0.08, 1.0)
        bg.inputs[1].default_value = 1.0
    if "Rig_Ground" not in bpy.data.objects:
        mesh = bpy.data.meshes.new("Rig_Ground")
        mesh.from_pydata([(-6, -6, 0), (6, -6, 0), (6, 6, 0), (-6, 6, 0)], [], [(0, 1, 2, 3)])
        mesh.update()
        ground = bpy.data.objects.new("Rig_Ground", mesh)
        bpy.context.collection.objects.link(ground)
        mat = bpy.data.materials.new("Rig_GroundMat")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (0.18, 0.19, 0.2, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.72
        ground.data.materials.append(mat)
    if "Light_Key" not in bpy.data.objects:
        key = bpy.data.lights.new("Light_Key", "SUN")
        key.energy = 4.2
        key.angle = math.radians(3.0)
        key.color = (1.0, 0.96, 0.9)
        obj = bpy.data.objects.new("Light_Key", key)
        obj.rotation_euler = (math.radians(56), 0.0, math.radians(38))
        bpy.context.collection.objects.link(obj)
        rim = bpy.data.lights.new("Light_Rim", "AREA")
        rim.energy = 420.0
        rim.size = 3.0
        rim.color = (0.55, 0.75, 1.0)
        robj = bpy.data.objects.new("Light_Rim", rim)
        robj.location = (-3.2, 3.6, 3.0)
        robj.rotation_euler = (math.radians(64), 0.0, math.radians(-142))
        bpy.context.collection.objects.link(robj)
        fill = bpy.data.lights.new("Light_Fill", "AREA")
        fill.energy = 260.0
        fill.size = 4.0
        fill.color = (0.85, 0.9, 1.0)
        fobj = bpy.data.objects.new("Light_Fill", fill)
        fobj.location = (3.4, -2.8, 2.2)
        fobj.rotation_euler = (math.radians(70), 0.0, math.radians(48))
        bpy.context.collection.objects.link(fobj)
    cam = bpy.data.objects.get("Cam_Shot")
    if cam is None:
        data = bpy.data.cameras.new("Cam_Shot")
        data.lens = 52.0
        cam = bpy.data.objects.new("Cam_Shot", data)
        bpy.context.collection.objects.link(cam)
    scene.camera = cam
    return cam


def aim_camera(cam, yaw_deg, distance, height=1.02, target=(0.0, 0.0, 1.0), lens=52.0):
    yaw = math.radians(yaw_deg)
    tgt = Vector(target)
    pos = Vector((math.sin(yaw) * distance, -math.cos(yaw) * distance, height + 0.28))
    cam.location = pos
    direction = (tgt - pos).normalized()
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens


def sword_objects():
    """Sentinel's sword lives in its own .blend; link a copy for the renders."""
    path = os.path.join(ROOT, "art/blender/sentinel_sword.blend")
    if not os.path.exists(path):
        return []
    names = []
    with bpy.data.libraries.load(path, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith("SentinelSword") or n.startswith("Sw_")]
    for obj in dst.objects:
        if obj and obj.name not in bpy.context.scene.collection.all_objects:
            bpy.context.collection.objects.link(obj)
            names.append(obj)
    return names


def _sword_root(swords):
    """The sword's own root object: everything else in the linked set parents under it."""
    if not swords:
        return None
    root = next((o for o in swords if o.name.startswith("SentinelSword")), None)
    if root is None:
        root = next((o for o in swords if o.parent is None), swords[0])
    for obj in swords:
        if obj is not root and obj.parent is None:
            obj.parent = root
    return root


SWORD_IN_HAND = {
    entry["name"]: entry["group"] == "combat" for entry in catalogue_manifest()
}
# draw and sheathe move the sword mid-clip: the visible mount follows the event frame
SWORD_EVENTS = {
    entry["name"]: {event: frame for frame, event in entry["events"]}
    for entry in catalogue_manifest()
}


def pose_sword(arm, sword_root, in_hand, frame_nodes):
    """Place the sword on the grip or at the hip using the evaluated pose of this frame."""
    hand = arm.pose.bones["RightHand"]
    hips = arm.pose.bones["Hips"]
    arm_m = arm.matrix_world
    axis_fix = Matrix([list(r) for r in SWORD_AXIS_FIX])
    if in_hand:
        g = grip_transform("R")
        world = arm_m @ hand.matrix @ Matrix([list(r) for r in g]) @ axis_fix
    else:
        y_s = SHEATH_BLADE
        z_s = SHEATH_EDGE
        x_s = np.cross(y_s, z_s)
        m = np.eye(4)
        m[:3, 0] = x_s
        m[:3, 1] = y_s
        m[:3, 2] = z_s
        m[:3, 3] = SHEATH_GRIP
        world = arm_m @ hips.matrix @ (Matrix([list(r) for r in np.linalg.inv(arm.data.bones["Hips"].matrix_local)]) @ Matrix([list(r) for r in m]) @ axis_fix)
    for obj in frame_nodes:
        if obj.parent is None:
            obj.matrix_world = world


def render_frames(args, clip_names):
    scene = bpy.context.scene
    cam = setup_scene(scene, samples=args.samples, res=(args.width, args.height))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    swords = sword_objects()
    root = _sword_root(swords)
    frames = int(args.frames)
    for clip in clip_names:
        action = bpy.data.actions.get(clip)
        if action is None:
            print("missing action", clip)
            continue
        arm.animation_data.action = action
        if hasattr(arm.animation_data, "action_slot") and action.slots:
            arm.animation_data.action_slot = action.slots[0]
        events = SWORD_EVENTS.get(clip, {})
        in_hand = SWORD_IN_HAND.get(clip, False)
        start, end = int(action.frame_start), int(action.frame_end)
        for i in range(frames):
            f = start + round((end - start) * (i / max(frames - 1, 1)))
            scene.frame_set(f)
            bpy.context.view_layer.update()
            if "sword_hand" in events:
                in_hand = f >= events["sword_hand"]
            elif "sword_hip" in events:
                in_hand = f < events["sword_hip"]
            if root:
                pose_sword(arm, root, in_hand, [root])
            for view in args.views.split(","):
                yaw, dist = VIEWS[view]
                aim_camera(cam, yaw, dist)
                out_dir = os.path.join(args.out, clip)
                os.makedirs(out_dir, exist_ok=True)
                scene.render.filepath = os.path.join(out_dir, "%s_%02d.png" % (view, i))
                bpy.ops.render.render(write_still=True)
        print("rendered", clip, "hand" if in_hand else "hip")


def render_silhouettes(args, clip_names):
    scene = bpy.context.scene
    cam = setup_scene(scene, samples=8, res=(args.width, args.height))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    world = scene.world
    bg = world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.94, 0.95, 0.96, 1.0)
    bg.inputs[1].default_value = 1.6
    for light in [o for o in bpy.data.objects if o.name.startswith("Light_")]:
        bpy.data.objects.remove(light, do_unlink=True)
    ground = bpy.data.objects.get("Rig_Ground")
    if ground:
        bpy.data.objects.remove(ground, do_unlink=True)
    black = bpy.data.materials.new("Rig_Black")
    black.use_nodes = True
    nt = black.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    emit.inputs[0].default_value = (0.02, 0.02, 0.03, 1.0)
    nt.links.new(emit.outputs[0], out.inputs[0])
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 2.0
    for obj in bpy.data.objects:
        if obj.type == "MESH" and not obj.name.startswith("Rig_"):
            for slot in obj.material_slots:
                slot.material = black
    frames = int(args.frames)
    for clip in clip_names:
        action = bpy.data.actions.get(clip)
        if action is None:
            continue
        arm.animation_data.action = action
        if hasattr(arm.animation_data, "action_slot") and action.slots:
            arm.animation_data.action_slot = action.slots[0]
        start, end = int(action.frame_start), int(action.frame_end)
        for i in range(frames):
            f = start + round((end - start) * (i / max(frames - 1, 1)))
            scene.frame_set(f)
            bpy.context.view_layer.update()
            aim_camera(cam, 0.0, 4.6, height=1.0, lens=58.0)
            out_dir = os.path.join(args.out, clip)
            os.makedirs(out_dir, exist_ok=True)
            scene.render.filepath = os.path.join(out_dir, "sil_%02d.png" % i)
            bpy.ops.render.render(write_still=True)
        print("silhouette", clip)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--blend", default=os.path.join(ROOT, "art/blender/sentinel_animations.blend"))
    parser.add_argument("--out", default="/tmp/sentinel-anim")
    parser.add_argument("--clips", default="Sentinel_Walk_F")
    parser.add_argument("--frames", default="8")
    parser.add_argument("--views", default="3q")
    parser.add_argument("--width", default="440")
    parser.add_argument("--height", default="620")
    parser.add_argument("--samples", default="16")
    parser.add_argument("--silhouette", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    args.width, args.height, args.samples = int(args.width), int(args.height), int(args.samples)

    bpy.ops.wm.open_mainfile(filepath=args.blend)
    clear_helpers()
    clips = [c.strip() for c in args.clips.split(",") if c.strip()]
    if args.silhouette:
        render_silhouettes(args, clips)
    else:
        render_frames(args, clips)


if __name__ == "__main__":
    main()
