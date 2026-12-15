"""Quick iteration renders: the runner in the sheet's own stance, next to the sheet.

    blender -b art/blender/neuromancer.blend -P art/scripts/neuromancer/nm_iter.py \
        -- out=/tmp/nm samples=16 res=760x1000 views=front,side,back,f34

Poses the arms down to the reference's stance (the sheet is not a T-pose), then
renders orthographic turntable views so a diff against the sheet is honest.
"""
import bpy
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
import nm_render as NR  # noqa: E402

R = math.radians


def argv():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    d = {}
    for x in a:
        if "=" in x:
            k, v = x.split("=", 1)
            d[k] = v
        else:
            d[x] = True
    return d


def arms_down():
    ob = bpy.data.objects["NM_Rig"]
    for side, sgn in (("Left", 1), ("Right", -1)):
        pb = ob.pose.bones[side + "UpperArm"]
        pb.rotation_mode = 'QUATERNION'
        m = pb.bone.matrix_local.to_3x3()
        from mathutils import Matrix
        q = (m.inverted() @ Matrix.Rotation(R(72 * sgn), 3, 'Y') @ m).to_quaternion()
        pb.rotation_quaternion = q
        pb = ob.pose.bones[side + "LowerArm"]
        pb.rotation_mode = 'QUATERNION'
        m = pb.bone.matrix_local.to_3x3()
        q = (m.inverted() @ Matrix.Rotation(R(6 * sgn), 3, 'Y') @ m).to_quaternion()
        pb.rotation_quaternion = q
    bpy.context.view_layer.update()


def main():
    a = argv()
    out = a.get("out", os.path.expanduser("~/.capy/work/nm/render"))
    samples = int(a.get("samples", 16))
    res = tuple(int(x) for x in str(a.get("res", "760x1000")).split("x"))
    views = a.get("views", "front,side,back,f34").split(",")
    if a.get("pose", "arms") == "arms":
        arms_down()
    NR.cycles(samples)
    NR.studio()
    if a.get("backdrop", "sheet") == "sheet":
        fl = bpy.data.objects.get("NM_Floor")
        if fl:
            bpy.data.objects.remove(fl, do_unlink=True)
        NR.world("#E2E4E6", "#C9CCCF", strength=0.55)
    cam = bpy.data.objects["NM_Cam"]
    table = {
        "front": (0, 1.02, 3.2, 1.00, 2.16),
        "side": (90, 1.02, 3.2, 1.00, 2.16),
        "back": (180, 1.02, 3.2, 1.00, 2.16),
        "f34": (38, 1.10, 3.2, 1.00, 2.16),
        "b34": (146, 1.10, 3.2, 1.00, 2.16),
        "head": (16, 1.80, 0.72, 1.80, None),
        "headside": (84, 1.80, 0.72, 1.80, None),
        "pack": (150, 1.52, 1.05, 1.52, None),
        "packside": (104, 1.55, 1.05, 1.55, None),
        "boots": (26, 0.24, 0.72, 0.14, None),
        "torso": (10, 1.42, 1.25, 1.40, None),
        "arms": (12, 1.45, 1.10, 1.45, None),
    }
    for v in views:
        ang, h, dist, tz, ortho = table[v]
        lens = 90 if ortho is None else 85
        a_ = R(ang)
        pos = (math.sin(a_) * dist, -math.cos(a_) * dist, h)
        NR.aim(cam, pos, (0, 0, tz), ortho, lens)
        NR.shot(os.path.join(out, v), res, samples)
    print("ITER DONE", out)


main()
