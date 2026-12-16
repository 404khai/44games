## Character-agnostic third-person runner controller with the parkour movement system.
##
## Locomotion (walk / run / sprint / crouch / slide), stamina, jump with coyote time and buffering,
## one-button traversal (hurdle, speed vault, crate vault, window dive, mantle), ledges (grab, hang,
## shimmy, pull-up, drop, vault-up), climbing (walls, pipes, ladders), wall slides and wall jumps,
## thruster bursts, and the AnimationTree hook. Character data comes from a CharacterDefinition;
## every number comes from a MovementTuning. Visuals are swapped in under ModelRoot.
##
## Signals are additive over the original contract: `action_triggered`, `locomotion_state_changed`,
## `vaulted` and `landed` are unchanged, and the traversal adds `traversal_started` /
## `traversal_finished` / `ledge_grabbed` / `thruster_fired` / `slid` / `wall_jumped`.
class_name ThirdPersonCharacter
extends CharacterBody3D

signal action_triggered(action: StringName)
signal locomotion_state_changed(state: StringName)
signal vaulted(height: float)
signal landed(fall_speed: float)
signal traversal_started(move: StringName)
signal traversal_finished(move: StringName, exit_speed: float)
signal ledge_grabbed(height: float)
signal thruster_fired(tier: int, charges_left: int)
signal sprint_changed(active: bool, stamina: float)
signal stamina_changed(stamina: float, maximum: float)
signal slid(speed: float)
signal wall_jumped(count: int)
signal hard_landing(speed: float)
signal climbed(kind: StringName)

const COMBAT_ACTIONS: Array[StringName] = [&"fire", &"reload", &"melee", &"weapon_swap", &"heal",
		&"interact"]
const PLACEHOLDER_SCENE := preload("res://scenes/player/placeholder_model.tscn")
const DEFAULT_TUNING := preload("res://movement/default_tuning.tres")

@export var definition: CharacterDefinition
## Every number below is seeded from this resource at spawn; see docs/movement-tuning.md.
@export var tuning: MovementTuning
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
@export_group("Aim offset")
## While aiming, the chest leads the camera and the body blades until the weapon's own sights point
## where the camera looks — otherwise a level aim clip walks the sights out of the screen the moment
## the player looks up or down. This is the rate both corrections chase with.
@export var aim_offset_sharpness := 9.0
## Largest blade the body will take to line a weapon up, in degrees.
@export var aim_blade_max := 60.0
## Fraction of the yaw error the blade takes per second, as a rate: the blade is an integrator on the
## measured error, because a torso that leans (the pitch offset) swings the bore's azimuth with it and
## a feed-forward that assumed a fixed stance angle would chase its own tail at the extremes.
@export var aim_blade_sharpness := 30.0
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
@export var anim_param_slide: StringName = &"parameters/conditions/sliding"
@export var anim_param_hang: StringName = &"parameters/conditions/hanging"
@export var anim_param_climb: StringName = &"parameters/conditions/climbing"
@export var anim_param_burst: StringName = &"parameters/conditions/bursting"

var input_enabled := true
var walk_mode := false
var is_sprinting := false
var is_crouching := false
var is_aiming := false
var is_vaulting := false
var is_sliding := false
var is_wall_sliding := false
var state: StringName = &"idle"
var model: Node3D
var parkour: ParkourTraversal

## Stamina meter in points. Sprinting drains it; it recovers after a delay.
var stamina := 100.0
var stamina_max := 100.0
## Thruster tier, set by the CharacterDefinition (STANDARD / HEAVY / LIGHT).
var thruster_tier: MovementTuning.ThrusterTier = MovementTuning.ThrusterTier.STANDARD
var thruster_charges := 1
## Seconds left on the exhaust plume; drives the VFX call-through.
var thruster_exhaust := 0.0
## Last landing speed, for combat fall damage (a burst landing below the threshold is safe).
var last_landing_speed := 0.0
var last_landing_safe := true
## Speed a traversal handed back to locomotion (0 when it was aborted).
var last_exit_speed := 0.0

var _aim_blade := 0.0
var _aim_stance := 0.0
var _aim_offset: AimOffset
var _sprint_latched := false
var _coyote := 0.0
var _jump_buffer := 0.0
var _current_height := 1.85
var _was_on_floor := true
var _anim_params: Dictionary = {}
var _forward_wish := Vector3.ZERO
var _wish_strength := 0.0
var _exhausted := false
var _stamina_idle := 0.0
var _sprint_ramp := 0.0
var _slide_time := 0.0
var _slide_dir := Vector3.ZERO
var _wall_normal := Vector3.ZERO
var _wall_lockout := 0.0
var _wall_jump_count := 0
var _air_burst_used := false
var _thruster_recharge := 0.0
var _burst_grace := 0.0
var _apex_armed := false
## Seconds genuinely off the ground. A ledge is only caught after this, so the frame a teleport or a
## slope drops the floor flag cannot turn a standing runner into a hanging one.
var _air_time := 0.0
## Speed the runner had a moment ago. A vault press against a wall still knows how fast you arrived,
## so a sprint into a crate stays a speed vault even though the wall has already stopped you.
var _momentum := 0.0
var _safe_land_window := 0.0
var _ledge_cooldown := 0.0
var _parkour_capsule := 0.0
var _last_vault_height := 0.0
var _probe: ObstacleProbe
var _fall_speed := 0.0
## Downward speed captured before the move, because move_and_slide zeroes it on contact.
var _pending_fall := 0.0
var _climb_cooldown := 0.0
## Set when a move is cancelled back into a jump, so the same obstacle cannot swallow the press.
var _traverse_cooldown := 0.0

