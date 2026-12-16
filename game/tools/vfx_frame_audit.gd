## The rendered half of the emissive audit: what a transient effect actually does to a frame.
##
## `tools/audit_lighting.gd` reads the numbers an effect was authored with. This reads pixels. Every
## effect is played at the reference 60 fps in three rooms -- a dark room, the same room lit, and a
## night exterior -- and **every frame of every shot** is measured with `FrameStats`, the same reader
## the lighting proof and the landing guard use.
##
## The gate is the style guide's own white-clipping rule (§3.5), applied to every frame of the effect
## instead of to one still:
##
##  1. **White clipping.** No frame may have more than `WHITE_LIMIT` (0.05%) of its pixels clipped to
##     white. A flash may be the brightest thing in the frame; it may not blow the frame out.
##  2. **Peak.** No frame may reach 1.0: the brightest 0.05% of pixels stay under 0.99, so the frame
##     keeps a gradient at the top instead of a flat white cap.
##
## Every row also prints two numbers that are **not** gates, because an explosion is supposed to be
## bright: how far the frame's mean rose above the room's band and for how many frames (`/9 over
## band`), and how much the darkest 2% of the frame was lifted. Those two are what the transient
## ceiling in §3.5 was measured from -- sweep `energy=` until the shadow floor breaks, and that
## energy is the cap. They are printed so the derivation can be re-run, not to fail a fireball.
##
## Run:
##   godot --path game --resolution 320x180 --fixed-fps 60 res://tools/vfx_frame_audit.tscn -- \
##       [room=dark|lit|night|all] [effect=name|all] [energy=F] [frames=N] [out=<dir>] [pics=1]
##
## With no arguments it walks every effect in every room and exits non-zero if any frame breaks a
## rule. `energy=` re-authors the effect's light before it plays, which is how the transient ceiling
## in the style guide was calibrated: sweep it, and read where the first frame goes over.
extends Node3D

const INTERIOR := preload("res://environments/preset_interior_facility.tscn")
const STORM := preload("res://environments/preset_drop_storm.tscn")

const EYE := Vector3(0.0, 1.5, 3.4)
const SUBJECT := Vector3(0.0, 1.5, -1.2)
const WALL_Z := -4.0
## A patch of wall beside the effect, clear of its cards: the light's own reach.
const WALL_PATCH := Rect2(0.64, 0.44, 0.18, 0.24)

## Fraction of the frame allowed to be clipped to white, in any frame (style guide §3.5).
const WHITE_LIMIT := 0.0005
## Mean luminance of the darkest 2% a frame must stay under, flash or not: the guide's interior and
## night floor. Measured on the frame's own histogram, so it tests the shadows the flash left alive.
const SHADOW_FLOOR := 0.030
## Top of the mean-luminance band, and the peak ceiling: the frame's brightest pixels must not reach
## white (style guide §3.5). `BAND_TOP` is a diagnostic, not a gate; `PEAK_LIMIT` is a gate.
const BAND_TOP := 0.22
const PEAK_LIMIT := 0.99

## name, scene, the exported peak the light is armed from, and how many frames to sample.
const EFFECTS: Array[Dictionary] = [
	{"name": "muzzle_rifle", "scene": "res://scenes/vfx/muzzle_flash_rifle.tscn",
		"peak": "light_energy", "frames": 8},
	{"name": "muzzle_pistol", "scene": "res://scenes/vfx/muzzle_flash_pistol.tscn",
		"peak": "light_energy", "frames": 8},
	{"name": "clash", "scene": "res://scenes/vfx/parry_sparks.tscn", "peak": "light_energy",
		"frames": 10},
	{"name": "blast", "scene": "res://scenes/vfx/explosion.tscn", "peak": "flash_energy",
		"frames": 20},
	{"name": "impact_metal", "scene": "res://scenes/vfx/impact_metal.tscn",
		"peak": "light_energy", "frames": 8},
	{"name": "impact_concrete", "scene": "res://scenes/vfx/impact_concrete.tscn",
		"peak": "light_energy", "frames": 8},
	{"name": "impact_armor", "scene": "res://scenes/vfx/impact_armor.tscn",
		"peak": "light_energy", "frames": 8},
	{"name": "impact_glass", "scene": "res://scenes/vfx/impact_glass.tscn",
		"peak": "light_energy", "frames": 8},
	{"name": "impact_flesh", "scene": "res://scenes/vfx/impact_flesh.tscn",
		"peak": "light_energy", "frames": 8},
	{"name": "heavy_hit", "scene": "res://scenes/vfx/heavy_hit.tscn", "peak": "light_energy",
		"frames": 8},
	{"name": "ground_slam", "scene": "res://scenes/vfx/ground_slam.tscn", "peak": "light_energy",
		"frames": 8},
	{"name": "tendril_discharge", "scene": "res://scenes/vfx/tendril_discharge.tscn",
		"peak": "light_energy", "frames": 10},
	{"name": "tracer_rifle", "scene": "res://scenes/vfx/tracer_rifle.tscn", "peak": "", "frames": 6},
	{"name": "spark_conduit", "scene": "res://scenes/vfx/spark_conduit.tscn", "peak": "",
		"frames": 12},
	{"name": "spark_transformer", "scene": "res://scenes/vfx/spark_transformer.tscn", "peak": "",
		"frames": 12},
]

