"""Build the NEUROMANCER character, his cyberdeck and his tablet.

  blender -b --factory-startup -P art/scripts/neuromancer/build_neuromancer.py -- [--only char|deck|tablet]

Writes:
  art/blender/neuromancer.blend, neuromancer_cyberdeck.blend, neuromancer_tablet.blend
  game/assets/characters/neuromancer/neuromancer.glb
  game/assets/props/cyberdeck/cyberdeck.glb
  game/assets/props/tablet/tablet.glb
  art/scripts/neuromancer/export_report.json
"""
import bpy
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(REPO, "art", "scripts", "enemies"))

import nm_lib as NM          # noqa: E402
import nm_body               # noqa: E402
import nm_devices            # noqa: E402
import nm_dagger             # noqa: E402

BLENDS = os.path.join(REPO, "art", "blender")


def argv():
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def build_character():
    NM.clear_scene()
    NM.all_materials()
    rig = NM.build_rig()
    objs = nm_body.build()
    joined = NM.bind_and_join(objs, rig)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLENDS, "neuromancer.blend"))
    path = NM.export_glb(os.path.join(REPO, "game", "assets", "characters", "neuromancer",
                                      "neuromancer.glb"), [rig] + joined)
    r = NM.report_glb(path)
    print("CHAR %-12s %6.1f KB tris=%d nodes=%d mats=%d joints=%d" %
          ("neuromancer", r['kb'], r['tris'], r['nodes'], r['materials'], len(r['joints'])))
    r.pop('names', None)
    return r


def build_deck():
    NM.clear_scene()
    NM.all_materials()
    roots, parts = nm_devices.build_deck("deploy")
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLENDS, "neuromancer_cyberdeck.blend"))
    path = NM.export_glb(os.path.join(REPO, "game", "assets", "props", "cyberdeck",
                                      "cyberdeck.glb"), roots + parts)
    r = NM.report_glb(path)
    print("DECK %-12s %6.1f KB tris=%d nodes=%d mats=%d" %
          ("cyberdeck", r['kb'], r['tris'], r['nodes'], r['materials']))
    r.pop('names', None)
    return r


def build_tablet():
    NM.clear_scene()
    NM.all_materials()
    roots, parts = nm_devices.build_tablet()
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLENDS, "neuromancer_tablet.blend"))
    path = NM.export_glb(os.path.join(REPO, "game", "assets", "props", "tablet",
                                      "tablet.glb"), roots + parts)
    r = NM.report_glb(path)
    print("TAB  %-12s %6.1f KB tris=%d nodes=%d mats=%d" %
          ("tablet", r['kb'], r['tris'], r['nodes'], r['materials']))
    r.pop('names', None)
    return r


def build_dagger():
    NM.clear_scene()
    NM.all_materials()
    roots, parts = nm_dagger.build_dagger()
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLENDS, "neuromancer_dagger.blend"))
    path = NM.export_glb(os.path.join(REPO, "game", "assets", "weapons", "dagger",
                                      "dagger.glb"), roots + parts)
    r = NM.report_glb(path)
    print("DAGGER %-10s %6.1f KB tris=%d nodes=%d mats=%d" %
          ("dagger", r['kb'], r['tris'], r['nodes'], r['materials']))
    r.pop('names', None)
    return r


if __name__ == "__main__":
    only = "all"
    a = argv()
    if "--only" in a:
        only = a[a.index("--only") + 1]
    report = {}
    if only in ("all", "char"):
        report["character"] = build_character()
    if only in ("all", "deck"):
        report["cyberdeck"] = build_deck()
    if only in ("all", "tablet"):
        report["tablet"] = build_tablet()
    if only in ("all", "dagger"):
        report["dagger"] = build_dagger()
    if only == "all":
        json.dump(report, open(os.path.join(HERE, "export_report.json"), "w"), indent=1)
    print("BUILD OK", list(report))
