## Renders the landing and measures it. This is the instrument behind "never a black frame": the four
## frames of the report (mid-dive, 2 m above the ground, touchdown, five seconds after) plus a
## two-frame-a-second record of the first minute on the ground, each one printed with its mean, peak
## and darkest-2% luminance and its objective-marker state.
##
##   godot --path game --resolution 960x540 res://tools/landing_probe.tscn -- \
##       out=/abs/dir tag=before [mode=dive,ground] [preset=1] [seconds=60] [step=2.0] [at=x,y,z]
##
## `mode=dive` steps the opening cinematic deterministically (`advance`) and renders only the stills
## it keeps, so the fall costs one render per point. `mode=ground` runs the campaign level for real
## from the drop anchor: it walks the runner toward the facility and renders every `step` seconds of
## game time, which is what a player's first minute actually looks like.
##
## Numbers are Rec.709 luma on the display-encoded frame (FrameStats), read against
## docs/style-guide.md §3.5: a night frame runs a mean of 0.10–0.22, a peak of 0.80–0.99 and a
## darkest 2% at or under 0.03.
extends Node

const INTRO := "res://scenes/cinematic/intro_cinematic.tscn"
const CAMPAIGN := "res://scenes/levels/campaign.tscn"
const ZONE_GROUP := &"objective_marker"

var opts := {}
var out_dir := "user://landing_probe"
var tag := "probe"
var rows: Array = []
var shot := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := String(arg).split("=", true, 1)
		opts[kv[0].trim_prefix("--")] = kv[1] if kv.size() > 1 else "1"
	out_dir = String(opts.get("out", out_dir))
	tag = String(opts.get("tag", tag))
	DirAccess.make_dir_recursive_absolute(out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	run.call_deferred()


func run() -> void:
	var mode := String(opts.get("mode", "dive"))
	if mode == "ground":
		await _ground()
	else:
		await _dive()
	_write_stats()
	print("landing probe: %d frames measured into %s" % [rows.size(), out_dir])
	get_tree().quit(0)


# --- dive ---------------------------------------------------------------------------------------

## The dive as the player flies it: jump at the lip, steer, flare at the last hundred metres. The
## cinematic is stepped on its own clock, so "2 m above the ground" is the same frame on every run.
func _dive() -> void:
	var intro := (load(INTRO) as PackedScene).instantiate() as IntroCinematic
	intro.hold_after_landing = true
	intro.replay = true
	add_child(intro)
	await get_tree().process_frame
	if opts.has("preset"):
		intro.call(&"apply_preset", int(opts["preset"]))
	intro.bay_intro_seconds = 0.4
	intro.set_physics_process(false)
	var guard := 0
	while intro.beat == IntroCinematic.Beat.BAY and guard < 400:
		intro.advance(0.05)
		guard += 1
	intro.trigger_jump()
	# Down the fall without rendering: only the frames that are kept pay for a render.
	guard = 0
	while intro.call(&"dive_altitude") > 200.0 and guard < 4000:
		intro.advance(0.1)
		guard += 1
	await _still("dive_mid", intro)
	while intro.call(&"dive_altitude") > 2.0 and guard < 8000:
		intro.advance(0.1)
		guard += 1
	await _still("dive_two_metres", intro)
	guard = 0
	while intro.beat != IntroCinematic.Beat.LANDED and guard < 2000:
		intro.advance(0.05)
		guard += 1
	await _still("touchdown", intro)
	print("  landing_point %s  zone %s  drop hook %s" % [intro.landing_point, intro.zone_point,
			intro._hooks.get("drop")])
	intro.advance(0.05)
	await _still("landed_050", intro)
	intro.advance(1.2)
	await _still("landed_125", intro)
	remove_child(intro)
	intro.queue_free()


# --- ground -------------------------------------------------------------------------------------

## The mission's own first minute: the runner stands on the apron where the fall put them, walks
## toward the gate and is measured every `step` seconds of game time.
func _ground() -> void:
	var level := (load(CAMPAIGN) as PackedScene).instantiate() as CampaignLevel
	add_child(level)
	await get_tree().process_frame
	if opts.has("preset"):
		level.call(&"apply_preset", int(opts["preset"]))
	var player := level.player
	if opts.has("at"):
		var p: PackedFloat64Array = String(opts["at"]).split_floats(",")
		player.global_position = Vector3(p[0], p[1], p[2])
		player.reset_physics_interpolation()
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _still("ground_touchdown", level)
	var step := float(opts.get("step", 2.0))
	var seconds := float(opts.get("seconds", 60.0))
	var walk_after := float(opts.get("walk_after", 0.0))
	# Fast-forward: the level is stepped by the engine's own clock, so a 60 s minute costs 60 s of
	# wall time at 1.0. Four is enough to keep the reel short without breaking the controller.
	Engine.time_scale = float(opts.get("time_scale", 4.0))
	var elapsed := 0.0
	var next := step
	while elapsed < seconds:
		await get_tree().process_frame
		elapsed += get_process_delta_time() * Engine.time_scale
		if elapsed >= walk_after and walk_after >= 0.0 and not Input.is_action_pressed(&"move_forward"):
			Input.action_press(&"move_forward")
		if elapsed >= next:
			next += step
			await _still("ground_%03d" % int(round(elapsed)), level)
	Input.action_release(&"move_forward")
	Engine.time_scale = 1.0
	remove_child(level)
	level.queue_free()


# --- measurement --------------------------------------------------------------------------------

func _still(name: String, host: Node) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_save(image, "%s/%s_%s.png" % [out_dir, tag, name])
	var row := FrameStats.measure(image)
	row["name"] = name
	row["marker"] = _marker_state(host, image)
	rows.append(row)
	print("%-22s mean %.4f  p50 %.4f  p99 %.4f  peak %.4f  white %.4f  shadow %.4f  marker %s"
			% [name, row["mean"], row["p50"], row["p99"], row["peak"], row["clipped"],
			row["shadow_floor"], row["marker"]])


## Where the objective marker is: `screen` when the active marker projects inside the frame, `edge`
## when it is behind the camera or outside it, `none` when the mission is between markers. The guard
## treats `edge` as acceptable only when the HUD indicator is showing, which is why the probe reports
## it rather than guessing.
func _marker_state(host: Node, image: Image) -> String:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return "none"
	var best: Node3D = null
	for node in get_tree().get_nodes_in_group(ZONE_GROUP):
		var marker := node as Node3D
		if marker == null or not marker.is_visible_in_tree():
			continue
		if host is CampaignLevel and not (marker as Node).is_ancestor_of(host) \
				and not host.is_ancestor_of(marker):
			continue
		best = marker
		break
	if best == null:
		return "none"
	var point := best.global_position + Vector3.UP * 1.2
	if camera.is_position_behind(point):
		return "edge"
	var screen := camera.unproject_position(point)
	var size := Vector2(image.get_width(), image.get_height())
	if screen.x < 0.0 or screen.y < 0.0 or screen.x > size.x or screen.y > size.y:
		return "edge"
	return "screen"


func _save(image: Image, path: String) -> void:
	if image.get_width() > 1920:
		image.resize(1920, int(1920.0 * image.get_height() / image.get_width()),
				Image.INTERPOLATE_LANCZOS)
	image.save_png(path)
	shot += 1


func _write_stats() -> void:
	var file := FileAccess.open("%s/%s_stats.json" % [out_dir, tag], FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(rows, "  "))
		file.close()
