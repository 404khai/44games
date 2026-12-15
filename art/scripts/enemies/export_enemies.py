"""Build every archetype + weapon, save .blend sources and export runtime GLBs."""
import bpy, os, sys

D = "/Users/admin/Library/Application Support/graft/roots/6ada5cd5d934485c84816ba422ee0e06/mounts/enemies"
SCR = os.path.join(D, "art", "scripts", "enemies")
BLENDS = os.path.join(D, "art", "blender", "enemies")
os.makedirs(BLENDS, exist_ok=True)

G = globals()
G["__file__"] = os.path.join(SCR, "en_lib.py")
exec(open(os.path.join(SCR, "en_lib.py")).read(), G)
G["__file__"] = os.path.join(SCR, "en_body.py")
exec(open(os.path.join(SCR, "en_body.py")).read(), G)
G["__file__"] = os.path.join(SCR, "en_weapons.py")
exec(open(os.path.join(SCR, "en_weapons.py")).read(), G)

ARCHES = ['id_officer', 'scout', 'gunner', 'marksman']
WEAPONS = ['rifle', 'heavy', 'marksman']


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def char_out(arch):
    p = os.path.join(D, "game", "assets", "characters", "enemies", arch)
    os.makedirs(p, exist_ok=True)
    return os.path.join(p, arch + ".glb")


def wpn_out(name):
    p = os.path.join(D, "game", "assets", "weapons", "enemy_" + name)
    os.makedirs(p, exist_ok=True)
    return os.path.join(p, "enemy_" + name + ".glb")


def export_glb(path, objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(
        filepath=path, export_format='GLB', use_selection=True,
        export_yup=True, export_apply=False, export_animations=False,
        export_skins=True, export_all_influences=False,
        export_cameras=False, export_lights=False,
        export_rest_position_armature=True,
        export_texcoords=True, export_normals=True, export_materials='EXPORT',
        export_extras=True)


def report_glb(path):
    import json, struct
    data = open(path, 'rb').read()
    off = 12
    j = None
    while off < len(data):
        clen, ctype = struct.unpack('<II', data[off:off + 8])
        if ctype == 0x4E4F534A:
            j = json.loads(data[off + 8:off + 8 + clen].decode('utf-8'))
            break
        off += 8 + clen
    names = [n.get('name') for n in j['nodes']]
    joints = [names[i] for i in j['skins'][0]['joints']] if j.get('skins') else []
    tris = 0
    for m in j.get('meshes', []):
        for pr in m['primitives']:
            if 'indices' in pr:
                tris += j['accessors'][pr['indices']]['count'] // 3
    return dict(size=round(len(data) / 1024, 1), nodes=len(j['nodes']), meshes=len(j.get('meshes', [])),
                mats=len(j.get('materials', [])), tris=tris, joints=joints,
                names=names, extras=[n.get('name') for n in j['nodes'] if 'mesh' not in n])


def do_char(arch):
    clear_scene()
    palette()
    rig = build_rig(arch, SCALE[arch])
    joined = bind_and_join(build(arch), rig, arch)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLENDS, "%s.blend" % arch))
    path = char_out(arch)
    export_glb(path, [rig] + joined)
    r = report_glb(path)
    print("CHAR %-11s %5.1f KB tris=%d nodes=%d joints=%d mats=%d" %
          (arch, r['size'], r['tris'], r['nodes'], len(r['joints']), r['mats']))
    return r


def do_weapon(name):
    clear_scene()
    palette()
    body, mag = build_weapon(name)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLENDS, "enemy_%s.blend" % name))
    path = wpn_out(name)
    export_glb(path, [body, mag] + [o for o in bpy.data.objects if o.name in
                                     ("Grip", "Muzzle", "Grip_Support", "Mag_Socket")])
    r = report_glb(path)
    print("WPN  %-11s %5.1f KB tris=%d nodes=%d leaves=%s" %
          (name, r['size'], r['tris'], r['nodes'], r['extras']))
    return r


if __name__ == "__main__":
    out = {"chars": {}, "weapons": {}}
    for a in ARCHES:
        out["chars"][a] = do_char(a)
    for w in WEAPONS:
        out["weapons"][w] = do_weapon(w)
    import json
    json.dump({k: {kk: {x: v for x, v in vv.items() if x not in ('names',)}
                   for kk, vv in v.items()} for k, v in out.items()},
              open(os.path.join(D, "art", "scripts", "enemies", "export_report.json"), "w"), indent=1)
    print("EXPORTED ALL")
