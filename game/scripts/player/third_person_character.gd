## Character-agnostic third-person runner controller.
## Locomotion (walk / run / sprint / crouch), jump with coyote time and buffering, vault and
## mantle, aim strafing, and an AnimationTree hook. Character data comes from a
## CharacterDefinition; visuals are swapped in under ModelRoot.
class_name ThirdPersonCharacter
extends CharacterBody3D

signal action_triggered(action: StringName)
signal locomotion_state_changed(state: StringName)
signal vaulted(height: float)
signal landed(fall_speed: float)

const COMBAT_ACTIONS: Array[StringName] = [&"fire", &"reload", &"melee", &"weapon_swap", &"heal", &"interact"]
const PLACEHOLDER_SCENE := preload("res://scenes/player/placeholder_model.tscn")

@export var definition: CharacterDefinition
@export_group("Speeds")
@export var walk_speed := 1.9
@export var run_speed := 4.4
@export var sprint_speed := 7.0
@export var crouch_speed := 1.8
@export var aim_speed := 2.6
@export_group("Response")
@export var ground_acceleration := 14.0
@export var ground_deceleration := 18.0
@export var air_acceleration := 3.0
@export var turn_sharpness := 12.0
@export_group("Jump")
@export var jump_velocity := 5.0
@export var fall_gravity_scale := 1.6
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.15
@export var terminal_velocity := 45.0
@export_group("Crouch")
@export var capsule_radius := 0.35
@export var stand_height := 1.85
@export var crouch_height := 1.15
@export var crouch_sharpness := 12.0
@export_group("Vault")
@export var vault_min_height := 0.3
@export var vault_max_height := 1.7
@export var vault_reach := 0.85
## Extra forward reach per m/s of speed, so a running vault triggers a stride earlier.
@export var vault_reach_per_speed := 0.1
@export var vault_speed := 6.0
@export_group("Animation")
## Optional. If empty, the controller looks for a node named "AnimationTree" inside the model.
@export var animation_tree: AnimationTree
## Parameters written every frame when they exist on the tree (missing ones are skipped).
@export var anim_param_speed: StringName = &"parameters/locomotion/blend_position"
@export var anim_param_grounded: StringName = &"parameters/conditions/grounded"
@export var anim_param_airborne: StringName = &"parameters/conditions/airborne"
@export var anim_param_crouch: StringName = &"parameters/conditions/crouching"
@export var anim_param_aim: StringName = &"parameters/conditions/aiming"
@export var anim_param_vault: StringName = &"parameters/conditions/vaulting"

var input_enabled := true
var walk_mode := false
var is_sprinting := false
var is_crouching := false
var is_aiming := false
var is_vaulting := false
var state: StringName = &"idle"
var model: Node3D

var _sprint_latched := false
var _coyote := 0.0
var _jump_buffer := 0.0
var _current_height := 1.85
var _vault_path: PackedVector3Array = []
var _vault_index := 0
var _was_on_floor := true
var _vault_crouched := false
var _anim_params: Dictionary = {}

@onready var collision: CollisionShape3D = $CollisionShape3D
@onready var model_root: Node3D = $ModelRoot
@onready var camera_rig: ShoulderCamera = $CameraRig


func _ready() -> void:
	if definition:
		_apply_definition(definition)
	var capsule := CapsuleShape3D.new()
	capsule.radius = capsule_radius
	collision.shape = capsule
	_current_height = stand_height
	_set_capsule_height(stand_height)
	_load_model()
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(46.0)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event.is_action_pressed(&"walk_toggle"):
		walk_mode = not walk_mode
	elif event.is_action_pressed(&"crouch"):
		_toggle_crouch()
	elif event.is_action_pressed(&"sprint") and event is InputEventJoypadButton:
		_sprint_latched = true
	elif event.is_action_pressed(&"jump"):
		_jump_buffer = jump_buffer_time
	for action in COMBAT_ACTIONS:
		if event.is_action_pressed(action):
			action_triggered.emit(action)


