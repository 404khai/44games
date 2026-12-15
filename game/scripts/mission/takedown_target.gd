## The mark: WD-00, the duty officer who carries the sector two chip. Until combat lands this is
## the takedown interaction itself; when it does, the AI calls notify_takedown() on the corpse.
class_name TakedownTarget
extends Interactable

signal taken_down

@export var objective_id: StringName = &"takedown_officer"
@export var display := "WD-00 // DUTY OFFICER"
@export var reveal: Array[NodePath] = []
@export var collapse_degrees := 84.0

var down := false

@onready var model: Node3D = get_node_or_null(^"Model")


func _ready() -> void:
	super()
	prompt = "TAKE DOWN // %s" % display
	for path in reveal:
		var node := get_node_or_null(path) as Node3D
		if node:
			node.visible = false


func can_interact(by: Node3D) -> bool:
	return not down and super(by)


func interaction_text(_by: Node3D) -> String:
	return "TAKE DOWN // %s" % display


func interact(by: Node3D) -> bool:
	if down:
		return false
	var director := MissionDirector.find(self)
	if director == null:
		return false
	director.register_takedown(objective_id)
	notify_takedown()
	director.post_message("WD-00 DOWN // TAKE THE CHIP", &"accepted")
	return super(by)


## Combat's entry point: the officer is already dead, this only plays the collapse and the loot.
func notify_takedown() -> void:
	if down:
		return
	down = true
	set_available(false)
	if model:
		var tween := create_tween()
		tween.tween_property(model, ^"rotation:x", deg_to_rad(collapse_degrees), 0.55)
	for path in reveal:
		var node := get_node_or_null(path) as Node3D
		if node:
			node.visible = true
			if node is Interactable:
				(node as Interactable).set_available(true)
	taken_down.emit()
