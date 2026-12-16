## The release take: one clip per runner, from the drop bay to a firefight in the compound.
##
## Every beat is the real thing — the intro cinematic, the campaign level, the player's own
## controller — stepped on a fixed clock so nothing is rendered that the clip does not ship.
## Software Vulkan renders roughly one frame a second at 720p here, so the tool advances the
## cinematic without drawing between the beats it keeps.
##
##   godot --path game --resolution 1280x720 --fixed-fps 24 --write-movie out/frames.png \
##       res://tools/release_footage.tscn -- \
##       runner=sentinel out=/abs/dir fps=24 bay_from=2.8 flare_at=45.0 run_frames=84 combat_frames=96
##
## `segments=intro` records only the bay-to-landing take, `segments=level` only the compound, and
## `segments=all` (the default) records both in one process.
##
## Stills: `at=x,y,z yaw=deg pitch=deg pose=<held actions> press=<one-shot actions> save=/abs/out.png`
## poses the runner on its own camera and writes the viewport — the vision modes and the facility
## sheet live on `press=`, because they read a press edge (see `tools/scripted_input.gd`). For a
## composed hero frame, `cam_at=x,y,z cam_look=x,y,z` places a camera instead; a vision mode needs the
## player's own camera, since the heat pass rides the shoulder rig.
extends Node

const INTRO := "res://scenes/cinematic/intro_cinematic.tscn"
const CAMPAIGN := "res://scenes/levels/campaign.tscn"

var opts := {}
var runner := &"killshot"
var segments: PackedStringArray = ["all"]
var step := 1.0 / 24.0
var held: Dictionary = {}
var player: Node3D
var level: Node
var seconds := 0.0

const RIGS := {
	&"killshot": {"reach": 7.5, "aim_pitch": -3.0},
	&"sentinel": {"reach": 2.2, "aim_pitch": -4.0},
	&"neuromancer": {"reach": 6.0, "aim_pitch": -3.0},
}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := String(arg).trim_prefix("--").split("=", true, 1)
		opts[kv[0].to_lower()] = kv[1] if kv.size() > 1 else "1"
	runner = StringName(opts.get("runner", "killshot"))
	segments = String(opts.get("segments", "all")).split(",", false)
	step = 1.0 / float(opts.get("fps", "24"))
	Game.select_character(runner)
	# The window is the frame size: project.godot's window overrides beat --resolution.
	var size := Vector2i(int(opts.get("width", "1280")), int(opts.get("height", "720")))
	DisplayServer.window_set_size(size)
	get_window().size = size
	print("[footage] %s at %s, window %s" % [runner, str(size), str(DisplayServer.window_get_size())])
	_run()


## A recording is driven by script only: real mouse and keyboard on the host must not steer it.
func _input(event: InputEvent) -> void:
	if not event is InputEventAction:
		get_viewport().set_input_as_handled()


func _run() -> void:
	if segments.has("all") or segments.has("intro"):
		await _intro_take()
	if segments.has("all") or segments.has("level"):
		await _level_take()
	held.clear()
	_release_all()
	print("[footage] done: %d frames drawn" % Engine.get_frames_drawn())
	get_tree().quit(0)


func _wants(segment: String) -> bool:
	return segments.has(segment) or segments.has("all")


# --- beats -----------------------------------------------------------------------------------

