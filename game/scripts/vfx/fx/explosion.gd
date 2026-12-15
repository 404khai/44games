## The bomb blast: a hot core, an accelerating shockwave ring, a light that flares and dies, then
## debris, embers and a slow square dust sheet that settles. Staged on one clock so the blast reads
## as a single event (style-guide §7: geometric debris, short lifetimes, colour from the palette).
class_name VFXExplosion
extends VFXEffect

@export var flash_energy := 12.0
@export var ring_radius := 1.0
@export var ring_thickness := 0.06
@export var core_size := 1.4

@onready var _light: OmniLight3D = $Light
@onready var _core: MeshInstance3D = $Core
@onready var _ring: MeshInstance3D = $Ring
@onready var _ring2: MeshInstance3D = $Ring2


func _on_play() -> void:
	_light.visible = true
	_light.light_energy = flash_energy
	_core.visible = true
	_ring.visible = true
	_ring2.visible = true
	_set_ring(_ring, 0.05, 0.02)
	_set_ring(_ring2, 0.03, 0.015)


func _step(t: float, delta: float) -> void:
	var age := 1.0 - t
	# Flash: 90 ms white-hot, then a slower orange decay.
	_light.light_energy = flash_energy * pow(maxf(t, 0.0), 3.2)
	_light.light_color = Color("#FFF2D6").lerp(Color("#FF7A2A"), clampf(age * 2.0, 0.0, 1.0))
	if _core:
		var s := core_size * (0.35 + age * 2.6)
		_core.scale = Vector3.ONE * s
		_core.visible = age < 0.16
	if _ring:
		_ring.scale = Vector3.ONE * (2.0 + age * 26.0)
		_set_ring(_ring, 0.06 + age * 0.9, maxf(0.02, 0.09 - age * 0.08))
		_ring.visible = age < 0.5
	if _ring2:
		_ring2.scale = Vector3.ONE * (1.0 + age * 16.0)
		_set_ring(_ring2, 0.03 + age * 0.7, maxf(0.01, 0.06 - age * 0.05))
		_ring2.visible = age < 0.42


func _set_ring(node: MeshInstance3D, radius: float, thickness: float) -> void:
	var mat := node.material_override as ShaderMaterial
	if mat:
		mat.set_shader_parameter("radius", radius)
		mat.set_shader_parameter("thickness", thickness)