const ROOMS := ["dark", "lit", "night"]

var opts := {}
var rows: Array[Dictionary] = []
var _room: Node3D
var _camera: Camera3D
var _shots: Array[Node] = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var only_room: String = String(opts.get("room", "all"))
	var only_effect: String = String(opts.get("effect", "all"))
	var out := String(opts.get("out", "/tmp/vfx-clip"))
	DirAccess.make_dir_recursive_absolute(out)
	var failures := 0
	for room in ROOMS:
		if only_room != "all" and only_room != room:
			continue
		_build_room(room)
		# Two frames for the room's own lights and fog to land before anything is measured.
		await get_tree().process_frame
		await get_tree().process_frame
		for effect in EFFECTS:
			if only_effect != "all" and only_effect != String(effect["name"]):
				continue
			var row := await _shoot(effect, room, out)
			rows.append(row)
			if not row["pass"]:
				failures += 1
		_free_room()
	print("VFX FRAME AUDIT: %d shots, %d over" % [rows.size(), failures])
	get_tree().quit(1 if failures > 0 else 0)


# --- Rooms ------------------------------------------------------------------------------------

## Three rooms, because a transient's risk changes with what is already in the frame: in a dark room
## it is the only thing the grade has to hold; in a lit room it has to compete; outdoors it lands on
## a night exterior, where the guide's band is at its tightest.
func _build_room(kind: String) -> void:
	_room = Node3D.new()
	_room.name = "Room"
	add_child(_room)
	var preset := (STORM if kind == "night" else INTERIOR).instantiate()
	_room.add_child(preset)
	if kind == "dark":
		# The same room with its practicals switched off: the only light in the shot is the effect.
		for light in preset.find_children("*", "Light3D", true, false):
			(light as Light3D).visible = false
		var fill := OmniLight3D.new()
		fill.position = Vector3(0.0, 3.0, 3.0)
		fill.light_energy = 0.55
		fill.omni_range = 11.0
		fill.light_color = Color("#41525C")
		_room.add_child(fill)
	# Outdoors the surfaces are the dark ones the island is built from, so the room is a night
	# exterior and not a white box with a moon on it.
	var night := kind == "night"
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(60, 60) if night else Vector2(16, 14)
	_mesh(floor_mesh, Color("#3B3F37") if night else Color("#6B7177"), Vector3(0, 0, 0))
	var wall := BoxMesh.new()
	wall.size = Vector3(10, 4.4, 0.2)
	_mesh(wall, Color("#34383D") if night else Color("#D9DCD6"), Vector3(0, 2.2, WALL_Z))
	_camera = Camera3D.new()
	_camera.position = EYE
	_camera.fov = 50.0
	_room.add_child(_camera)
	# Outdoors the camera tilts up a little, so the night sky is in the frame the way it is in play.
	_camera.look_at(Vector3(0.0, 2.9, WALL_Z) if kind == "night" else SUBJECT)
	_camera.make_current()


func _free_room() -> void:
	for node in _shots:
		if is_instance_valid(node):
			node.queue_free()
	_shots.clear()
	if is_instance_valid(_room):
		_room.queue_free()
	_room = null


