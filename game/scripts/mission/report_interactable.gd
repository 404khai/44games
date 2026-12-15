## A press-to-advance interactable: side objectives and any objective that resolves on a terminal.
class_name ReportInteractable
extends Interactable

@export var objective_id: StringName = &""
@export var display := "TERMINAL"
@export var verb := "SLICE"
@export var consume := true
@export var confirmation := "LOG SLICED // %s"


func _ready() -> void:
	super()
	prompt = "%s // %s" % [verb, display]


func interact(by: Node3D) -> bool:
	var director := MissionDirector.find(self)
	if director == null:
		return false
	if objective_id != &"" and not director.report(objective_id):
		return false
	if confirmation != "":
		director.post_message(confirmation % display, &"accepted")
	if consume:
		set_available(false)
	return super(by)
