## Over-the-shoulder camera rig with collision on both the shoulder and boom axes, plus the movement
## system's camera feel: per-gait FOV, head bob that can be switched off, a burst FOV kick and a
## landing impact. Numbers come from the runner's MovementTuning when one is assigned.
##
## Tree: ShoulderCamera (top level) > Yaw > Pitch > ShoulderArm (SpringArm3D, casts +X)
##       > BoomArm (SpringArm3D, casts +Z) > Camera3D
class_name ShoulderCamera
extends Node3D

@export var target: Node3D
## Optional. The runner assigns its (duplicated) tuning here; without one the exports below win.
@export var tuning: MovementTuning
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
@export_group("Sight picture")
## The weapon the player is holding (set by the combat kit when it equips one). When it carries
## `Sight_Rear`/`Sight_Front` markers, aiming hands the view to the sight picture instead of the
## shoulder framing: the camera moves onto the sight line, `sight_relief` behind the rear element,
## and looks where the player looks — the chest leads it there (see AimOffset).
var sights: WeaponSights
## Metres behind the rear element the eye sits. The weapon resource sets it per weapon, because an
## optic that fills the frame is a different number from a notch and post.
@export var sight_relief := 0.12
## How long the view takes to reach the sight picture, in seconds. The weapon's own ADS time.
@export var sight_time := 0.16
## Degrees the weapon's optical axis may sit off the gaze before the view hands over. Under it the
## sight picture is honest; over it the shoulder camera keeps the shot on the aim line. The eyes
## only get in when the stance is genuinely on the target, so a clip the library cannot resolve
## never turns into a first-person view down a gun pointing somewhere else.
@export var sight_align_degrees := 1.5
## Frames the optical axis has to hold inside `sight_align_degrees` before the view hands over.
## The servo crosses the gate on its way through the aim blend and swings back across it a frame
## later — measured at 0.04 of the picture at frame 5 and back to the shoulder view at frame 6 — and
## a one-frame dip is a visible flash. Three frames is under a twentieth of a second and no honest
## stance ever fails it.
@export var sight_settle_frames := 3
## Degrees the servo may drift to and keep the sight picture. Once the eye is behind the sights the
## view is honest at any angle — the camera is on the optical axis, so the centre pixel is the bore —
## and a hard 1.5 degree gate would throw the player back to the shoulder rig every time they
## flicked the view. This is the band it holds through instead.
@export var sight_hold_degrees := 6.0
## Near plane while the eye is inside the receiver: the optic sits ~0.2 m from the lens.
@export var sight_near := 0.02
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
## Zone boxes the aim ray must skip — the shoulder's own runner. The ray is cast from the eye, which
## sits inside his model, so without this it can stop on his own chest and hand the gun an aim point
## a hand's width away, pointing backwards.
var aim_ignore: Array[RID] = []
## 0 at the shoulder, 1 with the eye on the sights. The HUD reads it to drop the hip-fire crosshair:
## the sights are the aiming point in the sight picture.
var sight_picture := 0.0
var _sight_camera: Camera3D
var _sight_blend := 0.0
var _sight_aligned := 0
## The optic's lit reticle, from the equipped model, and the model it was found in.
var _reticle: Node3D
var _reticle_model: Node3D
const RETICLE := &"Optic_Reticle"
## Horizontal speed the rig uses for gait framing and bob (the controller writes it each frame).
var gait_speed := 0.0
var airborne := false
## Head bob is on by default and can be switched off in one place: here or in the tuning resource.
var bob_enabled := true

