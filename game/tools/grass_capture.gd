## Per-frame capture of the grass lab: the runner walking, sprinting and crouching through the stand,
## and the dropship's wash lying the stand down and letting it back up.
##
##   Godot --path game --resolution 1600x900 res://tools/grass_capture.tscn -- \
##       --out /abs/dir [--only reel|stills] [--width 1600] [--height 900]
##
## Needs a real window (Xvfb plus lavapipe on a GPU-less machine), like tools/capture.gd. Each reel
## is written as PNG frames into <out>/<name>/ for ffmpeg; every still as a single PNG. The tool
## prints the mover buffer it saw at each capture, so the frames and the numbers come from one run.
extends Node

const LAB := "res://scenes/test/grass_lab.tscn"

## Reels: where the runner starts, how it moves, how long to film, and where the camera sits.
const REELS := [
	{"name": "01_walk_through", "start": Vector3(0.0, 0.2, 6.8), "gait": "walk", "frames": 220,
		"until_z": -3.5,
		"camera": Vector3(6.4, 1.9, 1.2), "look": Vector3(0.0, 0.7, 0.6), "fov": 46.0},
	{"name": "02_sprint_through", "start": Vector3(0.0, 0.2, 7.0), "gait": "sprint", "frames": 150,
		"until_z": -4.0,
		"camera": Vector3(6.8, 2.1, 1.6), "look": Vector3(0.0, 0.7, 0.4), "fov": 48.0},
	{"name": "03_crouch_through", "start": Vector3(0.0, 0.2, 6.4), "gait": "crouch", "frames": 260,
		"until_z": -3.0,
		"camera": Vector3(5.6, 1.15, 1.2), "look": Vector3(0.0, 0.35, 0.4), "fov": 42.0},
	{"name": "04_wash_over", "start": Vector3(0.0, 0.2, 22.0), "gait": "still", "frames": 126,
		"camera": Vector3(7.5, 3.0, 5.0), "look": Vector3(0.5, 0.5, 0.5), "fov": 52.0},
]

## Stills are framed relative to wherever the runner ends up, so the body is in shot and the parted
## lane is behind it: a fixed camera would film empty grass once the runner has walked on.
const STILL_VIEWS := [
	{"name": "10_stand_wide", "offset": Vector3(7.0, 3.4, 7.0), "look_offset": Vector3(-1.5, 0.4, 0.0),
		"fov": 48.0},
	{"name": "11_parted_lane", "offset": Vector3(-3.1, 1.9, 0.8), "look_offset": Vector3(0.0, 0.5, 0.0),
		"fov": 44.0},
	{"name": "12_parted_overhead", "offset": Vector3(0.3, 6.2, 1.6), "look_offset": Vector3(0.0, 0.0, 0.0),
		"fov": 50.0},
	{"name": "13_no_mover", "offset": Vector3(-3.1, 1.9, 0.8), "look_offset": Vector3(0.0, 0.5, 0.0),
		"fov": 44.0},
]

var lab: Node3D
var camera: Camera3D
var out_dir := "user://grass_capture"
var _only := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = _arg(args, "--out", out_dir)
	_only = _arg(args, "--only", "")
	# Software rendering spends a second or more per frame, and a process frame is allowed eight
	# physics steps: a scripted walk would jump a metre between captured frames. One step a frame turns
	# the reels into a real per-frame sequence (time dilation, not slow motion of a skipped walk).
	Engine.max_physics_steps_per_frame = 1
	lab = (load(LAB) as PackedScene).instantiate()
	add_child(lab)
	for i in 30:
		await get_tree().process_frame
	if not args.has("--full-fog"):
		# Software rasterisation (no GPU) spends most of a frame in volumetric fog. The proof is
		# about blades parting, so the capture set runs with depth fog and no volumetric pass; the
		# level itself is untouched.
		for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			var env: Environment = (node as WorldEnvironment).environment
			if env != null:
				env.volumetric_fog_enabled = false
				env.ssao_enabled = false
	camera = Camera3D.new()
	camera.name = "CaptureCamera"
	camera.near = 0.05
	camera.far = 400.0
	add_child(camera)
	camera.current = true
	print("stand: %d clumps, %d materials, %d covered cells, built in %d ms"
		% [int(lab.get(&"clump_count")), Vegetation.registered_materials,
			Vegetation.covered_cells, int(lab.get(&"build_msec"))])
	if _only != "stills":
		await _reels()
	if _only != "reel":
		await _stills()
	print("capture done: %s" % out_dir)
	get_tree().quit(0)


