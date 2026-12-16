"""Prints the Godot `BoneAttachment3D` child transforms for Sentinel's sword.

The animation poses the hand on the hilt; the engine draws the sword from these fixed transforms,
both derived from `grip_solve`, so a hand posed on the grip in Blender lands on the grip in engine.

    python3 art/scripts/print_sword_attachments.py
"""

import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import grip_solve  # noqa: E402
from sentinel_anim_rig import rig_from_glb, sheathed_frame  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
GLB = os.path.join(ROOT, "game/assets/characters/sentinel/sentinel.glb")


def godot(m):
    m = np.asarray(m, float)
    v = lambda i: "%.6f, %.6f, %.6f" % (m[0, i], m[1, i], m[2, i])
    return "Transform3D(%s, %s, %s, %s)" % (v(0), v(1), v(2), v(3))


def main():
    rig = rig_from_glb(GLB)
    print("SwordHand (bone RightHand)")
    print("  " + godot(grip_solve.sword_in_hand("R")))
    print("SwordHip  (bone Hips)")
    print("  " + godot(np.linalg.inv(rig.rest["Hips"]) @ sheathed_frame()))
    print("deal board (bone LeftHand), half-sword")
    print("  " + godot(grip_solve.sword_in_hand("L", "Grip_Blade")))


if __name__ == "__main__":
    main()
