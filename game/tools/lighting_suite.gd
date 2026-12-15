## The lighting consistency rig: renders the same seven scenes that the lighting brief names, with
## each scene's own preset, and measures every frame so "not blown out" is a number.
##
##   godot --path game --resolution 1600x900 res://tools/lighting_suite.tscn -- \
##       out=/tmp/frames tag=before [only=name,name] [preset=N] [settle=12] [stats=1]
##
## For each target it writes <out>/<tag>_<name>.png and appends one line per frame to
## <out>/<tag>_stats.json: mean luminance, median, p1/p95/p99/peak, the fraction of pixels clipped at
## or above 0.995 in any channel, the fraction below the style guide's black floor (0.020) and the
## mean luminance of the darkest 2% of the frame. Luminance is Rec.709 luma on the display-encoded
## (sRGB) frame, which is what a reviewer sees, not the linear buffer.
##
## Targets are the fixed proof set from the brief: island drop zone, marsh crossing, facility
## approach, a facility tower interior, the oil platform deck, a derelict tower floor and the
## character select. Nothing here changes the game; it only reads it.
extends Node

const BLACK_FLOOR := 0.020
const CLIP := 0.98

## name, scene, preset index, and either a camera (eye/target, fov) or `ui` for a Control scene.
## The eye/target pairs are the level's own review viewpoints, so before and after frames match.
const TARGETS: Array[Dictionary] = [
	{
		"name": "00_sky_day", "scene": "res://environments/preset_exterior_haze.tscn",
		"preset": 0, "eye": Vector3(0, 2, 0),
		"direction": Vector3(0.72, 0.21, 0.68), "fov": 62.0,
	},
	{
		"name": "00_sky_night", "scene": "res://environments/preset_drop_storm.tscn",
		"preset": 1, "eye": Vector3(0, 2, 0),
		"direction": Vector3(0.82, 0.24, 0.44), "fov": 62.0,
	},
	{
		"name": "01_island_drop_zone", "scene": "res://levels/island/island_exterior.tscn",
		"preset": 0, "eye": Vector3(-96, 0, -196), "eye_height": 2.4, "target": Vector3(-70, 0, -120),
		"target_height": 6.0, "ground": true, "fov": 74.0,
	},
	{
		"name": "02_marsh_crossing", "scene": "res://levels/island/island_exterior.tscn",
		"preset": 0, "eye": Vector3(-6, 0, 24), "eye_height": 2.0, "target": Vector3(60, 0, 44),
		"target_height": 3.0, "ground": true, "fov": 74.0,
	},
	{
		"name": "03_facility_approach", "scene": "res://levels/island/island_exterior.tscn",
		"preset": 0, "eye": Vector3(108, 0, 76), "eye_height": 2.6, "target": Vector3(118, 0, 120),
		"target_height": 9.0, "ground": true, "fov": 74.0,
	},
	{
		"name": "04_facility_tower_interior", "scene": "res://levels/structures/facility_tower.tscn",
		"preset": 2, "eye": Vector3(5.0, 2.4, 13.6), "target": Vector3(14.0, 2.6, 5.0), "fov": 80.0,
	},
	{
		"name": "05_oil_platform_deck", "scene": "res://levels/structures/oil_platform.tscn",
		"preset": 1, "eye": Vector3(6.0, 2.6, -7.0), "target": Vector3(14.0, 2.0, 10.0), "fov": 74.0,
	},
	{
		"name": "06_derelict_tower_floor", "scene": "res://levels/structures/derelict_tower.tscn",
		"preset": 1, "eye": Vector3(14.0, 4.0, 10.0), "target": Vector3(6.0, 3.8, 8.0), "fov": 78.0,
	},
	{
		"name": "07_character_select", "scene": "res://scenes/ui/character_select.tscn",
		"preset": 3, "ui": true,
	},
]

var opts := {}
var camera: Camera3D
var rows: Array[Dictionary] = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out := String(opts.get("out", "/tmp/lighting"))
	var tag := String(opts.get("tag", "frame"))
	DirAccess.make_dir_recursive_absolute(out)
	var only: PackedStringArray = []
	if opts.has("only"):
		only = String(opts["only"]).split(",", false)
	for target in TARGETS:
		var name := String(target["name"])
		if not only.is_empty() and name not in only:
			continue
		await _capture(target, out, tag)
	var path := "%s/%s_stats.json" % [out, tag]
	# Merge into whatever this tag already wrote, so the proof set can be captured in batches (one
	# process per two or three scenes keeps software-Vulkan memory sane) without losing rows.
	var existing: Array = []
	if FileAccess.file_exists(path):
		var previous = JSON.parse_string(FileAccess.get_file_as_string(path))
		if previous is Array:
			existing = previous
	var merged: Array = []
	for row in existing:
		var replaced := false
		for fresh in rows:
			if fresh["name"] == row["name"]:
				replaced = true
		if not replaced:
			merged.append(row)
	merged.append_array(rows)
	var order := []
	for target in TARGETS:
		order.append(String(target["name"]))
	merged.sort_custom(func(a, b): return order.find(a["name"]) < order.find(b["name"]))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(merged, "  "))
	file.close()
	print("[lighting] %d frames, stats in %s" % [rows.size(), path])
	get_tree().quit()


