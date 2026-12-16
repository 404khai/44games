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

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	await _run()
	_report()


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


## The aim view: the player aims the rifle and the camera has to be looking through the sights.
func _aim_view() -> void:
	# Ground under the runner: an unfloored body falls, and the sight markers run 0.2 m a frame past
	# the seat the camera took, so the alignment check would measure gravity rather than the seat.
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CombatTeam.LAYER_WORLD
	floor_body.collision_mask = 0
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(60.0, 1.0, 60.0)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	add_child(floor_body)
	var player := (load(PLAYER) as PackedScene).instantiate() as ThirdPersonCharacter
	add_child(player)
	player.reset_physics_interpolation()
	player.definition = load("res://characters/killshot.tres") as CharacterDefinition
	for i in 6:
		await get_tree().process_frame
	var combat := player.get_node_or_null("Combat") as PlayerCombat
	if not _check(combat != null and combat.holder != null, "the runner has a combat kit"):
		return
	_check(combat.equip_named(&"rifle"), "the rifle can be equipped by name")
	for i in 4:
		await get_tree().process_frame
	var sights := WeaponSights.find(combat.holder.current_model)
	if not _check(sights.valid(), "the rifle model carries Sight_Rear and Sight_Front"):
		return
	var camera_rig := player.camera_rig
	_check(camera_rig.sights != null and camera_rig.sights.valid(), "the camera took the sights off the weapon")

	# aim as the player aims: through the action map, because the controller reads the action and
	# overwrites any flag the test sets by hand
	Input.action_press(&"aim")
	for i in 90:
		await get_tree().process_frame
	_check(camera_rig.in_sight_picture(), "aiming enters the first-person sight picture")
	_check(camera_rig.sight_picture > 0.99, "the sight picture settles at 1 (%.2f)" % camera_rig.sight_picture)
	_check(absf(camera_rig.sight_relief - 0.115) < 0.001, "the rifle's eye relief comes from the weapon resource")
	_check(camera_rig.sight_error_degrees() < 1.5,
			"the chest leads the camera onto the sights (%.2f deg)" % camera_rig.sight_error_degrees())
	_check(_aligned(camera_rig, "aim fov"), "the sights are aligned in the middle of the screen")

	# the same seat has to be right at the other FOV the camera can hold while the sight picture is up
	var held := camera_rig.active_camera().fov
	camera_rig.active_camera().fov = 70.0
	await get_tree().process_frame
	_check(_aligned(camera_rig, "hip fov"), "the sights stay aligned at 70 degrees")
	camera_rig.active_camera().fov = held

	Input.action_release(&"aim")
	for i in 30:
		await get_tree().process_frame
	_check(not camera_rig.in_sight_picture(), "releasing aim leaves the sight picture")
	_check(camera_rig.sight_picture <= 0.0, "the sight picture releases to 0")
	floor_body.queue_free()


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
	ok = _check(rear.distance_to(front) <= ALIGN_PX * 0.5,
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
