"""Independent verification of the exported WARDEN GLBs (plain python, no Blender).

Checks the SkeletonProfileHumanoid bone contract, finger chains, hand grips,
weapon markers, magazine node, materials and mesh bounds.
"""
import json, struct, os, sys

D = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
CHARS = ['id_officer', 'scout', 'gunner', 'marksman']
WEAPONS = ['rifle', 'heavy', 'marksman']

CORE = ['Root', 'Hips', 'Spine', 'Chest', 'UpperChest', 'Neck', 'Head']
LIMBS = ['Shoulder', 'UpperArm', 'LowerArm', 'Hand', 'UpperLeg', 'LowerLeg', 'Foot', 'Toes']
FINGERS = ['Index', 'Middle', 'Ring', 'Little']
SEGS = ['Proximal', 'Intermediate', 'Distal']
THUMB = ['ThumbMetacarpal', 'ThumbProximal', 'ThumbDistal']


def glb(path):
    data = open(path, 'rb').read()
    off = 12
    while off < len(data):
        clen, ctype = struct.unpack('<II', data[off:off + 8])
        if ctype == 0x4E4F534A:
            j = json.loads(data[off + 8:off + 8 + clen].decode('utf-8'))
            return j, data, off + 8 + clen, clen
        off += 8 + clen
    raise SystemExit("no JSON chunk in " + path)


def node_map(j):
    names = [n.get('name') for n in j['nodes']]
    parent = {}
    for i, n in enumerate(j['nodes']):
        for c in n.get('children', []):
            parent[names[c]] = names[i]
    return names, parent


def bound_height(j, parent):
    """Max/min POSITION Y across meshes (glTF is +Y up)."""
    lo, hi = 1e9, -1e9
    for m in j.get('meshes', []):
        for pr in m['primitives']:
            acc = j['accessors'][pr['attributes']['POSITION']]
            if 'min' in acc:
                lo = min(lo, acc['min'][1])
                hi = max(hi, acc['max'][1])
    return lo, hi


def check_char(arch):
    path = os.path.join(D, "game", "assets", "characters", "enemies", arch, arch + ".glb")
    j, data, coff, clen = glb(path)
    names, parent = node_map(j)
    skins = j.get('skins', [])
    ok = True
    issues = []
    if len(skins) != 1:
        issues.append("expected 1 skin, got %d" % len(skins))
    joints = [names[i] for i in skins[0]['joints']] if skins else []
    needed = set(CORE)
    for side in ('Left', 'Right'):
        for b in LIMBS:
            needed.add(side + b)
        for f in FINGERS:
            for sg in SEGS:
                needed.add(side + f + sg)
        for t in THUMB:
            needed.add(side + t)
    missing = sorted(needed - set(joints))
    if missing:
        issues.append("missing joints: %s" % missing)
        ok = False
    extra = sorted(set(joints) - needed)
    grips = [n for n in names if n.endswith('_Grip')]
    if len(grips) != 2:
        issues.append("expected 2 hand grips, got %s" % grips)
    # hierarchy spot checks
    for child, par in (('Hips', 'Root'), ('Spine', 'Hips'), ('Neck', 'UpperChest'),
                       ('LeftUpperArm', 'LeftShoulder'), ('RightLowerLeg', 'RightUpperLeg'),
                       ('LeftMiddleDistal', 'LeftMiddleIntermediate')):
        if parent.get(child) != par:
            issues.append("hierarchy %s parent=%s (want %s)" % (child, parent.get(child), par))
            ok = False
    lo, hi = bound_height(j, parent)
    tris = 0
    for m in j.get('meshes', []):
        for pr in m['primitives']:
            tris += j['accessors'][pr['indices']]['count'] // 3
    mats = [m.get('name') for m in j.get('materials', [])]
    pbr = [(m.get('name'), m.get('pbrMetallicRoughness', {}).get('baseColorFactor'),
            m.get('pbrMetallicRoughness', {}).get('roughnessFactor')) for m in j.get('materials', [])]
    return dict(file=os.path.relpath(path, D), joints=len(joints), extra_bones=extra,
                height_m=round(hi, 3), floor_m=round(lo, 3), tris=tris, materials=mats,
                pbr=pbr, issues=issues, ok=ok and not issues)


def check_weapon(name):
    path = os.path.join(D, "game", "assets", "weapons", "enemy_" + name, "enemy_" + name + ".glb")
    j, data, coff, clen = glb(path)
    names, parent = node_map(j)
    issues = []
    for need in ('Grip', 'Muzzle'):
        if need not in names:
            issues.append("missing marker %s" % need)
    mags = [n for n in names if n and 'Magazine' in n]
    if not mags:
        issues.append("no separate magazine node")
    tris = 0
    for m in j.get('meshes', []):
        for pr in m['primitives']:
            tris += j['accessors'][pr['indices']]['count'] // 3
    lo, hi = 1e9, -1e9
    for m in j.get('meshes', []):
        for pr in m['primitives']:
            acc = j['accessors'][pr['attributes']['POSITION']]
            lo = min(lo, acc['min'][2])
            hi = max(hi, acc['max'][2])
    return dict(file=os.path.relpath(path, D), nodes=names, tris=tris,
                length_m=round(hi - lo, 3), issues=issues, ok=not issues)


if __name__ == "__main__":
    rep = {"characters": {}, "weapons": {}}
    for a in CHARS:
        rep["characters"][a] = check_char(a)
        r = rep["characters"][a]
        print("%-11s joints=%d H=%.3f floor=%.3f tris=%d mats=%d extra=%s %s" %
              (a, r['joints'], r['height_m'], r['floor_m'], r['tris'], len(r['materials']),
               r['extra_bones'], "OK" if r['ok'] else "ISSUES: %s" % r['issues']))
    for w in WEAPONS:
        rep["weapons"][w] = check_weapon(w)
        r = rep["weapons"][w]
        print("%-11s len=%.3f tris=%d nodes=%s %s" %
              ("wpn_" + w, r['length_m'], r['tris'], r['nodes'],
               "OK" if r['ok'] else "ISSUES: %s" % r['issues']))
    out = os.path.join(D, "art", "scripts", "enemies", "verify_glb.json")
    json.dump(rep, open(out, "w"), indent=1)
    print("report ->", os.path.relpath(out, D))
