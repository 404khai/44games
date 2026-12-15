## Cinemachine-style orbit camera for animation review: damped follow of a target, free orbit
## (mouse drag, Q/E, R/F), zoom, and spring-arm collision against the world.
class_name OrbitCamera
extends Node3D

@export var target: Node3D
@export_group("Framing")
@export var pivot_height := 1.2
@export var distance := 4.4
@export var min_distance := 1.2
@export var max_distance := 12.0
@export_group("Orbit")
@export var yaw_deg := 34.0
@export var pitch_deg := -12.0
@export var min_pitch_deg := -80.0
@export var max_pitch_deg := 40.0
@export var orbit_speed := 110.0
@export var mouse_sensitivity := 0.28
@export_group("Feel")
@export var follow_sharpness := 7.0
@export var orbit_sharpness := 10.0
@export var auto_orbit_speed := 0.0
@export var collision_mask := 1

var input_enabled := true

var _yaw := 0.0
var _pitch := 0.0
var _want_yaw := 0.0
var _want_pitch := 0.0
var _want_distance := 4.4
var _focus := Vector3.ZERO
var _dragging := false

@onready var _yaw_node: Node3D = $Yaw
@onready var _pitch_node: Node3D = $Yaw/Pitch
@onready var _arm: SpringArm3D = $Yaw/Pitch/Arm
@onready var camera: Camera3D = $Yaw/Pitch/Arm/Camera


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_yaw = deg_to_rad(yaw_deg)
	_pitch = deg_to_rad(pitch_deg)
	_want_yaw = _yaw
	_want_pitch = _pitch
	_want_distance = distance
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	_arm.shape = probe
	_arm.collision_mask = collision_mask
	_arm.margin = 0.05
	if target:
		_focus = target.global_position + Vector3.UP * pivot_height
		_apply(1.0)


func look_at_target(from_yaw_deg := 34.0, from_pitch_deg := -12.0) -> void:
	_want_yaw = deg_to_rad(from_yaw_deg)
	_want_pitch = deg_to_rad(from_pitch_deg)
	_yaw = _want_yaw
	_pitch = _want_pitch
	_apply(1.0)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_want_distance = clampf(_want_distance - 0.5, min_distance, max_distance)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_want_distance = clampf(_want_distance + 0.5, min_distance, max_distance)
	elif event is InputEventMouseMotion and _dragging:
		_want_yaw -= deg_to_rad(event.relative.x * mouse_sensitivity)
		_want_pitch = clampf(_want_pitch - deg_to_rad(event.relative.y * mouse_sensitivity),
				deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))


func _process(delta: float) -> void:
	if input_enabled:
		if Input.is_key_pressed(KEY_Q):
			_want_yaw += deg_to_rad(orbit_speed) * delta
		if Input.is_key_pressed(KEY_E):
			_want_yaw -= deg_to_rad(orbit_speed) * delta
		if Input.is_key_pressed(KEY_R):
			_want_pitch = clampf(_want_pitch + deg_to_rad(orbit_speed * 0.6) * delta,
					deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		if Input.is_key_pressed(KEY_F):
			_want_pitch = clampf(_want_pitch - deg_to_rad(orbit_speed * 0.6) * delta,
					deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		if Input.is_key_pressed(KEY_Z):
			_want_distance = clampf(_want_distance - 1.4 * delta, min_distance, max_distance)
		if Input.is_key_pressed(KEY_X):
			_want_distance = clampf(_want_distance + 1.4 * delta, min_distance, max_distance)
	if auto_orbit_speed != 0.0:
		_want_yaw += deg_to_rad(auto_orbit_speed) * delta
	var f := 1.0 - exp(-orbit_sharpness * delta)
	_yaw = lerp_angle(_yaw, _want_yaw, f)
	_pitch = lerpf(_pitch, _want_pitch, f)
	distance = lerpf(distance, _want_distance, f)
	if target:
		_focus = _focus.lerp(target.global_position + Vector3.UP * pivot_height,
				1.0 - exp(-follow_sharpness * delta))
	_apply(delta)


func _apply(_delta: float) -> void:
	global_position = _focus
	_yaw_node.rotation.y = _yaw
	_pitch_node.rotation.x = _pitch
	_arm.spring_length = distance
