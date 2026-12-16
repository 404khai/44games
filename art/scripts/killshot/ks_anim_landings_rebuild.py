"""Rebuild only Killshot's landing clips from the authored module and re-export the GLB.

  KS_REPO=<repo> blender -b art/blender/killshot.blend --python art/scripts/killshot/ks_anim_landings_rebuild.py

The full set is `ks_11_build_animations.py` (about ten minutes, because it bakes every gait). This is
the loop for the two clips that get iterated on: it deletes the landing Actions, re-authors them from
`ks_anim_landings.py` - the same code the full build runs - saves the .blend and exports the GLB.
Nothing else in the file changes, so the other 93 Actions survive untouched.

The export runs under a UI override, so it needs a real window: run this on a machine with a display
(Xvfb is enough), not headless.
"""
import bpy, os, sys

# .../art/scripts/killshot/<this file> -> the repository root
G = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__)))))
os.environ.setdefault("KS_REPO", G)
sys.path.insert(0, os.path.join(G, "art", "scripts"))

from locomotion_standard import ankle_height, sole_for


def ex(p):
    src = os.path.join(G, p)
    exec(compile(open(src).read(), p, "exec"), globals())


ex("art/scripts/killshot/ks_lib.py")
ex("art/scripts/killshot/ks_pose.py")
ex("art/scripts/killshot/ks_check.py")
ex("art/scripts/killshot/ks_poses.py")
ex("art/scripts/killshot/ks_04_weapons.py")
ex("art/scripts/killshot/ks_anim_lib.py")
ex("art/scripts/killshot/ks_anim_legs.py")

KS_RIG = dict(hip=1.031, ankle=0.192, leg=0.839, hip_x=0.114)
KS_SOLE = sole_for(KS_RIG["ankle"])

ex("art/scripts/killshot/ks_anim_bases.py")

LANDINGS = ("KS_Trav_Land_Soft", "KS_Trav_Land_Hard")
for name in LANDINGS:
    act = bpy.data.actions.get(name)
    if act:
        bpy.data.actions.remove(act)

ex("art/scripts/killshot/ks_anim_landings.py")

missing = [n for n in LANDINGS if bpy.data.actions.get(n) is None]
if missing:
    print("MISSING", missing)
    sys.exit(1)

if os.environ.get("KS_NO_EXPORT") == "1":
    # The glTF exporter runs under a UI override and needs a window, which a background session does
    # not have: on a headless box build the Actions here and run `ks_export2`-style export after.
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(G, "art/blender/killshot.blend"))
    print("LANDINGS REBUILT (no export)", flush=True)
else:
    ex("art/scripts/killshot/ks_08_export_anim.py")
    print("LANDINGS REBUILT AND EXPORTED", flush=True)
