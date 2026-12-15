## Ambience director: looping beds for each place, plus randomised one-shots around the listener.
##
## Beds cross-fade over two seconds; one-shots are scattered on a Poisson-ish timer inside a
## radius around the active camera, so vegetation rustle and water drips arrive from a direction
## rather than from the middle of the player's head. Levels can attach authored emitters later by
## adding Node3D markers to `emitters`, which biases the scatter toward those points.
##
##   Audio.ambience.play_set(&"island" | &"island_rain" | &"facility" | &"dropship" | &"freefall")
##   Audio.ambience.stop_all()
class_name AmbienceDirector
extends Node

var current: StringName = &""
var emitters: Array[Node3D] = []
var radius := 11.0
var density_scale := 1.0
var enabled := true

var _manager: Node
var _beds: Dictionary = {}
var _oneshots: Array = []
var _density := 0.0
var _timer := 0.0


func setup(manager: Node) -> void:
	_manager = manager


func play_set(set_name: StringName, crossfade := 2.0) -> void:
	if set_name == current:
		return
	var sets: Dictionary = _manager.manifest.get("ambience", {})
	var entry: Dictionary = sets.get(String(set_name), {})
	if entry.is_empty():
		push_warning("AmbienceDirector: unknown set %s" % set_name)
		return
	current = set_name
	var wanted: Array = entry.get("beds", [])
	for bed_event: StringName in _beds.keys():
		if not wanted.has(String(bed_event)):
			_manager.stop_loop(bed_event, crossfade)
			_beds.erase(bed_event)
	for bed: String in wanted:
		var event := StringName(bed)
		if _beds.has(event):
			continue
		var player: Node = _manager.play_loop(event)
		if player != null:
			_beds[event] = player
			_manager.fade_loop(event, 0.0, crossfade)
	_oneshots = entry.get("oneshots", [])
	_density = float(entry.get("density_per_second", 0.0)) * density_scale
	_timer = 0.0


func stop_all() -> void:
	for bed_event: StringName in _beds.keys():
		_manager.stop_loop(bed_event, 1.0)
	_beds.clear()
	_oneshots = []
	_density = 0.0
	current = &""


## Fire one ambient one-shot now, e.g. from a scripted moment or a gameplay trigger.
func one_shot(event: StringName, at: Vector3) -> void:
	_manager.play(event, at)


func _process(delta: float) -> void:
	if not enabled or _density <= 0.0 or _oneshots.is_empty():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	# exponential inter-arrival: the documented rate *is* the rate, not a coincidence of constants
	_timer = -log(maxf(1.0 - randf(), 0.0001)) / maxf(_density, 0.001)
	var camera := get_viewport().get_camera_3d()
	var origin := camera.global_position if camera != null and is_instance_valid(camera) else Vector3.ZERO
	var point := origin
	if not emitters.is_empty():
		point = emitters.pick_random().global_position
	else:
		var angle := randf() * TAU
		var distance := randf_range(radius * 0.35, radius)
		point = origin + Vector3(cos(angle) * distance, randf_range(-1.5, 2.5),
			sin(angle) * distance)
	var event := StringName(str(_oneshots.pick_random()))
	if _manager.has_event(event):
		_manager.play(event, point)
	_timer = -log(maxf(1.0 - randf(), 0.0001)) / maxf(_density, 0.001)


func beds() -> PackedStringArray:
	var names := PackedStringArray()
	for key: StringName in _beds.keys():
		names.append(String(key))
	return names
