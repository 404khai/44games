"""Cycles (CPU) stance check: body 3/4 plus a hands close-up for every base stance.

  KS_REPO=<repo> blender -b art/blender/killshot.blend --python art/scripts/killshot/ks_10_stance_sheets.py

There is no GPU on the build machine, so this renders few frames at low samples and denoises. The
shots land in $KS_RENDERS/stances/ (default: the captain's renders/CAPY-23/stances/).
"""
import bpy, os, sys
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
ex("art/scripts/killshot/ks_anim_lib.py")
ex("art/scripts/killshot/ks_anim_bases.py")

OUT = os.path.join(RENDERS, "stances")
os.makedirs(OUT, exist_ok=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = int(os.environ.get("KS_SAMPLES", "32"))
sc.cycles.use_denoising = True
sc.view_settings.view_transform = 'AgX'
sc.view_settings.look = 'None'
sc.render.film_transparent = False

VIEWS = [("front", (0.0, -4.2, 1.30), (0.0, 0.0, 1.10), 62),
         ("side", (4.2, 0.0, 1.30), (0.0, 0.0, 1.10), 62),
         ("34", (2.9, -3.1, 1.95), (0.0, -0.10, 1.28), 70)]
CAM = cam("ST_Cam", (2.4, -3.0, 1.75), (0.0, -0.15, 1.25), 70, C["Environment"])
CLOSE = cam("ST_Cam_Hands", (0.9, -1.0, 1.45), (0.0, -0.25, 1.3), 50, C["Environment"])

# only the character, its weapons and the ground take part: the scene still holds build leftovers
_keep = {o.name for c in (C["Killshot"], C["Pistol"], C["Rifle"], C["Pistol_Decals"], C["Rifle_Decals"]) for o in c.all_objects}
for _o in bpy.data.objects:
    if _o.type == 'MESH' and _o.name not in _keep:
        _o.hide_render = True
only = [a for a in os.environ.get("KS_STANCES", "").split(",") if a]
names = only or [n for n, m in STANCES.items() if m.get("weapon")]
for name in names:
    meta = STANCES[name]
    apply(globals()[name], (0, 0, 0))
    hide_weapon(PISTOL, meta["weapon"] != "Pistol"); hide_weapon(RIFLE, meta["weapon"] != "Rifle")
    wroot(C[meta["weapon"]]).matrix_world = meta["world"]
    bpy.context.view_layer.update()
    hands = [RIG.matrix_world @ RIG.pose.bones[s + "Hand"].head for s in ("Right", "Left")]
    mid = sum(hands, Vector()) / 2.0
    for tag, loc, tgt, lens in VIEWS:
        c = cam("ST_" + tag, loc, tgt, lens, C["Environment"])
        snap(f"{OUT}/{name.lower()}-{tag}.png", c, 620, 760)
    hands_mid = [RIG.matrix_world @ RIG.pose.bones[s_ + "Hand"].head for s_ in ("Right", "Left")]
    g = sum(hands_mid, Vector()) / 2.0
    O["ST_Cam_Hands_Target"].location = g
    CLOSE.location = g + Vector((0.42, -0.60, 0.16))
    snap(f"{OUT}/{name.lower()}-hands.png", CLOSE, 720, 620)
    print("shot", name)
print("STANCE SHEETS DONE")