## The bay, the player's own jump, the dive on the visor readout, and the landing.
func _intro_take() -> void:
	var intro: IntroCinematic = load(INTRO).instantiate()
	intro.hold_after_landing = true
	add_child(intro)
	await get_tree().process_frame
	player = intro.player

	# Fast-forward the opening of the camera move: the take starts on the pull-back, not on the
	# inside of the visor.
	var bay_from := float(opts.get("bay_from", "2.6"))
	var t := 0.0
	while t < bay_from and intro.beat == IntroCinematic.Beat.BAY:
		intro.advance(step)
		t += step
	seconds = t

	var jumped := false
	var flared := false
	var flare_at := float(opts.get("flare_at", "45.0"))
	var landing_frames := int(opts.get("landing_frames", str(round(1.1 * float(opts.get("fps", "24"))))))
	var landed := 0
	var frames := 0
	while frames < int(opts.get("intro_max_frames", "1200")):
		intro.advance(step)
		seconds += step
		_press_held()
		if intro.beat == IntroCinematic.Beat.EDGE:
			held[&"move_forward"] = true
			if not jumped and intro.is_at_bay_edge():
				intro.trigger_jump()
				jumped = true
				print("[footage] jump at %.2f s" % seconds)
		else:
			held.erase(&"move_forward")
		if not flared and intro.dive_altitude() <= flare_at \
				and (intro.beat == IntroCinematic.Beat.DIVE or intro.beat == IntroCinematic.Beat.FLARE):
			intro.trigger_flare()
			flared = true
			print("[footage] flare at %.2f s, altitude %.1f m" % [seconds, intro.dive_altitude()])
		await _frame()
		frames += 1
		if intro.beat == IntroCinematic.Beat.LANDED:
			landed += 1
			if landed >= landing_frames:
				break
	print("[footage] intro take: %d frames, %.2f s, impact %.1f m/s"
			% [frames, seconds, intro.impact_speed])
	held.clear()
	_release_all()
	intro.queue_free()
	await get_tree().process_frame


## Out of the drop bay and into the yard: a run, then one exchange. The netrunner's take carries
## her hack and her tendril.
func _level_take() -> void:
	level = load(CAMPAIGN).instantiate()
	add_child(level)
	await get_tree().process_frame
	player = level.get(&"player")
	if player == null:
		push_error("[footage] the campaign level has no player")
		return

	if opts.has("dump"):
		_dump(level)
		return
	if opts.has("cam_at"):
		await _still(level)
		return

	_place_runner()
	await _frames(3)

	if opts.has("pose") or opts.has("press"):
		# A posed still on the player's own camera: the runner stands where it is put, the named
		# actions are armed, and the frames are the shot. `press` is the same rig for a sequence of
		# one-shot presses — the visor's modes and the facility sheet are all edge reads.
		#
		# The level's own spawn wins the first frames (the mission drops the runner at the insertion
		# point), so the pose is placed again once it has settled: `settle=` is how long to wait.
		if opts.has("at"):
			await _frames(int(opts.get("settle", "30")))
			_place_runner()
			await _frames(6)
		await _pose_actions()
		await _frames(int(opts.get("frames", "10")))
		held.clear()
		_release_all()
		print("[pose] %s at %s" % [runner, str(player.global_position)])
		await _maybe_save()
		get_tree().quit(0)
		return

	if runner == &"neuromancer":
		await _run_beat()
		await _netrunner_beat()
		return
	await _run_beat()
	await _combat_beat()


## Puts the runner down at `at=` facing `yaw=` / `pitch=` degrees, on the shoulder camera a player
## would be looking through. The level's spawn sets the same thing on its own timetable, so this runs
## once before the beats and again after a posed still has settled.
func _place_runner() -> void:
	var spot := String(opts.get("at", ""))
	if spot != "":
		var p := String(spot).split_floats(",")
		player.global_position = Vector3(p[0], p[1], p[2])
	var yaw := deg_to_rad(float(opts.get("yaw", "0")))
	var pitch := deg_to_rad(float(opts.get("pitch", "-6")))
	player.model_root.rotation.y = yaw
	player.camera_rig.snap_to(yaw, pitch)
	player.reset_physics_interpolation()


## Sprint across the yard toward whatever the take is aimed at.
func _run_beat() -> void:
	var count := int(opts.get("run_frames", "84"))
	if count <= 0:
		return
	held[&"move_forward"] = true
	held[&"sprint"] = true
	for i in count:
		_press_held()
		await _frame()
		if i % 24 == 0:
			print("[footage] run %d  pos %s  speed %.1f" % [i, player.global_position,
					player.get_horizontal_speed()])
	held.erase(&"sprint")
	held.erase(&"move_forward")
	_release_all()
	await _frames(4)


