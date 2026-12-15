"""Builds the WARDEN cast's animation Actions, saves art/blender/enemies_animations.blend and
exports the per-archetype animation .glb that Godot imports.

Run inside Blender (5.3), from the repository root:

    blender -b --python art/scripts/build_warden_animations.py -- [options]

Options
    --arch NAME     build one archetype (scout, gunner, marksman, id_officer)
    --only NAME     build a single clip by name (debug)
    --save PATH     .blend with every archetype rig and Action (default art/blender/enemies_animations.blend)
    --no-export     skip the glb export
    --validate      re-evaluate every Action in Blender against the Python forward kinematics
    --report PATH   write a JSON summary of the whole build

The script is re-entrant: it rebuilds every Action from the catalogue each run, so the catalogue
stays the single source of truth. Each archetype is built from `art/scripts/enemies/` (the same
construction kit the models ship from), so the rig in this file is the rig the .glb was skinned to.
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
ENEMIES = os.path.join(HERE, "enemies")
if ENEMIES not in sys.path:
    sys.path.insert(0, ENEMIES)

from sentinel_anim_rig import Poser, mat_to_quat, quat_to_mat  # noqa: E402
from warden_anim_catalogue import ARCHES, PROFILES, clips_for, manifest, state_to_body  # noqa: E402
from warden_anim_rig import apply_warden  # noqa: E402

FPS = 30
ROOT = os.path.dirname(os.path.dirname(HERE))
ANIM_DIR = "game/assets/characters/enemies/%s/animations"
LAYOUT_STEP = 1.4


# --- model kit ------------------------------------------------------------------


def load_kit():
    """Mirror art/scripts/enemies/export_enemies.py: run the construction kit in this namespace."""
    g = globals()
    for name in ("en_lib.py", "en_body.py"):
        g["__file__"] = os.path.join(ENEMIES, name)
        exec(open(os.path.join(ENEMIES, name)).read(), g)
    return g


def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)


def build_cast(kit):
    """One rig per archetype, side by side for the file's own lineup view."""
    rigs = {}
    for i, arch in enumerate(ARCHES):
        rig = kit["build_rig"](arch, kit["SCALE"][arch])
        rig.location.x = (i - (len(ARCHES) - 1) / 2.0) * LAYOUT_STEP
        kit["bind_and_join"](kit["build"](arch), rig, arch)
        rigs[arch] = rig
    bpy.context.view_layer.update()
    return rigs


def rig_maths(arm):
    rest, parent, length = {}, {}, {}
    for bone in arm.data.bones:
        rest[bone.name] = np.array(bone.matrix_local, float)
        parent[bone.name] = bone.parent.name if bone.parent else None
        length[bone.name] = float(bone.length)
    from sentinel_anim_rig import Rig

    return Rig(rest, parent, length)


def armature_of(arch):
    return bpy.data.objects["EN_%s_Rig" % arch.upper()]


# --- action writing -------------------------------------------------------------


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


