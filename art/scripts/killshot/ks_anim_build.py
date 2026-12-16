# Builds every Killshot action. 30 fps, in-place (no root motion); the rig's Hips carries the bob.
import math
exec(open(REPO + "/art/scripts/killshot/ks_anim_lib.py").read())
exec(open(REPO + "/art/scripts/killshot/ks_anim_bases.py").read())

TAU = math.tau
def osc(t, amp, phase=0.0): return amp*math.sin(TAU*t + phase)

# ---------------------------------------------------------------- locomotion
#
# Killshot's gaits come from the project's one locomotion standard (`art/scripts/locomotion_standard.py`):
# the contact is rolled over a pinned corner of the sole, the pelvis leads and the thorax answers it,
# and the legs are solved with two-bone IK from an ankle target instead of being posed as euler FK.
# That last part is the whole change: his first pass swung the thighs on a sine and skated; now the
# boot is put where it has to be and the leg follows.
exec(open(os.path.join(REPO, "art/scripts/locomotion_standard.py")).read())
exec(open(os.path.join(REPO, "art/scripts/killshot/ks_anim_legs.py")).read())

KS_SPEEDS = {"Walk": 1.8, "Jog": 3.0, "Run": 4.2, "Sprint": 6.6, "Crouch": 1.7}
KS_RIG = dict(hip=1.031, ankle=0.192, leg=0.839, hip_x=0.114)
# his rig plants both boots dead ahead (the Foot->Toes rest line is square to the body), so the
# stance is solved at 0 deg rather than the standard's 4 deg: a plant solved four degrees off the
# axis the boot actually sits on rolls its contact corner across the floor
KS_YAW = 0.0
KS_SOLE = sole_for(KS_RIG["ankle"])   # his boot is 0.192 m under the ankle, not the shared 0.23

TAU = math.tau
def osc(t, amp, phase=0.0): return amp*math.sin(TAU*t + phase)


def ks_gait(base="Walk", direction="F", crouch=False):
    g = GaitSpec(base="Crouch" if crouch else base, direction=direction,
                 speed=KS_SPEEDS["Crouch" if crouch else base], side_x=0.114,
                 personality="Killshot", crouch=crouch, sole_depth=KS_RIG["ankle"],
                 yaw=KS_YAW, **KS_RIG)
    return g, Track(g)


def bake_loco(name, base_pose, base="Walk", direction="F", crouch=False, knee_out=0.20):
    """One gait cycle, keyed on every frame so the IK survives into the Action.

    The torso is layered on the solved carry stance first, then the legs are solved to the
    standard's foot targets - so the rifle stays in the hands (it is solved in the stance) while
    the feet plant on the floor."""
    g, track = ks_gait(base, direction, crouch)
    act = new_action(name)
    for frame in range(1, g.frames + 1):
        t = (frame - 1) / float(g.frames)
        smp = track.sample(t)
        spec = merge(base_pose)
        torso = {
            "Hips": [(Z, smp.hips_yaw), (Y, smp.hips_roll), (X, smp.hips_pitch)],
            "Spine": [(X, smp.spine_pitch * 0.5), (Z, smp.spine_yaw * 0.55), (Y, smp.spine_roll)],
            "Chest": [(X, smp.chest_pitch), (Z, smp.chest_yaw)],
            "UpperChest": [(Z, smp.spine_yaw * 0.45), (X, smp.chest_pitch * 0.5)],
            "Neck": [(X, smp.neck_pitch), (Z, smp.neck_yaw)],
            "Head": [(X, smp.head_pitch), (Z, smp.head_yaw)],
        }
        for bone, rots in torso.items():
            cur = spec.get(bone)
            if isinstance(cur, list):
                spec = merge(spec, {bone: cur + rots})
            elif cur is None:
                spec = merge(spec, {bone: rots})
        apply(spec, (smp.hips_x, smp.hips_y, smp.hips_z))
        for side in ("L", "R"):
            f = smp.foot[side]
            # the standard is told his sole depth, so its targets are already ankle heights above
            # the floor for his boot and the target goes through untouched
            ankle = (f.x, f.y, f.z)
            leg_ik(RIG, side, ankle, f.pitch, f.toe, knee_out)
        key_all(frame)
    polish(act, 'BEZIER')
    act.use_frame_range = True
    act.frame_start = 1; act.frame_end = g.frames
    act["loop"] = True
    return act, g


# Walk, jog, run and sprint, rifle and pistol carry. The stance is the constant; the legs are not.
for _tag in ("Walk", "Jog", "Run", "Sprint"):
    for _suffix, _pose in (("", RIFLE_LOW), ("_Pistol", PISTOL_LOW)):
        _act, _g = bake_loco("KS_Loco_%s%s" % (_tag, _suffix), _pose, base=_tag)
        print("  KS_Loco_%s%s: %d frames, %.2f m/s, stride %.2f m"
              % (_tag, _suffix, _g.frames, _g.speed, _g.stride))

