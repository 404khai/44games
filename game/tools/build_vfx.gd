## Bootstraps every VFX scene in scenes/vfx/ and the impact decal textures in assets/vfx/textures/.
## Run: tools/run_tool.sh build_vfx
## After bootstrapping, the .tscn files are the source of truth: tweak them in the editor and mirror
## real changes in docs/style-guide.md §7. Values that matter for the particle budget are the
## `amount` numbers below; they are listed in reports/CAPY-11.md.
extends RefCounted

const OUT := "res://scenes/vfx/"
const SHADERS := "res://assets/vfx/shaders/"
const TEX := "res://assets/vfx/textures/"
const FX := "res://scripts/vfx/fx/"
const EFFECT := preload("res://scripts/vfx/vfx_effect.gd")

var failures := 0


func run() -> int:
	_write_decal_texture()
	_muzzle("muzzle_flash_pistol", VFX.Weapon.PISTOL)
	_muzzle("muzzle_flash_rifle", VFX.Weapon.RIFLE)
	_shell()
	_impact("impact_metal", VFX.Surface.METAL)
	_impact("impact_concrete", VFX.Surface.CONCRETE)
	_impact("impact_puddle", VFX.Surface.PUDDLE)
	_impact("impact_foliage", VFX.Surface.FOLIAGE)
	_impact("impact_armor", VFX.Surface.ARMOR)
	_impact("impact_dirt", VFX.Surface.DIRT)
	_decal()
	_tracer("tracer_rifle", VFX.Weapon.RIFLE)
	_tracer("tracer_pistol", VFX.Weapon.PISTOL)
	_parry()
	_heavy_hit()
	_ground_slam()
	_dust_puff()
	_splash()
	_explosion()
	_weapon_fx()
	_sword_trail()
	_screen_fx()
	_ambient("ambient_motes", 90, Color("#A9C4D3"), 0.07, 0.04, 0.10, Vector3(14, 5, 14), 9.0)
	_ambient("ambient_ash", 70, Color("#6B7177"), 0.22, 0.025, 0.06, Vector3(12, 6, 12), 7.0)
	_ambient("ambient_embers", 26, Color("#FF6A1A"), 0.0, 0.014, 0.03, Vector3(3, 2.5, 3), 2.4, true)
	_ambient("ambient_ceiling_dust", 40, Color("#D9DCD6"), 0.13, 0.012, 0.03, Vector3(10, 0.2, 10), 6.0, false, true)
	_ambient("ambient_rain", 560, Color("#9FBCC6"), 0.18, 0.01, 0.02, Vector3(9, 0.5, 9), 1.15, false, false, true)
	_ambient("ambient_spray", 220, Color("#A9C4D3"), 0.14, 0.01, 0.02, Vector3(9, 4.0, 9), 1.4, false, false, false, true)
	_airship_wash()
	_freefall()
	_bomb_glow()
	print("vfx scenes written, failures: %d" % failures)
	return failures


# --- Weapons ----------------------------------------------------------------------------------

## Pistol: acid 4-spike star. Rifle: wider orange 6-spike star with a longer barrel streak.
func _muzzle(name: String, kind: VFX.Weapon) -> void:
	var rifle := kind == VFX.Weapon.RIFLE
	var tint := VFX.SAFETY_ORANGE if rifle else VFX.ACID
	var root := Node3D.new()
	root.name = name
	root.set_script(load(FX + "muzzle_flash.gd"))
	root.set("duration", 0.09 if rifle else 0.07)
	root.set("light_energy", 2.2 if rifle else 1.6)
	var flash := _node(root, root, "Flash", Node3D.new())
	var core_size := 0.50 if rifle else 0.34
	_mesh(root, flash, "Core", _quad(Vector2(core_size, core_size)),
			_sm("fx_star.gdshader", {
				"tint": tint, "intensity": 4.6, "spikes": 6.0 if rifle else 4.0,
				"spike_sharpness": 5.0, "core_radius": 0.24, "reach": 0.95,
				"stretch": Vector2(1.25, 1.0) if rifle else Vector2(1.0, 1.0)}))
	_mesh(root, flash, "Cross", _quad(Vector2(core_size * 0.75, core_size * 0.75)),
			_sm("fx_star.gdshader", {
				"tint": Color.WHITE, "intensity": 2.6, "spikes": 4.0,
				"spike_sharpness": 4.5, "core_radius": 0.20, "reach": 0.85,
				"stretch": Vector2(0.55, 1.6)}), Vector3(0, 0, 0.01), Vector3(0, 0, 0.785))
	var streak_len := 0.46 if rifle else 0.28
	var cone := CylinderMesh.new()
	cone.top_radius = 0.11 if rifle else 0.075
	cone.bottom_radius = 0.012
	cone.height = streak_len * 0.62
	cone.radial_segments = 10
	cone.rings = 1
	var cone_mesh := _mesh(root, flash, "Cone", cone,
			_sm("fx_cone.gdshader", {
				"tint": tint, "intensity": 1.3, "falloff": 2.4, "rim": 0.9}),
			Vector3(0, streak_len * 0.31, 0))
	cone_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 2-3 frames of flicker: the particles spin and vary the star card per shot.
	_fx(root, root, "Flicker", {
		"amount": 3, "lifetime": 0.055, "one_shot": true, "explosiveness": 1.0, "randomness": 1.0,
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "sphere_radius": 0.01,
		"velocity_min": 0.0, "velocity_max": 0.0, "gravity": Vector3.ZERO,
		"scale_min": 0.7 if rifle else 0.55, "scale_max": 1.0 if rifle else 0.8,
		"mesh": _quad(Vector2(core_size * 0.7, core_size * 0.7)),
		"material": _sm("fx_star.gdshader", {
			"tint": tint, "intensity": 5.0, "spikes": 4.0, "core_radius": 0.28, "reach": 0.9}),
		"ramp": _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 1.0]),
		"angle_min": 0.0, "angle_max": 360.0 if rifle else 180.0,
	})
	var light := OmniLight3D.new()
	light.name = "Light"
	root.add_child(light)
	light.owner = root
	light.light_color = tint if not rifle else Color("#FFB067")
	light.light_energy = 2.2 if rifle else 1.6
	light.omni_range = 3.0 if rifle else 2.4
	light.shadow_enabled = false
	light.visible = false
	_save(name, root)


