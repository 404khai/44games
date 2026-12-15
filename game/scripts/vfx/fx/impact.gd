## Impact burst, per surface. The spawner orients the root so local +Y is the surface normal and
## local -Z points back along the incoming round, so sparks cone out of the wall and chunks fall
## with world gravity. One scene per surface (metal, concrete, puddle, foliage, armour, dirt);
## the script only owns the flash light and the glow card.
class_name VFXImpact
extends VFXEffect

@export var light_energy := 0.0
@export var light_decay_power := 2.0
@export var glow_duration := 0.18
## How long the white star card survives, in seconds.
@export var flash_time := 0.09

@onready var _light: OmniLight3D = get_node_or_null(^"Light") as OmniLight3D
@onready var _glow: GeometryInstance3D = get_node_or_null(^"Glow") as GeometryInstance3D
@onready var _flash: MeshInstance3D = get_node_or_null(^"Flash") as MeshInstance3D


func _on_play() -> void:
	if _light:
		_light.visible = light_energy > 0.0
		_light.light_energy = light_energy
	if _glow:
		_glow.visible = true
		var glow_mat := _glow.material_override as ShaderMaterial
		if glow_mat:
			glow_mat.set_shader_parameter("intensity", 2.2)
	if _flash:
		_flash.visible = true
		_flash.rotation.z = randf() * TAU
		_flash.scale = Vector3.ONE * randf_range(0.75, 1.15)


func _step(t: float, _delta: float) -> void:
	if _flash:
		var age := (1.0 - t) * duration
		_flash.visible = age < flash_time
		var flash_mat := _flash.material_override as ShaderMaterial
		if flash_mat:
			flash_mat.set_shader_parameter("intensity",
					4.2 * clampf(1.0 - age / maxf(flash_time, 0.001), 0.0, 1.0))
	if _light:
		_light.light_energy = light_energy * pow(t, light_decay_power)
	if _glow:
		var mat := _glow.material_override as ShaderMaterial
		if mat:
			var fade := clampf((1.0 - t) / maxf(glow_duration / maxf(duration, 0.001), 0.001), 0.0, 1.0)
			mat.set_shader_parameter("intensity", (1.0 - fade) * 2.2)
