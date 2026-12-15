"""Independent verification of the exported Neuromancer GLBs (plain python, no Blender).

Checks the shared SkeletonProfileHumanoid contract, the finger chains, the extra
gameplay sockets, hand grips, prop markers, pivots on the moving deck parts,
materials, textures and mesh bounds.

    python3 art/scripts/neuromancer/verify_glb.py
"""
import json
import os
import struct
import sys

D = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
CHAR = "game/assets/characters/neuromancer/neuromancer.glb"
PROPS = {
    "cyberdeck": "game/assets/props/cyberdeck/cyberdeck.glb",
    "tablet": "game/assets/props/tablet/tablet.glb",
    "dagger": "game/assets/weapons/dagger/dagger.glb",
}

CORE = ["Root", "Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"]
LIMBS = ["Shoulder", "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot", "Toes"]
FINGERS = ["Index", "Middle", "Ring", "Little"]
SEGS = ["Proximal", "Intermediate", "Distal"]
THUMB = ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"]
SOCKETS = ["Deck_Dock", "Deck_Deploy", "Tablet_Holster"]
DECK_MOVING = ["Hinge_Lid", "Hinge_FoldQR", "Hinge_FoldSys"]
DECK_MARKERS = ["Grip", "Grip_L", "Grip_R", "Deploy"]


def glb(path):
    data = open(path, "rb").read()
    off = 12
    while off < len(data):
        clen, ctype = struct.unpack('<II', data[off:off + 8])
        if ctype == 0x4E4F534A:
            return json.loads(data[off + 8:off + 8 + clen].decode("utf-8")), data
        off += 8 + clen
    raise SystemExit("no JSON chunk in " + path)


def node_maps(j):
    names = [n.get("name") for n in j["nodes"]]
    parent = {}
    for i, n in enumerate(j["nodes"]):
        for c in n.get("children", []):
            parent[names[c]] = names[i]
    return names, parent


def bounds(j, axis=1):
    lo, hi = 1e9, -1e9
    for m in j.get("meshes", []):
        for pr in m["primitives"]:
            acc = j["accessors"][pr["attributes"]["POSITION"]]
            if "min" in acc:
                lo = min(lo, acc["min"][axis])
                hi = max(hi, acc["max"][axis])
    return lo, hi


def tris(j):
    n = 0
    for m in j.get("meshes", []):
        for pr in m["primitives"]:
            if "indices" in pr:
                n += j["accessors"][pr["indices"]]["count"] // 3
    return n


def check_character():
    j, data = glb(os.path.join(D, CHAR))
    names, parent = node_maps(j)
    issues = []
    skins = j.get("skins", [])
    if len(skins) != 1:
        issues.append("expected 1 skin, got %d" % len(skins))
    joints = [names[i] for i in skins[0]["joints"]] if skins else []
    needed = set(CORE)
    for side in ("Left", "Right"):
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
    for s in SOCKETS:
        if s not in joints:
            issues.append("missing gameplay socket: %s" % s)
    grips = sorted(n for n in names if n and n.endswith("_Grip"))
    if len(grips) != 2:
        issues.append("expected 2 hand grips, got %s" % grips)
    for child, par in (("Hips", "Root"), ("Spine", "Hips"), ("Neck", "UpperChest"),
                       ("LeftUpperArm", "LeftShoulder"), ("RightLowerLeg", "RightUpperLeg"),
                       ("LeftMiddleDistal", "LeftMiddleIntermediate"),
                       ("Deck_Dock", "LeftLowerArm"), ("Deck_Deploy", "UpperChest"),
                       ("Tablet_Holster", "Hips")):
        if parent.get(child) != par:
            issues.append("hierarchy %s parent=%s (want %s)" % (child, parent.get(child), par))
    lo, hi = bounds(j, 1)
    mats = [m.get("name") for m in j.get("materials", [])]
    emissive = [m.get("name") for m in j.get("materials", [])
                if m.get("emissiveFactor") or "KHR_materials_emissive_strength" in m.get("extensions", {})]
    return dict(file=CHAR, joints=len(joints), extra_bones=sorted(set(joints) - needed),
                height_m=round(hi, 3), floor_m=round(lo, 3), tris=tris(j),
                materials=mats, emissive=emissive, images=len(j.get("images", [])),
                issues=issues, ok=not issues)


def check_prop(key):
    rel = PROPS[key]
    j, data = glb(os.path.join(D, rel))
    names, parent = node_maps(j)
    issues = []
    lo, hi = bounds(j, 1)
    lo2, hi2 = bounds(j, 2)
    need = DECK_MARKERS if key == "cyberdeck" else (["Grip", "Holster"] if key == "tablet"
                                                    else ["Grip", "Tip", "Sheath"])
    for m in need:
        if m not in names:
            issues.append("missing marker %s" % m)
    if key == "cyberdeck":
        for h in DECK_MOVING:
            if h not in names:
                issues.append("missing moving part pivot %s" % h)
        if parent.get("Hinge_Lid") != "Cyberdeck":
            issues.append("Hinge_Lid not parented to the deck root")
        if parent.get("Hinge_FoldQR") != "Hinge_Lid":
            issues.append("fold hinges are not children of the lid")
        if not any(n and ("Ant_" in n or "Deck_Ant" in n) for n in names):
            issues.append("no antennae")
    if key == "tablet" and not any(n and n.startswith("Hinge_Fold") for n in names):
        issues.append("tablet fold-out hinge missing")
    if key == "dagger" and parent.get("Grip") != "Dagger":
        issues.append("Grip marker not parented to the dagger root")
    mats = [m.get("name") for m in j.get("materials", [])]
    return dict(file=rel, nodes=len(names), tris=tris(j), materials=mats,
                width_m=round(hi - lo, 3), depth_m=round(hi2 - lo2, 3),
                images=len(j.get("images", [])), issues=issues, ok=not issues)


if __name__ == "__main__":
    rep = {"character": check_character()}
    for k in PROPS:
        rep[k] = check_prop(k)
    r = rep["character"]
    print("%-11s joints=%d H=%.3f floor=%.3f tris=%d mats=%d imgs=%d extra=%s %s" %
          ("neuromancer", r["joints"], r["height_m"], r["floor_m"], r["tris"],
           len(r["materials"]), r["images"], r["extra_bones"],
           "OK" if r["ok"] else "ISSUES: %s" % r["issues"]))
    for k in PROPS:
        p = rep[k]
        print("%-11s nodes=%d tris=%d w=%.3f d=%.3f imgs=%d %s" %
              (k, p["nodes"], p["tris"], p["width_m"], p["depth_m"], p["images"],
               "OK" if p["ok"] else "ISSUES: %s" % p["issues"]))
    out = os.path.join(D, "art", "scripts", "neuromancer", "verify_glb.json")
    json.dump(rep, open(out, "w"), indent=1)
    print("report ->", os.path.relpath(out, D))
