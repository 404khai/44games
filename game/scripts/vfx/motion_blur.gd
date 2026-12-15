## Camera motion blur: a full-screen pass that smears the frame along the camera's own angular
## velocity. It sits under the HUD (added as the first child of the interface it belongs to), reads the
## screen buffer and does nothing at all while the graphics setting is off.
##
## The strength is the camera's per-frame turn in screen terms, smoothed and clamped, so a freefall or
## a hard pan streaks and a slow walk does not.
class_name MotionBlur
extends ColorRect

const SHADER := preload("res://ui/shaders/motion_blur.gdshader")
## Radians per second of camera turn that reads as full strength.
const FULL_TURN := 3.4
## Seconds of smear memory; keeps the pass from strobing on a single fast frame.
const SMOOTHING := 0.14

var _material: ShaderMaterial
var _previous_forward := Vector3.ZERO
var _strength := 0.0
var _direction := Vector2.RIGHT


func _ready() -> void:
	name = "MotionBlur"
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	material = _material
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(1, 1, 1, 1)
	visible = false
	set_process(true)
	refresh()


func refresh() -> void:
	visible = DropSettings.motion_blur
	set_process(visible)
	if not visible and _material:
		_material.set_shader_parameter("strength", 0.0)


func _process(delta: float) -> void:
	if _material == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null or delta <= 0.0:
		return
	var forward := -camera.global_transform.basis.z
	if _previous_forward == Vector3.ZERO:
		_previous_forward = forward
		return
	var previous := _previous_forward
	_previous_forward = forward
	var turn := previous.angle_to(forward) / delta
	var local := camera.global_transform.basis.inverse() * (forward - previous)
	var screen := Vector2(local.x, -local.y)
	if screen.length() > 0.0001:
		_direction = _direction.lerp(screen.normalized(), 0.4)
	var target := clampf(turn / FULL_TURN, 0.0, 1.0)
	_strength = lerpf(_strength, target, clampf(delta / SMOOTHING, 0.0, 1.0))
	_material.set_shader_parameter("direction", _direction)
	_material.set_shader_parameter("strength", _strength)
	visible = _strength > 0.004


## Test hook: the strength the pass is currently applying.
func current_strength() -> float:
	return _strength
