## A volume that advances the mission when the runner walks into it: reaching the facility,
## descending a deck, finding the chamber. Counted objectives take one unit per deck.
class_name MissionTrigger
extends Area3D

signal triggered(objective_id: StringName)

enum Mode { REPORT, PROGRESS }

@export var objective_id: StringName = &""
@export var mode: Mode = Mode.REPORT
@export var count := 1
@export var once := true
@export var player_only := true

var _used := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _used and once:
		return
	if player_only and not body.is_in_group(&"player"):
		return
	var director := MissionDirector.find(self)
	if director == null:
		return
	_used = true
	if mode == Mode.PROGRESS:
		director.progress_objective(objective_id, count)
	else:
		director.report(objective_id)
	triggered.emit(objective_id)
