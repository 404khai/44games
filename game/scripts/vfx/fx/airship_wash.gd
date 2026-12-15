## Airship engine wash: a downward cone of atomised spray and grit under a thruster, plus heat haze
## cards and a cool light. Parent it to the engine node; it runs until stopped.
##
## The wash also bends grass: it joins the `vegetation_wash` group, and `Vegetation` samples it as a
## wide, low-strength mover whose reach falls off with height above the canopy, so a ship passing
## over a stand lies the grass down and lets it spring back.
class_name VFXAirshipWash
extends Node3D

@export var intensity := 1.0
@export var light_energy := 1.6
@export var wash_radius := 16.0
@export var wash_strength := 0.5

var _particles: GPUParticles3D
var _haze: Node3D
var _light: OmniLight3D
var _time := 0.0


func _ready() -> void:
	add_to_group(&"vegetation_wash")
	_particles = get_node_or_null(^"Wash") as GPUParticles3D
	_haze = get_node_or_null(^"Haze") as Node3D
	_light = get_node_or_null(^"Light") as OmniLight3D
	if _particles:
		_particles.emitting = true
		_particles.amount_ratio = clampf(intensity, 0.0, 1.0)


func _process(delta: float) -> void:
	_time += delta
	if _light:
		_light.light_energy = light_energy * (0.9 + 0.1 * sin(_time * 9.0)) * intensity
	if _haze:
		var density := 0.5 + 0.25 * sin(_time * 5.0)
		for quad in _haze.get_children():
			var mat := (quad as GeometryInstance3D).material_override as ShaderMaterial
			if mat:
				mat.set_shader_parameter("density", density * intensity)


func set_intensity(value: float) -> void:
	intensity = clampf(value, 0.0, 1.0)
	if _particles:
		_particles.amount_ratio = intensity
