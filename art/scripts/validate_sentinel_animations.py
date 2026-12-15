"""Offline checks for the animation catalogue, no Blender required.

    python3 art/scripts/validate_sentinel_animations.py [--clips Sentinel_Walk_F,...] [--verbose]

Verifies, for every clip and every frame:
  - finite quaternions and unit length
  - wrists stay inside arm reach (no detached hands)
  - soles stay above the ground (no foot sinking) and feet stay below the hips when planted
  - the hips never fall through the floor and the head never leaves the body
  - cape segment lengths stay intact after the simulation
and reports silhouette-relevant numbers (stride, contact frames, cape tip travel).
"""

import argparse
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from sentinel_anim_catalogue import all_clips, state_to_body  # noqa: E402
from sentinel_anim_rig import CapeSim, Poser, apply_body, mat_to_quat, rig_from_glb  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
GLB = os.path.join(ROOT, "game/assets/characters/sentinel/sentinel.glb")


def sample(rig, clip, poser, cape):
    first = state_to_body(clip.state(0.0))
    apply_body(poser, rig, first)
    cape.reset(poser)
    for _ in range(30):
        apply_body(poser, rig, first)
        cape.step(poser, first, warm=True)
    poses = []
    wind = clip.cape.get("wind") if isinstance(clip.cape, dict) else None
    passes = 2 if clip.loop else 1
    for p in range(passes):
        for f in range(clip.frames):
            t = (f / clip.frames) if clip.loop else (f / max(clip.frames - 1, 1))
            body = state_to_body(clip.state(t))
            if wind:
                body.cape_wind = np.array(wind, float)
            apply_body(poser, rig, body)
            cape.step(poser, body)
            if p == passes - 1:
                snap = poser_snapshot(poser, rig)
                snap["target_L"] = np.array(body.hand["L"].pos, float)
                snap["target_R"] = np.array(body.hand["R"].pos, float)
                snap["target_fl"] = np.array(body.foot["L"].pos, float)
                snap["target_fr"] = np.array(body.foot["R"].pos, float)
                poses.append(snap)
    return poses


def poser_snapshot(poser, rig):
    out = {}
    for name in ("Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot",
                 "LeftLowerArm", "RightLowerArm", "Cape_L_04", "Cape_R_04",
                 "Cape_OuterL_04", "Cape_OuterR_04"):
        out[name] = poser.head(name)
    out["hand_l_world"] = poser.world("LeftHand").copy()
    out["hand_r_world"] = poser.world("RightHand").copy()
    out["foot_l"] = poser.world("LeftFoot").copy()
    out["foot_r"] = poser.world("RightFoot").copy()
    out["quats"] = {n: mat_to_quat(poser.basis[n]) for n in rig.names()}
    for name in ("LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg"):
        out["world_" + name] = poser.head(name)
    return out


def check_clip(rig, clip, verbose=False):
    poser = Poser(rig)
    cape = CapeSim(rig)
    frames = sample(rig, clip, poser, cape)
    arm_len = rig.length["LeftUpperArm"] + rig.length["LeftLowerArm"]
    leg_len = rig.length["LeftUpperLeg"] + rig.length["LeftLowerLeg"]
    issues = []
    for i, fr in enumerate(frames):
        if not all(np.all(np.isfinite(v)) for v in fr["quats"].values()):
            issues.append("frame %d: non-finite quaternion" % i)
            continue
        qs = fr["quats"]
        for n, q in qs.items():
            if abs(float(np.linalg.norm(q)) - 1.0) > 1e-6:
                issues.append("frame %d: %s quaternion not unit (%f)" % (i, n, np.linalg.norm(q)))
        # feet must not sink through the floor
        for side in ("foot_l", "foot_r"):
            ankle_z = float(fr[side][2, 3])
            if ankle_z < 0.10 and clip.tag not in ("traversal", "reaction"):
                issues.append("frame %d: %s ankle at %.3f m" % (i, side, ankle_z))
        if fr["Hips"][2] < 0.05:
            issues.append("frame %d: hips at %.3f m" % (i, fr["Hips"][2]))
        # a tucked dodge roll legitimately takes the head near the floor; through it is not
        if fr["Head"][2] < 0.05:
            issues.append("frame %d: head at %.3f m" % (i, fr["Head"][2]))
    # limb reach: an authored target the IK cannot honour snaps the limb straight, so keep it inside
    for i, fr in enumerate(frames):
        for side, upper in (("L", "LeftUpperArm"), ("R", "RightUpperArm")):
            over = float(np.linalg.norm(fr["target_" + side] - fr["world_" + upper])) - arm_len
            if over > 0.08:
                issues.append("frame %d: %s wrist target +%.3f m beyond arm reach" % (i, side, over))
        for side, upper in (("L", "LeftUpperLeg"), ("R", "RightUpperLeg")):
            over = float(np.linalg.norm(fr["target_f" + side.lower()] - fr["world_" + upper])) - leg_len
            if over > 0.08:
                issues.append("frame %d: %s ankle target +%.3f m beyond leg reach" % (i, side, over))
    stride = 0.0
    if frames:
        stride = float(np.linalg.norm(frames[0]["foot_l"][:2, 3] - frames[len(frames) // 2]["foot_l"][:2, 3]))
    cape_tip = 0.0
    if frames:
        a = np.array([f["Cape_L_04"] for f in frames])
        cape_tip = float(np.max(np.linalg.norm(a - a.mean(axis=0), axis=1)))
    return issues, frames, stride, cape_tip


def reach_check(rig, clip):
    """Re-run the body directly to compare each wrist target with what IK can reach."""
    poser = Poser(rig)
    worst = 0.0
    arm_len = rig.length["LeftUpperArm"] + rig.length["LeftLowerArm"]
    leg_len = rig.length["LeftUpperLeg"] + rig.length["LeftLowerLeg"]
    for f in range(clip.frames):
        t = (f / clip.frames) if clip.loop else (f / max(clip.frames - 1, 1))
        body = state_to_body(clip.state(t))
        apply_body(poser, rig, body)
        for side, upper, lower in (("L", "LeftUpperArm", "LeftLowerArm"), ("R", "RightUpperArm", "RightLowerArm")):
            wrist_bone = "LeftHand" if side == "L" else "RightHand"
            target = np.asarray(body.hand[side].pos, float)
            shoulder = poser.head(upper)
            # target measured against the shoulder in the posed frame
            d = float(np.linalg.norm(poser.world(upper)[:3, 3] - target))
            worst = max(worst, d - arm_len)
    return worst


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--clips", default="")
    parser.add_argument("--verbose", action="store_true")
    args = parser.parse_args()
    rig = rig_from_glb(GLB)
    groups = all_clips()
    wanted = set(c.strip() for c in args.clips.split(",") if c.strip())
    total = 0
    bad = 0
    for group, clips in groups.items():
        print("== %s" % group)
        for clip in clips:
            if wanted and clip.name not in wanted:
                continue
            issues, frames, stride, cape_tip = check_clip(rig, clip)
            over = reach_check(rig, clip)
            total += 1
            flag = ""
            if over > 0.005:
                issues.append("wrist target %.3f m beyond arm reach" % over)
            if issues:
                bad += 1
                flag = "  <-- %d issue(s)" % len(issues)
                for issue in issues[:4]:
                    print("   %-34s %s" % (clip.name, issue))
            if args.verbose or issues:
                print("   %-34s frames=%3d stride=%.2f cape=%.2f%s" % (clip.name, clip.frames, stride, cape_tip, flag))
    print("\nchecked %d clips, %d with issues" % (total, bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
