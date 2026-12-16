## Emissive and light audit: every emissive material and every light in the project, with the class
## it falls in and the cap it has to meet. Run it to see the table; `tests/lighting_smoke.gd` runs the
## same scan and fails on a value over its cap.
##
##   tools/run_tool.sh audit_lighting            # table + verdicts
##
## The rule the caps enforce (style guide §3.5): nothing in the frame may clip to white except the
## sky's own sun disc, so a practical has to bloom with its colour still in it. AgX holds a saturated
## hue at about 2.0 emission energy before it thins to white, and the glow threshold sits above 1.0 so
## only emissives glow at all. Hence: emission 2.2 for a lit surface, 3.0 for a small signal element,
## 6.0 for a light's energy.
##
## That ceiling is about what a player is looking at *for a while*: it is what keeps a dark room dark
## and readable. A muzzle flash is not that kind of light. It is on for one or two frames, it is
## supposed to be the brightest thing in the frame, and held to 6.0 it would have to be as dim as a
## practical -- which is the one thing a flash must not be. So a row is in one of two classes, and the
## class decides which ceiling it answers to:
##
##  steady     the light or emissive persists: architecture, strips, screens, lamp cores, ambient
##             glows, and any effect light that is not declared as a pulse. Steady is the default and
##             is decided by the asset itself -- no stated lifetime means no lifetime, which is the
##             point: a glow authored on and left on is a lamp however it is spelled.
##  transient  the light is part of a one-shot effect and the asset declares the frame count it is
##             pulsed down over (VFXTiming: 1 frame for an impact, 2 for a muzzle flash or a blade
##             clash, 10 for a blast's light, 7 for a spark prop's arc). `light_frames`,
##             `flash_frames` and `glow_duration` on the scene root are the declaration.
##
## A transient is held to TRANSIENT_CAP instead, which is higher because the eye integrates two
## frames instead of staring at them. What a transient may not do is measured rather than asserted:
## `tools/vfx_frame_audit.gd` renders every effect in a dark room, a lit room and a night exterior and
## fails it if any frame clips white or floods the room's shadows. The static cap below is the number
## that came out of that rig (see the derivation in style guide §3.5).
class_name AuditLighting
extends RefCounted

## Cap per kind of emissive, in `emission_energy_multiplier` units. Surfaces are what a wall or a strip
## is made of; signals are the small saturated elements (lamp cores, hazard strobes, deck screens).
const SURFACE_CAP := 2.2
const SIGNAL_CAP := 3.0
## A light's `light_energy`, when the light persists. Above this a single practical lights a room like
## a studio softbox, which is exactly how the facility interiors used to blow out.
const LIGHT_CAP := 6.0
## The sun/moon may be brighter: it is one light over a whole level and the key is what makes shadows.
const KEY_CAP := 4.0
## A light or emissive inside a one-shot effect may be this strong, provided the effect declares a
## lifetime at or under TRANSIENT_MAX_FRAMES and the rendered frame audit passes. Measured, not
## chosen: the rig in `tools/vfx_frame_audit.gd` sweeps a pulse's energy in the three proof rooms and
## takes the last energy at which no frame clips white, reaches peak, or lifts the frame's darkest 2%
## above the guide's floor. The working is in style guide §3.5 and `renders/CAPY-58/transient/`.
const TRANSIENT_CAP := 28.0
## At or under this many reference frames of light (60 fps), a light is a transient. A muzzle flash is
## 2 frames, a blade clash 2, an impact 1.5, a blast's light 10, a spark prop's arc 7. Past this it is
## a room light with an effect around it, and LIGHT_CAP applies.
const TRANSIENT_MAX_FRAMES := 16
## Frames per second the declared lifetimes are counted at: everything in `scripts/vfx/vfx_timing.gd`
## is stated in reference frames, and `glow_duration` is stated in seconds.
const REFERENCE_FPS := 60.0
## The properties an effect uses to declare how long its light lives. Read off the scene root.
const LIFETIME_FIELDS := ["light_frames", "flash_frames", "glow_duration"]
## Emissive helpers take the energy as an argument (`_glow(colour, energy)`, `emissive(colour, n)`), so a
## grep for assignments cannot see them. Any call to one of these with a literal above the signal cap is
## reported; the pattern is deliberately narrow so it does not fire on ordinary calls.
const HELPER_CALLS := ["_glow(", "_emissive(", "make_glow(", "glow_material(", "_signal("]

const SOURCE_DIRS := ["res://scenes", "res://levels", "res://scripts", "res://environments"]


