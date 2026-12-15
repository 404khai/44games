## Honest frame-cost measurement for a level on whatever renderer the machine really has.
##
## There is no GPU on the CI machine: Godot's Forward+ renderer runs on lavapipe (software Vulkan),
## so the absolute numbers are not a shipping frame budget -- they are a comparative measure of how
## much the structure puts in front of the renderer. The report says so; the draw-call and triangle
## counts are the parts that transfer to a GPU machine.
##
##   Godot --path game --resolution 1280x720 res://tools/structures_bench.tscn -- \
##       scene=res://levels/structures/oil_platform.tscn frames=180 preset=0
extends Node

var opts := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var path := String(opts.get("scene", "res://levels/structures/oil_platform.tscn"))
	var frames := int(opts.get("frames", "180"))
	var scene := (load(path) as PackedScene).instantiate()
	if opts.has("preset") and scene.has_method(&"apply_preset"):
		scene.call(&"apply_preset", int(opts["preset"]))
	add_child(scene)
	for i in 20:
		await get_tree().process_frame
	var times: Array[float] = []
	for i in frames:
		var start := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		times.append(float(Time.get_ticks_usec() - start) / 1000.0)
	times.sort()
	var total := 0.0
	for t in times:
		total += t
	var mean := total / maxf(1.0, float(times.size()))
	var p50 := times[int(times.size() * 0.5)]
	var p95 := times[int(times.size() * 0.95)]
	var worst := times[times.size() - 1]
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var objects := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var video_mem := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	print("BENCH %s" % path.get_file())
	print("  frames      %d at %dx%d, %s" % [frames, int(opts.get("width", "1280")),
			int(opts.get("height", "720")),
			RenderingServer.get_current_rendering_method()])
	print("  frame ms    mean %.1f  p50 %.1f  p95 %.1f  worst %.1f" % [mean, p50, p95, worst])
	print("  fps         mean %.1f  p50 %.1f  p95 %.1f" % [1000.0 / maxf(mean, 0.001),
			1000.0 / maxf(p50, 0.001), 1000.0 / maxf(p95, 0.001)])
	print("  draw calls  %d" % draw_calls)
	print("  primitives  %d" % primitives)
	print("  objects     %d  nodes %d" % [objects, nodes])
	print("  video mem   %.1f MB" % video_mem)
	print("  adapter     %s" % RenderingServer.get_video_adapter_name())
	get_tree().quit()