var _yaw := 0.0
var _pitch := -0.12
var _height := 0.0
var _follow_snap := false
var _fov_kick := 0.0
var _impact := 0.0
var _bob_phase := 0.0
var _bob := 0.0
var _bob_side := 0.0
var _shoulder := 0.0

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
	_impact = maxf(_impact - delta * _dip_sharpness(), 0.0)
	var dip := _impact * _dip_height() * sin(clampf(_impact, 0.0, 1.0) * PI)
	_height = lerpf(_height, pivot_height - crouch_drop - dip, frame_t)
	if target:
		var goal := _target_origin() + Vector3.UP * _height
		if _follow_snap:
			_follow_snap = false
			global_position = goal
		else:
			global_position = global_position.lerp(goal, 1.0 - exp(-follow_sharpness * delta))

	var shift := (tuning.sprint_shoulder_shift if tuning else 0.0) if sprinting else 0.0
	_shoulder = lerpf(_shoulder, aim_shoulder_offset if aiming else shoulder_offset + shift, frame_t)
	_shoulder_arm.spring_length = _shoulder
	_boom_arm.spring_length = lerpf(_boom_arm.spring_length, aim_distance if aiming else distance,
			frame_t)
	var goal_fov := aim_fov if aiming else _gait_fov()
	goal_fov += _fov_kick
	_fov_kick = move_toward(_fov_kick, 0.0, _kick_sharpness() * delta)
	camera.fov = lerpf(camera.fov, goal_fov, frame_t)
	_step_bob(delta)
	_step_sight_picture(delta)


## Aim through the weapon's own sights.
##
## The eye goes on the optical line the weapon's `Sight_Rear` and `Sight_Front` markers define, so
## the two elements line up on the centre pixel by construction; the view keeps the player's yaw and
## pitch, so the transition is a push in and never a swing. Both cameras share one basis, which is
## what makes the handover invisible: at blend 0 the sight camera sits exactly on the shoulder
## camera, and at blend 1 it sits on the sights.
func _step_sight_picture(delta: float) -> void:
	# The sight picture is only the sight picture when the weapon is on the aim line. A stance that
	# has not led the chest round yet (or a clip the library cannot resolve) leaves the optical axis
	# tens of degrees off the gaze; handing the view over then would put the fire ray where the gun
	# happens to point and every round would miss. Below this angle the shoulder view keeps the ray
	# on the aim, as it did before the sight camera existed.
	var gate := sight_hold_degrees if _sight_blend > 0.5 else sight_align_degrees
	var aligned := aiming and sights != null and sights.valid() \
			and sight_error_degrees() <= gate
	_sight_aligned = _sight_aligned + 1 if aligned else 0
	var settled := _sight_blend > 0.5 or _sight_aligned >= sight_settle_frames
	var wanted := aligned and settled
	var step := delta / maxf(sight_time, 0.01)
	_sight_blend = move_toward(_sight_blend, 1.0 if wanted else 0.0, step)
	sight_picture = _sight_blend
	_step_reticle()
	if _sight_blend <= 0.0:
		if _sight_camera and _sight_camera.current:
			_sight_camera.current = false
			camera.current = true
		if _sight_camera:
			_sight_camera.fov = camera.fov
		return
	if _sight_camera == null:
		_build_sight_camera()
	var eased := smoothstep(0.0, 1.0, _sight_blend)
	var seat_origin := sights.eye_point(sight_relief)
	## The seated view looks down the weapon's own optical line, not the player's, so the two sight
	## elements land on the centre pixel by construction. The aim servo keeps the line within a
	## degree of the gaze, so this is a correction of under a pixel at full blend, never a swing.
	var look_basis := Basis.looking_at(-camera.global_basis.z, camera.global_basis.y)
	var seat_basis := look_basis
	var axis := sights.axis()
	if axis.length() > 0.001:
		## `Basis.looking_at` takes the direction the forward (-Z) axis should point, and the optical
		## axis points from the rear element to the front one: passing it negated sat the camera on
		## the muzzle side of the sights, looking back at the shooter.
		var sight_basis := Basis.looking_at(axis.normalized(), camera.global_basis.y)
		seat_basis = Basis(look_basis.get_rotation_quaternion().slerp(
				sight_basis.get_rotation_quaternion(), eased))
	_sight_camera.global_transform = Transform3D(seat_basis,
			camera.global_position.lerp(seat_origin, eased))
	_sight_camera.fov = lerpf(aim_fov, _sight_camera.fov, eased) if _sight_blend < 1.0 else aim_fov
	_sight_camera.near = lerpf(camera.near, sight_near, eased)
	if not _sight_camera.current:
		_sight_camera.current = true


