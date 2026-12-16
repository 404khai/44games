## Tracer round: a hot head dragging a tail that stretches with its speed.
##
## The old version drew the whole muzzle-to-target line and faded it, which reads as a laser beam
## turned on and off. A real tracer is a moving light: the head is the only genuinely bright part,
## the tail is hot gas cooling behind it, and the faster the round the longer that tail. So the head
## travels from the muzzle to the impact over `visual_speed` (deliberately slower than a real
## 900 m/s round, which crosses 30 m inside two frames and would be invisible), and the tail is
## `tail_seconds` of that travel hanging behind it.
##
## The three quads are crossed at 60 degrees so the streak stays solid from any angle, and the
## streak shader gives it a clipped white head and a fog halo.
class_name VFXTracer
extends VFXEffect

## Metres per second the head travels on screen. Rifle reads at ~420, pistol lower.
@export var visual_speed := 420.0
@export var width := 0.02
## Seconds of travel hanging behind the head. Speed x this = the tail's length.
@export var tail_seconds := 0.033
@export var intensity := 3.0

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _dir := Vector3.FORWARD
var _length := 0.0
var _travel := 0.0
var _quads: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []


func _ready() -> void:
	super()
	for child in get_children():
		if child is MeshInstance3D:
			var quad := child as MeshInstance3D
			var mat := (quad.material_override as ShaderMaterial).duplicate() as ShaderMaterial
			quad.material_override = mat
			_quads.append(quad)
			_mats.append(mat)


## Records the shot. The head starts at `from`; the node's basis is the shot's frame, so local +Y
## runs downrange and the quads only have to slide along it.
func aim_at(from: Vector3, to: Vector3) -> void:
	_from = from
	_to = to
	var delta := to - from
	_length = maxf(delta.length(), 0.02)
	_dir = delta / _length
	var up := Vector3.UP if absf(_dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var right := _dir.cross(up).normalized()
	var normal := right.cross(_dir).normalized()
	global_transform = Transform3D(Basis(right, _dir, normal), from)
	_travel = _length / maxf(visual_speed, 1.0)
	duration = _travel + VFXTiming.frames(VFXTiming.TRACER_HEAD_FRAMES)
	for i in _quads.size():
		_quads[i].rotation.y = TAU * 0.5 * float(i) / float(maxi(_quads.size(), 1))


func _on_play() -> void:
	for mat in _mats:
		mat.set_shader_parameter("intensity", intensity)


func _step(t: float, _delta: float) -> void:
	var elapsed := duration * (1.0 - t)
	var head := clampf(visual_speed * elapsed, 0.0, _length)
	var tail := maxf(head - visual_speed * tail_seconds, 0.0)
	var span := head - tail
	var alive := span > 0.005
	for i in _quads.size():
		var quad := _quads[i]
		quad.visible = alive
		if not alive:
			continue
		var mesh := quad.mesh as QuadMesh
		if mesh == null:
			continue
		mesh = mesh.duplicate() as QuadMesh
		mesh.size = Vector2(width, span)
		quad.mesh = mesh
		quad.position = Vector3(0.0, tail + span * 0.5, 0.0)
	# Fade the whole streak out over its last two reference frames so the impact point is not
	# left holding a bright stub.
	var tail_frames := t * duration * VFXTiming.REFERENCE_FPS
	var fade := clampf(tail_frames / 2.0, 0.0, 1.0)
	for mat in _mats:
		mat.set_shader_parameter("intensity", intensity * fade)
