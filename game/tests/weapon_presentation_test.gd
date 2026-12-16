## The weapon presentation contract: the intro never plays a bind pose or an empty hand, and aiming
## is a real sight picture rather than a zoomed shoulder view.
##
## Run: tests/run_weapon_presentation.sh
##      (or godot --headless --path game res://tests/weapon_presentation_test.tscn)
##
## What it holds the build to:
##
##   * every intro state (bay, jump, dive, landing) solves both hands onto the weapon it carries, for
##     all three runners — a state that falls back to the bind pose fails here, not on Khai's screen;
##   * the runner carries the weapon its loadout says it should, in the hand, in the bay and in the air;
##   * aiming enters the first-person sight camera and the hip-fire crosshair stands down;
##   * the two sight markers project onto the middle of the screen, together, within
##     `ALIGN_PX`, at both FOVs the camera can be in when the sight picture is up.
extends Node

const RUNNERS := {
	&"killshot": "res://scenes/cinematic/runner_killshot.tscn",
	&"sentinel": "res://scenes/cinematic/runner_sentinel.tscn",
	&"neuromancer": "res://scenes/cinematic/runner_neuromancer.tscn",
}
const WEAPONS := {
	&"killshot": &"rifle",
	&"sentinel": &"sword",
	&"neuromancer": &"",
}
const PLAYER := "res://scenes/player/player.tscn"
## States the intro puts a runner in, with the body pose and the carry target each one uses.
const STATES := [&"bay", &"leap", &"dive", &"land"]
## Hand-to-marker tolerance: the solve lands at 0.2 mm, so 5 mm is a regression, not a wobble.
const HAND_TOL := 0.005
## Sight alignment: the rear and front markers have to land on the same pixel, and that pixel has to
## be the middle of the screen. 0.25 mm of post error at a 0.58 m sight radius is 0.5 mrad, about
## 6 px on a 1280-wide frame at 52 degrees, so 6 px is the honest budget.
const ALIGN_PX := 6.0
## The field of view the sight camera is checked at besides the aim field.
const HIP_FOV := 70.0
## The eye the sight camera seats on has to sit clearly above the neck joint. The seat is on the
## weapon's optical line, so a weapon presented below the eye line puts it — and later the whole
## frame — inside the chest: the first pistol pass seated it 27 mm *below* the neck, with
## `Chest_Pec_Plate_R` the first thing the centre ray met. The shipped pistol seats +0.173 m and the
## rifle +0.150 m. The margin is 60 mm so a re-solve that slides the present back down towards the
## chest fails here rather than shipping. (Not a distance to the head bone: a first-person eye is at
## the face, inside the head's own shell — the head is off the sight camera's cull mask — and a rifle
## aim bladed across the chest is 0.30 m to the side of it and entirely correct.)
const EYE_ABOVE_NECK := 0.06

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	_floor()
	await _run()
	_report()


## An unfloored player falls, and a falling runner plays the airborne pose instead of the aim stance:
## the convergence this suite measures would be a different character's.
func _floor() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 0.4, 80.0)
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(0.0, -0.2, 0.0)
	add_child(body)


func _check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures.append(what)
		print("  FAIL  ", what)
	return ok


func _run() -> void:
	await _intro_states()
	await _aim_view()


## Every runner, every intro state: the weapon is in the hands and the arms are authored, not at rest.
func _intro_states() -> void:
	for runner: StringName in RUNNERS:
		var model := (load(RUNNERS[runner]) as PackedScene).instantiate() as Node3D
		add_child(model)
		await get_tree().process_frame
		var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
		if not _check(skeleton != null, "%s has a skeleton" % runner):
			continue
		var pose := ProceduralPose.new(skeleton)
		var weapon_id: StringName = WEAPONS[runner]
		var scene: PackedScene = null
		if weapon_id != &"":
			scene = load("res://assets/weapons/%s/%s.glb" % [weapon_id, weapon_id]) as PackedScene
		var carry := CarryPose.attach(model, scene)
		if weapon_id == &"":
			for state in STATES:
				pose.apply(_pose_for(state), 1.0)
				carry.hang()
				await get_tree().process_frame
				_check(not _arms_outstretched(skeleton), "%s %s: hands are not in the bind pose" % [runner, state])
			model.queue_free()
			continue
		_check(carry.ready(), "%s carries %s" % [runner, weapon_id])
		for state in STATES:
			pose.apply(_pose_for(state), 1.0)
			carry.hold(RunnerPoses.carry_frame(state) if runner == &"killshot"
					else RunnerPoses.blade_frame(), 1.0)
			await get_tree().process_frame
			await get_tree().process_frame
			carry.measure()
			_check(carry.grip_error < HAND_TOL,
					"%s %s: firing hand is on the grip (%.1f mm)" % [runner, state, carry.grip_error * 1000.0])
			if carry.two_handed:
				_check(carry.support_error < HAND_TOL,
						"%s %s: support hand is on the handguard (%.1f mm)"
						% [runner, state, carry.support_error * 1000.0])
		model.queue_free()
		await get_tree().process_frame


