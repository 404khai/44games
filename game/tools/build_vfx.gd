## Bootstraps every VFX scene in scenes/vfx/ and the impact decal textures in assets/vfx/textures/.
## Run: tools/run_tool.sh build_vfx
##
## After bootstrapping, the .tscn files are the source of truth: tweak them in the editor and mirror
## real changes in docs/style-guide.md §7. Two things are NOT free to tweak without also updating
## the budget table:
##  - the `amount` numbers below (they are the per-effect particle counts in reports/CAPY-56.md and
##    the ceilings tests/vfx_smoke.gd enforces);
##  - the frame staging. Every flash, ring and smoke delay is a frame count from scripts/vfx/
##    vfx_timing.gd, which tools/vfx_timing_capture.gd measures back out of rendered pixels.
##
## Spark and debris bodies use shader_type particles (assets/vfx/shaders/fx_spark_body,
## fx_debris_body) so they can bounce off the surface, cool through the blackbody ramp and tumble
## in flight; ParticleProcessMaterial cannot do any of those.
extends RefCounted

const OUT := "res://scenes/vfx/"
const SHADERS := "res://assets/vfx/shaders/"
const TEX := "res://assets/vfx/textures/"
const FX := "res://scripts/vfx/fx/"
const EFFECT := preload("res://scripts/vfx/vfx_effect.gd")
const TIMING := preload("res://scripts/vfx/vfx_timing.gd")

var failures := 0


func run() -> int:
	_write_decal_texture()
	_write_glass_texture()
	_muzzle("muzzle_flash_pistol", VFX.Weapon.PISTOL)
	_muzzle("muzzle_flash_rifle", VFX.Weapon.RIFLE)
	_shell()
	_impact("impact_metal", VFX.Surface.METAL)
	_impact("impact_concrete", VFX.Surface.CONCRETE)
	_impact("impact_glass", VFX.Surface.GLASS)
	_impact("impact_flesh", VFX.Surface.FLESH)
	_impact("impact_puddle", VFX.Surface.PUDDLE)
	_impact("impact_foliage", VFX.Surface.FOLIAGE)
	_impact("impact_armor", VFX.Surface.ARMOR)
	_impact("impact_dirt", VFX.Surface.DIRT)
	_decal()
	_decal_glass()
	_tracer("tracer_rifle", VFX.Weapon.RIFLE)
	_tracer("tracer_pistol", VFX.Weapon.PISTOL)
	_parry()
	_heavy_hit()
	_ground_slam()
	_dust_puff()
	_splash()
	_explosion()
	_weapon_fx()
	_sword_whiff()
	_sword_trail()
	_screen_fx()
	_ambient("ambient_motes", 90, Color("#A9C4D3"), 0.07, 0.04, 0.10, Vector3(14, 5, 14), 9.0)
	_ambient("ambient_ash", 70, Color("#6B7177"), 0.22, 0.025, 0.06, Vector3(12, 6, 12), 7.0)
	_ambient("ambient_embers", 26, Color("#FF6A1A"), 0.0, 0.014, 0.03, Vector3(3, 2.5, 3), 2.4, true)
	_ambient("ambient_ceiling_dust", 40, Color("#D9DCD6"), 0.13, 0.012, 0.03, Vector3(10, 0.2, 10), 6.0, false, true)
	_ambient("ambient_rain", 560, Color("#A9C4D3"), 0.16, 0.01, 0.02, Vector3(9, 0.5, 9), 1.15, false, false, true)
	_ambient("ambient_spray", 220, Color("#A9C4D3"), 0.14, 0.01, 0.02, Vector3(9, 4.0, 9), 1.4, false, false, false, true)
	_airship_wash()
	_freefall()
	_bomb_glow()
	print("vfx scenes written, failures: %d" % failures)
	return failures


# --- Weapons ----------------------------------------------------------------------------------

