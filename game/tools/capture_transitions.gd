## Renders the seams the probe flags, as a strip of frames per seam.
##
##   godot --path game --resolution 960x540 res://tools/capture_transitions.tscn -- \
##       out=/tmp/seams [json=/tmp/seams.json] [top=10] [view=three_quarter] [seams="sentinel:walk to air (contact)|..."]
##
## Needs a real window: EEVEE-style offscreen capture on the crew's GPU-less machine goes through
## software Vulkan, so this renders a few hundred frames at 960x540 rather than a reel.
##
## The frames are written to `<out>/<n>_<runner>_<label>/f%03d.png` and the probe's numbers for that
## seam are printed beside the folder, so the strip and the table row it justifies stay together.
extends Node

const VIEWS := {
	"three_quarter": [Vector3(2.6, 1.5, 3.0), Vector3(0.0, 1.0, 0.0)],
	"side": [Vector3(4.2, 1.15, 0.15), Vector3(0.0, 0.95, 0.0)],
	"front": [Vector3(0.1, 1.45, 4.2), Vector3(0.0, 1.0, 0.0)],
	"back": [Vector3(-0.1, 1.45, -4.2), Vector3(0.0, 1.0, 0.0)],
}

var opts := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var text := String(arg).trim_prefix("--")
		var kv := text.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Engine.max_fps = 30
	_stage()
	var seams := _seams()
	var out := String(opts.get("out", "/tmp/drop-seams"))
	DirAccess.make_dir_recursive_absolute(out)
	var index := 0
	for entry: Dictionary in seams:
		var runner := String(entry["runner"])
		var probe := TransitionProbe.new()
		probe.name = "Probe_" + runner
		add_child(probe)
		if not await probe.attach(_scene_for(runner)):
			continue
		var dir := "%s/%02d_%s_%s" % [out, index, runner, _slug(String(entry["label"]))]
		DirAccess.make_dir_recursive_absolute(dir)
		probe.capture_dir = dir
		var copy: Dictionary = entry.duplicate()
		copy["seam_gap"] = entry.get("seam_gap", {})
		var result: Dictionary = await probe.measure(copy)
		print("%02d %-10s %-32s worst %-9s %6.1f mm/frame @f%d  %s" % [
			index, runner, entry["label"], String(result["worst_joint"]),
			float(result["worst_delta"]) * 1000.0, int(result["worst_frame"]),
			"POP" if result["over_limit"] else "ok"])
		probe.shut()
		index += 1
	get_tree().quit(0)


## The seam list: either named on the command line, or the worst N out of a probe JSON.
func _seams() -> Array:
	var catalogue := {}
	for runner: String in AnimSeams.runners():
		for spec: Dictionary in AnimSeams.for_runner(runner):
			var entry: Dictionary = spec.duplicate()
			entry["runner"] = runner
			catalogue["%s:%s" % [runner, spec["label"]]] = entry
	var named := String(opts.get("seams", ""))
	if named == "":
		var path := String(opts.get("json", "/tmp/seams.json"))
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			push_error("capture_transitions: no --seams and no readable --json at %s" % path)
			return []
		var rows: Array = JSON.parse_string(file.get_as_text())
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["worst_delta_mm"]) > float(b["worst_delta_mm"]))
		var out: Array = []
		var want := int(opts.get("top", "10"))
		for row: Dictionary in rows:
			if out.size() >= want:
				break
			var key := "%s:%s" % [row["runner"], row["label"]]
			if not catalogue.has(key):
				continue
			# one row per runner and seam: a family that pops twice is one strip, not two
			if out.any(func(e: Dictionary) -> bool:
					return e["runner"] == row["runner"] and e["label"] == row["label"]):
				continue
			out.append(catalogue[key])
		return out
	var out: Array = []
	for key: String in named.split("|", false):
		if catalogue.has(key):
			out.append(catalogue[key])
		else:
			push_warning("capture_transitions: unknown seam %s" % key)
	return out


func _scene_for(runner: String) -> String:
	match runner:
		"sentinel": return "res://scenes/characters/sentinel.tscn"
		"neuromancer": return "res://scenes/characters/neuromancer.tscn"
		"killshot": return "res://scenes/characters/killshot.tscn"
	return "res://scenes/enemies/scout.tscn"


func _slug(text: String) -> String:
	var out := text.to_lower()
	for ch: String in [" ", "(", ")", "->", "/", ":", ","]:
		out = out.replace(ch, "-")
	while "--" in out:
		out = out.replace("--", "-")
	return out.strip_edges()


## A neutral studio: one floor, one key, one rim, and an environment that is not black, so a strip
## reads the silhouette and the shadow under the boot.
func _stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.1, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.46, 0.52)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-52.0), deg_to_rad(38.0), 0.0)
	key.light_energy = 1.6
	key.shadow_enabled = true
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(deg_to_rad(-18.0), deg_to_rad(214.0), 0.0)
	rim.light_energy = 0.9
	rim.light_color = Color(0.62, 0.78, 1.0)
	add_child(rim)
	var floor_mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(18.0, 0.5, 18.0)
	floor_mesh.mesh = box
	floor_mesh.position = Vector3(0.0, -0.25, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.25, 0.26)
	mat.roughness = 0.82
	floor_mesh.material_override = mat
	add_child(floor_mesh)
	# a 10 cm grid, so a foot that pops is measurable by eye as well as by the probe
	var grid := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(18.0, 18.0)
	grid.mesh = plane
	grid.position = Vector3(0.0, 0.002, 0.0)
	var grid_mat := StandardMaterial3D.new()
	grid_mat.albedo_color = Color(0.32, 0.33, 0.34)
	grid_mat.albedo_texture = _grid_texture()
	grid_mat.uv1_scale = Vector3(18.0, 18.0, 1.0)
	grid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid.material_override = grid_mat
	add_child(grid)
	var cam := Camera3D.new()
	var view: Array = VIEWS.get(String(opts.get("view", "three_quarter")), VIEWS["three_quarter"])
	cam.position = view[0]
	cam.fov = 48.0
	add_child(cam)
	cam.look_at(view[1], Vector3.UP)
	cam.current = true


func _grid_texture() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in 64:
		img.set_pixel(i, 0, Color(1, 1, 1, 0.55))
		img.set_pixel(0, i, Color(1, 1, 1, 0.55))
	return ImageTexture.create_from_image(img)
