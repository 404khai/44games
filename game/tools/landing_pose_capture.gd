## Stills of the runner's touchdown, from the cinematic's own camera and from the side.
##
## Two modes, both driven on a fixed clock so a frame is the same frame on every run:
##
##   godot --path game --resolution 1280x720 res://tools/landing_pose_capture.tscn -- \
##       mode=intro out=/abs/dir tag=before [runner=killshot] [speed=heavy|flared] [preset=1]
##   godot --path game --resolution 1280x720 res://tools/landing_pose_capture.tscn -- \
##       mode=clip out=/abs/dir tag=before [runner=sentinel] [clip=land_hard] [frames=0,0.17,0.4,0.73]
##
## `mode=intro` lands the opening sequence (the whole fall is stepped without rendering, so it costs
## one render per kept frame) and writes the touchdown plus half a second and a second after it, from
## the landing camera and from three metres off the runner's right shoulder. `mode=clip` puts one
## runner's own animation library on a lit stage and renders named times of one clip from the same
## side camera, for the landings the third-person machine plays.
##
## `speed=flared` opens the air brake at the last legal moment, so the impact is the light one; the
## default is the burst-free fall, which is the hard landing the brief is about.
extends Node

const INTRO := preload("res://scenes/cinematic/intro_cinematic.tscn")
const PRESET := preload("res://environments/preset_exterior_haze.tscn")
const STAGE_FLOOR := preload("res://materials/gb_concrete.tres")
const RUNNER_SCENES := {
	"killshot": "res://scenes/characters/killshot.tscn",
	"sentinel": "res://scenes/characters/sentinel.tscn",
	"neuromancer": "res://scenes/characters/neuromancer.tscn",
}
## Times the intro sheet keeps, in seconds from the touchdown frame.
const LANDING_TIMES := [0.0, 0.5, 1.0]

