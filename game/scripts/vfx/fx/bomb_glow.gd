## The bomb's ambient glow: a cyan halo that breathes with the payload's power cell, plus a slow
## orange warning flicker on the tail. Parent to the bomb prop; readout energy is a nudge for
## gameplay to raise as the timer runs down.
class_name VFXBombGlow
extends Node3D

@export var core_energy := 1.2
@export var light_energy := 1.5
@export var pulse_speed := 3.2
## 0 calm, 1 imminent.
@export var urgency := 0.0

var _halo: GeometryInstance3D
var _light: OmniLight3D
var _time := 0.0


func _ready() -> void:
	_halo = get_node_or_null(^"Halo") as GeometryInstance3D
	_light = get_node_or_null(^"Light") as OmniLight3D
	if _halo:
		var mat := _halo.material_override as ShaderMaterial
		if mat:
			mat.set_shader_parameter("pulse_speed", pulse_speed)


func _process(delta: float) -> void:
	_time += delta
	var speed := pulse_speed * (1.0 + urgency * 2.0)
	var pulse := 0.5 + 0.5 * sin(_time * speed)
	if _light:
		_light.light_energy = light_energy * (1.0 - urgency * 0.4) * (0.55 + 0.45 * pulse)
	if _halo:
		var mat := _halo.material_override as ShaderMaterial
		if mat:
			mat.set_shader_parameter("intensity", core_energy * (0.8 + 0.4 * pulse))


func set_urgency(value: float) -> void:
	urgency = clampf(value, 0.0, 1.0)
