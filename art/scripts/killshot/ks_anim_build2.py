# Traversal, weapon handling, reactions and takedowns.
exec(open(REPO + "/art/scripts/killshot/ks_anim_lib.py").read())
exec(open(REPO + "/art/scripts/killshot/ks_anim_bases.py").read())

# ---------------------------------------------------------------- traversal
clip("KS_Trav_Jump_Takeoff", [
    (1, merge(RIFLE_LOW, legs(l_knee=16, r_knee=16)), (0, 0, -0.03)),
    (6, merge(RIFLE_LOW, legs(l_thigh=-28, r_thigh=-20, l_knee=58, r_knee=54), {"Spine": [(X, 14)], "Neck": [(X, -8)]}), (0, 0, -0.16)),
    (12, merge(RIFLE_LOW, legs(l_thigh=-10, r_thigh=6, l_knee=18, r_knee=12), {"Spine": [(X, -6)]}), (0, 0, 0.10)),
    (20, merge(RIFLE_LOW, legs(l_thigh=-14, r_thigh=8, l_knee=30, r_knee=22)), (0, 0, 0.02))], loop=False)
clip("KS_Trav_Airborne", [
    (1, merge(RIFLE_LOW, legs(l_thigh=-18, r_thigh=10, l_knee=40, r_knee=26), {"Spine": [(X, 4)]}), (0, 0, 0.02)),
    (12, merge(RIFLE_LOW, legs(l_thigh=-24, r_thigh=14, l_knee=48, r_knee=32), {"Spine": [(X, 6)], "Head": [(X, -4)]}), (0, 0, 0.03)),
    (24, merge(RIFLE_LOW, legs(l_thigh=-18, r_thigh=10, l_knee=40, r_knee=26), {"Spine": [(X, 4)]}), (0, 0, 0.02))])
