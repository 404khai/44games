## The opening sequence: a runner's-eye view inside the drop bay, a cinematic pull out to third
## person, then the freefall and the handoff to the player at touchdown.
##
## The whole sequence runs off `advance(delta)` rather than _process, so the smoke suite can step
## it deterministically, and every beat has a well-defined t = 0 state, which is what makes
## skipping, re-running and resuming mid-sequence safe.
class_name IntroCinematic
extends Node3D

signal beat_changed(beat: int)
signal finished(skipped: bool)

enum Beat { INTAKE, PAN, DROP, LANDED }

const MODELS := {
	&"killshot": "res://scenes/cinematic/runner_killshot.tscn",
	&"sentinel": "res://scenes/cinematic/runner_sentinel.tscn",
	&"neuromancer": "res://scenes/cinematic/runner_neuromancer.tscn",
}
const PRESETS := [
	{"name": "Drop Storm", "scene": "res://environments/preset_drop_storm.tscn"},
	{"name": "Exterior Haze", "scene": "res://environments/preset_exterior_haze.tscn"},
	{"name": "Interior Facility", "scene": "res://environments/preset_interior_facility.tscn"},
]
const SKIN_FALL_SPEED := 52.0
const SKIN_ACCEL := 19.0
const FLARE_HEIGHT := 26.0

@export_group("Timing")
@export var intake_seconds := 8.5
@export var pan_seconds := 7.6
@export var leap_hold := 0.85
@export var drop_height := 210.0
@export var ship_speed := 34.0
@export_group("Setup")
@export var preset_index := 0
@export var forced_runner: StringName = &""
## Showcase scenes replay from the top even when the game has already played the intro. The game
## flow leaves it false so a quit mid-sequence resumes at the beat it stopped on.
@export var replay := false
## How long the runner stands in control on the drop zone before the level takes over. The loop's
## handoff is cinematic -> level; the showcase holds here instead of leaving.
@export var link_seconds := 1.4
## Showcase: hold a slow orbit on the runner after touchdown instead of leaving the scene.
@export var hold_after_landing := false

var beat: Beat = Beat.INTAKE
var handed_off := false
var clock := 0.0
var beat_time := 0.0
var pan_progress := 0.0
var drop_progress := 0.0
var player: ThirdPersonCharacter
var bay: DropBay
var island: DropIsland
var hud: VisorHud
var cam: Camera3D
var wind: WindFx
var pose: ProceduralPose
var definition: CharacterDefinition
var fall_speed := 0.0
var altitude := 0.0

var _model: Node3D
var _camera_yaw := 0.0
var _camera_pitch := 0.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _fall_origin := Vector3.ZERO
var _door_dir := Vector3.FORWARD
var _fall_offset := Vector3.ZERO
var _drift := FastNoiseLite.new()
var _pose_target: Array = []
var _pose_origin: Array = []
var _pose_blend := 1.0
var _handoff_fade := 0.0
var _finished_emitted := false
var _departed := false
var _link_left := 0.0
var _preset: Node3D
var _env: Environment


func _ready() -> void:
	_drift.seed = 8123
	_drift.frequency = 0.35
	_build_world()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var resume := 0 if replay else int(Game.intro_progress)
	_enter_beat(clampi(resume, 0, int(Beat.LANDED)) as Beat, true)


func _process(delta: float) -> void:
	advance(delta)


func _unhandled_input(event: InputEvent) -> void:
	if handed_off or _finished_emitted:
		return
	if event.is_action_pressed(&"ui_cancel"):
		skip()
		return
	if event.is_action_pressed(&"debug_cycle_environment"):
		apply_preset((preset_index + 1) % PRESETS.size())
		return
	if beat == Beat.INTAKE:
		if event.is_action_pressed(&"jump") or event.is_action_pressed(&"interact"):
			_enter_beat(Beat.PAN)
			return
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var motion := (event as InputEventMouseMotion).screen_relative
			_look_yaw = clampf(_look_yaw - motion.x * 0.0016, deg_to_rad(-58.0), deg_to_rad(58.0))
			_look_pitch = clampf(_look_pitch + motion.y * 0.0016, deg_to_rad(-26.0), deg_to_rad(58.0))


