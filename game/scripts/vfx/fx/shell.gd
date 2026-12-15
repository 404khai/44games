## Pooled shell casing. A physical RigidBody3D so it bounces off concrete and rings down, then
## sleeps and is recycled instead of piling up. Root stays at the muzzle: the casing's own physics
## takes over from there.
class_name VFXShell
extends VFXEffect

@export var eject_speed := 2.6
@export var spin := 18.0

@onready var _casing: RigidBody3D = $Casing

var _reset_timer := 0.0


func play_at(source: Transform3D, direction: Vector3, side: Vector3) -> void:
	global_transform = Transform3D(Basis(), source.origin)
	_casing.visible = true
	_casing.freeze = true
	_casing.global_position = source.origin
	_casing.linear_velocity = Vector3.ZERO
	_casing.angular_velocity = Vector3.ZERO
	play()
	_casing.freeze = false
	var dir := (direction * 0.35 + side + Vector3.UP * 1.25).normalized()
	_casing.linear_velocity = dir * eject_speed
	_casing.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spin


func _step(_t: float, _delta: float) -> void:
	# Settled casings are hidden a little before recycling so the ground never shows a step.
	if _time_left < 0.4:
		_casing.visible = false
