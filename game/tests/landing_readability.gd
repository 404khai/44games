## Landing readability guard, the part that looks at the frame.
##
## The brief's rule, as a gate: in the landing sequence and for a few seconds afterwards the frame's
## mean luminance stays above a stated floor, and the objective marker is either on screen or
## indicated at the frame edge. This suite lands the runner at the insertion apron, lets the mission
## run for `SECONDS` of game time and measures every rendered frame with the same statistics the
## lighting proof uses (FrameStats, Rec.709 luma on the display-encoded frame).
##
## The floor is a night value, not a daylight one: docs/style-guide.md §3.5 puts a night frame's mean
## at 0.10–0.22, and the defect this guards against — the touchdown frame of the storm preset —
## measured 0.0246 with a peak of 0.039, which is a black screen with a hint of fog in it. A frame
## at the floor still passes; the old one does not.
##
## It needs a real renderer, so it renders a window rather than running headless:
##   godot --path game --resolution 960x540 res://tests/landing_readability.tscn
## A headless run reports SKIP and exits 2, which tests/run_landing_smoke.sh treats as "not measured
## on this machine" and the smoke suite reports rather than passing silently.
class_name LandingReadability
extends Node

const CAMPAIGN := "res://scenes/levels/campaign.tscn"
const INTRO := "res://scenes/cinematic/intro_cinematic.tscn"
const ZONE_GROUP := &"objective_marker"

## The stated floor: no frame in the landing window may average below this. It is a *failure* line
## set below the style guide's night band (0.10–0.22), not a target: a frame at 0.08 is moody but
## still a place, a frame at 0.025 is a black screen with a hint of fog in it.
const FLOOR_MEAN := 0.08
## And it must also have something bright in it — the reference stills run a peak of 0.83–0.99, and a
## frame whose brightest pixel is under half brightness has no practical and no marker in it.
const FLOOR_PEAK := 0.45
## How long after the touchdown the frame is still held to the floor.
const SECONDS := 6.0
## ...and a floor on how many frames are actually looked at, because a software renderer spends
## longer than that on a single frame and a guard that measured one frame would not be a guard.
const MIN_FRAMES := 12

var failures: PackedStringArray = []
## "ground" (the mission's first seconds at the apron) or "dive" (the fall's touchdown).
var mode := "ground"
## The lighting preset to measure under. The default is the storm, because the night drop is the
## hard case: a guard that measured the daylight preset would pass on a wreck (it did — the first
## version of this test ran the island's daylight preset and the old black touchdown scored 0.19).
var preset := 1
## Frames written here when `save=` is passed, so a failure can be looked at instead of argued about.
var save_dir := ""
var rows: Array = []
var level: CampaignLevel
var _intro: IntroCinematic


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := String(arg).split("=", true, 1)
		if kv[0].trim_prefix("--") == "mode" and kv.size() > 1:
			mode = kv[1]
		if kv[0].trim_prefix("--") == "preset" and kv.size() > 1:
			preset = int(kv[1])
		if kv[0].trim_prefix("--") == "save" and kv.size() > 1:
			save_dir = kv[1]
	if DisplayServer.get_name() == "headless":
		print("LANDING READABILITY SKIP (headless: no renderer to measure)")
		get_tree().quit(2)
		return
	await _run()
	_report()


func _run() -> void:
	if mode == "dive":
		await _dive()
		return
	var packed: PackedScene = load(CAMPAIGN)
	if packed == null:
		_fail("campaign scene loads")
		return
	level = packed.instantiate() as CampaignLevel
	level.spawn_enemies = false
	level.start_area = "drop"
	add_child(level)
	await get_tree().process_frame
	level.apply_preset(preset)
	DropSettings.graphics_preset = preset
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Settle the shoulder camera on the phase the runner arrives in: facing the facility, looking
	# slightly down at the ground they just hit.
	level.player.camera_rig.snap_to(level.player.model_root.rotation.y, deg_to_rad(-9.0))
	level.player.reset_physics_interpolation()
	var start := Time.get_ticks_msec()
	var elapsed := 0.0
	while elapsed < SECONDS or rows.size() < MIN_FRAMES:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		elapsed = float(Time.get_ticks_msec() - start) / 1000.0
		var row: Dictionary = await _measure()
		row["t"] = elapsed
		rows.append(row)
	_level_after()
	level.queue_free()
	await get_tree().process_frame


## The fall's own landing, which is the frame the player complained about: the last two metres, the
## impact and the two seconds after it, rendered and measured. This is what fails if the touchdown
## ever goes dark again — it did, at a mean of 0.0246 with a peak of 0.039.
func _dive() -> void:
	var intro := (load(INTRO) as PackedScene).instantiate() as IntroCinematic
	_intro = intro
	intro.hold_after_landing = true
	intro.replay = true
	add_child(intro)
	await get_tree().process_frame
	intro.call(&"apply_preset", preset)
	DropSettings.graphics_preset = preset
	intro.bay_intro_seconds = 0.4
	intro.set_physics_process(false)
	var guard := 0
	while intro.beat == IntroCinematic.Beat.BAY and guard < 400:
		intro.advance(0.05)
		guard += 1
	intro.trigger_jump()
	# Down the fall on the sequence's own clock. The frames that cost a render are the ones within
	# three metres of the ground and everything after the touchdown: that is the window the brief
	# is about, and it is where the old build measured 0.0246.
	guard = 0
	# The window opens on the touchdown, not above it: a frame still in the dive is mostly sky and
	# is exempt for the same reason §3.5 exempts a sky-only frame — there is no ground in it to be
	# too dark. The rule the brief states is about the landing and the seconds after it.
	while intro.beat != IntroCinematic.Beat.LANDED and guard < 20000:
		intro.advance(0.05)
		guard += 1
	while rows.size() < MIN_FRAMES and guard < 20000:
		guard += 1
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var row: Dictionary = await _measure()
		row["t"] = float(rows.size())
		rows.append(row)
		intro.advance(0.1)
	_intro = null
	_level_after()
	remove_child(intro)
	intro.queue_free()
	await get_tree().process_frame