# --- Public API -------------------------------------------------------------

func skip() -> void:
	if handed_off:
		return
	_land(true)


## Steps the sequence by one frame. Exposed so tests and capture tools can drive it headlessly.
func advance(delta: float) -> void:
	if not is_inside_tree():
		return
	clock += delta
	beat_time += delta
	if hold_after_landing and beat == Beat.LANDED:
		_showcase_orbit(delta)
		return
	match beat:
		Beat.INTAKE:
			_step_intake(delta)
		Beat.PAN:
			_step_pan(delta)
		Beat.DROP:
			_step_drop(delta)
		Beat.LANDED:
			_step_landed(delta)
	if _departed:
		return
	_update_ambience(delta)


func total_seconds() -> float:
	return intake_seconds + pan_seconds + leap_hold + _fall_duration()


func state() -> StringName:
	return [&"intake", &"pan", &"drop", &"landed"][int(beat)]


# --- World ------------------------------------------------------------------

func _build_world() -> void:
	var environment: Dictionary = PRESETS[preset_index]
	_set_preset(preset_index)

	island = DropIsland.new()
	island.name = "Island"
	add_child(island)

	bay = DropBay.new()
	bay.name = "Bay"
	bay.position = Vector3(0.0, drop_height, 0.0)
	# The bay's ramp faces bay-local +Z, so turn the ship module to face world -Z: the runner's
	# model forward (the controller's convention) then lines up with the door.
	# The ship is in a descent: nose down and rolled a few degrees, which also tips the open ramp
	# down over the island instead of at the horizon.
	var bay_yaw := Basis(Vector3.UP, PI + deg_to_rad(-12.0))
	var bay_tilt := Basis(Vector3.RIGHT, deg_to_rad(9.0)) * Basis(Vector3.BACK, deg_to_rad(4.0))
	bay.basis = bay_yaw * bay_tilt
	add_child(bay)
	_door_dir = (bay.to_global(Vector3(0.0, 0.0, 1.0)) - bay.global_position).normalized()

	var runner_id: StringName = forced_runner
	definition = Game.selected
	if runner_id != &"":
		var custom_definition := load("res://characters/%s.tres" % runner_id) as CharacterDefinition
		if custom_definition:
			definition = custom_definition
	else:
		runner_id = definition.id if definition != null else &"killshot"
	# A runner without a cinematic model keeps the null scene so the player falls back to the
	# placeholder, the same way character select does; falling back to Killshot's body put another
	# runner inside Killshot's rig whenever a third runner was selected.
	var model_scene: PackedScene = null
	if MODELS.has(runner_id):
		model_scene = load(MODELS[runner_id])
	var custom := definition.duplicate() as CharacterDefinition
	custom.model_scene = model_scene
	player = (preload("res://scenes/player/player.tscn") as PackedScene).instantiate() as ThirdPersonCharacter
	player.name = "Runner"
	player.definition = custom
	player.input_enabled = false
	add_child(player)
	# The sequence drives the runner by transform, so the controller must not integrate gravity.
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	_model = player.model
	if _model:
		var skeleton := _model.find_child("Skeleton3D", true, false) as Skeleton3D
		if skeleton:
			pose = ProceduralPose.new(skeleton)

	cam = Camera3D.new()
	cam.name = "CinematicCamera"
	cam.fov = 46.0
	cam.near = 0.05
	cam.far = 1400.0
	cam.attributes = CameraAttributesPractical.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	cam.current = true

	wind = WindFx.new()
	wind.name = "Wind"
	cam.add_child(wind)

	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)
	hud = VisorHud.new()
	hud.name = "VisorHud"
	layer.add_child(hud)
	hud.setup(definition)
	hud.set_glass(0.0)


