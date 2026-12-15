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
    (1, merge(RIFLE_LOW, legs(l_thigh=-8, l_knee=14)), (0, 0, -0.03)),
    (6, merge(RIFLE_LOW, legs(l_thigh=-40, r_thigh=-24, l_knee=70, r_knee=60), {"Spine": [(X, 22)], "LeftUpperArm": [(Z, 70), (Y, -20)], "LeftLowerArm": [(Z, 10)]}), (0, 0, -0.12)),
    (14, merge(RIFLE_LOW, legs(l_thigh=-70, r_thigh=-50, l_knee=80, r_knee=70), {"Spine": [(X, 30)], "LeftUpperArm": [(Z, 95), (Y, -10)]}), (0, 0, 0.12)),
    (22, merge(RIFLE_LOW, legs(l_thigh=-30, r_thigh=-10, l_knee=50, r_knee=40), {"Spine": [(X, 18)]}), (0, 0, 0.02)),
    (30, merge(RIFLE_LOW, legs(l_knee=20)), (0, 0, -0.05)),
    (38, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Trav_Mantle", [
    (1, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 120), (Y, -20)], "LeftLowerArm": [(Z, 20)], "Spine": [(X, 8)]}, legs()), (0, 0, 0.0)),
    (12, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 150), (Y, -16)], "LeftLowerArm": [(Z, 10)], "Spine": [(X, 20)], "LeftUpperLeg": [(X, -50)], "LeftLowerLeg": [(X, 70)]}, {}), (0, 0, 0.28)),
    (24, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 100), (Y, -30)], "Spine": [(X, 28)], "LeftUpperLeg": [(X, -80)], "LeftLowerLeg": [(X, 90)]}, {}), (0, 0, 0.52)),
    (34, merge(RIFLE_LOW, {"Spine": [(X, 14)]}, legs(l_thigh=-30, l_knee=50)), (0, 0, 0.60)),
    (44, merge(RIFLE_LOW, legs()), (0, 0, 0.58))], loop=False)
clip("KS_Trav_Ledge_Hang", [
    (1, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 158), (Y, -8)], "LeftLowerArm": [(Z, 6)], "RightUpperArm": [(Z, 150), (Y, 8)], "RightLowerArm": [(Z, 8)],
                          "LeftUpperLeg": [(X, -12)], "LeftLowerLeg": [(X, 26)], "RightUpperLeg": [(X, 4)], "RightLowerLeg": [(X, 18)], "Spine": [(X, 2)]}), (0, 0, 0.0)),
    (30, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 156), (Y, -8)], "LeftLowerArm": [(Z, 8)], "RightUpperArm": [(Z, 148), (Y, 8)], "RightLowerArm": [(Z, 10)],
                           "LeftUpperLeg": [(X, -14)], "LeftLowerLeg": [(X, 30)], "RightUpperLeg": [(X, 6)], "RightLowerLeg": [(X, 20)], "Spine": [(X, 3)]}), (0, 0, -0.02)),
    (60, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 158), (Y, -8)], "LeftLowerArm": [(Z, 6)], "RightUpperArm": [(Z, 150), (Y, 8)], "RightLowerArm": [(Z, 8)],
                           "LeftUpperLeg": [(X, -12)], "LeftLowerLeg": [(X, 26)], "RightUpperLeg": [(X, 4)], "RightLowerLeg": [(X, 18)], "Spine": [(X, 2)]}), (0, 0, 0.0))])
clip("KS_Trav_Ledge_Climb", [
    (1, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 158)], "RightUpperArm": [(Z, 150)], "LeftUpperLeg": [(X, -12)], "LeftLowerLeg": [(X, 26)]}), (0, 0, 0.0)),
    (12, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 120), (Y, -20)], "RightUpperArm": [(Z, 110), (Y, 20)], "Spine": [(X, 18)], "LeftUpperLeg": [(X, -60)], "LeftLowerLeg": [(X, 80)]}), (0, 0, 0.30)),
    (24, merge(RIFLE_LOW, {"LeftUpperArm": [(Z, 70), (Y, -30)], "Spine": [(X, 26)], "LeftUpperLeg": [(X, -90)], "LeftLowerLeg": [(X, 100)]}), (0, 0, 0.60)),
    (34, merge(RIFLE_LOW, {"Spine": [(X, 12)]}, legs(l_thigh=-40, l_knee=60)), (0, 0, 0.68)),
    (44, merge(RIFLE_LOW, legs()), (0, 0, 0.66))], loop=False)