func run() -> int:
	var rows := scan()
	for row in rows:
		print("%-58s %-8s %-9s %6.2f  cap %4.1f  %s" % [row["where"], row["kind"],
			row["class"], row["value"], row["cap"],
			"ok" if row["value"] <= row["cap"] else "OVER"])
	var bad := over_cap(rows)
	print("emissives: %d rows (%d steady, %d transient), %d over cap" % [rows.size(),
		_count_class(rows, "steady"), _count_class(rows, "transient"), bad.size()])
	return bad.size()


static func _count_class(rows: Array, name: String) -> int:
	var total := 0
	for row in rows:
		if row["class"] == name:
			total += 1
	return total


## Every emissive and light in scene resources, plus the emissives the scripts set in code.
static func scan() -> Array:
	var rows: Array = []
	for dir in SOURCE_DIRS:
		_scan_dir(dir, rows)
	for path in ["res://assets/environment/facility/facility_kit.glb"]:
		rows.append_array(_glb_rows(path))
	return rows


static func over_cap(rows: Array) -> Array:
	var bad: Array = []
	for row in rows:
		if row["value"] > row["cap"]:
			bad.append(row)
	return bad


static func _scan_dir(dir_path: String, rows: Array) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var path := dir_path.path_join(name)
		if dir.current_is_dir():
			if not name.begins_with("."):
				_scan_dir(path, rows)
		elif name.ends_with(".tscn") or name.ends_with(".tres"):
			_scan_resource(path, rows)
		elif name.ends_with(".gd"):
			_scan_script(path, rows)
		name = dir.get_next()
	dir.list_dir_end()


## Scene and resource files: emission energies and light energies as authored, with the class the
## file declares for itself.
static func _scan_resource(path: String, rows: Array) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return
	var declared := _declared_frames(text)
	var transient := declared > 0.0 and declared <= TRANSIENT_MAX_FRAMES
	var kind := "surface"
	for line in text.split("\n"):
		var stripped := line.strip_edges()
		if stripped.begins_with("resource_name"):
			# `gb_signal_*` materials are the small saturated elements; `gb_*` are surfaces.
			kind = "signal" if "signal" in stripped else "surface"
		if stripped.begins_with("light_energy = "):
			rows.append(_energy_row(path, false, float(stripped.get_slice("=", 1)), transient,
				kind))
		if stripped.begins_with("emission_energy_multiplier = ") or stripped.begins_with(
				"emission_energy = "):
			var energy := float(stripped.get_slice("=", 1))
			if transient:
				rows.append(_row(path, "emission", energy, TRANSIENT_CAP, kind, "transient"))
			else:
				rows.append(_row(path, "emission", energy,
					SIGNAL_CAP if kind == "signal" else SURFACE_CAP, kind))


## Scripts: the same two assignments, read out of the code where the value is a literal, plus the
## emissive helpers, whose energy arrives as an argument.
static func _scan_script(path: String, rows: Array) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return
	# The file's own declared lifetime, read once: a transient light declared in code is classed the
	# same way as one declared in a scene.
	var transient := _declared_frames(text) <= TRANSIENT_MAX_FRAMES and _declared_frames(text) > 0.0
	for line in text.split("\n"):
		var stripped := line.strip_edges()
		if stripped.begins_with("##") or stripped.begins_with("#"):
			continue
		_scan_assignment(path, stripped, rows, transient)
		_scan_helper_call(path, stripped, rows)


static func _scan_assignment(path: String, stripped: String, rows: Array,
		transient: bool) -> void:
	for key in ["emission_energy_multiplier = ", "light_energy = "]:
		var at := stripped.find(key)
		if at < 0:
			continue
		# The value can be a literal, or a literal inside a ternary/expression: read the first number
		# that appears after the assignment so `= (4.0 if x else 1.3)` is not missed.
		var number := _first_number(stripped.substr(at + key.length()))
		if number <= 0.0:
			continue
		rows.append(_energy_row(path, key.begins_with("emission"), number, transient, "code"))


static func _scan_helper_call(path: String, stripped: String, rows: Array) -> void:
	for helper in HELPER_CALLS:
		var at := stripped.find(helper)
		if at < 0:
			continue
		# The energy is the last numeric argument of the call.
		var last := 0.0
		for piece in stripped.substr(at + helper.length()).replace(")", ",").split(",", false):
			var candidate := _first_number(piece)
			if candidate > 0.0:
				last = candidate
		if last > 0.0:
			rows.append(_row(path, "signal", last, SIGNAL_CAP, "helper"))
		return