## The aim view: for each weapon the player aims and the camera has to be looking through the sights.
func _aim_view() -> void:
	var player := (load(PLAYER) as PackedScene).instantiate() as ThirdPersonCharacter
	add_child(player)
	## The player is interpolated, so the transform that is *drawn* is a physics tick behind the one
	## the sight camera seats itself on. Clearing the history after the spawn puts the two on the same
	## pose: without it the alignment is measured through a frame of parallax that the game does not
	## show, because the seat and the sight markers move together.
	player.reset_physics_interpolation()
	player.definition = load("res://characters/killshot.tres") as CharacterDefinition
	for i in 10:
		await get_tree().physics_frame
		await get_tree().process_frame
	var combat := player.get_node_or_null("Combat") as PlayerCombat
	if not _check(combat != null and combat.holder != null, "the runner has a combat kit"):
		return
	var camera_rig := player.camera_rig
	for weapon: StringName in AIM_WEAPONS:
		await _aim_weapon(player, combat, camera_rig, weapon)


## Convergence is the contract: from the hip, every weapon has to be on the sight line inside
## `CONVERGE_FRAMES`, through the whole vertical range the camera can look through, and it has to stay
## there while the player walks. The sight picture may only come up once it is.
const AIM_WEAPONS := [&"rifle", &"pistol"]
## Gaze pitches the convergence is tested at: level, and the two ends an aim can be asked for.
const AIM_PITCHES := [-45.0, 0.0, 30.0]
## Frames from the first aiming frame to a sight error inside the tolerance. Measured at 9-14 on the
## merged tree at 60 Hz, so 24 is the regression line, not the working figure.
const CONVERGE_FRAMES := 24
## Degrees of sight error the servo has to be inside once it has converged.
const CONVERGE_DEG := 1.0


func _aim_weapon(player: ThirdPersonCharacter, combat: PlayerCombat,
		camera_rig: ShoulderCamera, weapon: StringName) -> void:
	Input.action_release(&"aim")
	_check(combat.equip_named(weapon), "%s can be equipped by name" % weapon)
	await _settle_frames(12)
	var sights := WeaponSights.find(combat.holder.current_model)
	if not _check(sights.valid(), "the %s model carries Sight_Rear and Sight_Front" % weapon):
		return
	_check(camera_rig.sights != null and camera_rig.sights.valid(),
			"the camera took the %s's sights off the weapon" % weapon)
	for pitch: float in AIM_PITCHES:
		await _aim_case(player, combat, camera_rig, weapon, pitch)
	await _optic_case(player, combat, camera_rig, weapon)
	# The stance has to hold while the player moves, not only standing still: the blade, the chest
	# offset and the body's own turn all run through the same loop as the legs.
	camera_rig.snap_to(0.0, 0.0)
	await _settle_frames(10)
	Input.action_press(&"aim")
	Input.action_press(&"move_forward")
	await _settle_frames(CONVERGE_FRAMES)
	_check(camera_rig.sight_error_degrees() <= CONVERGE_DEG * 3.0,
			"the %s stays on the sights while walking (%.2f deg)" % [weapon,
					camera_rig.sight_error_degrees()])
	Input.action_release(&"move_forward")
	Input.action_release(&"aim")
	await _settle_frames(20)
	_check(not camera_rig.in_sight_picture(), "releasing aim leaves the sight picture")
	_check(camera_rig.sight_picture <= 0.0, "the sight picture releases to 0")