## Pistol: acid 4-spike star. Rifle: wider orange 6-spike star with a longer barrel streak and a
## hotter light, because a rifle flash is a bigger event than a pistol's.
func _muzzle(name: String, kind: VFX.Weapon) -> void:
	var rifle := kind == VFX.Weapon.RIFLE
	var tint := VFX.SAFETY_ORANGE if rifle else VFX.ACID
	var light_tint := Color("#FFC98A") if rifle else Color("#E9FFB0")
	var root := Node3D.new()
	root.name = name
	root.set_script(load(FX + "muzzle_flash.gd"))
	root.set("duration", TIMING.frames(TIMING.FLASH_CONE_FRAMES + TIMING.MUZZLE_SMOKE_FRAMES))
	root.set("light_energy", 16.0 if rifle else 10.0)
	root.set("light_frames", float(TIMING.FLASH_LIGHT_FRAMES))
	root.set("core_collapse", 0.42)
	var flash := _node(root, root, "Flash", Node3D.new())
	var core_size := 0.62 if rifle else 0.42
	# The saturated core: white, clipped well past 1.0, collapsing as it dies.
	_mesh(root, flash, "FlashCore", _quad(Vector2(core_size * 0.62, core_size * 0.62)),
			_sm("fx_star.gdshader", {
				"tint": Color.WHITE, "intensity": 10.5, "spikes": 0.0, "core_radius": 0.52,
				"reach": 0.62, "hot": 1.0, "corona": 1.3}))
	# The star: the weapon's signal colour, hard edges, held one frame past the core.
	_mesh(root, flash, "Star", _quad(Vector2(core_size, core_size)),
			_sm("fx_star.gdshader", {
				"tint": tint, "intensity": 7.5, "spikes": 6.0 if rifle else 4.0,
				"spike_sharpness": 6.5, "core_radius": 0.16, "reach": 1.0, "hot": 0.75,
				"corona": 1.1,
				"stretch": Vector2(1.3, 1.0) if rifle else Vector2(1.0, 1.0)}))
	_mesh(root, flash, "Cross", _quad(Vector2(core_size * 0.8, core_size * 0.8)),
			_sm("fx_star.gdshader", {
				"tint": Color.WHITE, "intensity": 4.0, "spikes": 4.0, "spike_sharpness": 5.0,
				"core_radius": 0.14, "reach": 0.85, "hot": 0.9,
				"stretch": Vector2(0.5, 1.7)}), Vector3(0, 0, 0.012), Vector3(0, 0, 0.785))
	var streak_len := 0.62 if rifle else 0.36
	var cone := CylinderMesh.new()
	cone.top_radius = 0.13 if rifle else 0.085
	cone.bottom_radius = 0.012
	cone.height = streak_len
	cone.radial_segments = 10
	cone.rings = 1
	var cone_mesh := _mesh(root, flash, "Cone", cone,
			_sm("fx_cone.gdshader", {
				"tint": tint, "intensity": 2.2, "falloff": 2.6, "rim": 0.85}),
			Vector3(0, streak_len * 0.5, 0))
	cone_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A few hot cards spinning inside the star: the combustion flicker that keeps two frames from
	# looking like a static sprite.
	_fx(root, root, "Flicker", {
		"amount": 3, "lifetime": 0.05, "one_shot": true, "explosiveness": 1.0, "randomness": 1.0,
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE, "sphere_radius": 0.01,
		"velocity_min": 0.0, "velocity_max": 0.0, "gravity": Vector3.ZERO,
		"scale_min": 0.7 if rifle else 0.55, "scale_max": 1.0 if rifle else 0.8,
		"mesh": _quad(Vector2(core_size * 0.8, core_size * 0.8)),
		"material": _sm("fx_star.gdshader", {
			"tint": tint, "intensity": 8.0, "spikes": 4.0, "core_radius": 0.24, "reach": 0.9,
			"hot": 0.85}),
		"ramp": _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 1.0]),
		"angle_min": 0.0, "angle_max": 360.0,
	})
	# Burning powder thrown down the barrel line: streak sparks with mass, not a glow blob.
	_spark_body(root, root, "Powder", {
		"amount": 10 if rifle else 6,
		"lifetime": TIMING.frames(8),
		"speed_min": 5.0, "speed_max": 12.0 if rifle else 9.0,
		"spread_deg": 26.0, "scale_min": 0.5, "scale_max": 1.1,
		"gravity": Vector3(0, -6.0, 0), "drag": 4.5, "restitution": 0.1,
		"tint": tint, "hot_colour": Color(1.0, 0.95, 0.8),
		"mesh": _quad(Vector2(0.012, 0.12)),
		"material": _sm("fx_streak.gdshader", {
			"tint": tint, "intensity": 5.0, "head_falloff": 2.2, "width_softness": 0.9,
			"head_cap": 0.3}),
		"aabb": Vector3(3, 3, 3),
	})
	# The wisp: starts the frame after the light is out, drifts, and is gone in three quarters of a
	# second. This is what keeps the flash from being the only thing that happened.
	_smoke(root, root, "Smoke", {
		"amount": 8 if rifle else 5,
		"lifetime": TIMING.frames(TIMING.MUZZLE_SMOKE_FRAMES),
		"spawn_delay": TIMING.frames(TIMING.MUZZLE_SMOKE_DELAY_FRAMES),
		"velocity_min": 0.35, "velocity_max": 1.1, "spread_deg": 30.0,
		"direction": Vector3.UP, "gravity": Vector3(0, 0.5, 0), "drag": 1.6,
		"size_min": 0.05, "size_max": 0.16, "scale_min": 0.5, "scale_max": 1.5,
		"tint": Color("#B9BDBB"), "alpha": 0.34, "lit": 0.0,
		"aabb": Vector3(1.6, 1.6, 1.6),
	})
	var light := OmniLight3D.new()
	light.name = "Light"
	root.add_child(light)
	light.owner = root
	light.light_color = light_tint
	light.light_energy = 16.0 if rifle else 10.0
	light.omni_range = 9.0 if rifle else 7.0
	light.light_specular = 0.6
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
	root.set("visual_speed", 460.0 if rifle else 300.0)
	root.set("width", 0.024 if rifle else 0.013)
	root.set("tail_seconds", TIMING.frames(TIMING.TRACER_TAIL_FRAMES))
	root.set("intensity", 5.0 if rifle else 2.4)
	var mat := _sm("fx_streak.gdshader", {
		"tint": VFX.HAZARD_YELLOW if rifle else Color("#FFE9A8"),
		"intensity": 5.0 if rifle else 2.4,
		"head_falloff": 2.4,
		"width_softness": 0.8,
		"head_cap": 0.22,
		"hot_head": 1.0,
		"fog_halo": 1.2})
	for i in 3:
		var quad := _quad(Vector2(0.024 if rifle else 0.013, 1.0))
		var mi := _mesh(root, root, "Quad%d" % i, quad, mat)
		mi.rotation.y = TAU * float(i) / 3.0
	_save(name, root)


# --- Impacts ----------------------------------------------------------------------------------