## One exchange: the target is faced by hand, then the weapon is worked at it.
func _combat_beat() -> void:
	var enemy := _nearest_enemy()
	if enemy == null:
		print("[footage] no enemy in the yard")
		return
	var rig: Dictionary = RIGS.get(runner, RIGS[&"killshot"]) as Dictionary
	_face(enemy.global_position, float(rig["aim_pitch"]))
	await _frames(int(opts.get("settle_frames", "10")))
	print("[footage] engaging %s at %.1f m" % [enemy.name,
			player.global_position.distance_to(enemy.global_position)])
	if runner == &"neuromancer":
		await _tendril_beat()
		return
	var rounds := int(opts.get("combat_frames", "84"))
	if runner == &"sentinel":
		# The blade: close the distance, then swing.
		held[&"move_forward"] = true
		for i in 24:
			_press_held()
			await _frame()
		held.erase(&"move_forward")
		_release_all()
		for i in rounds:
			if i % 18 == 0:
				_face(enemy.global_position, float(rig["aim_pitch"]))
			if i % 18 == 6:
				_tap(&"melee")
			_press_held()
			await _frame()
		return
	# Trigger taps, not a held button: the sidearm is semi-automatic, so the take shows the shots
	# landing rather than one round and a pose.
	for i in rounds:
		if i % 18 == 0:
			_face(enemy.global_position, float(rig["aim_pitch"]))
		if i % 5 == 2:
			_tap(&"fire")
		_press_held()
		await _frame()
	held.clear()
	_release_all()


## The gate reader, opened from the deck: the off hand works the tablet, the sight comes up.
func _hack_beat() -> void:
	var reader := _nearest_hackable()
	if reader == null:
		print("[footage] no reader within reach")
		return
	var flat := Vector3(reader.global_position.x, player.global_position.y, reader.global_position.z)
	player.global_position = flat + (flat - reader.global_position).normalized() * 1.6
	_face(reader.global_position, -4.0)
	await _frames(6)
	print("[footage] reader %s at %.1f m" % [reader.name,
			player.global_position.distance_to(reader.global_position)])
	_tap(&"interact")
	await _frames(int(opts.get("hack_frames", "48")))


## The netrunner's exchange: cyber sight up and a quickhack pushed into the WARDEN, then the
## tendril. Both are the real abilities on their real keys, not a staged effect.
func _netrunner_beat() -> void:
	var enemy := _nearest_enemy()
	if enemy == null:
		print("[footage] no enemy in the yard")
		return
	_face(enemy.global_position, -3.0)
	await _frames(4)
	print("[footage] netrunner engaging %s at %.1f m" % [enemy.name,
			player.global_position.distance_to(enemy.global_position)])
	held[&"cyber_sight"] = true
	await _frames(int(opts.get("sight_frames", "30")))
	_tap(&"fire")
	await _frames(int(opts.get("hack_frames", "30")))
	held.erase(&"cyber_sight")
	_release_all()
	await _frames(4)
	_tap(&"tendril_lash")
	await _frames(int(opts.get("tendril_frames", "54")))


func _tendril_beat() -> void:
	await _frames(4)
	_tap(&"tendril_lash")
	await _frames(int(opts.get("tendril_frames", "60")))


## A composed still: the take's own camera, placed by hand, so a hero frame is chosen rather than
## inherited from wherever the shoulder rig happens to sit. `cam_at` is the eye, `cam_look` the
## point it aims at; anything `actions` asks for is pressed first.
func _still(level_node: Node) -> void:
	var eye := _vector("cam_at", Vector3.ZERO)
	var look := _vector("cam_look", eye + Vector3(0.0, 0.0, -10.0))
	var cam := Camera3D.new()
	cam.name = "StillCamera"
	level_node.add_child(cam)
	cam.look_at_from_position(eye, look, Vector3.UP)
	cam.fov = float(opts.get("fov", "74"))
	cam.far = 4000.0
	cam.current = true
	await _pose_actions()
	await _frames(int(opts.get("frames", "8")))
	held.clear()
	_release_all()
	print("[still] eye %s look %s fov %.0f" % [str(eye), str(look), cam.fov])
	await _maybe_save()
	get_tree().quit(0)


