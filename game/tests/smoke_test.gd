## Headless smoke + controller tests. Fails (exit 1) on any error, warning or failed check.
## Run: tests/run_smoke_tests.sh   (or godot --headless --path game res://tests/smoke_test.tscn)
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const AnimationSuite := preload("res://tests/animation_suite.gd")
const WardenAnimationSuite := preload("res://tests/warden_animation_suite.gd")
const NeuromancerSuite := preload("res://tests/neuromancer_anim_suite.gd")
const CombatSmoke := preload("res://tests/combat_smoke.gd")
const SCAN_DIRS := ["res://scenes", "res://environments", "res://characters", "res://materials", "res://ui", "res://scripts", "res://combat"]
const SCENE_DIRS := ["res://scenes", "res://environments", "res://scenes/combat"]
const GRAYBOX := "res://scenes/levels/graybox.tscn"

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	for path in _files(SCAN_DIRS, ["gd", "tres", "gdshader"]):
		_check(load(path) != null, "load " + path)
	for path in _files(SCENE_DIRS, ["tscn"]):
		await _smoke_scene(path)
	await _controller_suite()
	await _cinematic_suite()
	await _combat_suite()
	await _animation_suite()
	await _neuromancer_animation_suite()


func _smoke_scene(path: String) -> void:
	var before := capture.snapshot()
	var packed: PackedScene = load(path)
	if not _check(packed != null, "load scene " + path):
		return
	var node := packed.instantiate()
	add_child(node)
	for i in 20:
		await get_tree().process_frame
	get_tree().paused = false
	node.queue_free()
	await get_tree().process_frame
	var after := capture.snapshot()
	_check(after == before, "scene runs clean: %s" % path)
	print("  scene ok  %s" % path)


# --- Controller behaviour in the graybox ------------------------------------

