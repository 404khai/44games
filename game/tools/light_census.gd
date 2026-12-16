## Light census: what the renderer actually pays for lighting, per named view, without a GPU.
##
## It answers three questions a frame budget needs and a scene file cannot: how many lights a scene
## contains and of what kind, how many of those cast shadows *in the view the player is standing in*,
## and what the frame submits (primitives and draw calls) once the world has settled. Shadow maps are
## a whole extra pass over the world per casting light, so the casting count in view is the multiplier
## the triangle submission carries.
##
##   godot --headless --path game res://tools/light_census.tscn -- --scene=res://scenes/levels/campaign.tscn
##   godot --path game res://tools/light_census.tscn -- --scene=... --render --width 960 --height 540
##   godot --path game res://tools/light_census.tscn -- --views=drop,yard --frames=8 --dump
##
## Args (after `--`): `--scene=<res path>`, `--views=<a,b>`, `--frames=<n>`, `--width`, `--height`,
## `--render` (draw real frames; needs a renderer), `--metrics` (take primitives and draw calls per
## view, at any resolution -- the counts are resolution independent), `--shot=<dir>` (write one PNG per
## view), `--tag=<name>` (the prefix those PNGs carry, for the before/after pair), `--dump` (list every
## light),
## `--no-light-budget` (measure with the shadow budget off), `--out=<file.json>`.
extends Node

const CAMPAIGN := "res://scenes/levels/campaign.tscn"

var _scene_path := CAMPAIGN
var _only: PackedStringArray = []
var _frames := 8
var _width := 960
var _height := 540
var _render := false
var _metrics := false
var _no_shadows := false
var _dump := false
var _out := ""
var _shot_dir := ""
var _tag := "frame"
var _records: Array[Dictionary] = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--scene="):
			_scene_path = String(arg).trim_prefix("--scene=")
		elif String(arg).begins_with("--views="):
			_only = String(arg).trim_prefix("--views=").split(",")
		elif String(arg).begins_with("--frames="):
			_frames = int(String(arg).trim_prefix("--frames="))
		elif String(arg).begins_with("--width="):
			_width = int(String(arg).trim_prefix("--width="))
		elif String(arg).begins_with("--height="):
			_height = int(String(arg).trim_prefix("--height="))
		elif String(arg).begins_with("--out="):
			_out = String(arg).trim_prefix("--out=")
		elif String(arg).begins_with("--shot="):
			_shot_dir = String(arg).trim_prefix("--shot=")
		elif String(arg).begins_with("--tag="):
			_tag = String(arg).trim_prefix("--tag=")
		elif arg == "--render":
			_render = true
		elif arg == "--metrics":
			_metrics = true
		elif arg == "--no-shadows":
			_no_shadows = true
		elif arg == "--dump":
			_dump = true
	call_deferred(&"_run")


func _run() -> void:
	var packed := load(_scene_path) as PackedScene
	if packed == null:
		print("[census] cannot load " + _scene_path)
		get_tree().quit(1)
		return
	var level := packed.instantiate()
	add_child(level)
	for i in 20:
		await get_tree().process_frame
	var hooks: Dictionary = level.get("hooks") if level.get("hooks") != null else {}
	var authored := LightCensus.scan(level)
	var totals := LightCensus.totals(authored)
	print("[census] scene %s" % _scene_path)
	print("[census] lights total %d  directional %d  omni %d  spot %d  casting %d  (spots %d, omnis %d)" % [
		totals["lights"], totals["directional"], totals["omni"], totals["spot"],
		totals["casting"], totals["casting_spots"], totals["casting_omnis"]])
	print("[census-json] " + JSON.stringify(totals))
	if _dump:
		_dump_lights(authored, hooks)
	var budget: Node = get_node_or_null(^"/root/LightBudget")
	if _no_shadows:
		# The denominator of the shadow multiplier: the same view with no shadow map at all. The budget
		# has to be switched off first, or it puts the selected casters' shadows back within 0.2 s.
		if budget:
			budget.set_process(false)
			budget.set("enabled", false)
	var camera: Camera3D = null
	if _render:
		DisplayServer.window_set_size(Vector2i(_width, _height))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		await get_tree().process_frame
		camera = Camera3D.new()
		camera.fov = LightCensus.FOV
		camera.near = 0.05
		camera.far = 12000.0
		add_child(camera)
		camera.make_current()
		for node in get_tree().root.find_children("*", "CanvasLayer", true, false):
			if (node as CanvasLayer).layer >= 0:
				(node as CanvasLayer).visible = false
	for view in LightCensus.VIEWS:
		var name: String = view["name"]
		if not _only.is_empty() and not _only.has(name):
			continue
		var place := LightCensus.place(view, hooks)
		if place.is_empty():
			print("[census-view] %s: no anchor" % name)
			continue
		var eye: Vector3 = place["eye"]
		var look: Vector3 = place["look"]
		var live := LightCensus.scan(level)
		var in_view := LightCensus.in_view(live, eye, look)
		var record := {
			"view": name,
			"lights": totals["lights"],
			"casters": LightCensus.totals(live)["casting"],
			"casters_live": LightCensus.totals(live)["casting_live"],
			"casters_in_view": in_view["casting"],
			"lights_in_view": in_view["lights"],
			"casting_in_radius": in_view["casting_near"],
			"eye": [eye.x, eye.y, eye.z],
			"look": [look.x, look.y, look.z],
			"budget": budget != null and budget.get("enabled"),
		}
		if _no_shadows:
			for node in level.find_children("*", "Light3D", true, false):
				(node as Light3D).shadow_enabled = false
		if _render and camera:
			var measured := await _measure(level, camera, eye, look)
			for key in measured:
				record[key] = measured[key]
			if not _shot_dir.is_empty():
				DirAccess.make_dir_recursive_absolute(_shot_dir)
				var image := get_viewport().get_texture().get_image()
				if image:
					image.save_png(_shot_dir.path_join("%s_%s.png" % [_tag, name]))
					print("[census] shot %s" % _shot_dir.path_join("%s_%s.png" % [_tag, name]))
		print("[census-view] " + JSON.stringify(record))
		_records.append(record)
	if not _out.is_empty():
		var file := FileAccess.open(_out, FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(_records, "  "))
			file.close()
			print("[census] wrote " + _out)
	get_tree().quit(0)


