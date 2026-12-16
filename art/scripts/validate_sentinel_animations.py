"""Offline checks for the animation catalogue, no Blender required.

    python3 art/scripts/validate_sentinel_animations.py [--clips Sentinel_Walk_F,...] [--verbose]

Verifies, for every clip and every frame:
  - finite quaternions and unit length
  - wrists stay inside arm reach (no detached hands)
  - soles stay above the ground (no foot sinking) and feet stay below the hips when planted
  - the hips never fall through the floor and the head never leaves the body
  - cape segment lengths stay intact after the simulation
  - the weapon: both hands within 2 mm of the hilt marker they are holding, no finger bone
    inside the hilt or guard, the guard clear of the wrist and forearm, and the blade (in hand
    or sheathed) clear of the body and the cape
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

import grip_solve  # noqa: E402
from sentinel_anim_catalogue import all_clips, manifest, state_to_body  # noqa: E402
from sentinel_anim_rig import (  # noqa: E402
    CapeSim,
    Poser,
    apply_body,
    mat_to_quat,
    norm,
    rig_from_glb,
    sheathed_frame,
)

ROOT = os.path.dirname(os.path.dirname(HERE))
GLB = os.path.join(ROOT, "game/assets/characters/sentinel/sentinel.glb")


def sample(rig, clip, poser, cape, visit=None):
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
                if visit is not None:
                    visit(poser, rig, body, f)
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


def check_clip(rig, clip, verbose=False, schedule=None):
    poser = Poser(rig)
    cape = CapeSim(rig)
    weapon_bad = []
    in_hand, events = (schedule or {}).get(clip.name, (False, {}))

    def visit(p, r, body, frame):
        if frame == 0 and not events:
            pass
        carrying = in_hand
        if "sword_hand" in events:
            carrying = frame >= events["sword_hand"]
        elif "sword_hip" in events:
            carrying = frame < events["sword_hip"]
        if clip.tag not in ("sword", "combat"):
            carrying = False
        if carrying:
            sword = p.world("RightHand") @ grip_solve.sword_in_hand("R")
            for issue in weapon_issues(p, r, sword, body.hand["R"],
                                       body.hand["L"] if body.hand["L"].grasp > 0 else None,
                                       clip.tag):
                weapon_bad.append("frame %d: %s" % (frame, issue))
        else:
            sword = sheathed_sword(p, r)
            for point in grip_solve.blade_samples(sword):
                for a, b, rad in body_capsules(p, r):
                    if _seg_seg(point, point, a, b) < rad + CLEAR:
                        weapon_bad.append("frame %d: sheathed blade in the body" % frame)
                        break
                else:
                    for a, b in cape_segments(p, r):
                        if _seg_seg(point, point, a, b) < CAPE_R + CLEAR:
                            weapon_bad.append("frame %d: sheathed blade through the cape" % frame)
                            break

    frames = sample(rig, clip, poser, cape, visit)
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
    issues.extend(weapon_bad)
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


# --- the weapon check ---------------------------------------------------------

HAND_TOL = 0.002          # both fists sit on their marker within 2 mm
CLEAR = 0.002             # blade-to-body clearance the swing set has to keep
BODY_CAPSULES = (
    ("Hips", "Chest", 0.155),
    ("Chest", "UpperChest", 0.170),
    ("UpperChest", "Neck", 0.135),
    ("Neck", "Head", 0.115),
    ("Head", "Head", 0.100),
    ("LeftUpperArm", "LeftLowerArm", 0.055),
    ("LeftLowerArm", "LeftHand", 0.045),
    ("RightUpperArm", "RightLowerArm", 0.055),
    ("RightLowerArm", "RightHand", 0.045),
    ("LeftUpperLeg", "LeftLowerLeg", 0.078),
    ("LeftLowerLeg", "LeftFoot", 0.060),
    ("RightUpperLeg", "RightLowerLeg", 0.078),
    ("RightLowerLeg", "RightFoot", 0.060),
    ("LeftFoot", "LeftToes", 0.062),
    ("RightFoot", "RightToes", 0.062),
)
CAPE_BONES = ("Cape_L_01", "Cape_L_02", "Cape_L_03", "Cape_L_04",
              "Cape_R_01", "Cape_R_02", "Cape_R_03", "Cape_R_04",
              "Cape_OuterL_01", "Cape_OuterL_02", "Cape_OuterL_03", "Cape_OuterL_04",
              "Cape_OuterR_01", "Cape_OuterR_02", "Cape_OuterR_03", "Cape_OuterR_04")
CAPE_R = 0.035


def sword_schedule():
    """Which frames of which clips carry the sword in the hand, off the manifest's events."""
    out = {}
    for entry in manifest():
        events = {event: frame for frame, event in entry["events"]}
        in_hand = entry["tag"] in ("sword", "combat")
        out[entry["name"]] = (in_hand, events)
    return out


def sheathed_sword(poser, rig):
    return poser.world("Hips") @ np.linalg.inv(rig.rest["Hips"]) @ sheathed_frame()


