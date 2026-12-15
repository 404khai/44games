## Sector transition checkpoint. Walking through stores objective state, the belt and the cleared
## encounters, and moves the respawn transform here.
class_name CheckpointZone
extends Area3D

signal reached(tag: StringName)

@export var tag: StringName = &"checkpoint"
@export var display := "SEC-02"
## Marker the runner respawns at. Defaults to this zone's own origin.
@export var spawn: NodePath
@export var saved_message := "CHECKPOINT // %s"

var _used := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	body_entered.connect(_on_body_entered)


func respawn_transform() -> Transform3D:
	var marker := get_node_or_null(spawn) as Node3D
	if marker:
		return marker.global_transform
	var here := global_transform
	here.origin.y += 0.1
	return here


func _on_body_entered(body: Node3D) -> void:
	if _used or not body.is_in_group(&"player"):
		return
	var director := MissionDirector.find(self)
	if director == null:
		return
	_used = true
	director.save_checkpoint(tag, respawn_transform(), saved_message % display)
	reached.emit(tag)