## One scene per surface. The shared beat is one frame of flash; the character is the debris.
func _impact(name: String, surface: VFX.Surface) -> void:
	var root := Node3D.new()
	root.name = name
	root.set_script(load(FX + "impact.gd"))
	root.set("duration", TIMING.frames(TIMING.IMPACT_DUST_FRAMES))
	root.set("flash_frames", float(TIMING.IMPACT_FLASH_FRAMES))
	root.set("wet_sensitive", true)
	match surface:
		VFX.Surface.METAL:
			# Steel throws bouncing hot fragments and holds a molten rim for a few frames.
			_spark_body(root, root, "SparkStreaks", {
				"amount": 14, "lifetime": TIMING.frames(TIMING.IMPACT_SPARK_FRAMES),
				"speed_min": 4.5, "speed_max": 13.0, "spread_deg": 62.0,
				"scale_min": 0.6, "scale_max": 1.5, "restitution": 0.42,
				"floor_friction": 0.55, "tint": Color("#FFD9A0"),
				"hot_colour": Color(1.0, 1.0, 1.0), "cool_fraction": 0.5,
				"mesh": _quad(Vector2(0.014, 0.19)),
				"material": _sm("fx_streak.gdshader", {
					"tint": Color("#FFE3B4"), "intensity": 6.5, "head_falloff": 2.0,
					"width_softness": 0.92, "head_cap": 0.25}),
			})
			_spark_body(root, root, "Sparks", {
				"amount": 10, "lifetime": TIMING.frames(TIMING.IMPACT_SPARK_FRAMES + 4),
				"speed_min": 2.5, "speed_max": 7.5, "spread_deg": 55.0,
				"scale_min": 0.6, "scale_max": 1.4, "restitution": 0.5,
				"tint": Color("#FFC061"), "hot_colour": Color(1.0, 1.0, 1.0),
				"cool_fraction": 0.6,
				"mesh": _quad(Vector2(0.026, 0.026)),
				"material": _sm("fx_spark.gdshader", {
					"tint": Color("#FFE9C0"), "intensity": 7.0, "edge_softness": 0.22,
					"core": 0.55}),
			})
			_debris_body(root, root, "Flakes", {
				"amount": 4, "lifetime": TIMING.frames(TIMING.IMPACT_DEBRIS_FRAMES),
				"speed_min": 2.4, "speed_max": 6.5, "spread_deg": 50.0,
				"scale_min": 0.6, "scale_max": 1.3, "spin_min": -900.0, "spin_max": 900.0,
				"mesh": _box(Vector3(0.028, 0.004, 0.02)),
				"material": _std(VFX.STEEL, 1.0, 0.34),
			})
			_smoke(root, root, "Puff", {
				"amount": 5, "lifetime": TIMING.frames(30), "size_min": 0.07, "size_max": 0.2,
				"velocity_min": 0.4, "velocity_max": 1.4, "tint": Color("#8F9599"),
				"alpha": 0.26, "aabb": Vector3(1.2, 1.2, 1.2),
			})
			_flash(root, root, 0.22, Color.WHITE, 9.0)
			_glow(root, root, Color("#FFB059"), 0.30)
			_light(root, root, Color("#FFD9A8"), 4.0, 3.6)
			root.set("light_energy", 4.0)
			root.set("glow_duration", 0.12)
			root.set("duration", TIMING.frames(TIMING.IMPACT_SPARK_FRAMES + 16))
		VFX.Surface.CONCRETE:
			# Composite spalls: a few sparks, heavy grit, and a dust sheet that lingers.
			_spark_body(root, root, "SparkStreaks", {
				"amount": 6, "lifetime": TIMING.frames(TIMING.IMPACT_SPARK_FRAMES),
				"speed_min": 3.5, "speed_max": 9.0, "spread_deg": 62.0,
				"scale_min": 0.6, "scale_max": 1.4, "restitution": 0.3,
				"tint": Color("#FFE9C4"),
				"mesh": _quad(Vector2(0.009, 0.13)),
				"material": _sm("fx_streak.gdshader", {
					"tint": Color("#FFF3DC"), "intensity": 4.0, "head_falloff": 2.2,
					"width_softness": 0.92}),
			})
			_debris_body(root, root, "Chips", {
				"amount": 11, "lifetime": TIMING.frames(TIMING.IMPACT_DEBRIS_FRAMES),
				"speed_min": 2.2, "speed_max": 6.2, "spread_deg": 58.0,
				"scale_min": 0.6, "scale_max": 1.5, "spin_min": -700.0, "spin_max": 700.0,
				"mesh": _box(Vector3(0.05, 0.036, 0.05)),
				"material": _std(VFX.CONCRETE, 0.0, 0.86),
			})
			_dust(root, root, "Grit", {
				"amount": 12, "lifetime": TIMING.frames(TIMING.IMPACT_DUST_FRAMES),
				"size_min": 0.2, "size_max": 0.46, "velocity_min": 1.2, "velocity_max": 3.2,
				"tint": Color("#C4C0B4"), "alpha": 0.62, "aabb": Vector3(2.6, 2.6, 2.6),
			})
			_flash(root, root, 0.18, Color("#F2EEE2"), 5.0)
			_light(root, root, Color("#E6E0D2"), 2.2, 3.0)
			root.set("light_energy", 2.2)
			root.set("duration", TIMING.frames(TIMING.IMPACT_DUST_FRAMES + 6))
		VFX.Surface.GLASS:
			# Glass: shards with real spin, a spray of glitter, and nothing that smoulders.
			_debris_body(root, root, "Shards", {
				"amount": 12, "lifetime": TIMING.frames(TIMING.IMPACT_DEBRIS_FRAMES + 10),
				"speed_min": 3.0, "speed_max": 8.0, "spread_deg": 48.0,
				"scale_min": 0.6, "scale_max": 1.6, "spin_min": -1100.0, "spin_max": 1100.0,
				"restitution": 0.28, "drag": 0.5,
				"mesh": _box(Vector3(0.05, 0.004, 0.034)),
				"material": _std(Color("#CFE9EA"), 0.35, 0.08),
			})
			_spark_body(root, root, "Glitter", {
				"amount": 9, "lifetime": TIMING.frames(18),
				"speed_min": 2.0, "speed_max": 6.0, "spread_deg": 70.0,
				"scale_min": 0.5, "scale_max": 1.1, "restitution": 0.45,
				"tint": Color("#DDFBFF"), "hot_colour": Color(1.0, 1.0, 1.0),
				"cool_fraction": 0.3,
				"mesh": _quad(Vector2(0.021, 0.021)),
				"material": _sm("fx_spark.gdshader", {
					"tint": Color("#E8FBFF"), "intensity": 5.2, "edge_softness": 0.12,
					"core": 0.6}),
			})
			_flash(root, root, 0.16, Color("#EAFBFF"), 3.4)
			_light(root, root, Color("#D6F2F6"), 1.1, 2.4)
			root.set("light_energy", 1.1)
			root.set("duration", TIMING.frames(TIMING.IMPACT_DEBRIS_FRAMES + 14))
		VFX.Surface.FLESH:
			# Fluid: droplets with weight, a fine red mist that hangs, and no sparks at all.
			_debris_body(root, root, "Fluid", {
				"amount": 14, "lifetime": TIMING.frames(34),
				"speed_min": 2.2, "speed_max": 7.0, "spread_deg": 40.0,
				"scale_min": 0.6, "scale_max": 1.8, "spin_min": -240.0, "spin_max": 240.0,
				"restitution": 0.08, "drag": 1.2, "gravity": Vector3(0, -7.0, 0),
				"mesh": _box(Vector3(0.022, 0.022, 0.032)),
				"material": _std(Color("#8E1017"), 0.0, 0.18),
			})
			_smoke(root, root, "Mist", {
				"amount": 7, "lifetime": TIMING.frames(26), "size_min": 0.16, "size_max": 0.38,
				"velocity_min": 0.6, "velocity_max": 1.8, "tint": Color("#A3212A"),
				"alpha": 0.55, "aabb": Vector3(1.6, 1.6, 1.6),
			})
			_flash(root, root, 0.1, Color("#FFD8D2"), 1.6)
			_light(root, root, Color("#FF6A60"), 0.9, 2.0)
			root.set("light_energy", 0.9)
			root.set("duration", TIMING.frames(38))
		VFX.Surface.PUDDLE:
			_debris_body(root, root, "Droplets", {
				"amount": 13, "lifetime": TIMING.frames(26),
				"speed_min": 2.4, "speed_max": 6.5, "spread_deg": 42.0,
				"scale_min": 0.6, "scale_max": 1.6, "restitution": 0.12, "drag": 1.4,
				"mesh": _box(Vector3(0.012, 0.012, 0.018)),
				"material": _std(Color("#8FD8D3"), 0.0, 0.06),
			})
			_smoke(root, root, "Mist", {
				"amount": 8, "lifetime": TIMING.frames(36), "size_min": 0.18, "size_max": 0.42,
				"velocity_min": 0.9, "velocity_max": 2.4, "tint": Color("#D8EFEC"),
				"alpha": 0.48, "aabb": Vector3(2.0, 2.0, 2.0),
			})
			root.set("duration", TIMING.frames(40))
		VFX.Surface.FOLIAGE:
			_debris_body(root, root, "Shreds", {
				"amount": 14, "lifetime": TIMING.frames(44),
				"speed_min": 1.4, "speed_max": 4.4, "spread_deg": 64.0,
				"scale_min": 0.6, "scale_max": 1.5, "spin_min": -700.0, "spin_max": 700.0,
				"drag": 1.1, "gravity": Vector3(0, -4.2, 0), "restitution": 0.05,
				"mesh": _box(Vector3(0.075, 0.008, 0.042)),
				"material": _std(VFX.FOLIAGE, 0.0, 0.85),
			})
			_dust(root, root, "Sap", {
				"amount": 4, "lifetime": TIMING.frames(22), "size_min": 0.08, "size_max": 0.18,
				"velocity_min": 0.3, "velocity_max": 1.0, "tint": Color("#3E5546"),
				"alpha": 0.34, "aabb": Vector3(1.0, 1.0, 1.0),
			})
			root.set("duration", TIMING.frames(46))
		VFX.Surface.ARMOR:
			# Shielded hard-shell: a hot signal-coloured splash with a red rim that lingers.
			_spark_body(root, root, "SparkStreaks", {
				"amount": 16, "lifetime": TIMING.frames(TIMING.IMPACT_SPARK_FRAMES),
				"speed_min": 5.0, "speed_max": 14.0, "spread_deg": 58.0,
				"scale_min": 0.6, "scale_max": 1.5, "restitution": 0.4,
				"tint": VFX.SIGNAL_RED, "hot_colour": Color(1.0, 1.0, 1.0),
				"cool_fraction": 0.45,
				"mesh": _quad(Vector2(0.012, 0.17)),
				"material": _sm("fx_streak.gdshader", {
					"tint": VFX.SIGNAL_RED, "intensity": 6.5, "head_falloff": 2.2,
					"width_softness": 0.9, "head_cap": 0.28}),
			})
			_spark_body(root, root, "Sparks", {
				"amount": 9, "lifetime": TIMING.frames(TIMING.IMPACT_SPARK_FRAMES + 4),
				"speed_min": 2.6, "speed_max": 7.0, "spread_deg": 55.0,
				"scale_min": 0.6, "scale_max": 1.4, "restitution": 0.45,
				"tint": VFX.SIGNAL_RED, "cool_fraction": 0.6,
				"mesh": _quad(Vector2(0.024, 0.024)),
				"material": _sm("fx_spark.gdshader", {
					"tint": Color("#FFE2E4"), "intensity": 6.0, "edge_softness": 0.2,
					"core": 0.5}),
			})
			_debris_body(root, root, "Plate", {
				"amount": 3, "lifetime": TIMING.frames(TIMING.IMPACT_DEBRIS_FRAMES),
				"speed_min": 2.4, "speed_max": 5.2, "spread_deg": 46.0,
				"scale_min": 0.6, "scale_max": 1.2, "spin_min": -800.0, "spin_max": 800.0,
				"mesh": _box(Vector3(0.03, 0.012, 0.042)),
				"material": _std(VFX.SIGNAL_RED, 0.2, 0.4),
			})
			_flash(root, root, 0.26, Color.WHITE, 7.5)
			_glow(root, root, VFX.SIGNAL_RED, 0.34)
			_light(root, root, VFX.SIGNAL_RED, 3.0, 3.2)
			root.set("light_energy", 3.0)
			root.set("glow_duration", 0.16)
			root.set("duration", TIMING.frames(TIMING.IMPACT_SPARK_FRAMES + 14))
		VFX.Surface.DIRT:
			_debris_body(root, root, "Clods", {
				"amount": 9, "lifetime": TIMING.frames(34),
				"speed_min": 1.8, "speed_max": 5.0, "spread_deg": 52.0,
				"scale_min": 0.7, "scale_max": 1.6, "spin_min": -500.0, "spin_max": 500.0,
				"mesh": _box(Vector3(0.035, 0.028, 0.035)),
				"material": _std(Color("#4A4136"), 0.0, 0.95),
			})
			_dust(root, root, "Dust", {
				"amount": 12, "lifetime": TIMING.frames(TIMING.IMPACT_DUST_FRAMES),
				"size_min": 0.22, "size_max": 0.52, "velocity_min": 1.0, "velocity_max": 2.6,
				"tint": Color("#6A6154"), "alpha": 0.62, "aabb": Vector3(2.6, 2.6, 2.6),
			})
			root.set("duration", TIMING.frames(TIMING.IMPACT_DUST_FRAMES + 4))
	_save(name, root)


