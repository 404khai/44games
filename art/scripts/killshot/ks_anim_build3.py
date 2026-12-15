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
# takedowns (the target is implied; these read as Killshot's own body mechanics)
clip("KS_Takedown_Behind", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                            (10, merge(RIFLE_LOW, {"Spine": [(Z, -18)], "RightUpperArm": [(Z, 80), (Y, -10)], "RightLowerArm": [(Z, 20)], "LeftUpperArm": [(Z, 70), (Y, -20)]},
                                      legs(l_thigh=-20, l_knee=44)), (0, 0, -0.10)),
                            (20, merge(RIFLE_LOW, {"Spine": [(Z, 26)], "Chest": [(Z, 12)], "RightUpperArm": [(Z, 120), (Y, -6)], "RightLowerArm": [(Z, 30)], "LeftUpperArm": [(Z, 96), (Y, -30)], "Head": [(X, 8)]},
                                      legs(l_thigh=-34, r_thigh=-10, l_knee=56, r_knee=40)), (0, 0, -0.16)),
                            (30, merge(RIFLE_LOW, {"Spine": [(Z, 8)], "RightUpperArm": [(Z, 70), (Y, -16)]}, legs(l_thigh=-16, l_knee=30)), (0, 0, -0.08)),
                            (40, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Takedown_Front", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                           (8, merge(RIFLE_LOW, {"Spine": [(X, 12)], "RightUpperArm": [(Z, 96), (Y, -34)], "RightLowerArm": [(Z, 34)], "LeftUpperArm": [(Z, 70), (Y, -40)]},
                                     legs(l_thigh=-26, l_knee=50)), (0, 0, -0.12)),
                           (18, merge(RIFLE_LOW, {"Spine": [(X, 22), (Z, -10)], "RightUpperArm": [(Z, 120), (Y, -10)], "RightLowerArm": [(Z, 50)], "LeftUpperArm": [(Z, 100), (Y, -20)], "Head": [(X, 10)]},
                                     legs(l_thigh=-40, r_thigh=-16, l_knee=64, r_knee=46)), (0, 0, -0.20)),
                           (28, merge(RIFLE_LOW, {"Spine": [(X, 6)]}, legs(l_thigh=-14, l_knee=26)), (0, 0, -0.06)),
                           (38, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
clip("KS_Execution", [(1, merge(RIFLE_LOW, legs()), (0, 0, -0.02)),
                      (10, merge(RIFLE_LOW, {"Spine": [(Z, -22)], "RightUpperArm": [(Z, 40), (Y, -60)], "RightLowerArm": [(Z, 70)], "Head": [(X, 6)]}, legs(l_knee=18)), (0, 0, -0.06)),
                      (20, merge(RIFLE_LOW, {"Spine": [(Z, -30), (X, 10)], "RightUpperArm": [(Z, 60), (Y, -80)], "RightLowerArm": [(Z, 40)], "LeftUpperArm": [(Z, 60), (Y, -50)], "Head": [(X, 10)]}, legs(l_thigh=-20, l_knee=40)), (0, 0, -0.12)),
                      (28, merge(RIFLE_LOW, {"Spine": [(Z, 18), (X, 18)], "RightUpperArm": [(Z, 120), (Y, -20)], "RightLowerArm": [(Z, 14)], "LeftUpperArm": [(Z, 70), (Y, -20)], "Head": [(X, 12)]}, legs(l_thigh=-34, r_thigh=-14, l_knee=58, r_knee=42)), (0, 0, -0.22)),
                      (40, merge(RIFLE_LOW, {"Spine": [(Z, 6)]}, legs(l_knee=22)), (0, 0, -0.06)),
                      (52, merge(RIFLE_LOW, legs()), (0, 0, -0.02))], loop=False)
print("all actions:", len([a for a in bpy.data.actions if a.name.startswith("KS_")]))
