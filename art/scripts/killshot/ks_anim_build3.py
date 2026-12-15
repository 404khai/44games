# Reactions, deaths and takedowns.
exec(open(REPO + "/art/scripts/killshot/ks_anim_lib.py").read())
exec(open(REPO + "/art/scripts/killshot/ks_anim_bases.py").read())

clip("KS_React_Hit_Front", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                            (4, merge(RIFLE_LOW, {"Spine": [(X, -16)], "Chest": [(X, -8)], "Head": [(X, -14)], "LeftUpperArm": [(Z, 30), (Y, -20)]}, legs(l_knee=14)), (0, 0, -0.05)),
                            (12, merge(RIFLE_LOW, {"Spine": [(X, -6)], "Head": [(X, -6)]}, legs(l_knee=8)), (0, 0, -0.03)),
                            (22, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_React_Hit_Back", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                           (4, merge(RIFLE_LOW, {"Spine": [(X, 20)], "Chest": [(X, 8)], "Head": [(X, 16)], "LeftUpperArm": [(Z, -20), (Y, -30)]}, legs(l_thigh=-6, l_knee=18)), (0, 0, -0.06)),
                           (12, merge(RIFLE_LOW, {"Spine": [(X, 10)], "Head": [(X, 8)]}, legs(l_knee=12)), (0, 0, -0.04)),
                           (24, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_React_Stagger", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                          (6, merge(RIFLE_LOW, {"Spine": [(X, -10), (Z, 12)], "Head": [(X, -8), (Z, 10)]}, legs(l_thigh=-18, r_thigh=10, l_knee=30, r_knee=16)), (0.03, 0, -0.06)),
                          (14, merge(RIFLE_LOW, {"Spine": [(X, 6), (Z, -10)], "Head": [(X, 4), (Z, -8)]}, legs(l_thigh=-6, r_thigh=-14, l_knee=20, r_knee=28)), (-0.03, 0, -0.05)),
                          (24, merge(RIFLE_LOW, {"Spine": [(Z, 4)]}, legs(l_knee=12)), (0.01, 0, -0.03)),
                          (34, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_React_Knockdown", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                            (6, merge(RIFLE_LOW, {"Spine": [(X, -24)], "Head": [(X, -18)]}, legs(l_thigh=-30, l_knee=50)), (0, 0, -0.16)),
                            (16, merge(RIFLE_LOW, {"Spine": [(X, -50)], "Head": [(X, -20)], "LeftUpperArm": [(Z, 40), (Y, -40)], "RightUpperArm": [(Z, 30), (Y, 30)]},
                                      legs(l_thigh=-70, r_thigh=-40, l_knee=80, r_knee=60)), (0, 0.10, -0.62)),
                            (28, merge(RIFLE_LOW, {"Spine": [(X, -72)], "Head": [(X, -10)], "LeftUpperArm": [(Z, 60), (Y, -60)], "RightUpperArm": [(Z, 40), (Y, 40)]},
                                      legs(l_thigh=-84, r_thigh=-60, l_knee=60, r_knee=40)), (0, 0.34, -0.86)),
                            (40, merge(RIFLE_LOW, {"Spine": [(X, -76)], "Head": [(X, -6)], "LeftUpperArm": [(Z, 64), (Y, -62)], "RightUpperArm": [(Z, 44), (Y, 44)]},
                                      legs(l_thigh=-86, r_thigh=-62, l_knee=56, r_knee=38)), (0, 0.36, -0.88))], loop=False)
clip("KS_React_GetUp", [(1, merge(RIFLE_LOW, {"Spine": [(X, -76)], "LeftUpperArm": [(Z, 64), (Y, -62)], "RightUpperArm": [(Z, 44), (Y, 44)]},
                                  legs(l_thigh=-86, r_thigh=-62, l_knee=56, r_knee=38)), (0, 0.36, -0.88)),
                        (12, merge(RIFLE_LOW, {"Spine": [(X, -40)], "LeftUpperArm": [(Z, 60), (Y, -50)]}, legs(l_thigh=-60, r_thigh=-40, l_knee=90, r_knee=70)), (0, 0.18, -0.62)),
                        (24, merge(RIFLE_LOW, {"Spine": [(X, 18)]}, legs(l_thigh=-40, r_thigh=-20, l_knee=70, r_knee=50)), (0, 0.04, -0.30)),
                        (36, merge(RIFLE_LOW, {"Spine": [(X, 8)]}, legs(l_knee=24)), (0, 0, -0.08)),
                        (46, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_React_Death_Head", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                             (5, merge(RIFLE_LOW, {"Head": [(X, -26)], "Neck": [(X, -18)], "Spine": [(X, -8)]}, legs(l_knee=16)), (0, 0, -0.06)),
                             (18, merge(RIFLE_LOW, {"Head": [(X, -10)], "Neck": [(X, -6)], "Spine": [(X, -14)], "LeftUpperArm": [(Z, 20), (Y, -30)]},
                                       legs(l_thigh=-40, r_thigh=-20, l_knee=70, r_knee=50)), (0, 0.06, -0.44)),
                             (30, merge(RIFLE_LOW, {"Head": [(X, 14)], "Spine": [(X, -20)], "LeftUpperArm": [(Z, 40), (Y, -50)], "RightUpperArm": [(Z, 20), (Y, 40)]},
                                       legs(l_thigh=-70, r_thigh=-50, l_knee=60, r_knee=40)), (0, 0.20, -0.80)),
                             (42, merge(RIFLE_LOW, {"Head": [(X, 20)], "Spine": [(X, -24)], "LeftUpperArm": [(Z, 46), (Y, -56)], "RightUpperArm": [(Z, 24), (Y, 46)]},
                                       legs(l_thigh=-74, r_thigh=-54, l_knee=56, r_knee=38)), (0, 0.22, -0.84))], loop=False)
clip("KS_React_Death_Body", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                             (6, merge(RIFLE_LOW, {"Spine": [(X, 22)], "Head": [(X, 14)]}, legs(l_thigh=-20, r_thigh=-10, l_knee=40, r_knee=30)), (0, 0, -0.18)),
                             (18, merge(RIFLE_LOW, {"Spine": [(X, 40)], "Head": [(X, 10)], "LeftUpperArm": [(Z, -10), (Y, -40)], "RightUpperArm": [(Z, -10), (Y, 40)]},
                                       legs(l_thigh=-50, r_thigh=-30, l_knee=90, r_knee=70)), (0, -0.10, -0.56)),
                             (32, merge(RIFLE_LOW, {"Spine": [(X, 54)], "Head": [(X, 6)], "LeftUpperArm": [(Z, -20), (Y, -50)], "RightUpperArm": [(Z, -20), (Y, 50)]},
                                       legs(l_thigh=-70, r_thigh=-50, l_knee=100, r_knee=80)), (0, -0.24, -0.82)),
                             (44, merge(RIFLE_LOW, {"Spine": [(X, 58)], "Head": [(X, 4)], "LeftUpperArm": [(Z, -22), (Y, -52)], "RightUpperArm": [(Z, -22), (Y, 52)]},
                                       legs(l_thigh=-72, r_thigh=-52, l_knee=104, r_knee=84)), (0, -0.26, -0.86))], loop=False)
# Takedowns are built on four beats so each one reads as an action rather than an arm flourish:
# settle (hips drop, lead foot forward, hands close), lock (spine twists, grip taken, weight over the
# front foot), drop (hips go down and round, weapon tucked out of the swing), recover to the low ready.
clip("KS_Takedown_Behind", [
    (1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
    # settle: crouch behind the target, weapon pulled in under the arm
    (9, merge(RIFLE_LOW, {"Spine": [(Z, -14), (X, 10)], "Chest": [(Z, -6)], "Head": [(X, -8)],
                          "RightUpperArm": [(Z, 34), (Y, -18)], "RightLowerArm": [(Z, 58)]},
              legs(l_thigh=-26, r_thigh=-16, l_knee=48, r_knee=40)), (0, 0, -0.16)),
    # lock: hands on the target's head and collar, spine twisted, chest over the front foot
    (18, merge(RIFLE_LOW, {"Spine": [(Z, 22), (X, 16)], "Chest": [(Z, 12)], "Head": [(X, -6), (Z, -14)],
                           "LeftUpperArm": [(Z, 104), (Y, -34)], "LeftLowerArm": [(Z, 46)],
                           "RightUpperArm": [(Z, 62), (Y, -10)], "RightLowerArm": [(Z, 74)]},
              legs(l_thigh=-40, r_thigh=-22, l_knee=66, r_knee=52)), (0, 0, -0.26)),
    # drop: hips to the floor with the target, torso rounds, weapon stays tucked on the left side
    (30, merge(RIFLE_LOW, {"Spine": [(Z, 30), (X, 34)], "Chest": [(Z, 10), (X, 8)], "Head": [(X, -10), (Z, -18)],
                           "LeftUpperArm": [(Z, 120), (Y, -46)], "LeftLowerArm": [(Z, 30)],
                           "RightUpperArm": [(Z, 40), (Y, -6)], "RightLowerArm": [(Z, 84)]},
              legs(l_thigh=-76, r_thigh=-56, l_knee=104, r_knee=88)), (0, 0, -0.34)),
    (42, merge(RIFLE_LOW, {"Spine": [(Z, 10), (X, 14)], "Head": [(X, -6)]}, legs(l_thigh=-30, r_thigh=-20, l_knee=52, r_knee=44)), (0, 0, -0.24)),
    (52, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Takedown_Front", [
    (1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
    # strike and catch: lead hand drives into the target's chest, weapon swept to the left hip
    (9, merge(RIFLE_LOW, {"Spine": [(X, 14), (Z, -12)], "Head": [(X, -10)],
                          "LeftUpperArm": [(Z, 118), (Y, -40)], "LeftLowerArm": [(Z, 22)],
                          "RightUpperArm": [(Z, 30), (Y, -14)], "RightLowerArm": [(Z, 62)]},
              legs(l_thigh=-30, r_thigh=-10, l_knee=54, r_knee=38)), (0, -0.04, -0.14)),
    # turn and drive down: hips rotate away, shoulder into the chest, both hands controlling
    (19, merge(RIFLE_LOW, {"Spine": [(X, 24), (Z, 26)], "Chest": [(Z, 14)], "Head": [(X, -8), (Z, -20)],
                           "LeftUpperArm": [(Z, 132), (Y, -30)], "LeftLowerArm": [(Z, 34)],
                           "RightUpperArm": [(Z, 54), (Y, -12)], "RightLowerArm": [(Z, 76)]},
               legs(l_thigh=-52, r_thigh=-30, l_knee=78, r_knee=60)), (0, -0.02, -0.22)),
    # follow the body down, weapon clear of the drop
    (30, merge(RIFLE_LOW, {"Spine": [(X, 34), (Z, 30)], "Chest": [(Z, 10)], "Head": [(X, -12), (Z, -16)],
                           "LeftUpperArm": [(Z, 118), (Y, -52)], "LeftLowerArm": [(Z, 26)],
                           "RightUpperArm": [(Z, 40), (Y, -8)], "RightLowerArm": [(Z, 88)]},
               legs(l_thigh=-84, r_thigh=-58, l_knee=110, r_knee=90)), (0, 0, -0.36)),
    (42, merge(RIFLE_LOW, {"Spine": [(X, 12), (Z, 8)]}, legs(l_thigh=-28, l_knee=50, r_knee=42)), (0, 0, -0.22)),
    (52, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Execution", [
    (1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
    # step in and drive the target down: hips low, shoulder over the lead knee
    (10, merge(RIFLE_LOW, {"Spine": [(X, 18), (Z, -8)], "Head": [(X, -10)],
                           "LeftUpperArm": [(Z, 110), (Y, -34)], "LeftLowerArm": [(Z, 24)]},
               legs(l_thigh=-40, r_thigh=-18, l_knee=70, r_knee=48)), (0, -0.03, -0.24)),
    # kneel on the target and bring the muzzle down over them
    (20, merge(RIFLE_AIM, {"Spine": [(X, 26)], "Chest": [(X, 6)], "Head": [(X, 16), (Z, 34)]},
               legs(l_thigh=-92, r_thigh=-40, l_knee=118, r_knee=70, l_ankle=-16)), (0, -0.02, -0.34)),
    # shot: the recoil rides on the solved arm
    (26, bump(merge(RIFLE_AIM, {"Spine": [(X, 28)], "Head": [(X, 18), (Z, 34)]},
                    legs(l_thigh=-94, r_thigh=-42, l_knee=120, r_knee=72, l_ankle=-16)), "RightUpperArm", X, -7),
     (0, -0.02, -0.32)),
    (34, merge(RIFLE_AIM, {"Spine": [(X, 24)], "Head": [(X, 14), (Z, 34)]},
               legs(l_thigh=-88, r_thigh=-38, l_knee=112, r_knee=66, l_ankle=-14)), (0, -0.02, -0.32)),
    (46, merge(RIFLE_LOW, {"Spine": [(X, 12)]}, legs(l_thigh=-40, r_thigh=-20, l_knee=64, r_knee=46)), (0, 0, -0.20)),
    (58, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
print("all actions:", len([a for a in bpy.data.actions if a.name.startswith("KS_")]))
