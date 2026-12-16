"""Render the four researched walk poses (contact, down, passing, up) out of a built cycle.

The locomotion pass is checked against `docs/animation-references/frames/`, so this renders the
same four instants the reference breakdown names, from the same side view, at the same aspect, so
the two can be composited side by side without any rescaling:

    blender -b art/blender/sentinel_animations.blend \
        --python art/scripts/render_locomotion_sheets.py -- \
        --clips Sentinel_Walk_F --out renders/<code>/poses

No GPU on the cloud box: EEVEE runs on llvmpipe, one still per pose, so the cost is per frame
(measured ~6 s at 440x620 with 8 samples on 4 vCPU).
"""

import argparse
import os
import sys

import bpy
from mathutils import Vector

# The researched instants, as a fraction of one cycle, straight off the reference breakdown's own
# spacing (contact 1, down 4, passing 7, up 10 of a 24-frame cycle): heel strike, the down pose where
# the pelvis is lowest, the passing pose where the swing knee comes level, and the up pose at the top
# of the rise. 0.42 and 0.62 are not those instants - they are a quarter cycle late, so two of the
# four sheets were showing a different pose than they claimed.
POSES = (("contact", 0.0), ("down", 0.125), ("passing", 0.25), ("up", 0.375))


def setup_scene(scene, samples=8, res=(440, 620)):
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = samples
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    world = scene.world
    if world is None:
        world = bpy.data.worlds.new("sheet")
        scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.22, 0.23, 0.25, 1.0)
        bg.inputs[1].default_value = 1.0
    # a floor so the contact pose can be read against a ground line
    if "sheet_floor" not in bpy.data.objects:
        mesh = bpy.data.meshes.new("sheet_floor")
        verts = [(-4, -4, 0), (4, -4, 0), (4, 4, 0), (-4, 4, 0)]
        mesh.from_pydata(verts, [], [(0, 1, 2, 3)])
        floor = bpy.data.objects.new("sheet_floor", mesh)
        scene.collection.objects.link(floor)
        mat = bpy.data.materials.new("sheet_floor_mat")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.30, 0.31, 0.33, 1.0)
            bsdf.inputs["Roughness"].default_value = 1.0
        floor.data.materials.append(mat)
    cam_data = bpy.data.cameras.new("sheet_cam")
    cam = bpy.data.objects.new("sheet_cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def aim(cam, scene, distance=4.6, height=1.05, target_z=1.0):
    """Straight-on side view: the walk is a sagittal-plane cycle, so the camera goes on -X."""
    cam.location = Vector((-distance, 0.0, height))
    direction = Vector((0.0, 0.0, target_z)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 68.0
    scene.render.resolution_x = 440
    scene.render.resolution_y = 620


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--blend", default=None)
    parser.add_argument("--clips", default="")
    parser.add_argument("--out", default="/tmp/sheets")
    parser.add_argument("--samples", default="8")
    parser.add_argument("--distance", default="4.6")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    if args.blend:
        bpy.ops.wm.open_mainfile(filepath=args.blend)
    scene = bpy.context.scene
    cam = setup_scene(scene, samples=int(args.samples))
    aim(cam, scene, distance=float(args.distance))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    clips = [c.strip() for c in args.clips.split(",") if c.strip()]
    for clip in clips:
        action = bpy.data.actions.get(clip)
        if action is None:
            print("missing action", clip)
            continue
        arm.animation_data.action = action
        if hasattr(arm.animation_data, "action_slot") and action.slots:
            arm.animation_data.action_slot = action.slots[0]
        start, end = int(action.frame_start), int(action.frame_end)
        span = max(1, end - start)
        out_dir = os.path.join(args.out, clip)
        os.makedirs(out_dir, exist_ok=True)
        for name, phase in POSES:
            f = start + round(span * phase)
            scene.frame_set(f)
            bpy.context.view_layer.update()
            scene.render.filepath = os.path.join(out_dir, "%s.png" % name)
            bpy.ops.render.render(write_still=True)
            print("rendered", clip, name, "frame", f)


if __name__ == "__main__":
    main()
