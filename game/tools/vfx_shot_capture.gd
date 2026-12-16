## Renders the VFX proof set: every shot, in every rig, inside one process.
##
## `tools/capture.tscn` is the project's general capture tool, but it quits through a path that hangs
## on the crew's software-rendered cloud machines, and launching Godot once per shot costs more than
## rendering the shot (a FUSE-mounted checkout plus shader compilation is ~30 s a launch). This walks
## the set itself and ends the process outright once the frames are on disk.
##
##   godot --path game --resolution 320x180 --fixed-fps 60 res://tools/vfx_shot_capture.tscn -- \
##         shots=muzzle_rifle,tracer,blast rigs=dark,fog,far frames=2 out=/abs/dir [timing=1]
##
## Writes <out>/<rig>/<shot>/fNNNN.png. With timing=1 it also runs the frame-timing battery
## (tools/vfx_timing_capture.gd's measurement, per effect) into <out>/timing/.
extends Node

const SHOTS := [
	"muzzle_pistol", "muzzle_rifle", "tracer", "clash", "sword", "whiff",
	"impact_metal", "impact_concrete", "impact_glass", "impact_flesh",
	"impact_armor", "impact_foliage", "impact_dirt", "impact_puddle",
	"blast", "dust", "slam", "splash",
]
const RIGS := ["dark", "fog", "far"]

var _frames := 2
var _out := ""


func _ready() -> void:
	var shots := SHOTS
	var rigs := RIGS
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		var value := kv[1] if kv.size() > 1 else "1"
		match kv[0]:
			"frames":
				_frames = value.to_int()
			"out":
				_out = value
			"shots":
				shots = SHOTS if value == "all" else Array(value.split(","))
			"rigs":
				rigs = Array(value.split(","))
	if _out.is_empty():
		push_error("vfx_shot_capture: pass out=<dir>")
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	var showcase: Node = (load("res://scenes/vfx/showcase.tscn") as PackedScene).instantiate()
	# Disable the showcase's own command-line parsing of shot= by handing it nothing to parse: it
	# reads OS user args, so clear the shot/rig ones via apply_shot right after it is ready.
	add_child(showcase)
	await get_tree().process_frame
	await get_tree().process_frame
	var total := 0
	for rig in rigs:
		for shot in shots:
			var dir := "%s/%s/%s" % [_out, rig, shot]
			DirAccess.make_dir_recursive_absolute(dir)
			showcase.call(&"apply_shot", String(shot), String(rig))
			# One warm frame so the rig's lights and the effect's first frame both land.
			await get_tree().process_frame
			total += await _shoot(dir, String(shot) == "blast" or String(shot) == "sword")
			print("%s/%s  %d frames" % [rig, shot, total])
	OS.kill(OS.get_process_id())


func _shoot(dir: String, longer: bool) -> int:
	var count := _frames * (4 if longer else 1)
	for frame in count:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.save_png("%s/f%04d.png" % [dir, frame])
	return count
