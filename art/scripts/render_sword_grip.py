"""Hand-on-hilt close-ups and grip proof sheets, straight from the catalogue.

    blender -b art/blender/sentinel.blend --python art/scripts/render_sword_grip.py -- \
        --out /tmp/grip --clips Sentinel_Combat_Idle,Sentinel_Attack_Heavy_Overhead --frames 1 \
        --shots hand,hand_side,hand_top

No Actions needed: the catalogue is evaluated in Python and pushed straight onto the pose bones,
so a pose change can be looked at before it is ever built or exported. The sword is linked out of
sentinel_sword.blend and seated by the same grip transform that Godot uses.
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

from grip_solve import MARKERS  # noqa: E402
from sentinel_anim_catalogue import all_clips, state_to_body  # noqa: E402
from sentinel_anim_rig import (  # noqa: E402
    SWORD_AXIS_FIX,
    Poser,
    Rig,
    apply_body,
    mat_to_quat,
)

ROOT = os.path.dirname(os.path.dirname(HERE))


def rig_from_armature(arm):
    rest, parent, length = {}, {}, {}
    for bone in arm.data.bones:
        rest[bone.name] = np.array(bone.matrix_local, float)
        parent[bone.name] = bone.parent.name if bone.parent else None
        length[bone.name] = float(bone.length)
    return Rig(rest, parent, length)

# Close-ups: the target is the marker the hand holds, the direction is a world direction chosen
# so the camera sits clear of the body (an orthographic camera is happy a metre away and nothing
# occludes a fist that is out in front of the chest).
SHOTS = {
    # hand-frame views: +X across the palm (fingers seen edge-on), -Z the back of the hand,
    # +Y down the fingers (the grip seen end-on)
    "hand": ("Grip", (-0.62, -0.72, 0.30), 1.20, 0.46),
    "hand_side": ("Grip", (-0.95, -0.22, 0.18), 1.20, 0.46),
    "hand_palm": ("Grip", (-0.72, 0.52, -0.45), 1.20, 0.46),
    "hand_45": ("Grip", (-0.86, -0.30, 0.42), 1.20, 0.46),
    "guard": ("Grip", (-0.55, -0.70, 0.45), 1.20, 0.52),
    "support": ("Grip_Support", (-0.72, -0.62, 0.30), 1.20, 0.46),
    "two_hands": ("Grip_Support", (-0.30, -0.92, 0.25), 1.30, 0.68),
}

WIDE = {
    "portrait": (32.0, -2.0, 3.4, 62.0),
    "full": (34.0, -4.0, 4.2, 52.0),
    "full_side": (92.0, -4.0, 4.4, 52.0),
    "full_back": (196.0, -6.0, 4.2, 52.0),
    "blade": (34.0, -6.0, 3.2, 60.0),
}


def clear_helpers():
    for obj in list(bpy.data.objects):
        if obj.name.startswith(("Rig_", "Sword_", "Cam_", "Light_")):
            bpy.data.objects.remove(obj, do_unlink=True)


def setup(scene, res, samples=24):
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
        bg.inputs[0].default_value = (0.045, 0.05, 0.062, 1.0)
        bg.inputs[1].default_value = 1.15
    for name, loc, rot, energy, size, colour in (
        ("Light_Key", (1.4, -1.6, 2.1), (56, 0, 46), 320.0, 1.2, (1.0, 0.97, 0.92)),
        ("Light_Fill", (-1.9, -1.2, 1.5), (70, 0, -58), 160.0, 1.6, (0.82, 0.9, 1.0)),
        ("Light_Rim", (-0.6, 1.9, 1.9), (66, 0, 196), 240.0, 1.4, (0.62, 0.8, 1.0)),
    ):
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.size = size
        data.color = colour
        obj = bpy.data.objects.new(name, data)
        obj.location = loc
        obj.rotation_euler = tuple(math.radians(a) for a in rot)
        scene.collection.objects.link(obj)
    cam_data = bpy.data.cameras.new("Cam_Grip")
    cam = bpy.data.objects.new("Cam_Grip", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    ground = bpy.data.objects.new("Rig_Ground", bpy.data.meshes.new("Rig_Ground"))
    mesh = ground.data
    mesh.from_pydata([(-6, -6, 0), (6, -6, 0), (6, 6, 0), (-6, 6, 0)], [], [(0, 1, 2, 3)])
    mesh.update()
    mat = bpy.data.materials.new("Rig_GroundMat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.16, 0.17, 0.19, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.78
    mesh.materials.append(mat)
    scene.collection.objects.link(ground)
    return cam


def sword_objects():
    path = os.path.join(ROOT, "art/blender/sentinel_sword.blend")
    with bpy.data.libraries.load(path, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith("SentinelSword") or n.startswith("Sw_")]
    objs = []
    for obj in dst.objects:
        if obj:
            bpy.context.scene.collection.objects.link(obj)
            objs.append(obj)
    root = next((o for o in objs if o.name.startswith("SentinelSword")), None)
    for obj in objs:
        if obj is not root and obj.parent is None:
            obj.parent = root
    return root


def apply_pose(arm, rig, body):
    poser = Poser(rig)
    apply_body(poser, rig, body)
    for name in rig.names():
        pb = arm.pose.bones.get(name)
        if pb is None:
            continue
        pb.rotation_mode = "QUATERNION"
        q, loc = mat_to_quat(poser.basis[name]), poser.basis[name][:3, 3]
        pb.rotation_quaternion = q
        if name == "Hips":
            pb.location = loc - rig.rest[name][:3, 3] + rig.rest[name][:3, 3] * 0.0
    bpy.context.view_layer.update()
    return poser


def aim(cam, target, yaw, pitch, dist, lens):
    """Place the camera on a sphere around `target` and look straight at it.

    Orthographic for the tight shots: a close-up of a fist has to be judged on shapes, and a long
    lens at 0.3 m both clips the frame and hides the far side of the grip behind the near fingers.
    """
    y, p = math.radians(yaw), math.radians(pitch)
    offset = Vector((math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p))) * dist
    pos = Vector(target) + offset
    cam.location = pos
    direction = (Vector(target) - pos).normalized()
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.type = "ORTHO" if dist < 1.0 else "PERSP"
    cam.data.ortho_scale = dist * 0.46
    cam.data.lens = lens


def main(argv):
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="/tmp/sword-grip")
    parser.add_argument("--clips", default="Sentinel_Combat_Idle")
    parser.add_argument("--frames", default="1")
    parser.add_argument("--shots", default="hand")
    parser.add_argument("--crop", default="1")
    parser.add_argument("--width", default="900")
    parser.add_argument("--height", default="900")
    args = parser.parse_args(argv)

    scene = bpy.context.scene
    cam = setup(scene, (int(args.width), int(args.height)))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    rig = rig_from_armature(arm)
    sword_root = sword_objects()
    axis_fix = Matrix([list(r) for r in SWORD_AXIS_FIX])
    clips = {c.name: c for group in all_clips().values() for c in group}
    os.makedirs(args.out, exist_ok=True)

    for clip_name in [c.strip() for c in args.clips.split(",") if c.strip()]:
        clip = clips[clip_name]
        for f in [int(x) for x in args.frames.split(",") if x.strip()]:
            t = f / max(clip.frames - 1, 1)
            body = state_to_body(clip.state(t))
            poser = apply_pose(arm, rig, body)
            arm_m = arm.matrix_world
            hand = arm.pose.bones["RightHand"]
            from sentinel_anim_rig import grip_transform

            world = arm_m @ hand.matrix @ Matrix([list(r) for r in grip_transform("R")]) @ axis_fix
            for obj in [sword_root]:
                obj.matrix_world = world
            bpy.context.view_layer.update()
            for shot in [x.strip() for x in args.shots.split(",") if x.strip()]:
                crop_centre = None
                if shot in WIDE:
                    yaw, pitch, dist, lens = WIDE[shot]
                    target = np.array([0.0, 0.0, 1.05 if shot == "portrait" else 1.0])
                    aim(cam, target, yaw, pitch, dist, lens)
                    bpy.context.view_layer.update()
                    from bpy_extras.object_utils import world_to_camera_view
                    w = np.array(world, float)
                    hilt_pt = (w @ np.array([0.0, MARKERS["Grip"], 0.0, 1.0]))[:3]
                    co = world_to_camera_view(scene, cam, Vector(hilt_pt))
                    crop_centre = (co.x, co.y)
                else:
                    marker, direction, dist, scale = SHOTS[shot]
                    w = np.array(world, float)
                    target = (w @ np.array([0.0, MARKERS[marker], 0.0, 1.0]))[:3]
                    hand_m = np.array(arm.matrix_world @ arm.pose.bones["RightHand"].matrix, float)
                    framed = {
                        "hand_x": hand_m[:3, 0],
                        "hand_back": -hand_m[:3, 2],
                        "hand_palm": hand_m[:3, 2],
                        "hand_end": hand_m[:3, 1],
                    }
                    view = (np.array(framed[direction], float) if isinstance(direction, str)
                            else np.array(direction, float))
                    pos = target + view / np.linalg.norm(view) * dist
                    cam.location = Vector(pos)
                    cam.rotation_euler = (Vector(target) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
                    cam.data.type = "ORTHO"
                    cam.data.ortho_scale = scale
                    cam.data.lens = 85.0
                scene.render.filepath = os.path.join(
                    args.out, "%s_%s_%02d.png" % (clip_name, shot, f))
                bpy.ops.render.render(write_still=True)
                if crop_centre is not None and args.crop:
                    # Blender's Python has no PIL: record where the hilt landed and let
                    # art/scripts/crop_grip_sheets.py (system Python + Pillow) cut the proof crops.
                    import json
                    with open(scene.render.filepath + ".crop.json", "w") as fh:
                        json.dump({"cx": crop_centre[0], "cy": crop_centre[1]}, fh)
            print("rendered", clip_name, f)


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
