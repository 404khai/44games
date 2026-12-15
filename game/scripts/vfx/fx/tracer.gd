## Tracer round: two crossed additive quads stretched from the muzzle to the impact point, with a
## hot head. The rifle's is long and bright (style-guide §7: width 1-2 cm, HDR x3), the pistol's is
## a short subtle streak.
class_name VFXTracer
extends VFXEffect

@export var width := 0.02

var _quads: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
## Each tracer scene sets its own intensity (rifle 3.0, pistol 1.5); remember it so the fade
## multiplies the authored value instead of replacing it.
var _base_intensity: Array[float] = []


func _ready() -> void:
	super()
	for child in get_children():
		if child is MeshInstance3D:
			var quad := child as MeshInstance3D
			var mat := (quad.material_override as ShaderMaterial).duplicate() as ShaderMaterial
			quad.material_override = mat
			_quads.append(quad)
			_mats.append(mat)
			var authored: Variant = mat.get_shader_parameter("intensity")
			_base_intensity.append(float(authored) if authored != null else 3.0)


## Lays the tracer along from -> to. The quads are built with +Y as the long axis.
func aim_at(from: Vector3, to: Vector3) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 0.01:
		length = 0.01
	global_position = from + delta * 0.5
	var axis := delta / length
	var up := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var right := axis.cross(up).normalized()
	var normal := right.cross(axis).normalized()
	global_basis = Basis(right, axis, normal)
	for quad in _quads:
		var mesh := quad.mesh as QuadMesh
		if mesh:
			mesh = mesh.duplicate() as QuadMesh
			mesh.size = Vector2(width, length)
			quad.mesh = mesh


func _step(t: float, _delta: float) -> void:
	for i in _mats.size():
		_mats[i].set_shader_parameter("intensity", _base_intensity[i] * t)
