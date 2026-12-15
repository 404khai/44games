## Wind for the drop: streaking air lines, torn cloud wisps and a fine grit layer, all parented to
## the camera so they read as air moving past the lens. Geometric and additively lit, per the VFX
## rules in the style guide (lines and cards, never organic smoke).
class_name WindFx
extends Node3D

const STREAK_COLOR := Color(0.78, 0.87, 0.9, 0.22)
const WISP_COLOR := Color(0.72, 0.82, 0.86, 0.12)
const GRIT_COLOR := Color(0.85, 0.95, 1.0, 0.3)

var _streaks: GPUParticles3D
var _wisps: GPUParticles3D
var _grit: GPUParticles3D
var _streak_process: ParticleProcessMaterial
var _wisp_process: ParticleProcessMaterial
var _grit_process: ParticleProcessMaterial
var _speed := 0.0


func _ready() -> void:
	_streaks = _system("Streaks", _streak_mesh(), STREAK_COLOR, 420, 0.55, false)
	_streak_process = _streaks.process_material as ParticleProcessMaterial
	_streak_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_streak_process.emission_box_extents = Vector3(11.0, 7.0, 22.0)
	_streak_process.direction = Vector3(0.0, 0.0, 1.0)
	_streak_process.spread = 6.0
	_streak_process.gravity = Vector3.ZERO
	_streak_process.scale_min = 0.4
	_streak_process.scale_max = 1.8
	_streak_process.initial_velocity_min = 26.0
	_streak_process.initial_velocity_max = 44.0
	_streaks.position = Vector3(0.0, 0.0, -18.0)
	_streaks.visible = false

	_wisps = _system("Wisps", _wisp_mesh(), WISP_COLOR, 110, 2.2, true)
	_wisp_process = _wisps.process_material as ParticleProcessMaterial
	_wisp_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_wisp_process.emission_box_extents = Vector3(26.0, 14.0, 34.0)
	_wisp_process.direction = Vector3(0.0, 0.0, 1.0)
	_wisp_process.spread = 18.0
	_wisp_process.gravity = Vector3.ZERO
	_wisp_process.scale_min = 2.5
	_wisp_process.scale_max = 7.0
	_wisp_process.initial_velocity_min = 22.0
	_wisp_process.initial_velocity_max = 40.0
	_wisps.position = Vector3(0.0, 0.0, -30.0)
	_wisps.visible = false

	_grit = _system("Grit", _grit_mesh(), GRIT_COLOR, 260, 0.42, false)
	_grit_process = _grit.process_material as ParticleProcessMaterial
	_grit_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_grit_process.emission_box_extents = Vector3(6.0, 4.0, 10.0)
	_grit_process.direction = Vector3(0.0, 0.0, 1.0)
	_grit_process.spread = 12.0
	_grit_process.gravity = Vector3.ZERO
	_grit_process.scale_min = 0.4
	_grit_process.scale_max = 1.1
	_grit_process.initial_velocity_min = 26.0
	_grit_process.initial_velocity_max = 44.0
	_grit.position = Vector3(0.0, 0.0, -8.0)
	_grit.visible = false


## Air speed in m/s. Below 4 m/s nothing shows; the fall ramps it to the terminal speed.
func set_speed(speed: float) -> void:
	_speed = maxf(speed, 0.0)
	var load := clampf((_speed - 4.0) / 48.0, 0.0, 1.0)
	_streaks.visible = load > 0.02
	_wisps.visible = load > 0.05
	_grit.visible = load > 0.02
	_streak_process.initial_velocity_min = 22.0 + _speed * 0.8
	_streak_process.initial_velocity_max = 38.0 + _speed * 1.3
	_streak_process.scale_max = 0.8 + load * 1.4
	_wisp_process.initial_velocity_min = 14.0 + _speed * 0.45
	_wisp_process.initial_velocity_max = 28.0 + _speed * 0.7
	_grit_process.initial_velocity_min = 18.0 + _speed * 0.6
	_grit_process.initial_velocity_max = 30.0 + _speed * 1.0
	_streaks.amount_ratio = clampf(0.15 + load, 0.0, 1.0)
	_grit.amount_ratio = clampf(0.2 + load * 0.9, 0.0, 1.0)


func _system(label: String, mesh: Mesh, color: Color, amount: int, lifetime: float,
		keep_mesh_material: bool) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = label
	particles.amount = amount
	particles.lifetime = lifetime
	particles.local_coords = true
	particles.preprocess = 1.0
	particles.visibility_aabb = AABB(Vector3(-70, -50, -90), Vector3(140, 100, 180))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emitting = true
	particles.draw_pass_1 = mesh
	var process := ParticleProcessMaterial.new()
	process.particle_flag_align_y = true
	particles.process_material = process
	if not keep_mesh_material:
		particles.material_override = _additive(color)
	add_child(particles)
	return particles


func _streak_mesh() -> BoxMesh:
	# Long on Y: particles align +Y to their velocity, so the streak has to be long on that axis to
	# run along the airflow. Long on Z renders as rain falling across the lens.
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.012, 1.05, 0.012)
	return mesh


func _grit_mesh() -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.018, 0.018, 0.018)
	return mesh


func _wisp_mesh() -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.0, 1.0)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0.0))
	gradient.set_color(1, Color(1, 1, 1, 0.0))
	gradient.add_point(0.5, Color(1, 1, 1, 1.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 64
	texture.height = 64
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = WISP_COLOR
	mesh.material = material
	return mesh


func _additive(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.vertex_color_use_as_albedo = true
	material.disable_receive_shadows = true
	return material
