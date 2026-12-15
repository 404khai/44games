# Weapon exports: open each weapon blend, export the collection, then get back to the character.
import bpy, os
for name, col, path in (("pistol", "Pistol", "game/assets/weapons/pistol/pistol.glb"),
                        ("rifle", "Rifle", "game/assets/weapons/rifle/rifle.glb")):
    bpy.ops.wm.open_mainfile(filepath=REPO + f"/art/blender/{name}.blend")
    for o in bpy.data.objects: o.select_set(o.name in [x.name for x in bpy.data.collections[col].all_objects])
    with ui_override():
        bpy.ops.export_scene.gltf(filepath=REPO + "/" + path, export_format='GLB', use_selection=True, export_apply=True,
                              export_yup=True, export_animations=False, export_cameras=False, export_lights=False,
                              export_extras=True, export_materials='EXPORT', export_image_format='AUTO')
    print("exported", path, os.path.getsize(REPO + "/" + path))
bpy.ops.wm.open_mainfile(filepath=REPO + "/art/blender/killshot.blend")
print("back on the character")
