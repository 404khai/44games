## Renders the movement gym: station stills and short scripted traversal reels, in one process.
##
##   Godot --path game --resolution 1600x900 res://tools/movement_capture.tscn -- \
##       --out /abs/dir [--only reel|stills] [--width 1600] [--height 900]
##
## Needs a real window (Xvfb plus lavapipe on a GPU-less machine), like tools/capture.gd. Each reel
## is written as PNG frames into <out>/<name>/ for ffmpeg, and every still as <out>/<NN>_<name>.png.
extends Node

const GYM := "res://scenes/tests/movement_gym.tscn"

## Station viewpoints: where to stand, and where to look.
const STILLS := [
	{"name": "01_hurdles", "at": Vector3(0, 0.05, -6.8), "yaw": 0.0, "pitch": -6.0},
	{"name": "02_speed_vault", "at": Vector3(0, 0.05, -13.4), "yaw": 0.0, "pitch": -6.0},
	{"name": "03_crates", "at": Vector3(2.2, 0.05, -20.4), "yaw": -18.0, "pitch": -5.0},
	{"name": "04_window", "at": Vector3(0, 0.05, -29.4), "yaw": 0.0, "pitch": -4.0},
	{"name": "05_ledges", "at": Vector3(2.4, 0.05, -37.4), "yaw": -22.0, "pitch": 8.0},
	{"name": "06_shaft", "at": Vector3(3.0, 0.05, -53.4), "yaw": -14.0, "pitch": 10.0},
	{"name": "07_ladder", "at": Vector3(2.6, 0.05, -60.4), "yaw": -16.0, "pitch": 12.0},
	{"name": "08_pipe", "at": Vector3(2.4, 0.05, -65.4), "yaw": -18.0, "pitch": 8.0},
	{"name": "09_gaps", "at": Vector3(0, 2.55, -77.4), "yaw": 0.0, "pitch": -4.0},
	{"name": "10_slide", "at": Vector3(0, 2.3, -114.6), "yaw": 0.0, "pitch": -12.0},
	{"name": "11_drop", "at": Vector3(2.6, 4.3, -121.4), "yaw": -20.0, "pitch": 6.0},
	{"name": "12_sprint_lane", "at": Vector3(8.0, 0.05, 3.0), "yaw": 0.0, "pitch": -5.0},
]

## Scripted traversal reels. `actions` are physics ticks: kind is press / release / tap.
const REELS := [
	{
		"name": "reel_hurdles",
		"start": Vector3(0, 0.05, -6.8),
		"yaw": 0.0,
		"length": 150,
		"actions": [
			[1, "press", &"move_forward"], [1, "press", &"sprint"],
			[46, "tap", &"jump"], [62, "tap", &"jump"], [78, "tap", &"jump"],
			[150, "release", &"move_forward"], [150, "release", &"sprint"],
		],
	},
	{
		"name": "reel_speed_vault",
		"start": Vector3(0, 0.05, -13.2),
		"yaw": 0.0,
		"length": 120,
		"actions": [
			[1, "press", &"move_forward"], [1, "press", &"sprint"],
			[44, "tap", &"jump"],
			[120, "release", &"move_forward"], [120, "release", &"sprint"],
		],
	},
	{
		"name": "reel_window_dive",
		"start": Vector3(0, 0.05, -29.2),
		"yaw": 0.0,
		"length": 110,
		"actions": [
			[1, "press", &"move_forward"], [1, "press", &"sprint"],
			[30, "tap", &"jump"],
			[110, "release", &"move_forward"], [110, "release", &"sprint"],
		],
	},
	{
		"name": "reel_ledge",
		"start": Vector3(0, 2.1, -39.0),
		"yaw": 0.0,
		"length": 190,
		"actions": [
			[1, "press", &"move_forward"],
			[40, "release", &"move_forward"], [40, "press", &"move_right"],
			[80, "release", &"move_right"], [80, "press", &"move_forward"],
			[92, "tap", &"jump"],
			[190, "release", &"move_forward"],
		],
	},
	{
		"name": "reel_burst_gap",
		"start": Vector3(0, 2.55, -90.4),
		"yaw": 0.0,
		"length": 150,
		"actions": [
			[1, "press", &"move_forward"], [1, "press", &"sprint"],
			[34, "tap", &"jump"], [46, "tap", &"jump"],
			[150, "release", &"move_forward"], [150, "release", &"sprint"],
		],
	},
]

var gym: Node3D
var player: ThirdPersonCharacter
var opts: Dictionary = {}
var _held: Dictionary = {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	gym = (load(GYM) as PackedScene).instantiate()
	add_child(gym)
	await get_tree().process_frame
	await get_tree().process_frame
	player = gym.player
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if opts.has("preset"):
		gym.call(&"apply_preset", int(opts["preset"]))
	var out: String = opts.get("out", "user://movement_capture")
	DirAccess.make_dir_recursive_absolute(out)
	var only: String = opts.get("only", "both")
	if only == "both" or only == "stills":
		await _stills(out)
	if only == "both" or only == "reel":
		await _reels(out)
	get_tree().quit()


func _stills(out: String) -> void:
	for shot_variant in STILLS.size():
		var shot: Dictionary = STILLS[shot_variant]
		_place(shot["at"], deg_to_rad(float(shot["yaw"])), deg_to_rad(float(shot["pitch"])))
		for f in 16:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%s.png" % [out, shot["name"]]
		get_viewport().get_texture().get_image().save_png(path)
		print("still %s" % path)


func _reels(out: String) -> void:
	for reel: Dictionary in REELS:
		var dir := "%s/%s" % [out, reel["name"]]
		DirAccess.make_dir_recursive_absolute(dir)
		_place(reel["start"], deg_to_rad(float(reel["yaw"])), deg_to_rad(-6.0))
		player.reset_movement_state()
		for f in 6:
			await get_tree().process_frame
		var actions: Array = reel["actions"]
		var fired := 0
		var shot := 0
		for frame in int(reel["length"]):
			while fired < actions.size() and int(actions[fired][0]) <= frame:
				_apply(String(actions[fired][1]), StringName(actions[fired][2]))
				fired += 1
			for action: StringName in _held:
				Input.action_press(action)
			await get_tree().process_frame
			if frame % 2 == 0:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/f%04d.png" % [dir, shot])
				shot += 1
		for action: StringName in _held.keys():
			Input.action_release(action)
		_held.clear()
		gym.call(&"apply_preset", int(opts.get("preset", "0")))
		print("reel %s  %d frames" % [reel["name"], shot])


func _apply(kind: String, action: StringName) -> void:
	match kind:
		"press":
			_held[action] = true
			Input.action_press(action)
		"release":
			_held.erase(action)
			Input.action_release(action)
		"tap":
			var e := InputEventAction.new()
			e.action = action
			e.pressed = true
			e.strength = 1.0
			Input.parse_input_event(e)
			var r := InputEventAction.new()
			r.action = action
			r.pressed = false
			Input.parse_input_event(r)


func _place(at: Vector3, yaw: float, pitch: float) -> void:
	player.reset_movement_state()
	player.global_position = at
	player.model_root.rotation.y = yaw
	player.camera_rig.snap_to(yaw, pitch)
	player.reset_physics_interpolation()
