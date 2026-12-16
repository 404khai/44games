## Renders N frames of the VFX showcase and exits, for the proof set.
##
## `tools/capture.tscn` is the project's general capture tool, but it quits through a path that hangs
## on the crew's software-rendered cloud machines, and a hung renderer stalls the whole capture run.
## This does the same job with the same guarantee as tools/vfx_timing_capture.gd: render, save,
## quit — and the showcase reads its own `shot=` / `rig=` arguments from the command line, so the
## only thing this adds is the loop.
##
##   godot --path game --resolution 320x180 --fixed-fps 60 res://tools/vfx_shot_capture.tscn \
##         -- shot=muzzle_rifle rig=dark frames=2 out=/abs/dir
extends Node

var _frames := 2
var _out := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		var value := kv[1] if kv.size() > 1 else "1"
		match kv[0]:
			"frames":
				_frames = value.to_int()
			"out":
				_out = value
	if _out.is_empty():
		push_error("vfx_shot_capture: pass out=<dir>")
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	var showcase: Node = (load("res://scenes/vfx/showcase.tscn") as PackedScene).instantiate()
	add_child(showcase)
	await _shoot()
	# A plain quit() waits on the software renderer's worker threads and can hang for minutes on a
	# lavapipe device; the frames are already on disk, so end the process outright.
	OS.kill(OS.get_process_id())


func _shoot() -> void:
	for frame in _frames:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.save_png("%s/f%04d.png" % [_out, frame])