# 8-way strafes, walk and run, rifle in hand. All eight are baked: the shared state machine carries
# eight blend points, and the four this loop used to skip were left over from an older pass in the
# .blend, exporting stale clips that no build owned (a backpedal on the pre-IK pipeline, with its feet
# 40 mm under the floor).
DIRS = (("F", 0), ("FL", 45), ("L", 90), ("BL", 135), ("B", 180), ("BR", 225), ("R", 270), ("FR", 315))
for dname, deg in DIRS:
    _act, _g = bake_loco("KS_Loco_Strafe_Walk_%s" % dname, RIFLE_LOW, base="Walk", direction=dname,
                         knee_out=0.20)
    _act, _g = bake_loco("KS_Loco_Strafe_Run_%s" % dname, RIFLE_LOW, base="Run", direction=dname,
                         knee_out=0.20)

# crouch: the whole crouched set lives in ks_anim_crouch.py, which ks_11 runs after this file - the
# idle, all eight creep directions, the armed crouch, the two pivots and the two transitions.


# idle
clip("KS_Loco_Idle", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                      (30, merge(RIFLE_LOW, legs(l_thigh=-2, l_knee=6), {"Spine": [(X, 5)], "Head": [(Z, 4), (X, -2)]}), (0.004, 0, -0.035)),
                      (60, merge(RIFLE_LOW, legs()), (0, 0, -0.02))])
clip("KS_Loco_Idle_Pistol", [(1, merge(PISTOL_LOW, legs()), (0, 0, -0.02)),
                             (30, merge(PISTOL_LOW, legs(l_thigh=-2, l_knee=6), {"Spine": [(X, 4)], "Head": [(Z, -3)]}), (-0.004, 0, -0.032)),
                             (60, merge(PISTOL_LOW, legs()), (0, 0, -0.02))])
clip("KS_Loco_Idle_Aim_Rifle", [(1, merge(RIFLE_AIM, legs(l_thigh=-6, l_knee=10)), (0, 0, -0.03)),
                                (24, merge(RIFLE_AIM, legs(l_thigh=-7, l_knee=11), {"Head": [(X, 6), (Z, -5)]}), (0, 0, -0.036)),
                                (48, merge(RIFLE_AIM, legs(l_thigh=-6, l_knee=10)), (0, 0, -0.03))])
clip("KS_Loco_Idle_Aim_Pistol", [(1, merge(PISTOL_AIM, legs(l_thigh=-6, l_knee=10)), (0, 0, -0.03)),
                                 (24, merge(PISTOL_AIM, legs(l_thigh=-7, l_knee=11), {"Head": [(X, 5), (Z, -8)]}), (0, 0, -0.036)),
                                 (48, merge(PISTOL_AIM, legs(l_thigh=-6, l_knee=10)), (0, 0, -0.03))])
# turns in place (left / right) and starts/stops
def turn(name, sign):
    keys = []
    for i, t in enumerate((0.0, 0.25, 0.5, 0.75, 1.0)):
        a = sign*90*t
        s = math.sin(TAU*t)
        keys.append((1 + i*8, merge(RIFLE_LOW, legs(l_thigh=-s*10, r_thigh=s*10, l_knee=12 + 8*abs(s), r_knee=12 + 8*abs(s)),
                                    {"Hips": [(Z, a*0.45)], "Spine": [(Z, a*0.25)], "UpperChest": [(Z, a*0.2)], "Head": [(Z, a*0.35)]}),
                     (0, 0, -0.03 - 0.02*abs(s))))
    clip(name, keys, loop=False)
turn("KS_Loco_Turn_L", 1); turn("KS_Loco_Turn_R", -1)
for tag, cad, stride in (("Walk", 20, 14), ("Run", 16, 26), ("Sprint", 14, 34)):
    s = stride
    clip(f"KS_Loco_Start_{tag}", [(1, merge(RIFLE_LOW, legs(l_thigh=-s*0.5, l_knee=18)), (0, 0, -0.03)),
                                  (10, merge(RIFLE_LOW, legs(l_thigh=-s*0.9, l_knee=26, r_thigh=s*0.2), {"Spine": [(X, 6)]}), (0, 0, -0.05)),
                                  (18, merge(RIFLE_LOW, legs(l_thigh=-s*0.3, l_knee=14, r_thigh=s*0.4)), (0, 0, -0.02))], loop=False)
    clip(f"KS_Loco_Stop_{tag}", [(1, merge(RIFLE_LOW, legs(l_thigh=-s*0.3, l_knee=14, r_thigh=s*0.4)), (0, 0, -0.03)),
                                 (10, merge(RIFLE_LOW, legs(l_thigh=-s*0.45, l_knee=22, r_thigh=s*0.1), {"Spine": [(X, -3)]}), (0, 0, -0.05)),
                                 (20, merge(RIFLE_LOW, legs(l_thigh=-3, l_knee=8)), (0, 0, -0.02))], loop=False)
print("locomotion actions:", len([a for a in bpy.data.actions if a.name.startswith("KS_")]))
