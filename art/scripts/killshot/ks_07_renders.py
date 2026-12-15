# Final render set into the captain's render folder, plus reference comparisons.
import bpy
D = RENDERS
setup_render()
sc = bpy.context.scene
sc.eevee.taa_render_samples = 48
hide_weapon(PISTOL, True); hide_weapon(RIFLE, True)
for o in C["Weapon_Preview"].all_objects: o.hide_render = True
from mathutils import Vector
# cameras
CF = cam("R_Cam_Front", (0, -4.4, 1.15), (0, 0, 1.02), 62, C["Environment"])
CS = cam("R_Cam_Side", (4.4, 0, 1.15), (0, 0, 1.02), 62, C["Environment"])
CB = cam("R_Cam_Back", (0, 4.4, 1.15), (0, 0, 1.02), 62, C["Environment"])
CQ = cam("R_Cam_3Q", (-3.0, -3.6, 1.9), (0, 0, 1.02), 62, C["Environment"])
def shot(name, c, rx=1080, ry=1350, pct=100):
    snap(f"{D}{name}.png", c, rx, ry, pct)
# --- T-pose sheet
reset_pose(); ground()
shot("tpose-front", CF); shot("tpose-side", CS); shot("tpose-back", CB); shot("tpose-3q", CQ)
# --- hero (display pose from the approved reference)
apply_pose("reference")
shot("hero-front", CF); shot("hero-3q", CQ); shot("hero-side", CS); shot("hero-back", CB)
ch = cam("R_Cam_Head", (-1.05, -2.2, 2.05), (0, -0.05, 1.62), 85, C["Environment"])
shot("closeup-head-hero", ch, 1200, 1200)
# --- extreme poses
for p in ("deep_squat", "arms_overhead"):
    apply_pose(p); shot(f"pose-{p.replace('_','-')}-front", CF); shot(f"pose-{p.replace('_','-')}-side", CS, 1080, 1080)
# --- weapon poses
side = pose_pistol_aim(); shot("pose-pistol-aim-3q", CQ); shot("pose-pistol-aim-front", CF)
hp = RIG.matrix_world @ RIG.pose.bones["RightHand"].head
cg = cam("R_Cam_Grip", hp + Vector((-0.35, -0.45, 0.25)), hp + Vector((0, -0.05, 0.0)), 70, C["Environment"])
shot("closeup-pistol-grip", cg, 1200, 1200)
pose_rifle_aim(); shot("pose-rifle-aim-3q", CQ); shot("pose-rifle-aim-front", CF)
hp = RIG.matrix_world @ RIG.pose.bones["RightHand"].head
cg.location = hp + Vector((0.45, -0.45, 0.2)); O["R_Cam_Grip_Target"].location = hp + Vector((0, -0.22, 0.0))
shot("closeup-rifle-grip", cg, 1200, 1200)
# --- close-ups on the model details
apply_pose("reference")
hd = RIG.matrix_world @ RIG.pose.bones["Head"].head
c = cam("R_Cam_HeadCU", hd + Vector((-0.55, -0.75, 0.35)), hd + Vector((0, 0, 0.05)), 90, C["Environment"]); shot("closeup-head", c, 1200, 1200)
c.location = hd + Vector((-0.35, -0.55, -0.55)); O["R_Cam_HeadCU_Target"].location = hd + Vector((0, 0, -0.55)); shot("closeup-torso", c, 1200, 1200)
kn = RIG.matrix_world @ RIG.pose.bones["LeftLowerLeg"].head
c = cam("R_Cam_Leg", kn + Vector((0.55, -0.85, 0.15)), kn + Vector((0, 0, -0.25)), 85, C["Environment"]); shot("closeup-shin-heel", c, 1200, 1200)
sh = RIG.matrix_world @ RIG.pose.bones["RightUpperArm"].head
c.location = sh + Vector((-0.75, -0.85, 0.3)); O["R_Cam_Leg_Target"].location = sh; shot("closeup-pauldron", c, 1200, 1200)
# --- weapons on their own (character parked out of frame, weapon centred)
RIG.location = (0, 0, -40)   # park the character out of frame (hide_render is unreliable through collections)
hide_weapon(RIFLE, True); hide_weapon(PISTOL, False)
place_weapon(PISTOL, "Grip", Matrix.Translation((0, 0, 0.90)) @ Matrix.Rotation(R(90), 4, 'X'))
CW = cam("R_Cam_W", (0.70, -0.55, 1.02), (0, 0.0, 0.90), 85, C["Environment"])
shot("pistol-3q", CW, 1400, 1000)
CW.location = (1.35, -0.045, 0.90); O["R_Cam_W_Target"].location = (0.0, -0.045, 0.90)
shot("pistol-side", CW, 1500, 1050)
CW.location = (0.55, -0.62, 1.35); shot("pistol-high", CW, 1400, 1000)
hide_weapon(PISTOL, True); hide_weapon(RIFLE, False)
place_weapon(RIFLE, "Grip", Matrix.Translation((0, 0, 0.90)) @ Matrix.Rotation(R(90), 4, 'X'))
CW.location = (2.2, -0.05, 0.90); O["R_Cam_W_Target"].location = (0, -0.20, 0.90); CW.data.lens = 50
shot("rifle-side", CW, 1700, 700)
CW.location = (1.5, -1.5, 1.30); CW.data.lens = 60; shot("rifle-3q", CW, 1600, 900)
CW.location = (1.1, -1.1, 2.05); shot("rifle-top", CW, 1600, 900)
RIG.location = (0, 0, 0)
print("renders done")