func _controller_suite() -> void:
	var level: Node3D = (load(GRAYBOX) as PackedScene).instantiate()
	add_child(level)
	var player: ThirdPersonCharacter = level.player
	await _physics(30)
	_check(player.is_on_floor(), "player lands on spawn floor")

	# Camera framing: behind and over the right shoulder.
	var cam := player.camera_rig.camera
	var local := player.global_transform.affine_inverse() * cam.global_position
	_check(local.z > 2.0 and local.x > 0.3 and local.y > 1.2, "camera sits behind right shoulder (%s)" % local)

	# Run.
	var start := player.global_position
	_press(&"move_forward")
	await _physics(45)
	var run_speed := player.get_horizontal_speed()
	_check(absf(run_speed - player.run_speed) < 0.3, "run speed %.2f ~ %.2f" % [run_speed, player.run_speed])
	_check(start.z - player.global_position.z > 2.0, "run moves forward")

	# Sprint.
	_press(&"sprint")
	await _physics(40)
	_check(player.is_sprinting and absf(player.get_horizontal_speed() - player.sprint_speed) < 0.4, "sprint speed %.2f" % player.get_horizontal_speed())
	_release(&"sprint")
	_release(&"move_forward")
	await _physics(30)
	_check(player.get_horizontal_speed() < 0.2, "stops when input released")

	# Walk toggle.
	_tap(&"walk_toggle")
	_press(&"move_forward")
	await _physics(30)
	_check(player.walk_mode and absf(player.get_horizontal_speed() - player.walk_speed) < 0.25, "walk toggle speed %.2f" % player.get_horizontal_speed())
	_release(&"move_forward")
	_tap(&"walk_toggle")
	await _physics(20)

	# Jump.
	_teleport(player, Vector3(-3, 0.05, 2))
	await _physics(15)
	var ground_y := player.global_position.y
	_tap(&"jump")
	var peak := ground_y
	for i in 40:
		await get_tree().physics_frame
		peak = maxf(peak, player.global_position.y)
	_check(peak - ground_y > 0.8, "jump apex %.2f m" % (peak - ground_y))
	await _physics(30)
	_check(player.is_on_floor(), "lands after jump")

	# Crouch.
	_tap(&"crouch")
	await _physics(40)
	var capsule := player.collision.shape as CapsuleShape3D
	_check(player.is_crouching and absf(capsule.height - player.crouch_height) < 0.05, "crouch capsule %.2f" % capsule.height)
	_tap(&"crouch")
	await _physics(40)
	_check(not player.is_crouching and absf(capsule.height - player.stand_height) < 0.05, "stand capsule %.2f" % capsule.height)

	# Aim.
	_press(&"aim")
	_press(&"move_forward")
	await _physics(40)
	_check(player.is_aiming and player.get_horizontal_speed() <= player.aim_speed + 0.1, "aim slows to %.2f" % player.get_horizontal_speed())
	_check(cam.fov < player.camera_rig.fov - 10.0, "aim zooms fov to %.1f" % cam.fov)
	_release(&"aim")
	_release(&"move_forward")
	await _physics(20)

	# Vault 0.5 m (box front face at z = -5.6).
	await _vault_check(player, Vector3(0, 0.05, -4.4), 0.5, true)
	# Mantle 1.6 m (front face at z = -23).
	await _vault_check(player, Vector3(0, 0.05, -22.2), 1.6, true)
	# 3 m wall must refuse (front face at z = -29).
	await _vault_check(player, Vector3(0, 0.05, -28.2), 3.0, false)

	# Camera collision: back to the facility south wall, camera must pull in.
	_teleport(player, Vector3(-16, 0.15, -11.0))
	await _physics(5)
	for i in 30:
		await get_tree().process_frame
	var boom := player.camera_rig.get_node(^"Yaw/Pitch/ShoulderArm/BoomArm") as SpringArm3D
	_check(boom.get_hit_length() < 1.5, "camera collides with wall (boom %.2f m)" % boom.get_hit_length())

	# Combat action hooks.
	var seen: Array[StringName] = []
	var on_action := func(a: StringName) -> void: seen.append(a)
	player.action_triggered.connect(on_action)
	for action in ThirdPersonCharacter.COMBAT_ACTIONS:
		_tap(action)
	await _physics(2)
	_check(seen.size() == ThirdPersonCharacter.COMBAT_ACTIONS.size(), "combat action hooks fire (%s)" % [seen])

	# Aim ray stops on enemies (layer 3), not only world geometry.
	var dummy := StaticBody3D.new()
	dummy.collision_layer = 4
	dummy.collision_mask = 0
	var dummy_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.6
	dummy_shape.shape = sphere
	dummy.add_child(dummy_shape)
	add_child(dummy)
	_teleport(player, Vector3(0, 0.05, 6))
	player.camera_rig.snap_to(0.0, 0.0)
	dummy.global_position = player.camera_rig.camera.global_position + Vector3(0, 0, -12)
	for i in 5:
		await get_tree().process_frame
	_check(player.camera_rig.get_aim_point().distance_to(dummy.global_position) < 0.7, "aim ray hits enemies")
	dummy.queue_free()

	# Runner swap with an AnimationTree present must rebind, not keep a freed reference.
	var stale_tree := AnimationTree.new()
	player.model.add_child(stale_tree)
	player.animation_tree = stale_tree
	player.set_definition(load("res://characters/sentinel.tres"))
	await get_tree().process_frame
	await _physics(3)
	_check(player.run_speed == 4.6 and player.model != null, "swap to Sentinel definition")
	_check(not is_instance_valid(player.animation_tree) or player.animation_tree != stale_tree, "swap drops the old AnimationTree")

	# Lighting presets.
	for i in level.PRESETS.size():
		level.apply_preset(i)
		for f in 10:
			await get_tree().process_frame
	_check(true, "lighting presets cycle")

	level.queue_free()
	await get_tree().process_frame


func _combat_suite() -> void:
	var suite := CombatSmoke.new()
	suite.name = "CombatSmoke"
	add_child(suite)
	await suite.run(Callable(self, "_check"))
	suite.queue_free()
	await get_tree().process_frame


func _neuromancer_animation_suite() -> void:
	var suite := NeuromancerSuite.new(get_tree())
	await suite.run(_check_for(suite))


## The per-suite check adapter: the suites keep their own tallies.
func _check_for(suite: RefCounted) -> Callable:
	return func(ok: bool, label: String) -> bool:
		checks += 1
		if not ok:
			failures.append("neuromancer: " + label)
			suite.failures.append(label)
			print("  FAIL %s" % label)
		elif OS.is_stdout_verbose():
			print("  pass %s" % label)
		return ok