## Arms the actions a still asks for, in the one way that reaches every reader in the game.
##
## `pose=` is a held posture (aim, the deck) and is both held and tapped: a layer that toggles on a
## press edge never sees a held state alone. `press=` is a one-shot press with no hold — the visor's
## modes, the scan pulse and the facility sheet are all edge reads, and driving them with
## `Input.action_press` alone left the still staged rather than played.
func _pose_actions() -> void:
	for action in String(opts.get("pose", "")).split(",", false):
		if action == "":
			continue
		var name := StringName(action)
		held[name] = true
		_tap(name)
	for action in String(opts.get("press", "")).split(",", false):
		if action == "":
			continue
		_tap(StringName(action))
		await _frames(2)


## Writes the frame this run produced when `save=` names a file, so a still is the game's own
## viewport (UI layers included) rather than whatever the movie writer would have sized it to.
func _maybe_save() -> void:
	if not opts.has("save"):
		return
	var path := String(opts["save"])
	if path.get_base_dir() != "":
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(path)
	print("[still] saved %s (%dx%d)" % [path, image.get_width(), image.get_height()])


func _vector(key: String, fallback: Vector3) -> Vector3:
	if not opts.has(key):
		return fallback
	var p := String(opts[key]).split_floats(",")
	return Vector3(p[0], p[1], p[2])


## Where the level put everything the shot list is aimed at, so a take can be placed by number.
func _dump(level: Node) -> void:
	var hooks: Dictionary = level.get(&"hooks")
	for key in hooks:
		print("[hook] %-14s %s" % [key, str(hooks[key])])
	print("[hook] player at %s" % str(player.global_position))
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Node3D
		if enemy:
			print("[enemy] %-18s %s" % [enemy.name, str(enemy.global_position)])
	for node in level.find_children("*", "HackableNode", true, false):
		var device := node as Node3D
		if device:
			print("[device] %-18s %s" % [device.name, str(device.global_position)])
	get_tree().quit(0)


# --- helpers ---------------------------------------------------------------------------------

func _frame() -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _frames(count: int) -> void:
	for i in count:
		_press_held()
		await _frame()


func _press_held() -> void:
	for action: StringName in held:
		Input.action_press(action)


func _release_all() -> void:
	for action in InputMap.get_actions():
		if Input.is_action_pressed(action):
			Input.action_release(action)


func _tap(action: StringName) -> void:
	ScriptedInput.tap(action)


## Turn the runner and the shoulder rig onto a point, without touching pitch beyond the rig's own.
func _face(target: Vector3, pitch_degrees := -3.0) -> void:
	var offset := target - player.global_position
	var yaw := atan2(-offset.x, -offset.z)
	player.model_root.rotation.y = yaw
	player.camera_rig.snap_to(yaw, deg_to_rad(pitch_degrees))


## The enemy the shot is about: the one in front of the lens, not merely the closest. A WARDEN
## standing behind the runner is a target the exchange would swing away from.
func _nearest_enemy() -> Node3D:
	var forward: Vector3 = -player.camera_rig.camera.global_basis.z
	var best: Node3D = null
	var best_score := INF
	# `enemy_at` names the WARDEN the exchange is about by where the level posted it, so the shot
	# is not re-cast by whichever body happens to be nearest when the run ends.
	var anchor := Vector3.ZERO
	var pinned := opts.has("enemy_at")
	if pinned:
		var p := String(opts["enemy_at"]).split_floats(",")
		anchor = Vector3(p[0], p[1], p[2])
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Node3D
		if enemy == null or not is_instance_valid(enemy):
			continue
		if pinned and enemy.global_position.distance_to(anchor) > 3.0:
			continue
		var offset := enemy.global_position - player.global_position
		var distance := offset.length()
		var angle := rad_to_deg(forward.angle_to(offset.normalized()))
		if not pinned:
			if distance < 3.0 or distance > float(opts.get("engage_range", "40")):
				continue
			if angle > 75.0:
				continue
		var score := distance + angle * 0.25
		if score < best_score:
			best = enemy
			best_score = score
	return best


func _nearest_hackable() -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group(&"hackable"):
		var device := node as Node3D
		if device == null:
			continue
		var distance := device.global_position.distance_to(player.global_position)
		if distance < best_distance:
			best = device
			best_distance = distance
	if best == null:
		for node in level.find_children("*", "HackableNode", true, false):
			var device := node as Node3D
			var distance := device.global_position.distance_to(player.global_position)
			if distance < best_distance:
				best = device
				best_distance = distance
	return best