func _decal() -> void:
	var root := Node3D.new()
	root.name = "ImpactDecal"
	root.set_script(load(FX + "decal.gd"))
	root.set("duration", TIMING.frames(TIMING.DECAL_FRAMES))
	var decal := Decal.new()
	decal.name = "Decal"
	root.add_child(decal)
	decal.owner = root
	decal.size = Vector3(0.20, 0.16, 0.20)
	decal.texture_albedo = load(TEX + "decal_impact.png")
	decal.albedo_mix = 0.92
	decal.upper_fade = 0.1
	decal.normal_fade = 0.2
	decal.modulate = Color(1, 1, 1, 1)
	decal.cull_mask = 1
	_save("impact_decal", root)


## Glass keeps its own mark: a radial fracture, not a scorch.
func _decal_glass() -> void:
	var root := Node3D.new()
	root.name = "GlassDecal"
	root.set_script(load(FX + "decal.gd"))
	root.set("duration", TIMING.frames(TIMING.DECAL_FRAMES))
	var decal := Decal.new()
	decal.name = "Decal"
	root.add_child(decal)
	decal.owner = root
	decal.size = Vector3(0.30, 0.22, 0.30)
	decal.texture_albedo = load(TEX + "decal_glass.png")
	decal.albedo_mix = 0.55
	decal.upper_fade = 0.0
	decal.normal_fade = 0.0
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 18.0
	decal.distance_fade_length = 6.0
	decal.cull_mask = 1
	_save("impact_decal_glass", root)


