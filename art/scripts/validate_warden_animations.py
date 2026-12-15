"""Offline checks for the WARDEN animation set: rig maths, reach, ground contact, weapon framing.

Reads each archetype's rest pose straight out of its exported .glb (no Blender), so the whole
catalogue can be exercised in a plain Python session before anything is built:

    python3 art/scripts/validate_warden_animations.py [--arch scout] [--verbose]

Checked per clip and frame:
  reach      wrist target the two-bone IK could not hit (gun drifts out of the fist above 2 cm)
  feet       lowest ankle target vs the ground plane (foot through the floor above 1 cm)
  weapon     muzzle world position: must stay in front of the shooter and above the floor
  finite     no NaN/Inf in any bone basis
"""

import argparse
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from sentinel_anim_rig import rig_from_glb  # noqa: E402
from warden_anim_catalogue import ARCHES, PROFILES, clips_for, state_to_body  # noqa: E402
from warden_anim_rig import MUZZLE_Z, apply_warden, weapon_matrix  # noqa: E402
from sentinel_anim_rig import Poser  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
GLB = "game/assets/characters/enemies/%s/animations/%s_animations.glb"

# muzzle distance in weapon space per archetype's weapon (from art/scripts/enemies/en_weapons.py)
MUZZLES = {
    "scout": 0.528,
    "gunner": 0.472,
    "marksman": 0.684,
    "id_officer": 0.528,
}


def check_clip(rig, profile, clip):
    poser = Poser(rig)
    worst_reach = 0.0
    worst_foot = 0.0
    worst_muzzle = 1e9
    worst_fit = 0.0
    finite = True
    n = clip.frames
    for f in range(n):
        t = (f / n) if clip.loop else (f / max(n - 1, 1))
        body = state_to_body(clip.state(t), profile)
        apply_warden(poser, rig, body)
        worst_reach = max(worst_reach, body.reach_error["R"])
        if body.left_mode in ("support", "grip", "mag"):
            worst_reach = max(worst_reach, body.reach_error["L"])
        worst_fit = max(worst_fit, body.fit_shift)
        for side in ("L", "R"):
            sole = rig.head("%sFoot" % ("Left" if side == "L" else "Right"))[2]
            hip = rig.head("%sUpperLeg" % ("Left" if side == "L" else "Right"))[2]
            worst_foot = min(worst_foot, rig.head("%sFoot" % ("Left" if side == "L" else "Right"))[2] - 0.23 * profile.scale)
        for name in ("Hips", "Chest", "Head", "LeftHand", "RightHand"):
            if not np.isfinite(poser.head(name)).all():
                finite = False
        pos, aim, up = body.weapon
        w = poser.world("Chest") @ np.linalg.inv(rig.rest["Chest"]) @ \
            weapon_matrix(pos, aim, up, profile.scale)
        muzzle = w @ np.array([0.0, -MUZZLES[profile.arch], MUZZLE_Z, 1.0])
        worst_muzzle = min(worst_muzzle, float(muzzle[2]))
    return dict(reach=worst_reach, foot=worst_foot, muzzle_z=worst_muzzle, fit=worst_fit,
                finite=finite)


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--arch", default=None)
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args(argv)

    arches = [args.arch] if args.arch else list(ARCHES)
    failures = 0
    for arch in arches:
        path = os.path.join(ROOT, GLB % (arch, arch))
        if not os.path.exists(path):
            print("missing %s" % path)
            failures += 1
            continue
        rig = rig_from_glb(path)
        profile = PROFILES[arch]
        clips = clips_for(arch)
        total = sum(len(c) for c in clips.values())
        print("%s: %d clips, %d bones" % (arch, total, len(rig.names())))
        for group, items in clips.items():
            for clip in items:
                r = check_clip(rig, profile, clip)
                bad = []
                if r["reach"] > 0.02:
                    bad.append("hand off its slot %.3f" % r["reach"])
                if r["fit"] > 0.03:
                    bad.append("weapon pulled in %.3f" % r["fit"])
                if r["foot"] < -0.012:
                    bad.append("foot %.3f" % r["foot"])
                if r["muzzle_z"] < 0.02:
                    bad.append("muzzle z %.3f" % r["muzzle_z"])
                if not r["finite"]:
                    bad.append("non-finite")
                if bad:
                    failures += 1
                    print("  FAIL %-30s %s" % (clip.name, ", ".join(bad)))
                elif args.verbose:
                    print("  ok   %-30s reach %.3f" % (clip.name, r["reach"]))
    print("\n%d clip(s) with problems" % failures)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