def _fill(fc, co):
    extra = len(co) // 2 - len(fc.keyframe_points)
    if extra > 0:
        fc.keyframe_points.add(extra)
    fc.keyframe_points.foreach_set("co", co)
    fc.keyframe_points.foreach_set("interpolation", [1] * (len(co) // 2))
    fc.update()


def write_action(arm, name, keys):
    """keys: per-frame {bone: (quat wxyz, loc xyz)}, sampled every frame, linear."""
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

    for pb in arm.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=0, group=pb.name)
    arm.pose.bones["Hips"].keyframe_insert("location", frame=0, group="Hips")

    n = len(keys)
    by_path = {}
    for fc in _fcurves(action):
        by_path.setdefault((fc.data_path, fc.array_index), fc)

    for bone in keys[0]:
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


def sample_clip(rig, profile, clip):
    poser = Poser(rig)
    out = []
    n = clip.frames
    for f in range(n):
        t = (f / n) if clip.loop else (f / max(n - 1, 1))
        body = state_to_body(clip.state(t), profile)
        apply_warden(poser, rig, body)
        pose = {}
        for name in rig.names():
            basis = poser.basis[name]
            pose[name] = (mat_to_quat(basis), basis[:3, 3].copy())
        out.append(pose)
    if clip.loop:
        out.append(dict(out[0]))
    return out


def validate(arm, rig, clip_name, frames):
    scene = bpy.context.scene
    arm.animation_data.action = bpy.data.actions[clip_name]
    if hasattr(arm.animation_data, "action_slot") and bpy.data.actions[clip_name].slots:
        arm.animation_data.action_slot = bpy.data.actions[clip_name].slots[0]
    worst, worst_bone = 0.0, ""
    checked = ("Hips", "Chest", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot")
    for f in (0, len(frames) // 2, len(frames) - 1):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        poser = Poser(rig)
        for bone in rig.names():
            q, loc = frames[f][bone]
            m = np.eye(4)
            m[:3, :3] = quat_to_mat(*q)
            m[:3, 3] = loc
            poser.basis[bone] = m
        for bone in checked:
            err = float(np.linalg.norm(poser.head(bone) - np.array(arm.pose.bones[bone].head)))
            if err > worst:
                worst, worst_bone = err, bone
    return worst, worst_bone


# --- export ---------------------------------------------------------------------


def export_glb(arm, path):
    # the rigs stand in a lineup in the .blend; the animation file is exported at the origin so its
    # armature node sits where the runtime skeleton does
    arm.location = (0.0, 0.0, 0.0)
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            obj.hide_viewport = True
            obj.hide_render = True
    os.makedirs(os.path.dirname(path), exist_ok=True)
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
    print("exported %s  %d clips  %d KiB" % (path, len(_arm_actions(arm)),
                                             os.path.getsize(path) // 1024))


def _arm_actions(arm):
    return [a for a in bpy.data.actions if a.name.startswith(_prefix(arm))]


def _prefix(arm):
    return PROFILES[_arch_of(arm)].key + "_"


def _arch_of(arm):
    key = arm.name.replace("EN_", "").replace("_Rig", "").lower()
    for arch in ARCHES:
        if arch.lower() == key:
            return arch
    raise KeyError(arm.name)


def isolate(keep):
    """Leave one archetype's rig and Actions in the file.

    The four rigs share SkeletonProfileHumanoid bone names, so an ACTIONS export of any one of them
    otherwise picks up all four casts' clips; the file keeps every Action and the export drops the
    others."""
    keep_prefix = PROFILES[keep].key + "_"
    for obj in list(bpy.data.objects):
        if obj.type == "ARMATURE" and _arch_of(obj) != keep:
            bpy.data.objects.remove(obj, do_unlink=True)
    for action in list(bpy.data.actions):
        if not action.name.startswith(keep_prefix):
            bpy.data.actions.remove(action)
    for obj in bpy.data.objects:
        if obj.type == "MESH" and not obj.name.upper().startswith("EN_%s_" % keep.upper()):
            bpy.data.objects.remove(obj, do_unlink=True)


# --- main -----------------------------------------------------------------------


def build_arch(arch, args, rigs):
    profile = PROFILES[arch]
    arm = rigs[arch]
    rig = rig_maths(arm)
    groups = clips_for(arch)
    summary = {}
    worst_all = 0.0
    for group, clips in groups.items():
        summary[group] = []
        for clip in clips:
            if args.only and clip.name != args.only:
                continue
            frames = sample_clip(rig, profile, clip)
            write_action(arm, clip.name, frames)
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
        print("%-11s built %-11s (%d clips)" % (arch, group, len(summary[group])))
    if args.validate:
        print("%-11s worst FK mismatch %.5f m" % (arch, worst_all))
    arm.animation_data.action = None
    return summary


def main(argv):
    parser = argparse.ArgumentParser()
    parser.add_argument("--arch", default=None)
    parser.add_argument("--only", default=None)
    parser.add_argument("--save", default=os.path.join(ROOT, "art/blender/enemies_animations.blend"))
    parser.add_argument("--no-export", action="store_true")
    parser.add_argument("--no-build", action="store_true",
                        help="reuse the rigs already in --save instead of rebuilding the cast")
    parser.add_argument("--validate", action="store_true")
    parser.add_argument("--report", default=None)
    args = parser.parse_args(argv)

    scene = bpy.context.scene
    scene.render.fps = FPS
    arches = [args.arch] if args.arch else list(ARCHES)

    if args.no_build:
        bpy.ops.wm.open_mainfile(filepath=args.save)
        rigs = {a: armature_of(a) for a in arches}
    else:
        kit = load_kit()
        clear_scene()
        kit["palette"]()
        rigs = build_cast(kit)

    summary = {}
    for arch in arches:
        summary[arch] = build_arch(arch, args, rigs)

    if not args.no_build:
        bpy.ops.wm.save_as_mainfile(filepath=args.save)
        print("saved", args.save)

    if not args.no_export:
        for arch in arches:
            if not args.no_build:
                bpy.ops.wm.open_mainfile(filepath=args.save)
                isolate(arch)
            export_glb(armature_of(arch),
                       os.path.join(ROOT, ANIM_DIR % arch, "%s_animations.glb" % arch))
            path = os.path.join(ROOT, ANIM_DIR % arch, "%s_animations.json" % arch)
            with open(path, "w") as fh:
                json.dump(manifest(arch), fh, indent=1)
            print("manifest", path)

    if args.report:
        with open(args.report, "w") as fh:
            json.dump(summary, fh, indent=1)
        print("report", args.report)
    return 0


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    sys.exit(main(args))