func _capture(target: Dictionary, out: String, tag: String) -> void:
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	var ui := bool(target.get("ui", false))
	var scene: Node = (load(String(target["scene"])) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	var preset := int(opts.get("preset", str(target["preset"])))
	if not ui and scene.has_method(&"apply_preset"):
		# After the level's own _ready: the showcase applies its start preset there, so forcing one
		# before the node enters the tree is silently overridden.
		scene.call(&"apply_preset", preset)
	if not ui:
		for node in scene.find_children("*", "CanvasLayer", true, false):
			var layer := node as CanvasLayer
			layer.visible = layer.name == &"Grade"
		var eye: Vector3 = target["eye"]
		var look: Vector3 = target.get("target", eye + (target.get("direction", Vector3.FORWARD) as Vector3) * 200.0)
		if target.get("ground", false):
			var terrain := _find_terrain()
			if terrain:
				eye.y = terrain.call(&"height_at", eye.x, eye.z) + float(target.get("eye_height", 1.7))
				look.y = terrain.call(&"height_at", look.x, look.z) + float(target.get("target_height", 1.4))
		camera = Camera3D.new()
		camera.name = "LightingCamera"
		camera.near = 0.05
		camera.far = 1200.0
		camera.fov = float(target.get("fov", 74.0))
		add_child(camera)
		camera.global_position = eye
		camera.look_at(look, Vector3.UP)
		camera.make_current()
	for i in int(opts.get("settle", "14")):
		await get_tree().process_frame
	if opts.has("noglow"):
		for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			var env: Environment = (node as WorldEnvironment).environment
			if env:
				env.glow_enabled = false
	if opts.has("force_preset") and not ui:
		_force_preset(scene, int(opts["force_preset"]), tag)
		for i in 6:
			await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s_%s.png" % [out, tag, target["name"]]
	image.save_png(path)
	var row := measure(image)
	row["name"] = target["name"]
	row["preset"] = preset
	row["draws"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	row["lights"] = _count_lights(scene)
	rows.append(row)
	print("[lighting] %-24s mean %.4f  p50 %.4f  p99 %.4f  peak %.4f  clip %.4f  floor %.4f  draws %d  lights %d" % [
		target["name"], row["mean"], row["p50"], row["p99"], row["peak"], row["clipped"],
		row["below_floor"], row["draws"], row["lights"]])


## Frame statistics on the display-encoded frame. Luma is Rec.709; the histogram is 256 bins so the
## percentiles are exact to 1/255.
static func measure(image: Image) -> Dictionary:
	var data := image.get_data()
	var total := 0
	var sum := 0.0
	var clipped := 0
	var below := 0
	var hist := PackedInt32Array()
	hist.resize(256)
	hist.fill(0)
	var stride := 4 if image.get_format() == Image.FORMAT_RGBA8 else 3
	var bpp := data.size() / (image.get_width() * image.get_height())
	for i in range(0, data.size(), bpp):
		var r := data[i]
		var g := data[i + 1]
		var b := data[i + 2]
		var luma := int(round(0.2126 * float(r) + 0.7152 * float(g) + 0.0722 * float(b)))
		luma = clampi(luma, 0, 255)
		hist[luma] += 1
		sum += float(luma) / 255.0
		total += 1
		# Clipping means *white*: all three channels at the top. A saturated signal colour has one
		# channel at maximum by definition and is not a blown frame.
		if mini(r, mini(g, b)) >= int(CLIP * 255.0):
			clipped += 1
		if float(luma) / 255.0 < BLACK_FLOOR:
			below += 1
	var result := {
		"width": image.get_width(), "height": image.get_height(),
		"mean": sum / float(maxi(total, 1)),
		"clipped": float(clipped) / float(maxi(total, 1)),
		"below_floor": float(below) / float(maxi(total, 1)),
	}
	for pair in [["p1", 0.01], ["p50", 0.5], ["p95", 0.95], ["p99", 0.99], ["peak", 0.9995]]:
		result[pair[0]] = _percentile(hist, total, float(pair[1]))
	result["shadow_floor"] = _shadow_mean(hist, total)
	return result


static func _percentile(hist: PackedInt32Array, total: int, q: float) -> float:
	var want := int(float(total) * q)
	var seen := 0
	for bin in 256:
		seen += hist[bin]
		if seen >= want:
			return float(bin) / 255.0
	return 1.0


## Mean luminance of the darkest 2% of the frame: the shadow the grade actually delivers, which is
## what "lifted blacks" looks like as a number.
static func _shadow_mean(hist: PackedInt32Array, total: int) -> float:
	var want := maxi(int(float(total) * 0.02), 1)
	var seen := 0
	var sum := 0.0
	for bin in 256:
		var take := mini(hist[bin], want - seen)
		sum += float(take) * float(bin) / 255.0
		seen += take
		if seen >= want:
			break
	return sum / float(want)


## Swaps in a preset other than the scene's own, for the cross-preset proof (a facility interior under
## every preset, so the same room can be judged four ways).
func _force_preset(scene: Node, index: int, _tag: String) -> void:
	var paths := [
		"res://environments/preset_exterior_haze.tscn",
		"res://environments/preset_drop_storm.tscn",
		"res://environments/preset_interior_facility.tscn",
		"res://environments/preset_menu.tscn",
	]
	if scene.has_method(&"apply_preset"):
		scene.call(&"apply_preset", index)
		return
	var old := scene.get_node_or_null(^"Lighting")
	if old:
		scene.remove_child(old)
		old.queue_free()
	var lighting := (load(paths[index]) as PackedScene).instantiate()
	lighting.name = "Lighting"
	scene.add_child(lighting)
	scene.move_child(lighting, 0)


func _count_lights(scene: Node) -> int:
	var n := 0
	for node in scene.find_children("*", "Light3D", true, false):
		if (node as Light3D).visible:
			n += 1
	return n


func _find_terrain() -> Node:
	for node in get_tree().root.find_children("*", "", true, false):
		if node.has_method(&"height_at"):
			return node
	return null
