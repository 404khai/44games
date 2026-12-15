"""Proof renders for the Neuromancer deliverable set.

    bash art/scripts/neuromancer/nm_shots.sh [samples]

Front, both sides, back, the hero three-quarter, head / pack / boots close-ups, the
deck held, the cast lineup and the sheet comparison are written to
~/.capy/artifacts/captain-andre/renders/<code>/.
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

SHOTS = {
    # name: (angle, height, distance, target z, lens, ortho scale or None, res)
    "front":    (0, 1.02, 3.4, 1.00, 85, 2.12, (1000, 1400)),
    "side_left": (90, 1.02, 3.4, 1.00, 85, 2.12, (1000, 1400)),
    "side_right": (-90, 1.02, 3.4, 1.00, 85, 2.12, (1000, 1400)),
    "back":     (180, 1.02, 3.4, 1.00, 85, 2.12, (1000, 1400)),
    "hero":     (34, 1.10, 4.6, 0.98, 72, None, (1300, 1700)),
    "hero_back": (152, 1.12, 4.6, 0.98, 72, None, (1300, 1700)),
    "head":     (20, 1.82, 0.78, 1.80, 85, None, (1200, 1200)),
    "head_side": (84, 1.80, 0.78, 1.80, 85, None, (1200, 1200)),
    "pack":     (162, 1.60, 1.55, 1.56, 85, None, (1200, 1200)),
    "pack_side": (108, 1.55, 1.50, 1.54, 85, None, (1200, 1200)),
    "boots":    (26, 0.26, 0.86, 0.14, 85, None, (1200, 900)),
    "boots_side": (94, 0.24, 0.86, 0.13, 85, None, (1200, 900)),
    "torso":    (14, 1.42, 1.15, 1.42, 85, None, (1200, 1200)),
}


def argv():
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def a_dict():
    d = {}
    for x in argv():
        if "=" in x:
            k, v = x.split("=", 1)
            d[k] = v
        else:
            d[x] = True
    return d


def arms_down():
    """The sheet's stance: arms down at the sides, for the hero views."""
    from mathutils import Matrix
    ob = bpy.data.objects["NM_Rig"]
    for side, sgn in (("Left", 1), ("Right", -1)):
        for bone, deg in ((side + "UpperArm", 72), (side + "LowerArm", 6)):
            pb = ob.pose.bones[bone]
            pb.rotation_mode = 'QUATERNION'
            m = pb.bone.matrix_local.to_3x3()
            pb.rotation_quaternion = (m.inverted() @ Matrix.Rotation(R(deg * sgn), 3, 'Y')
                                      @ m).to_quaternion()
    bpy.context.view_layer.update()


def main():
    a = a_dict()
    out = a.get("out", os.path.expanduser("~/.capy/artifacts/captain-andre/renders/CAPY-31"))
    samples = int(a.get("samples", 64))
    want = a.get("shots", "all")
    NR.cycles(samples)
    NR.studio()
    if a.get("flat") == "1":
        NR.light("NM_Key", 'AREA', (-2.2, -3.6, 3.6), (R(48), 0, R(-32)), 1900, 3.4, "#FFF6EC")
        NR.light("NM_Fill", 'AREA', (3.4, -2.6, 1.9), (R(74), 0, R(52)), 700, 4.0, "#C6D8E2")
        NR.light("NM_Rim", 'AREA', (1.5, 3.4, 3.2), (R(126), 0, R(158)), 900, 2.6, "#A9DCE6")
        NR.world("#E7E9EA", "#D2D5D7", strength=0.9)
    cam = bpy.data.objects["NM_Cam"]
    names = list(SHOTS) if want == "all" else want.split(",")
    if a.get("pose", "tpose") == "arms":
        arms_down()
    for name in names:
        ang, h, dist, tz, lens, ortho, res = SHOTS[name]
        p = R(ang)
        pos = (math.sin(p) * dist, -math.cos(p) * dist, h)
        NR.aim(cam, pos, (0, 0, tz), ortho, lens)
        NR.shot(os.path.join(out, name), res, samples)
    print("SHOTS DONE", out)


main()