# --- Sword ------------------------------------------------------------------------------------

## Blade on blade: the hardest, shortest spark event in the game.
func _parry() -> void:
	var root := Node3D.new()
	root.name = "ParrySparks"
	root.set_script(load(FX + "impact.gd"))
	root.set("duration", TIMING.frames(TIMING.CLASH_SPARK_FRAMES + 4))
	root.set("wet_sensitive", true)
	root.set("flash_frames", float(TIMING.CLASH_FLASH_FRAMES))
	root.set("light_frames", 2.0)
	root.set("light_energy", 9.0)
	_spark_body(root, root, "Sparks", {
		"amount": 20, "lifetime": TIMING.frames(TIMING.CLASH_SPARK_FRAMES),
		"speed_min": 5.0, "speed_max": 15.0, "spread_deg": 70.0,
		"scale_min": 0.6, "scale_max": 1.5, "restitution": 0.4, "floor_friction": 0.5,
		"tint": Color("#FFC061"), "cool_fraction": 0.55,
		"mesh": _quad(Vector2(0.016, 0.016)),
		"material": _sm("fx_spark.gdshader", {
			"tint": Color("#FFF6E4"), "intensity": 7.0, "edge_softness": 0.18, "core": 0.55}),
	})
	_spark_body(root, root, "Streaks", {
		"amount": 12, "lifetime": TIMING.frames(18),
		"speed_min": 6.0, "speed_max": 17.0, "spread_deg": 64.0,
		"scale_min": 0.6, "scale_max": 1.4, "restitution": 0.3,
		"tint": VFX.ACID, "hot_colour": Color(1.0, 1.0, 0.85),
		"mesh": _quad(Vector2(0.011, 0.2)),
		"material": _sm("fx_streak.gdshader", {
			"tint": VFX.ACID, "intensity": 6.0, "head_falloff": 2.0, "width_softness": 0.92,
			"head_cap": 0.3}),
	})
	_mesh(root, root, "Flash", _quad(Vector2(0.34, 0.34)),
			_sm("fx_star.gdshader", {
				"tint": Color.WHITE, "intensity": 10.0, "spikes": 4.0, "spike_sharpness": 7.0,
				"core_radius": 0.3, "reach": 1.0, "hot": 1.0, "corona": 1.4}))
	_light(root, root, Color("#FFF6E4"), 9.0, 4.6)
	_save("parry_sparks", root)


## Sword into a body: fluid and a brief hot rim, no metal sparks.
func _heavy_hit() -> void:
	var root := Node3D.new()
	root.name = "HeavyHit"
	root.set_script(load(FX + "impact.gd"))
	root.set("duration", TIMING.frames(40))
	root.set("flash_frames", 2.0)
	root.set("light_frames", 2.0)
	root.set("light_energy", 2.4)
	root.set("glow_duration", 0.14)
	_debris_body(root, root, "Fluid", {
		"amount": 16, "lifetime": TIMING.frames(34),
		"speed_min": 3.0, "speed_max": 8.0, "spread_deg": 44.0,
		"scale_min": 0.6, "scale_max": 1.9, "spin_min": -260.0, "spin_max": 260.0,
		"restitution": 0.08, "drag": 1.1, "gravity": Vector3(0, -7.5, 0),
		"mesh": _box(Vector3(0.016, 0.016, 0.024)),
		"material": _std(Color("#7A0E14"), 0.0, 0.2),
	})
	_smoke(root, root, "Mist", {
		"amount": 6, "lifetime": TIMING.frames(24), "size_min": 0.1, "size_max": 0.28,
		"velocity_min": 0.6, "velocity_max": 1.8, "tint": Color("#8E1B20"),
		"alpha": 0.34, "aabb": Vector3(1.2, 1.2, 1.2),
	})
	_flash(root, root, 0.42, Color("#FFF0EC"), 6.0)
	_glow(root, root, VFX.SIGNAL_RED, 0.26)
	_light(root, root, VFX.SIGNAL_RED, 2.4, 3.0)
	_save("heavy_hit", root)


## The swing that hits nothing: a thin arc of displaced air where the blade went. No sparks.
func _sword_whiff() -> void:
	var root := Node3D.new()
	root.name = "Whiff"
	root.set_script(EFFECT)
	root.set("duration", TIMING.frames(14))
	_smoke(root, root, "Air", {
		"amount": 5, "lifetime": TIMING.frames(14), "size_min": 0.22, "size_max": 0.5,
		"velocity_min": 0.6, "velocity_max": 2.0, "spread_deg": 22.0,
		"tint": Color("#C6D4D8"), "alpha": 0.11, "aabb": Vector3(2.0, 2.0, 2.0),
	})
	_save("sword_whiff", root)


func _ground_slam() -> void:
	var root := Node3D.new()
	root.name = "GroundSlam"
	root.set_script(load(FX + "slam.gd"))
	root.set("duration", TIMING.frames(TIMING.SLAM_DUST_FRAMES))
	root.set("ring_reach", 6.5)
	_debris_body(root, root, "Grit", {
		"amount": 12, "lifetime": TIMING.frames(40),
		"speed_min": 3.0, "speed_max": 7.5, "spread_deg": 42.0,
		"scale_min": 0.6, "scale_max": 1.6, "spin_min": -700.0, "spin_max": 700.0,
		"mesh": _box(Vector3(0.05, 0.03, 0.05)),
		"material": _std(VFX.CONCRETE, 0.0, 0.88),
	})
	_dust(root, root, "Dust", {
		"amount": 22, "lifetime": TIMING.frames(TIMING.SLAM_DUST_FRAMES),
		"size_min": 0.22, "size_max": 0.6, "velocity_min": 1.8, "velocity_max": 4.4,
		"tint": Color("#8C8577"), "alpha": 0.55, "aabb": Vector3(4.0, 4.0, 4.0),
		"ring": true,
	})
	var ring := _mesh(root, root, "Ring", _quad(Vector2(1.0, 1.0), QuadMesh.FACE_Y),
			_sm("fx_ring.gdshader", {
				"tint": Color("#E6E8E3"), "intensity": 1.6, "radius": 0.4, "thickness": 0.05,
				"pressure": 0.2, "distort": 0.01, "fog_response": 0.3}))
	ring.position = Vector3(0, 0.03, 0)
	var light := _light(root, root, Color("#CFCABC"), 1.6, 4.5)
	light.position = Vector3(0, 0.4, 0)
	_save("ground_slam", root)


