extends Node

func _ready() -> void:
	var host := Node3D.new()
	add_child(host)
	LevelParts.make_facility(host)
	await get_tree().physics_frame
	var o: Vector3 = LevelParts.FACILITY_ORIGIN
	var space := get_viewport().world_3d.direct_space_state
	for p in [Vector2(32.4, 2.0), Vector2(31.0, 2.0), Vector2(34.0, 2.0)]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(o.x + p.x, o.y + 3.0, o.z + p.y), Vector3(o.x + p.x, o.y - 12.0, o.z + p.y), 1))
		print("ray x=%.1f z=%.1f -> %s" % [p.x, p.y, str(hit.get("position", "none"))])
	var ball := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	ball.add_child(shape)
	ball.position = Vector3(o.x + 32.4, o.y - 1.0, o.z + 2.0)
	add_child(ball)
	for i in 90:
		await get_tree().physics_frame
	print("ball settled y=%.2f (local %.2f)" % [ball.global_position.y, ball.global_position.y - o.y])
	get_tree().quit(0)
