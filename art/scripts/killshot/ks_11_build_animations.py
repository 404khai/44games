"""Rebuild every Killshot Action and the animated GLB from the authored stances.

  KS_REPO=<repo> blender art/blender/killshot.blend --python art/scripts/killshot/ks_11_build_animations.py

One process, in order: the pose/weapon helpers, the three clip builders (locomotion, traversal +
weapons, reactions + takedowns), then the GLB export. The clip builders re-read the animation library
and base stances themselves, so this stays the single entry point for a rebuild.
"""
import bpy, os, sys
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

# Every KS_ action this file does not rebuild has to go before the builders run: an Action kept in the
# .blend from an older pass exports with the set, so a clip whose code was deleted would still ship -
# and would ship on whatever pipeline built it last.
for _a in [a.name for a in bpy.data.actions if a.name.startswith("KS_")]:
    bpy.data.actions.remove(bpy.data.actions[_a])

for part in ("ks_anim_build.py", "ks_anim_crouch.py", "ks_anim_landings.py",
             "ks_anim_build2.py", "ks_anim_build3.py"):
    ex("art/scripts/killshot/" + part)

names = sorted(a.name for a in bpy.data.actions if a.name.startswith("KS_"))
print("actions:", len(names))
expected = 95
if len(names) != expected:
    print("EXPECTED", expected, "ACTIONS, GOT", len(names))
    sys.exit(1)

ex("art/scripts/killshot/ks_08_export_anim.py")
print("BUILD DONE")
if os.environ.get("KS_QUIT", "1") == "1":
    bpy.ops.wm.quit_blender()
