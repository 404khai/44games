extends SceneTree

func _init() -> void:
	var packed: PackedScene = load("res://characters/killshot/killshot.tscn")
	if packed == null:
		printerr("FAIL: scene did not load"); quit(1); return
	var inst := packed.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	var tree: AnimationTree = inst.find_child("AnimationTree", true, false)
	print("tree: ", tree)
	print("tree_root: ", tree.tree_root)
	var p := tree.get_property_list()
	var params := []
	for e in p:
		if String(e.name).begins_with("parameters/") and e.usage & PROPERTY_USAGE_EDITOR:
			params.append(e.name)
	print("params(", params.size(), "): ", params)
	print("player clips: ", tree.get_node(tree.anim_player).get_animation_list().size())
	# drive the tree through the controller contract
	tree.set("parameters/locomotion/blend_position", 0.8)
	tree.set("parameters/conditions/grounded", true)
	tree.set("parameters/conditions/aiming", true)
	tree.set("parameters/conditions/crouching", false)
	print("stance=", tree.get("parameters/blend/stance/blend_amount"), " weapon=", tree.get("parameters/blend/weapon/blend_amount"), " air=", tree.get("parameters/blend/air/blend_amount"))
	print("loco blend_position=", tree.get("parameters/locomotion/blend_position"))
	tree.set_weapon(true)
	await process_frame
	print("weapon after pistol=", tree.get("parameters/blend/weapon/blend_amount"))
	# sockets
	for path in ["Model/Killshot_Rig/Skeleton3D/LeftHand/LeftHand_Grip", "Model/Killshot_Rig/Skeleton3D/RightHand/RightHand_Grip"]:
		var n := inst.get_node_or_null(path)
		print("socket ", path, " -> ", n)
		if n and n.get_child_count() == 0:
			for wp in ["res://assets/weapons/pistol/pistol.glb", "res://assets/weapons/rifle/rifle.glb"]:
				pass
	if inst.get_node_or_null("Model/Killshot_Rig/Skeleton3D/LeftHand"):
		var hand := inst.get_node("Model/Killshot_Rig/Skeleton3D/LeftHand") as BoneAttachment3D
		print("LeftHand bone=", hand.bone_name, " children=", hand.get_children())
		var gun: Node3D
		for cand in ["res://assets/weapons/pistol.glb", "res://assets/weapons/pistol/pistol.glb"]:
			if ResourceLoader.exists(cand):
				gun = (load(cand) as PackedScene).instantiate()
				print("pistol scene: ", cand); break
		if gun:
			gun.transform = Transform3D.IDENTITY
			inst.get_node("Model/Killshot_Rig/Skeleton3D/LeftHand/LeftHand_Grip").add_child(gun)
			await process_frame
			print("pistol world origin under grip: ", gun.global_position)
	var skel: Skeleton3D = inst.get_node("Model/Killshot_Rig/Skeleton3D")
	var b := skel.find_bone("Hips")
	var t0 := skel.get_bone_pose_position(b)
	await create_timer(0.4).timeout
	var t1 := skel.get_bone_pose_position(b)
	print("hips pose moved: ", t0.distance_to(t1) > 0.0001, " ", t0, " -> ", t1)
	print("OK")
	quit()
