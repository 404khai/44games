# Export the animated character GLB: mesh + rig + every KS_ action.
import bpy, os
for o in bpy.data.objects: o.select_set(False)
for o in C["Killshot"].all_objects: o.select_set(True)
bpy.context.view_layer.objects.active = RIG
sc = bpy.context.scene; sc.render.fps = 30
with ui_override():
    bpy.ops.export_scene.gltf(filepath=REPO + "/game/assets/characters/killshot/killshot.glb", export_format='GLB',
                              use_selection=True, export_apply=True, export_yup=True,
                              export_animations=True, export_animation_mode='ACTIONS', export_nla_strips=False,
                              export_bake_animation=False, export_optimize_animation_size=True,
                              export_anim_slide_to_zero=True, export_frame_range=False, export_force_sampling=True,
                              export_skins=True, export_cameras=False, export_lights=False, export_extras=True,
                              export_materials='EXPORT', export_image_format='AUTO')
bpy.ops.wm.save_as_mainfile(filepath=REPO + "/art/blender/killshot.blend")
print("exported", round(os.path.getsize(REPO + "/game/assets/characters/killshot/killshot.glb")/1e6, 2), "MB")