var opts := {}
var out_dir := "user://landing_pose"
var tag := "before"
var preset_index := 1
var side_cam: Camera3D
var _view: SubViewport
var shot := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := String(arg).split("=", true, 1)
		opts[kv[0].trim_prefix("--")] = kv[1] if kv.size() > 1 else "1"
	out_dir = String(opts.get("out", out_dir))
	tag = String(opts.get("tag", tag))
	preset_index = int(opts.get("preset", str(preset_index)))
	DirAccess.make_dir_recursive_absolute(out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# The side picture is rendered through a viewport of its own: the sequence gives the camera to the
	# shoulder rig, which re-seats it every frame, and a capture that fought it for `current` would be
	# photographing whichever of the two won. A SubViewport on the same world has its own camera and
	# no one to take it off.
	_view = SubViewport.new()
	_view.size = Vector2i(int(opts.get("width", "960")), int(opts.get("height", "540")))
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.own_world_3d = false
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	side_cam = Camera3D.new()
	side_cam.fov = 42.0
	_view.add_child(side_cam)
	side_cam.current = true
	await run()
	print("landing pose capture: %d stills in %s" % [shot, out_dir])
	get_tree().quit(0)


func run() -> void:
	var mode := String(opts.get("mode", "intro"))
	if mode == "clip":
		await _clip_sheet()
		return
	var runners: Array = [String(opts.get("runner", ""))] if opts.has("runner") else \
			["killshot", "sentinel", "neuromancer"]
	for runner in runners:
		await _intro_sheet(String(runner))


# --- the opening sequence ------------------------------------------------------------------------

func _intro_sheet(runner: String) -> void:
	var intro := INTRO.instantiate() as IntroCinematic
	intro.forced_runner = StringName(runner)
	intro.hold_after_landing = true
	intro.replay = true
	add_child(intro)
	await get_tree().process_frame
	intro.call(&"apply_preset", preset_index)
	intro.bay_intro_seconds = 0.4
	intro.set_physics_process(false)
	var guard := 0
	while intro.beat == IntroCinematic.Beat.BAY and guard < 400:
		intro.advance(0.05)
		guard += 1
	intro.trigger_jump()
	guard = 0
	var flared := String(opts.get("speed", "heavy")) == "flared" or opts.has("flare")
	if opts.has("flare"):
		# The air brake, for the sheet: stop on the frame the flare has opened and hold it.
		var flare_last := -1.0
		guard = 0
		while intro.beat != IntroCinematic.Beat.LANDED and guard < 4000:
			if intro.call(&"dive_altitude") <= 100.0 and intro.beat != IntroCinematic.Beat.FLARE:
				intro.trigger_flare()
			elif intro.beat == IntroCinematic.Beat.FLARE:
				flare_last = intro.beat_time
				if flare_last >= 0.45:
					break
			intro.advance(0.05)
			guard += 1
		for t: float in [0.0]:
			await _still(intro, "cinematic", runner, t)
			await _still(intro, "threequarter", runner, t)
		remove_child(intro)
		intro.queue_free()
		await get_tree().process_frame
		return
	var flare_sent := false
	while intro.beat != IntroCinematic.Beat.LANDED and guard < 4000:
		if flared and not flare_sent and intro.call(&"dive_altitude") <= 100.0:
			intro.trigger_flare()
			flare_sent = true
		intro.advance(0.05)
		guard += 1
		if guard % 100 == 0:
			print("  %s: step %d beat %d altitude %.1f" % [runner, guard, intro.beat,
					intro.call(&"dive_altitude")])
	print("%s: touchdown at %.1f m/s%s" % [runner, intro.impact_speed,
			" (flared at %.0f m)" % intro.flared_at if intro.flared_at >= 0.0 else ""])
	# The sequence hands the camera to the shoulder rig on the landing frame, and that rig re-seats
	# its camera every frame: stand both down so a view can be moved for the side still.
	intro.set_process(false)
	intro.player.camera_rig.set_process(false)
	intro.player.camera_rig.set_physics_process(false)
	print("  camera after touchdown: %s" % str(get_viewport().get_camera_3d().get_path()))
	var clock := 0.0
	for t: float in LANDING_TIMES:
		while clock < t - 0.0001:
			intro.advance(0.05)
			clock += 0.05
		await _still(intro, "cinematic", runner, t)
		await _still(intro, "side", runner, t)
		await _still(intro, "threequarter", runner, t)
	# ...and one more, where the hold has settled into the stance the mission starts from.
	while clock < 1.6 - 0.0001:
		intro.advance(0.05)
		clock += 0.05
	await _still(intro, "side", runner, 1.6)
	await _still(intro, "threequarter", runner, 1.6)
	remove_child(intro)
	intro.queue_free()
	await get_tree().process_frame




# --- the third-person landings --------------------------------------------------------------------

func _clip_sheet() -> void:
	var runner := String(opts.get("runner", "sentinel"))
	var clip := String(opts.get("clip", "land_hard"))
	var short := String(opts.get("short", clip))
	var times: Array = []
	for token in String(opts.get("frames", "0.0,0.17,0.4,0.73")).split(","):
		times.append(float(token))
	var stage := Node3D.new()
	add_child(stage)
	var preset := PRESET.instantiate()
	stage.add_child(preset)
	var floor_mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(14.0, 0.4, 14.0)
	floor_mesh.mesh = box
	floor_mesh.material_override = STAGE_FLOOR
	floor_mesh.position = Vector3(0.0, -0.2, 0.0)
	stage.add_child(floor_mesh)
	var scene := (load(RUNNER_SCENES[runner]) as PackedScene).instantiate()
	stage.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	var tree := scene.get_node_or_null("AnimationTree") as AnimationTree
	if tree:
		tree.active = false
	var player := scene.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player == null:
		printerr("landing pose capture: %s has no AnimationPlayer" % runner)
		return
	var skeleton := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	side_cam.global_position = Vector3(3.5, 1.15, 0.0)
	side_cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)
	player.play(clip)
	await get_tree().process_frame
	for t: float in times:
		player.seek(t, true)
		skeleton.force_update_all_bone_transforms()
		await _still(null, "side", "%s_%s" % [runner, short], t)
		side_cam.global_position = Vector3(0.0, 1.05, 3.5)
		player.seek(t, true)
		skeleton.force_update_all_bone_transforms()
		await _still(null, "back", "%s_%s" % [runner, short], t)
		side_cam.global_position = Vector3(3.5, 1.15, 0.0)
		side_cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)
	stage.queue_free()
	await get_tree().process_frame


# --- frames ---------------------------------------------------------------------------------------

func _still(intro: IntroCinematic, view: String, runner: String, t: float) -> void:
	var image: Image
	if intro != null and view == "cinematic":
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		image = get_viewport().get_texture().get_image()
	else:
		# Every other view comes through a viewport of its own. Moving the sequence's camera is not
		# possible: the shoulder rig re-seats it through a SpringArm3D every frame, so a capture that
		# wrote a transform onto it photographed the rig's own answer instead.
		_aim(intro, view)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		image = _view.get_texture().get_image()
	image.save_png("%s/%s_%s_%s_%04d.png" % [out_dir, tag, runner, view, int(round(t * 100.0))])
	shot += 1


## Point the side camera at the runner for a named view.
func _aim(intro: IntroCinematic, view: String) -> void:
	if intro == null:
		return
	var at: Vector3 = intro.player.global_position
	var basis: Basis = intro.player.model_root.transform.basis
	var right: Vector3 = basis.x.normalized()
	var forward: Vector3 = basis.z.normalized()
	match view:
		"side":
			side_cam.global_position = at + right * 4.3 + Vector3.UP * 1.1
			side_cam.fov = 38.0
		"threequarter":
			side_cam.global_position = at + right * 2.9 + forward * 2.4 + Vector3.UP * 1.35
			side_cam.fov = 40.0
		_:
			side_cam.global_position = at + right * 4.3 + Vector3.UP * 1.1
			side_cam.fov = 38.0
	side_cam.look_at(at + Vector3.UP * 0.9, Vector3.UP)