@onready var collision: CollisionShape3D = $CollisionShape3D
@onready var model_root: Node3D = $ModelRoot
@onready var camera_rig: ShoulderCamera = $CameraRig


func _ready() -> void:
	_ensure_tuning()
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
	parkour = ParkourTraversal.new(self, tuning)
	_connect_parkour()
	stamina = stamina_max


## Duplicate the tuning so each runner owns its numbers, then mirror the gait caps onto the plain
## exports the rest of the codebase (HUD, tests, gameplay systems) already reads.
func _ensure_tuning() -> void:
	var source: MovementTuning = tuning
	if source == null and definition and definition.tuning:
		source = definition.tuning
	if source == null:
		source = DEFAULT_TUNING
	tuning = source.duplicate()
	_apply_tuning()


func _apply_tuning() -> void:
	walk_speed = tuning.walk_speed
	run_speed = tuning.run_speed
	sprint_speed = tuning.sprint_speed
	crouch_speed = tuning.crouch_speed
	aim_speed = tuning.aim_speed
	jump_velocity = tuning.jump_velocity
	capsule_radius = tuning.capsule_radius
	stand_height = tuning.stand_height
	crouch_height = tuning.crouch_height
	ground_acceleration = tuning.accel_run
	ground_deceleration = tuning.decel_walk
	air_acceleration = tuning.accel_air
	turn_sharpness = tuning.turn_ground
	fall_gravity_scale = tuning.fall_gravity_scale
	coyote_time = tuning.coyote_time
	jump_buffer_time = tuning.jump_buffer_time
	terminal_velocity = tuning.terminal_velocity
	vault_min_height = tuning.traverse_min_height
	vault_max_height = tuning.mantle_max_height
	vault_reach = tuning.vault_reach
	vault_reach_per_speed = tuning.vault_reach_per_speed
	vault_speed = tuning.speed_vault_speed
	stamina_max = tuning.stamina_max
	thruster_charges = tuning.thruster_charges
	if is_instance_valid(camera_rig):
		camera_rig.aim_fov = tuning.fov_aim
		camera_rig.tuning = tuning
	if parkour:
		parkour.tuning = tuning
		parkour.radius = capsule_radius


func _connect_parkour() -> void:
	parkour.move_started.connect(_on_move_started)
	parkour.move_finished.connect(_on_move_finished)
	parkour.capsule_requested.connect(_on_capsule_requested)
	parkour.stamina_spent.connect(func(amount: float) -> void: _spend_stamina(amount))
	parkour.refused_move.connect(func(_m: StringName, _r: StringName) -> void: pass)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event.is_action_pressed(&"walk_toggle"):
		walk_mode = not walk_mode
	elif event.is_action_pressed(&"crouch"):
		_on_crouch_pressed()
	elif event.is_action_pressed(&"sprint") and event is InputEventJoypadButton:
		_sprint_latched = true
	elif event.is_action_pressed(&"jump"):
		_jump_buffer = tuning.jump_buffer_time
		_try_consume_jump_immediately()
	elif event.is_action_released(&"jump"):
		if velocity.y > 0.0 and not is_on_floor() and not parkour.busy():
			velocity.y *= tuning.jump_cut
	for action in COMBAT_ACTIONS:
		if event.is_action_pressed(action):
			action_triggered.emit(action)


## Reacts inside the input event so a traversal press is never a frame late.
func _try_consume_jump_immediately() -> void:
	if parkour == null or not parkour.busy():
		return
	var stick := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var wish := camera_rig.get_yaw_basis() * Vector3(stick.x, 0.0, stick.y)
	if parkour.jump(wish):
		_jump_buffer = 0.0


func _physics_process(delta: float) -> void:
	delta = minf(delta, 0.05)
	var move_input := Vector2.ZERO
	if input_enabled:
		move_input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var wish := camera_rig.get_yaw_basis() * Vector3(move_input.x, 0.0, move_input.y)
	_forward_wish = wish
	_wish_strength = minf(move_input.length(), 1.0)
	_simulate(delta, wish, Vector2(move_input.x, move_input.y))
	_post_frame(delta)


func _simulate(delta: float, wish: Vector3, stick: Vector2) -> void:
	var strength := minf(stick.length(), 1.0)
	is_aiming = input_enabled and Input.is_action_pressed(&"aim")
	_momentum = maxf(get_horizontal_speed(), _momentum - delta * 3.5)
	_tick_timers(delta)
	_update_sprint(delta, strength)
	_update_crouch_shape(delta)
	_update_thruster_meter(delta)

	if parkour.busy():
		is_sliding = false
		is_vaulting = parkour.state == ParkourTraversal.State.TRANSIT
		if parkour.hanging():
			parkour.shimmy(stick.x)
		if parkour.step(delta, Vector3(stick.x, 0.0, stick.y), 0.0):
			if parkour.climbing() and stamina <= 0.0:
				parkour.abort()
			return
		is_vaulting = false

	_consume_jump(wish, strength)
	if parkour.busy():
		is_vaulting = parkour.state == ParkourTraversal.State.TRANSIT
		return

	if _try_climb(wish, strength):
		return
	if is_on_floor():
		_ground_frame(delta, wish, strength, stick)
	else:
		if _try_ledge(wish, strength):
			return
		_update_wall_slide(delta, wish, strength)
		_air_frame(delta, wish, strength, stick)


# --- Timers and meters -----------------------------------------------------------------------

