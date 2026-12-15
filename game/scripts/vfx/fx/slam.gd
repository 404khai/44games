## Ground slam and water splash shared staging: radial dust driven from below plus an expanding
## ring card on the floor. The ring is optional: a scene without a Ring node still works.
class_name VFXSlam
extends VFXEffect

## Radius the floor ring grows to, metres.
@export var ring_reach := 4.0

@onready var _ring: MeshInstance3D = get_node_or_null(^"Ring") as MeshInstance3D


func _on_play() -> void:
	if _ring:
		_ring.visible = true
		_ring.scale = Vector3.ONE * 0.03
		_set_ring(0.06, 0.06)


func _step(t: float, _delta: float) -> void:
	if _ring == null:
		return
	var age := 1.0 - t
	var radius := 0.05 + age * 0.92
	_ring.scale = Vector3.ONE * maxf(ring_reach * radius, 0.02)
	_set_ring(radius, 0.05 * (1.0 - age * 0.7) + 0.005)
	_ring.visible = age < 0.9


func _set_ring(radius: float, thickness: float) -> void:
	var mat := _ring.material_override as ShaderMaterial
	if mat:
		mat.set_shader_parameter("radius", radius)
		mat.set_shader_parameter("thickness", thickness)