clip("KS_Trav_Slide", [
    (1, merge(RIFLE_LOW, legs(l_thigh=-20, l_knee=40)), (0, 0, -0.05)),
    (8, merge(RIFLE_LOW, {"Spine": [(X, 18)], "LeftUpperLeg": [(X, -92)], "LeftLowerLeg": [(X, 30)], "RightUpperLeg": [(X, -70)], "RightLowerLeg": [(X, 110)], "RightFoot": [(X, -20)]}), (0, 0, -0.52)),
    (22, merge(RIFLE_LOW, {"Spine": [(X, 20)], "LeftUpperLeg": [(X, -95)], "LeftLowerLeg": [(X, 26)], "RightUpperLeg": [(X, -74)], "RightLowerLeg": [(X, 116)], "RightFoot": [(X, -22)]}), (0, 0, -0.55)),
    (34, merge(RIFLE_LOW, {"Spine": [(X, 12)]}, legs(l_thigh=-40, r_thigh=-20, l_knee=70, r_knee=60)), (0, 0, -0.28)),
    (44, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Trav_Freefall_Spread", [
    (1, merge(RIFLE_LOW, {"LeftUpperArm": [(Y, -108), (Z, -10)], "RightUpperArm": [(Y, 108), (Z, 10)], "LeftLowerArm": [(Z, -30)], "RightLowerArm": [(Z, 30)],
                          "Spine": [(X, -8)], "Head": [(X, -14)], "LeftUpperLeg": [(Z, -14)], "RightUpperLeg": [(Z, 14)], "LeftLowerLeg": [(X, 22)], "RightLowerLeg": [(X, 22)]}), (0, 0, 0.02)),
    (20, merge(RIFLE_LOW, {"LeftUpperArm": [(Y, -114), (Z, -14)], "RightUpperArm": [(Y, 114), (Z, 14)], "LeftLowerArm": [(Z, -34)], "RightLowerArm": [(Z, 34)],
                           "Spine": [(X, -10)], "Head": [(X, -16)], "LeftUpperLeg": [(Z, -20)], "RightUpperLeg": [(Z, 20)], "LeftLowerLeg": [(X, 26)], "RightLowerLeg": [(X, 26)]}), (0, 0, 0.0)),
    (40, merge(RIFLE_LOW, {"LeftUpperArm": [(Y, -108), (Z, -10)], "RightUpperArm": [(Y, 108), (Z, 10)], "LeftLowerArm": [(Z, -30)], "RightLowerArm": [(Z, 30)],
                           "Spine": [(X, -8)], "Head": [(X, -14)], "LeftUpperLeg": [(Z, -14)], "RightUpperLeg": [(Z, 14)], "LeftLowerLeg": [(X, 22)], "RightLowerLeg": [(X, 22)]}), (0, 0, 0.02))])
clip("KS_Trav_Freefall_Dive", [
    (1, merge(RIFLE_LOW, {"LeftUpperArm": [(Y, -108)], "RightUpperArm": [(Y, 108)], "Spine": [(X, -8)]}), (0, 0, 0.02)),
    (16, merge(RIFLE_LOW, {"LeftUpperArm": [(Y, -168), (Z, -6)], "RightUpperArm": [(Y, 168), (Z, 6)], "Spine": [(X, -24)], "Head": [(X, -26)],
                           "LeftUpperLeg": [(X, 14)], "RightUpperLeg": [(X, 14)], "LeftLowerLeg": [(X, 12)], "RightLowerLeg": [(X, 12)]}), (0, 0, 0.28)),
    (30, merge(RIFLE_LOW, {"LeftUpperArm": [(Y, -176), (Z, -4)], "RightUpperArm": [(Y, 176), (Z, 4)], "Spine": [(X, -30)], "Head": [(X, -30)],
                           "LeftUpperLeg": [(X, 18)], "RightUpperLeg": [(X, 18)]}), (0, 0, 0.30))], loop=False)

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
    clip(f"KS_{w}_Reload", [
        (1, merge(base, legs()), (0, 0, -0.02)),
        (8, merge(base, {"RightUpperArm": [(Z, 34), (Y, -34)], "RightLowerArm": [(Z, 72)], "Head": [(X, 10)]}), (0, 0, -0.05)),
        (18, merge(base, {"RightUpperArm": [(Z, 30), (Y, -36)], "RightLowerArm": [(Z, 78)], "LeftUpperArm": [(Z, 60), (Y, -50)], "LeftLowerArm": [(Z, 70)], "Head": [(X, 12)]}), (0, 0, -0.06)),
        (30, merge(base, {"RightUpperArm": [(Z, 32), (Y, -30)], "RightLowerArm": [(Z, 74)], "LeftUpperArm": [(Z, 40), (Y, -30)], "LeftLowerArm": [(Z, 50)], "Head": [(X, 8)]}), (0, 0, -0.05)),
        (40, merge(base, {"RightUpperArm": [(Z, 36), (Y, -18)], "RightLowerArm": [(Z, 56)], "LeftUpperArm": [(Z, 30), (Y, -20)], "LeftLowerArm": [(Z, 40)]}), (0, 0, -0.04)),
        (50, merge(base, legs()), (0, 0, -0.03))], loop=False)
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