func _tick_timers(delta: float) -> void:
	_coyote = tuning.coyote_time if is_on_floor() else maxf(_coyote - delta, 0.0)
	_air_time = 0.0 if is_on_floor() else _air_time + delta
	if parkour:
		parkour.stamina_share = stamina / maxf(stamina_max, 1.0)
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_wall_lockout = maxf(_wall_lockout - delta, 0.0)
	_burst_grace = maxf(_burst_grace - delta, 0.0)
	_safe_land_window = maxf(_safe_land_window - delta, 0.0)
	_ledge_cooldown = maxf(_ledge_cooldown - delta, 0.0)
	_climb_cooldown = maxf(_climb_cooldown - delta, 0.0)
	_traverse_cooldown = maxf(_traverse_cooldown - delta, 0.0)
	thruster_exhaust = maxf(thruster_exhaust - delta, 0.0)
	if is_on_floor():
		_wall_jump_count = 0
		_air_burst_used = false


func _update_sprint(delta: float, strength: float) -> void:
	var held := input_enabled and Input.is_action_pressed(&"sprint")
	if strength < 0.2 or is_aiming or is_crouching or is_sliding:
		_sprint_latched = false
	var wanted: bool = (held or _sprint_latched) and strength >= 0.2 and not is_aiming \
			and not is_crouching and not _exhausted and stamina > 0.5
	if wanted and not is_sprinting and stamina < tuning.sprint_floor:
		wanted = false
	if wanted != is_sprinting:
		is_sprinting = wanted
		_sprint_ramp = _sprint_ramp if wanted else 0.0
		sprint_changed.emit(is_sprinting, stamina)
	if is_sprinting:
		walk_mode = false
		_sprint_ramp = minf(_sprint_ramp + delta / maxf(tuning.sprint_ramp_time, 0.01), 1.0)
		_spend_stamina(tuning.sprint_drain * delta
				* clampf(get_horizontal_speed() / maxf(run_speed, 0.1), 0.0, 1.2))
	else:
		_sprint_ramp = 0.0
		_stamina_idle += delta
		if _stamina_idle > tuning.regen_delay:
			_regen_stamina(tuning.stamina_regen * delta)


func _spend_stamina(amount: float) -> void:
	if amount <= 0.0:
		return
	_stamina_idle = 0.0
	var before := stamina
	stamina = maxf(stamina - amount, 0.0)
	if stamina <= 0.0 and before > 0.0:
		_exhausted = true
		is_sprinting = false
		sprint_changed.emit(false, stamina)
	if absf(before - stamina) > 0.01:
		stamina_changed.emit(stamina, stamina_max)


func _regen_stamina(amount: float) -> void:
	var before := stamina
	stamina = minf(stamina + amount, stamina_max)
	if _exhausted and stamina >= tuning.sprint_unlock:
		_exhausted = false
	if absf(before - stamina) > 0.01:
		stamina_changed.emit(stamina, stamina_max)


func _update_thruster_meter(delta: float) -> void:
	if thruster_charges >= tuning.thruster_charges:
		_thruster_recharge = 0.0
		return
	if is_on_floor():
		_thruster_recharge += delta
		if _thruster_recharge >= tuning.thruster_recharge * tuning.tier_scale(thruster_tier).z:
			thruster_charges += 1
			_thruster_recharge = 0.0


# --- Jump and traversal presses ---------------------------------------------------------------

## The one-button rule. What a press means, in order:
##   1. a hang or a climb is active -> pulled up / pushed off
##   2. the probe finds a traversal move worth taking -> take it
##   3. on the ground or in coyote -> jump
##   4. against a wall in the air -> wall jump
##   5. airborne with a charge -> thruster burst
func _consume_jump(wish: Vector3, strength: float) -> void:
	if _jump_buffer <= 0.0:
		return
	if parkour.busy():
		return
	if _want_traversal(wish, strength):
		_jump_buffer = 0.0
		return
	if _coyote > 0.0 and _can_stand():
		is_crouching = false
		_end_slide()
		velocity.y = jump_velocity
		_apex_armed = true
		_coyote = 0.0
		_jump_buffer = 0.0
		_emit_action_state()
		return
	if not is_on_floor() and _wall_lockout <= 0.0 and _wall_normal != Vector3.ZERO \
			and _wall_jump_count < tuning.wall_jump_max_count:
		if _wall_jump():
			_jump_buffer = 0.0
			return
	if not is_on_floor() and _can_burst():
		_burst()
		_jump_buffer = 0.0


## Is there a traversal move in front, and does the player clearly want it?
func _want_traversal(wish: Vector3, strength: float) -> bool:
	if is_aiming or parkour.busy() or _traverse_cooldown > 0.0:
		return false
	# The player must be asking to go forward: stick pressed into it, or real momentum into it.
	# A standing jump next to a crate stays a jump.
	if strength < 0.35 and _momentum < 1.0:
		return false
	var forward := _traverse_direction(wish, strength)
	if forward.length() < 0.1:
		return false
	var dir_flat := Vector3(forward.x, 0.0, forward.z).normalized()
	var approach := maxf(_momentum, get_horizontal_speed())
	_probe = ObstacleProbe.probe(get_world_3d().direct_space_state, global_position, dir_flat,
			capsule_radius, collision_mask, [get_rid()], tuning, approach, crouch_height)
	if not _probe.is_move():
		return false
	return parkour.start_from_probe(_probe, dir_flat, approach)


func _traverse_direction(wish: Vector3, strength: float) -> Vector3:
	if strength > 0.2 and wish.length() > 0.1:
		return wish
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() > 0.5:
		return flat.normalized()
	return get_facing()


# --- Ground and air ----------------------------------------------------------------------------

