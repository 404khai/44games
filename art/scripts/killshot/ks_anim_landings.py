# Killshot's landings - the two clips where his boots have to stay where they were planted.
#
# A landing is the one clip where the feet do not move and everything else does: the boots are planted
# on the frame the runner arrives and they stay there while the pelvis drops, the knees fold and the
# torso comes over them. Authoring that with FK legs and a hips offset cannot express it - his hard
# landing sank both boots 12 cm through the plate, which is the defect this module exists for - so
# every key pins the sole target and `leg_ik` puts the leg on it.
#
# Built as part of `ks_11_build_animations.py`, after the crouch set; the helper is shared with the
# targeted rebuild in `ks_anim_landings_rebuild.py`.
# The landings are solved, not posed. A landing is the one clip where the feet do not move and
# everything else does: the boots are planted on the frame the runner arrives and they stay there
# while the pelvis drops, the knees fold and the torso comes over them. Authoring that with FK legs
# and a hips offset puts the boots through the floor - his hard landing sank them 12 cm - so every key
# here pins the sole target and lets `leg_ik` put the leg on it. The last key is the standing idle's
# own pose, which is what the graph hands over to.
def idle_stand_key():
    """The idle clip's own first frame, as a pose spec and a hips offset.

    The landing's last key is the pose the graph hands over to, so it is not authored by hand: it is
    read off `KS_Loco_Idle` frame 1 - the same quaternions the locomotion that follows starts from.
    A hand-authored "standing" pose is a few degrees away from that on the shoulders and the support
    elbow, which is exactly the pop at the end of every jump.
    """
    act = bpy.data.actions.get("KS_Loco_Idle")
    if act is None:
        return merge(RIFLE_LOW, legs()), (0, 0, -0.02)
    RIG.animation_data.action = act
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    spec = {}
    for pb in RIG.pose.bones:
        spec[pb.name] = pb.rotation_quaternion.copy()
    hips = RIG.pose.bones["Hips"]
    offset = RIG.data.bones["Hips"].matrix_local @ hips.location
    return spec, (offset.x, offset.y, offset.z)


def idle_stand_feet():
    """The idle's ankles, so the landing's last key is solved onto the same footprints it ends on.

    Leaving the final key unsolved is what let the boots dip under the plate between the last two
    keys: the knees interpolate while the pelvis rises and nothing is holding the soles down.
    """
    act = bpy.data.actions.get("KS_Loco_Idle")
    if act is None:
        return STAND_FEET, SOFT_PITCH
    RIG.animation_data.action = act
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    feet = {}
    for side in ("L", "R"):
        head = RIG.pose.bones[("Left" if side == "L" else "Right") + "Foot"].head
        feet[side] = (head.x, head.y, head.z)
    return feet, {"L": 0.0, "R": 0.0}


def sole_at(side, x, y, pitch):
    """Ankle target that plants a sole at (x, y) pitched by `pitch`, in his own 0.192 m boot."""
    return (x, y, ankle_height(pitch, KS_SOLE))


def planted(name, keys, loop=False):
    act = new_action(name)
    for entry in keys:
        f, spec, hips = entry[0], entry[1], entry[2]
        feet = entry[3] if len(entry) > 3 else None
        pitches = entry[4] if len(entry) > 4 else {"L": 0.0, "R": 0.0}
        apply(spec, hips)
        if feet:
            for side in ("L", "R"):
                leg_ik(RIG, side, feet[side], pitches[side], 0.0, 0.14)
        key_all(int(f))
    polish(act, 'BEZIER')
    act.use_frame_range = True
    act.frame_start = keys[0][0]
    act.frame_end = keys[-1][0]
    act["loop"] = bool(loop)
    return act


SOFT_FEET = {"L": sole_at("L", 0.152, -0.05, 0.0), "R": sole_at("R", -0.152, 0.04, 0.0)}
HARD_FEET = {"L": sole_at("L", 0.188, -0.16, 0.0), "R": sole_at("R", -0.188, 0.10, 3.0)}
SOFT_PITCH = {"L": 0.0, "R": 0.0}
HARD_PITCH = {"L": 0.0, "R": 3.0}
# the ball-first contact: the boots are already down, the heel is still coming
SOFT_CONTACT = {"L": sole_at("L", 0.152, -0.05, -6.0), "R": sole_at("R", -0.152, 0.04, -6.0)}
STAND_KEY, STAND_HIPS = idle_stand_key()
STAND_FEET = {"L": sole_at("L", 0.127, 0.0, 0.0), "R": sole_at("R", -0.127, 0.0, 0.0)}
IDLE_FEET, IDLE_PITCH = idle_stand_feet()

planted("KS_Trav_Land_Soft", [
    (1, merge(RIFLE_LOW, legs(l_thigh=-8, r_thigh=6, l_knee=18, r_knee=14),
              {"Spine": [(X, 6)], "Neck": [(X, -4)]}), (0, 0, 0.015), SOFT_CONTACT,
     {"L": -6.0, "R": -6.0}),
    (6, merge(RIFLE_LOW, legs(), {"Spine": [(X, 17)], "Chest": [(X, 5)], "Neck": [(X, -10)]}),
     (0, 0, -0.145), SOFT_FEET, SOFT_PITCH),
    (14, merge(RIFLE_LOW, legs(), {"Spine": [(X, 9)], "Neck": [(X, -5)]}), (0, 0, -0.055),
     SOFT_FEET, SOFT_PITCH),
    # Standing height, still solved: the last span into the idle's own pose is two frames of legs and
    # not eight, which is what kept a boot 2 cm under the plate as the knees interpolated.
    (20, merge(RIFLE_LOW, legs(), {"Spine": [(X, 2)]}), STAND_HIPS, IDLE_FEET, IDLE_PITCH),
    (22, STAND_KEY, STAND_HIPS)])

planted("KS_Trav_Land_Hard", [
    (1, merge(RIFLE_LOW, legs(l_thigh=-12, r_thigh=8, l_knee=26, r_knee=20),
              {"Spine": [(X, 8)], "Neck": [(X, -5)]}), (0, 0, 0.03), HARD_FEET, HARD_PITCH),
    (5, merge(RIFLE_LOW, legs(), {"Spine": [(X, 27)], "Chest": [(X, 8)], "Neck": [(X, -14)],
                                  "Head": [(X, -6)]}), (0, 0.03, -0.27), HARD_FEET, HARD_PITCH),
    (12, merge(RIFLE_LOW, legs(), {"Spine": [(X, 19)], "Chest": [(X, 5)], "Neck": [(X, -10)]}),
     (0, -0.02, -0.185), HARD_FEET, HARD_PITCH),
    (22, merge(RIFLE_LOW, legs(), {"Spine": [(X, 9)], "Neck": [(X, -5)]}), (0, 0, -0.075),
     HARD_FEET, HARD_PITCH),
    (30, merge(RIFLE_LOW, legs(), {"Spine": [(X, 2)]}), STAND_HIPS, IDLE_FEET, IDLE_PITCH),
    (32, STAND_KEY, STAND_HIPS)])

