"""Renders the Neuromancer's animation set from the built .blend: pose sheets with the kit in hand,
so the deck, the tablet and the dagger can be checked against the pose that holds them.

    blender --python art/scripts/render_neuromancer_animations.py -- \
        --clips "Neuromancer_Deck_Work,Neuromancer_Dagger_Slash" --frames 6 --views 3q,side \
        --out /tmp/nm-sheets

Each frame is written as <out>/<clip>/<view>_<frame>.png. There is no GPU on the build machine, so
EEVEE is used at the lowest sample count that still reads, and the script prints its per-frame cost.
"""

import argparse
import math
import os
import sys
import time

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from neuromancer_anim_catalogue import state_to_body  # noqa: E402
from neuromancer_anim_rig import (  # noqa: E402
    Rig,
    dagger_grip,
    deck_rel,
    tablet_rel,
    frame_lerp,
)

ROOT = os.path.dirname(os.path.dirname(HERE))

# view -> (yaw degrees, camera distance, camera height, target height)
VIEWS = {
    "front": (0.0, 5.2, 1.32, 1.02),
    "3q": (38.0, 4.6, 1.30, 1.02),
    "side": (90.0, 4.8, 1.30, 1.02),
    "back": (180.0, 5.0, 1.30, 1.02),
    "3q_back": (145.0, 4.7, 1.30, 1.02),
    "close": (26.0, 2.6, 1.55, 1.25),
    "close_side": (74.0, 2.4, 1.50, 1.25),
    "pov": (10.0, 1.9, 1.95, 1.28),
}

PROPS = {
    "deck": ("game/assets/props/cyberdeck/cyberdeck.glb", "Cyberdeck"),
    "tablet": ("game/assets/props/tablet/tablet.glb", "Tablet"),
    "dagger": ("game/assets/weapons/dagger/dagger.glb", "Dagger"),
}


def clear_helpers():
    for obj in list(bpy.data.objects):
        if obj.name.startswith(("Rig_", "Cam_", "Light_")):
            bpy.data.objects.remove(obj, do_unlink=True)


def setup_scene(scene, samples=12, res=(460, 640)):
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
        bg.inputs[0].default_value = (0.035, 0.042, 0.05, 1.0)
        bg.inputs[1].default_value = 1.0
    if "Rig_Ground" not in bpy.data.objects:
        mesh = bpy.data.meshes.new("Rig_Ground")
        mesh.from_pydata([(-8, -8, 0), (8, -8, 0), (8, 8, 0), (-8, 8, 0)], [], [(0, 1, 2, 3)])
        mesh.update()
        ground = bpy.data.objects.new("Rig_Ground", mesh)
        bpy.context.collection.objects.link(ground)
        mat = bpy.data.materials.new("Rig_GroundMat")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (0.16, 0.17, 0.18, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.74
        ground.data.materials.append(mat)
    if "Light_Key" not in bpy.data.objects:
        key = bpy.data.lights.new("Light_Key", "SUN")
        key.energy = 4.0
        key.angle = math.radians(3.0)
        key.color = (1.0, 0.96, 0.9)
        obj = bpy.data.objects.new("Light_Key", key)
        obj.rotation_euler = (math.radians(56), 0.0, math.radians(38))
        bpy.context.collection.objects.link(obj)
        rim = bpy.data.lights.new("Light_Rim", "AREA")
        rim.energy = 380.0
        rim.size = 3.0
        rim.color = (0.55, 0.78, 1.0)
        robj = bpy.data.objects.new("Light_Rim", rim)
        robj.location = (-3.2, 3.6, 3.0)
        robj.rotation_euler = (math.radians(64), 0.0, math.radians(-142))
        bpy.context.collection.objects.link(robj)
        fill = bpy.data.lights.new("Light_Fill", "AREA")
        fill.energy = 240.0
        fill.size = 4.0
        fill.color = (0.88, 0.93, 1.0)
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


def aim_camera(cam, yaw_deg, distance, height=1.02, target=(0.0, 0.0, 1.02), lens=52.0):
    yaw = math.radians(yaw_deg)
    tgt = Vector(target)
    pos = Vector((math.sin(yaw) * distance, -math.cos(yaw) * distance, height))
    cam.location = pos
    direction = (tgt - pos).normalized()
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens


def instanced_props():
    """Each prop once, imported from the shipped GLB (the same file the engine loads)."""
    out = {}
    for key, (rel, root_name) in PROPS.items():
        existing = bpy.data.objects.get(root_name)
        if existing is None:
            bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, rel))
            existing = bpy.data.objects.get(root_name)
        out[key] = existing
    return out


