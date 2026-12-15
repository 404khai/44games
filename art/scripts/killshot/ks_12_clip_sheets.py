"""Contact sheets for the key clips: locomotion, aim, reload, takedown, traversal.

  KS_REPO=<repo> blender -b art/blender/killshot.blend --python art/scripts/killshot/ks_12_clip_sheets.py

Each row is one clip sampled across its length; the reload rows drive the magazine with the same
window and offsets the runtime rig uses (KillshotWeaponRig.magazine_drop / DROP / TILT), so the sheet
shows the part leaving the well and coming back in step with the support hand. Cycles on the CPU,
low samples, denoised.
"""
import bpy, os
from mathutils import Vector, Matrix
G = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(bpy.data.filepath))))
os.environ.setdefault("KS_REPO", G)
def ex(p):
    exec(compile(open(os.path.join(G, p)).read(), p, "exec"), globals())
ex("art/scripts/killshot/ks_lib.py")
ex("art/scripts/killshot/ks_pose.py")
exec(compile(open(os.path.join(G, "art/scripts/killshot/ks_check.py")).read(), "ks_check.py", "exec"), globals())
ex("art/scripts/killshot/ks_poses.py")
ex("art/scripts/killshot/ks_04_weapons.py")

OUT = os.path.join(RENDERS, "clips")
FRAMES = os.path.join(WORK, "clips")
os.makedirs(OUT, exist_ok=True); os.makedirs(FRAMES, exist_ok=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = int(os.environ.get("KS_SAMPLES", "16"))
sc.cycles.use_denoising = True
sc.view_settings.view_transform = 'AgX'
sc.view_settings.look = 'None'
sc.render.fps = 30

DROP = {"pistol": 0.19, "rifle": 0.16}
TILT = {"pistol": 0.35, "rifle": 0.28}

CLIPS = [
    ("locomotion", "KS_Loco_Walk", "rifle", [1, 9, 17, 25], 4.2),
    ("locomotion", "KS_Loco_Run", "rifle", [1, 6, 12, 18], 4.2),
    ("locomotion", "KS_Loco_Sprint", "rifle", [1, 6, 11, 16], 4.2),
    ("locomotion", "KS_Loco_Crouch_Walk", "rifle", [1, 10, 19, 28], 4.0),
    ("aim", "KS_Rifle_Aim", "rifle", [1, 13, 26, 39], 3.2),
    ("aim", "KS_Pistol_Aim", "pistol", [1, 13, 26, 39], 3.2),
    ("aim", "KS_Loco_Idle_Aim_Rifle", "rifle", [1, 16, 32, 47], 3.4),
    ("reload", "KS_Rifle_Reload", "rifle", [1, 8, 15, 24, 33, 45], 2.4),
    ("reload", "KS_Pistol_Reload", "pistol", [1, 8, 15, 24, 33, 45], 2.2),
    ("takedown", "KS_Takedown_Front", "rifle", [1, 10, 18, 28, 38], 3.6),
    ("takedown", "KS_Takedown_Behind", "rifle", [1, 11, 20, 30, 40], 3.6),
    ("takedown", "KS_Execution", "rifle", [1, 12, 20, 28, 40, 52], 3.6),
    ("traversal", "KS_Trav_Vault", "rifle", [1, 8, 16, 24, 32, 38], 4.4),
    ("traversal", "KS_Trav_Mantle", "rifle", [1, 12, 24, 34, 44], 4.4),
    ("traversal", "KS_Trav_Land_Hard", "rifle", [1, 6, 12, 22, 32], 4.2),
    ("traversal", "KS_Trav_Freefall_Dive", "rifle", [1, 8, 16, 23, 30], 5.0),
]


def magazine_phase(clip, frame):
    a = bpy.data.actions[clip]
    return (frame - a.frame_start) / max(a.frame_end - a.frame_start, 1.0)


def mag_drop(phase):
    if phase <= 0.08 or phase >= 0.80:
        return 0.0
    if phase < 0.30:
        t = (phase - 0.08) / 0.22
        return t * t * (3 - 2 * t)
    if phase <= 0.62:
        return 1.0
    t = (phase - 0.62) / 0.18
    return 1.0 - t * t * (3 - 2 * t)


def setup_weapon(kind):
    hide_weapon(PISTOL, kind != "pistol"); hide_weapon(RIFLE, kind != "rifle")
    col = C["Pistol"] if kind == "pistol" else C["Rifle"]
    mag = child(col, "Pistol_Magazine" if kind == "pistol" else "Rifle_Magazine")
    well = child(col, "Magazine_Socket")
    if mag is None or well is None:
        return None, None
    rest = mag.matrix_local.copy() if mag.parent is None else mag.matrix_parent_inverse.copy()
    return mag, (rest, well)


def shoot(clip, frame, kind, cam_obj, tag):
    rig = O["Killshot_Rig"]
    act = bpy.data.actions[clip]
    if not rig.animation_data:
        rig.animation_data_create()
    rig.animation_data.action = act
    try:
        if act.slots:
            rig.animation_data.action_slot = act.slots[0]
    except Exception:
        pass
    sc.frame_set(int(frame))
    bpy.context.view_layer.update()
    # the clip poses the hand; the weapon has to follow it exactly as KillshotWeaponRig does at runtime
    col = C["Pistol"] if kind == "pistol" else C["Rifle"]
    place_weapon(col, "Grip", O["RightHand_Grip"].matrix_world)
    bpy.context.view_layer.update()
    mag = child(C["Pistol" if kind == "pistol" else "Rifle"],
                "Pistol_Magazine" if kind == "pistol" else "Rifle_Magazine")
    if mag is not None:
        base = MAG_REST[id(mag)]
        d = mag_drop(magazine_phase(clip, frame))
        out = MAG_OUT[id(mag)]
        mag.matrix_basis = Matrix.Translation(out * DROP[kind] * d) @ Matrix.Rotation(TILT[kind] * d, 4, 'X')
        bpy.context.view_layer.update()
    path = f"{FRAMES}/{tag}_{int(frame):03d}.png"
    snap(path, cam_obj, 420, 500)
    return path


# remember each magazine's rest transform and its well axis (socket -> magazine at rest)
MAG_REST = {}; MAG_OUT = {}
for kind, col in (("pistol", C["Pistol"]), ("rifle", C["Rifle"])):
    mag = child(col, "Pistol_Magazine" if kind == "pistol" else "Rifle_Magazine")
    well = child(col, "Magazine_Socket")
    if mag is not None and well is not None:
        hide_weapon(PISTOL, kind != "pistol"); hide_weapon(RIFLE, kind != "rifle")
        MAG_REST[id(mag)] = mag.matrix_basis.copy()
        out = (mag.matrix_basis.translation - well.matrix_basis.translation)
        MAG_OUT[id(mag)] = out.normalized() if out.length > 1e-4 else Vector((0, -1, 0))

cam_body = cam("CS_Cam", (2.6, -3.2, 1.85), (0.0, -0.05, 1.20), 62, C["Environment"])
for group, clip, kind, frames, dist in CLIPS:
    hide_weapon(PISTOL, kind != "pistol"); hide_weapon(RIFLE, kind != "rifle")
    mid = Vector((0.0, -0.05, 1.20))
    c = cam("CS_Cam", (dist * 0.62, -dist * 0.78, 1.20 + dist * 0.16), mid, 60 if dist < 3.0 else 55, C["Environment"])
    if dist < 3.0:
        hands = [(RIG.matrix_world @ RIG.pose.bones[s + "Hand"].head) for s in ("Right", "Left")]
        mid = (hands[0] + hands[1]) / 2 + Vector((0, 0, 0.06))
        O["CS_Cam_Target"].location = mid
        c.location = mid + Vector((dist * 0.72, -dist * 0.68, dist * 0.22))
    paths = [shoot(clip, f, kind, c, f"{group}-{clip}") for f in frames]
    compare(paths, f"{OUT}/{group}-{clip.lower()}.png", 500)
    print("sheet", group, clip)
print("CLIP SHEETS DONE")