func _ground_frame(delta: float, wish: Vector3, strength: float, stick: Vector2) -> void:
	if is_sliding:
		_step_slide(delta, stick)
		return
	var target := _ground_target(wish, strength)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	_pending_fall = -velocity.y
	var rate := _ground_rate(target, horizontal)
	if is_sprinting and horizontal.length() > run_speed:
		# Hard pivots bleed the sprint's top end instead of snapping the heading.
		var angle := horizontal.angle_to(target) if target.length() > 0.1 else 0.0
		if angle > PI * 0.55:
			var excess := horizontal.length() - run_speed
			horizontal = horizontal.normalized() * (run_speed + excess
					* (1.0 - tuning.turn_speed_loss))
	horizontal = horizontal.move_toward(target, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	move_and_slide()
	_after_move()
	if _jump_buffer > 0.0:
		_consume_jump(wish, strength)


func _air_frame(delta: float, wish: Vector3, strength: float, _stick: Vector2) -> void:
	var target := wish.normalized() * _target_speed() * strength if strength > 0.1 else Vector3.ZERO
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var rate := tuning.accel_air if target.length() > horizontal.length() else tuning.decel_air
	horizontal = horizontal.move_toward(target, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_wall_sliding:
		_apply_gravity(delta)
	_pending_fall = -velocity.y
	move_and_slide()
	_after_move()
	if _jump_buffer > 0.0:
		_consume_jump(wish, strength)


func _apply_gravity(delta: float) -> void:
	var g := get_gravity()
	if velocity.y < 0.0:
		g *= tuning.fall_gravity_scale
	elif _apex_armed and absf(velocity.y) < tuning.apex_threshold:
		g *= tuning.apex_float_scale
	if _burst_grace > 0.0:
		g *= tuning.thruster_coast_gravity
	if thruster_exhaust > 0.0:
		g *= tuning.thruster_burn_gravity
	velocity += g * delta
	velocity.y = maxf(velocity.y, -terminal_velocity)
	if velocity.y < -tuning.apex_threshold * 2.0:
		_apex_armed = false


func _ground_target(wish: Vector3, strength: float) -> Vector3:
	var speed := _target_speed() * strength
	var dir := wish.normalized() if wish.length() > 0.001 else Vector3.ZERO
	if dir.length() < 0.01:
		return Vector3.ZERO
	# Strafe and backpedal penalties, measured against the body's facing.
	var facing := get_facing()
	facing.y = 0.0
	facing = facing.normalized() if facing.length() > 0.01 else Vector3.FORWARD
	var along := dir.dot(facing)
	if along < -0.4:
		speed *= tuning.backpedal_factor
	elif absf(along) < 0.7:
		speed *= tuning.strafe_factor
	return dir * speed


func _ground_rate(target: Vector3, horizontal: Vector3) -> float:
	if _wish_strength < 0.1:
		return tuning.decel_release
	if is_crouching:
		return tuning.accel_crouch if target.length() > horizontal.length() else tuning.decel_crouch
	if is_aiming:
		return tuning.accel_aim if target.length() > horizontal.length() else tuning.decel_aim
	if is_sprinting:
		return tuning.accel_sprint if target.length() > horizontal.length() else tuning.decel_sprint
	if walk_mode:
		return tuning.accel_walk if target.length() > horizontal.length() else tuning.decel_walk
	return tuning.accel_run if target.length() > horizontal.length() else tuning.decel_run


func _target_speed() -> float:
	var speed := _gait_speed()
	if _exhausted:
		speed *= 1.0 - tuning.exhaustion_penalty
	return speed


func _gait_speed() -> float:
	if is_crouching or is_sliding:
		return crouch_speed
	if is_aiming:
		return aim_speed
	if is_sprinting:
		var ramp := lerpf(run_speed, sprint_speed, clampf(_sprint_ramp, 0.0, 1.0))
		return ramp
	return walk_speed if walk_mode else run_speed


# --- Slide ---------------------------------------------------------------------------------

func _on_crouch_pressed() -> void:
	if parkour.busy():
		if parkour.hanging():
			parkour.drop()
		return
	if is_sliding:
		_end_slide()
		if _can_stand():
			is_crouching = false
		return
	if is_crouching:
		if _can_stand():
			is_crouching = false
		return
	if not is_on_floor():
		return
	if get_horizontal_speed() >= tuning.slide_min_speed and _can_stand():
		_start_slide()
		return
	is_crouching = true
	_sprint_latched = false


func _start_slide() -> void:
	is_sliding = true
	is_crouching = true
	is_sprinting = false
	_sprint_latched = false
	_slide_time = 0.0
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	_slide_dir = flat.normalized() if flat.length() > 0.1 else get_facing()
	_slide_dir.y = 0.0
	velocity += _slide_dir * tuning.slide_boost
	slid.emit(get_horizontal_speed())
	_emit_action_state()


func _end_slide() -> void:
	if not is_sliding:
		return
	is_sliding = false
	_slide_time = 0.0


func _step_slide(delta: float, stick: Vector2) -> void:
	_slide_time += delta
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var slope := _ground_slope_vector()
	# Keep momentum: only friction and the slope change the speed while sliding.
	var speed := flat.length()
	var downhill := slope.dot(_slide_dir)
	if downhill > sin(tuning.slide_min_slope):
		speed += tuning.slide_slope_gain * downhill * delta
	speed = maxf(speed - tuning.slide_friction * delta, 0.0)
	# Steering: the stick can aim the slide, but only gently.
	var steer := tuning.slide_steer * tuning.turn_ground
	if stick.length() > 0.2:
		var aim := camera_rig.get_yaw_basis() * Vector3(stick.x, 0.0, stick.y)
		_slide_dir = _slide_dir.slerp(aim.normalized(), clampf(steer * delta, 0.0, 1.0))
		_slide_dir.y = 0.0
		_slide_dir = _slide_dir.normalized()
	velocity.x = _slide_dir.x * speed
	velocity.z = _slide_dir.z * speed
	velocity.y = minf(velocity.y, 0.0)
	_pending_fall = -velocity.y
	move_and_slide()
	_after_move()
	if speed < tuning.slide_crouch_handoff or _slide_time > tuning.slide_max_time \
			or not is_on_floor():
		_end_slide()
		if not _can_stand():
			is_crouching = true


## The ground under the feet as a downhill vector (magnitude = sin of the slope).
func _ground_slope_vector() -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			global_position + Vector3.UP * 0.6, global_position + Vector3.DOWN * 0.6,
			collision_mask, [get_rid()]))
	if hit.is_empty():
		return Vector3.ZERO
	var n: Vector3 = hit.normal
	if n.y < cos(deg_to_rad(floor_max_angle)):
		return Vector3.ZERO
	var downhill := Vector3(n.x, 0.0, n.z)
	return downhill


