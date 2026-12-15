extends Node

func _ready() -> void:
	for id in ["killshot", "sentinel"]:
		var scene: PackedScene = load("res://assets/characters/%s/%s.glb" % [id, id])
		var model := scene.instantiate()
		add_child(model)
		var skeleton: Skeleton3D = null
		for child in model.find_children("*", "Skeleton3D", true, false):
			skeleton = child
			break
		print("== ", id, " skeleton=", skeleton)
		if skeleton:
			for bone in ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "Chest", "Hips"]:
				var i := skeleton.find_bone(bone)
				if i < 0:
					print("  missing ", bone)
					continue
				var g := skeleton.get_bone_global_rest(i)
				print("  %-14s origin=%s  x=%s y=%s z=%s" % [bone, g.origin, g.basis.x.snapped(Vector3.ONE*0.001), g.basis.y.snapped(Vector3.ONE*0.001), g.basis.z.snapped(Vector3.ONE*0.001)])
		model.queue_free()
	get_tree().quit()