func _shell() -> void:
	var root := Node3D.new()
	root.name = "Shell"
	root.set_script(load(FX + "shell.gd"))
	root.set("duration", 6.0)
	root.set("eject_speed", 2.8)
	var casing := RigidBody3D.new()
	casing.name = "Casing"
	root.add_child(casing)
	casing.owner = root
	casing.collision_layer = 0
	casing.collision_mask = 1
	casing.mass = 0.012
	casing.linear_damp = 0.6
	casing.angular_damp = 1.2
	casing.continuous_cd = true
	var brass := _std(Color("#C9A227"), 1.0, 0.32)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.006
	mesh.bottom_radius = 0.006
	mesh.height = 0.032
	mesh.radial_segments = 8
	mesh.rings = 1
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = brass
	casing.add_child(mi)
	mi.owner = root
	var col := CollisionShape3D.new()
	col.name = "Shape"
	var shape := CylinderShape3D.new()
	shape.radius = 0.006
	shape.height = 0.032
	col.shape = shape
	casing.add_child(col)
	col.owner = root
	var physics := PhysicsMaterial.new()
	physics.bounce = 0.38
	physics.friction = 0.7
	physics.absorbent = false
	casing.physics_material_override = physics
	_save("shell", root)


func _tracer(name: String, kind: VFX.Weapon) -> void:
	var rifle := kind == VFX.Weapon.RIFLE
	var root := Node3D.new()
	root.name = name
	root.set_script(load(FX + "tracer.gd"))
	root.set("duration", 0.055 if rifle else 0.04)
	root.set("width", 0.02 if rifle else 0.012)
	var mat := _sm("fx_streak.gdshader", {
		"tint": VFX.HAZARD_YELLOW if rifle else Color("#FFE9A8"),
		"intensity": 3.0 if rifle else 1.5,
		"head_falloff": 1.6,
		"width_softness": 0.85})
	for i in 2:
		var quad := _quad(Vector2(0.02 if rifle else 0.012, 1.0))
		var mi := _mesh(root, root, "Quad%d" % i, quad, mat)
		mi.rotation.y = PI * 0.5 * i
	_save(name, root)


# --- Impacts ----------------------------------------------------------------------------------

func _impact(name: String, surface: VFX.Surface) -> void:
	var root := Node3D.new()
	root.name = name
	root.set_script(load(FX + "impact.gd"))
	root.set("duration", 0.6)
	match surface:
		VFX.Surface.METAL:
			_spark_streaks(root, root, 16, VFX.STEEL, 4.0, 9.5, 0.012, 0.34)
			_sparks(root, root, 6, Color.WHITE, 3.0, 7.0, 0.02, 0.36)
			_chips(root, root, 3, VFX.STEEL, 3.0, 6.0, Vector3(0.026, 0.01, 0.032), 0.5)
			_flash(root, root, 0.10, Color("#FFF4DC"))
			_light(root, root, Color("#FFE6B8"), 0.32, 1.1)
			root.set("light_energy", 1.2)
			root.set("duration", 0.5)
		VFX.Surface.CONCRETE:
			_spark_streaks(root, root, 7, Color("#FFF3DC"), 3.5, 8.0, 0.011, 0.3)
			_sparks(root, root, 4, Color.WHITE, 3.0, 7.0, 0.02, 0.24)
			_chips(root, root, 8, VFX.CONCRETE, 2.6, 6.5, Vector3(0.042, 0.034, 0.042), 0.7)
			_dust(root, root, 10, Color("#C4C0B4"), 0.16, 0.34, 1.2, 2.6, 0.62)
			_flash(root, root, 0.12, Color("#F2EEE2"))
			_light(root, root, Color("#E6E0D2"), 0.28, 1.0)
			root.set("light_energy", 0.9)
			root.set("duration", 0.8)
		VFX.Surface.PUDDLE:
			_streaks(root, root, 16, VFX.MARSH_TEAL, 3.4, 8.0, 0.024, 0.32)
			_mist(root, root, 8, Color("#C9E4E2"), 0.12, 0.28, 0.6, 1.6, 0.5)
			root.set("duration", 0.7)
		VFX.Surface.FOLIAGE:
			_shreds(root, root, 14, VFX.FOLIAGE, 0.055, 0.75)
			_dust(root, root, 4, Color("#3E5546"), 0.08, 0.16, 0.5, 1.2, 0.6)
			root.set("duration", 0.85)
		VFX.Surface.ARMOR:
			_spark_streaks(root, root, 20, VFX.SIGNAL_RED, 4.5, 10.0, 0.013, 0.34)
			_sparks(root, root, 5, Color.WHITE, 2.8, 6.5, 0.024, 0.3, "HotSparks")
			_chips(root, root, 3, VFX.SIGNAL_RED, 2.6, 5.0, Vector3(0.03, 0.014, 0.042), 0.55)
			_flash(root, root, 0.13, Color.WHITE)
			var glow := _mesh(root, root, "Glow", _quad(Vector2(0.34, 0.34)),
					_sm("fx_glow.gdshader", {
						"tint": VFX.SIGNAL_RED, "intensity": 0.0, "falloff": 2.4}))
			glow.visible = false
			_light(root, root, VFX.SIGNAL_RED, 0.5, 1.4)
			root.set("light_energy", 0.8)
			root.set("glow_duration", 0.16)
			root.set("duration", 0.5)
		VFX.Surface.DIRT:
			_dust(root, root, 11, Color("#5B5245"), 0.12, 0.26, 1.0, 2.2, 0.7)
			_chips(root, root, 3, Color("#4A4136"), 1.6, 3.5, Vector3(0.03, 0.02, 0.03), 0.55)
			root.set("duration", 0.8)
	_save(name, root)