# --- Ledges, climbing, walls ------------------------------------------------------------------

func _try_ledge(wish: Vector3, strength: float) -> bool:
	# Only a genuine fall catches a ledge: not the frame a teleport or a slope leaves the floor, and
	# not while the coyote window still counts you as grounded.
	if _ledge_cooldown > 0.0 or _air_time < 0.1 or velocity.y > 1.2:
		return false
	var forward := wish if strength > 0.2 else Vector3(velocity.x, 0.0, velocity.z)
	if forward.length() < 0.4:
		forward = get_facing()
	var ledge := LedgeProbe.find(get_world_3d().direct_space_state, global_position, forward,
			capsule_radius, collision_mask, [get_rid()], tuning, get_horizontal_speed())
	if not ledge.found:
		return false
	if not parkour.try_grab(ledge):
		return false
	_ledge_cooldown = tuning.ledge_cooldown
	return true


func _try_climb(wish: Vector3, strength: float) -> bool:
	if _climb_cooldown > 0.0 or strength < 0.4 or velocity.y > 1.5:
		return false
	var dir := wish.normalized()
	var chest := global_position + Vector3.UP * (stand_height * 0.45)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			chest, chest + dir * (capsule_radius + 0.35), collision_mask, [get_rid()]))
	if hit.is_empty():
		# A ladder accepts a longer reach than a wall: you get on it from a step away.
		hit = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
				chest, chest + dir * (capsule_radius + 0.35 + tuning.ladder_grab_reach),
				collision_mask, [get_rid()]))
	if hit.is_empty() or absf(hit.normal.y) > 0.5:
		return false
	var area := _climb_area_at(hit.position)
	if area == null:
		return false
	if area.kind != ClimbSurface.Kind.LADDER and get_horizontal_speed() < 0.8:
		return false
	if not parkour.try_climb(area, hit.normal, hit.position):
		return false
	climbed.emit(area.kind_name())
	return true


func _climb_area_at(point: Vector3) -> ClimbSurface:
	var sphere := SphereShape3D.new()
	sphere.radius = 0.4
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, point)
	query.collision_mask = ClimbSurface.CLIMB_LAYER
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var best: ClimbSurface = null
	var best_d := INF
	for result in get_world_3d().direct_space_state.intersect_shape(query, 8):
		var area := result.collider as ClimbSurface
		if area == null:
			continue
		var d := area.global_position.distance_to(point)
		if d < best_d:
			best_d = d
			best = area
	return best


func _update_wall_slide(delta: float, wish: Vector3, strength: float) -> void:
	is_wall_sliding = false
	if velocity.y > -tuning.wall_slide_min_fall:
		return
	var forward := wish if strength > 0.2 else Vector3(velocity.x, 0.0, velocity.z)
	if forward.length() < 0.1:
		return
	var dir := forward.normalized()
	var chest := global_position + Vector3.UP * (stand_height * 0.45)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			chest, chest + dir * (capsule_radius + tuning.wall_probe_reach), collision_mask,
			[get_rid()]))
	if hit.is_empty() or absf(hit.normal.y) > 0.5:
		_wall_normal = Vector3.ZERO
		return
	_wall_normal = hit.normal
	is_wall_sliding = true
	velocity.y = -tuning.wall_slide_speed


func _wall_jump() -> bool:
	if _wall_normal == Vector3.ZERO:
		return false
	var n := _wall_normal
	n.y = 0.0
	n = n.normalized()
	velocity = n * tuning.wall_jump_push + Vector3.UP * tuning.wall_jump_up
	_wall_jump_count += 1
	_wall_lockout = tuning.wall_jump_lockout
	_wall_normal = Vector3.ZERO
	wall_jumped.emit(_wall_jump_count)
	return true


# --- Thruster ----------------------------------------------------------------------------------

func _can_burst() -> bool:
	if _air_burst_used or thruster_charges <= 0 or is_on_floor():
		return false
	if parkour.busy():
		return false
	return true


## A short upward flight burst: one charge, one use per airtime, stronger out of a sprint jump.
func _burst() -> void:
	var scale := tuning.tier_scale(thruster_tier)
	var from_sprint := is_sprinting or get_horizontal_speed() > run_speed * 0.92
	var up: float = tuning.thruster_up * scale.x
	if from_sprint:
		up *= tuning.thruster_sprint_multiplier
	velocity.y = maxf(velocity.y, 0.0) + up
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var dir := flat.normalized() if flat.length() > 0.1 else get_facing()
	velocity += dir * (tuning.thruster_forward_push * scale.y)
	thruster_charges -= 1
	_air_burst_used = true
	thruster_exhaust = tuning.thruster_exhaust_time * scale.w
	_burst_grace = tuning.thruster_coast_time
	_safe_land_window = tuning.safe_land_window
	thruster_fired.emit(int(thruster_tier), thruster_charges)
	camera_rig.fov_kick(tuning.fov_burst_kick)
	_emit_action_state()