func _set_preset(index: int) -> void:
	preset_index = clampi(index, 0, PRESETS.size() - 1)
	if _preset:
		remove_child(_preset)
		_preset.queue_free()
	_preset = (load(PRESETS[preset_index].scene) as PackedScene).instantiate() as Node3D
	_preset.name = "Lighting"
	add_child(_preset)
	move_child(_preset, 0)
	var world_env := _preset.find_child("WorldEnvironment", true, false) as WorldEnvironment
	_env = world_env.environment.duplicate() as Environment if world_env and world_env.environment else null
	if _env:
		if _env.sky and _env.sky.sky_material is ProceduralSkyMaterial:
			var sky := (_env.sky.sky_material as ProceduralSkyMaterial).duplicate() as ProceduralSkyMaterial
			sky.sun_angle_max = 9.0
			sky.sun_curve = 0.45
			var tamed_sky := Sky.new()
			tamed_sky.sky_material = sky
			_env.sky = tamed_sky
		_env.glow_intensity = minf(_env.glow_intensity, 0.6)
		world_env.environment = _env


## Swap the lighting preset at runtime (the graybox level cycles these on F2; captures pass one in).
func apply_preset(index: int) -> void:
	_set_preset(index)
	_update_fog()


# --- Beats ------------------------------------------------------------------

func _enter_beat(next: Beat, restoring := false) -> void:
	beat = next
	beat_time = 0.0
	pan_progress = 0.0
	hud.set_phase(state())
	Game.intro_progress = int(next)
	match next:
		Beat.INTAKE:
			_place_runner_at_door()
			_model.visible = false
			hud.set_glass(1.0)
			_look_yaw = 0.0
			_look_pitch = deg_to_rad(14.0)
			_place_visor_camera()
			wind.set_speed(9.0)
			_update_pose(RunnerPoses.braced(), 1.0)
		Beat.PAN:
			_place_runner_at_door()
			_model.visible = false
			hud.set_glass(1.0)
			pan_progress = 0.0
			_place_pan_camera(0.0)
			wind.set_speed(12.0)
			_update_pose(RunnerPoses.braced(), 1.0)
		Beat.DROP:
			# A live hand-over keeps the runner where the pan left them; a resume puts them back
			# on the stand mark first, so both start the leap from the same place.
			_place_runner_at_door()
			_begin_drop()
		Beat.LANDED:
			_handoff()
	beat_changed.emit(int(next))
	if restoring:
		_handoff_fade = 0.0


func _step_intake(delta: float) -> void:
	_place_visor_camera()
	_update_pose(RunnerPoses.braced(), 1.0)
	wind.set_speed(9.0)
	hud.set_readout(altitude, 46.0, "JUMPMASTER  HOLD")
	if beat_time >= intake_seconds:
		_enter_beat(Beat.PAN)


func _step_pan(delta: float) -> void:
	pan_progress = clampf(beat_time / pan_seconds, 0.0, 1.0)
	_place_pan_camera(pan_progress)
	_update_pose(RunnerPoses.braced(), 1.0)
	var distance := cam.global_position.distance_to(player.global_position)
	_model.visible = distance > 0.55
	hud.set_glass(clampf(1.0 - smoothstep(0.12, 0.62, pan_progress), 0.0, 1.0))
	hud.set_readout(altitude, 46.0)
	if pan_progress >= 1.0 and beat_time >= pan_seconds + 0.6:
		_enter_beat(Beat.DROP)


func _begin_drop() -> void:
	beat_time = 0.0
	fall_speed = 0.0
	_model.visible = true
	# The leap starts from where the runner was standing, so the pull-out and the jump share a
	# position instead of teleporting the body between beats.
	_fall_origin = player.global_position
	player.model_root.transform.basis = Basis(Vector3.UP, _door_yaw())
	player.reset_physics_interpolation()
	hud.set_phase(&"drop")
	hud.set_glass(0.0)
	_update_pose(RunnerPoses.leap(), 1.0)
	_look_yaw = 0.0
	_fall_offset = cam.global_position - player.global_position


