## Placeholder pressure for the extraction hold: a WARDEN shell that walks the pad and hits the
## runner. The AI thread replaces this with a real agent; the pad only needs bodies on it.
class_name PressureUnit
extends Node3D

@export var speed := 1.15
@export var attack_range := 2.2
@export var damage := 9.0
@export var attack_interval := 1.4

var target: Node3D
var _clock := 0.0


func _physics_process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var flat := target.global_position - global_position
	flat.y = 0.0
	var distance := flat.length()
	if distance > attack_range:
		global_position += flat.normalized() * speed * delta
		if flat.length() > 0.05:
			rotation.y = atan2(-flat.x, -flat.z)
		return
	_clock += delta
	if _clock >= attack_interval:
		_clock = 0.0
		var director := MissionDirector.find(self)
		if director:
			director.damage_player(damage)


## Combat hook; also what the debug panel's DIE button uses.
func take_damage(_amount: float) -> void:
	queue_free()
