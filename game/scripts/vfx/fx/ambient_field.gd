## Long-lived world field: fog motes, ash, embers, ceiling dust, rain or shoreline spray.
##
## One GPUParticles3D filling a box, with particles in world space so they drift past a moving
## player instead of being dragged with them. When follow_target is set the box recentres on it, and
## the emitter is snapped to a grid step so the field never visibly jitters.
class_name VFXAmbient
extends Node3D

@export var follow_target_path: NodePath
## Half-extents of the emitter box, metres.
@export var box := Vector3(14, 6, 14)
@export var snap := 0.0
@export var follow_offset := Vector3(0, 2.0, 0)
@export var active := true

var _particles: GPUParticles3D
var _target: Node3D
var _last_center := Vector3.INF


func _ready() -> void:
	_particles = find_children("*", "GPUParticles3D", true, false)[0] as GPUParticles3D
	var shape := _particles.process_material as ParticleProcessMaterial
	if shape:
		shape.emission_box_extents = box
	_particles.emitting = active
	if not follow_target_path.is_empty():
		_target = get_node_or_null(follow_target_path) as Node3D
	_snap_to_target()


func _process(_delta: float) -> void:
	if _target:
		_snap_to_target()


## Recentres the emitter box on `target` each frame (normally the player).
func follow(target: Node3D) -> void:
	_target = target
	_snap_to_target()


func set_active(value: bool) -> void:
	active = value
	if _particles:
		_particles.emitting = value


func _snap_to_target() -> void:
	if _target == null:
		return
	var center := _target.global_position + follow_offset
	if snap > 0.0:
		center = center.snapped(Vector3.ONE * snap)
	if center.distance_squared_to(_last_center) < 0.0004:
		return
	_last_center = center
	global_position = center
