extends Node3D

var blade: Node3D
var trail

func _ready() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 4)
	add_child(cam)
	cam.look_at(Vector3.ZERO)
	cam.make_current()
	var light := OmniLight3D.new()
	light.position = Vector3(0, 2, 3)
	light.light_energy = 2.0
	light.omni_range = 10
	add_child(light)
	var sword := Node3D.new()
	add_child(sword)
	var pivot := Node3D.new()
	pivot.position = Vector3.ZERO
	add_child(pivot)
	sword.reparent(pivot, false)
	blade = Node3D.new()
	sword.add_child(blade)
	trail = load("res://scenes/vfx/sword_trail.tscn").instantiate()
	add_child(trail)
	trail.blade = blade
	trail.intensity = 8.0
	trail.base_offset = 0.0
	trail.blade_length = 1.0
	for i in 200:
		pivot.rotation.z = float(i) * 0.22
		await get_tree().physics_frame
	get_tree().quit()
