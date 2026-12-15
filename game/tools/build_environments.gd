## Bootstraps the lighting presets described in docs/style-guide.md ("Lighting and fog").
## Writes environments/env_*.tres and environments/preset_*.tscn (WorldEnvironment + sun).
## Run: tools/run_tool.sh build_environments
## After bootstrapping, the .tres/.tscn files are the source of truth; tweak them in the editor
## and mirror any change in the style guide table.
extends RefCounted

const DIR := "res://environments/"


func run() -> int:
	var failures := 0
	failures += _save_preset("exterior_haze", _exterior_haze(), {
		"rotation_deg": Vector3(-34.0, -38.0, 0.0), "color": "#fff0dc", "energy": 2.8,
		"fog_energy": 1.6, "angular": 0.6, "max_distance": 140.0})
	failures += _save_preset("drop_storm", _drop_storm(), {
		"rotation_deg": Vector3(-14.0, 150.0, 0.0), "color": "#b9d3df", "energy": 0.9,
		"fog_energy": 2.4, "angular": 1.5, "max_distance": 160.0})
	failures += _save_preset("interior_facility", _interior_facility(), {})
	failures += _save_preset("menu", _menu(), {
		"rotation_deg": Vector3(-28.0, 32.0, 0.0), "color": "#f2f4ef", "energy": 1.6,
		"fog_energy": 1.0, "angular": 0.5, "max_distance": 30.0})
	print("environment presets written, failures: %d" % failures)
	return failures


func _base(exposure: float) -> Environment:
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = exposure
	env.tonemap_agx_contrast = 1.35
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.8
	env.ssao_power = 1.6
	env.ssao_detail = 0.5
	env.ssao_light_affect = 0.15
	env.glow_enabled = true
	env.glow_normalized = false
	env.set("glow_levels/1", 0.0)
	env.set("glow_levels/2", 0.6)
	env.set("glow_levels/3", 0.8)
	env.set("glow_levels/4", 0.5)
	env.set("glow_levels/5", 0.25)
	env.glow_intensity = 0.6
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 0.95
	env.glow_hdr_scale = 2.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.9
	env.volumetric_fog_detail_spread = 2.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	return env


func _sky(top: String, horizon: String, ground: String, energy: float) -> Sky:
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = Color(top)
	material.sky_horizon_color = Color(horizon)
	material.sky_curve = 0.12
	material.ground_horizon_color = Color(horizon)
	material.ground_bottom_color = Color(ground)
	material.ground_curve = 0.06
	material.sun_angle_max = 25.0
	material.sun_curve = 0.1
	material.energy_multiplier = energy
	var sky := Sky.new()
	sky.sky_material = material
	return sky


## Island exterior, daytime marine haze (Dire Marsh look): cool cyan-grey fog, bright hard sun.
func _exterior_haze() -> Environment:
	var env := _base(0.92)
	env.background_mode = Environment.BG_SKY
	env.sky = _sky("#4f7690", "#a9c4d3", "#26343d", 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color("#9fb9c9")
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.15
	env.fog_density = 0.0035
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.55
	env.fog_height = 1.5
	env.fog_height_density = 0.06
	env.volumetric_fog_density = 0.018
	env.volumetric_fog_albedo = Color("#d3e0e8")
	env.volumetric_fog_emission = Color("#000000")
	env.volumetric_fog_gi_inject = 0.6
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 96.0
	env.volumetric_fog_ambient_inject = 0.15
	env.volumetric_fog_sky_affect = 0.35
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	return env


## Airship drop / storm front: dense teal fog, low cool sun used as a rim light.
func _drop_storm() -> Environment:
	var env := _base(1.15)
	env.background_mode = Environment.BG_SKY
	env.sky = _sky("#142630", "#3e5c66", "#0b1114", 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color("#4d6b74")
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.3
	env.fog_density = 0.012
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.8
	env.fog_height = 4.0
	env.fog_height_density = 0.12
	env.volumetric_fog_density = 0.045
	env.volumetric_fog_albedo = Color("#9fb3ba")
	env.volumetric_fog_emission = Color("#000000")
	env.volumetric_fog_gi_inject = 0.4
	env.volumetric_fog_anisotropy = 0.3
	env.volumetric_fog_length = 80.0
	env.volumetric_fog_ambient_inject = 0.25
	env.volumetric_fog_sky_affect = 0.6
	env.glow_intensity = 0.8
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.05
	return env


## Facility interior: near-black void, practical lights only, light shafts through fog.
func _interior_facility() -> Environment:
	var env := _base(1.2)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#050607")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#3a4249")
	env.ambient_light_energy = 0.25
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.ssao_intensity = 2.2
	env.ssil_enabled = true
	env.ssil_intensity = 0.8
	env.ssil_radius = 4.0
	env.glow_intensity = 0.8
	env.glow_bloom = 0.04
	env.volumetric_fog_density = 0.035
	env.volumetric_fog_albedo = Color("#e1e8ec")
	env.volumetric_fog_emission = Color("#000000")
	env.volumetric_fog_gi_inject = 0.3
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 1.1
	return env


## Menus and character preview: black stage, soft key light, faint haze behind the runner.
func _menu() -> Environment:
	var env := _base(1.0)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0a0b0d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#20242a")
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.glow_intensity = 0.7
	env.volumetric_fog_density = 0.03
	env.volumetric_fog_albedo = Color("#cfd6da")
	env.volumetric_fog_emission = Color("#000000")
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_length = 24.0
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.08
	return env


func _save_preset(preset: String, env: Environment, sun: Dictionary) -> int:
	env.resource_name = preset
	var env_path := DIR + "env_%s.tres" % preset
	var err := ResourceSaver.save(env, env_path)
	if err != OK:
		push_error("Could not save %s (%d)" % [env_path, err])
		return 1
	var saved_env: Environment = load(env_path)

	var root := Node3D.new()
	root.name = "Preset_" + preset.to_pascal_case()
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = saved_env
	root.add_child(world)
	world.owner = root
	if not sun.is_empty():
		var light := DirectionalLight3D.new()
		light.name = "Sun"
		var rotation_deg: Vector3 = sun.rotation_deg
		light.rotation_degrees = rotation_deg
		light.light_color = Color(sun.color)
		light.light_energy = sun.energy
		light.light_volumetric_fog_energy = sun.fog_energy
		light.light_angular_distance = sun.angular
		light.shadow_enabled = true
		light.shadow_bias = 0.03
		light.shadow_normal_bias = 1.0
		light.shadow_blur = 1.0
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		light.directional_shadow_blend_splits = true
		light.directional_shadow_max_distance = sun.max_distance
		root.add_child(light)
		light.owner = root
	var packed := PackedScene.new()
	packed.pack(root)
	var scene_path := DIR + "preset_%s.tscn" % preset
	err = ResourceSaver.save(packed, scene_path)
	root.free()
	if err != OK:
		push_error("Could not save %s (%d)" % [scene_path, err])
		return 1
	return 0
