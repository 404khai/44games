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
var _inside := false
var _retry_left := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	set_physics_process(not once)


## A trigger that is not spent by its first crossing stays armed while the runner stands in it,
## so a volume reached before its objective was live still reports once the graph opens it.
func _physics_process(delta: float) -> void:
	if not _inside or once:
		return
	_retry_left -= delta
	if _retry_left > 0.0:
		return
	_retry_left = 0.5
	_fire()


func _on_body_exited(body: Node3D) -> void:
	if player_only and not body.is_in_group(&"player"):
		return
	_inside = false


func _on_body_entered(body: Node3D) -> void:
	if player_only and not body.is_in_group(&"player"):
		return
	_inside = true
	_fire()


func _fire() -> void:
	if _used and once:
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