clip("KS_Trav_Land_Soft", [
    (1, merge(RIFLE_LOW, legs(l_thigh=-16, r_thigh=8, l_knee=34, r_knee=24)), (0, 0, 0.02)),
    (6, merge(RIFLE_LOW, legs(l_thigh=-30, r_thigh=-14, l_knee=64, r_knee=56), {"Spine": [(X, 16)]}), (0, 0, -0.13)),
    (14, merge(RIFLE_LOW, legs(l_knee=20, r_knee=18)), (0, 0, -0.05)),
    (22, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Trav_Land_Hard", [
    (1, merge(RIFLE_LOW, legs(l_thigh=-24, r_thigh=10, l_knee=40, r_knee=30)), (0, 0, 0.04)),
    (5, merge(RIFLE_LOW, legs(l_thigh=-40, r_thigh=-22, l_knee=88, r_knee=76), {"Spine": [(X, 26)], "Neck": [(X, -12)]}), (0, 0, -0.24)),
    (12, merge(RIFLE_LOW, legs(l_thigh=-30, r_thigh=-16, l_knee=66, r_knee=58), {"Spine": [(X, 18)]}), (0, 0, -0.17)),
    (22, merge(RIFLE_LOW, legs(l_knee=26, r_knee=22), {"Spine": [(X, 8)]}), (0, 0, -0.06)),
    (32, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Trav_Vault", [
    (1, merge(RIFLE_LOW, legs(l_thigh=-10, l_knee=16)), (0, 0, -0.04)),
    # plant: lead hand down-forward onto the obstacle, chest pitched over it, weight loading
    (7, merge(RIFLE_LOW, {"Spine": [(X, 24)], "Chest": [(X, 6)], "LeftUpperArm": [(Z, 96), (Y, -34)],
                          "LeftLowerArm": [(Z, 26)], "Head": [(X, -16)]},
              legs(l_thigh=-34, r_thigh=-18, l_knee=64, r_knee=48)), (0, -0.04, -0.14)),
    # hips over the hand, both knees tucked, trailing foot high
    (16, merge(RIFLE_LOW, {"Spine": [(X, 30)], "Chest": [(X, 8)], "LeftUpperArm": [(Z, 118), (Y, -26)],
                           "LeftLowerArm": [(Z, 14)], "Head": [(X, -22)]},
               legs(l_thigh=-96, r_thigh=-104, l_knee=104, r_knee=112, l_ankle=-24, r_ankle=-30)), (0, -0.10, 0.16)),
    # clear the obstacle, legs swinging through
    (24, merge(RIFLE_LOW, {"Spine": [(X, 18)], "LeftUpperArm": [(Z, 70), (Y, -30)], "LeftLowerArm": [(Z, 22)],
                           "Head": [(X, -12)]},
               legs(l_thigh=-46, r_thigh=-30, l_knee=64, r_knee=52)), (0, -0.04, 0.06)),
    (32, merge(RIFLE_LOW, {"Spine": [(X, 10)]}, legs(l_thigh=-18, l_knee=34)), (0, 0, -0.06)),
    (40, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Trav_Mantle", [
    # hands on the ledge above the head, body hanging, feet off the wall
    (1, merge(RIFLE_LOW, {"Spine": [(X, 6)], "LeftUpperArm": [(Z, 150), (Y, -18)], "LeftLowerArm": [(Z, 12)],
                          "RightUpperArm": [(Z, 150), (Y, 18)], "RightLowerArm": [(Z, 12)]},
              legs(l_thigh=-16, l_knee=30, r_thigh=-10, r_knee=24)), (0, 0, 0.02)),
    # pull: elbows flex, chest rises to the grip point, lead knee drives up
    (13, merge(RIFLE_LOW, {"Spine": [(X, 16)], "LeftUpperArm": [(Z, 128), (Y, -26)], "LeftLowerArm": [(Z, 56)],
                           "RightUpperArm": [(Z, 128), (Y, 26)], "RightLowerArm": [(Z, 56)], "Head": [(X, -14)]},
               legs(l_thigh=-72, l_knee=96, r_thigh=-30, r_knee=54)), (0, -0.04, 0.34)),
    # lead knee onto the ledge, weight transferring forward over the foot
    (25, merge(RIFLE_LOW, {"Spine": [(X, 26)], "LeftUpperArm": [(Z, 86), (Y, -18)], "LeftLowerArm": [(Z, 66)],
                           "RightUpperArm": [(Z, 96), (Y, 20)], "RightLowerArm": [(Z, 40)], "Head": [(X, -16)]},
               legs(l_thigh=-96, r_thigh=-52, l_knee=104, r_knee=70)), (0, -0.10, 0.60)),
    (36, merge(RIFLE_LOW, {"Spine": [(X, 16)], "LeftUpperArm": [(Z, 40), (Y, -14)], "RightUpperArm": [(Z, 46), (Y, 14)]},
               legs(l_thigh=-46, r_thigh=-22, l_knee=64, r_knee=44)), (0, -0.06, 0.72)),
    (46, merge(RIFLE_LOW, legs(l_knee=14)), (0, 0, 0.72))], loop=False)
clip("KS_Trav_Ledge_Hang", [
    (1, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 158), (Y, -8)], "LeftLowerArm": [(Z, 6)], "RightUpperArm": [(Z, 150), (Y, 8)], "RightLowerArm": [(Z, 8)],
                          "LeftUpperLeg": [(X, -12)], "LeftLowerLeg": [(X, 26)], "RightUpperLeg": [(X, 4)], "RightLowerLeg": [(X, 18)], "Spine": [(X, 2)], "Head": [(X, -10)]}), (0, 0, 0.0)),
    (30, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 156), (Y, -8)], "LeftLowerArm": [(Z, 8)], "RightUpperArm": [(Z, 148), (Y, 8)], "RightLowerArm": [(Z, 10)],
                           "LeftUpperLeg": [(X, -14)], "LeftLowerLeg": [(X, 30)], "RightUpperLeg": [(X, 6)], "RightLowerLeg": [(X, 20)], "Spine": [(X, 3)], "Head": [(X, -9)]}), (0, 0, -0.02)),
    (60, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 158), (Y, -8)], "LeftLowerArm": [(Z, 6)], "RightUpperArm": [(Z, 150), (Y, 8)], "RightLowerArm": [(Z, 8)],
                           "LeftUpperLeg": [(X, -12)], "LeftLowerLeg": [(X, 26)], "RightUpperLeg": [(X, 4)], "RightLowerLeg": [(X, 18)], "Spine": [(X, 2)], "Head": [(X, -10)]}), (0, 0, 0.0))])