func _physics_process(delta: float) -> void:
	if is_vaulting:
		is_aiming = false
		camera_rig.aiming = false
		camera_rig.sprinting = false
		_step_vault(delta)
		_update_animation()
		return

	var move_input := Vector2.ZERO
	if input_enabled:
		move_input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var wish := camera_rig.get_yaw_basis() * Vector3(move_input.x, 0.0, move_input.y)
	var input_strength := minf(move_input.length(), 1.0)

	is_aiming = input_enabled and Input.is_action_pressed(&"aim")
	_update_sprint(input_strength)
	_update_crouch_shape(delta)

	_coyote = coyote_time if is_on_floor() else maxf(_coyote - delta, 0.0)
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	if _jump_buffer > 0.0:
		if _try_vault(wish):
			_jump_buffer = 0.0
			_update_animation()
			return
		if _coyote > 0.0 and _can_stand():
			is_crouching = false
			velocity.y = jump_velocity
			_coyote = 0.0
			_jump_buffer = 0.0

	var target_velocity := wish.normalized() * _target_speed() * input_strength
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var rate := air_acceleration
	if is_on_floor():
		rate = ground_acceleration if target_velocity.length() > horizontal.length() else ground_deceleration
	horizontal = horizontal.move_toward(target_velocity, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not is_on_floor():
		var g := get_gravity()
		if velocity.y < 0.0:
			g *= fall_gravity_scale
		velocity += g * delta
		velocity.y = maxf(velocity.y, -terminal_velocity)

	var fall_speed := -velocity.y
	move_and_slide()
	if is_on_floor() and not _was_on_floor:
		landed.emit(fall_speed)
	_was_on_floor = is_on_floor()

	_update_facing(wish, delta)
	_update_state()
	camera_rig.aiming = is_aiming
	camera_rig.sprinting = is_sprinting
	camera_rig.crouch_drop = (stand_height - _current_height)
	_update_animation()


## Swap the runner at runtime (character select, debug). Rebuilds the capsule and model.
func set_definition(new_definition: CharacterDefinition) -> void:
	definition = new_definition
	if not is_node_ready():
		return
	_apply_definition(definition)
	(collision.shape as CapsuleShape3D).radius = capsule_radius
	_current_height = crouch_height if is_crouching else stand_height
	_set_capsule_height(_current_height)
	_load_model()


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## World-space forward of the visible model (-Z of ModelRoot).
func get_facing() -> Vector3:
	return -model_root.global_basis.z


func _apply_definition(d: CharacterDefinition) -> void:
	walk_speed = d.walk_speed
	run_speed = d.run_speed
	sprint_speed = d.sprint_speed
	crouch_speed = d.crouch_speed
	aim_speed = d.aim_speed
	jump_velocity = d.jump_velocity
	capsule_radius = d.capsule_radius
	stand_height = d.stand_height
	crouch_height = d.crouch_height


func _load_model() -> void:
	if model:
		if is_instance_valid(animation_tree) and model.is_ancestor_of(animation_tree):
			animation_tree = null
		model_root.remove_child(model)
		model.queue_free()
		model = null
	var scene := PLACEHOLDER_SCENE
	if definition and definition.model_scene:
		scene = definition.model_scene
	model = scene.instantiate() as Node3D
	model_root.add_child(model)
	if definition:
		model.scale = Vector3.ONE * definition.model_scale
		if model.has_method(&"apply_definition"):
			model.call(&"apply_definition", definition)
	if model.has_method(&"set_height"):
		model.call(&"set_height", stand_height)
	if animation_tree == null or not is_instance_valid(animation_tree):
		animation_tree = model.find_child("AnimationTree", true, false) as AnimationTree
	_anim_params.clear()


func _update_sprint(input_strength: float) -> void:
	var held := input_enabled and Input.is_action_pressed(&"sprint")
	if input_strength < 0.2 or is_aiming or is_crouching:
		_sprint_latched = false
	is_sprinting = (held or _sprint_latched) and input_strength >= 0.2 and not is_aiming and not is_crouching
	if is_sprinting:
		walk_mode = false


func _target_speed() -> float:
	if is_crouching:
		return crouch_speed
	if is_aiming:
		return aim_speed
	if is_sprinting:
		return sprint_speed
	return walk_speed if walk_mode else run_speed


func _update_facing(wish: Vector3, delta: float) -> void:
	var target_yaw := model_root.rotation.y
	if is_aiming:
		target_yaw = camera_rig.get_yaw()
	else:
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		if flat.length() > 0.3 and wish.length() > 0.05:
			target_yaw = atan2(-flat.x, -flat.z)
	model_root.rotation.y = lerp_angle(model_root.rotation.y, target_yaw, 1.0 - exp(-turn_sharpness * delta))


func _update_state() -> void:
	var next: StringName
	if not is_on_floor():
		next = &"jump" if velocity.y > 0.0 else &"fall"
	elif get_horizontal_speed() < 0.15:
		next = &"crouch_idle" if is_crouching else &"idle"
	elif is_crouching:
		next = &"crouch_move"
	elif is_sprinting:
		next = &"sprint"
	elif walk_mode or get_horizontal_speed() <= walk_speed + 0.2:
		next = &"walk"
	else:
		next = &"run"
	if next != state:
		state = next
		locomotion_state_changed.emit(state)


# --- Crouch -----------------------------------------------------------------

func _toggle_crouch() -> void:
	if is_crouching:
		if _can_stand():
			is_crouching = false
	elif is_on_floor():
		is_crouching = true
		_sprint_latched = false


func _update_crouch_shape(delta: float) -> void:
	var goal := crouch_height if is_crouching else stand_height
	if absf(_current_height - goal) < 0.002:
		_current_height = goal
		return
	_current_height = lerpf(_current_height, goal, 1.0 - exp(-crouch_sharpness * delta))
	_set_capsule_height(_current_height)


func _set_capsule_height(h: float) -> void:
	var capsule := collision.shape as CapsuleShape3D
	capsule.height = maxf(h, capsule.radius * 2.0)
	collision.position.y = h * 0.5
	if model and model.has_method(&"set_crouch_amount"):
		model.call(&"set_crouch_amount", inverse_lerp(stand_height, crouch_height, h))


func _can_stand() -> bool:
	if not is_crouching:
		return true
	var probe := CapsuleShape3D.new()
	probe.radius = capsule_radius * 0.9
	probe.height = stand_height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (stand_height * 0.5 + 0.02))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


