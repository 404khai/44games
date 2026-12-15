## An electric arc emitter: the reusable heart of the electricity feature.
##
## Every so often it fires a burst: two to four jagged arcs across a gap, a spray of square sparks,
## and a hard light flash that also stutters the nearest `StructureLight` fixtures, so a dead
## junction lights the corridor for a frame and then dies again. It dims with distance and reads
## through fog because the arc geometry is HDR and the flash is a real light.
##
## Placed by `SparkSpawner` (or by hand). The prop mesh it sparks out of is a sibling node, so the
## same emitter serves a junction box, a torn cable run, a transformer and a ceiling panel.
class_name SparkEmitter
extends Node3D

signal sparked

## Seconds between bursts, low to high.
@export var interval := Vector2(2.4, 7.0)
## Arcs per burst.
@export var arcs := Vector2i(2, 4)
## Arc end points are drawn from this box around the emitter's local origin.
@export var reach := Vector3(0.35, 0.25, 0.35)
## Arc length, low to high, in metres.
@export var length := Vector2(0.25, 0.65)
@export var tint := Color("22E0D6")
@export var arc_width := 0.028
@export var intensity := 4.5
## How long a burst stays on screen.
@export var flash_time := 0.10
@export var spark_count := 12
## Peak light energy of the flash; 0 disables the light.
@export var light_energy := 6.0
@export var light_range := 7.0
## StructureLight fixtures within this radius stutter when the arc fires.
@export var flicker_radius := 8.0
## Start after a random delay in this range, so a room's emitters never fire in sync.
@export var start_delay := Vector2(0.0, 4.0)
## A constant, faint hum of light flicker between bursts (0-1).
@export var idle_flicker := 0.0

var _rng := RandomNumberGenerator.new()
var _arcs: Array[SparkArc] = []
var _light: OmniLight3D
var _sparks: GPUParticles3D
var _timer := 0.0
var _flash := 0.0
var _fixtures: Array[StructureLight] = []


func _ready() -> void:
	_rng.randomize()
	configure(tint, arc_width, intensity)
	_timer = _rng.randf_range(start_delay.x, start_delay.y)
	_collect_fixtures()


func configure(colour: Color, width: float, energy_scale: float) -> void:
	_build_arcs(colour, width, energy_scale)
	_build_light(colour)
	_build_sparks(colour)


func _build_arcs(colour: Color, width: float, energy_scale: float) -> void:
	for i in 4:
		var arc := SparkArc.new()
		arc.name = "Arc%d" % i
		add_child(arc)
		arc.configure(colour, width, energy_scale)
		arc.visible = false
		_arcs.append(arc)


func _build_light(colour: Color) -> void:
	_light = OmniLight3D.new()
	_light.name = "Flash"
	_light.light_color = colour.lerp(Color(1, 1, 1), 0.55)
	_light.omni_range = light_range
	_light.omni_attenuation = 1.1
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	_light.light_volumetric_fog_energy = 3.0
	add_child(_light)


func _build_sparks(colour: Color) -> void:
	_sparks = GPUParticles3D.new()
	_sparks.name = "Sparks"
	_sparks.amount = maxi(spark_count, 4)
	_sparks.lifetime = 0.55
	_sparks.one_shot = true
	_sparks.explosiveness = 0.92
	_sparks.emitting = false
	_sparks.local_coords = false
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.03
	process.direction = Vector3(0, 1, 0)
	process.spread = 74.0
	process.initial_velocity_min = 1.6
	process.initial_velocity_max = 5.4
	process.gravity = Vector3(0, -9.8, 0)
	process.damping_min = 0.4
	process.damping_max = 1.4
	process.scale_min = 0.6
	process.scale_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(colour.r, colour.g, colour.b, 0.0))
	var ramp_texture := GradientTexture1D.new()
	ramp_texture.gradient = ramp
	ramp_texture.width = 64
	process.color_ramp = ramp_texture
	_sparks.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.018, 0.018)
	var spark_material := StandardMaterial3D.new()
	spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	spark_material.vertex_color_use_as_albedo = true
	spark_material.albedo_color = Color(1, 1, 1, 1) * intensity
	quad.material = spark_material
	_sparks.draw_pass_1 = quad
	add_child(_sparks)


func _collect_fixtures() -> void:
	_fixtures.clear()
	if flicker_radius <= 0.0:
		return
	var root := get_tree().current_scene
	if root == null:
		return
	for node in root.find_children("*", "Node3D", true, false):
		var fixture := node as StructureLight
		if fixture == null:
			continue
		if fixture.global_position.distance_to(global_position) <= flicker_radius:
			_fixtures.append(fixture)


## Fires one burst immediately: arcs, sparks, light flash and the fixtures' stutter.
func fire() -> void:
	var count := _rng.randi_range(arcs.x, maxi(arcs.x, arcs.y))
	for i in _arcs.size():
		var arc := _arcs[i]
		if i >= count:
			arc.visible = false
			continue
		var from := Vector3(_rng.randf_range(-0.05, 0.05), 0.0, _rng.randf_range(-0.05, 0.05))
		var to := Vector3(_rng.randf_range(-reach.x, reach.x),
				_rng.randf_range(-reach.y, reach.y),
				_rng.randf_range(-reach.z, reach.z))
		if to.length() < length.x:
			to = to.normalized() * length.x if to.length() > 0.01 else Vector3(0, -length.x, 0)
		to = to.normalized() * _rng.randf_range(length.x, length.y)
		arc.strike(from, to)
	_flash = 1.0
	if _light:
		_light.light_energy = light_energy * _rng.randf_range(0.7, 1.0)
	if _sparks:
		_sparks.restart()
		_sparks.emitting = true
	for fixture in _fixtures:
		fixture.flicker(_rng.randf_range(0.25, 0.6), _rng.randf_range(0.3, 0.7))
	sparked.emit()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = _rng.randf_range(interval.x, maxf(interval.x, interval.y))
		fire()
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta / maxf(flash_time, 0.01))
		if _light:
			_light.light_energy *= 1.0 - minf(1.0, delta * 18.0)
		if _flash <= 0.0:
			for arc in _arcs:
				arc.clear()
			if _light:
				_light.light_energy = 0.0
	elif idle_flicker > 0.0 and _light:
		_light.light_energy = idle_flicker * (0.4 + _rng.randf() * 0.6) * light_energy * 0.25


## Names of the live arcs, for tests and for driving audio off the burst.
func live_arcs() -> int:
	var n := 0
	for arc in _arcs:
		if arc.visible:
			n += 1
	return n