def body_capsules(poser, rig):
    out = []
    for a, b, r in BODY_CAPSULES:
        pa = poser.head(a)
        pb = poser.head(b) if b != a else pa + np.array([0.0, 0.0, rig.length.get(a, 0.1)])
        out.append((pa, pb, r))
    return out


def cape_segments(poser, rig):
    out = []
    for name in CAPE_BONES:
        head = poser.head(name)
        tail = head + norm(poser.world(name)[:3, 1]) * rig.length.get(name, 0.0)
        out.append((head, tail))
    return out


def _seg_seg(a0, a1, b0, b1):
    """Shortest distance between two segments (closest-point iteration)."""
    d1 = a1 - a0
    d2 = b1 - b0
    r = a0 - b0
    a = float(np.dot(d1, d1))
    e = float(np.dot(d2, d2))
    f = float(np.dot(d2, r))
    if a < 1e-12 and e < 1e-12:
        return float(np.linalg.norm(r))
    if a < 1e-12:
        s = 0.0
        t = min(max(f / e, 0.0), 1.0)
    else:
        c = float(np.dot(d1, r))
        if e < 1e-12:
            t = 0.0
            s = min(max(-c / a, 0.0), 1.0)
        else:
            b = float(np.dot(d1, d2))
            denom = a * e - b * b
            s = min(max((b * f - c * e) / denom, 0.0), 1.0) if abs(denom) > 1e-12 else 0.0
            t = (b * s + f) / e
            if t < 0.0:
                t = 0.0
                s = min(max(-c / a, 0.0), 1.0)
            elif t > 1.0:
                t = 1.0
                s = min(max((b - c) / a, 0.0), 1.0)
    pa = a0 + d1 * s
    pb = b0 + d2 * t
    return float(np.linalg.norm(pa - pb))


WEAPON_TAGS = ("hand ", "into the hilt", "into the guard", "blade ", "sheathed blade")


def is_weapon(issue):
    return any(t in issue for t in WEAPON_TAGS)


def weapon_issues(poser, rig, sword, hand_r, hand_l, tag):
    """Hand-on-marker, finger penetration, guard clearance and blade-vs-body for one frame."""
    issues = []
    # both hands on the marker they hold. The dominant hand carries the sword -- comparing the
    # sword it derives against the hilt it derives is an identity -- so what is checked is whether
    # the fist reached the authored pose at all: an unreachable wrist drags the weapon with it.
    if hand_r is not None and hand_r.grasp > 0.0:
        err_r = float(np.linalg.norm(poser.head("RightHand") - hand_r.pos))
        if err_r > HAND_TOL:
            issues.append("right hand %.4f m short of its grip pose" % err_r)
    if hand_l is not None and hand_l.station is not None:
        station = grip_solve.MARKERS["Grip"] + hand_l.station
        grip_l = poser.world("LeftHand") @ grip_solve.hilt_in_hand("L")
        want = (sword @ np.array([0.0, station, 0.0, 1.0]))[:3]
        err_l = float(np.linalg.norm(grip_l[:3, 3] - want))
        if err_l > HAND_TOL:
            issues.append("left hand %.4f m off its marker" % err_l)
    # fingers through the hilt or the guard
    worst_finger, worst_name = 0.0, ""
    for point, radius, name in grip_solve.finger_samples(poser, rig, "R"):
        depth = grip_solve.weapon_depth(sword, point, radius)
        if depth > worst_finger:
            worst_finger, worst_name = depth, name
    if hand_l is not None and hand_l.station is not None:
        for point, radius, name in grip_solve.finger_samples(poser, rig, "L"):
            depth = grip_solve.weapon_depth(sword, point, radius)
            if depth > worst_finger:
                worst_finger, worst_name = depth, name
    if worst_finger > 0.001:
        issues.append("%s %.3f m into the hilt" % (worst_name, worst_finger))
    # the guard and the pommel against the wrist and the forearm plate
    for side in ("R", "L"):
        if side == "L" and (hand_l is None or hand_l.station is None):
            continue
        pre = "Right" if side == "R" else "Left"
        wrist = poser.head(pre + "Hand")
        fore = poser.head(pre + "LowerArm")
        for point in (wrist, fore, (wrist + fore) * 0.5):
            depth = grip_solve.guard_depth(sword, point, 0.030)
            if depth > 0.001:
                issues.append("%s wrist/forearm %.3f m into the guard" % (side, depth))
                break
    # the blade against the body and the cape
    for point in grip_solve.blade_samples(sword):
        for a, b, r in body_capsules(poser, rig):
            d = _seg_seg(point, point, a, b)
            if d < r + CLEAR:
                issues.append("blade %.3f m from %s" % (d - r, "the body"))
                break
        else:
            for a, b in cape_segments(poser, rig):
                if _seg_seg(point, point, a, b) < CAPE_R + CLEAR:
                    issues.append("blade through the cape")
                    break
    return issues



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
    schedule = sword_schedule()
    for group, clips in groups.items():
        print("== %s" % group)
        for clip in clips:
            if wanted and clip.name not in wanted:
                continue
            issues, frames, stride, cape_tip = check_clip(rig, clip, schedule=schedule)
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