## Reels are driven by where the runner is, not by a frame count: under software rendering one
## process frame can carry 0.13 s of physics, so a fixed number of frames would run the body clean out
## of the stand before the reel ended.
func _reels() -> void:
	for reel: Dictionary in REELS:
		var dir := "%s/%s" % [out_dir, reel["name"]]
		DirAccess.make_dir_recursive_absolute(dir)
		_place_camera(reel["camera"], reel["look"], float(reel.get("fov", 50.0)))
		lab.call(&"place_runner", reel["start"], 0.0)
		_set_gait(String(reel["gait"]))
		for i in 8:
			await get_tree().process_frame
		var gait := String(reel["gait"])
		# the wash spray fills the lens from three metres away: it only joins its own reel
		_park_wash(5.5, Vector3(40.0, 0.0, 0.0))
		if gait != "still":
			Input.action_press(&"move_forward")
		var shot := 0
		var target: float = reel.get("until_z", -99.0)
		for frame in int(reel["frames"]):
			await get_tree().process_frame
			if frame == 8 and String(reel["name"]).begins_with("04"):
				_park_wash(1.4, Vector3(4.0, 0.0, 1.0))
			if frame % 1 == 0:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/f%04d.png" % [dir, shot])
				shot += 1
			if gait != "still" and (lab.get(&"player") as Node3D).global_position.z <= target:
				break
		if gait != "still":
			Input.action_release(&"move_forward")
		_set_gait("walk")
		_park_wash(5.5, Vector3(40.0, 0.0, 0.0))
		print("reel %s: %d frames, ended at %s" % [reel["name"], shot,
			(lab.get(&"player") as Node3D).global_position])


func _stills() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	lab.call(&"place_runner", Vector3(1.6, 0.2, 5.0), 0.0)
	for i in 10:
		await get_tree().process_frame
	Input.action_press(&"move_forward")
	for i in 200:
		await get_tree().process_frame
		if (lab.get(&"player") as Node3D).global_position.z <= 1.2:
			break
	Input.action_release(&"move_forward")
	for i in 12:
		await get_tree().process_frame
	_park_wash(5.5, Vector3(40.0, 0.0, 0.0))
	var spot: Vector3 = (lab.get(&"player") as Node3D).global_position
	print("stills around the runner at %s" % spot)
	for view: Dictionary in STILL_VIEWS:
		if String(view["name"]).ends_with("no_mover"):
			# the same view with nothing in it: the reference for "the blades are only parted
			# because a body is there"
			lab.call(&"place_runner", Vector3(0.0, 0.2, 26.0), 0.0)
			for i in 30:
				await get_tree().process_frame
		_place_camera(spot + view["offset"], spot + view["look_offset"], float(view["fov"]))
		for i in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%s.png" % [out_dir, view["name"]]
		get_viewport().get_texture().get_image().save_png(path)
		print("still %s (push beside runner %.3f m)" % [path,
			Vegetation.sample_push_at(Vector3(spot.x + 0.6, 0.0, spot.z)).length()])


func _set_gait(gait: String) -> void:
	match gait:
		"sprint":
			Input.action_press(&"sprint")
		"crouch":
			lab.call(&"toggle_crouch")
		"walk", "still":
			Input.action_release(&"sprint")
			if bool(lab.get(&"player").is_crouching):
				lab.call(&"toggle_crouch")


func _park_wash(height: float, at := Vector3(4.0, 0.0, 1.0)) -> void:
	var wash: Node3D = lab.get(&"wash") as Node3D
	wash.global_position = Vector3(at.x, height, at.z)


func _place_camera(at: Vector3, look: Vector3, fov: float) -> void:
	camera.fov = fov
	camera.global_position = at
	camera.look_at(look, Vector3.UP)


func _arg(args: PackedStringArray, name: String, fallback: String) -> String:
	for i in args.size():
		if args[i] == name and i + 1 < args.size():
			return args[i + 1]
	return fallback
