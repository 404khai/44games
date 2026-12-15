extends Node

func _ready() -> void:
	var sc := (load("res://scenes/vfx/showcase.tscn") as PackedScene).instantiate()
	add_child(sc)
	await get_tree().process_frame
	await get_tree().process_frame
	for n in ["Pistol", "Rifle", "Sword", "Bomb", "Engine"]:
		var node := sc.find_child(n, true, false) as Node3D
		if node:
			print(n, " pos=", node.global_position, " scale=", node.global_scale, " basis=", node.global_basis)
			for m in node.find_children("Muzzle", "Node3D", true, false):
				print("   muzzle ", (m as Node3D).global_position)
	var cam := sc.get_node("ShowcaseCamera") as Camera3D
	print("camera ", cam.global_position, " fov ", cam.fov)
	sc._fire(sc._rifle_fx)
	await get_tree().process_frame
	for fx in sc.spawner._live.get(&"muzzle_rifle", []):
		print("flash at ", (fx as Node3D).global_position)
	get_tree().quit()
