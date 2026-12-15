"""Build every WARDEN enemy archetype in the live session and save its .blend."""
import bpy, os, sys, math

D = "/Users/admin/Library/Application Support/graft/roots/6ada5cd5d934485c84816ba422ee0e06/mounts/enemies"
SCR = os.path.join(D, "art", "scripts", "enemies")
BLENDS = os.path.join(D, "art", "blender", "enemies")
os.makedirs(BLENDS, exist_ok=True)

G = globals()
G["__file__"] = os.path.join(SCR, "en_lib.py")
exec(open(os.path.join(SCR, "en_lib.py")).read(), G)
G["__file__"] = os.path.join(SCR, "en_body.py")
exec(open(os.path.join(SCR, "en_body.py")).read(), G)

ARCHES = ['id_officer', 'scout', 'gunner', 'marksman']


def wipe():
    for o in list(bpy.data.objects):
        if o.name.startswith("EN_"):
            bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def stats(rig, objs):
    tris = 0
    for o in objs:
        me = o.data
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
    bones = len(rig.data.bones)
    zmax = max((o.matrix_world @ v.co).z for o in objs for v in o.data.vertices)
    zmin = min((o.matrix_world @ v.co).z for o in objs for v in o.data.vertices)
    return dict(objs=len(objs), tris=tris, bones=bones, height=round(zmax, 3), floor=round(zmin, 3))


def build_one(arch):
    clear_scene()
    palette()
    rig = build_rig(arch, SCALE[arch])
    objs = build(arch)
    joined = bind_and_join(objs, rig, arch)
    bpy.context.view_layer.update()
    return rig, joined


if __name__ == "__main__":
    out = {}
    for arch in ARCHES:
        wipe()
        rig, joined = build_one(arch)
        st = stats(rig, joined)
        out[arch] = st
        print(arch, st)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLENDS, "%s.blend" % arch))
    print("BUILT", out)