func _decal() -> void:
	var root := Node3D.new()
	root.name = "ImpactDecal"
	root.set_script(load(FX + "decal.gd"))
	root.set("duration", 8.0)
	var decal := Decal.new()
	decal.name = "Decal"
	root.add_child(decal)
	decal.owner = root
	decal.size = Vector3(0.12, 0.10, 0.12)
	decal.texture_albedo = load(TEX + "decal_impact.png")
	decal.albedo_mix = 0.92
	decal.upper_fade = 0.1
	decal.normal_fade = 0.2
	decal.modulate = Color(1, 1, 1, 1)
	decal.cull_mask = 1
	_save("impact_decal", root)


# --- Sword ------------------------------------------------------------------------------------

func _parry() -> void:
	var root := Node3D.new()
	root.name = "ParrySparks"
	root.set_script(EFFECT)
	root.set("duration", 0.38)
	_sparks(root, root, 20, Color.WHITE, 5.0, 11.0, 0.024, 0.34)
	_sparks(root, root, 10, VFX.ACID, 4.0, 8.0, 0.02, 0.3, "AcidSparks")
	var star := _mesh(root, root, "Flash", _quad(Vector2(0.3, 0.3)),
			_sm("fx_star.gdshader", {
				"tint": VFX.ACID, "intensity": 5.0, "spikes": 4.0}))
	star.visible = true
	_light(root, root, Color.WHITE, 2.4, 3.0)
	_save("parry_sparks", root)


func _heavy_hit() -> void:
	var root := Node3D.new()
	root.name = "HeavyHit"
	root.set_script(load(FX + "impact.gd"))
	root.set("duration", 0.45)
	root.set("light_energy", 3.0)
	root.set("glow_duration", 0.14)
	_sparks(root, root, 18, VFX.SIGNAL_RED, 5.0, 12.0, 0.026, 0.36)
	_sparks(root, root, 8, Color.WHITE, 4.0, 9.0, 0.02, 0.25, "HotSparks")
	var glow := _mesh(root, root, "Glow", _quad(Vector2(0.28, 0.28)),
			_sm("fx_glow.gdshader", {"tint": VFX.SIGNAL_RED, "intensity": 0.0, "falloff": 2.4}))
	glow.visible = false
	var star := _mesh(root, root, "Flash", _quad(Vector2(0.4, 0.4)),
			_sm("fx_star.gdshader", {
				"tint": Color.WHITE, "intensity": 3.2, "spikes": 4.0, "core_radius": 0.35}))
	_light(root, root, VFX.SIGNAL_RED, 3.0, 3.4)
	_save("heavy_hit", root)


func _ground_slam() -> void:
	var root := Node3D.new()
	root.name = "GroundSlam"
	root.set_script(load(FX + "slam.gd"))
	root.set("duration", 0.95)
	root.set("ring_reach", 5.5)
	_dust(root, root, 22, Color("#8C8577"), 0.18, 0.5, 1.4, 3.6, 0.9)
	_chips(root, root, 10, VFX.CONCRETE, 3.0, 7.0, Vector3(0.05, 0.03, 0.05), 0.9)
	var ring := _mesh(root, root, "Ring", _quad(Vector2(1.0, 1.0), QuadMesh.FACE_Y),
			_sm("fx_ring.gdshader", {
				"tint": Color("#E6E8E3"), "intensity": 0.9, "radius": 0.4, "thickness": 0.05}))
	ring.position = Vector3(0, 0.03, 0)
	var light := _light(root, root, Color("#CFCABC"), 1.0, 4.0)
	light.position = Vector3(0, 0.4, 0)
	_save("ground_slam", root)


func _dust_puff() -> void:
	var root := Node3D.new()
	root.name = "DustPuff"
	root.set_script(load(FX + "dust.gd"))
	root.set("duration", 0.85)
	_dust(root, root, 12, Color("#9A958A"), 0.12, 0.34, 0.7, 1.8, 0.85)
	_save("dust_puff", root)


func _splash() -> void:
	var root := Node3D.new()
	root.name = "WaterSplash"
	root.set_script(load(FX + "slam.gd"))
	root.set("duration", 0.8)
	root.set("ring_reach", 2.2)
	_streaks(root, root, 16, VFX.MARSH_TEAL, 3.0, 7.0, 0.022, 0.36)
	_mist(root, root, 8, Color("#D6ECEA"), 0.1, 0.26, 0.6, 1.6, 0.62)
	var ring := _mesh(root, root, "Ring", _quad(Vector2(0.9, 0.9), QuadMesh.FACE_Y),
			_sm("fx_ring.gdshader", {
				"tint": VFX.MARSH_TEAL, "intensity": 1.2, "radius": 0.4, "thickness": 0.06}))
	ring.position = Vector3(0, 0.02, 0)
	_save("water_splash", root)