func _step_drop(delta: float) -> void:
	var ground_y: float = island.global_position.y + 0.02
	var remaining := player.global_position.y - ground_y
	# Leap out of the ramp, then fall: accelerate to terminal, flare in the last stretch.
	var launch := clampf(beat_time / leap_hold, 0.0, 1.0)
	var outward := 2.6 * (1.0 - smoothstep(0.0, 1.0, launch))
	if beat_time < leap_hold:
		player.global_position += Vector3(0.0, 0.4 * delta, 0.0) + _door_dir * outward * delta
		fall_speed = 0.0
		altitude = remaining
		_update_pose(RunnerPoses.leap(), 1.0)
		_place_leap_camera()
		wind.set_speed(8.0)
		hud.set_readout(altitude, 8.0, "LINK  NOMINAL")
		return

	fall_speed = minf(fall_speed + SKIN_ACCEL * delta, SKIN_FALL_SPEED)
	if remaining < FLARE_HEIGHT:
		var target := lerpf(12.0, SKIN_FALL_SPEED, clampf(remaining / FLARE_HEIGHT, 0.0, 1.0))
		fall_speed = minf(fall_speed, maxf(target, 11.0))
	var step := fall_speed * delta
	player.global_position.y -= step
	player.global_position += _door_dir * outward * delta * 0.4
	player.reset_physics_interpolation()
	altitude = maxf(player.global_position.y - ground_y, 0.0)
	drop_progress = clampf(1.0 - altitude / drop_height, 0.0, 1.0)
	wind.set_speed(fall_speed)
	hud.set_readout(altitude, fall_speed)
	_update_drop_pose(remaining)
	_place_drop_camera(remaining, delta)
	if altitude <= 0.02:
		_land(false)


func _step_landed(delta: float) -> void:
	if not hold_after_landing and not _departed:
		_link_left -= delta
		if _link_left <= 0.0:
			_depart()
			return
	# Cosmetics only: the player owns the runner from the landing frame on.
	if _handoff_fade >= 1.0 or pose == null:
		return
	_handoff_fade = minf(_handoff_fade + delta * 1.8, 1.0)
	if _handoff_fade >= 1.0:
		pose.apply(RunnerPoses.stand_up())
	else:
		pose.apply_blend(RunnerPoses.land_absorb(), RunnerPoses.stand_up(), _handoff_fade)


func _land(skipped: bool) -> void:
	if beat == Beat.LANDED:
		return
	beat = Beat.LANDED
	beat_time = 0.0
	Game.intro_progress = int(Beat.LANDED)
	hud.set_phase(&"landed")
	_handoff(skipped)
	if not _finished_emitted:
		_finished_emitted = true
		finished.emit(skipped)


func _handoff(skipped := false) -> void:
	handed_off = true
	var spawn := island.spawn_transform()
	player.global_position = spawn.origin
	player.velocity = Vector3.ZERO
	player.model_root.transform.basis = Basis(Vector3.UP, spawn.basis.get_euler().y)
	player.reset_physics_interpolation()
	player.input_enabled = true
	player.set_physics_process(true)
	player.camera_rig.reset_physics_interpolation()
	player.camera_rig.snap_to(spawn.basis.get_euler().y, deg_to_rad(-8.0))
	player.camera_rig.global_position = spawn.origin + Vector3.UP * player.camera_rig.pivot_height
	# The teleport above leaves the runner's interpolated transform up at the drop's start for one
	# physics step, so hold the rig on the landed body instead of letting it chase that.
	player.camera_rig.snap_follow()
	player.camera_rig.camera.current = true
	cam.current = false
	wind.set_speed(0.0)
	Game.set_spawn(spawn)
	_link_left = link_seconds
	hud.set_glass(0.0)
	hud.set_phase(&"landed")
	hud.bind_player(player)
	hud.set_prompt("SIGNAL  LOCKED  //  LINKING TO GROUND TEAM")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not skipped:
		_update_pose(RunnerPoses.land_absorb(), 1.0)
	else:
		_update_pose(RunnerPoses.stand_up(), 1.0)
	beat_changed.emit(int(Beat.LANDED))


