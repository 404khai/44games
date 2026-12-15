extends Node

func _ready() -> void:
	for path in ["res://assets/weapons/sword/sword.glb", "res://assets/weapons/pistol/pistol.glb", "res://assets/weapons/rifle/rifle.glb", "res://assets/props/bomb/bomb.glb"]:
		var ps := load(path) as PackedScene
		if ps == null:
			print(path, " FAILED")
			continue
		var n := ps.instantiate()
		add_child(n)
		await get_tree().process_frame
		var meshes := n.find_children("*", "MeshInstance3D", true, false)
		var total := AABB()
		var first := true
		for m in meshes:
			var mm := m as MeshInstance3D
			var aabb := mm.get_aabb()
			var world := mm.global_transform * aabb
			if first:
				total = world
				first = false
			else:
				total = total.merge(world)
		print(path, " root=", n.name, " meshes=", meshes.size(), " aabb=", total)
		for child in n.find_children("Muzzle", "Node3D", true, false):
			print("   muzzle ", (child as Node3D).global_position)
		for child in n.find_children("Grip", "Node3D", true, false):
			print("   grip ", (child as Node3D).global_position)
		n.queue_free()
		await get_tree().process_frame
	get_tree().quit()
