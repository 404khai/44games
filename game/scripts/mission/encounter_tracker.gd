## One fight in the level. Combat (or a debug hook) reports each defeated unit; the director saves
## a cleared encounter to the checkpoint and skips it when the runner continues from there.
class_name EncounterTracker
extends Node3D

signal cleared(encounter_id: StringName)

@export var encounter_id: StringName = &"encounter"
@export var display := "ATRIUM"
@export var units: Array[NodePath] = []

var is_cleared := false
var remaining := 0


func _ready() -> void:
	add_to_group(&"encounter_tracker")
	remaining = units.size()
	var director := MissionDirector.find(self)
	if director:
		director.register_encounter(self)


## Combat calls this for a defeated unit; a unit outside the list is ignored.
func notify_defeated(unit: Node = null) -> void:
	if is_cleared:
		return
	if unit != null and not _tracked(unit):
		return
	remaining = maxi(remaining - 1, 0)
	if remaining == 0:
		_mark_cleared()


## Debug/test shortcut: the whole fight is over.
func force_cleared() -> void:
	remaining = 0
	_mark_cleared()


func apply_saved_clear(silent := true) -> void:
	is_cleared = true
	remaining = 0
	for path in units:
		var unit := get_node_or_null(path) as Node3D
		if unit:
			unit.visible = false
			unit.process_mode = Node.PROCESS_MODE_DISABLED
			var body := unit as CollisionObject3D
			if body:
				body.collision_layer = 0
	if not silent:
		cleared.emit(encounter_id)


func _mark_cleared() -> void:
	if is_cleared:
		return
	is_cleared = true
	cleared.emit(encounter_id)
	var director := MissionDirector.find(self)
	if director:
		director.encounter_cleared(encounter_id)


func _tracked(unit: Node) -> bool:
	for path in units:
		if get_node_or_null(path) == unit:
			return true
	return false