## The drop is done: the campaign level owns the run from here, with the same runner and the
## mission live from the landing frame.
func _depart() -> void:
	if _departed:
		return
	_departed = true
	Game.enter_level()


# --- Camera -----------------------------------------------------------------

func _place_visor_camera() -> void:
	var eye := bay.eye_point()
	var basis := bay.global_transform.basis
	var look := basis * Basis.from_euler(Vector3(_look_pitch, _look_yaw, 0.0))
	var forward := look.z
	cam.global_position = eye + basis * Vector3(0.0, 0.05, -0.95)
	_look_at(cam.global_position + forward * 40.0, 0.55)
	cam.fov = 54.0
	_set_focus(1.6, 0.0, 0.03)


func _place_pan_camera(t: float) -> void:
	var basis := bay.global_transform.basis
	var points := [
		bay.eye_point() + basis * Vector3(0.0, 0.0, 0.05),
		bay.to_global(Vector3(0.3, 1.78, 0.25)),
		bay.to_global(Vector3(0.95, 2.05, 2.0)),
		bay.to_global(Vector3(1.05, 2.1, 4.3)),
		bay.to_global(Vector3(1.3, 2.6, 6.3)),
	]
	# The move settles by ~86% of the beat and holds on the door frame after that.
	var eased := smootherstep(0.0, 1.0, clampf(t / 0.86, 0.0, 1.0))
	var position := _spline_weighted(points, eased)
	# Hold on the island first, then find the runner: the reveal beats the cut.
	var horizon := bay.eye_point() + basis * Vector3(0.0, 0.4, 120.0)
	var chest := player.global_position + Vector3(0.0, 1.25, 0.0)
	var look := horizon.lerp(chest, smoothstep(0.1, 0.72, t))
	look = look.lerp(player.global_position + Vector3(0.0, 1.15, 0.0), smoothstep(0.55, 1.0, t) * 0.6)
	cam.global_position = position
	_look_at(look, 0.3 + 1.0 * eased)
	cam.fov = lerpf(54.0, 38.0, eased)
	# Focus what the shot is looking at, not the runner we have not framed yet.
	_set_focus(cam.global_position.distance_to(look), 0.12, 0.05)
	hud.set_glass(clampf(1.0 - smoothstep(0.1, 0.55, t), 0.0, 1.0))


func _place_leap_camera() -> void:
	# Hold the pan's final framing while the runner leaves the ramp, then tip down after them.
	var basis := bay.global_transform.basis
	var anchor := bay.to_global(Vector3(4.05, 2.15, 6.1))
	var settle := clampf(beat_time / leap_hold, 0.0, 1.0)
	cam.global_position = anchor + basis * Vector3(0.0, 0.35 * settle, 0.5 * settle)
	var look := player.global_position + Vector3(0.0, 1.0, 0.0)
	_look_at(look, 0.45)
	cam.fov = lerpf(38.0, 40.0, settle)
	_set_focus(cam.global_position.distance_to(look), 0.16, 0.05)