func _explosion() -> void:
	var root := Node3D.new()
	root.name = "Explosion"
	root.set_script(load(FX + "explosion.gd"))
	root.set("duration", 2.6)
	root.set("flash_energy", 4.5)
	root.set("core_size", 1.0)
	var core := _mesh(root, root, "Core", _quad(Vector2(1.6, 1.6)),
			_sm("fx_glow.gdshader", {
				"tint": Color("#FFE7B0"), "intensity": 2.4, "falloff": 2.2}))
	core.scale = Vector3.ONE * 0.4
	var ring := _mesh(root, root, "Ring", _quad(Vector2(1.0, 1.0), QuadMesh.FACE_Y),
			_sm("fx_ring.gdshader", {
				"tint": VFX.HAZARD_YELLOW, "intensity": 1.8, "radius": 0.06, "thickness": 0.028}))
	ring.position = Vector3(0, 0.05, 0)
	var ring2 := _mesh(root, root, "Ring2", _quad(Vector2(1.0, 1.0), QuadMesh.FACE_Y),
			_sm("fx_ring.gdshader", {
				"tint": VFX.SAFETY_ORANGE, "intensity": 2.0, "radius": 0.03, "thickness": 0.02}))
	ring2.position = Vector3(0, 0.02, 0)
	# Debris: heavy chunks thrown out and falling back.
	_fx(root, root, "Debris", {
		"amount": 96, "lifetime": 1.7, "one_shot": true, "explosiveness": 0.92, "randomness": 0.5,
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "sphere_radius": 0.25,
		"direction": Vector3.UP, "spread": 78.0,
		"velocity_min": 8.0, "velocity_max": 24.0,
		"gravity": Vector3(0, -18.0, 0), "damping_min": 0.4, "damping_max": 1.2,
		"angular_min": -540.0, "angular_max": 540.0,
		"scale_min": 0.6, "scale_max": 1.5,
		"mesh": _box(Vector3(0.055, 0.035, 0.05)),
		"material": _std(VFX.GRAPHITE, 0.6, 0.5, Color("#FF6A1A"), 0.6),
		"ramp": _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)], [0.0, 0.7, 1.0]),
	})
	# Hot shards that streak away from the fireball.
	_fx(root, root, "Shards", {
		"amount": 44, "lifetime": 1.2, "one_shot": true, "explosiveness": 0.9, "randomness": 0.6,
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "sphere_radius": 0.2,
		"direction": Vector3.UP, "spread": 80.0, "velocity_min": 12.0, "velocity_max": 30.0,
		"gravity": Vector3(0, -9.8, 0), "damping_min": 0.3, "damping_max": 1.0,
		"scale_min": 0.5, "scale_max": 1.3,
		"align": GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY,
		"mesh": _quad(Vector2(0.02, 0.45)),
		"material": _sm("fx_streak.gdshader", {
			"tint": VFX.SAFETY_ORANGE, "intensity": 5.5, "head_falloff": 1.4}),
		"ramp": _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 1.0]),
		"emitting": false,
	})
	# Flash card burst at t=0.
	_fx(root, root, "Flash", {
		"amount": 8, "lifetime": 0.12, "one_shot": true, "explosiveness": 1.0,
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "sphere_radius": 0.4,
		"velocity_min": 0.5, "velocity_max": 1.5, "gravity": Vector3.ZERO,
		"scale_min": 0.8, "scale_max": 1.8,
		"mesh": _quad(Vector2(0.9, 0.9)),
		"material": _sm("fx_star.gdshader", {
			"tint": VFX.SAFETY_ORANGE, "intensity": 6.0, "spikes": 4.0, "reach": 1.0}),
		"ramp": _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 1.0]),
		"angle_min": 0.0, "angle_max": 360.0,
	})
	# A low metal-grey dust sheet that lingers after the light is gone.
	_fx(root, root, "Smoke", {
		"amount": 30, "lifetime": 2.2, "one_shot": true, "explosiveness": 0.5, "randomness": 0.5,
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "sphere_radius": 0.5,
		"direction": Vector3.UP, "spread": 55.0, "velocity_min": 1.2, "velocity_max": 4.5,
		"gravity": Vector3(0, 0.35, 0), "damping_min": 0.8, "damping_max": 1.8,
		"scale_min": 0.7, "scale_max": 1.9, "angle_min": 0.0, "angle_max": 360.0,
		"mesh": _quad(Vector2(0.9, 0.9)),
		"material": _sm("fx_soft.gdshader", {
			"tint": Color("#5A5C5E"), "intensity": 0.9, "edge_softness": 0.7, "inner_line": 0.0,
			"near_fade": 2.0}),
		"ramp": _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)],
				[0.0, 0.15, 1.0]),
	})
	var light := _light(root, root, Color("#FFF2D6"), 4.5, 9.0)
	light.position = Vector3(0, 1.2, 0)
	_save("explosion", root)


# --- Weapon barrel state ----------------------------------------------------------------------

func _weapon_fx() -> void:
	var root := Node3D.new()
	root.name = "WeaponFX"
	root.set_script(load(FX + "weapon_fx.gd"))
	_fx(root, root, "Smoke", {
		"amount": 18, "lifetime": 1.1, "one_shot": false, "randomness": 0.6, "preprocess": 0.0,
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "sphere_radius": 0.015,
		"direction": Vector3.UP, "spread": 28.0, "velocity_min": 0.25, "velocity_max": 0.7,
		"gravity": Vector3(0, 0.55, 0), "damping_min": 0.4, "damping_max": 0.9,
		"scale_min": 0.5, "scale_max": 1.1, "angle_min": 0.0, "angle_max": 360.0,
		"mesh": _quad(Vector2(0.07, 0.07)),
		"material": _sm("fx_soft.gdshader", {
			"tint": Color("#9AA0A4"), "intensity": 0.85, "edge_softness": 0.75, "near_fade": 0.5}),
		"ramp": _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0)],
				[0.0, 0.2, 1.0]),
		"emitting": false,
	})
	var haze := _node(root, root, "Haze", Node3D.new())
	haze.visible = false
	for i in 3:
		var quad := _mesh(root, haze, "Haze%d" % i, _quad(Vector2(0.30, 0.55)),
				_sm("fx_heat_haze.gdshader", {
					"strength": 0.007, "speed": 7.0 + i * 1.5, "density": 0.0, "alpha": 0.7}))
		quad.position = Vector3(0.0, 0.18 + i * 0.07, 0.0)
	_save("weapon_fx", root)


func _sword_trail() -> void:
	var root := Node3D.new()
	root.name = "SwordTrail"
	root.set_script(load(FX + "sword_trail.gd"))
	_save("sword_trail", root)


# --- Screen effects ---------------------------------------------------------------------------

