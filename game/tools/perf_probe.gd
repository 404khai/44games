## Frame-rate and flicker probe: runs the real campaign level with the real player and prints the
## engine monitors, so a playtest report ("30 fps", "the floors flicker") becomes numbers.
##
##   Godot --path game res://scenes/tools/perf_probe.tscn -- --area=l0 --hold=6
##   Godot --path game res://scenes/tools/perf_probe.tscn -- --area=l0 --flicker=12 --out=/tmp/x
##   Godot --path game res://scenes/tools/perf_probe.tscn -- --area=entry --run=6 --out=/tmp/x
##
## Args (after `--`): `--area=<spawn anchor>`, `--hold=<seconds>`, `--flicker=<frames>` (consecutive
## stills from a static camera, diffed for shimmer), `--run=<seconds>` (drives the runner forward and
## writes a per-frame CSV), `--out=<dir>`, `--enemies` (spawn the encounter set), `--vsync=on|off`.
extends Node

const CAMPAIGN := "res://scenes/levels/campaign.tscn"

var _args: PackedStringArray = []
var _out := "/tmp/perf-probe"
var _area := "entry"
var _hold := 6.0
var _flicker := 0
var _run := 0.0
var _sweep := 0
var _sweep_speed := 6.5
var _enemies := false

var _level: Node3D
var _player: ThirdPersonCharacter


func _ready() -> void:
	_args = OS.get_cmdline_user_args()
	_out = _arg("--out", _out)
	_area = _arg("--area", _area)
	_hold = float(_arg("--hold", str(_hold)))
	_flicker = int(_arg("--flicker", "0"))
	_run = float(_arg("--run", "0"))
	_sweep = int(_arg("--sweep", "0"))
	_sweep_speed = float(_arg("--sweep-speed", "6.5"))
	_enemies = _args.has("--enemies")
	DirAccess.make_dir_recursive_absolute(_out)
	call_deferred(&"_run_all")


func _arg(key: String, fallback: String) -> String:
	for a in _args:
		if a.begins_with(key + "="):
			return a.trim_prefix(key + "=")
	return fallback


func _runtime() -> void:
	var root := get_tree().root
	print("[probe] window %dx%d  screen %dx%d  refresh %.1f Hz  renderer %s" % [
		DisplayServer.window_get_size().x, DisplayServer.window_get_size().y,
		DisplayServer.screen_get_size().x, DisplayServer.screen_get_size().y,
		DisplayServer.screen_get_refresh_rate(), RenderingServer.get_video_adapter_name()])
	print("[probe] vsync %d  max_fps %d  scaling_3d %.2f  msaa %d  preset %s  particles %.2f  fog %s" % [
		DisplayServer.window_get_vsync_mode(), Engine.max_fps, root.scaling_3d_scale,
		root.msaa_3d, DropSettings.RENDER_PRESETS[DropSettings.render_preset].name,
		DropSettings.particle_scale(), str(DropSettings.volumetric_fog)])


func _run_all() -> void:
	var packed: PackedScene = load(CAMPAIGN)
	_level = packed.instantiate() as Node3D
	_level.set("start_area", _area)
	_level.set("spawn_enemies", _enemies)
	add_child(_level)
	# An unfocused window opens the pause overlay and stops the world, which would make every
	# measurement a measurement of the menu.
	DropSettings.pause_on_focus_loss = false
	for i in 90:
		await get_tree().process_frame
	get_tree().paused = false
	_player = _level.get("player") as ThirdPersonCharacter
	if _player == null:
		push_error("[probe] no player")
		get_tree().quit(1)
		return
	if _arg("--fps", "0") != "0":
		Engine.max_fps = int(_arg("--fps", "0"))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _args.has("--full"):
		DropSettings.window_mode = 1
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		for i in 10:
			await get_tree().process_frame
		# The shipped boot applies the display settings after the window exists, so a fullscreen
		# launch takes the resolution fit; re-apply here so a probe measures the same thing.
		DropSettings.apply_display()
		for i in 5:
			await get_tree().process_frame
	_runtime()
	if _args.has("--matrix"):
		await _probe_matrix()
	elif _args.has("--scales"):
		await _probe_scales()
	if _args.has("--quit-early"):
		get_tree().quit(0)
		return
	var pitch := float(_arg("--pitch", "0"))
	var yaw := float(_arg("--yaw", "0"))
	if _player.camera_rig and (pitch != 0.0 or yaw != 0.0):
		_player.camera_rig.snap_to(deg_to_rad(yaw), deg_to_rad(pitch))
		for i in 10:
			await get_tree().process_frame
	if _args.has("--flicker-matrix"):
		for feature in ["", "sunshadow", "spots", "volfog", "ssao", "glow"]:
			_undo_offs()
			_overflow = feature
			_apply_offs()
			for i in 15:
				await get_tree().process_frame
			_flicker = 5
			await _probe_flicker()
		_undo_offs()
	elif _flicker > 0:
		await _probe_flicker()
		await _probe_monitors()
	if _sweep > 0:
		await _probe_sweep()
	if _run > 0.0:
		await _probe_run()
	if _args.has("--zprobe"):
		await _probe_zfight()
	if _args.has("--top"):
		_report_triangles()
	if _flicker == 0 and _run == 0.0 and _sweep == 0:
		if _args.has("--matrix"):
			await _probe_matrix()
		else:
			await _probe_monitors()
	get_tree().quit(0)


