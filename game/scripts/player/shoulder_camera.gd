## Over-the-shoulder camera rig with collision on both the shoulder and boom axes.
## Tree: ShoulderCamera (top level) > Yaw > Pitch > ShoulderArm (SpringArm3D, casts +X)
##       > BoomArm (SpringArm3D, casts +Z) > Camera3D
class_name ShoulderCamera
extends Node3D

@export var target: Node3D
@export_group("Framing")
@export var pivot_height := 1.6
@export var shoulder_offset := 0.6
@export var distance := 3.4
@export var fov := 70.0
@export_group("Aim")
@export var aim_shoulder_offset := 0.85
@export var aim_distance := 1.9
@export var aim_fov := 52.0
@export var sprint_fov := 76.0
@export_group("Look")
@export var mouse_sensitivity := 0.0022
@export var gamepad_sensitivity := 3.4
@export var aim_sensitivity_scale := 0.6
@export var invert_y := false
@export_range(-89.0, 0.0) var min_pitch_deg := -70.0
@export_range(0.0, 89.0) var max_pitch_deg := 55.0
@export_group("Smoothing")
@export var framing_sharpness := 10.0
@export var follow_sharpness := 18.0
@export_group("Collision")
@export_flags_3d_physics var collision_mask := 1
## Layers the aim ray stops on: world + enemies + interactables, so weapons can hit them.
@export_flags_3d_physics var aim_collision_mask := 13
@export var probe_radius := 0.2

var aiming := false
var sprinting := false
var crouch_drop := 0.0
var input_enabled := true

var _yaw := 0.0
var _pitch := -0.12
var _height := 0.0
var _follow_snap := false

@onready var _yaw_node: Node3D = $Yaw
@onready var _pitch_node: Node3D = $Yaw/Pitch
@onready var _shoulder_arm: SpringArm3D = $Yaw/Pitch/ShoulderArm
@onready var _boom_arm: SpringArm3D = $Yaw/Pitch/ShoulderArm/BoomArm
@onready var camera: Camera3D = $Yaw/Pitch/ShoulderArm/BoomArm/Camera3D


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_shoulder_arm.rotation = Vector3(0.0, PI * 0.5, 0.0)
	_boom_arm.rotation = Vector3(0.0, -PI * 0.5, 0.0)
	var probe := SphereShape3D.new()
	probe.radius = probe_radius
	for arm: SpringArm3D in [_shoulder_arm, _boom_arm]:
		arm.shape = probe
		arm.collision_mask = collision_mask
		arm.margin = 0.05
	if target is CollisionObject3D:
		_shoulder_arm.add_excluded_object(target.get_rid())
		_boom_arm.add_excluded_object(target.get_rid())
	_shoulder_arm.spring_length = shoulder_offset
	_boom_arm.spring_length = distance
	camera.fov = fov
	if target:
		_yaw = target.global_rotation.y
		_height = pivot_height
		global_position = _target_origin() + Vector3.UP * _height
	_apply_rotation()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var scale := mouse_sensitivity * (aim_sensitivity_scale if aiming else 1.0)
		var motion: Vector2 = event.screen_relative
		add_look(-motion.x * scale, -motion.y * scale * (-1.0 if invert_y else 1.0))


func _process(delta: float) -> void:
	if input_enabled:
		var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
		if stick != Vector2.ZERO:
			stick *= stick.length()
			var scale := gamepad_sensitivity * delta * (aim_sensitivity_scale if aiming else 1.0)
			add_look(-stick.x * scale, -stick.y * scale * (-1.0 if invert_y else 1.0))

	var frame_t := 1.0 - exp(-framing_sharpness * delta)
	_height = lerpf(_height, pivot_height - crouch_drop, frame_t)
	if target:
		var goal := _target_origin() + Vector3.UP * _height
		if _follow_snap:
			_follow_snap = false
			global_position = goal
		else:
			global_position = global_position.lerp(goal, 1.0 - exp(-follow_sharpness * delta))

	_shoulder_arm.spring_length = lerpf(_shoulder_arm.spring_length, aim_shoulder_offset if aiming else shoulder_offset, frame_t)
	_boom_arm.spring_length = lerpf(_boom_arm.spring_length, aim_distance if aiming else distance, frame_t)
	var goal_fov := aim_fov if aiming else (sprint_fov if sprinting else fov)
	camera.fov = lerpf(camera.fov, goal_fov, frame_t)


func add_look(yaw_delta: float, pitch_delta: float) -> void:
	_yaw = wrapf(_yaw + yaw_delta, -PI, PI)
	_pitch = clampf(_pitch + pitch_delta, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_apply_rotation()


## Yaw-only basis: use it to turn stick/WASD input into world-space movement.
func get_yaw_basis() -> Basis:
	return Basis(Vector3.UP, _yaw)


func get_yaw() -> float:
	return _yaw


## Point the camera at a world yaw without smoothing (spawns, cutscene hand-offs).
func snap_to(yaw: float, pitch: float = -0.12) -> void:
	_yaw = yaw
	_pitch = pitch
	_apply_rotation()
	if target:
		_height = pivot_height - crouch_drop
		global_position = _target_origin() + Vector3.UP * _height


## Put the rig on the target on the next follow frame instead of gliding to it. For a cut or a
## teleport (the intro's handoff), where the target's interpolated transform is still a physics
## step behind and the rig would otherwise chase the position the runner left.
func snap_follow() -> void:
	_follow_snap = true


## Point under the screen centre, for aiming weapons from the character.
func get_aim_point(max_range := 200.0) -> Vector3:
	var from := camera.global_position
	var to := from - camera.global_basis.z * max_range
	var query := PhysicsRayQueryParameters3D.create(from, to, aim_collision_mask)
	if target is CollisionObject3D:
		query.exclude = [target.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if hit else to


func _apply_rotation() -> void:
	if _yaw_node == null:
		return
	_yaw_node.rotation = Vector3(0.0, _yaw, 0.0)
	_pitch_node.rotation = Vector3(_pitch, 0.0, 0.0)


## A teleport leaves the interpolated transform a physics step behind, so the first follow frame
## after a snap reads the real origin instead of chasing it across the map.
func _target_origin() -> Vector3:
	if _follow_snap:
		return target.global_position
	return target.get_global_transform_interpolated().origin
