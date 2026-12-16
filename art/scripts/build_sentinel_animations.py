"""Builds Sentinel's animation Actions, saves art/blender/sentinel_animations.blend and exports
the animation .glb that Godot imports.

Run inside Blender (5.3) with the project's sentinel.blend available:

    blender --python art/scripts/build_sentinel_animations.py -- [options]

Options
    --blend PATH    source rig (default art/blender/sentinel.blend)
    --save PATH     .blend with every Action (default art/blender/sentinel_animations.blend)
    --export PATH   animation .glb (default game/assets/characters/sentinel/animations/sentinel_animations.glb)
    --only NAME     build a single clip by name (debug)
    --no-export     skip the glb export
    --report PATH   write a JSON summary

The script is re-entrant: it rebuilds every Action from the catalogue each run, so the catalogue
stays the single source of truth.
"""

import argparse
import json
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import locomotion_standard as L  # noqa: E402
import sentinel_anim_catalogue as cat  # noqa: E402
from sentinel_anim_catalogue import all_clips, ankle_height, state_to_body  # noqa: E402
from sentinel_anim_rig import (  # noqa: E402
    CapeSim,
    Poser,
    Rig,
    apply_body,
    dump_pose,
    mat_to_quat,
)

FPS = 30
ROOT = os.path.dirname(os.path.dirname(HERE))


def rig_from_armature(arm):
    rest, parent, length = {}, {}, {}
    for bone in arm.data.bones:
        rest[bone.name] = np.array(bone.matrix_local, float)
        parent[bone.name] = bone.parent.name if bone.parent else None
        length[bone.name] = float(bone.length)
    return Rig(rest, parent, length)


def window_context():
    """An override context for bpy.ops when the script runs from a UI timer bridge."""
    wm = bpy.context.window_manager
    if not wm.windows:
        return None
    win = wm.windows[0]
    screen = win.screen
    area = next((a for a in screen.areas if a.type == "VIEW_3D"), screen.areas[0])
    region = area.regions[0]
    view_layer = win.view_layer
    return {"window": win, "screen": screen, "area": area, "region": region,
            "scene": bpy.context.scene, "view_layer": view_layer}


def find_armature():
    for obj in bpy.data.objects:
        if obj.type == "ARMATURE":
            return obj
    raise RuntimeError("no armature in the file")


# --- action writing -----------------------------------------------------------


def _fcurves(action):
    if hasattr(action, "fcurves"):
        try:
            if len(action.fcurves):
                return list(action.fcurves)
        except (AttributeError, TypeError):
            pass
    out = []
    for layer in getattr(action, "layers", []):
        for strip in layer.strips:
            bags = []
            if hasattr(strip, "channelbags"):
                bags = list(strip.channelbags)
            elif hasattr(strip, "channelbag"):
                bags = [strip.channelbag(s) for s in getattr(action, "slots", [])]
            for bag in bags:
                if bag:
                    out.extend(bag.fcurves)
    return out


def write_action(arm, name, frames, keys):
    """keys: list of per-frame {bone: (quat wxyz, loc xyz)}. Linear, sampled every frame."""
    bones = list(keys[0].keys())
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"

    if arm.animation_data is None:
        arm.animation_data_create()
    action = bpy.data.actions.get(name)
    if action is not None:
        bpy.data.actions.remove(action)
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    arm.animation_data.action = action
    if hasattr(arm.animation_data, "action_slot") and getattr(action, "slots", None):
        if len(action.slots) == 0:
            action.slots.new(id_type="OBJECT", name=name)
        arm.animation_data.action_slot = action.slots[0]

    # seed one key per bone so Blender creates the channels and the action's slot
    for pb in arm.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=0, group=pb.name)
    if "Hips" in arm.pose.bones:
        arm.pose.bones["Hips"].keyframe_insert("location", frame=0, group="Hips")

    n = len(keys)
    curves = _fcurves(action)
    by_path = {}
    for fc in curves:
        by_path.setdefault((fc.data_path, fc.array_index), fc)

    for bone in bones:
        if bone not in arm.pose.bones:
            continue
        path = 'pose.bones["%s"].rotation_quaternion' % bone
        prev = None
        quats = []
        for k in keys:
            q = np.array(k[bone][0], float)
            if prev is not None and float(np.dot(q, prev)) < 0.0:
                q = -q
            prev = q
            quats.append(q)
        for i in range(4):
            fc = by_path.get((path, i))
            if fc is None:
                continue
            co = np.empty(n * 2, float)
            co[0::2] = np.arange(n, dtype=float)
            co[1::2] = [q[i] for q in quats]
            _fill(fc, co)
    hips_path = 'pose.bones["Hips"].location'
    for i in range(3):
        fc = by_path.get((hips_path, i))
        if fc is None:
            continue
        co = np.empty(n * 2, float)
        co[0::2] = np.arange(n, dtype=float)
        co[1::2] = [float(k["Hips"][1][i]) for k in keys]
        _fill(fc, co)

    for fc in _fcurves(action):
        fc.update()
    action.use_frame_range = True
    action.frame_start = 0
    action.frame_end = float(n - 1)
    return action