## The facility kit's own materials are baked into the GLB, so they are read out of its JSON chunk
## instead of being loaded: a glTF material carries `emissiveFactor` and, through the
## KHR_materials_emissive_strength extension, the multiplier Godot imports as the emission energy.
static func _glb_rows(path: String) -> Array:
	var rows: Array = []
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.size() < 20:
		return rows
	var length: int = bytes.decode_u32(12)
	var json: String = bytes.slice(20, 20 + length).get_string_from_utf8()
	var parsed = JSON.parse_string(json)
	if not (parsed is Dictionary):
		return rows
	var materials: Array = (parsed as Dictionary).get("materials", [])
	for mat in materials:
		var factor: Array = mat.get("emissiveFactor", [])
		var strength := 1.0
		var extensions: Dictionary = mat.get("extensions", {})
		if extensions.has("KHR_materials_emissive_strength"):
			strength = float(extensions["KHR_materials_emissive_strength"].get("emissiveStrength", 1.0))
		var luma := 0.0
		if factor.size() == 3:
			luma = 0.2126 * float(factor[0]) + 0.7152 * float(factor[1]) + 0.0722 * float(factor[2])
		var name := String(mat.get("name", "material"))
		if luma > 0.0:
			rows.append(_row("%s/%s" % [path.get_file(), name], "emission",
				InteriorMaterials.effective_emission(strength), SURFACE_CAP, "interior"))
		var base: Array = mat.get("pbrMetallicRoughness", {}).get("baseColorFactor", [1, 1, 1, 1])
		if base.size() >= 3:
			# The kit's paint as an interior uses it (InteriorMaterials darkens it at assembly).
			var base_luma: float = InteriorMaterials.effective_albedo(
					Color(float(base[0]), float(base[1]), float(base[2])))
			rows.append(_row("%s/%s" % [path.get_file(), name], "albedo", base_luma, 0.62, "interior"))
	return rows


## The first numeric literal in a fragment of GDScript, or 0 when there is none.
static func _first_number(text: String) -> float:
	var digits := "0123456789"
	var start := -1
	for i in text.length():
		var c := text[i]
		if c in digits or (c == "." and start < 0):
			if start < 0:
				start = i
		elif start >= 0:
			break
	if start < 0:
		return 0.0
	return text.substr(start).to_float()


static func _row(where: String, kind: String, value: float, cap: float, note: String,
		family := "steady") -> Dictionary:
	return {"where": where, "kind": kind, "class": family, "value": value, "cap": cap, "note": note}


## An energy row (a light's `light_energy`, a material's emission multiplier) in the class its own
## asset declares. A transient one answers to the rendered frame audit (`tools/vfx_frame_audit.gd`)
## as well as to the cap; a steady one only has to survive a look.
static func _energy_row(where: String, emission: bool, value: float, transient: bool,
		note: String) -> Dictionary:
	if transient:
		return _row(where, "emission" if emission else "light", value, TRANSIENT_CAP, note,
			"transient")
	return _row(where, "emission" if emission else "light", value,
		SIGNAL_CAP if emission else LIGHT_CAP, note)


## The lit lifetime a scene or script declares for itself, in reference frames: the largest of
## `light_frames`, `flash_frames` and `glow_duration` (seconds). 0 when it declares nothing, which
## means the light persists. A scene writes `light_frames = 2.0`; code writes
## `var light_frames := 2.0` or `const GLOW_DURATION := 0.06`. Same three names either way.
static func _declared_frames(text: String) -> float:
	var frames := 0.0
	for line in text.split("\n"):
		var stripped := line.strip_edges()
		if stripped.begins_with("#"):
			continue
		for field in LIFETIME_FIELDS:
			# Scenes spell the property in lower case, code spells the constant in upper case.
			var at := stripped.to_lower().find(field)
			if at < 0:
				continue
			# A longer identifier that merely starts with the field (`light_frames_left`) is not a
			# declaration, and neither is a call that happens to pass one.
			if at > 0:
				var before := stripped[at - 1]
				if before != "_" and before != " " and before != "\t":
					continue
			var rest := stripped.substr(at + field.length()).strip_edges()
			if not (rest.begins_with("=") or rest.begins_with(":=")):
				continue
			var value := _first_number(rest)
			if field == "glow_duration":
				value *= REFERENCE_FPS
			frames = maxf(frames, value)
	return frames