## The reticle is a lit element on the optic's glass, not paint on the weapon's body, so it belongs to
## the sight picture: the eye behind the sights sees it, and the hip carry — where the same glass is a
## window into the optic's housing — does not. A weapon with no such element (the pistol's irons) is
## simply left alone.
func _step_reticle() -> void:
	var model: Node3D = sights.model if sights != null and is_instance_valid(sights.model) \
			and sights.model.is_inside_tree() and sights.valid() else null
	if model != _reticle_model:
		_reticle_model = model
		_reticle = model.find_child(String(RETICLE), true, false) as Node3D if model else null
	if _reticle != null:
		_reticle.visible = _sight_blend > 0.5


func _build_sight_camera() -> void:
	_sight_camera = Camera3D.new()
	_sight_camera.name = "SightCamera"
	_sight_camera.top_level = true
	_sight_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sight_camera.cull_mask = camera.cull_mask & ~ThirdPersonCharacter.SIGHT_HIDDEN_LAYER
	_sight_camera.far = camera.far
	_sight_camera.attributes = camera.attributes
	_sight_camera.fov = camera.fov
	_sight_camera.near = camera.near
	add_child(_sight_camera)
	_sight_camera.global_transform = camera.global_transform


## Where the sights point, in degrees away from where the player is looking. The aim camera drives it
## to zero — the chest leads the camera and the body blades until the weapon points at the target —
## and the smoke suite fails the build if it cannot.
func sight_error_degrees() -> float:
	if sights == null or not sights.valid():
		return 0.0
	return sights.error_against(-camera.global_basis.z)


## True when the view is the sight picture rather than the shoulder rig.
func in_sight_picture() -> bool:
	return _sight_blend > 0.5 and _sight_camera != null and _sight_camera.current


## The screen point the two sights land on, for the alignment check: both have to sit on the same
## pixel, and that pixel has to be the middle of the screen.
func sight_projection() -> Vector2:
	if not in_sight_picture():
		return Vector2.INF
	return _sight_camera.unproject_position(sights.rear_point())


## Per-gait FOV: walk -> run -> sprint, interpolated by the speed the controller reports.
func _gait_fov() -> float:
	if tuning == null:
		return sprint_fov if sprinting else fov
	var walk := tuning.fov_walk
	var run := tuning.fov_run
	var sprint := tuning.fov_sprint
	var speed := maxf(gait_speed, 0.0)
	if speed <= tuning.walk_speed:
		return lerpf(fov, walk, clampf(speed / maxf(tuning.walk_speed, 0.1), 0.0, 1.0))
	if speed <= tuning.run_speed:
		return lerpf(walk, run, (speed - tuning.walk_speed)
				/ maxf(tuning.run_speed - tuning.walk_speed, 0.1))
	return lerpf(run, sprint, clampf((speed - tuning.run_speed)
			/ maxf(tuning.sprint_speed - tuning.run_speed, 0.1), 0.0, 1.0))


## A burst, a heavy landing or a scripted moment can kick the FOV out; it decays back on its own.
func fov_kick(degrees: float) -> void:
	_fov_kick = maxf(_fov_kick, degrees)


## Landing impact: 0 is a hop, 1 is a bone-shaking drop.
func impact(strength: float) -> void:
	_impact = clampf(strength, 0.0, 1.0)


func _dip_height() -> float:
	return tuning.landing_dip if tuning else 0.2


func _dip_sharpness() -> float:
	return tuning.landing_dip_sharpness if tuning else 2.6


