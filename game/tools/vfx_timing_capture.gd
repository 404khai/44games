## Frame-count verification: plays one effect at a fixed 60 fps in a controlled room and measures
## what actually reached the screen, frame by frame.
##
## The point is to stop timing claims from being opinions. For each frame this records
##  - the mean luminance of the whole frame (is the effect on screen at all?),
##  - the luminance of a patch of the wall BEHIND the effect (did the light pulse actually light the
##    environment, and for how many frames?),
##  - the count of near-white pixels (the saturated core: two frames for a flash, one for a hit).
##
## Run:
##   godot --path game --resolution 480x270 --fixed-fps 60 res://tools/vfx_timing_capture.tscn \
##         -- effect=muzzle_rifle frames=90 out=/tmp/vfx-timing
## Effects: muzzle_rifle, muzzle_pistol, impact_metal, impact_concrete, impact_glass, impact_flesh,
##          clash, blast, tracer, dust, slam, splash, sword.
extends Node3D

const PRESET := preload("res://environments/preset_interior_facility.tscn")

## Distance from the camera to the effect, and the wall the light has to reach.
const EYE := Vector3(0.0, 1.5, 3.4)
const SUBJECT := Vector3(0.0, 1.5, -1.2)
const WALL_Z := -4.0
## A patch of wall beside the effect, clear of the flash card and its corona: if this brightens, the
## light pulse actually reached the environment. Overridable with patch=x,y,w,h (fractions).
var wall_patch := Rect2(0.64, 0.44, 0.18, 0.24)
## Everything outside the middle of the frame: the floor and wall the effect's light has to reach.
const CORE_BOX := Rect2(0.40, 0.36, 0.20, 0.30)

var opts := {}
var spawner: VFXSpawner
var camera: Camera3D
var _shot_done := false
var _rows: Array[String] = []
var _image_size := Vector2i(480, 270)


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if opts.has("patch"):
		var parts := String(opts["patch"]).split_floats(",")
		if parts.size() == 4:
			wall_patch = Rect2(parts[0], parts[1], parts[2], parts[3])
	_build_room()
	await get_tree().process_frame
	await get_tree().process_frame
	_fire()
	await _record()


func _build_room() -> void:
	var preset := PRESET.instantiate()
	add_child(preset)
	# A dark room: the preset's practicals are switched off so the only light in the shot is what the
	# effect itself throws. One very dim fill keeps the geometry readable.
	for light in preset.find_children("*", "Light3D", true, false):
		(light as Light3D).visible = false
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 3.0, 3.0)
	fill.light_energy = 0.55
	fill.omni_range = 11.0
	fill.light_color = Color("#41525C")
	add_child(fill)
	camera = Camera3D.new()
	camera.position = EYE
	camera.fov = 50.0
	add_child(camera)
	camera.look_at(SUBJECT)
	camera.make_current()
	# Floor and the wall the light pulse is measured against.
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(16, 14)
	_mesh(floor_mesh, Color("#6B7177"), Vector3(0, 0, 0))
	var wall := BoxMesh.new()
	wall.size = Vector3(10, 4.4, 0.2)
	_mesh(wall, Color("#D9DCD6"), Vector3(0, 2.2, WALL_Z))
	spawner = VFXSpawner.new()
	spawner.name = "VFXSpawner"
	add_child(spawner)
	spawner.set_camera(camera)


