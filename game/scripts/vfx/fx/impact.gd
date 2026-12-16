## Contact burst, per surface.
##
## The spawner orients the root so local +Y is the surface normal and local -Z points back along
## the incoming round, so sparks cone out of the wall and chunks fall with world gravity.
##
## What this script owns is the beat that has to be exact: the contact flash is ONE frame, the
## light pulse is two, and the molten glow on a hard hit dies inside six. The material's own
## character (metal throws bouncing sparks and holds a molten rim, concrete throws dust and grit,
## glass throws shards, flesh throws fluid) lives in the emitters and in build_vfx.
class_name VFXImpact
extends VFXEffect

@export var light_energy := 0.0
## Reference frames the contact light stays up. Impacts are shorter than a muzzle flash: the hit is
## the event, not the illumination.
@export var light_frames := 1.5
@export var glow_duration := 0.18
## How long the white star card survives, in reference frames.
@export var flash_frames := 1.0

var _age_frames := 0.0

@onready var _light: OmniLight3D = get_node_or_null(^"Light") as OmniLight3D
@onready var _glow: GeometryInstance3D = get_node_or_null(^"Glow") as GeometryInstance3D
@onready var _flash: MeshInstance3D = get_node_or_null(^"Flash") as MeshInstance3D


func _on_play() -> void:
	_age_frames = 0.0
	if _glow:
		_glow.visible = true
		var glow_mat := _glow.material_override as ShaderMaterial
		if glow_mat:
			glow_mat.set_shader_parameter("intensity", 2.4)
	if _flash:
		_flash.visible = true
		_flash.rotation.z = randf() * TAU
		_flash.scale = Vector3.ONE * randf_range(0.75, 1.15)
	if _light and light_energy > 0.0:
		pulse_light(_light, light_energy, light_frames, 2.4)


func _step(t: float, delta: float) -> void:
	_age_frames += delta * VFXTiming.REFERENCE_FPS
	if _flash:
		_flash.visible = _age_frames < flash_frames
		var flash_mat := _flash.material_override as ShaderMaterial
		if flash_mat:
			flash_mat.set_shader_parameter("intensity",
					7.0 * clampf(1.0 - _age_frames / maxf(flash_frames, 0.5), 0.0, 1.0))
	if _glow:
		var mat := _glow.material_override as ShaderMaterial
		if mat:
			# t falls 1 -> 0 across the effect's life, so the rim starts at full and is gone after
			# glow_duration. (The old expression used 1-t and lit the card up instead.)
			var fade := clampf(t / maxf(glow_duration / maxf(duration, 0.001), 0.001), 0.0, 1.0)
			mat.set_shader_parameter("intensity", fade * 2.4)
			_glow.visible = fade > 0.02
