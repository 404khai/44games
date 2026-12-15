## Anything the runner can press E on. Lives on physics layer 4 ("interactables") as an Area3D so
## the mission sensor can find it with an area ray and the world stays out of the way.
class_name Interactable
extends Area3D

signal interacted(by: Node3D)

## Verb line shown in the prompt, e.g. "RETRIEVE // WD-00 ID CHIP".
@export var prompt := "INTERACT"
## Set false once the interaction has been used up.
@export var available := true

var focused := false


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	monitoring = false
	monitorable = true
	add_to_group(&"interactable")


func can_interact(_by: Node3D) -> bool:
	return available and is_visible_in_tree() and not is_queued_for_deletion()


## Full prompt text including the key hint.
func interaction_text(_by: Node3D) -> String:
	return prompt


func interact(by: Node3D) -> bool:
	interacted.emit(by)
	return true


## Called by the sensor when the player looks at or away from this interactable.
func set_focused(value: bool) -> void:
	if focused == value:
		return
	focused = value
	_on_focus_changed(value)


func _on_focus_changed(_value: bool) -> void:
	pass


func set_available(value: bool) -> void:
	available = value
	if not value:
		set_focused(false)