func _screen_fx() -> void:
	var root := CanvasLayer.new()
	root.name = "ScreenFX"
	root.layer = 5
	root.set_script(load("res://scripts/vfx/screen_fx.gd"))
	_rect(root, root, "Damage", "screen_damage.gdshader", {})
	_copy(root, root, "CopyAds")
	_rect(root, root, "Ads", "screen_ads.gdshader", {})
	_copy(root, root, "CopySlow")
	_rect(root, root, "Timeslow", "screen_timeslow.gdshader", {})
	_copy(root, root, "CopyGlitch")
	_rect(root, root, "Glitch", "screen_glitch.gdshader", {})
	_rect(root, root, "LowHealth", "screen_low_health.gdshader", {})
	_rect(root, root, "Extract", "screen_extract.gdshader", {})
	_save("screen_fx", root)


func _rect(root: Node, parent: Node, name: String, shader: String, params: Dictionary) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = name
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1, 1, 1, 1)
	rect.material = _sm(shader, params)
	rect.visible = false
	parent.add_child(rect)
	rect.owner = root
	return rect


func _copy(root: Node, parent: Node, name: String) -> BackBufferCopy:
	var copy := BackBufferCopy.new()
	copy.name = name
	copy.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	copy.rect = Rect2(0, 0, 1920, 1080)
	parent.add_child(copy)
	copy.owner = root
	return copy


# --- Ambient fields ---------------------------------------------------------------------------

## `glow` makes the field additive (embers), `still` pins it in place (ceiling dust),
## `falling` gives a strong downward pull (rain), `drift` sweeps it horizontally (spray).
func _ambient(name: String, amount: int, tint: Color, alpha: float, size_min: float, size_max: float,
		box: Vector3, lifetime: float, glow := false, still := false, falling := false,
		drift := false) -> void:
	var root := Node3D.new()
	root.name = "AmbientField"
	root.set_script(load(FX + "ambient_field.gd"))
	root.set("box", box)
	root.set("snap", 2.0 if not still else 0.0)
	root.set("follow_offset", Vector3(0, box.y * 0.5, 0))
	var props := {
		"amount": amount, "lifetime": lifetime, "one_shot": false, "randomness": 0.6,
		"explosiveness": 0.0,
		"preprocess": minf(lifetime, 4.0),
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_BOX, "box_extents": box,
		"local_coords": false, "aabb": Vector3(box.x, box.y * 3.0, box.z),
		"emitting": true, "scale_min": 1.0, "scale_max": 1.0,
	}
	if drift:
		props["direction"] = Vector3(1, -0.15, 0.2)
		props["spread"] = 12.0
		props["velocity_min"] = 7.0
		props["velocity_max"] = 13.0
		props["gravity"] = Vector3(0, -1.2, 0)
		props["align"] = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		props["mesh"] = _quad(Vector2(0.01, 0.32))
		props["material"] = _sm("fx_streak.gdshader", {
			"tint": tint, "intensity": 1.3, "head_falloff": 1.2, "width_softness": 0.8})
	elif falling:
		props["direction"] = Vector3(0.12, -1, 0.05)
		props["spread"] = 6.0
		props["velocity_min"] = 22.0
		props["velocity_max"] = 30.0
		props["gravity"] = Vector3(0, -9.8, 0)
		props["align"] = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
		props["mesh"] = _quad(Vector2(0.008, 0.42))
		props["material"] = _sm("fx_streak.gdshader", {
			"tint": tint, "intensity": 1.6, "head_falloff": 1.4, "width_softness": 0.9})
	elif glow:
		props["direction"] = Vector3.UP
		props["spread"] = 35.0
		props["velocity_min"] = 0.08
		props["velocity_max"] = 0.35
		props["gravity"] = Vector3(0.1, 0.22, 0.05)
		props["turbulence"] = 0.6
		props["mesh"] = _quad(Vector2(size_min, size_max))
		props["material"] = _sm("fx_spark.gdshader", {
			"tint": tint, "intensity": 2.4, "edge_softness": 0.55, "core": 1.2})
		props["ramp"] = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.0)],
				[0.0, 0.25, 1.0])
	else:
		props["direction"] = Vector3.UP
		props["spread"] = 180.0 if not still else 8.0
		props["velocity_min"] = 0.04 if not falling else 0.05
		props["velocity_max"] = 0.18
		props["gravity"] = Vector3(0.02, -0.03 if not still else -0.12, 0.01)
		props["turbulence"] = 0.25
		props["mesh"] = _quad(Vector2(size_min, size_max))
		props["material"] = _sm("fx_soft.gdshader", {
			"tint": tint, "intensity": 1.0, "edge_softness": 0.6,
			"inner_line": 0.0 if alpha < 0.2 else 0.02, "near_fade": 1.6})
		props["ramp"] = _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, alpha), Color(1, 1, 1, 0.0)],
				[0.0, 0.2, 1.0])
	_fx(root, root, "Field", props)
	_save(name, root)


func _airship_wash() -> void:
	var root := Node3D.new()
	root.name = "AirshipWash"
	root.set_script(load(FX + "airship_wash.gd"))
	_fx(root, root, "Wash", {
		"amount": 120, "lifetime": 1.0, "one_shot": false, "randomness": 0.5, "preprocess": 1.0,
		"explosiveness": 0.0,
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_RING,
		"ring_radius": 0.9, "ring_inner_radius": 0.3, "ring_axis": Vector3.UP,
		"direction": Vector3.DOWN, "spread": 14.0,
		"velocity_min": 7.0, "velocity_max": 13.0,
		"gravity": Vector3(0, -3.0, 0), "damping_min": 0.4, "damping_max": 1.2,
		"scale_min": 0.5, "scale_max": 1.5, "angle_min": 0.0, "angle_max": 360.0,
		"mesh": _quad(Vector2(0.5, 0.5)),
		"material": _sm("fx_soft.gdshader", {
			"tint": Color("#D4E4EA"), "intensity": 1.7, "edge_softness": 0.75, "near_fade": 1.2}),
		"ramp": _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)],
				[0.0, 0.25, 1.0]),
		"emitting": true,
	})
	var haze := _node(root, root, "Haze", Node3D.new())
	for i in 2:
		var quad := _mesh(root, haze, "Haze%d" % i, _quad(Vector2(1.4, 2.2)),
				_sm("fx_heat_haze.gdshader", {
					"strength": 0.009, "speed": 6.0 + i * 2.0, "density": 0.6, "alpha": 0.5}))
		quad.position = Vector3(0, -1.4 - i * 0.8, 0)
	var light := _light(root, root, Color("#7FC8D8"), 2.4, 9.0)
	light.position = Vector3(0, -0.8, 0)
	light.visible = true
	_save("airship_wash", root)