func _kick_sharpness() -> float:
	return (tuning.fov_sharpness if tuning else 6.0) * 4.0


func _step_bob(delta: float) -> void:
	var on := bob_enabled and (tuning == null or tuning.bob_enabled)
	var vertical := tuning.bob_vertical if tuning else 0.03
	var lateral := tuning.bob_lateral if tuning else 0.02
	var frequency := tuning.bob_frequency if tuning else 1.7
	var reference := tuning.bob_speed_reference if tuning else 4.4
	if not on or airborne or aiming or gait_speed < 0.4:
		_bob = lerpf(_bob, 0.0, 1.0 - exp(-8.0 * delta))
		_bob_side = lerpf(_bob_side, 0.0, 1.0 - exp(-8.0 * delta))
	elif not airborne:
		var rate := clampf(gait_speed / maxf(reference, 0.1), 0.35, 2.0)
		_bob_phase += delta * TAU * frequency * rate
		var amp := clampf(gait_speed / maxf(reference, 0.1), 0.4, 1.6)
		_bob = sin(_bob_phase * 2.0) * vertical * amp
		_bob_side = cos(_bob_phase) * lateral * amp
	camera.v_offset = _bob
	camera.h_offset = _bob_side


func add_look(yaw_delta: float, pitch_delta: float) -> void:
	_yaw = wrapf(_yaw + yaw_delta, -PI, PI)
	_pitch = clampf(_pitch + pitch_delta, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_apply_rotation()


## Yaw-only basis: use it to turn stick/WASD input into world-space movement.
func get_yaw_basis() -> Basis:
	return Basis(Vector3.UP, _yaw)


func get_yaw() -> float:
	return _yaw


func get_pitch() -> float:
	return _pitch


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


## The camera the player is actually looking through: the sight camera while aiming down the sights,
## the shoulder camera otherwise. Rounds and probes follow this one so the shot goes where the
## sights are.
func active_camera() -> Camera3D:
	if _sight_camera and _sight_camera.current:
		return _sight_camera
	return camera


## Point under the screen centre, for aiming weapons from the character.
## The world point under the crosshair, cast from the shoulder view whatever camera is current: this
## is what the aim servo lines the bore up on. Parallel to the gaze is not the same thing — the eye
## sits a shoulder's width inside the view it is judging by, so a bore parallel to the camera's
## forward lands 0.85 m to the side of the crosshair's point at 6 m, which is what a close target
## notices.
func gaze_point(max_range := 200.0) -> Vector3:
	var from := camera.global_position
	var to := from - camera.global_basis.z * max_range
	var query := PhysicsRayQueryParameters3D.create(from, to, aim_collision_mask)
	query.exclude = _self_rids()
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if hit else to


## The rig's own body and every hitbox hanging off it, so the crosshair ray leaves the shooter alone.
func _self_rids() -> Array[RID]:
	var out: Array[RID] = []
	if target is CollisionObject3D:
		out.append((target as CollisionObject3D).get_rid())
		for node in target.find_children("*", "CollisionObject3D", true, false):
			out.append((node as CollisionObject3D).get_rid())
	return out


func get_aim_point(max_range := 200.0) -> Vector3:
	var view := active_camera()
	var from := view.global_position
	var to := from - view.global_basis.z * max_range
	var query := PhysicsRayQueryParameters3D.create(from, to, aim_collision_mask)
	## The shooter is inside the sight camera's own volume, so his hitboxes come out of the ray too,
	## not only the rids callers added to `aim_ignore` (a shot has to be able to hit the enemy it was
	## aimed at, and never its owner).
	var exclude := _self_rids()
	for rid: RID in aim_ignore:
		if not exclude.has(rid):
			exclude.append(rid)
	if target is CollisionObject3D and not exclude.has(target.get_rid()):
		exclude.append(target.get_rid())
	query.exclude = exclude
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