func _animation_suite() -> void:
	var suite := AnimationSuite.new(get_tree())
	await suite.run(_check)
	var warden := WardenAnimationSuite.new(get_tree())
	await warden.run(_check)


func _vault_check(player: ThirdPersonCharacter, from: Vector3, height: float, expect: bool) -> void:
	_teleport(player, from)
	await _physics(10)
	var heights: Array[float] = []
	var states: Array[StringName] = []
	var on_vault := func(h: float) -> void:
		heights.append(h)
		states.append(player.state)
	player.vaulted.connect(on_vault)
	_press(&"move_forward")
	await _physics(2)
	_tap(&"jump")
	await _physics(60)
	_release(&"move_forward")
	await _physics(20)
	player.vaulted.disconnect(on_vault)
	if expect:
		_check(heights.size() == 1 and absf(heights[0] - height) < 0.1, "vault/mantle %.1f m (%s)" % [height, heights])
		var expected_state := &"mantle" if height > 1.0 else &"vault"
		_check(states.size() == 1 and states[0] == expected_state, "reads as %s at %.1f m (got %s)" % [expected_state, height, states])
		_check(player.global_position.y > height - 0.2 or player.global_position.z < from.z - 2.0, "ends on/over the %.1f m obstacle (%s)" % [height, player.global_position])
	else:
		_check(heights.is_empty(), "refuses %.1f m wall" % height)


# --- Intro cinematic -----------------------------------------------------------

const INTRO_SCENE := "res://scenes/cinematic/intro_cinematic.tscn"


func _cinematic_suite() -> void:
	await _cinematic_bay_hands_over()
	await _cinematic_dives_and_flares()
	await _cinematic_skips()
	await _cinematic_resumes()
	await _cinematic_runners()


## Beat one: the bay intro ends with the player in control on the shoulder rig, standing at the
## open ramp — not at the landing.
func _cinematic_bay_hands_over() -> void:
	Game.reset_intro()
	var intro: IntroCinematic = await _spawn_intro(false)
	_check(intro.beat == IntroCinematic.Beat.BAY, "intro opens in the bay (%s)" % intro.state())
	_check(not intro.player.input_enabled, "the bay intro starts without player control")
	_check(intro.cam.current and not intro.player.camera_rig.camera.current,
			"the bay intro opens on the cinematic camera")
	var guard := 0
	while intro.beat == IntroCinematic.Beat.BAY and guard < 1200:
		intro.advance(1.0 / 60.0)
		guard += 1
	_check(intro.beat == IntroCinematic.Beat.EDGE, "the bay intro hands over at the ramp (%s)" % intro.state())
	var player := intro.player
	_check(player.input_enabled, "hand control returns to the player in the bay")
	_check(not intro.cam.current and player.camera_rig.camera.current,
			"handoff hands the camera to the shoulder rig")
	_check(intro.is_at_bay_edge(), "the runner stands at the ramp edge (%s)" % intro.bay.lip_distance(player.global_position))
	_check(not intro.handed_off, "the run is not handed to the level yet")
	# The player really can walk: one second of forward input moves them at the lip.
	var start := player.global_position
	_press(&"move_forward")
	await _physics(12)
	_release(&"move_forward")
	_check(player.is_on_floor() and player.global_position.distance_to(start) > 0.2,
			"the player walks on the bay deck (%.2f m)" % player.global_position.distance_to(start))
	intro.queue_free()
	await get_tree().process_frame