## Where the triangles are: summed per mesh node, grouped by node name, so a 20M-triangle frame has a
## list of owners instead of a mystery.
func _report_triangles() -> void:
	var by_name: Dictionary = {}
	var total := 0
	for node in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var tris := 0
		var arrays := mi.mesh.surface_get_arrays(0) if mi.mesh.get_surface_count() > 0 else []
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var idx = a[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null and idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		arrays = arrays
		var key := String(mi.name).split("_")[0]
		by_name[key] = int(by_name.get(key, 0)) + tris
		total += tris
	for node in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := (node as MultiMeshInstance3D).multimesh
		if mm == null or mm.mesh == null:
			continue
		var tris := 0
		for s in mm.mesh.get_surface_count():
			var a := mm.mesh.surface_get_arrays(s)
			var idx = a[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null and idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		tris *= mm.instance_count
		var key := "MM:" + String(node.name).split("_")[0]
		by_name[key] = int(by_name.get(key, 0)) + tris
		total += tris
	var pairs: Array = []
	for k in by_name:
		pairs.append([by_name[k], k])
	pairs.sort_custom(func(a, b): return a[0] > b[0])
	print("[probe] triangles in tree: %d" % total)
	for i in mini(14, pairs.size()):
		print("[probe]   %-28s %9d  (%.1f%%)" % [pairs[i][1], pairs[i][0],
			100.0 * float(pairs[i][0]) / maxf(float(total), 1.0)])


## Frame cost at a range of render-resolution scales in the same window, which is what a
## fullscreen window on a Retina panel costs against a 1080p one.
func _probe_scales() -> void:
	_park_camera()
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (layer as CanvasLayer).layer >= 0:
			layer.visible = false
	for i in 20:
		await get_tree().process_frame
	print("[scales] window %dx%d renderer %s" % [DisplayServer.window_get_size().x,
		DisplayServer.window_get_size().y, RenderingServer.get_video_adapter_name()])
	for scale in [0.85, 0.6, 0.5]:
		get_tree().root.scaling_3d_scale = scale
		for i in 6:
			await get_tree().process_frame
		await _measure_still("scale_%.2f" % scale)


## Frame cost with one feature removed at a time, in the same still view, so the budget has a
## breakdown rather than a total.
func _probe_matrix() -> void:
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (layer as CanvasLayer).layer >= 0:
			layer.visible = false
	for i in 20:
		await get_tree().process_frame
	await _measure_still("baseline")
	for feature in ["sunshadow", "spots", "vegshadow", "veg", "volfog", "ssao", "glow", "decals"]:
		_undo_offs()
		_overflow = feature
		_apply_offs()
		for i in 6:
			await get_tree().process_frame
		await _measure_still("no_" + feature)
	_undo_offs()
	var root := get_tree().root
	var before := root.msaa_3d
	root.msaa_3d = Viewport.MSAA_DISABLED
	await _measure_still("no_msaa")
	root.msaa_3d = before


func _measure_still(label: String) -> void:
	var frames: Array[float] = []
	var last := Time.get_ticks_usec()
	var t0 := last
	while Time.get_ticks_usec() - t0 < int(_hold * 1_000_000.0):
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append(float(now - last) / 1000.0)
		last = now
	frames.sort()
	var n := frames.size()
	if n == 0:
		return
	var median := frames[n / 2]
	var prims := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var draws := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("[matrix] %-18s %6.2f ms  (%.1f fps)  p90 %6.2f  draws %4d  tris %7d" % [
		label, median, 1000.0 / maxf(median, 0.001),
		frames[mini(int(ceil(float(n) * 0.9)) - 1, n - 1)], draws, prims])


## Depth-precision probe: the same view at a range of camera near planes. Two surfaces that are only
## millimetres apart in depth speckle where they cross, and a closer near plane buys depth resolution
## for the whole scene, so counting speckle at each setting says whether a floor is z-fighting.
func _probe_zfight() -> void:
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (layer as CanvasLayer).layer >= 0:
			layer.visible = false
	var cam := _park_camera()
	for i in 20:
		await get_tree().process_frame
	for near in [0.05, 0.1, 0.2, 0.4]:
		cam.near = near
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.save_png(_out.path_join("near_%03d.png" % int(near * 1000.0)))
		print("[zprobe] near %.2f  speckle %.3f%%  (%dx%d)" % [near, 100.0 * _speckle(image),
			image.get_width(), image.get_height()])


## Fraction of pixels that differ from their four neighbours by more than a surface gradient would.
func _speckle(image: Image) -> float:
	var w := image.get_width() / 2
	var h := image.get_height() / 2
	var small := image.duplicate() as Image
	small.resize(w, h, Image.INTERPOLATE_BILINEAR)
	var hits := 0
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var c := small.get_pixel(x, y)
			var l := small.get_pixel(x - 1, y)
			var r := small.get_pixel(x + 1, y)
			var u := small.get_pixel(x, y - 1)
			var d := small.get_pixel(x, y + 1)
			var mean := (l.r + l.g + l.b + r.r + r.g + r.b + u.r + u.g + u.b + d.r + d.g + d.b) / 12.0
			if absf((c.r + c.g + c.b) / 3.0 - mean) > 0.03:
				hits += 1
	return float(hits) / float(w * h)


## A scripted straight-line camera sweep, one image per frame index. Two runs with the same args on
## the same machine see the *same* camera pose on frame k, so any difference between run A frame k
## and run B frame k is per-frame noise in the renderer, not motion.
func _probe_sweep() -> void:
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (layer as CanvasLayer).layer >= 0:
			layer.visible = false
	for node in _level.get_children():
		if node.has_method(&"close"):
			(node as Node).call(&"close")
		if node.name == "PauseMenu":
			node.set("visible", false)
	if _player and _player.model_root:
		_player.model_root.visible = false
	_apply_offs()
	_park_camera()
	var cam := _get_camera()
	for i in 20:
		await get_tree().process_frame
	var start := cam.global_position
	var forward := -cam.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var step := _sweep_speed / 60.0
	for i in _sweep:
		cam.global_position = start + forward * step * float(i)
		# Two stills at the same pose: the difference between them is per-frame renderer noise,
		# with no motion in it at all.
		for k in 2:
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			image.save_png(_out.path_join("sweep_%03d_%d.png" % [i, k]))
	print("[probe] sweep wrote %d frames to %s" % [_sweep, _out])


func _monitor_line(label: String) -> void:
	var prims := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var draws := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("[probe] %-10s fps %5.1f  frame %5.2f ms  cpu %4.2f  phys %4.2f  draws %4d  tris %7d  vmem %4.0f MB" % [
		label, Engine.get_frames_per_second(),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0 +
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		draws, prims,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])


## Steady-state monitors at a static camera: what the scene costs when nothing else moves.
func _probe_monitors() -> void:
	for i in 30:
		await get_tree().process_frame
	var frames: Array[float] = []
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < int(_hold * 1_000_000.0):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append(float(now - last) / 1000.0)
		last = now
	frames.sort()
	var n := frames.size()
	if n == 0:
		return
	var median := frames[n / 2]
	var mean := 0.0
	for f in frames:
		mean += f
	mean /= float(n)
	print("[probe] still %s area=%s  median %.2f ms (%.1f fps)  mean %.2f  p95 %.2f  n %d" % [
		"still", _area, median, 1000.0 / maxf(median, 0.001), mean,
		frames[mini(int(ceil(float(n) * 0.95)) - 1, n - 1)], n])
	_monitor_line(_area)


## Consecutive stills from a static camera. Any pixel that changes between frames with nothing moving
## in the world is z-fighting or a shader whose output is unstable frame to frame.
func _probe_flicker() -> void:
	# Flicker is a property of the world, so the interface and the runner stay out of the diff.
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (layer as CanvasLayer).layer >= 0:
			layer.visible = false
	for node in _level.get_children():
		if node.has_method(&"close"):
			(node as Node).call(&"close")
		if node.name == "PauseMenu":
			node.set("visible", false)
	if _player and _player.model_root:
		_player.model_root.visible = false
	_apply_offs()
	for i in 20:
		await get_tree().process_frame
	_park_camera()
	var images: Array[Image] = []
	for i in _flicker:
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if image == null:
			push_error("[probe] no image")
			return
		images.append(image)
		image.save_png(_out.path_join("%s_f%02d.png" % [_area, i]))
		for k in 2:
			await get_tree().process_frame
	var base := images[0]
	var w := base.get_width()
	var h := base.get_height()
	var diff_base := PackedFloat32Array()
	diff_base.resize(w * h)
	for y in h:
		for x in w:
			var c := base.get_pixel(x, y)
			diff_base[y * w + x] = c.r + c.g + c.b
	var total := 0
	var moving := 0
	var mag := 0.0
	var mag_low := 0.0
	var low_n := 0
	var hot_x0 := w
	var hot_x1 := -1
	var hot_y0 := h
	var hot_y1 := -1
	for i in range(1, images.size()):
		var img := images[i]
		for y in h:
			for x in w:
				var c := img.get_pixel(x, y)
				var d := absf(c.r + c.g + c.b - diff_base[y * w + x])
				total += 1
				mag += d
				if y > h / 2:
					mag_low += d
					low_n += 1
				if d > 0.02:
					moving += 1
					hot_x0 = mini(hot_x0, x)
					hot_x1 = maxi(hot_x1, x)
					hot_y0 = mini(hot_y0, y)
					hot_y1 = maxi(hot_y1, y)
	var pairs := float(images.size() - 1)
	print("[probe] flicker area=%s/%s frames=%d  pixels differing %.3f%% of %d  mean|d| %.5f  floor mean|d| %.5f  bbox x[%d,%d] y[%d,%d]" % [
		_area, _overflow if _overflow != "" else "baseline", images.size(),
		100.0 * float(moving) / maxf(float(total), 1.0), total,
		mag / maxf(float(total), 1.0), mag_low / maxf(float(low_n), 1.0),
		hot_x0, hot_x1, hot_y0, hot_y1])
	# An amplified difference image: the flicker has to be visible to the eye reading the report,
	# not only counted.
	var heat := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var c := images[images.size() - 1].get_pixel(x, y)
			var d := absf(c.r + c.g + c.b - diff_base[y * w + x])
			if d > 0.02:
				heat.set_pixel(x, y, Color(1.0, 0.1, 0.1).lerp(c, 0.25))
			else:
				heat.set_pixel(x, y, Color(c.r * 0.4, c.g * 0.4, c.b * 0.4))
	heat.resize(maxi(w / 4, 1), maxi(h / 4, 1), Image.INTERPOLATE_BILINEAR)
	heat.save_png(_out.path_join("%s_diff.png" % _area))
	print("[probe] wrote %s" % _out.path_join("%s_diff.png" % _area))


var _overflow := ""


## Turns world features off one group at a time, so the flicker probe can say which one is moving.
func _apply_offs() -> void:
	var list := _arg("--off", "")
	if _overflow != "":
		list = _overflow
	for which in list.split(",", false):
		match which:
			"decals":
				for node in get_tree().root.find_children("*", "Decal", true, false):
					(node as Decal).visible = false
			"shadows":
				for node in get_tree().root.find_children("*", "Light3D", true, false):
					(node as Light3D).shadow_enabled = false
			"sunshadow":
				for node in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
					(node as DirectionalLight3D).shadow_enabled = false
			"spots":
				for node in get_tree().root.find_children("*", "OmniLight3D", true, false):
					(node as OmniLight3D).shadow_enabled = false
				for node in get_tree().root.find_children("*", "SpotLight3D", true, false):
					(node as SpotLight3D).shadow_enabled = false
			"vegshadow":
				for node in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
					(node as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"veg":
				for node in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
					(node as MultiMeshInstance3D).visible = false
			"volfog":
				for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
					var env: Environment = (node as WorldEnvironment).environment
					if env:
						env.volumetric_fog_enabled = false
			"ssao":
				for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
					var env: Environment = (node as WorldEnvironment).environment
					if env:
						env.ssao_enabled = false
			"glow":
				for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
					var env: Environment = (node as WorldEnvironment).environment
					if env:
						env.glow_enabled = false
			"msaa":
				get_tree().root.msaa_3d = Viewport.MSAA_DISABLED


## Puts back every guard the probe switched off, before the next variant.
func _undo_offs() -> void:
	for node in get_tree().root.find_children("*", "Decal", true, false):
		(node as Decal).visible = true
	for node in get_tree().root.find_children("*", "Light3D", true, false):
		(node as Light3D).shadow_enabled = true
	for node in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		(node as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		(node as MultiMeshInstance3D).visible = true
	for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (node as WorldEnvironment).environment
		if env:
			env.volumetric_fog_enabled = DropSettings.volumetric_fog
			env.ssao_enabled = DropSettings.quality_index >= 1
			env.glow_enabled = DropSettings.glow


## Runs the runner forward for `_run` seconds and writes one CSV row per rendered frame: the frame's
## own duration, the runner's speed and the camera's travel, so pacing and foot contact can be read
## off the data instead of guessed at.
func _probe_run() -> void:
	var camera := _get_camera()
	var csv := PackedStringArray(["t,dt_ms,speed,cam_dx,cam_dy,cam_dz,pos_x,pos_y,pos_z"])
	var csv_meta := "# area=%s fps_cap=%d window=%dx%d scaling=%.2f" % [_area, Engine.max_fps,
		DisplayServer.window_get_size().x, DisplayServer.window_get_size().y,
		get_tree().root.scaling_3d_scale]
	csv.append(csv_meta)
	Input.action_press(&"move_forward")
	var t0 := Time.get_ticks_usec()
	var last := t0
	var prev_cam := camera.global_position if camera else Vector3.ZERO
	var prev_pos := _player.global_position
	while Time.get_ticks_usec() - t0 < int(_run * 1_000_000.0):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - last) / 1000.0
		last = now
		var pos := _player.global_position
		var cam := camera.global_position if camera else Vector3.ZERO
		var dv := cam - prev_cam
		csv.append("%.4f,%.3f,%.3f,%.5f,%.5f,%.5f,%.3f,%.3f,%.3f" % [
			float(now - t0) / 1e6, dt, _player.get_horizontal_speed(), dv.x, dv.y, dv.z,
			pos.x, pos.y, pos.z])
		prev_cam = cam
		prev_pos = pos
	Input.action_release(&"move_forward")
	var path := _out.path_join("run_%s.csv" % _area)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string("\n".join(csv))
		file.close()
		print("[probe] wrote %s (%d frames)" % [path, csv.size() - 1])


## A camera that does not move: the runner's rig keeps settling under the controller's head bob and
## body interpolation, and a few millimetres of drift changes every pixel's value.
func _park_camera() -> Camera3D:
	var live := _get_camera()
	var at := _arg("--at", "")
	if at != "":
		var p := at.split(",")
		var eye := Vector3(float(p[0]), float(p[1]), float(p[2]))
		var lk := _arg("--look", "").split(",")
		var cam_free := Camera3D.new()
		cam_free.fov = float(_arg("--fov", "70"))
		cam_free.near = 0.05
		cam_free.far = 600.0
		add_child(cam_free)
		cam_free.global_position = eye
		cam_free.look_at(Vector3(float(lk[0]), float(lk[1]), float(lk[2])), Vector3.UP)
		cam_free.make_current()
		if _player:
			_player.set_physics_process(false)
		return cam_free
	var cam := Camera3D.new()
	cam.name = "ParkedCamera"
	cam.fov = live.fov if live else 74.0
	cam.near = live.near if live else 0.05
	cam.far = live.far if live else 600.0
	add_child(cam)
	cam.global_transform = live.global_transform if live else Transform3D.IDENTITY
	cam.make_current()
	if _player:
		_player.set_physics_process(false)
		_player.set_process_input(false)
	return cam


func _get_camera() -> Camera3D:
	if _player and _player.has_method(&"get_camera"):
		return _player.call(&"get_camera") as Camera3D
	for node in get_tree().root.find_children("*", "Camera3D", true, false):
		var cam := node as Camera3D
		if cam.current:
			return cam
	return null