func _dust_puff() -> void:
	var root := Node3D.new()
	root.name = "DustPuff"
	root.set_script(load(FX + "dust.gd"))
	root.set("duration", TIMING.frames(TIMING.DUST_FRAMES))
	_dust(root, root, "Dust", {
		"amount": 12, "lifetime": TIMING.frames(TIMING.DUST_FRAMES),
		"size_min": 0.12, "size_max": 0.34, "velocity_min": 0.7, "velocity_max": 2.0,
		"tint": Color("#9A958A"), "alpha": 0.5, "aabb": Vector3(2.4, 2.4, 2.4),
		"ring": true,
	})
	_save("dust_puff", root)


func _splash() -> void:
	var root := Node3D.new()
	root.name = "WaterSplash"
	root.set_script(load(FX + "slam.gd"))
	root.set("duration", TIMING.frames(TIMING.SPLASH_FRAMES))
	root.set("ring_reach", 2.6)
	_debris_body(root, root, "Droplets", {
		"amount": 16, "lifetime": TIMING.frames(30),
		"speed_min": 2.6, "speed_max": 7.0, "spread_deg": 36.0,
		"scale_min": 0.6, "scale_max": 1.7, "restitution": 0.1, "drag": 1.3,
		"mesh": _box(Vector3(0.014, 0.014, 0.02)),
		"material": _std(Color("#8FD8D3"), 0.0, 0.05),
	})
	_smoke(root, root, "Mist", {
		"amount": 8, "lifetime": TIMING.frames(34), "size_min": 0.12, "size_max": 0.32,
		"velocity_min": 0.8, "velocity_max": 2.2, "tint": Color("#D6ECEA"),
		"alpha": 0.38, "aabb": Vector3(2.0, 2.0, 2.0),
	})
	var ring := _mesh(root, root, "Ring", _quad(Vector2(0.9, 0.9), QuadMesh.FACE_Y),
			_sm("fx_ring.gdshader", {
				"tint": VFX.MARSH_TEAL, "intensity": 1.6, "radius": 0.4, "thickness": 0.06,
				"pressure": 0.25, "distort": 0.012, "fog_response": 0.3}))
	ring.position = Vector3(0, 0.02, 0)
	_save("water_splash", root)


# --- The blast --------------------------------------------------------------------------------

func _explosion() -> void:
	var root := Node3D.new()
	root.name = "Explosion"
	root.set_script(load(FX + "explosion.gd"))
	root.set("duration", TIMING.frames(TIMING.BLAST_TOTAL_FRAMES))
	root.set("flash_energy", 26.0)
	root.set("light_frames", float(TIMING.BLAST_LIGHT_FRAMES))
	root.set("core_size", 1.7)
	root.set("ring_reach", 26.0)
	root.set("secondary_reach", 15.0)
	# Fireball core: a hot card that swells and cools.
	var core := _mesh(root, root, "Core", _quad(Vector2(1.0, 1.0)),
			_sm("fx_glow.gdshader", {
				"tint": Color("#FFE7B0"), "intensity": 7.5, "falloff": 1.9, "hot": 1.0,
				"fog_response": 0.9}))
	core.scale = Vector3.ONE * 0.6
	var ring := _mesh(root, root, "Ring", _quad(Vector2(1.0, 1.0), QuadMesh.FACE_Y),
			_sm("fx_ring.gdshader", {
				"tint": VFX.HAZARD_YELLOW, "intensity": 2.6, "radius": 0.10, "thickness": 0.03,
				"pressure": 0.35, "distort": 0.02, "fog_response": 0.5}))
	ring.position = Vector3(0, 0.06, 0)
	var ring2 := _mesh(root, root, "Ring2", _quad(Vector2(1.0, 1.0), QuadMesh.FACE_Y),
			_sm("fx_ring.gdshader", {
				"tint": VFX.SAFETY_ORANGE, "intensity": 3.0, "radius": 0.05, "thickness": 0.02,
				"pressure": 0.2, "distort": 0.03, "fog_response": 0.6}))
	ring2.position = Vector3(0, 0.02, 0)
	# Debris: heavy chunks with mass, tumbling, landing.
	_debris_body(root, root, "Debris", {
		"amount": 84, "lifetime": TIMING.frames(TIMING.BLAST_DEBRIS_FRAMES),
		"speed_min": 9.0, "speed_max": 26.0, "spread_deg": 78.0,
		"scale_min": 0.6, "scale_max": 1.7, "spin_min": -800.0, "spin_max": 800.0,
		"gravity": Vector3(0, -17.0, 0), "drag": 0.35, "restitution": 0.22,
		"emission_radius": 0.3,
		"mesh": _box(Vector3(0.045, 0.03, 0.04)),
		"material": _std(VFX.GRAPHITE, 0.5, 0.55, Color("#FF6A1A"), 0.35),
	})
	# Hot shards streaking out of the fireball.
	_spark_body(root, root, "Shards", {
		"amount": 40, "lifetime": TIMING.frames(TIMING.BLAST_EMBERS_FRAMES),
		"speed_min": 12.0, "speed_max": 34.0, "spread_deg": 80.0,
		"scale_min": 0.5, "scale_max": 1.4, "gravity": Vector3(0, -9.8, 0), "drag": 0.7,
		"emission_radius": 0.24, "restitution": 0.2,
		"tint": VFX.SAFETY_ORANGE, "cool_fraction": 0.7,
		"mesh": _quad(Vector2(0.022, 0.5)),
		"material": _sm("fx_streak.gdshader", {
			"tint": VFX.SAFETY_ORANGE, "intensity": 7.0, "head_falloff": 1.8,
			"width_softness": 0.9, "head_cap": 0.2}),
	})
	# Embers: small, slow, still glowing when the smoke arrives.
	_spark_body(root, root, "Embers", {
		"amount": 26, "lifetime": TIMING.frames(96),
		"speed_min": 2.6, "speed_max": 9.0, "spread_deg": 56.0,
		"scale_min": 0.5, "scale_max": 1.1, "gravity": Vector3(0, -4.0, 0), "drag": 1.5,
		"emission_radius": 0.4, "tint": Color("#FF8A3D"), "cool_fraction": 0.9,
		"mesh": _quad(Vector2(0.012, 0.012)),
		"material": _sm("fx_spark.gdshader", {
			"tint": Color("#FFB067"), "intensity": 5.0, "edge_softness": 0.22, "core": 0.5}),
	})
	# Smoke column: rises, drifts, and is the last thing on screen.
	_smoke(root, root, "Smoke", {
		"amount": 30, "lifetime": TIMING.frames(TIMING.BLAST_SMOKE_FRAMES),
		"size_min": 0.55, "size_max": 1.5, "velocity_min": 1.6, "velocity_max": 5.4,
		"spread_deg": 38.0, "direction": Vector3.UP, "gravity": Vector3(0, 1.1, 0),
		"drag": 1.0, "tint": Color("#22252A"), "alpha": 0.8, "lit": 1.0, "fog_mix": 0.25,
		"emission_radius": 0.45, "aabb": Vector3(14, 14, 14), "densify": 1.0,
	})
	var light := _light(root, root, Color("#FFE9C4"), 30.0, 16.0)
	light.position = Vector3(0, 1.2, 0)
	_save("explosion", root)