func _place_drop_camera(remaining: float, delta: float) -> void:
	var swing := clampf(1.0 - remaining / drop_height, 0.0, 1.0)
	var t := smootherstep(0.0, 1.0, clampf((swing - 0.02) / 0.92, 0.0, 1.0))
	var yaw := player.model_root.rotation.y
	var basis := Basis(Vector3.UP, yaw)
	var azimuth := lerpf(deg_to_rad(26.0), deg_to_rad(0.0), t)
	# Ends exactly on the shoulder rig's framing, so the handoff frame is a continuation.
	var elevation := lerpf(deg_to_rad(54.0), deg_to_rad(2.0), t)
	var distance := lerpf(4.4, 3.4, t)
	var focus := player.global_position + Vector3(0.0, 1.1, 0.0)
	var target_offset := basis * Vector3(
		sin(azimuth) * cos(elevation) * distance + 0.6 * t,
		sin(elevation) * distance + lerpf(0.15, 0.5, t),
		-cos(azimuth) * cos(elevation) * distance)
	# Damp the offset, never the camera: a world-space lerp against a 52 m/s fall would park the
	# camera 10 m above the runner and turn the crane into a top-down shot.
	_fall_offset = _fall_offset.lerp(target_offset, 1.0 - exp(-4.5 * delta))
	cam.global_position = player.global_position + _fall_offset
	_look_at(focus, lerpf(1.0, 0.25, t))
	cam.fov = lerpf(40.0, 70.0, smoothstep(0.35, 1.0, swing))
	_set_focus(cam.global_position.distance_to(focus), lerpf(0.18, 0.0, t), 0.05)
	# The lens clears as the fog bank breaks: the suit HUD comes back for the landing.
	hud.set_glass(smoothstep(150.0, 40.0, remaining) * 0.55)


func _showcase_orbit(delta: float) -> void:
	var focus := player.global_position + Vector3(0.0, 1.15, 0.0)
	var angle := clock * 0.22
	var offset := Vector3(cos(angle) * 4.2, 1.75, sin(angle) * 4.2)
	cam.global_position = focus + offset
	cam.current = true
	player.camera_rig.camera.current = false
	_look_at(focus, 0.3)
	cam.fov = 44.0
	_set_focus(4.4, 0.18, 0.05)


func _look_at(target: Vector3, drift: float) -> void:
	var position := cam.global_position
	var direction := (target - position).normalized()
	if direction.length() < 0.001:
		return
	var yaw := atan2(-direction.x, -direction.z)
	var pitch := asin(clampf(direction.y, -1.0, 1.0))
	if drift > 0.0:
		var time := clock * 0.6
		yaw += _drift.get_noise_2d(time, 0.0) * deg_to_rad(0.55) * drift
		pitch += _drift.get_noise_2d(time, 41.0) * deg_to_rad(0.4) * drift
		var sway := Vector3(_drift.get_noise_2d(time, 77.0), _drift.get_noise_2d(time, 111.0), 0.0)
		cam.global_position = position + sway * 0.05 * drift
	cam.global_rotation = Vector3(pitch, yaw, 0.0)


func _set_focus(distance: float, amount: float, near_amount: float) -> void:
	var attributes := cam.attributes as CameraAttributesPractical
	if attributes == null:
		return
	attributes.dof_blur_far_enabled = amount > 0.001
	attributes.dof_blur_far_distance = maxf(distance + 3.0, 4.0)
	attributes.dof_blur_far_transition = 9.0
	attributes.dof_blur_near_enabled = near_amount > 0.001
	attributes.dof_blur_near_distance = 0.35
	attributes.dof_blur_near_transition = 0.5
	attributes.dof_blur_amount = amount


## Re-parameterises the spline by segment length so the camera covers each leg of the arc at a
## steady rate instead of accelerating through the short ones.
func _spline_weighted(points: Array, t: float) -> Vector3:
	var lengths: Array[float] = [0.0]
	var total := 0.0
	for i in range(1, points.size()):
		total += (points[i] as Vector3).distance_to(points[i - 1])
		lengths.append(total)
	if total < 0.001:
		return points[0]
	var want := clampf(t, 0.0, 1.0) * total
	for i in range(1, lengths.size()):
		if want <= lengths[i]:
			var span: float = lengths[i] - lengths[i - 1]
			var local: float = 0.0 if span < 0.0001 else (want - lengths[i - 1]) / span
			var index := i - 1
			var seg_t := (float(index) + local) / float(points.size() - 1)
			return _spline(points, seg_t)
	return points[points.size() - 1]