func _freefall() -> void:
	var root := Node3D.new()
	root.name = "Freefall"
	root.set_script(load(FX + "freefall.gd"))
	_fx(root, root, "Streaks", {
		"amount": 110, "lifetime": 0.34, "one_shot": false, "randomness": 0.7,
		"preprocess": 0.4, "explosiveness": 0.0, "shape": ParticleProcessMaterial.EMISSION_SHAPE_BOX,
		"box_extents": Vector3(5.0, 3.5, 3.0),
		"direction": Vector3(0, 0, 1), "spread": 5.0,
		"velocity_min": 38.0, "velocity_max": 70.0, "gravity": Vector3.ZERO,
		"scale_min": 0.6, "scale_max": 1.4,
		"align": GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY,
		"mesh": _quad(Vector2(0.012, 2.4)),
		"material": _sm("fx_streak.gdshader", {
			"tint": Color("#CFE2E9"), "intensity": 2.2, "head_falloff": 1.2,
			"width_softness": 0.65}),
		"ramp": _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.0)],
				[0.0, 0.4, 1.0]),
		"aabb": Vector3(12, 10, 20), "emitting": false,
	})
	_fx(root, root, "Grit", {
		"amount": 50, "lifetime": 0.5, "one_shot": false, "randomness": 0.8,
		"preprocess": 0.4, "explosiveness": 0.0, "shape": ParticleProcessMaterial.EMISSION_SHAPE_BOX,
		"box_extents": Vector3(4.0, 3.0, 3.0),
		"direction": Vector3(0, 0, 1), "spread": 14.0,
		"velocity_min": 30.0, "velocity_max": 60.0, "gravity": Vector3.ZERO,
		"scale_min": 0.5, "scale_max": 1.2,
		"mesh": _quad(Vector2(0.02, 0.02)),
		"material": _sm("fx_spark.gdshader", {
			"tint": Color("#D9E6EA"), "intensity": 1.6, "edge_softness": 0.6}),
		"ramp": _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0)],
				[0.0, 0.3, 1.0]),
		"aabb": Vector3(12, 10, 20), "emitting": false,
	})
	_save("freefall", root)


func _bomb_glow() -> void:
	var root := Node3D.new()
	root.name = "BombGlow"
	root.set_script(load(FX + "bomb_glow.gd"))
	var halo := _mesh(root, root, "Halo", _quad(Vector2(1.5, 1.5)),
			_sm("fx_bomb_glow.gdshader", {
				"tint": Color("#3FC2EB"), "intensity": 1.2, "pulse_speed": 3.2,
				"pulse_depth": 0.45, "falloff": 2.2, "ring": 0.0}))
	halo.position = Vector3(0, 0.35, 0)
	var light := _light(root, root, Color("#3FC2EB"), 1.5, 4.0)
	light.position = Vector3(0, 0.3, 0)
	_save("bomb_glow", root)


# --- Node helpers -----------------------------------------------------------------------------

func _node(root: Node, parent: Node, name: String, node: Node) -> Node:
	node.name = name
	parent.add_child(node)
	node.owner = root
	return node