func _aim_case(player: ThirdPersonCharacter, combat: PlayerCombat, camera_rig: ShoulderCamera,
		weapon: StringName, pitch_deg: float) -> void:
	camera_rig.snap_to(0.0, deg_to_rad(pitch_deg))
	await _settle_frames(12)
	var start := camera_rig.sight_error_degrees()
	Input.action_press(&"aim")
	var frames := -1
	var worst_blade := 0.0
	var rose := false
	var flashed := false
	for i in CONVERGE_FRAMES + 40:
		await get_tree().physics_frame
		await get_tree().process_frame
		worst_blade = absf(player._aim_blade)
		if frames < 0 and camera_rig.sight_error_degrees() <= CONVERGE_DEG:
			frames = i + 1
		# the handover is one-way on the way in: the servo crosses the gate through the blend, and a
		# view that took the picture and gave it back a frame later reads as a flash
		if camera_rig.sight_picture >= 0.5:
			rose = true
		elif rose and camera_rig.sight_picture <= 0.05:
			flashed = true
		if frames >= 0 and camera_rig.sight_picture > 0.99:
			break
	## The loop leaves the moment the blend crosses 0.99, which is one or two frames short of the
	## seat: the sight camera is still easing from the shoulder onto the optics, and the markers are
	## read live while the camera is seated on the frame before. Measure the picture the player
	## actually sits in, not the frame it arrives.
	await _settle_frames(8)
	var label := "%s at %+.0f deg" % [weapon, pitch_deg]
	_check(start > 10.0, "%s: the hip stance is off the aim to begin with (%.1f deg)" % [label, start])
	_check(not flashed, "%s: the view takes the sight picture and keeps it" % label)
	_check(frames > 0 and frames <= CONVERGE_FRAMES,
			"%s: the sights converge in %d frames (limit %d)" % [label, frames, CONVERGE_FRAMES])
	_check(camera_rig.sight_error_degrees() <= CONVERGE_DEG,
			"%s: the sight line settles on the gaze (%.2f deg)" % [label,
					camera_rig.sight_error_degrees()])
	_check(absf(player._aim_blade) < deg_to_rad(player.aim_blade_max) - 0.001,
			"%s: the blade is inside its clamp (%.1f of %.0f deg)" % [label,
					rad_to_deg(worst_blade), player.aim_blade_max])
	_check(camera_rig.in_sight_picture(), "%s: the view is the first-person sight picture" % label)
	_check(_aligned(camera_rig, label), "%s: the sights are aligned in the middle of the screen" % label)
	_check(_ray_agrees(combat, camera_rig) <= 1.0,
			"%s: the shot leaves the muzzle down the sight line (%.2f deg)" % [label,
					_ray_agrees(combat, camera_rig)])
	# The other FOV the sight camera can be in: frozen so the rig's own per-frame write does not
	# overwrite it, because the seat has to hold at either field.
	var view := camera_rig.active_camera()
	camera_rig.set_process(false)
	var held := view.fov
	view.fov = HIP_FOV
	await _settle_frames(2)
	_check(_aligned(camera_rig, label + " at %.0f deg fov" % HIP_FOV),
			"%s: the sights stay aligned at the hip field of view" % label)
	view.fov = held
	camera_rig.set_process(true)
	Input.action_release(&"aim")
	await _settle_frames(20)


