"""Rebuild the base stances and report what the IK solve actually produced.

Run inside Blender on art/blender/killshot.blend:
  KS_REPO=<repo> blender -b art/blender/killshot.blend --python art/scripts/killshot/ks_09_validate.py

For every stance it prints the residual between each hand's grip socket and the weapon marker it
should be holding, the elbow flexion, and the muzzle direction, and it fails if a hand is more than
`TOL` off its marker. That is the check the first animation pass did not have: the poses rendered as
"arms out, weapon floating" while every script ran clean.
"""
import bpy, os, sys, math
from mathutils import Vector

TOL = 0.002
GazeMax = 30.0
G = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(bpy.data.filepath))))
os.environ.setdefault("KS_REPO", G)
def ex(p):
    src = os.path.join(G, p)
    exec(compile(open(src).read(), p, "exec"), globals())

ex("art/scripts/killshot/ks_lib.py")
ex("art/scripts/killshot/ks_pose.py")
exec(compile(open(os.path.join(G, "art/scripts/killshot/ks_check.py")).read(), "ks_check.py", "exec"), globals())
ex("art/scripts/killshot/ks_poses.py")
ex("art/scripts/killshot/ks_04_weapons.py")
ex("art/scripts/killshot/ks_anim_lib.py")
ex("art/scripts/killshot/ks_anim_bases.py")

failures = []
for name, meta in STANCES.items():
    apply(globals()[name], (0, 0, 0))
    if meta["weapon"]:
        # the stance recorded where it seated the weapon; later stances park the other one at x=60
        hide_weapon(PISTOL, meta["weapon"] != "Pistol"); hide_weapon(RIFLE, meta["weapon"] != "Rifle")
        wroot(C[meta["weapon"]]).matrix_world = meta["world"]
        bpy.context.view_layer.update()
    worst = 0.0
    line = []
    targets = {side: (marker, frame) for side, marker, frame in meta.get("targets", [])}
    for side in ("Right", "Left"):
        ua = RIG.pose.bones[side + "UpperArm"]; la = RIG.pose.bones[side + "LowerArm"]; ha = RIG.pose.bones[side + "Hand"]
        v1 = (la.head - ua.head).normalized(); v2 = (ha.head - la.head).normalized()
        socket = socket_world(side).translation
        err = None
        if meta["weapon"] and side in targets:
            marker, frame = targets[side]
            tgt = child(C[meta["weapon"]], marker).matrix_world
            if frame is not None:
                tgt = tgt @ frame
            err = (tgt.translation - socket).length
            worst = max(worst, err)
            reach = (tgt.translation - (RIG.matrix_world @ ua.head)).length / 0.494
        else:
            reach = (socket - (RIG.matrix_world @ ua.head)).length / 0.494
        line.append(f"{side[0]} elbow={math.degrees(v1.angle(v2)):5.1f}deg reach={reach:4.2f} err={'%.1fmm' % (err*1000) if err is not None else '   --'}")
    if meta["weapon"]:
        col = C[meta["weapon"]]
        touching = sorted(weapon_contacts(col))
        line.append("weapon_contacts=[" + ",".join(touching[:6]) + ("+" + str(len(touching) - 6) if len(touching) > 6 else "") + "]")
    if meta.get("muzzle") is not None:
        # gaze vs bore: the head bone's -Z is the face direction (the head bone's +Z is the face: T-pose measures (0,-0.95,-0.31))
        gaze = ((RIG.matrix_world @ RIG.pose.bones["Head"].matrix).to_3x3() @ Vector((0, 0, 1))).normalized()
        gaze_angle = math.degrees(gaze.angle(meta["muzzle"]))
        line.append(f"gaze_vs_bore={gaze_angle:5.1f}deg")
        # a high ready points the muzzle up on purpose: glance over the sights, don't chase the bore
        if gaze_angle > GazeMax and not name.endswith("_HIGH"):
            failures.append(f"{name}: gaze {gaze_angle:.1f}deg off the bore")
    if meta.get("grip") is not None:
        eye = RIG.matrix_world @ RIG.pose.bones["Head"].head
        g = meta["grip"]; st = meta["stock"]
        pitch = math.degrees(math.asin(max(-1.0, min(1.0, meta["muzzle"].z))))
        line.append(f"grip_z={g.z:.2f} rail_below_eye={(eye.z - g.z)*100:+.0f}cm pitch={pitch:+.0f}deg"
                    + (f" stock_to_shoulder={(st - (RIG.matrix_world @ RIG.pose.bones['RightUpperArm'].head)).length*100:.0f}cm" if st is not None else ""))
    mz = meta.get("muzzle")
    if mz is not None:
        line.append(f"muzzle=({mz.x:+.2f},{mz.y:+.2f},{mz.z:+.2f})")
    ok = worst <= TOL
    if not ok and meta["weapon"]:
        failures.append(f"{name}: {worst*1000:.1f}mm")
    print(f"{'PASS' if ok or not meta['weapon'] else 'FAIL'} {name:12s} " + "  ".join(line))
print("VALIDATE %s" % ("FAILED: " + ", ".join(failures) if failures else "all stances hold their weapon"))
if failures:
    sys.exit(1)
