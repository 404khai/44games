## Ground contact dust: footsteps, landing puffs, sprints, ground slams. One scene, three scales
## chosen by the spawner (`spawn_dust`), so a boot and a slam share the same language.
class_name VFXDust
extends VFXEffect

@export var scale_power := 1.0


func play_at(position: Vector3, normal: Vector3 = Vector3.UP) -> void:
	global_position = position
	var up := normal if normal.length_squared() > 0.001 else Vector3.UP
	var right := up.cross(Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD).normalized()
	global_basis = Basis(right, up, right.cross(up).normalized())
	play()
