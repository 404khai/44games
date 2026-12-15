"""Builds art/blender/props/props_materials.blend: the shared prop palette.

Every prop script pulls materials from lib_props.PAL, so this file is a browsable,
linkable copy of the same set (File > Link/Append from the prop .blend files).
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib_props as L
import bpy
from mathutils import Vector

L.G["_script"] = __file__
L.begin("PropsMaterials")

keys = list(L.PAL.keys())
cols = 6
for i, k in enumerate(keys):
    m = L.M(k)
    x = (i % cols) * 0.30
    y = (i // cols) * 0.30
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.11, segments=48, ring_count=24, location=(x, y, 0.13))
    o = bpy.context.active_object
    o.name = "SWATCH_" + m.name
    for c in list(o.users_collection):
        c.objects.unlink(o)
    L.G["col"].objects.link(o)
    o.parent = L.G["root"]
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.use_smooth = True
    t = L.text("LBL_" + k, k, 0.045, (x, y - 0.16, 0.005), '+Z', L.M("white"), depth=0.0012)
    t.rotation_euler = (0, 0, 0)

L.setup_render(samples=32, floor_z=0.0)
L.lights(center=(0.7, 0.6, 0.5), scale=2.2)
L.camera()
L.shot("materials_palette.png", (1.2, -2.6, 1.9), (0.72, 0.55, 0.25), lens=45, res=(1800, 1100))
L.save_blend("art/blender/props/props_materials.blend")
print("MATERIALS DONE", len(keys), "materials")
