extends Node

func _ready() -> void:
	var lab = (load("res://scenes/test/grass_lab.tscn") as PackedScene).instantiate()
	add_child(lab)
	for i in 8:
		await get_tree().physics_frame
	var p: ThirdPersonCharacter = lab.get(&"player")
	print("player at ", p.global_position, " model_root children ", p.model_root.get_child_count())
	for c in p.model_root.get_children():
		print("  model ", c.name, " visible ", c.visible)
	var meshes := p.find_children("*", "MeshInstance3D", true, false)
	print("meshes under player: ", meshes.size())
	if meshes.size() > 0:
		print("first mesh aabb ", (meshes[0] as MeshInstance3D).get_aabb())
	Input.action_press(&"move_forward")
	for i in 90:
		await get_tree().physics_frame
	Input.action_release(&"move_forward")
	print("after walk: ", p.global_position)
	var bytes := 0
	get_tree().quit(0)
