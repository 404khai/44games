"""Build the NEUROMANCER tendril rig: the right-forearm wire launcher and its four cables.

  blender -b --factory-startup -P art/scripts/neuromancer/build_nm_tendrils.py

Writes:
  art/blender/neuromancer_tendrils.blend
  game/assets/characters/neuromancer/tendrils/tendrils.glb
  game/assets/characters/neuromancer/tendrils/tendrils_build.json

`tendrils_build.json` carries the two numbers the runtime cannot guess: the BoneAttachment3D
transform that seats the device on `RightLowerArm` (same maths as `neuromancer_attachments.py`) and
the muzzle's local offset, plus the bone list the driver binds to by name.
"""
import json
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(REPO, "art", "scripts", "enemies"))

import nm_lib as NM          # noqa: E402
import nm_tendrils as TND    # noqa: E402

BLENDS = os.path.join(REPO, "art", "blender")
OUT_DIR = os.path.join(REPO, "game", "assets", "characters", "neuromancer", "tendrils")


def tendril_materials():
    """Two materials on top of the runner's palette: the cable itself and its charge glow."""
    NM.palette()
    wire = bpy.data.materials.get("Tendril_Wire") or bpy.data.materials.new("Tendril_Wire")
    wire.use_nodes = True
    b = wire.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*NM.srgb("#2A2F33"), 1.0)
    b.inputs["Metallic"].default_value = 0.85
    b.inputs["Roughness"].default_value = 0.34
    glow = bpy.data.materials.get("Tendril_Glow") or bpy.data.materials.new("Tendril_Glow")
    glow.use_nodes = True
    g = glow.node_tree.nodes.get("Principled BSDF")
    g.inputs["Base Color"].default_value = (*NM.srgb("#C8FF1E"), 1.0)
    g.inputs["Emission Color"].default_value = (*NM.srgb("#C8FF1E"), 1.0)
    g.inputs["Emission Strength"].default_value = 3.2
    g.inputs["Roughness"].default_value = 0.26


def _under(obj, root):
    """True for the device's own meshes: everything parented under its armature."""
    node = obj
    while node is not None:
        if node is root:
            return True
        node = node.parent
    return False


def main():
    NM.clear_scene()
    tendril_materials()
    # The runner's own rig, so the cuff is measured against the arm it clamps to and the build can
    # print the exact BoneAttachment3D numbers.
    NM.build_rig()
    rig, objs = TND.build()
    bpy.context.view_layer.update()
    attach = TND.attach_transform(rig)
    muzzle = bpy.data.objects.get("Port_Muzzle")
    muzzle_local = list(muzzle.location - TND.ORIGIN) if muzzle else [0, 0, 0]

    TND.recentre(rig, objs, TND.ORIGIN)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLENDS, "neuromancer_tendrils.blend"))

    for o in bpy.data.objects:
        o.select_set(False)
    export = [o for o in bpy.data.objects
              if o.name == "Port_Muzzle" or _under(o, rig)]
    os.makedirs(OUT_DIR, exist_ok=True)
    path = NM.export_glb(os.path.join(OUT_DIR, "tendrils.glb"), export)
    report = NM.report_glb(path)
    report.pop("names", None)

    bones = [b.name for b in rig.data.bones]
    data = {
        "asset": "neuromancer_tendrils",
        "glb": os.path.relpath(path, REPO),
        "kb": round(report["kb"], 1),
        "tris": report["tris"],
        "materials": report["materials"],
        "bones": bones,
        "strands": TND.STRANDS,
        "segments": TND.SEGMENTS,
        "wire_rest_length": TND.WIRE_LENGTH,
        "wire_radius": TND.WIRE_R,
        "attach": {
            "bone": "RightLowerArm",
            "transform": attach,
            "note": "inv(bone_rest) @ port_world, rest pose, for a BoneAttachment3D on RightLowerArm",
        },
        "muzzle_local": [round(v, 5) for v in muzzle_local],
        "build": "blender -b --factory-startup -P art/scripts/neuromancer/build_nm_tendrils.py",
    }
    with open(os.path.join(OUT_DIR, "tendrils_build.json"), "w") as f:
        json.dump(data, f, indent=1)
    print("TENDRILS %6.1f KB tris=%d mats=%d bones=%d attach=%s" %
          (report["kb"], report["tris"], report["materials"], len(bones), attach))
    print("BUILD OK")


if __name__ == "__main__":
    main()