func _spline(points: Array, t: float) -> Vector3:
	var count := points.size() - 1
	var scaled := clampf(t, 0.0, 0.9999) * float(count)
	var index := int(scaled)
	var local := scaled - float(index)
	var p0: Vector3 = points[maxi(index - 1, 0)]
	var p1: Vector3 = points[index]
	var p2: Vector3 = points[mini(index + 1, count)]
	var p3: Vector3 = points[mini(index + 2, count)]
	return _catmull(p0, p1, p2, p3, local)


func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


# --- Runner -----------------------------------------------------------------

func _place_runner_at_door() -> void:
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	player.global_position = bay.stand_mark()
	player.model_root.transform.basis = bay.global_transform.basis
	player.reset_physics_interpolation()


## Yaw that points the runner's model forward (controller convention: -Z) out of the ramp.
func _door_yaw() -> float:
	return atan2(-_door_dir.x, -_door_dir.z)


func _update_pose(target: Array, weight: float) -> void:
	if pose == null:
		return
	pose.apply(target, clampf(weight, 0.0, 1.0))
	var flow := 9.0 if beat == Beat.INTAKE else fall_speed
	pose.tick(get_process_delta_time(), flow if flow > 1.0 else 9.0, 1.4, 0.6)


func _update_drop_pose(remaining: float) -> void:
	if pose == null:
		return
	var tuck := 1.0 - smoothstep(0.0, FLARE_HEIGHT * 1.8, remaining)
	var flow := fall_speed
	pose.apply_blend(RunnerPoses.fall_spread(), RunnerPoses.tuck(), tuck, 1.0)
	pose.tick(get_process_delta_time(), flow, 2.0, 0.8)
	if remaining < 1.2:
		pose.apply(RunnerPoses.land_absorb(), 1.0)


# --- Ambience ---------------------------------------------------------------

func _update_ambience(delta: float) -> void:
	if not is_inside_tree():
		return
	if bay:
		bay.update_lights(clock, 1.0 if beat != Beat.DROP else 0.35)
	if beat == Beat.DROP and beat_time > leap_hold:
		bay.position.z -= ship_speed * delta
	_update_fog()
	if hud:
		altitude = player.global_position.y - island.global_position.y if player else altitude


func _update_fog() -> void:
	if _env == null:
		return
	var height := altitude
	# Three bands: clear air above the weather, a dense cloud deck to punch through, then the
	# marsh haze around the island. This is what makes the island resolve as the runner falls.
	var band := smoothstep(30.0, 88.0, height) * (1.0 - smoothstep(112.0, 168.0, height))
	_env.fog_density = lerpf(0.0042, 0.0011, smoothstep(30.0, 200.0, height)) + band * 0.02
	_env.volumetric_fog_density = lerpf(0.011, 0.0035, smoothstep(20.0, 200.0, height)) + band * 0.04
	_env.fog_height = lerpf(3.0, 1.2, smoothstep(0.0, 200.0, height))
	_env.fog_aerial_perspective = lerpf(0.22, 0.34, smoothstep(30.0, 200.0, height))
	_env.fog_sky_affect = lerpf(0.55, 0.45, smoothstep(30.0, 200.0, height))


func _fall_duration() -> float:
	var accel_time := SKIN_FALL_SPEED / SKIN_ACCEL
	var accel_distance := 0.5 * SKIN_ACCEL * accel_time * accel_time
	var coast := maxf(drop_height - accel_distance - FLARE_HEIGHT, 0.0) / SKIN_FALL_SPEED
	return leap_hold + accel_time + coast + FLARE_HEIGHT / 32.0


func smootherstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.00001), 0.0, 1.0)
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