func _mesh(root: Node, parent: Node, name: String, mesh: Mesh, material: Material,
		position := Vector3.ZERO, rotation := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = material
	mi.position = position
	mi.rotation = rotation
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.owner = root
	return mi


func _light(root: Node, parent: Node, color: Color, energy: float, range_m: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_m
	light.shadow_enabled = false
	light.visible = false
	parent.add_child(light)
	light.owner = root
	return light


## Short white star card: the two-frame "punch" that sells a hit before the sparks read.
func _flash(root: Node, parent: Node, size: float, tint: Color) -> MeshInstance3D:
	var flash := _mesh(root, parent, "Flash", _quad(Vector2(size, size)),
			_sm("fx_star.gdshader", {
				"tint": tint, "intensity": 3.2, "spikes": 4.0, "core_radius": 0.26,
				"spike_sharpness": 5.0, "reach": 1.0}))
	flash.visible = false
	return flash


func _fx(root: Node, parent: Node, name: String, p: Dictionary) -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.name = name
	parent.add_child(node)
	node.owner = root
	node.amount = int(p.get("amount", 10))
	node.lifetime = float(p.get("lifetime", 0.5))
	node.one_shot = bool(p.get("one_shot", true))
	node.explosiveness = float(p.get("explosiveness", 1.0))
	node.randomness = float(p.get("randomness", 0.2))
	node.local_coords = bool(p.get("local_coords", false))
	node.preprocess = float(p.get("preprocess", 0.0))
	node.emitting = bool(p.get("emitting", false))
	node.transform_align = p.get("align", GPUParticles3D.TRANSFORM_ALIGN_DISABLED)
	node.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	var aabb: Vector3 = p.get("aabb", Vector3(8, 8, 8))
	node.visibility_aabb = AABB(-aabb, aabb * 2.0)
	node.process_material = _pmat(p)
	node.draw_pass_1 = p["mesh"]
	if p.has("material"):
		node.material_override = p["material"]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _pmat(p: Dictionary) -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = p.get("shape", ParticleProcessMaterial.EMISSION_SHAPE_BOX)
	m.emission_box_extents = p.get("box_extents", Vector3(0.01, 0.01, 0.01))
	m.emission_sphere_radius = float(p.get("sphere_radius", 0.01))
	m.emission_ring_radius = float(p.get("ring_radius", 1.0))
	m.emission_ring_inner_radius = float(p.get("ring_inner_radius", 0.0))
	m.emission_ring_axis = p.get("ring_axis", Vector3(0, 1, 0))
	m.direction = p.get("direction", Vector3.UP)
	m.spread = float(p.get("spread", 45.0))
	m.initial_velocity_min = float(p.get("velocity_min", 1.0))
	m.initial_velocity_max = float(p.get("velocity_max", 3.0))
	m.gravity = p.get("gravity", Vector3(0, -9.8, 0))
	m.damping_min = float(p.get("damping_min", 0.0))
	m.damping_max = float(p.get("damping_max", 0.0))
	m.scale_min = float(p.get("scale_min", 1.0))
	m.scale_max = float(p.get("scale_max", 1.0))
	m.angle_min = float(p.get("angle_min", 0.0))
	m.angle_max = float(p.get("angle_max", 0.0))
	m.angular_velocity_min = float(p.get("angular_min", 0.0))
	m.angular_velocity_max = float(p.get("angular_max", 0.0))
	m.particle_flag_align_y = bool(p.get("align_y", false))
	m.turbulence_enabled = p.get("turbulence", 0.0) > 0.0
	m.turbulence_noise_strength = float(p.get("turbulence", 0.0))
	m.turbulence_noise_scale = 2.0
	m.turbulence_noise_speed = Vector3(0.1, 0.05, 0.1)
	if p.has("ramp"):
		m.color_ramp = p["ramp"]
	if p.has("initial_ramp"):
		m.color_initial_ramp = p["initial_ramp"]
	if p.has("scale_curve"):
		m.scale_curve = p["scale_curve"]
	return m


## Particle helpers shared by the impact scenes: all emit along local +Y (the surface normal).
func _sparks(root: Node, parent: Node, amount: int, tint: Color, vmin: float, vmax: float,
		size: float, lifetime: float, node_name := "Sparks") -> GPUParticles3D:
	return _fx(root, parent, node_name, {
		"amount": amount, "lifetime": lifetime, "one_shot": true, "explosiveness": 1.0,
		"randomness": 0.6, "shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE,
		"sphere_radius": 0.03, "direction": Vector3.UP, "spread": 52.0,
		"velocity_min": vmin, "velocity_max": vmax,
		"gravity": Vector3(0, -9.8, 0), "damping_min": 1.0, "damping_max": 2.5,
		"scale_min": 0.6, "scale_max": 1.4,
		"mesh": _quad(Vector2(size, size)),
		"material": _sm("fx_spark.gdshader", {
			"tint": tint, "intensity": 4.5, "edge_softness": 0.25, "core": 0.5}),
		"ramp": _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)],
				[0.0, 0.55, 1.0]),
	})


## Radiating hot lines: what makes a hit read at a distance. Aligned along velocity.
func _spark_streaks(root: Node, parent: Node, amount: int, tint: Color, vmin: float, vmax: float,
		width: float, lifetime: float) -> GPUParticles3D:
	return _fx(root, parent, "SparkStreaks", {
		"amount": amount, "lifetime": lifetime, "one_shot": true, "explosiveness": 1.0,
		"randomness": 0.5, "shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE,
		"sphere_radius": 0.02, "direction": Vector3.UP, "spread": 62.0,
		"velocity_min": vmin, "velocity_max": vmax,
		"gravity": Vector3(0, -9.8, 0), "damping_min": 0.5, "damping_max": 1.5,
		"scale_min": 0.7, "scale_max": 1.4,
		"align": GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY,
		"mesh": _quad(Vector2(width, width * 14.0)),
		"material": _sm("fx_streak.gdshader", {
			"tint": tint, "intensity": 4.5, "head_falloff": 1.8, "width_softness": 0.9}),
		"ramp": _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)],
				[0.0, 0.5, 1.0]),
	})


func _streaks(root: Node, parent: Node, amount: int, tint: Color, vmin: float, vmax: float,
		size: float, lifetime: float) -> GPUParticles3D:
	return _fx(root, parent, "Streaks", {
		"amount": amount, "lifetime": lifetime, "one_shot": true, "explosiveness": 1.0,
		"randomness": 0.5, "shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE,
		"sphere_radius": 0.03, "direction": Vector3.UP, "spread": 42.0,
		"velocity_min": vmin, "velocity_max": vmax,
		"gravity": Vector3(0, -9.8, 0), "damping_min": 0.5, "damping_max": 1.5,
		"scale_min": 0.7, "scale_max": 1.5,
		"align": GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY,
		"mesh": _quad(Vector2(size, size * 9.0)),
		"material": _sm("fx_streak.gdshader", {
			"tint": tint, "intensity": 2.2, "head_falloff": 1.4, "width_softness": 0.9}),
		"ramp": _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 1.0]),
	})


func _chips(root: Node, parent: Node, amount: int, color: Color, vmin: float, vmax: float,
		size: Vector3, lifetime: float) -> GPUParticles3D:
	return _fx(root, parent, "Chips", {
		"amount": amount, "lifetime": lifetime, "one_shot": true, "explosiveness": 1.0,
		"randomness": 0.5, "shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE,
		"sphere_radius": 0.02, "direction": Vector3.UP, "spread": 48.0,
		"velocity_min": vmin, "velocity_max": vmax,
		"gravity": Vector3(0, -9.8, 0),
		"angular_min": -420.0, "angular_max": 420.0,
		"scale_min": 0.7, "scale_max": 1.3,
		"mesh": _box(size),
		"material": _std(color, 0.2, 0.55),
		"ramp": _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)],
				[0.0, 0.8, 1.0]),
	})


func _shreds(root: Node, parent: Node, amount: int, color: Color, size: float,
		lifetime: float) -> GPUParticles3D:
	return _fx(root, parent, "Shreds", {
		"amount": amount, "lifetime": lifetime, "one_shot": true, "explosiveness": 1.0,
		"randomness": 0.7, "shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE,
		"sphere_radius": 0.05, "direction": Vector3.UP, "spread": 62.0,
		"velocity_min": 1.5, "velocity_max": 4.5,
		"gravity": Vector3(0, -4.0, 0), "damping_min": 1.2, "damping_max": 2.4,
		"angular_min": -720.0, "angular_max": 720.0,
		"scale_min": 0.6, "scale_max": 1.4,
		"mesh": _box(Vector3(size, 0.008, size * 0.55)),
		"material": _std(color, 0.0, 0.8),
		"ramp": _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)],
				[0.0, 0.8, 1.0]),
	})