func _mesh(mesh: Mesh, colour: Color, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.7
	mi.material_override = mat
	mi.position = at
	_room.add_child(mi)


# --- Shots ------------------------------------------------------------------------------------

func _shoot(spec: Dictionary, room: String, out: String) -> Dictionary:
	for node in _shots:
		if is_instance_valid(node):
			node.queue_free()
	_shots.clear()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var base_image := get_viewport().get_texture().get_image()
	var base := FrameStats.measure(base_image)
	var base_wall := _patch(base_image)
	var frames := int(opts.get("frames", str(spec["frames"])))
	var scene := load(String(spec["scene"])) as PackedScene
	var fx := scene.instantiate() as Node3D
	var peak := String(spec["peak"])
	if peak != "" and opts.has("energy"):
		fx.set(peak, float(opts["energy"]))
	fx.transform = Transform3D(_basis_with_y(Vector3.BACK), SUBJECT)
	_room.add_child(fx)
	_shots.append(fx)
	# How long the effect says its light lives: the audit trusts the asset's own declaration, the
	# same number `audit_lighting` reads to put the row in a class.
	var lit_frames := _declared_frames(fx)
	var peak_mean := 0.0
	var peak_mean_frame := -1
	var peak_value := 0.0
	var over_band := 0
	var peak_clip := 0.0
	var peak_clip_frame := -1
	var peak_wall := 0.0
	var worst_shadow := 0.0
	var worst_shadow_frame := -1
	for frame in frames:
		# Fire on the frame boundary, so the frame drawn next is the effect's first: the light is at
		# its authored peak on that draw, and a capture taken one frame later misses the brightest
		# frame of the effect entirely.
		await get_tree().process_frame
		if frame == 0 and fx.has_method("play"):
			fx.call("play")
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var stats := FrameStats.measure(image)
		peak_wall = maxf(peak_wall, _patch(image))
		if float(stats["shadow_floor"]) > worst_shadow:
			worst_shadow = float(stats["shadow_floor"])
			worst_shadow_frame = frame
		if float(stats["mean"]) > peak_mean:
			peak_mean = float(stats["mean"])
			peak_mean_frame = frame
		if float(stats["clipped"]) > peak_clip:
			peak_clip = float(stats["clipped"])
			peak_clip_frame = frame
		peak_value = maxf(peak_value, float(stats["peak"]))
		if float(stats["mean"]) > maxf(BAND_TOP, float(base["mean"])):
			over_band += 1
		if opts.has("pics"):
			image.save_png("%s/%s_%s_f%02d.png" % [out, room, String(spec["name"]), frame])
	# The band and the shadow floor the effect has to stay inside are the room's own, never tighter
	# than what the room measured before the effect fired: this blames the effect, not the lighting.
	var band := maxf(BAND_TOP, float(base["mean"]))
	var shade := maxf(SHADOW_FLOOR, float(base["shadow_floor"]))
	var clip_bad := peak_clip > WHITE_LIMIT
	var peak_bad := peak_value > PEAK_LIMIT
	var row := {
		"effect": String(spec["name"]), "room": room, "lit_frames": lit_frames,
		"base_mean": float(base["mean"]), "peak_mean": peak_mean, "mean_frame": peak_mean_frame,
		"peak_clip": peak_clip, "clip_frame": peak_clip_frame,
		"base_wall": base_wall, "peak_wall": peak_wall, "band": band,
		"shadow": worst_shadow, "shadow_frame": worst_shadow_frame, "shadow_cap": shade,
		"peak": peak_value, "over_band_frames": over_band,
		"pass": not (clip_bad or peak_bad),
	}
	var verdict := "ok"
	for pair in [["CLIP", clip_bad], ["PEAK", peak_bad]]:
		if pair[1]:
			verdict = verdict + "+" + pair[0] if verdict != "ok" else String(pair[0])
	print("%-18s %-5s mean %.3f -> %.3f (%d/%d over band)  peak %.3f  white %.4f%%  shadow %.3f/%.3f  wall x%.1f  %s" % [
		row["effect"], room, row["base_mean"], peak_mean, over_band, frames, peak_value,
		peak_clip * 100.0, worst_shadow, shade, peak_wall / maxf(base_wall, 0.0001), verdict])
	return row


## The lit lifetime the asset declares, in reference frames: `light_frames` when the effect pumps a
## light down a count, `flash_frames` for the card it stages, 0 for an effect that carries no light.
static func _declared_frames(fx: Node) -> float:
	var best := 0.0
	for field in ["light_frames", "flash_frames", "glow_duration"]:
		if not (field in fx):
			continue
		var value := float(fx.get(field))
		if field == "glow_duration":
			value *= VFXTiming.REFERENCE_FPS
		best = maxf(best, value)
	return best


## Mean luminance of a patch of the wall beside the effect: the light's reach, as a number.
func _patch(image: Image) -> float:
	var w := image.get_width()
	var h := image.get_height()
	var x0 := int(WALL_PATCH.position.x * w)
	var x1 := int((WALL_PATCH.position.x + WALL_PATCH.size.x) * w)
	var y0 := int(WALL_PATCH.position.y * h)
	var y1 := int((WALL_PATCH.position.y + WALL_PATCH.size.y) * h)
	var total := 0.0
	var count := 0
	for y in range(y0, mini(y1, h)):
		for x in range(x0, mini(x1, w)):
			var c := image.get_pixel(x, y)
			total += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			count += 1
	return total / maxf(float(count), 1.0)


## The spawner's own convention: +Y along `axis`, the way every card and light in an effect is built.
static func _basis_with_y(axis: Vector3) -> Basis:
	var y := axis.normalized() if axis.length_squared() > 0.0001 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)
