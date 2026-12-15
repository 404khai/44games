## Lighting smoke suite: the contract from docs/style-guide.md §3, enforced.
##
## It checks the four presets (tonemap, exposure, glow threshold and luminance cap, the shared sky,
## the shared grade, a shadowed key where a key belongs), the colour-script table, the emissive and
## light caps over every scene resource and script in the project, and that no level has quietly
## reintroduced its own fog or grading override. It is the guard that keeps the look from drifting back
## to pale daylight renders.
##
## Run: godot --headless --path game res://tests/lighting_smoke.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const PRESETS := ["exterior_haze", "drop_storm", "interior_facility", "menu"]
## Presets whose levels stand under a sky (the interiors are BG_COLOR boxes and must not have one).
const SKY_PRESETS := ["exterior_haze", "drop_storm"]
## The style guide's floor, as the grade's toe parameter: no frame may have its darkest 2% lifted above
## the guide's per-kind target (0.05 exterior day, 0.03 interior and night), so the toe has to sit at or
## under that while still being small enough to stay invisible on a gradient.
const BLACK_TOE_CAP := 0.050

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	_check_sky()
	for preset in PRESETS:
		_check_environment(preset)
		_check_preset_scene(preset)
	_check_colour_script()
	_check_grade_layer()
	_check_emissive_caps()
	_check_no_level_overrides()


func _check_sky() -> void:
	var shader := load("res://environments/sky/marathon_sky.gdshader") as Shader
	_check(shader != null, "sky shader loads")
	for preset in SKY_PRESETS:
		var env := load("res://environments/env_%s.tres" % preset) as Environment
		if env == null or env.sky == null or env.sky.sky_material == null:
			_check(false, "%s has a sky" % preset)
			continue
		var material := env.sky.sky_material as ShaderMaterial
		_check(material != null and material.shader == shader,
				"%s uses the shared sky shader" % preset)
		# The sky must read as a place: a body in it, a terminator, and a veil of air over it.
		_check(material.get_shader_parameter("planet_direction") is Vector3,
				"%s sky carries a planet" % preset)
		_check(float(material.get_shader_parameter("planet_radius_deg")) >= 3.0,
				"%s planet is big enough to read" % preset)
		_check(float(material.get_shader_parameter("planet_terminator_softness")) > 0.0,
				"%s planet has a terminator" % preset)
		_check(float(material.get_shader_parameter("ring_strength")) > 0.0,
				"%s sky carries the debris band" % preset)
	# Night needs a star field; day must not have one.
	var night := (load("res://environments/env_drop_storm.tres") as Environment).sky.sky_material
	_check(float(night.get_shader_parameter("star_brightness")) > 0.0,
			"drop_storm sky has a star field")
	var day := (load("res://environments/env_exterior_haze.tres") as Environment).sky.sky_material
	_check(float(day.get_shader_parameter("star_brightness")) <= 0.0,
			"exterior_haze daylight has no stars")


func _check_environment(preset: String) -> void:
	var env := load("res://environments/env_%s.tres" % preset) as Environment
	if env == null:
		_check(false, "%s environment loads" % preset)
		return
	_check(env.tonemap_mode == Environment.TONE_MAPPER_AGX, "%s tonemaps with AgX" % preset)
	_check(env.tonemap_exposure > 0.5 and env.tonemap_exposure < 1.4,
			"%s exposure %.2f is in range" % [preset, env.tonemap_exposure])
	# Only emissives above white bloom, and no bloom core is allowed to reach white.
	_check(env.glow_enabled and env.glow_hdr_threshold >= 1.0,
			"%s glow threshold %.2f leaves lit walls alone" % [preset, env.glow_hdr_threshold])
	_check(env.glow_hdr_luminance_cap > 0.0 and env.glow_hdr_luminance_cap <= 8.0,
			"%s glow luminance cap %.1f" % [preset, env.glow_hdr_luminance_cap])
	# The grade is the post chain's job; a second adjustment pass would apply colour twice.
	_check(not env.adjustment_enabled, "%s leaves grading to the post chain" % preset)
	# Depth fog must darken, not white out: the fog colour has to be below the sky it sits in.
	if env.background_mode != Environment.BG_COLOR:
		_check(env.fog_enabled and env.fog_light_color.get_luminance() < 0.45,
				"%s fog is a dark haze (%.2f)" % [preset, env.fog_light_color.get_luminance()])
		_check(env.fog_sky_affect <= 0.01,
				"%s does not fog the sky (%.2f)" % [preset, env.fog_sky_affect])
		_check(env.volumetric_fog_sky_affect <= 0.01,
				"%s volumetric fog leaves the sky alone" % preset)
	if preset == "interior_facility":
		_check(env.ambient_light_energy <= 0.25,
				"interior ambient %.2f keeps the floor dark" % env.ambient_light_energy)
		_check(env.volumetric_fog_albedo.get_luminance() < 0.30,
				"interior fog albedo is dark (%.2f)" % env.volumetric_fog_albedo.get_luminance())
		_check(env.ssil_enabled, "interior keeps SSIL for colour bleed")