## Beats two and three: the player's own jump turns into the head-down dive, the fall reaches its
## terminal speed, the flare changes the landing velocity, and the handoff puts the player back in
## control at the drop zone.
func _cinematic_dives_and_flares() -> void:
	Game.reset_intro()
	var intro: IntroCinematic = await _spawn_intro(false)
	while intro.beat == IntroCinematic.Beat.BAY:
		intro.advance(1.0 / 60.0)
	var events: Array[StringName] = []
	intro.jumped.connect(func() -> void: events.append(&"jump"))
	intro.trigger_jump()
	intro.advance(1.0 / 60.0)
	_check(events.has(&"jump") and intro.beat == IntroCinematic.Beat.DIVE,
			"the player's jump turns into the dive (%s)" % intro.state())
	_check(not intro.player.input_enabled, "the dive drives the runner, not the controller")
	_check(not intro.player.is_physics_processing(), "the controller is parked during the dive")
	# The body is head-down: the model's head axis points down the fall line.
	var head := intro.player.model_root.global_basis.y
	_check(head.y < -0.5, "the runner dives head first (head axis %s)" % head)
	# The camera is above and behind the back, looking down the fall line.
	var to_cam := intro.cam.global_position - intro.player.global_position
	_check(to_cam.y > 1.0 and to_cam.dot(intro.dive.direction()) < 0.0,
			"the dive camera sits above and behind (%s)" % to_cam)
	var terminal_reached := false
	var frames := 0
	while intro.beat != IntroCinematic.Beat.LANDED and frames < 4000:
		intro.advance(1.0 / 60.0)
		frames += 1
		if intro.dive.speed >= intro.dive.target_speed() - 0.5:
			terminal_reached = true
			break
	_check(terminal_reached, "the fall reaches its terminal speed (%.1f m/s)" % intro.dive.speed)
	_check(intro.dive.speed <= intro.dive.target_speed() + 0.01,
			"terminal speed is the ceiling (%.1f of %.1f)" % [intro.dive.speed, intro.dive.target_speed()])
	# The flare is offered low, so the fall runs on to the offer height first.
	while intro.dive_altitude() > intro.flare_min_height and frames < 4000:
		intro.advance(1.0 / 60.0)
		frames += 1
	# The flare: what the fall would have done untouched, against what the flare lands at.
	var unflared := intro.impact_estimate(false)
	intro.trigger_flare()
	intro.advance(1.0 / 60.0)
	_check(intro.beat == IntroCinematic.Beat.FLARE, "the flare opens on the player's call (%s)" % intro.state())
	var guard := 0
	while intro.beat != IntroCinematic.Beat.LANDED and guard < 4000:
		intro.advance(1.0 / 60.0)
		guard += 1
	_check(intro.beat == IntroCinematic.Beat.LANDED, "the dive reaches the ground (%s)" % intro.state())
	_check(intro.impact_speed < unflared * 0.6,
			"the flare changes the landing velocity (%.1f vs %.1f m/s)" % [intro.impact_speed, unflared])
	# Handoff: the player owns the runner on the drop zone, facing the facility.
	while not intro.handed_off and guard < 4000:
		intro.advance(1.0 / 60.0)
		guard += 1
	_check(intro.handed_off, "the landing hands control back")
	var player := intro.player
	_check(player.input_enabled, "the handoff gives the player the runner")
	_check(not intro.cam.current and player.camera_rig.camera.current,
			"the handoff hands the camera to the shoulder rig")
	_check(Game.spawn_set and Game.spawn_transform.origin.distance_to(intro.landing_point) < 0.05,
			"the spawn point is the landing point")
	_check(player.global_position.distance_to(intro.landing_point) < 0.05,
			"the runner stands on the landing point")
	_check(Game.intro_progress == 4, "intro progress reaches landed")
	await get_tree().process_frame
	var handoff_local := player.global_transform.affine_inverse() * player.camera_rig.camera.global_position
	_check(handoff_local.length() < 5.0, "handoff camera arrives on the runner's shoulder (%s)" % handoff_local)
	await _physics(24)
	_check(player.is_on_floor(), "runner stands on the ground after the drop")
	var rig_camera := player.camera_rig.camera
	# Measured in the rig's own yaw frame: the body stays unrotated (the campaign level rotates the
	# model and lets the rig own the yaw), so player-local space is not the frame the framing is in.
	var rig_space := Basis(Vector3.UP, player.camera_rig.get_yaw()).inverse()
	var camera_local := rig_space * (rig_camera.global_position - player.global_position)
	var chest := player.global_position + Vector3(0.0, 1.1, 0.0)
	var facing := (-rig_camera.global_basis.z).dot((chest - rig_camera.global_position).normalized())
	_check(camera_local.z > 2.0 and camera_local.y > 1.0 and camera_local.y < 3.4
			and camera_local.length() > 2.4 and camera_local.length() < 5.0 and facing > 0.6,
			"handoff camera sits behind the runner (%s, facing %.2f)" % [camera_local, facing])
	# A straight dive from the bay has to come down close enough to the marked zone to be the same
	# insertion point the mission uses.
	var off := Vector2(player.global_position.x - intro.zone_point.x,
			player.global_position.z - intro.zone_point.z).length()
	_check(off < 26.0, "a straight dive lands on the marked zone (%.1f m off)" % off)
	intro.queue_free()
	await get_tree().process_frame


