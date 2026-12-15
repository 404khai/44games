## In-engine capture rig. Renders named viewpoints of a level with the real lighting preset and
## writes PNGs, so level work is reviewed from actual frames instead of from the editor viewport.
##
##   /Applications/Godot.app/Contents/MacOS/Godot --path game --resolution 1920x1080 \
##       res://levels/island/island_exterior.tscn -- --capture --out /tmp/shots
##
## Args (after `--`): `--capture`, `--out <dir>`, `--view <name>` (repeatable), `--frames <n>`,
## `--bench` (log frame timings per view), `--width <px>`, `--height <px>`, `--playthrough`
## (drives the recorded camera route instead of stills).
extends Node3D

signal captured(view_name: String)

## Camera viewpoints, in level coordinates: eye position and look-at target.
@export var views: Array[Dictionary] = []

@export var settle_frames := 12
@export var bench_frames := 120
@export var bench_warmup := 30

var camera: Camera3D
var _route_seconds := 0.0
var _record := false
var _out_dir := ""
var _only: PackedStringArray = []
var _bench := false
var _matrix := false
var _frames := 0
var _hide: PackedStringArray = []
## Skips the per-frame GPU sync so the loop pipelines like a normal game frame.
var _nosync := false
## Overrides volumetric fog reach, for measuring what the volume costs.
var _fog_length := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--capture") and not args.has("--playthrough"):
		set_process(false)
		return
	_out_dir = _arg_value(args, "--out", "user://captures")
	_frames = int(_arg_value(args, "--frames", "0"))
	_bench = args.has("--bench")
	if _bench:
		var n := int(_arg_value(args, "--bench", "0"))
		if n > 0:
			bench_frames = n
	_nosync = args.has("--nosync")
	_fog_length = float(_arg_value(args, "--fog-length", "0"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_matrix = args.has("--matrix")
	_record = args.has("--playthrough")
	_route_seconds = float(_arg_value(args, "--seconds", "34"))
	for i in args.size():
		if args[i] == "--preset" and i + 1 < args.size():
			_swap_preset(args[i + 1])
	if args.has("--no-fog"):
		for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			var env: Environment = (node as WorldEnvironment).environment
			if env:
				env.fog_enabled = false
				env.volumetric_fog_enabled = false
	for i in args.size():
		if args[i] == "--hide" and i + 1 < args.size():
			_hide.append(args[i + 1])
	for a in args:
		if a.begins_with("--view="):
			_only.append(a.trim_prefix("--view="))
	DirAccess.make_dir_recursive_absolute(_out_dir)
	camera = Camera3D.new()
	camera.name = "CaptureCamera"
	camera.fov = 74.0
	camera.near = 0.05
	camera.far = 12000.0
	add_child(camera)
	camera.make_current()
	call_deferred(&"_run")


## The level owns the lighting split; a camera on the service deck has to ask for the interior
## preset the same way a runner standing there would. It also has to hold it: the level re-applies the
## player's area every physics frame, and the capture camera is not the player, so without the hold
## every sub-level still came out lit by the island sun from 32 m above the deck.
func _apply_area_lighting(at: Vector3) -> void:
	for node in get_children():
		if node.has_method(&"apply_area_environment"):
			if "hold_area_lighting" in node:
				node.set("hold_area_lighting", true)
			node.apply_area_environment(at)
			return


func _arg_value(args: PackedStringArray, key: String, fallback: String) -> String:
	for i in args.size():
		if args[i] == key and i + 1 < args.size():
			return args[i + 1]
	return fallback


func _run() -> void:
	if _fog_length > 0.0:
		for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			var environment: Environment = (node as WorldEnvironment).environment
			if environment:
				environment.volumetric_fog_length = _fog_length
	for hidden in _hide:
		for node in get_tree().root.find_children(hidden, "", true, false):
			if "visible" in node:
				node.set("visible", false)
	var window_size := DisplayServer.window_get_size()
	print("[capture] window %dx%d  renderer %s" % [window_size.x, window_size.y,
			RenderingServer.get_video_adapter_name()])
	if _record:
		await _play_route()
		return
	for v in views:
		var name: String = v.get("name", "view")
		if not _only.is_empty() and not _only.has(name):
			continue
		var eye: Vector3 = v.get("eye", Vector3.ZERO)
		var target: Vector3 = v.get("target", Vector3.ZERO)
		if v.get("ground", false):
			# Eye and target heights are taken from the terrain, so viewpoints cannot end up
			# buried in a ridge when the height field changes.
			var terrain := _find_terrain()
			if terrain:
				eye.y = terrain.height_at(eye.x, eye.z) + float(v.get("eye_height", 1.7))
				if not v.get("target_sky", false):
					target.y = terrain.height_at(target.x, target.z) + float(v.get("target_height", 1.4))
		camera.fov = v.get("fov", 74.0)
		camera.global_position = eye
		camera.look_at(target, Vector3.UP)
		_apply_area_lighting(eye)
		for i in settle_frames:
			await get_tree().process_frame
		if _bench:
			await _measure(name)
		if _matrix:
			await _matrix_probe(name)
		await _shot(name)
		captured.emit(name)
		if _frames > 0:
			for i in _frames:
				await get_tree().process_frame
	print("[capture] wrote %d views to %s" % [views.size(), _out_dir])
	get_tree().quit(0)


## Flies the camera along the view list as waypoints, so the recording walks the level's beats:
## drop zone, ridge pass, marsh crossing, approach, entry, the descent and the bomb chamber.
func _play_route() -> void:
	var terrain := _find_terrain()
	var points: Array[Dictionary] = []
	for v in views:
		var eye: Vector3 = v.get("eye", Vector3.ZERO)
		var target: Vector3 = v.get("target", Vector3.ZERO)
		if v.get("ground", false) and terrain:
			eye.y = terrain.height_at(eye.x, eye.z) + float(v.get("eye_height", 1.8))
			target.y = terrain.height_at(target.x, target.z) + float(v.get("target_height", 1.4))
		points.append({"eye": eye, "target": target, "fov": v.get("fov", 74.0)})
	if points.size() < 2:
		get_tree().quit(1)
		return
	var fps := 30.0
	var total := int(_route_seconds * fps)
	var segments := points.size() - 1
	for frame in total:
		var t := float(frame) / float(total) * segments
		var i := mini(int(t), segments - 1)
		var local := smoothstep(0.0, 1.0, t - i)
		var a: Dictionary = points[i]
		var b: Dictionary = points[i + 1]
		var eye: Vector3 = (a["eye"] as Vector3).lerp(b["eye"], local)
		var target: Vector3 = (a["target"] as Vector3).lerp(b["target"], local)
		camera.fov = lerpf(a["fov"], b["fov"], local)
		camera.global_position = eye
		if eye.distance_to(target) > 0.1:
			camera.look_at(target, Vector3.UP)
		_apply_area_lighting(eye)
		await get_tree().process_frame
	print("[capture] route played: %.1f s" % _route_seconds)
	get_tree().quit(0)


## Swaps the level's lighting preset, so the same level can be measured under exterior haze and the
## drop storm without duplicating scenes.
func _swap_preset(path: String) -> void:
	var packed: PackedScene = load(path)
	if packed == null:
		push_error("[capture] missing preset " + path)
		return
	for child in get_parent().get_children():
		if child.name == "Lighting":
			child.queue_free()
	var lighting := packed.instantiate()
	lighting.name = "Lighting"
	get_parent().add_child(lighting)
	get_parent().move_child(lighting, 0)


func _find_terrain() -> Node:
	for node in get_tree().root.find_children("*", "", true, false):
		if node.has_method(&"height_at"):
			return node
	return null


## Frame cost of one view. Timings are wall clock, not `get_process_delta_time`: under Movie Maker
## and `--fixed-fps` the engine clock is pinned, so the delta says nothing about cost. The first
## `bench_warmup` frames are discarded (shader compiles, resource uploads, the fog volume filling)
## and the steady-state median and p90 are what get reported.
func _measure(name: String) -> void:
	await RenderingServer.frame_post_draw
	var warmup := bench_warmup
	while warmup > 0:
		await get_tree().process_frame
		if not _nosync:
			await RenderingServer.frame_post_draw
		warmup -= 1
	var samples: Array[float] = []
	while samples.size() < bench_frames:
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		if not _nosync:
			await RenderingServer.frame_post_draw
		samples.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	samples.sort()
	var n := samples.size()
	var median := samples[n / 2]
	var p90 := samples[mini(int(ceil(float(n) * 0.9)) - 1, n - 1)]
	var p95 := samples[mini(int(ceil(float(n) * 0.95)) - 1, n - 1)]
	var worst := samples[n - 1]
	var mean := 0.0
	for v in samples:
		mean += v
	mean /= float(n)
	var prims := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var draws := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var vmem := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	var cpu := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	print("[bench] %-22s median %.1f ms (%.1f fps)  p90 %.1f  p95 %.1f  worst %.1f  mean %.1f  n %d  tris %d  draws %d  vmem %.0f MB" % [
		name, median, 1000.0 / maxf(median, 0.001), p90, p95, worst, mean, n, prims, draws,
		vmem / 1048576.0])
	print("[bench-json] {\"view\":\"%s\",\"fps\":%.1f,\"mean\":%.3f,\"median\":%.3f,\"p90\":%.3f,\"p95\":%.3f,\"worst\":%.3f,\"primitives\":%d,\"draws\":%d,\"vmem_mb\":%.1f,\"cpu_ms\":%.3f,\"physics_ms\":%.3f}" % [
		name, 1000.0 / maxf(median, 0.001), mean, median, p90, p95, worst, prims, draws,
		vmem / 1048576.0, cpu, phys])


## Measures the same frame with single features disabled, so the cost of each one is on record.
func _matrix_probe(view_name: String) -> void:
	var env: Environment = null
	var sun: DirectionalLight3D = null
	for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		env = (node as WorldEnvironment).environment
	for node in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		sun = node
		if sun:
			break
	await _variant(view_name, "baseline", env, sun, {})
	if env:
		await _variant(view_name, "no_volumetric", env, sun, {"volumetric_fog_enabled": false})
		await _variant(view_name, "no_ssao", env, sun, {"ssao_enabled": false})
		await _variant(view_name, "no_glow", env, sun, {"glow_enabled": false})
		await _variant(view_name, "no_depth_fog", env, sun, {"fog_enabled": false})
	if sun:
		await _variant(view_name, "no_shadow", env, sun, {"shadow_enabled": false})
	await _variant(view_name, "no_msaa", env, sun, {"msaa": false})


func _variant(view_name: String, label: String, env: Environment, sun: DirectionalLight3D,
		mods: Dictionary) -> void:
	var restore := {}
	if mods.has("msaa"):
		var before := get_viewport().msaa_3d
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		await _bump()
		await _measure("%s/%s" % [view_name, label])
		get_viewport().msaa_3d = before
		return
	for key in mods:
		if env and key in env:
			restore[key] = env.get(key)
			env.set(key, mods[key])
		elif sun and key in sun:
			restore[key] = sun.get(key)
			sun.set(key, mods[key])
	await _bump()
	await _measure("%s/%s" % [view_name, label])
	for key in restore:
		if env and key in env:
			env.set(key, restore[key])
		elif sun:
			sun.set(key, restore[key])


func _bump() -> void:
	for i in 6:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var viewport_texture := get_viewport().get_texture()
	if viewport_texture == null:
		push_error("[capture] no viewport texture")
		return
	var image := viewport_texture.get_image()
	if image == null:
		push_error("[capture] no image")
		return
	var path := _out_dir.path_join(name + ".png")
	var err := image.save_png(path)
	if err != OK:
		push_error("[capture] save failed (%d) for %s" % [err, path])
	else:
		print("[capture] %s %dx%d" % [path, image.get_width(), image.get_height()])
