## Bootstraps the lighting presets described in docs/style-guide.md (§3 "Lighting and fog").
## Writes environments/env_*.tres (the Environment, with the shared marathon_sky material) and
## environments/preset_*.tscn (WorldEnvironment + the preset's key light + the shared grade layer).
## Run: tools/run_tool.sh build_environments
##
## The presets are the contract: a level instances one and gets the look. Per-level fog or grading
## overrides are a bug in the preset, not a level setting, so this tool is the one place the numbers
## are authored. Re-run it after any change here and mirror the style-guide table.
extends RefCounted

const DIR := "res://environments/"
const SKY_SHADER := preload("res://environments/sky/marathon_sky.gdshader")
const GRADE_SCENE := preload("res://environments/post/grade_layer.tscn")

## Glow budgets. The threshold sits above 1.0 so only HDR emissives (practicals, neon, the sun) bloom
## and lit architecture never does; the luminance cap stops a blooming core from reaching white.
const GLOW := {
	"glow_enabled": true,
	"glow_normalized": false,
	"glow_levels/1": 0.0,
	"glow_levels/2": 0.35,
	"glow_levels/3": 0.6,
	"glow_levels/4": 0.45,
	"glow_levels/5": 0.16,
	"glow_levels/6": 0.0,
	"glow_intensity": 0.62,
	"glow_strength": 1.0,
	"glow_bloom": 0.02,
	"glow_blend_mode": Environment.GLOW_BLEND_MODE_SCREEN,
	"glow_hdr_threshold": 1.05,
	"glow_hdr_scale": 1.4,
	"glow_hdr_luminance_cap": 7.0,
}


func run() -> int:
	var failures := 0
	failures += _exterior_haze()
	failures += _drop_storm()
	failures += _interior_facility()
	failures += _menu()
	print("environment presets written, failures: %d" % failures)
	return failures


func _base(exposure: float) -> Environment:
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = exposure
	env.tonemap_agx_contrast = 1.35
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.0
	env.ssao_power = 1.7
	env.ssao_detail = 0.55
	env.ssao_light_affect = 0.12
	env.glow_enabled = true
	for key in GLOW:
		env.set(key, GLOW[key])
	env.volumetric_fog_enabled = true
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.9
	env.volumetric_fog_detail_spread = 2.0
	# The creative grade is the post chain's job (scripts/lighting/colour_script.gd); the environment's
	# own adjustment pass stays off so a colour statement is never applied twice.
	env.adjustment_enabled = false
	return env


func _sky(uniforms: Dictionary) -> Sky:
	var material := ShaderMaterial.new()
	material.shader = SKY_SHADER
	for key in uniforms:
		material.set_shader_parameter(key, uniforms[key])
	var sky := Sky.new()
	sky.sky_material = material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	return sky