## Escape skips to the landing, and skipping twice is harmless.
func _cinematic_skips() -> void:
	Game.reset_intro()
	var intro: IntroCinematic = await _spawn_intro(false)
	for i in 30:
		intro.advance(1.0 / 60.0)
	_check(intro.state() == &"bay", "intro starts in the bay (%s)" % intro.state())
	intro.skip()
	_check(intro.handed_off and intro.state() == &"landed", "skip lands the runner (%s)" % intro.state())
	_check(intro.player.input_enabled, "skip hands over control")
	intro.skip()
	_check(intro.handed_off, "skipping twice is a no-op")
	intro.advance(1.0 / 60.0)
	await _physics(4)
	_check(intro.player.is_on_floor(), "skipped runner stands on the drop zone")
	intro.queue_free()
	await get_tree().process_frame


## A quit mid-sequence resumes at the beat it stopped on instead of replaying the bay.
func _cinematic_resumes() -> void:
	Game.reset_intro()
	Game.intro_progress = 1
	var intro: IntroCinematic = await _spawn_intro(false, &"", false)
	_check(intro.state() == &"edge", "resumes at the bay edge with control (%s)" % intro.state())
	_check(intro.player.input_enabled, "a resumed run hands control straight back")
	for i in 60:
		intro.advance(1.0 / 60.0)
	_check(intro.state() == &"edge", "the resumed run waits for the player's jump")
	intro.queue_free()
	await get_tree().process_frame
	Game.reset_intro()


## Both runners drive the same sequence, with their own HUD skin.
func _cinematic_runners() -> void:
	for id in [&"killshot", &"sentinel"]:
		Game.reset_intro()
		var intro: IntroCinematic = await _spawn_intro(true, id)
		_check(intro.hud.skin == id, "HUD skin follows the runner (%s)" % id)
		_check(intro.player.definition.id == id, "sequence loads the %s model" % id)
		while intro.beat == IntroCinematic.Beat.BAY:
			intro.advance(1.0 / 60.0)
		intro.trigger_jump()
		intro.advance(1.0 / 60.0)
		_check(intro.beat == IntroCinematic.Beat.DIVE, "%s jumps from the ramp" % id)
		var guard := 0
		while not intro.handed_off and guard < 4000:
			intro.advance(1.0 / 60.0)
			guard += 1
		_check(intro.handed_off, "%s sequence completes" % id)
		intro.queue_free()
		await get_tree().process_frame


func _spawn_intro(showcase: bool, runner := &"", replay := true) -> IntroCinematic:
	var path := INTRO_SCENE
	if showcase:
		path = "res://scenes/cinematic/intro_showcase_%s.tscn" % runner
	var intro := (load(path) as PackedScene).instantiate() as IntroCinematic
	intro.replay = replay
	add_child(intro)
	intro.set_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	return intro


# --- Helpers -------------------------------------------------------------------

func _teleport(player: ThirdPersonCharacter, at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	player.model_root.rotation.y = 0.0
	player.camera_rig.snap_to(0.0)
	player.reset_physics_interpolation()


func _physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _press(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	e.strength = 1.0
	Input.parse_input_event(e)


func _release(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = false
	Input.parse_input_event(e)


func _tap(action: StringName) -> void:
	_press(action)
	_release(action)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		print("  FAIL  " + label)
	else:
		print("  pass  " + label)
	return ok


func _files(dirs: Array, extensions: Array) -> PackedStringArray:
	var out: PackedStringArray = []
	for dir in dirs:
		_walk(dir, extensions, out)
	out.sort()
	return out


func _walk(dir: String, extensions: Array, out: PackedStringArray) -> void:
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() in extensions:
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		_walk(dir.path_join(sub), extensions, out)


func _report() -> void:
	print("")
	print("checks: %d  failures: %d  errors: %d  warnings: %d" % [checks, failures.size(), capture.errors.size(), capture.warnings.size()])
	for e in capture.errors:
		print("  ERROR   " + e)
	for w in capture.warnings:
		print("  WARNING " + w)
	var ok := failures.is_empty() and capture.errors.is_empty() and capture.warnings.is_empty()
	print("SMOKE TESTS %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)