## The eye line and the aiming mark. The sight camera seats the eye on the weapon's optical line, so
## where that line is in the body is a weapon-and-stance question, not a camera one: a pistol presented
## at chest height seats the eye inside the chest, and a rifle whose markers are below its own optic
## looks over the receiver. Both showed up green on the pixel checks, which only ever proved the seat.
func _optic_case(player: ThirdPersonCharacter, combat: PlayerCombat, camera_rig: ShoulderCamera,
		weapon: StringName) -> void:
	var model: Node3D = combat.holder.current_model
	var reticle := model.find_child("Optic_Reticle", true, false) as Node3D if model else null
	Input.action_release(&"aim")
	camera_rig.snap_to(0.0, 0.0)
	await _settle_frames(16)
	if weapon == &"rifle" and not _check(reticle != null, "the rifle's optic carries a reticle"):
		return
	if weapon == &"rifle":
		_check(not reticle.visible, "the reticle is off at the hip")
	Input.action_press(&"aim")
	## Wait for the picture rather than for a frame count: the seat is still easing onto the optics
	## for a few frames after the blend crosses 0.99, and a reticle measured mid-ease reads as a miss.
	var seated := false
	for i in CONVERGE_FRAMES + 40:
		await get_tree().physics_frame
		await get_tree().process_frame
		if camera_rig.sight_picture > 0.99:
			seated = true
			break
	_check(seated, "the %s takes the sight picture for the eye line" % weapon)
	await _settle_frames(6)
	var eye := camera_rig.sights.eye_point(camera_rig.sight_relief)
	var skeleton := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var neck := skeleton.global_transform \
			* skeleton.get_bone_global_pose(skeleton.find_bone("Neck")).origin
	_check(eye.y - neck.y > EYE_ABOVE_NECK,
			"the %s seats the eye above the neck, not inside the chest (%+.3f m)" % [weapon,
					eye.y - neck.y])
	if weapon == &"rifle":
		_check(reticle.visible, "the reticle is on in the sight picture")
		## The reticle's own origin is the aiming point, so it has to be the pixel the sights are on.
		var centre := Vector2(get_viewport().get_visible_rect().size) * 0.5
		var px := camera_rig.active_camera().unproject_position(reticle.global_position)
		_check(px.distance_to(centre) <= ALIGN_PX,
				"the reticle is on the centre pixel (%.1f px)" % px.distance_to(centre))
	Input.action_release(&"aim")
	await _settle_frames(24)
	if weapon == &"rifle":
		_check(not reticle.visible, "the reticle goes off when the aim is released")


## Angle in degrees between the weapon's optical axis and the shot it would fire: the gun fires from
## the muzzle at the point the camera is looking at, so the two have to meet at range.
func _ray_agrees(combat: PlayerCombat, camera_rig: ShoulderCamera) -> float:
	var muzzle: Node3D = combat.holder.muzzle()
	if muzzle == null:
		return 180.0
	## A point on the sight line at 30 m, not a physics hit: the ray has to agree with the sights, and
	## a hit that lands on the player's own cover would say more about the stage than the aim.
	var view := camera_rig.active_camera()
	var aim := view.global_position - view.global_basis.z * 30.0
	var shot := (aim - muzzle.global_position).normalized()
	return rad_to_deg(shot.angle_to(camera_rig.sights.axis()))


func _settle_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


## Both sight markers on the centre pixel, and on the same pixel.
func _aligned(camera_rig: ShoulderCamera, label: String) -> bool:
	var view := camera_rig.active_camera()
	var centre := view.get_viewport().get_visible_rect().size * 0.5
	var rear := view.unproject_position(camera_rig.sights.rear_point())
	var front := view.unproject_position(camera_rig.sights.front_point())
	var ok := true
	ok = _check(rear.distance_to(centre) <= ALIGN_PX,
			"%s: rear sight is on the middle of the screen (%.1f px)" % [label, rear.distance_to(centre)]) and ok
	ok = _check(front.distance_to(centre) <= ALIGN_PX,
			"%s: front sight is on the middle of the screen (%.1f px)" % [label, front.distance_to(centre)]) and ok
	## The markers are read live and the camera was seated on the previous frame's pose, so the two can
	## differ by that one frame of idle sway; the budget is the same 6 px as the centre gate.
	ok = _check(rear.distance_to(front) <= ALIGN_PX,
			"%s: the two sights are aligned with each other (%.1f px)" % [label, rear.distance_to(front)]) and ok
	return ok


func _pose_for(state: StringName) -> Array:
	match state:
		&"leap":
			return RunnerPoses.leap()
		&"dive":
			return RunnerPoses.dive(0.0, 0.0)
		&"land":
			return RunnerPoses.land_absorb()
		_:
			return RunnerPoses.braced()


## True when both hands sit where a T-pose would put them (the defect this suite exists for).
func _arms_outstretched(skeleton: Skeleton3D) -> bool:
	for side in ["Left", "Right"]:
		var bone := skeleton.find_bone(side + "Hand")
		if bone < 0:
			continue
		var posed := skeleton.get_bone_global_pose(bone).origin
		var rest := skeleton.get_bone_global_rest(bone).origin
		if posed.distance_to(rest) < 0.12:
			return true
	return false


func _report() -> void:
	if failures.is_empty():
		print("SMOKE weapon presentation: %d checks green" % checks)
		get_tree().quit(0)
	else:
		print("SMOKE weapon presentation: %d checks, %d failed" % [checks, failures.size()])
		for f in failures:
			print("  - ", f)
		get_tree().quit(1)