## Island by day: a teal marine atmosphere with the banded planet low over the horizon, the ring
## crossing the sun side, and one warm key raking across the marsh.
func _exterior_haze() -> int:
	var env := _base(1.02)
	env.background_mode = Environment.BG_SKY
	env.sky = _sky({
		"zenith_color": Color("08202E"),
		"horizon_color": Color("4A8497"),
		"nadir_color": Color("071319"),
		"gradient_curve": 0.52,
		"haze_color": Color("78AFC0"),
		"haze_strength": 0.40,
		"haze_falloff": 9.5,
		"sky_energy": 1.15,
		"planet_direction": Vector3(0.55, 0.105, 0.82),
		"planet_radius_deg": 7.4,
		"planet_band_dark": Color("241035"),
		"planet_band_mid": Color("602594"),
		"planet_band_light": Color("9B6FC6"),
		"planet_band_frequency": 13.0,
		"planet_band_tilt_deg": -16.0,
		"planet_band_turbulence": 0.45,
		"planet_terminator_softness": 0.26,
		"planet_night_color": Color("100B22"),
		"planet_atmosphere": 1.35,
		"planet_atmosphere_color": Color("9BC6DE"),
		"planet_atmosphere_width": 0.05,
		"planet_haze": 0.16,
		"ring_inner": 1.34,
		"ring_outer": 2.24,
		"ring_flatten": 0.14,
		"ring_gap_frequency": 30.0,
		"ring_color": Color("7A5F70"),
		"ring_strength": 0.38,
		"moon_direction": Vector3(0.72, 0.30, -0.62),
		"moon_radius_deg": 0.85,
		"moon_color": Color("6C7278"),
		"star_brightness": 0.0,
		"dust_strength": 0.0,
		"sun_disc_scale": 2.6,
		"sun_glow_scale": 0.42,
	})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.50
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	# The fog is darker than the sky it sits under, so distance sinks instead of whitening.
	env.fog_light_color = Color("29535E")
	env.fog_light_energy = 0.6
	env.fog_sun_scatter = 0.14
	env.fog_density = 0.0028
	env.fog_aerial_perspective = 0.30
	env.fog_sky_affect = 0.0
	env.fog_height = 2.0
	env.fog_height_density = 0.05
	env.volumetric_fog_density = 0.0055
	env.volumetric_fog_albedo = Color("2E5A62")
	env.volumetric_fog_emission = Color(0, 0, 0)
	env.volumetric_fog_gi_inject = 0.15
	env.volumetric_fog_anisotropy = 0.50
	env.volumetric_fog_length = 120.0
	env.volumetric_fog_ambient_inject = 0.04
	env.volumetric_fog_sky_affect = 0.0
	return _write("exterior_haze", env, "Exterior Haze", {
		"rotation_deg": Vector3(-27.0, 143.0, 0.0), "color": Color("FFE7C2"), "energy": 2.55,
		"fog_energy": 2.4, "angular": 0.7, "max_distance": 180.0,
	})


## The airship drop and freefall: a night storm over the island, the moon up and the stars out
## between the cloud bands, one cold key from behind so runners rim out against the dark.
func _drop_storm() -> int:
	var env := _base(1.04)
	env.background_mode = Environment.BG_SKY
	env.sky = _sky({
		"zenith_color": Color("05080D"),
		"horizon_color": Color("15323B"),
		"nadir_color": Color("02040A"),
		"gradient_curve": 0.45,
		"haze_color": Color("2A4C57"),
		"haze_strength": 0.52,
		"haze_falloff": 5.0,
		"sky_energy": 1.0,
		"planet_direction": Vector3(0.46, 0.17, 0.87),
		"planet_radius_deg": 6.6,
		"planet_band_dark": Color("150C22"),
		"planet_band_mid": Color("2A1740"),
		"planet_band_light": Color("453052"),
		"planet_band_frequency": 8.0,
		"planet_band_tilt_deg": 12.0,
		"planet_band_turbulence": 0.85,
		"planet_terminator_softness": 0.40,
		"planet_night_color": Color("0A0818"),
		"planet_atmosphere": 0.9,
		"planet_atmosphere_color": Color("6FA2B8"),
		"planet_haze": 0.30,
		"ring_inner": 1.48,
		"ring_outer": 2.40,
		"ring_flatten": 0.22,
		"ring_color": Color("4A4550"),
		"ring_strength": 0.38,
		"moon_direction": Vector3(0.82, 0.36, 0.44),
		"moon_radius_deg": 1.35,
		"moon_color": Color("7C8794"),
		"moon_terminator_softness": 0.5,
		"star_brightness": 1.6,
		"star_density": 220.0,
		"star_size": 0.09,
		"dust_strength": 0.55,
		"dust_width": 4.0,
		"sun_disc_scale": 0.55,
		"sun_glow_scale": 0.30,
	})
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.62
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color("1B3A44")
	env.fog_light_energy = 0.7
	env.fog_sun_scatter = 0.16
	env.fog_density = 0.0090
	env.fog_aerial_perspective = 0.45
	env.fog_sky_affect = 0.0
	env.fog_height = 6.0
	env.fog_height_density = 0.10
	env.volumetric_fog_density = 0.026
	env.volumetric_fog_albedo = Color("1E353D")
	env.volumetric_fog_gi_inject = 0.18
	env.volumetric_fog_anisotropy = 0.42
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_ambient_inject = 0.05
	env.volumetric_fog_sky_affect = 0.0
	return _write("drop_storm", env, "Drop Storm", {
		"rotation_deg": Vector3(-15.0, 72.0, 0.0), "color": Color("9FD6EA"), "energy": 1.45,
		"fog_energy": 3.0, "angular": 1.1, "max_distance": 160.0,
	})