# --- Vault / mantle ---------------------------------------------------------

func _try_vault(wish: Vector3) -> bool:
	var forward := wish.normalized() if wish.length() > 0.1 else get_facing()
	forward.y = 0.0
	if forward.length() < 0.1:
		return false
	forward = forward.normalized()
	var space := get_world_3d().direct_space_state
	var origin := global_position
	var radius := capsule_radius
	var reach := radius + vault_reach + get_horizontal_speed() * vault_reach_per_speed

	var low := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * (vault_min_height * 0.5 + 0.1),
			origin + Vector3.UP * (vault_min_height * 0.5 + 0.1) + forward * reach, collision_mask, [get_rid()])
	var wall := space.intersect_ray(low)
	if wall.is_empty() or wall.normal.y > 0.5:
		return false

	var probe_xz: Vector3 = wall.position + forward * 0.3
	var down := PhysicsRayQueryParameters3D.create(
			Vector3(probe_xz.x, origin.y + vault_max_height + 0.3, probe_xz.z),
			Vector3(probe_xz.x, origin.y + vault_min_height - 0.05, probe_xz.z), collision_mask, [get_rid()])
	var top := space.intersect_ray(down)
	if top.is_empty() or top.normal.y < 0.7:
		return false
	var ledge_height: float = top.position.y - origin.y
	if ledge_height < vault_min_height or ledge_height > vault_max_height:
		return false

	var landing: Vector3 = top.position + forward * (radius + 0.05)
	var stand_clear := _clearance_free(space, landing, stand_height, radius)
	var crouch_clear := stand_clear or _clearance_free(space, landing, crouch_height, radius)
	if not crouch_clear:
		return false
	_vault_crouched = not stand_clear
	var headroom := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 0.5,
			Vector3(origin.x, top.position.y + crouch_height, origin.z), collision_mask, [get_rid()])
	if not space.intersect_ray(headroom).is_empty():
		return false

	var approach := Vector3(wall.position.x, origin.y, wall.position.z) - forward * (radius + 0.03)
	if (approach - origin).dot(forward) < 0.0:
		approach = origin
	var rise := Vector3(approach.x, top.position.y + 0.05, approach.z)
	_vault_path = PackedVector3Array([approach, rise, landing + Vector3.UP * 0.02])
	_vault_index = 0
	is_vaulting = true
	is_sprinting = false
	is_aiming = false
	_sprint_latched = false
	velocity = Vector3.ZERO
	model_root.rotation.y = atan2(-forward.x, -forward.z)
	state = &"mantle" if ledge_height > 1.0 else &"vault"
	locomotion_state_changed.emit(state)
	vaulted.emit(ledge_height)
	return true


func _clearance_free(space: PhysicsDirectSpaceState3D, at: Vector3, height: float, radius: float) -> bool:
	var body := CapsuleShape3D.new()
	body.radius = radius * 0.9
	body.height = height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (height * 0.5 + 0.05))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return space.intersect_shape(query, 1).is_empty()


func _step_vault(delta: float) -> void:
	var goal := _vault_path[_vault_index]
	var speed := vault_speed * (0.8 if _vault_index == 1 else 1.0)
	global_position = global_position.move_toward(goal, speed * delta)
	if global_position.distance_to(goal) < 0.01:
		_vault_index += 1
		if _vault_index >= _vault_path.size():
			is_vaulting = false
			is_crouching = _vault_crouched
			var exit_dir := get_facing()
			velocity = exit_dir * run_speed * 0.6
			_was_on_floor = true
			_update_state()


# --- AnimationTree hook -----------------------------------------------------

func _update_animation() -> void:
	if not is_instance_valid(animation_tree):
		return
	var horizontal := get_horizontal_speed()
	var blend := 0.0
	if horizontal > 0.05:
		blend = remap(horizontal, 0.0, sprint_speed, 0.0, 1.0)
	_set_anim(anim_param_speed, clampf(blend, 0.0, 1.0))
	_set_anim(anim_param_grounded, is_on_floor() or is_vaulting)
	_set_anim(anim_param_airborne, not is_on_floor() and not is_vaulting)
	_set_anim(anim_param_crouch, is_crouching)
	_set_anim(anim_param_aim, is_aiming)
	_set_anim(anim_param_vault, is_vaulting)


func _set_anim(param: StringName, value: Variant) -> void:
	if param == &"":
		return
	if not _anim_params.has(param):
		_anim_params[param] = animation_tree.get(param) != null
	if _anim_params[param]:
		animation_tree.set(param, value)
