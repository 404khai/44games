# Stage 5: save the production .blend and export the GLBs (character + weapons).
import bpy, os
OUT = REPO
bpy.ops.object.select_all(action='DESELECT')
reset_pose()
for pb in RIG.pose.bones: pb.matrix_basis.identity()
bpy.context.view_layer.update()
scene = bpy.context.scene
scene.frame_set(1)
# the character: rig + meshes + hand sockets only (no environment, lights, cameras or weapon previews)
for o in bpy.data.objects: o.select_set(False)
keep = [o for o in C["Killshot"].all_objects]
for o in keep: o.select_set(True)
bpy.context.view_layer.objects.active = RIG
with ui_override():
    bpy.ops.export_scene.gltf(filepath=OUT + "/game/assets/characters/killshot/killshot.glb", export_format='GLB',
                          use_selection=True, export_apply=True, export_yup=True, export_animations=False,
                          export_skins=True, export_morph=False, export_cameras=False, export_lights=False,
                          export_extras=True, export_texcoords=True, export_normals=True, export_tangents=False,
                          export_materials='EXPORT', export_image_format='AUTO')
bpy.ops.wm.save_as_mainfile(filepath=OUT + "/art/blender/killshot.blend")
print("exported", os.path.getsize(OUT + "/game/assets/characters/killshot/killshot.glb"))
