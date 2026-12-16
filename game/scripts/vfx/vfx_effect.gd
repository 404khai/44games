## Base class for every pooled one-shot effect in this folder.
##
## An effect scene is a Node3D holding GPUParticles3D children (and lights / quads it animates).
## The spawner instantiates a few, calls play() when it needs one, and recycles the node when the
## `finished` signal fires, so a firefight never allocates mid-shot.
##
## Two things every effect gets from here for free:
##  - weather. Emitters marked `wet` (sparks, embers) are given a shorter lifetime in the rain, and
##    the whole effect's clock is cut the same way, so a spark burst in a storm is visibly briefer
##    than the same burst indoors.
##  - frame-counted light pulses. `pulse_light()` drives an OmniLight3D down over an exact number of
##    reference frames (VFXTiming), so "the wall goes dark again after two frames" is a fact you can
##    check instead of a decay curve you hoped for.
##
## Scenes that run forever (ambient fields, barrel haze, trails) do not extend this: they are
## spawned once and freed by their owner.
class_name VFXEffect
extends Node3D

signal finished

## How long the scene stays alive after play(), covering the longest particle lifetime.
@export var duration := 0.6
## Marks an effect whose sparks the rain quenches. The spark bodies are found by their shader, so
## this flag only documents intent (and lets a test say so).
@export var wet_sensitive := false

var _time_left := 0.0
var _playing := false
var _particles: Array[GPUParticles3D] = []
var _base_lifetime := {}
var _light_frames_left := 0.0
var _light_frames := 0.0
var _light_target: OmniLight3D
var _light_peak := 0.0
var _light_decay := 2.0


func _ready() -> void:
	_particles = _collect_particles(self)
	for p in _particles:
		_base_lifetime[p] = p.lifetime
	if not _playing:
		visible = false
		for p in _particles:
			p.emitting = false


## Restarts every particle system in the scene and starts the lifetime clock.
func play() -> void:
	visible = true
	# Only the spark lifetimes are cut by rain (see _is_wet); the effect's own clock is not, or the
	# dust sheet and the flakes would be hard-cut mid-flight in a storm.
	_time_left = duration
	_playing = true
	for p in _particles:
		var base: float = _base_lifetime.get(p, p.lifetime)
		p.lifetime = base * (VFXAtmosphere.spark_life_scale() if _is_wet(p) else 1.0)
		p.restart()
		p.emitting = true
	_on_play()


## Stops emitting without waiting for the lifetime to run out (recycled by the spawner).
func halt() -> void:
	_playing = false
	visible = false
	_light_frames_left = 0.0
	if _light_target:
		_light_target.visible = false
	for p in _particles:
		p.emitting = false


func is_playing() -> bool:
	return _playing


## Seconds left, for effects that need to know how far into their life they are.
func time_left() -> float:
	return _time_left


func _process(delta: float) -> void:
	_step_light(delta)
	if not _playing:
		return
	_time_left -= delta
	var t := clampf(_time_left / maxf(duration, 0.001), 0.0, 1.0)
	_step(t, delta)
	if _time_left <= 0.0:
		_playing = false
		visible = false
		for p in _particles:
			p.emitting = false
		finished.emit()


## t goes 1 -> 0 across the effect's life.
func _step(_t: float, _delta: float) -> void:
	pass


func _on_play() -> void:
	pass


## Rotates world gravity into this effect's own space and hands it to every spark/debris body.
##
## The bodies simulate in local coordinates (so the strike plane stays the surface that was hit), and
## an impact root is oriented with local +Y along the surface normal. That means plain world gravity
## (0,-g,0) points INTO a wall and pulls the sparks into it. Call this after setting the transform.
func apply_world_gravity(world_gravity := Vector3(0, -9.8, 0)) -> void:
	var local := global_basis.inverse() * world_gravity
	for p in _particles:
		var mat := p.process_material as ShaderMaterial
		if mat == null or mat.shader == null:
			continue
		var path := mat.shader.resource_path
		if path.ends_with("fx_spark_body.gdshader") or path.ends_with("fx_debris_body.gdshader"):
			mat.set_shader_parameter("gravity", local)


## Runs a light pulse down over exactly `frames` reference frames (60 fps), then off.
## `decay` shapes the falloff inside that window: 1 is linear, 2-3 reads as a flash.
func pulse_light(light: OmniLight3D, energy: float, frames: float, decay := 2.0) -> void:
	if light == null:
		return
	_light_target = light
	_light_peak = energy * VFXAtmosphere.light_gain()
	_light_frames = maxf(frames, 0.5)
	_light_frames_left = _light_frames
	_light_decay = decay
	light.visible = true
	light.light_energy = _light_peak


## Reference frames of light pulse still to run (0 when dark). Read by the timing test.
func light_frames_left() -> float:
	return _light_frames_left


func _step_light(delta: float) -> void:
	if _light_target == null or _light_frames_left <= 0.0:
		return
	_light_frames_left -= delta * VFXTiming.REFERENCE_FPS
	if _light_frames_left <= 0.0:
		_light_frames_left = 0.0
		_light_target.visible = false
		_light_target.light_energy = 0.0
		return
	# Renormalise so the pulse always peaks at _light_peak and lands at 0 on its last frame.
	var f := clampf(_light_frames_left / _light_frames, 0.0, 1.0)
	_light_target.light_energy = _light_peak * pow(f, _light_decay)


## Sparks are simulated by fx_spark_body, which is the only body the rain quenches: the scene file
## cannot carry a flag for us (metadata is not serialised), so the body shader is the flag.
static func _is_wet(p: GPUParticles3D) -> bool:
	var mat := p.process_material as ShaderMaterial
	if mat == null or mat.shader == null:
		return false
	return mat.shader.resource_path.ends_with("fx_spark_body.gdshader")


static func _collect_particles(node: Node) -> Array[GPUParticles3D]:
	var out: Array[GPUParticles3D] = []
	for child in node.get_children():
		if child is GPUParticles3D:
			out.append(child)
		out.append_array(_collect_particles(child))
	return out


## Sets one shader uniform on every material override in the effect (flash intensity, haze, ...).
func set_uniform(uniform: StringName, value: Variant) -> void:
	for node in find_children("*", "GeometryInstance3D", true, false):
		var geo := node as GeometryInstance3D
		var mat := geo.material_override as ShaderMaterial
		if mat:
			mat.set_shader_parameter(uniform, value)
		var surf_mat := geo.get_surface_override_material(0) as ShaderMaterial
		if surf_mat:
			surf_mat.set_shader_parameter(uniform, value)