func _mesh(mesh: Mesh, colour: Color, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.7
	mi.material_override = mat
	mi.position = at
	add_child(mi)


func _fire() -> void:
	var effect: String = String(opts.get("effect", "muzzle_rifle"))
	match effect:
		"muzzle_rifle":
			spawner.spawn_muzzle_flash(VFX.Weapon.RIFLE, SUBJECT, Vector3.BACK)
		"muzzle_pistol":
			spawner.spawn_muzzle_flash(VFX.Weapon.PISTOL, SUBJECT, Vector3.BACK)
		"impact_metal", "impact_concrete", "impact_glass", "impact_flesh", "impact_dirt":
			var surface := {
				"impact_metal": VFX.Surface.METAL,
				"impact_concrete": VFX.Surface.CONCRETE,
				"impact_glass": VFX.Surface.GLASS,
				"impact_flesh": VFX.Surface.FLESH,
				"impact_dirt": VFX.Surface.DIRT,
			}[effect] as VFX.Surface
			spawner.spawn_impact(surface, SUBJECT, Vector3.BACK, Vector3.FORWARD)
		"clash":
			spawner.spawn_parry(SUBJECT, Vector3.BACK, Vector3.FORWARD)
		"blast":
			spawner.spawn_explosion(SUBJECT)
		"tracer":
			spawner.spawn_tracer(SUBJECT + Vector3(0, 0, 1.2), SUBJECT + Vector3(0, 0, -2.6),
					VFX.Weapon.RIFLE)
		"dust":
			spawner.spawn_dust(SUBJECT, Vector3.BACK, 0.7)
		"slam":
			spawner.spawn_ground_slam(SUBJECT)
		"splash":
			spawner.spawn_water_splash(SUBJECT, Vector3.BACK)
		_:
			push_error("vfx_timing_capture: unknown effect %s" % effect)


func _record() -> void:
	var frames := int(opts.get("frames", "90"))
	var out: String = String(opts.get("out", "/tmp/vfx-timing"))
	DirAccess.make_dir_recursive_absolute(out)
	var tallies: Array[Dictionary] = []
	for frame in frames:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if frame == 0:
			_image_size = image.get_size()
		var stats := _measure(image)
		stats["frame"] = frame
		tallies.append(stats)
		if opts.has("pics"):
			image.save_png("%s/f%03d.png" % [out, frame])
	_report(tallies, out)
	get_tree().quit(0)


## Mean luminance of the frame, the wall patch behind the effect, and the count of saturated pixels.
func _measure(image: Image) -> Dictionary:
	var total := 0.0
	var count := 0
	var saturated := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var c := image.get_pixel(x, y)
			var l := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			total += l
			count += 1
			if c.r > 0.82 and c.g > 0.78 and c.b > 0.68:
				saturated += 1
	var patch := _patch_mean(image, wall_patch)
	var env := _outside_mean(image, CORE_BOX)
	return {"mean": total / maxf(float(count), 1.0), "wall": patch, "hot": saturated,
			"env": env}


## Mean luminance outside the middle of the frame, where the effect's own cards are not drawn.
func _outside_mean(image: Image, core: Rect2) -> float:
	var x0 := int(core.position.x * image.get_width())
	var x1 := int((core.position.x + core.size.x) * image.get_width())
	var y0 := int(core.position.y * image.get_height())
	var y1 := int((core.position.y + core.size.y) * image.get_height())
	var total := 0.0
	var count := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			if x >= x0 and x <= x1 and y >= y0 and y <= y1:
				continue
			var c := image.get_pixel(x, y)
			total += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			count += 1
	return total / maxf(float(count), 1.0)


func _patch_mean(image: Image, rect: Rect2) -> float:
	var w := image.get_width()
	var h := image.get_height()
	var x0 := int(rect.position.x * w)
	var x1 := int((rect.position.x + rect.size.x) * w)
	var y0 := int(rect.position.y * h)
	var y1 := int((rect.position.y + rect.size.y) * h)
	var total := 0.0
	var count := 0
	for y in range(y0, mini(y1, h)):
		for x in range(x0, mini(x1, w)):
			var c := image.get_pixel(x, y)
			total += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			count += 1
	return total / maxf(float(count), 1.0)


func _report(rows: Array[Dictionary], out: String) -> void:
	# The resting value is the last frame, by which point every light has been out for a while.
	var base_wall: float = rows[rows.size() - 1]["wall"]
	var peak_hot := 0
	var wall_frames := 0
	var lit_frames := 0
	var lines: Array[String] = []
	for row in rows:
		var hot: int = row["hot"]
		peak_hot = maxi(peak_hot, hot)
		# A frame counts as lit if the wall is meaningfully above its resting value.
		var lit: bool = row["wall"] > base_wall * 1.12
		if lit:
			lit_frames += 1
		if row["wall"] > base_wall * 1.4:
			wall_frames += 1
		lines.append("  f%03d  mean %.4f  wall %.4f%s  env %.4f  hot %d" % [
			row["frame"], row["mean"], row["wall"], "  LIT" if lit else "", row["env"], hot])
	var summary := "VFX TIMING %s: lit frames %d, strong wall frames %d, peak hot pixels %d, base wall %.4f" % [
		String(opts.get("effect", "?")), lit_frames, wall_frames, peak_hot, base_wall]
	print(summary)
	if opts.has("verbose"):
		for line in lines:
			print(line)
	var file := FileAccess.open("%s/timing.txt" % out, FileAccess.WRITE)
	if file:
		file.store_line(summary)
		for line in lines:
			file.store_line(line)
		file.close()
