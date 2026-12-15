## Answers extraction pressure beats by putting placeholders on the field. The pad asks for a
## wave; this spawns the next size up from a ring of spawn markers.
class_name PressureSpawner
extends Node3D

@export var unit_scene: PackedScene
@export var unit_script: Script
@export var wave_sizes: Array[int] = [2, 3, 4]
@export var spawners: Array[NodePath] = []

var waves := 0


func _ready() -> void:
	add_to_group(&"encounter_spawner")


func request_wave(zone: Node3D, level: int) -> void:
	waves = maxi(waves, level)
	var size := wave_sizes[clampi(level - 1, 0, wave_sizes.size() - 1)] if not wave_sizes.is_empty() else 2
	var director := MissionDirector.find(self)
	var target: Node3D = director.player if director and director.player else null
	for i in size:
		if unit_scene == null or spawners.is_empty():
			return
		var marker := get_node_or_null(spawners[i % spawners.size()]) as Node3D
		if marker == null:
			continue
		var unit := unit_scene.instantiate() as Node3D
		if unit_script and unit.get_script() == null:
			unit.set_script(unit_script)
		add_child(unit)
		unit.global_position = marker.global_position
		unit.set(&"target", target)
		if zone:
			unit.set(&"target", target)
