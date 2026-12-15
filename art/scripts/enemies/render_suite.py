"""Render the full WARDEN proof set: T-pose turnarounds, rig tests, aim, lineup."""
import bpy, os, math
from mathutils import Vector

D = "/Users/admin/Library/Application Support/graft/roots/6ada5cd5d934485c84816ba422ee0e06/mounts/enemies"
SCR = D + "/art/scripts/enemies"
OUT = os.path.expanduser("~/.capy/work/pp1/final")
os.makedirs(OUT, exist_ok=True)
g = globals()
for f in ("en_lib.py", "en_body.py", "en_weapons.py", "en_render.py", "en_poses.py"):
    g["__file__"] = SCR + "/" + f
    exec(open(SCR + "/" + f).read(), g)

ARCHES = ['id_officer', 'scout', 'gunner', 'marksman']
GRIP = {'rifle': (0, 0, 0), 'heavy': (0, 0, 0), 'marksman': (0, 0, 0)}
WPN = {'scout': 'rifle', 'gunner': 'heavy', 'marksman': 'marksman', 'id_officer': 'rifle'}
FORE = {'rifle': -0.22, 'heavy': -0.20, 'marksman': -0.26}


def snap(name, angle, ortho=2.55, res=(620, 980), cam_z=1.02):
    orbit("%s_%s.png" % (name, angle), ortho=ortho, res=res, angle=angle, target_z=cam_z)


def do_char(arch):
    clear_scene()
    palette()
    rig = build_rig(arch, SCALE[arch])
    joined = bind_and_join(build(arch), rig, arch)
    studio()
    h = max((o.matrix_world @ v.co).z for o in joined for v in o.data.vertices)
    oz = round(h * 1.30, 2)
    reset(rig)
    for tag, ang in (("front", 0), ("side", 90), ("back", 180), ("threequarter", 38)):
        snap("%s_tpose_%s" % (arch, tag), ang, ortho=oz)
    # head + torso close-ups
    cam = bpy.data.objects["EN_Cam"]
    aim(cam, (0.55, -1.5, h - 0.10), (0, 0, h - 0.13), ortho=0.62, lens=85)
    shot(os.path.join(OUT, "%s_head.png" % arch), (620, 760), 24)
    if arch == 'id_officer':
        aim(cam, (0.35, -1.4, 1.24), (0, 0, 1.20), ortho=0.52, lens=85)
        shot(os.path.join(OUT, "%s_chip.png" % arch), (700, 620), 24)
    # rig tests
    reset(rig); pose_squat(rig, SCALE[arch]); ground(rig, joined)
    for ang in (0, 40):
        snap("%s_squat_%d" % (arch, ang), ang, ortho=oz * 0.92, cam_z=0.86)
    reset(rig); pose_overhead(rig, SCALE[arch]); ground(rig, joined)
    for ang in (0, 40):
        snap("%s_overhead_%d" % (arch, ang), ang, ortho=oz * 1.02)
    # aim with its own weapon
    reset(rig); pose_aim(rig, SCALE[arch])
    wname = WPN[arch]
    body, mag = build_weapon(wname)
    attach(body, rig, 'Right', along=0.050, grip_local=GRIP[wname])
    bpy.context.view_layer.update()
    fore = body.matrix_world @ Vector((0, FORE[wname], -0.01))
    support_hand(rig, fore)
    ground(rig, joined)
    for ang in (0, 45):
        snap("%s_aim_%d" % (arch, ang), ang, ortho=oz * 1.08, cam_z=1.10)
    print("RENDERED", arch, "height", round(h, 3))


def do_lineup():
    clear_scene()
    palette()
    studio()
    rows = []
    for arch in ARCHES:
        rig = build_rig(arch, SCALE[arch])
        joined = bind_and_join(build(arch), rig, arch)
        rows.append((arch, rig, joined, None))
    # existing cast, imported at the same scale
    for name, path in (("killshot", "game/assets/characters/killshot/killshot.glb"),
                       ("sentinel", "game/assets/characters/sentinel/sentinel.glb")):
        p = os.path.join(D, path)
        if os.path.exists(p):
            bpy.ops.import_scene.gltf(filepath=p)
            objs = [o for o in bpy.context.selected_objects]
            root = [o for o in objs if o.parent is None]
            rows.append((name, None, objs, root))
    xs = [-2.6, -1.3, 0.0, 1.3, 2.6, 3.9]
    for (arch, rig, objs, root), x in zip(rows, xs):
        if root is not None:
            for r in root:
                r.location.x += x
        else:
            rig.location = (x, 0, 0)
            for o in objs:
                o.location = (x, 0, 0) if False else o.location
            rig.location = (x, 0, 0)
    bpy.context.view_layer.update()
    cam = bpy.data.objects["EN_Cam"]
    aim(cam, (0.65, -9.5, 1.25), (0.65, 0, 1.02), ortho=7.4, lens=85)
    shot(os.path.join(OUT, "lineup_all.png"), (1700, 700), 32)
    print("LINEUP done", [r[0] for r in rows])


if __name__ == "__main__":
    for a in ARCHES:
        do_char(a)
    do_lineup()
    print("SUITE COMPLETE")
