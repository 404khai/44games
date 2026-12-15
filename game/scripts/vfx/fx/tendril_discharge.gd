## The tendril lash's discharge: the bright beat where the current lands.
##
## One hard white-hot star, an acid halo, a shockwave ring in the air and an omni pulse in the
## Neuromancer's accent, then ionised sparks falling out of the contact point after the strike.
## Colour and power are set per call so the same scene serves the main shock (acid, full power) and
## the quieter chain hits, and the same scene in cyan serves a Faraday refusal.
##
## Registered in the VFX library as `VFXSpawner.spawn_tendril_discharge()`; see docs/style-guide.md
## §7 for the geometric, additive, short-lived language every effect here follows.
class_name VFXTendrilDischarge
extends VFXEffect

## Accent the whole effect burns in.
@export var colour := Color("#C8FF1E")
## 1.0 is a full landing shock; the chain hits run at 0.7 and a Faraday refusal at 0.9 cold.
@export var power := 1.0
## Peak light energy before it falls off.
@export var light_peak := 7.0
@export var ring_reach := 1.5

var _flash: MeshInstance3D
var _halo: MeshInstance3D
var _ring: MeshInstance3D
var _light: OmniLight3D
var _embers: GPUParticles3D


func _ready() -> void:
	super()
	_flash = get_node_or_null(^"Flash") as MeshInstance3D
	_halo = get_node_or_null(^"Halo") as MeshInstance3D
	_ring = get_node_or_null(^"Ring") as MeshInstance3D
	_light = get_node_or_null(^"Light") as OmniLight3D
	_embers = get_node_or_null(^"Embers") as GPUParticles3D
	_apply_colour()


## Called by the spawner before play().
func configure(tint: Color, strength: float) -> void:
	colour = tint
	power = clampf(strength, 0.2, 2.0)
	_apply_colour()


func _apply_colour() -> void:
	for node: MeshInstance3D in [_flash, _halo, _ring]:
		if node == null or node.material_override == null:
			continue
		var material := node.material_override as ShaderMaterial
		if material:
			material.set_shader_parameter("tint", colour)
			if material.shader and material.shader.code.contains("intensity"):
				var base := 6.0 if node == _flash else 2.6
				material.set_shader_parameter("intensity", base * power)
	if _light:
		_light.light_color = colour.lerp(Color.WHITE, 0.35)
		_light.light_energy = 0.0
		_light.omni_range = 5.0 * power
		_light.light_volumetric_fog_energy = 3.2 * power
	if _embers:
		var process := _embers.process_material as ParticleProcessMaterial
		if process:
			process.color = colour.lerp(Color.WHITE, 0.25)
			process.initial_velocity_max = 4.6 * power


func _on_play() -> void:
	if _flash:
		_flash.visible = true
		_flash.scale = Vector3.ONE * (0.35 + 0.25 * power)
	if _halo:
		_halo.visible = true
		_halo.scale = Vector3.ONE * (0.6 + 0.5 * power)
	if _ring:
		_ring.visible = true
	if _light:
		_light.visible = true


func _step(t: float, _delta: float) -> void:
	var age := 1.0 - t
	if _flash:
		_flash.scale = Vector3.ONE * (0.4 + 1.5 * age * (1.0 + power)) * (1.0 - age * 0.3)
		_flash.visible = age < 0.55
	if _halo:
		_halo.scale = Vector3.ONE * (0.7 + 2.2 * age) * power
		_halo.visible = age < 0.8
	if _ring:
		var radius := 0.08 + age * 0.95
		_ring.scale = Vector3.ONE * maxf(ring_reach * radius * power, 0.05)
		var material := _ring.material_override as ShaderMaterial
		if material:
			material.set_shader_parameter("radius", radius)
			material.set_shader_parameter("thickness", 0.05 * (1.0 - age * 0.6) + 0.004)
		_ring.visible = age < 0.85
	if _light:
		_light.light_energy = light_peak * power * maxf(1.0 - age * 1.6, 0.0)
