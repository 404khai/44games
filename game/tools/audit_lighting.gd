## Emissive and light audit: every emissive material and every light in the project, with the cap it
## has to meet. Run it to see the table; `tests/lighting_smoke.gd` runs the same scan and fails on a
## value over its cap.
##
##   tools/run_tool.sh audit_lighting            # table + verdicts
##
## The rule the caps enforce (style guide §3.5): nothing in the frame may clip to white except the
## sky's own sun disc, so a practical has to bloom with its colour still in it. AgX holds a saturated
## hue at about 2.0 emission energy before it thins to white, and the glow threshold sits above 1.0 so
## only emissives glow at all. Hence: emission 2.2 for a lit surface, 3.0 for a small signal element,
## 6.0 for a light's energy. Anything above is a bug, not a taste call.
class_name AuditLighting
extends RefCounted

## Cap per kind of emissive, in `emission_energy_multiplier` units. Surfaces are what a wall or a strip
## is made of; signals are the small saturated elements (lamp cores, hazard strobes, deck screens).
const SURFACE_CAP := 2.2
const SIGNAL_CAP := 3.0
## A light's `light_energy`. Above this a single practical lights a room like a studio softbox, which
## is exactly how the facility interiors used to blow out.
const LIGHT_CAP := 6.0
## The sun/moon may be brighter: it is one light over a whole level and the key is what makes shadows.
const KEY_CAP := 4.0
## Emissive helpers take the energy as an argument (`_glow(colour, energy)`, `emissive(colour, n)`), so a
## grep for assignments cannot see them. Any call to one of these with a literal above the signal cap is
## reported; the pattern is deliberately narrow so it does not fire on ordinary calls.
const HELPER_CALLS := ["_glow(", "_emissive(", "make_glow(", "glow_material(", "_signal("]

## Additive VFX (muzzle flashes, tracers, arc ribbons, explosions) are shader HDR by design and are
## meant to reach white at their core; the style guide's VFX rules ask for exactly that. They are
## listed so nothing hides, but they are not held to the practical cap.
const VFX_CAP := 9.0
## A path with one of these in it is additive VFX, not a practical.
const VFX_PATHS := ["/scripts/combat/vfx_bridge.gd", "/scripts/vfx/", "/scenes/vfx/"]
const SOURCE_DIRS := ["res://scenes", "res://levels", "res://scripts", "res://environments"]


func run() -> int:
	var rows := scan()
	for row in rows:
		print("%-58s %-8s %6.2f  cap %4.1f  %s" % [row["where"], row["kind"], row["value"],
			row["cap"], "ok" if row["value"] <= row["cap"] else "OVER"])
	print("emissives: %d rows, %d over cap" % [rows.size(), over_cap(rows).size()])
	return over_cap(rows).size()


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


## Scene and resource files: emission energies and light energies as authored.
static func _scan_resource(path: String, rows: Array) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return
	var lines := text.split("\n")
	var kind := "surface"
	for line in lines:
		var stripped := line.strip_edges()
		if stripped.begins_with("resource_name"):
			# `gb_signal_*` materials are the small saturated elements; `gb_*` are surfaces.
			kind = "signal" if "signal" in stripped else "surface"
		if stripped.begins_with("light_energy = "):
			rows.append(_row(path, "light", float(stripped.get_slice("=", 1)), LIGHT_CAP, kind))
		if stripped.begins_with("emission_energy_multiplier = ") or stripped.begins_with(
				"emission_energy = "):
			rows.append(_row(path, "emission", float(stripped.get_slice("=", 1)),
				SIGNAL_CAP if kind == "signal" else SURFACE_CAP, kind))


## Scripts: the same two assignments, read out of the code where the value is a literal, plus the
## emissive helpers, whose energy arrives as an argument.
static func _scan_script(path: String, rows: Array) -> void:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return
	for line in text.split("\n"):
		var stripped := line.strip_edges()
		if stripped.begins_with("##") or stripped.begins_with("#"):
			continue
		_scan_assignment(path, stripped, rows)
		_scan_helper_call(path, stripped, rows)


static func _scan_assignment(path: String, stripped: String, rows: Array) -> void:
	for pair in [["emission_energy_multiplier = ", SIGNAL_CAP], ["light_energy = ", LIGHT_CAP]]:
		var key: String = pair[0]
		var at := stripped.find(key)
		if at < 0:
			continue
		# The value can be a literal, or a literal inside a ternary/expression: read the first number
		# that appears after the assignment so `= (4.0 if x else 1.3)` is not missed.
		var number := _first_number(stripped.substr(at + key.length()))
		if number <= 0.0:
			continue
		var cap: float = pair[1]
		var kind := "signal" if key.begins_with("emission") else "light"
		if _is_vfx(path):
			kind = "vfx"
			cap = VFX_CAP
		rows.append(_row(path, kind, number, cap, "code"))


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


static func _is_vfx(path: String) -> bool:
	for fragment in VFX_PATHS:
		if fragment in path:
			return true
	return false


static func _row(where: String, kind: String, value: float, cap: float, note: String) -> Dictionary:
	return {"where": where, "kind": kind, "value": value, "cap": cap, "note": note}
