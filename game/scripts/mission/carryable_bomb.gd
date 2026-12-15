## The objective charge. It starts in a cradle, is lifted into the runner's rig, can be dropped
## under fire, and is delivered into the extraction rig.
class_name CarryableBomb
extends Interactable

signal state_changed(bomb: CarryableBomb, state: int)

enum State { CRADLED, CARRIED, DROPPED }

@export var objective_id: StringName = &"retrieve_bomb"
@export var display_name := "BREACH CHARGE"
## Refused pickup line when the objective is not live yet.
@export var locked_message := "THE CRADLE IS SEALED // CLEARANCE REQUIRED"

var state: State = State.CRADLED

@onready var model: Node3D = get_node_or_null(^"Model")


func can_interact(by: Node3D) -> bool:
	if state == State.CARRIED or not super(by):
		return false
	var director := MissionDirector.find(self)
	if director == null:
		return true
	return director.may_lift(self)


func interaction_text(_by: Node3D) -> String:
	if state == State.DROPPED:
		return "LIFT // %s" % display_name
	return "LIFT // %s OFF THE CRADLE" % display_name


func interact(by: Node3D) -> bool:
	var director := MissionDirector.find(self)
	if director == null:
		return false
	return director.request_carry(self)


func mark_carried() -> void:
	state = State.CARRIED
	set_available(false)
	state_changed.emit(self, state)


func mark_dropped(at: Vector3) -> void:
	state = State.DROPPED
	set_available(true)
	global_position = Vector3(at.x, at.y + 0.28, at.z)
	visible = true
	state_changed.emit(self, state)


func mark_delivered() -> void:
	state = State.DROPPED
	set_available(false)
	visible = false
	state_changed.emit(self, state)


func place_in_cradle() -> void:
	state = State.CRADLED
	set_available(true)
	visible = true
	state_changed.emit(self, state)
