## Measures a combat encounter with the same statistics as the level bench: V-Sync off, a warm-up
## window (enemy spawns, first exchange, shader compiles), then wall-clock samples per frame reported
## as median / p90 / p95 / worst next to draw calls, primitives and video memory.
##
##   Godot --path game --resolution 1920x1080 res://tools/combat_bench.tscn -- \
##       runner=sentinel demo=brawl [frames=100] [warmup=180]
##
## The lab reads `demo=` from the same command line, so the scripted demo and the measurement always
## describe the same encounter.
extends Node3D

const LAB := preload("res://scenes/combat/combat_lab.tscn")

var opts := {}
var bench_frames := 100
var bench_warmup := 180


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if opts.has("runner"):
		Game.select_character(StringName(opts["runner"]))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	bench_frames = int(opts.get("frames", str(bench_frames)))
	bench_warmup = int(opts.get("warmup", str(bench_warmup)))
	_run()


func _run() -> void:
	print("[combat-bench] window %s  renderer %s" % [
		str(DisplayServer.window_get_size()), RenderingServer.get_video_adapter_name()])
	add_child(LAB.instantiate())
	for i in bench_warmup:
		await get_tree().process_frame
	await _measure("combat_%s" % String(opts.get("demo", "brawl")))
	get_tree().quit(0)


func _measure(name: String) -> void:
	await RenderingServer.frame_post_draw
	var samples: Array[float] = []
	while samples.size() < bench_frames:
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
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