## Every light the scene carries, with what it costs: the report's audit table comes from here.
func _dump_lights(rows: Array[Dictionary], hooks: Dictionary) -> void:
	for row in rows:
		var at: Vector3 = row["position"]
		var nearest := ""
		var best := 1e9
		for view in LightCensus.VIEWS:
			var place := LightCensus.place(view, hooks)
			if place.is_empty():
				continue
			var d: float = at.distance_to(place["eye"])
			if d < best:
				best = d
				nearest = String(view["name"])
		print("[light] %-46s %-11s %s energy %5.2f range %5.1f  nearest %s %.1f m" % [
			row["path"], row["kind"], "SHADOW" if row["shadow"] else "  --  ",
			row["energy"], row["range"], nearest, best])


## Steady-state primitives and draw calls from a still camera: the frame has to settle before it means
## anything (shader compiles, the fog volume filling, the first shadow atlas allocation). The same
## still is then measured with every shadow map switched off, which is what makes the shadow pass
## multiplier visible instead of inferred: the difference between the two is the cost of casting.
func _measure(level: Node, camera: Camera3D, eye: Vector3, look: Vector3) -> Dictionary:
	_hold_area_lighting(level, eye)
	camera.global_position = eye
	camera.look_at(look, Vector3.UP)
	if _no_shadows:
		_metrics = true
	if not _metrics:
		# A still only needs the frame to settle; the primitives and draw calls of a still are the
		# same at any resolution, so the numbers are taken by their own cheap low-resolution pass.
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		return {}
	for i in 16:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var lit := await _sample()
	if _no_shadows:
		return {"tris": lit["tris"], "tris_min": lit["min"], "tris_max": lit["max"],
				"draws": lit["draws"], "frames": lit["frames"], "ms": lit["ms"]}
	var casters: Array[Light3D] = []
	for node in level.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light.shadow_enabled:
			casters.append(light)
			light.shadow_enabled = false
	for i in 6:
		await get_tree().process_frame
	var unlit := await _sample()
	for light in casters:
		light.shadow_enabled = true
	for i in 4:
		await get_tree().process_frame
	return {
		"tris": lit["tris"], "tris_min": lit["min"], "tris_max": lit["max"],
		"draws": lit["draws"], "frames": lit["frames"],
		"tris_no_shadow": unlit["tris"], "draws_no_shadow": unlit["draws"],
		"ms": lit["ms"], "ms_no_shadow": unlit["ms"],
		"passes": snappedf(float(lit["tris"]) / maxf(float(unlit["tris"]), 1.0), 0.01),
	}


func _sample() -> Dictionary:
	var tris: Array[int] = []
	var draws: Array[int] = []
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in _frames:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
		tris.append(RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		draws.append(RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	tris.sort()
	draws.sort()
	times.sort()
	if tris.is_empty():
		return {"tris": 0, "min": 0, "max": 0, "draws": 0, "frames": 0, "ms": 0.0}
	return {
		"tris": tris[tris.size() / 2], "min": tris[0], "max": tris[tris.size() - 1],
		"draws": draws[draws.size() / 2], "frames": tris.size(),
		"ms": times[times.size() / 2],
	}


## A capture camera is not the player, so the level keeps re-applying the player's own area every
## physics frame. Pin the area the camera is standing in, the way the level's own capture rig does.
func _hold_area_lighting(level: Node, at: Vector3) -> void:
	if level.has_method(&"apply_area_environment"):
		if "hold_area_lighting" in level:
			level.set("hold_area_lighting", true)
		level.call(&"apply_area_environment", at)