## Discharge the exhaust timer by hand (called by gameplay when a burst is forced, e.g. a script).
func spark_thruster() -> void:
	thruster_exhaust = tuning.thruster_exhaust_time


# --- Post-move bookkeeping -----------------------------------------------------------------

func _after_move() -> void:
	var fall_speed := _pending_fall
	if is_on_floor() and not _was_on_floor:
		_land(fall_speed)
	_was_on_floor = is_on_floor()


func _land(fall_speed: float) -> void:
	_apex_armed = false
	last_landing_speed = fall_speed
	last_landing_safe = _safe_land_window > 0.0 or fall_speed < tuning.fall_damage_speed
	landed.emit(fall_speed)
	if fall_speed > tuning.hard_landing_speed:
		hard_landing.emit(fall_speed)
		camera_rig.impact(clampf(fall_speed / terminal_velocity, 0.15, 1.0))
	if not last_landing_safe:
		_safe_land_window = 0.0


func _post_frame(delta: float) -> void:
	_update_aim_offset(delta)
	_update_facing(delta)
	_update_state()
	camera_rig.aiming = is_aiming
	camera_rig.sprinting = is_sprinting
	camera_rig.crouch_drop = (stand_height - _current_height)
	camera_rig.gait_speed = get_horizontal_speed()
	camera_rig.airborne = not is_on_floor()
	_update_animation()


func _update_facing(delta: float) -> void:
	var target_yaw := model_root.rotation.y
	if is_aiming:
		target_yaw = camera_rig.get_yaw() + _aim_blade
	elif is_sliding:
		target_yaw = atan2(-_slide_dir.x, -_slide_dir.z)
	elif parkour.busy():
		var dir := parkour.forward()
		if dir.length() > 0.1:
			target_yaw = atan2(-dir.x, -dir.z)
	else:
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		if flat.length() > 0.3 and _forward_wish.length() > 0.05:
			target_yaw = atan2(-flat.x, -flat.z)
	var sharpness := tuning.turn_ground
	if is_aiming:
		sharpness = tuning.turn_aim
	elif not is_on_floor():
		sharpness = tuning.turn_air
	elif is_sprinting:
		sharpness = tuning.turn_sprint
	model_root.rotation.y = lerp_angle(model_root.rotation.y, target_yaw,
			1.0 - exp(-sharpness * delta))


## Line the weapon up with the view. The sights report where they point; the body takes the yaw
## into its facing (a bladed stance) and the torso takes the pitch (an aim offset), so the sight
## picture closes on the centre of the screen instead of drifting out of it.
##
## Two things make this converge rather than creep. The blade is *fed forward*: an aim clip holds the
## weapon at its own angle to the body — 32 degrees of blade for the rifle — so the body has to stand
## that far off the gaze before the sights are anywhere near the middle, and integrating toward that
## from zero took a second. Cancelling the stance directly leaves only the body's own turn rate in the
## loop. And the pitch is handed over as the measured residual for the torso offset to *integrate*,
## because a degree of torso rotation is only `cos(blade)` of a degree of bore elevation and a lookup
## that assumed one for one overshoots: the offset accumulates the residual at half per frame instead.
func _update_aim_offset(delta: float) -> void:
	var sights := camera_rig.sights
	var sighting := is_aiming and sights != null and sights.valid()
	if not sighting:
		_aim_blade = lerp_angle(_aim_blade, 0.0, 1.0 - exp(-aim_offset_sharpness * delta))
		if _aim_offset:
			_aim_offset.weight = 0.0
			_aim_offset.pitch = 0.0
		return
	var look := -camera_rig.camera.global_basis.z
	var axis := sights.axis()
	if look.length() < 0.001 or axis.length() < 0.001:
		return
	var look_pitch := asin(clampf(look.y, -1.0, 1.0))
	## The clip holds the weapon at its own angle to the body, so the body has to stand that far off
	## the gaze before the bore is on it at all: cancel the stance directly and leave the yaw error
	## alone as a trim, rather than integrating a 32 degree offset from zero at 9 degrees a second.
	## The stance is smoothed before it is used: during the blend into the aim clip it swings 12
	## degrees, and feeding that straight into the blade swings the body past the target before
	## the clip has finished arriving.
	## Measured against the facing the body has been *told* to take (`target_yaw` is the gaze plus
	## this blade), not the facing it has reached yet. The blade turns the body, so measuring against
	## the actual yaw folded the blade's own turn back into the stance it was there to cancel: with a
	## lagging turn rate the estimate climbed with the blade, pinned it against its clamp and rang the
	## loop at a degree and a half instead of settling. Against the commanded facing the stance is the
	## clip's own angle whatever the blade is doing, and the blade's target stops depending on it.
	var stance := wrapf(sights.yaw() - camera_rig.get_yaw() - _aim_blade, -PI, PI)
	## The per-frame step is capped at half. `sharpness * delta` reaches 1 on a stalled frame — a
	## shader compile, a scene load — and a full-gain step on both the stance estimate and the blade
	## hands the loop a bang it can ring on: measured as the pistol diverging at 30 degrees of gaze
	## with the blade against its clamp, on a machine running two Godot instances, where the same
	## case converges to 0.00 degrees on an idle one.
	var step := clampf(aim_blade_sharpness * delta, 0.0, 0.5)
	_aim_stance = lerp_angle(_aim_stance, stance, step)
	var err := wrapf(atan2(-look.x, -look.z) - sights.yaw(), -PI, PI)
	var goal := clampf(-_aim_stance + err * 0.15, deg_to_rad(-aim_blade_max), deg_to_rad(aim_blade_max))
	_aim_blade = lerp_angle(_aim_blade, goal, step)
	if _aim_offset:
		_aim_offset.weight = 1.0
		_aim_offset.axis = _aim_pitch_axis(look)
		_aim_offset.pitch = look_pitch - sights.pitch()


