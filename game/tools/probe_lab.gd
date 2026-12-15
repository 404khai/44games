extends Node

func _ready() -> void:
	var lab = (load("res://scenes/test/grass_lab.tscn") as PackedScene).instantiate()
	add_child(lab)
	for i in 30:
		await get_tree().process_frame
	var p: ThirdPersonCharacter = lab.get(&"player")
	print("before place ", p.global_position)
	lab.call(&"place_runner", Vector3(1.6, 0.2, 3.4), 0.0)
	for i in 12:
		await get_tree().process_frame
	print("after place ", p.global_position, " floor ", p.is_on_floor())
	Input.action_press(&"move_forward")
	for i in 90:
		await get_tree().process_frame
	Input.action_release(&"move_forward")
	for i in 18:
		await get_tree().process_frame
	print("end ", p.global_position, " floor ", p.is_on_floor(), " vel ", p.velocity)
	get_tree().quit(0)
