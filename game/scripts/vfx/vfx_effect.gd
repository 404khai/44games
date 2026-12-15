## Base class for every pooled one-shot effect in this folder.
##
## An effect scene is a Node3D holding GPUParticles3D children (and lights / quads it animates).
## The spawner instantiates a few, calls play() when it needs one, and recycles the node when the
## `finished` signal fires, so a firefight never allocates mid-shot.
##
## Scenes that run forever (ambient fields, barrel haze, trails) do not extend this: they are
## spawned once and freed by their owner.
class_name VFXEffect
extends Node3D

signal finished

## How long the scene stays alive after play(), covering the longest particle lifetime.
@export var duration := 0.6

var _time_left := 0.0
var _playing := false
var _particles: Array[GPUParticles3D] = []


func _ready() -> void:
	_particles = _collect_particles(self)
	if not _playing:
		visible = false
		for p in _particles:
			p.emitting = false


## Restarts every particle system in the scene and starts the lifetime clock.
func play() -> void:
	visible = true
	_time_left = duration
	_playing = true
	for p in _particles:
		p.restart()
		p.emitting = true
	_on_play()


## Stops emitting without waiting for the lifetime to run out (recycled by the spawner).
func halt() -> void:
	_playing = false
	visible = false
	for p in _particles:
		p.emitting = false


func is_playing() -> bool:
	return _playing


## Seconds left, for effects that need to know how far into their life they are.
func time_left() -> float:
	return _time_left


func _process(delta: float) -> void:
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