## The axis the torso pitches about: the horizontal normal of the plane the shot is fired in, so a
## degree of torso pitch is a degree of bore elevation.
##
## The alternative — pitch about the body's own right, which is what an aim offset normally does —
## cannot reach the player's boots on this rig. The aim clip holds the rifle 32 degrees across the
## body, so the body stands that far off the gaze to point it, and a pitch about the body's right
## then only buys `cos 32` of elevation per degree: the bore's reachable elevation tops out at
## `asin(cos 32)` = 58 degrees however far the chest folds, and asking for more drives the blade past
## its clamp until the stance gives up entirely (measured: 24.3 degrees of sight error at 70 degrees
## down). Pitching the aim plane instead is the lean a person makes to point a rifle at their feet.
func _aim_pitch_axis(gaze: Vector3) -> Vector3:
	var flat := Vector3(gaze.x, 0.0, gaze.z)
	if flat.length() < 0.05:
		return model_root.global_basis.x
	return flat.normalized().cross(Vector3.UP)


func _update_state() -> void:
	var next: StringName
	if parkour.busy():
		next = parkour.state_name()
	elif is_on_floor():
		if is_sliding:
			next = &"slide"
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
	elif thruster_exhaust > 0.0:
		next = &"burst"
	elif is_wall_sliding:
		next = &"wall_slide"
	else:
		next = &"jump" if velocity.y > 0.0 else &"fall"
	if next != state:
		state = next
		locomotion_state_changed.emit(state)


func _emit_action_state() -> void:
	_update_state()


## Swap the runner at runtime (character select, debug). Rebuilds the capsule and model.
func set_definition(new_definition: CharacterDefinition) -> void:
	definition = new_definition
	tuning = null
	_ensure_tuning()
	if not is_node_ready():
		return
	_apply_definition(definition)
	(collision.shape as CapsuleShape3D).radius = capsule_radius
	_current_height = crouch_height if is_crouching else stand_height
	_set_capsule_height(_current_height)
	_load_model()


## Clear every transient movement state. Respawns and tests use this so one scenario cannot leak
## into the next.
func reset_movement_state() -> void:
	if parkour and parkour.busy():
		parkour.abort()
	velocity = Vector3.ZERO
	is_sliding = false
	is_crouching = false
	is_wall_sliding = false
	is_vaulting = false
	is_sprinting = false
	_sprint_latched = false
	_sprint_ramp = 0.0
	_coyote = 0.0
	_jump_buffer = 0.0
	_wall_normal = Vector3.ZERO
	_wall_jump_count = 0
	_air_burst_used = false
	_apex_armed = false
	_burst_grace = 0.0
	_safe_land_window = 0.0
	_ledge_cooldown = 0.0
	_climb_cooldown = 0.0
	_momentum = 0.0
	_air_time = 0.0
	_traverse_cooldown = 0.0
	last_exit_speed = 0.0
	_parkour_capsule = 0.0
	_thruster_recharge = 0.0
	thruster_exhaust = 0.0
	thruster_charges = tuning.thruster_charges
	stamina = stamina_max
	_exhausted = false
	_current_height = stand_height
	_set_capsule_height(stand_height)
	_was_on_floor = false
	state = &"idle"


## How hidden the plants around the runner make them (0..1), and how loud they are being right now
## (0..1). Both are read by `EnemyPerception` through these two method names, so perception does not
## need to know that vegetation exists; a body with no such methods is simply always exposed.
func stealth_concealment() -> float:
	return Vegetation.concealment_at(global_position, is_crouching, get_horizontal_speed())


func stealth_noise() -> float:
	return Vegetation.noise_at(global_position, is_crouching, get_horizontal_speed())


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func get_stamina_ratio() -> float:
	return stamina / maxf(stamina_max, 0.001)


func get_facing() -> Vector3:
	return -model_root.global_basis.z


func is_in_traversal() -> bool:
	return parkour.busy()


func _apply_definition(d: CharacterDefinition) -> void:
	if d == null:
		return
	if d.tuning:
		tuning = d.tuning.duplicate()
		_apply_tuning()
	if d.walk_speed > 0.0:
		walk_speed = d.walk_speed
		tuning.walk_speed = d.walk_speed
	if d.run_speed > 0.0:
		run_speed = d.run_speed
		tuning.run_speed = d.run_speed
	if d.sprint_speed > 0.0:
		sprint_speed = d.sprint_speed
		tuning.sprint_speed = d.sprint_speed
	if d.crouch_speed > 0.0:
		crouch_speed = d.crouch_speed
		tuning.crouch_speed = d.crouch_speed
	if d.aim_speed > 0.0:
		aim_speed = d.aim_speed
		tuning.aim_speed = d.aim_speed
	if d.jump_velocity > 0.0:
		jump_velocity = d.jump_velocity
		tuning.jump_velocity = d.jump_velocity
	if d.capsule_radius > 0.0:
		capsule_radius = d.capsule_radius
		tuning.capsule_radius = d.capsule_radius
	if d.stand_height > 0.0:
		stand_height = d.stand_height
		tuning.stand_height = d.stand_height
	if d.crouch_height > 0.0:
		crouch_height = d.crouch_height
		tuning.crouch_height = d.crouch_height
	thruster_tier = d.thruster_tier
	if parkour:
		parkour.tuning = tuning
		parkour.radius = capsule_radius