# --- Weapon barrel state ----------------------------------------------------------------------

func _weapon_fx() -> void:
	var root := Node3D.new()
	root.name = "WeaponFX"
	root.set_script(load(FX + "weapon_fx.gd"))
	_smoke(root, root, "Smoke", {
		"amount": 18, "lifetime": 1.1, "one_shot": false, "size_min": 0.06, "size_max": 0.14,
		"velocity_min": 0.25, "velocity_max": 0.7, "spread_deg": 28.0,
		"direction": Vector3.UP, "gravity": Vector3(0, 0.55, 0), "drag": 1.0,
		"tint": Color("#9AA0A4"), "alpha": 0.3, "aabb": Vector3(1.0, 1.0, 1.0),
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
		"preprocess": 0.4, "shape": ParticleProcessMaterial.EMISSION_SHAPE_BOX,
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
		"preprocess": 0.4, "shape": ParticleProcessMaterial.EMISSION_SHAPE_BOX,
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
				"pulse_depth": 0.45, "falloff": 2.2, "ring": 0.35}))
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


## The contact flash: a one-frame saturated star card.
func _flash(root: Node, parent: Node, size: float, tint: Color, intensity: float) -> MeshInstance3D:
	var flash := _mesh(root, parent, "Flash", _quad(Vector2(size, size)),
			_sm("fx_star.gdshader", {
				"tint": tint, "intensity": intensity, "spikes": 4.0, "core_radius": 0.3,
				"spike_sharpness": 6.0, "reach": 1.0, "hot": 1.0, "corona": 0.9}))
	flash.visible = false
	return flash


## The molten rim a hard hit leaves for a handful of frames.
func _glow(root: Node, parent: Node, tint: Color, size: float) -> MeshInstance3D:
	var glow := _mesh(root, parent, "Glow", _quad(Vector2(size, size)),
			_sm("fx_glow.gdshader", {"tint": tint, "intensity": 0.0, "falloff": 2.4}))
	glow.visible = false
	return glow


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


## A particle system whose whole simulation is a shader (bounce, cooling, tumble). The node keeps
## own the draw pass and the emission counts; the shader body owns the physics.
func _particle_body(root: Node, parent: Node, name: String, p: Dictionary,
		shader: String) -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.name = name
	parent.add_child(node)
	node.owner = root
	node.amount = int(p.get("amount", 10))
	node.lifetime = float(p.get("lifetime", 0.5))
	node.one_shot = bool(p.get("one_shot", true))
	node.explosiveness = float(p.get("explosiveness", 1.0))
	node.randomness = float(p.get("randomness", 0.3))
	# Local coordinates, so the strike plane stays the surface this effect was spawned on.
	node.local_coords = true
	node.fixed_fps = 60
	node.interpolate = true
	node.emitting = bool(p.get("emitting", false))
	node.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	var aabb: Vector3 = p.get("aabb", Vector3(4, 4, 4))
	node.visibility_aabb = AABB(-aabb, aabb * 2.0)
	var params := {}
	for key in p:
		if key in ["amount", "lifetime", "one_shot", "explosiveness", "randomness", "emitting",
				"aabb", "mesh", "material"]:
			continue
		params[key] = p[key]
	node.process_material = _sm(shader, params)
	node.draw_pass_1 = p["mesh"]
	if p.has("material"):
		node.material_override = p["material"]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sparks are the part of an effect the rain kills; the base class shortens their life.
	node.set_meta(&"wet", true)
	return node


func _spark_body(root: Node, parent: Node, name: String, p: Dictionary) -> GPUParticles3D:
	return _particle_body(root, parent, name, p, "fx_spark_body.gdshader")


func _debris_body(root: Node, parent: Node, name: String, p: Dictionary) -> GPUParticles3D:
	return _particle_body(root, parent, name, p, "fx_debris_body.gdshader")


## Steam/smoke sheet: alpha blended, engine-fogged, and lit for the first frames by whatever blast
## spawned it.
func _smoke(root: Node, parent: Node, name: String, p: Dictionary) -> GPUParticles3D:
	var props := {
		"amount": int(p.get("amount", 8)),
		"lifetime": float(p.get("lifetime", 0.6)),
		"one_shot": bool(p.get("one_shot", true)), "explosiveness": 0.9, "randomness": 0.7,
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE,
		"sphere_radius": float(p.get("emission_radius", 0.06)),
		"direction": p.get("direction", Vector3.UP),
		"spread": float(p.get("spread_deg", 55.0)),
		"velocity_min": float(p.get("velocity_min", 0.5)),
		"velocity_max": float(p.get("velocity_max", 1.6)),
		"gravity": p.get("gravity", Vector3(0, -0.4, 0)),
		"damping_min": float(p.get("drag", 1.0)),
		"damping_max": float(p.get("drag", 1.0)) * 2.0,
		"scale_min": float(p.get("scale_min", 0.6)),
		"scale_max": float(p.get("scale_max", 1.5)),
		"angle_min": 0.0, "angle_max": 360.0, "angular_min": -18.0, "angular_max": 18.0,
		"mesh": _quad(Vector2(float(p.get("size_max", 0.3)), float(p.get("size_max", 0.3)))),
		"material": _sm("fx_soft.gdshader", {
			"tint": p.get("tint", Color("#9AA0A4")),
			"intensity": float(p.get("intensity", 1.0)),
			"edge_softness": 0.72,
			"near_fade": 0.7,
			"lit": float(p.get("lit", 0.0)),
			"densify": float(p.get("densify", 0.0)),
			"fog_mix": float(p.get("fog_mix", 0.55)),
		}),
		"ramp": _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, float(p.get("alpha", 0.35))),
				Color(1, 1, 1, 0.0)], [0.0, 0.18, 1.0]),
		"aabb": p.get("aabb", Vector3(1.5, 1.5, 1.5)),
		"emitting": bool(p.get("emitting", false)),
	}
	return _fx(root, parent, name, props)


