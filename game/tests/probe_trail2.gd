extends Node

func _ready() -> void:
	var sc := (load("res://scenes/vfx/showcase.tscn") as PackedScene).instantiate()
	add_child(sc)
	await get_tree().process_frame
	var trail = sc._sword_trail
	sc._sword_swing(0.9)
	for i in 40:
		await get_tree().physics_frame
		if i % 6 == 0:
			var ribbon := trail.get_child(0) as MeshInstance3D
			print("i=", i, " samples=", trail._samples.size(), " speed=", trail._speed, " strength=", trail.swing_strength(), " surf=", ribbon.mesh.get_surface_count(), " vis=", ribbon.visible, " blade=", trail.blade)
	get_tree().quit()
