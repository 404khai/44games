"""Cast lineup: Neuromancer beside Killshot, Sentinel and the Warden enemies at one scale.

  blender -b --factory-startup -P art/scripts/neuromancer/nm_lineup.py -- out=... [samples=32]

Every runner and enemy is imported from its shipped GLB, so the lineup is proof of
what the game actually loads, not of a private build scene.
"""
import bpy
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
import nm_render as NR  # noqa: E402

CAST = [
    ("game/assets/characters/killshot/killshot.glb", "KILLSHOT", 0.0),
    ("game/assets/characters/sentinel/sentinel.glb", "SENTINEL", 0.0),
    ("game/assets/characters/neuromancer/neuromancer.glb", "NEUROMANCER", 0.0),
    ("game/assets/characters/enemies/id_officer/id_officer.glb", "WD-00", 0.0),
    ("game/assets/characters/enemies/gunner/gunner.glb", "GUNNER", 0.0),
    ("game/assets/characters/enemies/marksman/marksman.glb", "MARKSMAN", 0.0),
    ("game/assets/characters/enemies/scout/scout.glb", "SCOUT", 0.0),
]


def main():
    a = NR.argv()
    out = a.get("out", os.path.expanduser("~/.capy/work/CAPY-18/lineup"))
    samples = int(a.get("samples", 32))
    NR.cycles(samples)
    cam = NR.studio(key=1500, fill=420, rim=700, back=260)
    fl = bpy.data.objects["NM_Floor"]
    fl.location = (0, 0, 0)
    gap = 1.15
    n = len(CAST)
    placed = []
    for i, (rel, label, rz) in enumerate(CAST):
        path = os.path.join(REPO, rel)
        if not os.path.exists(path):
            print("MISSING", rel)
            continue
        holder, _ = NR.import_glb(path, label, loc=((i - (n - 1) / 2) * gap, 0, 0), rot_z=rz)
        placed.append((holder, label))
    bpy.context.view_layer.update()
    # the cast GLBs carry Blender-import placeholder meshes at the origin (unparented
    # unit shapes with no real material); drop anything that is not part of a holder
    holders = {h for h, _ in placed}
    for o in list(bpy.data.objects):
        if o.type != 'MESH':
            continue
        a, keep = o, False
        while a is not None:
            if a in holders:
                keep = True
                break
            a = a.parent
        if not keep:
            bpy.data.objects.remove(o, do_unlink=True)
    span = gap * (n - 1)
    for name, pos, tgt, lens, res in (
            ("lineup_front", (0.0, -13.0, 1.30), (0.0, 0.0, 1.02), 62, (2200, 900)),
            ("lineup_34", (5.6, -11.0, 2.10), (0.0, 0.0, 1.02), 62, (2200, 900)),
            ("lineup_hero", (1.9, -6.2, 1.55), (0.0, 0.0, 1.05), 78, (1600, 900))):
        NR.aim(cam, pos, tgt, lens=lens)
        NR.shot(os.path.join(out, name), res, samples)
    print("LINEUP DONE", out, "cast=%d" % len(placed))


if __name__ == "__main__":
    main()