## The sight camera sits 0.115 m behind the rear element — inside the shooter's own head, chest and
## upper arm, which at that range is the whole frame. A first-person view draws the weapon and the
## hands and nothing else of the body, so everything but the arms goes on a render layer the sight
## camera skips: the shoulder camera still draws the whole silhouette, and the character still casts
## its shadow. Without this the pistol's sight picture is the inside of his own forearm, and the
## rifle's is the back of his helmet.
const SIGHT_HIDDEN_LAYER := 2
const SIGHT_KEEP_PARTS := ["Hand_", "Finger_", "Thumb_", "Wrist_", "Forearm_", "Upper_Arm_"]


func _tag_sight_occluders() -> void:
	if model == null:
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var keep := false
		for part in SIGHT_KEEP_PARTS:
			if String(node.name).begins_with(part):
				keep = true
				break
		if not keep:
			(node as MeshInstance3D).layers = SIGHT_HIDDEN_LAYER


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
		if definition.model_scene:
			# The shipped rigs are authored facing +Z (Blender's -Y forward); the controller's forward
			# is -Z, so an unflipped rig runs backwards and holds its sidearm over the wrong shoulder.
			model.rotation_degrees.y = 180.0
		if model.has_method(&"apply_definition"):
			model.call(&"apply_definition", definition)
	_tag_sight_occluders()
	_aim_offset = AimOffset.new()
	_aim_offset.name = "AimOffset"
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton:
		skeleton.add_child(_aim_offset)
	else:
		_aim_offset = null
	if model.has_method(&"set_height"):
		model.call(&"set_height", stand_height)
	if animation_tree == null or not is_instance_valid(animation_tree):
		animation_tree = model.find_child("AnimationTree", true, false) as AnimationTree
	_anim_params.clear()


# --- Crouch capsule ---------------------------------------------------------------------------

func _update_crouch_shape(delta: float) -> void:
	var goal := crouch_height if (is_crouching or is_sliding) else stand_height
	if _parkour_capsule > 0.0:
		goal = _parkour_capsule
	if absf(_current_height - goal) < 0.002:
		_current_height = goal
		_set_capsule_height(goal)
		return
	var sharpness := crouch_sharpness if _parkour_capsule <= 0.0 else 30.0
	_current_height = lerpf(_current_height, goal, 1.0 - exp(-sharpness * delta))
	_set_capsule_height(_current_height)


func _set_capsule_height(h: float) -> void:
	var capsule := collision.shape as CapsuleShape3D
	capsule.height = maxf(h, capsule.radius * 2.0)
	collision.position.y = h * 0.5
	if model and model.has_method(&"set_crouch_amount"):
		model.call(&"set_crouch_amount", inverse_lerp(stand_height, crouch_height, h))


func _can_stand() -> bool:
	if not is_crouching and not is_sliding:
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


func _on_capsule_requested(height: float) -> void:
	if height > crouch_height and not _can_stand():
		# A dive or mantle that ends in a low space keeps the short capsule and a crouch.
		height = crouch_height
		is_crouching = true
	_parkour_capsule = height
	_current_height = height
	_set_capsule_height(height)


# --- Traversal callbacks -----------------------------------------------------------------------

func _on_move_started(move: StringName, detail: Dictionary) -> void:
	is_crouching = false
	_end_slide()
	is_sprinting = false
	_sprint_latched = false
	thruster_exhaust = 0.0
	if move == &"ledge_grab":
		ledge_grabbed.emit(float(detail.get("height", 0.0)))
		_update_state()
	else:
		_last_vault_height = float(detail.get("height", 0.0))
		_update_state()
		vaulted.emit(_last_vault_height)
	traversal_started.emit(move)


func _on_move_finished(move: StringName, exit_speed: float, detail: Dictionary) -> void:
	is_vaulting = false
	_parkour_capsule = 0.0
	if detail.has("aborted"):
		_ledge_cooldown = tuning.ledge_cooldown
		_traverse_cooldown = tuning.vault_cancel_time + 0.18
	elif move == &"drop":
		_ledge_cooldown = tuning.ledge_cooldown
	elif move == &"ledge_grab" or move == &"pull_up" or move == &"ledge_vault":
		_ledge_cooldown = tuning.ledge_cooldown
	_was_on_floor = is_on_floor()
	if bool(detail.get("crouched", false)) and not detail.has("aborted"):
		is_crouching = true
	last_exit_speed = exit_speed
	traversal_finished.emit(move, exit_speed)
	_update_state()


# --- AnimationTree hook ------------------------------------------------------------------------

func _update_animation() -> void:
	if not is_instance_valid(animation_tree):
		return
	var horizontal := get_horizontal_speed()
	var blend := 0.0
	if horizontal > 0.05:
		blend = remap(horizontal, 0.0, sprint_speed, 0.0, 1.0)
	_set_anim(anim_param_speed, clampf(blend, 0.0, 1.0))
	var in_move := parkour != null and parkour.state == ParkourTraversal.State.TRANSIT
	_set_anim(anim_param_grounded, is_on_floor() or in_move)
	_set_anim(anim_param_airborne, not is_on_floor() and not in_move)
	_set_anim(anim_param_crouch, is_crouching)
	_set_anim(anim_param_aim, is_aiming)
	_set_anim(anim_param_vault, in_move)
	_set_anim(anim_param_slide, is_sliding)
	_set_anim(anim_param_hang, parkour != null and parkour.hanging())
	_set_anim(anim_param_climb, parkour != null and parkour.climbing())
	_set_anim(anim_param_burst, thruster_exhaust > 0.0)


func _set_anim(path: StringName, value: Variant) -> void:
	if not _anim_params.has(path):
		_anim_params[path] = animation_tree.get(path) != null
	if not _anim_params[path]:
		return
	animation_tree.set(path, value)