func _dust(root: Node, parent: Node, amount: int, tint: Color, size_min: float, size_max: float,
		vmin: float, vmax: float, lifetime: float) -> GPUParticles3D:
	return _fx(root, parent, "Dust", {
		"amount": amount, "lifetime": lifetime, "one_shot": true, "explosiveness": 0.9,
		"randomness": 0.7, "shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE,
		"sphere_radius": 0.08, "direction": Vector3.UP, "spread": 68.0,
		"velocity_min": vmin, "velocity_max": vmax,
		"gravity": Vector3(0, -1.4, 0), "damping_min": 0.8, "damping_max": 2.0,
		"scale_min": 0.6, "scale_max": 1.3, "angle_min": 0.0, "angle_max": 360.0,
		"mesh": _quad(Vector2(size_min, size_max)),
		"material": _sm("fx_soft.gdshader", {
			"tint": tint, "intensity": 1.0, "edge_softness": 0.7, "near_fade": 0.8}),
		"ramp": _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.0)],
				[0.0, 0.18, 1.0]),
	})


func _mist(root: Node, parent: Node, amount: int, tint: Color, size_min: float, size_max: float,
		vmin: float, vmax: float, lifetime: float) -> GPUParticles3D:
	return _fx(root, parent, "Mist", {
		"amount": amount, "lifetime": lifetime, "one_shot": true, "explosiveness": 0.9,
		"randomness": 0.7, "shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE,
		"sphere_radius": 0.06, "direction": Vector3.UP, "spread": 70.0,
		"velocity_min": vmin, "velocity_max": vmax,
		"gravity": Vector3(0, -0.8, 0), "damping_min": 1.5, "damping_max": 3.0,
		"scale_min": 0.7, "scale_max": 1.6, "angle_min": 0.0, "angle_max": 360.0,
		"mesh": _quad(Vector2(size_min, size_max)),
		"material": _sm("fx_soft.gdshader", {
			"tint": tint, "intensity": 1.1, "edge_softness": 0.85, "near_fade": 0.8}),
		"ramp": _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.0)],
				[0.0, 0.22, 1.0]),
	})


func _quad(size: Vector2, orientation := QuadMesh.FACE_Z) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.orientation = orientation
	mesh.subdivide_width = 0
	mesh.subdivide_depth = 0
	return mesh


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _std(albedo: Color, metallic := 0.0, roughness := 0.6, emission := Color.BLACK,
		emission_energy := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


func _sm(shader: String, params: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADERS + shader)
	mat.resource_local_to_scene = true
	for key in params:
		mat.set_shader_parameter(key, params[key])
	return mat


func _ramp(colors: Array, offsets: Array) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(colors)
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	tex.width = 128
	return tex


func _save(name: String, root: Node) -> void:
	var scene := PackedScene.new()
	var err := scene.pack(root)
	if err != OK:
		push_error("build_vfx: pack failed for %s (%d)" % [name, err])
		failures += 1
		root.free()
		return
	err = ResourceSaver.save(scene, OUT + name + ".tscn")
	if err != OK:
		push_error("build_vfx: save failed for %s (%d)" % [name, err])
		failures += 1
	root.free()


# --- Impact decal texture ---------------------------------------------------------------------

## 128x128 RGBA scorch: dark irregular centre, a punched-out core, and paint chips thrown around
## the rim. Alpha comes from the texture, so the decal paints only the mark.
func _write_decal_texture() -> void:
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x445658
	var chips: Array[Vector3] = []
	for i in 14:
		var angle := rng.randf() * TAU
		var dist := rng.randf_range(0.30, 0.48)
		chips.append(Vector3(cos(angle) * dist + 0.5, sin(angle) * dist + 0.5, rng.randf_range(1.5, 4.0)))
	for y in size:
		for x in size:
			var u := (float(x) + 0.5) / size
			var v := (float(y) + 0.5) / size
			var dx := u - 0.5
			var dy := v - 0.5
			var r := sqrt(dx * dx + dy * dy)
			var angle := atan2(dy, dx)
			# Ragged core: radius modulated by a few harmonics.
			var edge := 0.27 + 0.05 * sin(angle * 5.0 + 1.2) + 0.03 * sin(angle * 9.0 - 0.4)
			var core := 1.0 - smoothstep(edge * 0.55, edge, r)
			var ring := smoothstep(edge * 0.95, edge * 1.05, r) * (1.0 - smoothstep(edge * 1.1, edge * 1.35, r))
			var chip := 0.0
			for c in chips:
				var cd := Vector2(u - c.x, v - c.y).length()
				var cw := c.z / size * 2.4
				if absf(u - c.x) < cw and absf(v - c.y) < cw:
					chip = maxf(chip, 0.85)
			var a := maxf(core * 0.92, maxf(ring * 0.45, chip))
			# Punch the bullet hole through the middle.
			var hole := 1.0 - smoothstep(0.045, 0.075, r)
			a *= 1.0 - hole
			var dark := Color("#111214")
			var soot := Color("#2A2B2D")
			var colour := dark.lerp(soot, clampf(r * 1.6, 0.0, 1.0))
			colour = colour.lerp(Color("#C9C6BC"), chip * 0.9)
			img.set_pixel(x, y, Color(colour.r, colour.g, colour.b, clampf(a, 0.0, 1.0)))
	var path := TEX + "decal_impact.png"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEX))
	var err := img.save_png(ProjectSettings.globalize_path(path))
	if err != OK:
		push_error("build_vfx: decal texture failed (%d)" % err)
		failures += 1