func _check_preset_scene(preset: String) -> void:
	var packed := load("res://environments/preset_%s.tscn" % preset) as PackedScene
	if packed == null:
		_check(false, "%s preset scene loads" % preset)
		return
	var root := packed.instantiate()
	var grade := root.get_node_or_null(^"Grade")
	_check(grade != null and String(grade.get("preset")) == preset,
			"%s preset carries the shared grade layer" % preset)
	var suns := 0
	for node in root.find_children("*", "DirectionalLight3D", true, false):
		suns += 1
		var sun := node as DirectionalLight3D
		_check(sun.shadow_enabled, "%s key casts shadows" % preset)
		_check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
				"%s key uses four shadow splits" % preset)
		_check(sun.light_volumetric_fog_energy > 0.5, "%s key drives the haze" % preset)
	if preset != "interior_facility":
		_check(suns == 1, "%s has exactly one key light (%d)" % [preset, suns])
	root.free()


func _check_colour_script() -> void:
	for preset in PRESETS:
		var g := ColourScript.grade(preset)
		_check(not g.is_empty(), "%s has a colour script" % preset)
		if g.is_empty():
			continue
		_check(not String(ColourScript.SCRIPTS.get(preset, {}).get("shadow", "")).is_empty(),
				"%s colour script names its shadow hue" % preset)
		_check(float(g["black_point"]) <= BLACK_TOE_CAP,
				"%s black point %.3f is at or under the floor cap" % [preset, g["black_point"]])
		_check(float(g["saturation"]) >= 1.0, "%s grade saturates (%.2f)"
				% [preset, g["saturation"]])
		_check(float(g["shoulder"]) > 0.0, "%s grade has a filmic knee" % preset)
		_check(float(g["ca"]) > 0.0 and float(g["ca"]) < 0.006, "%s aberration is subtle" % preset)
		_check(float(g["vignette"]) > 0.0, "%s grade vignettes" % preset)
		_check(float(g["grain"]) > 0.0 and float(g["grain"]) <= 0.04, "%s grain is low" % preset)
		# The script has to be a statement, not three neutrals: each zone pulls somewhere.
		for zone in ["shadow_tint", "mid_tint", "high_tint"]:
			var tint: Color = g[zone]
			var spread := maxf(tint.r, maxf(tint.g, tint.b)) - minf(tint.r, minf(tint.g, tint.b))
			_check(spread > 0.05, "%s %s is a hue, not grey" % [preset, zone])


func _check_grade_layer() -> void:
	var packed := load("res://environments/post/grade_layer.tscn") as PackedScene
	_check(packed != null, "grade layer scene loads")
	if packed == null:
		return
	for preset in PRESETS:
		var layer := packed.instantiate()
		layer.set("preset", preset)
		add_child(layer)
		var material := layer.get("material") as ShaderMaterial
		_check(material != null and material.shader != null,
				"%s grade material is live" % preset)
		if material:
			_check(is_equal_approx(float(material.get_shader_parameter("black_point")),
					float(ColourScript.grade(preset)["black_point"])),
					"%s grade matches the colour script" % preset)
			_check(material.get_shader_parameter("lift") is Color,
					"%s grade carries lift" % preset)
		layer.queue_free()


func _check_emissive_caps() -> void:
	var rows: Array = AuditLighting.scan()
	var over: Array = AuditLighting.over_cap(rows)
	_check(not rows.is_empty(), "emissive audit finds emissives (%d rows)" % rows.size())
	_check(over.is_empty(), "every emissive is under its cap (%d over)" % over.size())
	for row in over:
		print("    over cap: %s %s %.2f > %.1f" % [row["where"], row["kind"],
				row["value"], row["cap"]])
	_check(InteriorMaterials.ALBEDO_SCALE < 1.0, "interior surfaces take the darkening pass")
	_check(InteriorMaterials.EMISSION_CAP <= AuditLighting.SURFACE_CAP,
			"interior emission cap sits under the surface cap")


## A level that re-tunes fog or grading is a preset that is wrong. Both overrides were emptied when the
## presets were fixed; this keeps them empty until a level genuinely needs a different space.
func _check_no_level_overrides() -> void:
	_check(LevelParts.EXTERIOR_FOG.is_empty(), "the island no longer overrides the presets")
	_check(LevelParts.INTERIOR_FOG.is_empty(), "the facility no longer overrides the presets")
	_check(StructureShowcase.FOG_TUNING.is_empty(), "showcases no longer re-tune the fog")
	_check(StructureShowcase.GRADING.is_empty(), "showcases no longer re-grade the presets")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("  pass  %s" % label)
	else:
		failures.append(label)
		print("  FAIL  %s" % label)


func _report() -> void:
	if failures.is_empty():
		print("LIGHTING SMOKE PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		print("LIGHTING SMOKE FAIL (%d checks, %d failed)" % [checks, failures.size()])
		for f in failures:
			print("  - %s" % f)
		get_tree().quit(1)
