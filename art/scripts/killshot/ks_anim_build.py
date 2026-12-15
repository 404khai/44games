# Builds every Killshot action. 30 fps, in-place (no root motion); the rig's Hips carries the bob.
import math
exec(open(REPO + "/art/scripts/killshot/ks_anim_lib.py").read())
exec(open(REPO + "/art/scripts/killshot/ks_anim_bases.py").read())

TAU = math.tau
def osc(t, amp, phase=0.0): return amp*math.sin(TAU*t + phase)

# ---------------------------------------------------------------- locomotion
def loco(name, *, base, cadence, stride, knee, lean, bob, arm_amp, dir_deg=0.0, crouch=0.0, hips_drop=0.0, keys=9, extra=None):
    """One in-place cycle. dir_deg: 0 = forward, 90 = to the robot's left, 180 = back."""
    d = math.radians(dir_deg); fx, fz = math.cos(d), math.sin(d)
    out = []
    for k in range(keys):
        t = k/(keys - 1) if k else 0.0
        s = math.sin(TAU*t); s2 = math.sin(2*TAU*t)
        # leg swing projected along the movement direction; abduction covers the sideways component
        l_sw, r_sw = s, -s
        l_k = max(0.0, -s)*knee + 8 + crouch*40
        r_k = max(0.0, s)*knee + 8 + crouch*40
        l_a = -l_sw*0.35*stride + (8 + crouch*30)
        r_a = -r_sw*0.35*stride + (8 + crouch*30)
        legs_ = legs(l_thigh=-l_sw*stride*fx, r_thigh=-r_sw*stride*fx,
                     l_knee=l_k, r_knee=r_k, l_ankle=l_a, r_ankle=r_a,
                     l_abd=l_sw*stride*fz*0.8 + crouch*6, r_abd=r_sw*stride*fz*0.8 + crouch*6)
        torso = {"Spine": [(X, lean), (Z, osc(t, 3*fz))], "Chest": [(X, lean*0.4)], "Neck": [(X, -lean*0.6)],
                 "Head": [(X, -lean*0.3), (Z, -osc(t, 2*fz))]}
        arms = {}
        if extra is None:
            arms = {"LeftUpperArm": [(Y, -arm_amp*s*fx)] if False else []}
        spec = merge(base, legs_, torso)
        # arm counter-swing layered on top of the weapon stance
        # a solved stance owns its arm bones; only euler-based arms take a counter-swing
        for bone, amp in (("RightUpperArm", 1.0), ("LeftUpperArm", -1.0)):
            cur = spec.get(bone)
            if isinstance(cur, list):
                spec = merge(spec, {bone: cur + [(X, arm_amp*0.35*s*amp)]})
        if extra: spec = merge(spec, extra(t))
        hips = (osc(t, 0.012*fz), 0, -bob - bob*math.cos(2*TAU*t)*0.5 - hips_drop)
        out.append((1 + t*(cadence-1), spec, hips))
    return clip(name, out, loop=True)

for tag, cadence, stride, knee, lean, arm in (("Walk", 32, 16, 26, 2, 12), ("Jog", 26, 24, 38, 4, 18),
                                              ("Run", 22, 32, 52, 7, 24), ("Sprint", 18, 40, 62, 12, 30)):
    loco(f"KS_Loco_{tag}", base=RIFLE_LOW, cadence=cadence, stride=stride, knee=knee, lean=lean, bob=0.02 + stride*0.0004, arm_amp=arm)
    loco(f"KS_Loco_{tag}_Pistol", base=PISTOL_LOW, cadence=cadence, stride=stride, knee=knee, lean=lean, bob=0.02 + stride*0.0004, arm_amp=arm)
# 8-way strafes, walk and run, rifle in hand
DIRS = (("F", 0), ("FL", 45), ("L", 90), ("BL", 135), ("B", 180), ("BR", 225), ("R", 270), ("FR", 315))
for dname, deg in DIRS:
    loco(f"KS_Loco_Strafe_Walk_{dname}", base=RIFLE_LOW, cadence=30, stride=13, knee=22, lean=2, bob=0.015, arm_amp=8, dir_deg=deg)
    loco(f"KS_Loco_Strafe_Run_{dname}", base=RIFLE_LOW, cadence=22, stride=22, knee=38, lean=5, bob=0.028, arm_amp=14, dir_deg=deg)
# crouch
loco("KS_Loco_Crouch_Idle", base=RIFLE_LOW, cadence=60, stride=2, knee=10, lean=6, bob=0.004, arm_amp=2, crouch=1.0, hips_drop=0.34, keys=5)
loco("KS_Loco_Crouch_Walk", base=RIFLE_LOW, cadence=36, stride=12, knee=20, lean=8, bob=0.01, arm_amp=6, crouch=1.0, hips_drop=0.34, keys=7)
for dname, deg in (("L", 90), ("R", 270), ("F", 0), ("B", 180)):
    loco(f"KS_Loco_Crouch_Strafe_{dname}", base=RIFLE_LOW, cadence=36, stride=10, knee=16, lean=8, bob=0.01, arm_amp=4, crouch=1.0, hips_drop=0.34, dir_deg=deg, keys=7)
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
