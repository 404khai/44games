## Sword swing trail sampled off the blade's own transform, not a baked arc.
##
## Attach one to the blade node (a marker whose +Y runs from hilt to tip) and it records the blade's
## edge each physics frame into a world-space ribbon. Speed drives the ribbon: slow swings leave a
## thin dim wake, fast swings widen it, lengthen the recorded window and push it to full white-acid.
## Idle, the ribbon drains away.
class_name VFXSwordTrail
extends Node3D

## Marker with +Y along the blade. Set by the spawner before the first sample.
var blade: Node3D
## Where the sampled ribbon starts along the blade (0 at the hilt).
@export var base_offset := 0.18
## Length of blade the ribbon covers.
@export var blade_length := 0.95
## Longest time a sample stays in the ribbon: eight reference frames (VFXTiming), i.e. one crisp
## arc. Anything longer and the swing reads as a smear instead of a cut.
@export var max_age := 0.1333
@export var min_speed := 1.8
@export var max_speed := 16.0
@export var max_width := 1.0
@export var intensity := 3.2
## How much of the blade width the ribbon spans at full speed. This is the difference between a
## crescent that follows the cutting edge and a filled sail: above ~0.6 the ribbon covers the whole
## blade and the swing reads as a magic fan instead of a cut.
@export var inner_fraction := 0.52

var _samples: Array = []  # [edge: Vector3, spine: Vector3, time: float]
var _mesh := ArrayMesh.new()
var _instance: MeshInstance3D
var _speed := 0.0
var _last_tip := Vector3.ZERO
var _has_last := false
## Accumulated physics time. Ages are measured against this, not wall time, so a throttled or
## fixed-step frame rate never prunes the whole ribbon.
var _clock := 0.0
var _mat: ShaderMaterial


func _ready() -> void:
	_instance = MeshInstance3D.new()
	_instance.top_level = true
	_instance.mesh = _mesh
	_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/vfx/shaders/fx_sword_trail.gdshader")
	_mat.set_shader_parameter("intensity", intensity)
	_instance.material_override = _mat
	add_child(_instance)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if blade == null or not is_instance_valid(blade):
		return
	var edge := blade.to_global(Vector3(0, base_offset + blade_length, 0))
	var spine := blade.to_global(Vector3(0, base_offset, 0))
	_clock += delta
	var now := _clock
	if _has_last:
		var tip_speed := (edge - _last_tip).length() / maxf(delta, 0.0001)
		_speed = lerpf(_speed, tip_speed, 0.45)
	_last_tip = edge
	_has_last = true
	_samples.append([edge, spine, now])
	while _samples.size() > 0 and now - float(_samples[0][2]) > max_age * 2.0:
		_samples.pop_front()
	_rebuild(now)


## 0 at rest, 1 at a full-speed slash.
func swing_strength() -> float:
	return clampf(inverse_lerp(min_speed, max_speed, _speed), 0.0, 1.0)


func _rebuild(now: float) -> void:
	_mesh.clear_surfaces()
	var strength := swing_strength()
	if strength <= 0.001 or _samples.size() < 3:
		return
	var life := lerpf(VFXTiming.frames(VFXTiming.SWORD_TRAIL_MIN_FRAMES), max_age, strength)
	if _mat:
		# The shader deepens the cutting edge with speed, so a slow swing is a dim wake and a fast
		# one is a white line.
		_mat.set_shader_parameter("speed", strength)
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var count := 0
	for i in _samples.size():
		var sample: Array = _samples[i]
		var age: float = now - float(sample[2])
		if age > life:
			continue
		# Newest samples span the blade; older ones taper toward the tip so the ribbon reads as a
		# crescent rather than a filled fan.
		var fresh := clampf(1.0 - age / life, 0.0, 1.0)
		var alpha := fresh * fresh * (0.10 + 0.38 * strength)
		var width := inner_fraction * (0.3 + 0.7 * fresh) * lerpf(0.85, 1.0, strength)
		var edge: Vector3 = sample[0]
		var spine: Vector3 = sample[1]
		verts.append(edge)
		verts.append(edge.lerp(spine, width))
		colors.append(Color(1, 1, 1, alpha))
		colors.append(Color(1, 1, 1, alpha * 0.12))
		uvs.append(Vector2(0, 0))
		uvs.append(Vector2(0, 1))
		if count > 0:
			var b := count * 2
			indices.append_array([b - 2, b - 1, b, b - 1, b + 1, b])
		count += 1
	if count < 2:
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
