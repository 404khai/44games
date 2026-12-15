"""Prints the Godot `BoneAttachment3D` child transforms for the Neuromancer's kit.

The animation poses the hands onto the devices; the engine draws the devices from these fixed
transforms. Both come from the same frames in `neuromancer_anim_rig`, so a hand posed on a grip in
Blender lands on the grip in engine — the animation smoke suite asserts exactly that.

    blender -b --factory-startup -P art/scripts/neuromancer_attachments.py

The hip scabbard and the forearm cradle are modelled/derived, so the script also measures how far
the stow clips miss them; that number is the check that the stow poses seat the blade.
"""

import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from neuromancer_anim_catalogue import all_clips, state_to_body  # noqa: E402
from neuromancer_anim_rig import (  # noqa: E402
    Poser,
    apply_body,
    dagger_grip,
    dagger_world,
    deck_rel,
    frame,
    norm,
    project,
    rig_from_glb,
    rz,
    rx,
    solve_devices,
    tablet_grip,
    tablet_rel,
)

ROOT = os.path.dirname(os.path.dirname(HERE))
GLB = os.path.join(ROOT, "game/assets/characters/neuromancer/neuromancer.glb")


def godot(m):
    m = np.asarray(m, float)

    def v(i):
        return "Vector3(%.6f, %.6f, %.6f)" % (m[0, i], m[1, i], m[2, i])

    return "Transform3D(%s, %s, %s, %s)" % (v(0), v(1), v(2), v(3))


def hip_scabbard_world(rig):
    """The modelled scabbard: a box on the Hips bone, angled down the right hip."""
    rot = rz(4.0) @ rx(-7.0)
    y = norm(rot @ np.array([0.0, 0.0, 1.0]))
    edge = norm(project(np.array([0.0, -1.0, 0.0]), y))
    x = np.cross(y, edge)
    return frame(x, y, edge, np.array([-0.204, 0.030, 0.958]))


def clip_frame(rig, clip_name, event, side="R"):
    """The dagger's world frame on the frame of an event, for checking a stow lands."""
    clips = {c.name: c for group in all_clips().values() for c in group}
    clip = clips[clip_name]
    t = event / max(clip.frames - 1, 1)
    body = state_to_body(clip.state(t))
    poser = solve_devices(apply_body(Poser(rig), rig, body), rig, body)
    return poser, dagger_world(poser, side)


def main():
    rig = rig_from_glb(GLB)
    dock_rel, station_rel = deck_rel(rig)
    holster_rel, hand_rel = tablet_rel(rig)
    out = [
        ("DeckDock   (bone Deck_Dock)", godot(dock_rel)),
        ("DeckStation(bone Deck_Deploy)", godot(station_rel)),
        ("TabletHip  (bone Tablet_Holster)", godot(holster_rel)),
        ("TabletHand (bone LeftHand)", godot(hand_rel)),
        ("DaggerHand (bone RightHand)", godot(dagger_grip("R"))),
    ]
    sheath = hip_scabbard_world(rig)
    out.append(("DaggerHip  (bone Hips)", godot(np.linalg.inv(rig.rest["Hips"]) @ sheath)))

    poser, blade = clip_frame(rig, "Neuromancer_Dagger_Stow_Hip", 13)
    miss_hip = float(np.linalg.norm(blade[:3, 3] - sheath[:3, 3]))
    out.append(("  stow_hip misses the scabbard", "%.3f m" % miss_hip))

    poser_f, blade_f = clip_frame(rig, "Neuromancer_Dagger_Stow_Forearm", 15)
    fore_rel = np.linalg.inv(poser_f.world("Deck_Dock")) @ blade_f
    out.append(("DaggerForearm (bone Deck_Dock)", godot(fore_rel)))
    out.append(("  stow_forearm blade at event", "%.3f m from the dock socket"
                % float(np.linalg.norm(blade_f[:3, 3] - poser_f.world("Deck_Dock")[:3, 3]))))

    # geometry check: is the derived forearm mount actually lying along the forearm?
    dock_head = poser_f.world("Deck_Dock")[:3, 3]
    wrist = poser_f.wrist("L")
    forearm = (wrist - dock_head)
    forearm = forearm / np.linalg.norm(forearm)
    blade_axis = blade_f[:3, 1]            # dagger +Y runs back along the hilt
    ang = float(np.degrees(np.arccos(abs(float(np.dot(blade_axis, forearm))))))
    print("%-34s %.1f deg off the left forearm   (blade origin %.3f m from the dock)"
          % ("  forearm mount angle", ang, float(np.linalg.norm(blade_f[:3, 3] - dock_head))))

    for label, value in out:
        print("%-34s %s" % (label, value))


if __name__ == "__main__":
    main()