## Inside the facility: no sky, almost no ambient, and a thin fog dark enough that a shaft of light
## reads as a solid, coloured shape. The practicals are the level's; this preset only says how dark the
## room is and how the light in it behaves.
##
## The volume is authored for the decks the game actually ships -- 3 m utility levels, a 4 m gallery,
## a 3.6 m chamber -- not for a hall. At 0.020 density over a 60 m volume the near field was already
## fully in-scattered at four metres, so every sub-level read as one grey panel with its walls gone;
## the fog is now a third as dense, reach-limited to one room's length, and darker than the surfaces,
## so it only shows where a practical puts light into it.
func _interior_facility() -> int:
	var env := _base(1.0)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("04070A")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("141C33")
	env.ambient_light_energy = 0.24
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.ssao_enabled = true
	env.ssao_intensity = 2.5
	env.ssao_detail = 0.7
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.7
	env.fog_enabled = false
	env.volumetric_fog_density = 0.0065
	env.volumetric_fog_albedo = Color("22333A")
	env.volumetric_fog_gi_inject = 0.06
	env.volumetric_fog_anisotropy = 0.78
	env.volumetric_fog_length = 22.0
	env.volumetric_fog_ambient_inject = 0.006
	env.volumetric_fog_sky_affect = 0.0
	env.set("glow_intensity", 0.70)
	env.set("glow_bloom", 0.03)
	env.set("glow_hdr_luminance_cap", 6.0)
	return _write("interior_facility", env, "Interior Facility", {})


## The character stage: a void with no sky, one warm-white key, an acid rim and a cold fill. The stage
## builds its own lights (scripts/ui/character_stage.gd); the preset owns the air they move through.
func _menu() -> int:
	var env := _base(0.94)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("07080B")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("161D26")
	env.ambient_light_energy = 0.30
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = false
	env.volumetric_fog_density = 0.014
	env.volumetric_fog_albedo = Color("2A3444")
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 20.0
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.set("glow_hdr_luminance_cap", 6.0)
	return _write("menu", env, "Menu", {
		"rotation_deg": Vector3(-32.0, 34.0, 0.0), "color": Color("F4F6F2"), "energy": 1.7,
		"fog_energy": 1.0, "angular": 0.6, "max_distance": 30.0,
	})


func _write(name: String, env: Environment, label: String, sun: Dictionary) -> int:
	var failures := 0
	env.resource_name = name
	var env_path := DIR + "env_%s.tres" % name
	failures += _save(env, env_path)
	var root := Node3D.new()
	root.name = "Preset_" + label.replace(" ", "")
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = load(env_path)
	root.add_child(world)
	world.owner = root
	if not sun.is_empty():
		var key := DirectionalLight3D.new()
		key.name = "Sun"
		key.rotation_degrees = sun["rotation_deg"]
		key.light_color = sun["color"]
		key.light_energy = sun["energy"]
		key.light_volumetric_fog_energy = sun["fog_energy"]
		key.light_angular_distance = sun["angular"]
		key.shadow_enabled = true
		key.shadow_bias = 0.03
		key.shadow_normal_bias = 1.0
		key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		key.directional_shadow_blend_splits = true
		key.directional_shadow_max_distance = sun["max_distance"]
		root.add_child(key)
		key.owner = root
	var grade := (GRADE_SCENE as PackedScene).instantiate()
	grade.name = "Grade"
	grade.set("preset", name)
	root.add_child(grade)
	grade.owner = root
	var scene := PackedScene.new()
	scene.pack(root)
	failures += _save(scene, DIR + "preset_%s.tscn" % name)
	root.free()
	return failures


func _save(resource: Resource, path: String) -> int:
	var err := ResourceSaver.save(resource, path)
	if err != OK:
		push_error("could not write %s (%d)" % [path, err])
		return 1
	print("wrote " + path)
	return 0
