## Freefall wind: long storm-teal streaks and grit rushing past the camera during the drop.
## The spawner parents this to the active camera; `set_speed` scales streak length with fall speed.
class_name VFXFreefall
extends Node3D

@export var base_speed := 38.0
@export var max_speed := 70.0

var _streaks: GPUParticles3D
var _grit: GPUParticles3D


func _ready() -> void:
	_streaks = get_node_or_null(^"Streaks") as GPUParticles3D
	_grit = get_node_or_null(^"Grit") as GPUParticles3D


func set_active(value: bool) -> void:
	if _streaks:
		_streaks.emitting = value
	if _grit:
		_grit.emitting = value


## 0 = just left the airship, 1 = terminal velocity.
func set_speed(t: float) -> void:
	var v := lerpf(base_speed, max_speed, clampf(t, 0.0, 1.0))
	for p in [_streaks, _grit]:
		if p == null:
			continue
		var mat := p.process_material as ParticleProcessMaterial
		if mat:
			mat.initial_velocity_min = v * 0.85
			mat.initial_velocity_max = v * 1.15
