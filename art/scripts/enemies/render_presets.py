"""Final render pass: lineup and turnarounds in the shipped presets, not on black."""
import bpy, os
from mathutils import Vector

D = open(os.path.expanduser("~/.capy/work/pp1/CURRENT_GRAFT")).read().strip()
SCR = D + "/art/scripts/enemies"
OUT = os.path.expanduser("~/.capy/work/pp1/final2")
os.makedirs(OUT, exist_ok=True)
g = globals()
for f in ("en_lib.py", "en_body.py", "en_weapons.py", "en_render.py", "en_poses.py", "en_presets.py"):
    g["__file__"] = SCR + "/" + f
    exec(open(SCR + "/" + f).read(), g)

ARCHES = ['id_officer', 'scout', 'gunner', 'marksman']
WEAPON_OF = {'scout': 'rifle', 'gunner': 'heavy', 'marksman': 'marksman', 'id_officer': 'rifle'}
GRIP = {'rifle': (0, 0, 0), 'heavy': (0, 0, 0), 'marksman': (0, 0, 0)}


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def need(name, w, h, samples=20):
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.filepath = os.path.join(OUT, name)
    try:
        sc.eevee.taa_render_samples = samples
    except Exception:
        pass
    bpy.ops.render.render(write_still=True)
    print("shot", name)


def build_all(preset):
    clear_scene()
    palette()
    rows = []
    for arch in ARCHES:
        rig = build_rig(arch, SCALE[arch])
        joined = bind_and_join(build(arch), rig, arch)
        rows.append((arch, rig, joined))
    preset()
    return rows


def pose_row(rows, aim=False):
    for arch, rig, joined in rows:
        reset(rig)
        pose_idle(rig, SCALE[arch])
        if aim:
            pose_aim(rig, SCALE[arch])
            wname = WEAPON_OF[arch]
            body, mag = build_weapon(wname)
            attach(body, rig, 'Right', along=0.050, grip_local=GRIP[wname])
            bpy.context.view_layer.update()
            fore = body.matrix_world @ Vector((0, -0.22, -0.01))
            support_hand(rig, fore)
        ground(rig, joined)


def place(rows, xs, base_y=0.0):
    for (arch, rig, joined), x in zip(rows, xs):
        rig.location = (x, base_y, 0)


def lineup(preset, name, xs, cam_pos, target, lens=50, res=(1600, 720), aim=False):
    rows = build_all(preset)
    place(rows, xs)
    pose_row(rows, aim)
    cam = bpy.data.objects["EN_ShotCam"]
    frame(cam, cam_pos, target, lens)
    need(name, *res)


if __name__ == "__main__":
    # 1. gameplay-framing lineup, both presets, weapons in hand
    lineup(exterior_haze, "lineup_haze.png", [-4.0, -1.35, 1.35, 4.0],
           (0.0, -12.0, 1.62), (0.0, 0.0, 1.06), 40, (1600, 760), aim=False)
    lineup(interior_facility, "lineup_interior.png", [-4.0, -1.35, 1.35, 4.0],
           (0.0, -10.2, 1.58), (0.0, 0.0, 1.06), 40, (1600, 760), aim=False)
    # 2. silhouette separation at 30 m in fog
    rows = build_all(exterior_haze)
    pose_row(rows, False)
    place(rows, [-6.5, -2.2, 2.2, 6.5], base_y=0.0)
    cam = bpy.data.objects["EN_ShotCam"]
    frame(cam, (0.0, -30.0, 1.7), (0.0, 0.0, 1.05), 110)
    bpy.context.scene.render.resolution_x = 1800
    bpy.context.scene.render.resolution_y = 520
    bpy.context.scene.render.filepath = os.path.join(OUT, "separation_30m.png")
    bpy.context.scene.eevee.taa_render_samples = 24
    bpy.ops.render.render(write_still=True)
    print("shot separation_30m.png")
    # 3. turnarounds in haze for each archetype
    for arch in ARCHES:
        clear_scene()
        palette()
        rig = build_rig(arch, SCALE[arch])
        joined = bind_and_join(build(arch), rig, arch)
        exterior_haze()
        cam = bpy.data.objects["EN_ShotCam"]
        reset(rig)
        h = max((o.matrix_world @ v.co).z for o in joined for v in o.data.vertices)
        for tag, ang in (("front", 0), ("side", 90), ("back", 180), ("threequarter", 38)):
            a = __import__("math").radians(ang)
            import math
            pos = (math.sin(a) * 5.2, -math.cos(a) * 5.2, 1.35)
            frame(cam, pos, (0, 0, h * 0.52), 70)
            need("%s_%s.png" % (arch, tag), 620, 980, 20)
    print("PRESET RENDERS COMPLETE")
