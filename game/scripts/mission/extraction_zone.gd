## The extraction pad: hold the zone with the charge in hand and the manta comes in. Pressure
## beats escalate while the hold runs; a node in the "encounter_spawner" group can answer them.
class_name ExtractionZone
extends Area3D

signal hold_changed(progress: float, remaining: float)
signal pressure_beat(level: int)
signal dismissed

@export var hold_seconds := 20.0
@export var objective_id: StringName = &"extraction"
@export var required_item: StringName = &"bomb"
@export var drain_scale := 1.6
@export var pressure_interval := 6.0
@export var max_pressure := 3

var progress := 0.0
var inside := false
var holding := false
var finished := false
var pressure_level := 0

var _pressure_clock := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	add_to_group(&"extraction_zone")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func remaining() -> float:
	return maxf(hold_seconds - progress, 0.0)


func fraction() -> float:
	return clampf(progress / maxf(hold_seconds, 0.001), 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if finished:
		return
	var director := MissionDirector.find(self)
	if director == null:
		return
	holding = director.is_carrying() or director.belt.has_item(required_item)
	var running := inside and holding
	if running:
		progress = minf(progress + delta, hold_seconds)
		_pressure_clock += delta
		if _pressure_clock >= pressure_interval and pressure_level < max_pressure:
			_pressure_clock = 0.0
			pressure_level += 1
			director.post_message("HOSTILES INBOUND // WAVE %02d" % pressure_level, &"alarm")
			_ask_for_pressure(pressure_level)
			pressure_beat.emit(pressure_level)
	else:
		progress = maxf(progress - delta * drain_scale, 0.0)
		_pressure_clock = 0.0
		if progress <= 0.0:
			pressure_level = 0
	hold_changed.emit(fraction(), remaining())
	if progress >= hold_seconds:
		finished = true
		director.complete_extraction(self)
		dismissed.emit()


func _ask_for_pressure(level: int) -> void:
	for node in get_tree().get_nodes_in_group(&"encounter_spawner"):
		if node.has_method(&"request_wave"):
			node.call(&"request_wave", self, level)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		inside = true


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		inside = false
