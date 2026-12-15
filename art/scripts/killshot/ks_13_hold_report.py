"""Measure the hold, not just the grip: where the stock sits, where the eye is relative to the sight
line, where the support hand is relative to the magazine, and which way the barrel points relative to
the way the body faces.

Run inside Blender on art/blender/killshot.blend, after any change to the stances:

  KS_REPO=<repo> blender -b art/blender/killshot.blend --python art/scripts/killshot/ks_13_hold_report.py

One line per stance, in the model's own frame (the runner faces -Y, +X is his left, +Z is up):

  muzzle_yaw    degrees the bore is turned off the body's forward line, +ve toward his left
  muzzle_pitch  +ve up
  stock         distance from the rifle's butt plate to the right shoulder pocket, metres
  eye_line      distance from the modelled eye to the rifle's sight line (Sight_Rear -> Sight_Front)
  eye_angle     angle between the gaze and the sight line, degrees
  support       distance the support hand sits forward of the magazine well, metres
  elbow R/L     flexion, degrees
  reach R/L     how much of the 0.494 m arm the solve used
"""
import bpy, os, sys, math
from mathutils import Vector

G = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(bpy.data.filepath))))
os.environ.setdefault("KS_REPO", G)
def ex(p):
    exec(compile(open(os.path.join(G, p)).read(), p, "exec"), globals())

ex("art/scripts/killshot/ks_lib.py")
ex("art/scripts/killshot/ks_pose.py")
exec(compile(open(os.path.join(G, "art/scripts/killshot/ks_check.py")).read(), "ks_check.py", "exec"), globals())
ex("art/scripts/killshot/ks_poses.py")
ex("art/scripts/killshot/ks_04_weapons.py")
ex("art/scripts/killshot/ks_anim_lib.py")
ex("art/scripts/killshot/ks_anim_bases.py")

ARM = 0.494
FORWARD = Vector((0.0, -1.0, 0.0))   # the rig faces -Y in its own frame
LEFT = Vector((1.0, 0.0, 0.0))


def marker_world(col, name):
    o = child(col, name)
    return o.matrix_world.translation.copy() if o else None


def yaw_of(v):
    return math.degrees(math.atan2(v.x, -v.y))


def eye_world():
    head = RIG.matrix_world @ RIG.pose.bones["Head"].matrix
    # the head bone's +Z is the face direction, +Y is up the skull
    return (head.translation + head.to_3x3() @ Vector((0.0, 0.035, 0.085))).copy()


rows = []
for name, meta in STANCES.items():
    apply(globals()[name], (0, 0, 0))
    if meta["weapon"]:
        hide_weapon(PISTOL, meta["weapon"] != "Pistol"); hide_weapon(RIFLE, meta["weapon"] != "Rifle")
        wroot(C[meta["weapon"]]).matrix_world = meta["world"]
        bpy.context.view_layer.update()
    col = C[meta["weapon"]] if meta["weapon"] else None
    row = {"name": name}
    if col:
        rear = marker_world(col, "Sight_Rear")
        front = marker_world(col, "Sight_Front")
        muzzle = meta["muzzle"]
        row["muzzle_yaw"] = yaw_of(muzzle.normalized())
        row["muzzle_pitch"] = math.degrees(math.asin(max(-1.0, min(1.0, muzzle.normalized().z))))
        if meta["weapon"] == "Rifle":
            stock = marker_world(col, "Stock_Shoulder")
            pocket = RIG.matrix_world @ RIG.pose.bones["RightUpperArm"].head + Vector((0.0, -0.09, -0.03))
            row["stock"] = (stock - pocket).length
            sup = marker_world(col, "Grip_Support")
            well = marker_world(col, "Magazine_Socket")
            row["support"] = (sup - well).dot(Vector((0.0, -1.0, 0.0)))
        if rear and front:
            eye = eye_world()
            d = (front - rear).normalized()
            off = eye - rear
            perp = (off - d * off.dot(d)).length
            row["eye_line"] = perp
            gaze = ((RIG.matrix_world @ RIG.pose.bones["Head"].matrix).to_3x3() @ Vector((0, 0, 1))).normalized()
            row["eye_angle"] = math.degrees(gaze.angle(d))
    for side in ("Right", "Left"):
        ua = RIG.pose.bones[side + "UpperArm"]; la = RIG.pose.bones[side + "LowerArm"]; ha = RIG.pose.bones[side + "Hand"]
        v1 = (la.head - ua.head).normalized(); v2 = (ha.head - la.head).normalized()
        row["elbow_" + side[0]] = math.degrees(v1.angle(v2))
        row["reach_" + side[0]] = (ha.head - ua.head).length / ARM
    rows.append(row)

def fmt(v, spec="%.2f"):
    return spec % v if isinstance(v, float) else "--"

print("\n%-12s %8s %6s %6s %6s %6s %6s %5s %5s %5s %5s" % (
    "stance", "yaw", "pitch", "stock", "eyeLin", "eyeAng", "supp", "elbR", "elbL", "rchR", "rchL"))
for r in rows:
    print("%-12s %8s %6s %6s %6s %6s %6s %5s %5s %5s %5s" % (
        r["name"], fmt(r.get("muzzle_yaw", "--")), fmt(r.get("muzzle_pitch", "--")),
        fmt(r.get("stock", 0.0), "%.3f") if "stock" in r else "   --",
        fmt(r.get("eye_line", 0.0), "%.3f") if "eye_line" in r else "   --",
        fmt(r.get("eye_angle", 0.0), "%.1f") if "eye_angle" in r else "   --",
        fmt(r.get("support", 0.0), "%.3f") if "support" in r else "   --",
        fmt(r.get("elbow_R", 0.0), "%.0f"), fmt(r.get("elbow_L", 0.0), "%.0f"),
        fmt(r.get("reach_R", 0.0), "%.2f"), fmt(r.get("reach_L", 0.0), "%.2f")))
print("HOLD REPORT DONE")