clip("KS_Trav_Ledge_Climb", [
    (1, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 158)], "RightUpperArm": [(Z, 150)], "LeftUpperLeg": [(X, -12)], "LeftLowerLeg": [(X, 26)]}), (0, 0, 0.0)),
    (12, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 120), (Y, -20)], "RightUpperArm": [(Z, 110), (Y, 20)], "LeftLowerArm": [(Z, 40)], "RightLowerArm": [(Z, 40)], "Spine": [(X, 18)], "LeftUpperLeg": [(X, -60)], "LeftLowerLeg": [(X, 80)]}), (0, -0.02, 0.30)),
    (24, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 70), (Y, -30)], "Spine": [(X, 26)], "LeftUpperLeg": [(X, -90)], "LeftLowerLeg": [(X, 100)]}), (0, -0.06, 0.60)),
    (34, merge(RIFLE_LOW, {"Spine": [(X, 12)]}, legs(l_thigh=-40, l_knee=60)), (0, -0.04, 0.68)),
    (44, merge(RIFLE_LOW, legs()), (0, 0, 0.66))], loop=False)
clip("KS_Trav_Slide", [
    (1, merge(RIFLE_LOW, legs(l_thigh=-20, l_knee=40)), (0, 0, -0.05)),
    (8, merge(RIFLE_LOW, {"Spine": [(X, 18)], "LeftUpperLeg": [(X, -92)], "LeftLowerLeg": [(X, 30)], "RightUpperLeg": [(X, -70)], "RightLowerLeg": [(X, 110)], "RightFoot": [(X, -20)]}), (0, 0, -0.52)),
    (22, merge(RIFLE_LOW, {"Spine": [(X, 20)], "LeftUpperLeg": [(X, -95)], "LeftLowerLeg": [(X, 26)], "RightUpperLeg": [(X, -74)], "RightLowerLeg": [(X, 116)], "RightFoot": [(X, -22)]}), (0, 0, -0.55)),
    (34, merge(RIFLE_LOW, {"Spine": [(X, 12)]}, legs(l_thigh=-40, r_thigh=-20, l_knee=70, r_knee=60)), (0, 0, -0.28)),
    (44, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Trav_Freefall_Spread", [
    # belly to the wind: pelvis pitched forward 60 deg, arms out and back, knees soft, rifle cinched
    (1, merge(RIFLE_LOW, {"Hips": [(X, -58)], "Spine": [(X, -10)], "Chest": [(X, -6)], "Head": [(X, 40)],
                          "LeftUpperArm": [(Y, -96), (Z, -18)], "RightUpperArm": [(Y, 96), (Z, 18)],
                          "LeftLowerArm": [(Z, -34)], "RightLowerArm": [(Z, 34)],
                          "LeftUpperLeg": [(X, 18), (Z, -12)], "RightUpperLeg": [(X, 18), (Z, 12)],
                          "LeftLowerLeg": [(X, 26)], "RightLowerLeg": [(X, 26)]}), (0, -0.02, 0.06)),
    (20, merge(RIFLE_LOW, {"Hips": [(X, -64)], "Spine": [(X, -12)], "Chest": [(X, -6)], "Head": [(X, 44)],
                           "LeftUpperArm": [(Y, -104), (Z, -22)], "RightUpperArm": [(Y, 104), (Z, 22)],
                           "LeftLowerArm": [(Z, -38)], "RightLowerArm": [(Z, 38)],
                           "LeftUpperLeg": [(X, 22), (Z, -16)], "RightUpperLeg": [(X, 22), (Z, 16)],
                           "LeftLowerLeg": [(X, 30)], "RightLowerLeg": [(X, 30)]}), (0, -0.02, 0.02)),
    (40, merge(RIFLE_LOW, {"Hips": [(X, -58)], "Spine": [(X, -10)], "Chest": [(X, -6)], "Head": [(X, 40)],
                           "LeftUpperArm": [(Y, -96), (Z, -18)], "RightUpperArm": [(Y, 96), (Z, 18)],
                           "LeftLowerArm": [(Z, -34)], "RightLowerArm": [(Z, 34)],
                           "LeftUpperLeg": [(X, 18), (Z, -12)], "RightUpperLeg": [(X, 18), (Z, 12)],
                           "LeftLowerLeg": [(X, 26)], "RightLowerLeg": [(X, 26)]}), (0, -0.02, 0.06))])
clip("KS_Trav_Freefall_Dive", [
    # head-down dive: pelvis pitched 78 deg, legs together and trailing, arms swept back to the hips,
    # rifle carried cinched across the chest so the elbows trail instead of lifting it overhead
    (1, merge(RIFLE_LOW, {"Hips": [(X, -70)], "Spine": [(X, -6)], "Chest": [(X, -4)], "Head": [(X, 52)],
                          "LeftUpperArm": [(Y, -70), (Z, -14)], "RightUpperArm": [(Y, 70), (Z, 14)],
                          "LeftLowerArm": [(Z, -16)], "RightLowerArm": [(Z, 16)],
                          "LeftUpperLeg": [(X, 10), (Z, -4)], "RightUpperLeg": [(X, 10), (Z, 4)],
                          "LeftLowerLeg": [(X, 16)], "RightLowerLeg": [(X, 16)]}), (0, -0.02, 0.04)),
    (16, merge(RIFLE_LOW, {"Hips": [(X, -80)], "Spine": [(X, -8)], "Chest": [(X, -4)], "Head": [(X, 58)],
                           "LeftUpperArm": [(Y, -96), (Z, -18)], "RightUpperArm": [(Y, 96), (Z, 18)],
                           "LeftLowerArm": [(Z, -12)], "RightLowerArm": [(Z, 12)],
                           "LeftUpperLeg": [(X, 12), (Z, -3)], "RightUpperLeg": [(X, 12), (Z, 3)],
                           "LeftLowerLeg": [(X, 14)], "RightLowerLeg": [(X, 14)],
                           "LeftFoot": [(X, -26)], "RightFoot": [(X, -26)]}), (0, -0.03, 0.10)),
    (30, merge(RIFLE_LOW, {"Hips": [(X, -84)], "Spine": [(X, -8)], "Chest": [(X, -4)], "Head": [(X, 60)],
                           "LeftUpperArm": [(Y, -104), (Z, -20)], "RightUpperArm": [(Y, 104), (Z, 20)],
                           "LeftLowerArm": [(Z, -10)], "RightLowerArm": [(Z, 10)],
                           "LeftUpperLeg": [(X, 14), (Z, -3)], "RightUpperLeg": [(X, 14), (Z, 3)],
                           "LeftLowerLeg": [(X, 12)], "RightLowerLeg": [(X, 12)],
                           "LeftFoot": [(X, -30)], "RightFoot": [(X, -30)]}), (0, -0.03, 0.12))], loop=False)

# ---------------------------------------------------------------- weapon handling
def draw(name, base, from_pose, frames=(1, 8, 18, 26)):
    clip(name, [(frames[0], from_pose, (0, 0, -0.02)),
                (frames[1], merge(base, {"RightUpperArm": [(Z, 10), (Y, -30)], "RightLowerArm": [(Z, 60)]}), (0, 0, -0.04)),
                (frames[2], merge(base, {"RightUpperArm": [(Z, 30), (Y, -12)], "RightLowerArm": [(Z, 48)]}), (0, 0, -0.03)),
                (frames[3], base, (0, 0, -0.02))], loop=False)
STOW_IDLE = merge(RIFLE_LOW, {"RightUpperArm": [(Z, 0), (Y, 16)], "RightLowerArm": [(Z, 20)], "LeftUpperArm": [(Y, 66)], "LeftLowerArm": [(Z, -20)]},
                  RELAXED("Right"), RELAXED("Left"))
draw("KS_Pistol_Draw", merge(PISTOL_LOW, legs()), STOW_IDLE)
draw("KS_Rifle_Draw", merge(RIFLE_LOW, legs()), STOW_IDLE)
for w, base in (("Pistol", PISTOL_LOW), ("Rifle", RIFLE_LOW)):
    aim = PISTOL_AIM if w == "Pistol" else RIFLE_AIM
    clip(f"KS_{w}_Idle_Low", [(1, merge(base, legs()), (0, 0, -0.02)), (30, merge(base, legs(l_knee=6), {"Spine": [(X, 4)]}), (0, 0, -0.035)),
                              (60, merge(base, legs()), (0, 0, -0.02))])
    high = PISTOL_HIGH if w == "Pistol" else RIFLE_HIGH
    clip(f"KS_{w}_Idle_High", [(1, merge(high, legs()), (0, 0, -0.02)),
                               (30, merge(high, legs(l_knee=5), {"Spine": [(X, 3)], "Head": [(Z, 3)]}), (0, 0, -0.035)),
                               (60, merge(high, legs()), (0, 0, -0.02))])
    clip(f"KS_{w}_Aim", [(1, merge(aim, legs(l_thigh=-6, l_knee=10)), (0, 0, -0.03)),
                         (20, merge(aim, legs(l_thigh=-7, l_knee=11), {"Head": [(X, 6)]}), (0, 0, -0.036)),
                         (40, merge(aim, legs(l_thigh=-6, l_knee=10)), (0, 0, -0.03))])
    recoil = {"Spine": [(X, -4)], "UpperChest": [(X, -3)], "Head": [(X, -3)]}
    clip(f"KS_{w}_Fire", [(1, merge(aim, legs(l_thigh=-6, l_knee=10)), (0, 0, -0.03)),
                          (3, bump(merge(aim, legs(l_thigh=-6, l_knee=10), recoil), "RightUpperArm", X, -6), (0, 0, -0.036)),
                          (7, merge(aim, legs(l_thigh=-6, l_knee=10), {"Spine": [(X, 2)]}), (0, 0, -0.032)),
                          (12, merge(aim, legs(l_thigh=-6, l_knee=10)), (0, 0, -0.03))], loop=False)
    # The grip hand keeps the weapon still while the support hand goes to the magazine well, pulls
    # the magazine down out of it and seats a fresh one. Both hands solved: the well frames come from
    # the stance's own weapon, so the hand tracks the part the runtime rig moves.
    stance = "RIFLE_LOW" if w == "Rifle" else "PISTOL_LOW"
    out_axis = mag_axis(stance)
    at_well = lambda d=0.0: support_to(stance, weapon_frame(stance, "Magazine_Socket", out_axis * d, R(-80)))
    guard_marker = "Grip_Support" if w == "Rifle" else "Grip"
    guard = support_to(stance, weapon_frame(stance, guard_marker, out_axis * -0.02, R(-80)))
    clip(f"KS_{w}_Reload", [
        (1, merge(base, legs()), (0, 0, -0.02)),
        (8, merge(base, guard, {"Head": [(X, 9)], "Spine": [(X, 2)]}), (0, 0, -0.04)),
        (16, merge(base, at_well(0.01), {"Head": [(X, 12)], "Spine": [(X, 3)]}), (0, 0, -0.055)),
        (26, merge(base, at_well(0.17), {"Head": [(X, 12)], "Spine": [(X, 3)]}), (0, 0, -0.06)),
        (36, merge(base, at_well(0.17), {"Head": [(X, 10)], "Spine": [(X, 2)]}), (0, 0, -0.055)),
        (44, merge(base, at_well(0.01), {"Head": [(X, 8)]}), (0, 0, -0.04)),
        (50, merge(base, legs()), (0, 0, -0.02))], loop=False)
    clip(f"KS_{w}_Melee", [(1, merge(base, legs()), (0, 0, -0.02)),
                          (6, merge(base, {"RightUpperArm": [(Z, 20), (Y, -10)], "RightLowerArm": [(Z, 20)], "Spine": [(Z, -10)]}), (0, 0, -0.03)),
                          (11, merge(base, {"RightUpperArm": [(Z, 74), (Y, -30)], "RightLowerArm": [(Z, 18)], "Spine": [(Z, 16)], "Chest": [(Z, 8)]}), (0, 0, -0.05)),
                          (18, merge(base, {"RightUpperArm": [(Z, 40), (Y, -14)], "RightLowerArm": [(Z, 34)], "Spine": [(Z, 4)]}), (0, 0, -0.03)),
                          (26, merge(base, legs()), (0, 0, -0.02))], loop=False)
    clip(f"KS_{w}_Stow", [(1, base, (0, 0, -0.02)),
                          (10, merge(base, {"RightUpperArm": [(Z, 26), (Y, -20)], "RightLowerArm": [(Z, 60)]}), (0, 0, -0.04)),
                          (22, STOW_IDLE, (0, 0, -0.02))], loop=False)
clip("KS_Rifle_Fire_Burst", [(1, merge(RIFLE_AIM, legs(l_thigh=-6, l_knee=10)), (0, 0, -0.03)),
                             (2, bump(merge(RIFLE_AIM, legs(l_thigh=-6, l_knee=10), {"Spine": [(X, -5)]}), "RightUpperArm", X, -7), (0, 0, -0.035)),
                             (4, merge(RIFLE_AIM, legs(l_thigh=-6, l_knee=10), {"Spine": [(X, -2)]}), (0, 0, -0.032)),
                             (6, bump(merge(RIFLE_AIM, legs(l_thigh=-6, l_knee=10), {"Spine": [(X, -6)]}), "RightUpperArm", X, -8), (0, 0, -0.036)),
                             (9, merge(RIFLE_AIM, legs(l_thigh=-6, l_knee=10), {"Spine": [(X, -1)]}), (0, 0, -0.031)),
                             (12, merge(RIFLE_AIM, legs(l_thigh=-6, l_knee=10)), (0, 0, -0.03))], loop=False)
clip("KS_Swap_Pistol_to_Rifle", [(1, merge(PISTOL_LOW, legs()), (0, 0, -0.02)),
                                 (8, merge(PISTOL_LOW, {"RightUpperArm": [(Z, 20), (Y, 10)], "RightLowerArm": [(Z, 30)], "Spine": [(Z, -6)]}), (0, 0, -0.04)),
                                 (16, STOW_IDLE, (0, 0, -0.03)),
                                 (24, merge(RIFLE_LOW, {"RightUpperArm": [(Z, 20), (Y, -26)], "RightLowerArm": [(Z, 56)]}), (0, 0, -0.04)),
                                 (32, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Swap_Rifle_to_Pistol", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                                 (8, merge(RIFLE_LOW, {"RightUpperArm": [(Z, 18), (Y, 8)], "RightLowerArm": [(Z, 34)], "Spine": [(Z, -6)]}), (0, 0, -0.04)),
                                 (16, STOW_IDLE, (0, 0, -0.03)),
                                 (24, merge(PISTOL_LOW, {"RightUpperArm": [(Z, 20), (Y, -24)], "RightLowerArm": [(Z, 54)]}), (0, 0, -0.04)),
                                 (32, merge(PISTOL_LOW, legs()), (0, 0, -0.02))], loop=False)
print("build2 actions:", len([a for a in bpy.data.actions if a.name.startswith("KS_")]))