def rig_from_armature(arm):
    rest, parent, length = {}, {}, {}
    for bone in arm.data.bones:
        rest[bone.name] = np.array(bone.matrix_local, float)
        parent[bone.name] = bone.parent.name if bone.parent else None
        length[bone.name] = float(bone.length)
    return Rig(rest, parent, length)


def _np(m):
    return np.array([[m[i][j] for j in range(4)] for i in range(4)], float)


def _mat(m):
    return Matrix([[float(m[i][j]) for j in range(4)] for i in range(4)])


def place_props(arm, props, rig, blend, show):
    """Put each device where the clip's own device blend says it is this frame."""
    arm_m = _np(arm.matrix_world)

    def bone(name):
        return arm_m @ _np(arm.pose.bones[name].matrix)

    dock_rel, station_rel = deck_rel(rig)
    holster_rel, hand_rel = tablet_rel(rig)
    deck = frame_lerp(bone("Deck_Dock") @ dock_rel, bone("Deck_Deploy") @ station_rel,
                      blend["deck"])
    tablet = frame_lerp(bone("Tablet_Holster") @ holster_rel,
                        bone("LeftHand") @ hand_rel, blend["tablet"])
    dagger = bone("RightHand") @ dagger_grip("R")
    for key, world in (("deck", deck), ("tablet", tablet), ("dagger", dagger)):
        obj = props.get(key)
        if obj is None:
            continue
        obj.matrix_world = _mat(world)
        obj.hide_render = key not in show


def render_frames(args, clip_names):
    scene = bpy.context.scene
    cam = setup_scene(scene, samples=args.samples, res=(args.width, args.height))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    rig = rig_from_armature(arm)
    props = instanced_props()
    frames = int(args.frames)
    start_time = time.time()
    shots = 0
    for clip in clip_names:
        action = bpy.data.actions.get(clip)
        if action is None:
            print("missing action", clip)
            continue
        arm.animation_data.action = action
        if hasattr(arm.animation_data, "action_slot") and action.slots:
            arm.animation_data.action_slot = action.slots[0]
        start, end = int(action.frame_start), int(action.frame_end)
        for i in range(frames):
            f = start + round((end - start) * (i / max(frames - 1, 1)))
            scene.frame_set(f)
            bpy.context.view_layer.update()
            t = (f / (end + 1)) if end else 0.0
            entry = next((e for g in catalogue().values() for e in g if e.name == clip), None)
            state = entry.state(t) if entry is not None else {}
            body = state_to_body(state) if state else None
            blend = {
                "deck": body.deck_pos if body else 0.0,
                "tablet": body.tablet_blend if body else 0.0,
            }
            show = {"deck"} if (body and body.deck_pos > 0.01) else set()
            if body and body.tablet_blend > 0.01:
                show.add("tablet")
            if clip.startswith("Neuromancer_Dagger") or "Dagger" in clip:
                show.add("dagger")
            place_props(arm, props, rig, blend, show)
            for view in args.views.split(","):
                yaw, dist, cam_z, tgt_z = VIEWS[view]
                aim_camera(cam, yaw, dist, height=cam_z, target=(0.0, 0.0, tgt_z))
                out_dir = os.path.join(args.out, clip)
                os.makedirs(out_dir, exist_ok=True)
                scene.render.filepath = os.path.join(out_dir, "%s_%02d.png" % (view, i))
                bpy.ops.render.render(write_still=True)
                shots += 1
        print("rendered", clip)
    took = time.time() - start_time
    print("%d frames in %.1fs = %.2f s/frame at %dx%d (%d EEVEE samples)"
          % (shots, took, took / max(shots, 1), args.width, args.height, args.samples))


_catalogue = None


def catalogue():
    global _catalogue
    if _catalogue is None:
        from neuromancer_anim_catalogue import all_clips

        _catalogue = all_clips()
    return _catalogue


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--blend",
                        default=os.path.join(ROOT, "art/blender/neuromancer_animations.blend"))
    parser.add_argument("--out", default="/tmp/nm-anim")
    parser.add_argument("--clips", default="Neuromancer_Idle")
    parser.add_argument("--frames", default="8")
    parser.add_argument("--views", default="3q")
    parser.add_argument("--width", default="460")
    parser.add_argument("--height", default="640")
    parser.add_argument("--samples", default="12")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    args.width, args.height, args.samples = int(args.width), int(args.height), int(args.samples)

    bpy.ops.wm.open_mainfile(filepath=args.blend)
    clear_helpers()
    clips = [c.strip() for c in args.clips.split(",") if c.strip()]
    render_frames(args, clips)


if __name__ == "__main__":
    main()