def _fill(fc, co):
    extra = len(co) // 2 - len(fc.keyframe_points)
    if extra > 0:
        fc.keyframe_points.add(extra)
    fc.keyframe_points.foreach_set("co", co)
    fc.keyframe_points.foreach_set("interpolation", [1] * (len(co) // 2))
    fc.update()


# --- pose sampling ------------------------------------------------------------


def sample_clip(rig, clip):
    """Evaluate every frame of a clip (with cape simulation) into per-frame bone bases."""
    poser = Poser(rig)
    cape = CapeSim(rig)
    n = clip.frames
    # settle the cape on the loop start pose first so frame 0 is not a cold start
    first = state_to_body(clip.state(0.0))
    apply_body(poser, rig, first)
    cape.reset(poser)
    for i in range(40):
        apply_body(poser, rig, first)
        cape.step(poser, first, warm=True)
    out = []
    passes = 3 if clip.loop else 1
    wind = clip.cape.get("wind") if isinstance(clip.cape, dict) else None
    for p in range(passes):
        for f in range(n):
            t = (f / n) if clip.loop else (f / max(n - 1, 1))
            body = state_to_body(clip.state(t))
            if wind:
                body.cape_wind = np.array(wind, float)
            apply_body(poser, rig, body)
            cape.step(poser, body)
            if p == passes - 1:
                pose = {}
                dump_pose(poser, rig, pose)
                out.append(pose)
    if clip.loop:
        out.append(dict(out[0]))
    return out


# --- validation ---------------------------------------------------------------


def validate(arm, rig, clip_name, frames):
    """Compare the FK in Python with Blender's evaluation of the same action."""
    from sentinel_anim_rig import quat_to_mat

    scene = bpy.context.scene
    arm.animation_data.action = bpy.data.actions[clip_name]
    if hasattr(arm.animation_data, "action_slot") and bpy.data.actions[clip_name].slots:
        arm.animation_data.action_slot = bpy.data.actions[clip_name].slots[0]
    worst = 0.0
    worst_bone = ""
    checked = ("Hips", "Chest", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot",
               "Cape_L_04", "Cape_OuterR_04")
    for f in (0, len(frames) // 2, len(frames) - 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        poser = Poser(rig)
        for b in rig.names():
            q, loc = frames[f][b]
            m = np.eye(4)
            m[:3, :3] = quat_to_mat(*q)
            m[:3, 3] = loc
            poser.basis[b] = m
        for bone in checked:
            exp = poser.head(bone)
            got = np.array(arm.pose.bones[bone].head)
            err = float(np.linalg.norm(exp - got))
            if err > worst:
                worst, worst_bone = err, bone
    return worst, worst_bone


# --- main ---------------------------------------------------------------------


def _export(args):
    """One .glb with every Action; the armature only, meshes hidden so the depsgraph skips skinning."""
    os.makedirs(os.path.dirname(args.export), exist_ok=True)
    arm = find_armature()
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            obj.hide_viewport = True
    _export_one(arm, args.export)
    print("exported %s  %d clips  %d KiB" % (args.export, len(bpy.data.actions),
                                             os.path.getsize(args.export) // 1024))


def _export_one(arm, path):
    ctx = window_context()
    if ctx:
        with bpy.context.temp_override(**ctx):
            _export_now(arm, path)
    else:
        _export_now(arm, path)


def _export_now(arm, path):
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_bake_animation=True,
        export_anim_single_armature=True,
        export_optimize_animation_size=False,
        export_optimize_animation_keep_anim_armature=True,
        export_force_sampling=True,
        export_frame_range=False,
        export_anim_slide_to_zero=True,
        export_skins=True,
        export_yup=True,
        export_morph=False,
        export_def_bones=False,
    )


def main(argv):
    parser = argparse.ArgumentParser()
    parser.add_argument("--blend", default=os.path.join(ROOT, "art/blender/sentinel.blend"))
    parser.add_argument("--save", default=os.path.join(ROOT, "art/blender/sentinel_animations.blend"))
    parser.add_argument("--export", default=os.path.join(
        ROOT, "game/assets/characters/sentinel/animations/sentinel_animations.glb"))
    parser.add_argument("--only", default=None)
    parser.add_argument("--no-export", action="store_true")
    parser.add_argument("--report", default=None)
    parser.add_argument("--validate", action="store_true")
    args = parser.parse_args(argv)

    bpy.ops.wm.open_mainfile(filepath=args.blend)
    scene = bpy.context.scene
    scene.render.fps = FPS
    arm = find_armature()
    for o in bpy.data.objects:
        o.select_set(False)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    rig = rig_from_armature(arm)

    # the gait is budgeted from the rig it is about to animate, not from a typed copy of it
    _m = L.measure_rig(arm)
    cat.RIG.update(hip=_m["hip"], ankle=_m["ankle"], leg=_m["leg"], hip_x=_m["hip_x"])
    cat.BOOT_X = _m["boot_x"]

    groups = all_clips()
    summary = {}
    worst_all = 0.0
    for group, clips in groups.items():
        summary[group] = []
        for clip in clips:
            if args.only and clip.name != args.only:
                continue
            frames = sample_clip(rig, clip)
            action = write_action(arm, clip.name, clip.frames, frames)
            if args.validate:
                err, bone = validate(arm, rig, clip.name, frames)
                worst_all = max(worst_all, err)
                if err > 0.002:
                    print("  FK MISMATCH %-34s %.4f m at %s" % (clip.name, err, bone))
            summary[group].append({
                "name": clip.name,
                "frames": clip.frames,
                "duration": round((clip.frames if clip.loop else clip.frames - 1) / FPS, 3),
                "loop": clip.loop,
                "tag": clip.tag,
                "events": [[int(f), e] for f, e in clip.frame_events()],
            })
        print("built %s (%d clips)" % (group, len(summary[group])))

    if args.validate:
        print("worst FK mismatch over the set: %.5f m" % worst_all)

    # keep the pose at rest for the saved file
    arm.animation_data.action = None
    bpy.ops.wm.save_as_mainfile(filepath=args.save)
    print("saved", args.save)

    if not args.no_export:
        bpy.ops.wm.open_mainfile(filepath=args.save)
        _export(args)

    if args.report:
        from sentinel_anim_catalogue import manifest

        with open(args.report, "w") as fh:
            json.dump(manifest(), fh, indent=1)
        print("manifest", args.report)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    main(argv)
