## Renders the intro cinematic deterministically: steps the sequence on a fixed clock instead of
## wall time, so a capture can skip to a beat, render one still, or record a whole run.
##
## godot --path game --resolution 1920x1080 res://tools/cinematic_capture.tscn -- \
##   scene=res://scenes/cinematic/intro_cinematic.tscn [from=12.0] [until=27.0] [fps=30] \
##   [record=/abs/dir] [every=1] [out=/abs/still.png] [preset=0] [runner=sentinel]
extends Node

var opts := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var scene: Node = (load(opts.scene) as PackedScene).instantiate()
	# The capture owns the sequence for its whole length: a cinematic that hands the run to the
	# level would free this tool mid-await, so it is held on the ground instead.
	if scene is IntroCinematic:
		(scene as IntroCinematic).hold_after_landing = true
	add_child(scene)
	await get_tree().process_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if opts.has("preset") and scene.has_method(&"apply_preset"):
		scene.call(&"apply_preset", int(opts.preset))
	scene.set_process(false)
	var step := 1.0 / float(opts.get("fps", "30"))
	var until := float(opts.get("until", "30"))
	var from := float(opts.get("from", "0"))
	var every := int(opts.get("every", "1"))
	var record: String = opts.get("record", "")
	# `fast=1` steps the sequence without rendering the frames in between, so a still a long way into
	# the sequence costs one render instead of one per step. Software Vulkan needs this.
	var fast := opts.has("fast")
	# Scripted player beats, in seconds on the sequence's own clock: `jump_at` presses jump at the
	# ramp, `flare_at` opens the air brake, and `flare_below` does it at the first frame the fall is
	# low enough to allow it (the flare's own altitude gate).
	var jump_at := float(opts.get("jump_at", "-1"))
	var flare_at := float(opts.get("flare_at", "-1"))
	var flare_below := float(opts.get("flare_below", "-1"))
	var time := 0.0
	var shot := 0
	var still_done := false
	while time < until:
		scene.call(&"advance", step)
		time += step
		if jump_at >= 0.0 and time >= jump_at:
			scene.call(&"trigger_jump")
			jump_at = -1.0
		if flare_at >= 0.0 and time >= flare_at:
			scene.call(&"trigger_flare")
			flare_at = -1.0
		if flare_below >= 0.0 and time >= 6.0 and scene.call(&"dive_altitude") <= flare_below:
			scene.call(&"trigger_flare")
			flare_below = -1.0
		if time + 0.0001 < from:
			continue
		var record_now := record != "" and shot % every == 0
		var still_now := opts.has("out") and not still_done
		# Only the frames that get written pay for a render: `fast` skips the rest of the steps.
		if not fast or record_now or still_now:
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
		if record_now:
			_save("%s/f%04d.png" % [record, shot / every])
		shot += 1
		if still_now:
			_save(opts.out)
			still_done = true
	get_tree().quit(0)


func _save(path: String) -> void:
	var image := get_viewport().get_texture().get_image()
	if image.get_width() > 1920:
		image.resize(1920, int(1920.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png(path)