## Dust: a smoke sheet pushed out flat along the surface it came off, with optional radial burst.
func _dust(root: Node, parent: Node, name: String, p: Dictionary) -> GPUParticles3D:
	var props := {
		"amount": int(p.get("amount", 10)),
		"lifetime": float(p.get("lifetime", 0.7)),
		"one_shot": true, "explosiveness": 0.92, "randomness": 0.7,
		"shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE,
		"sphere_radius": float(p.get("emission_radius", 0.08)),
		"direction": Vector3.UP,
		"spread": 74.0,
		"velocity_min": float(p.get("velocity_min", 0.8)),
		"velocity_max": float(p.get("velocity_max", 2.4)),
		"gravity": Vector3(0, -1.2, 0),
		"damping_min": 1.1, "damping_max": 2.6,
		"scale_min": float(p.get("scale_min", 0.6)),
		"scale_max": float(p.get("scale_max", 1.4)),
		"angle_min": 0.0, "angle_max": 360.0, "angular_min": -40.0, "angular_max": 40.0,
		"mesh": _quad(Vector2(float(p.get("size_max", 0.32)), float(p.get("size_max", 0.32)))),
		"material": _sm("fx_soft.gdshader", {
			"tint": p.get("tint", Color("#9A958A")),
			"intensity": 1.0, "edge_softness": 0.7, "near_fade": 0.8,
			"densify": 0.6 if p.get("ring", false) else 0.0,
		}),
		"ramp": _ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, float(p.get("alpha", 0.5))),
				Color(1, 1, 1, 0.0)], [0.0, 0.16, 1.0]),
		"aabb": p.get("aabb", Vector3(2.0, 2.0, 2.0)),
	}
	return _fx(root, parent, name, props)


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
	m.angle_max = float(p.get("angle_max", 360.0))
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


# --- Impact decal textures --------------------------------------------------------------------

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
			var ring := 1.0 if (r > edge * 0.95 and r < edge * 1.05) else 0.0
			var band := ring * (1.0 - smoothstep(edge * 1.1, edge * 1.35, r))
			var chip := 0.0
			for c in chips:
				var cd := Vector2(u - c.x, v - c.y).length()
				var cw := c.z / size * 2.4
				if absf(u - c.x) < cw and absf(v - c.y) < cw:
					chip = maxf(chip, 0.85)
			var a := maxf(core * 0.92, maxf(band * 0.45, chip))
			# Punch the bullet hole through the middle.
			var hole := 1.0 - smoothstep(0.045, 0.075, r)
			a *= 1.0 - hole
			var dark := Color("#111214")
			var soot := Color("#2A2B2D")
			var colour := dark.lerp(soot, clampf(r * 1.6, 0.0, 1.0))
			colour = colour.lerp(Color("#C9C6BC"), chip * 0.9)
			img.set_pixel(x, y, Color(colour.r, colour.g, colour.b, clampf(a, 0.0, 1.0)))
	img.save_png(_abs(TEX + "decal_impact.png"))


## 128x128 RGBA fracture: a punched hole, radial cracks with branches, and a white stress halo. The
## alpha is the crack coverage, so glass is marked by lines of broken material, not a smudge.
func _write_glass_texture() -> void:
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x6A4553
	var arms := 11
	var centre := Vector2(0.5, 0.5)
	for arm in arms:
		var angle := TAU * float(arm) / float(arms) + rng.randf_range(-0.18, 0.18)
		var reach := rng.randf_range(0.32, 0.47)
		# Each crack is a jagged line: walk out in steps with a little sideways wander.
		var p := centre
		var steps := 26
		for s in steps:
			var t := float(s) / float(steps)
			var wander := sin(t * 9.0 + float(arm)) * 0.012
			var dir := Vector2(cos(angle + wander), sin(angle + wander))
			var next := p + dir / float(size) * (reach / float(steps)) * float(size)
			var px := int(next.x * size)
			var py := int(next.y * size)
			if px >= 0 and px < size and py >= 0 and py < size:
				# Bright core, fading outward.
				var bright := lerpf(1.0, 0.35, t)
				var shade := Color(0.86 * bright, 0.95 * bright, 0.96 * bright, bright)
				img.set_pixel(px, py, shade)
				if s % 3 == 0:
					# A stress halo around the line.
					for d in [-1, 1]:
						var hx := clampi(px + d, 0, size - 1)
						if img.get_pixel(hx, py).a < 0.18:
							img.set_pixel(hx, py, Color(0.7, 0.82, 0.85, 0.18))
			p = next
		# Occasional branch cracks part-way out.
		if arm % 2 == 0:
			var bp := centre + Vector2(cos(angle), sin(angle)) * reach * 0.55
			var bangle := angle + rng.randf_range(-0.9, 0.9)
			for s in 10:
				bp += Vector2(cos(bangle), sin(bangle)) / float(size)
				var px := int(bp.x * size)
				var py := int(bp.y * size)
				if px >= 0 and px < size and py >= 0 and py < size:
					img.set_pixel(px, py, Color(0.8, 0.9, 0.92, 0.55 - 0.04 * float(s)))
	# Punched hole at the centre, plus a fine white dusting inside the fracture cone.
	for y in size:
		for x in size:
			var u := (float(x) + 0.5) / size
			var v := (float(y) + 0.5) / size
			var r := Vector2(u - 0.5, v - 0.5).length()
			if r < 0.055:
				var edge := clampf((0.055 - r) / 0.02, 0.0, 1.0)
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(0.75, 0.84, 0.87, maxf(c.a, edge)))
			elif r < 0.16:
				var c := img.get_pixel(x, y)
				var veil := (1.0 - smoothstep(0.055, 0.16, r)) * 0.22
				img.set_pixel(x, y, Color(0.9, 0.96, 0.98, maxf(c.a, veil)))
	img.save_png(_abs(TEX + "decal_glass.png"))


func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path)