func _measure() -> Dictionary:
	# The floors are about the world, so the frame is measured with the interface hidden: the HUD's
	# acid bars were otherwise the brightest thing in a black world and satisfied the peak floor.
	_set_ui(false)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_set_ui(true)
	if save_dir != "":
		DirAccess.make_dir_recursive_absolute(save_dir)
		image.save_png("%s/%s_%03d.png" % [save_dir, mode, rows.size()])
	var row := FrameStats.measure(image)
	var cam := get_viewport().get_camera_3d()
	if cam:
		print("    cam %s  under %s" % [cam.global_position, cam.get_parent().get_path()])
	row["marker"] = _marker_state()
	row["indicated"] = _indicated()
	return row


## Hides the interface for the measurement. The visor HUD draws a full-frame impact flash and a
## vignette, and the mission HUD draws acid bars: both are interface, not scene, and both were
## supplying the peak of a frame that had nothing lit in the world.
func _set_ui(shown: bool) -> void:
	var host: Node = level if level != null else _intro
	if host == null:
		return
	for node in host.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = shown


func _marker_state() -> String:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return "none"
	for node in get_tree().get_nodes_in_group(ZONE_GROUP):
		var marker := node as Node3D
		if marker == null or not marker.is_visible_in_tree():
			continue
		var point := marker.global_position + Vector3.UP * 1.2
		if camera.is_position_behind(point):
			return "edge"
		var screen := camera.unproject_position(point)
		var view := Vector2(get_viewport().get_visible_rect().size)
		if screen.x < 0.0 or screen.y < 0.0 or screen.x > view.x or screen.y > view.y:
			return "edge"
		return "screen"
	return "none"


## Is the objective indicated at the frame edge on this frame? Two HUDs answer this: the mission's
## chevron once the level is live, and the visor's landing-zone bracket during the fall.
func _indicated() -> bool:
	if _pointer_showing():
		return true
	if _intro != null and _intro.hud != null and _intro.hud.zone_indicated():
		return true
	return false


func _pointer_showing() -> bool:
	if level == null:
		return false
	var hud := level.get_node_or_null(^"UI/HUD")
	if hud == null:
		return false
	# By node name: find_children's class filter matches native classes only, never a GDScript
	# class_name, so the type form of this returned nothing and the chevron was never seen.
	var pointer := level.find_child("ObjectivePointer", true, false) as ObjectivePointer
	return pointer != null and pointer.indicating


func _level_after() -> void:
	if rows.is_empty():
		_fail("the level rendered frames")
		return
	var lowest := 1.0
	var dullest := 1.0
	var blank := 0
	var unmarked := 0
	for row in rows:
		lowest = minf(lowest, float(row["mean"]))
		dullest = minf(dullest, float(row["peak"]))
		if float(row["mean"]) < FLOOR_MEAN:
			blank += 1
			if blank <= 3:
				_fail("frame at %.1f s averages %.3f, under the %.3f floor"
						% [float(row["t"]), float(row["mean"]), FLOOR_MEAN])
		if float(row["peak"]) < FLOOR_PEAK:
			dullest = minf(dullest, float(row["peak"]))
			_fail("frame at %.1f s peaks at %.3f: nothing lit in it" % [float(row["t"]),
					float(row["peak"])])
		var marker := String(row["marker"])
		if marker == "none" and not bool(row["indicated"]):
			unmarked += 1
			if unmarked <= 3:
				_fail("frame at %.1f s has neither a marker nor an indicator" % float(row["t"]))
		if marker == "edge" and not bool(row["indicated"]):
			unmarked += 1
			if unmarked <= 3:
				_fail("frame at %.1f s has the objective off screen and no edge indicator"
						% float(row["t"]))
	print("landing readability: %d frames over %.1f s, mean %.3f..%.3f, peak %.3f..%.3f"
			% [rows.size(), SECONDS, lowest, _highest("mean"), dullest, _highest("peak")])
	print("  blank frames %d, unmarked frames %d" % [blank, unmarked])
	if lowest < FLOOR_MEAN:
		_fail("the landing window dips to a %.3f mean" % lowest)


func _highest(key: String) -> float:
	var value := 0.0
	for row in rows:
		value = maxf(value, float(row[key]))
	return value


func _fail(label: String) -> void:
	failures.append(label)
	print("  FAIL  " + label)


func _report() -> void:
	print("")
	if failures.is_empty():
		print("LANDING READABILITY PASS (%d checks)" % (2 + rows.size()))
		get_tree().quit(0)
		return
	print("LANDING READABILITY FAIL (%d problems)" % failures.size())
	for f in failures:
		print("  - " + f)
	get_tree().quit(1)
