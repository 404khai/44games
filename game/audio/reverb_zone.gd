## A room's acoustic signature. Drop one AudioReverbZone (an Area3D) into a space and the wet send
## for the sfx bus, plus the ambience set, follow the player in and out of it.
##
##   * `room`    small concrete rooms, corridors, plant rooms
##   * `hall`    the facility's open bays and stairwells
##   * `outdoor` the island: no building reverb, the world's own air and surf
##
## Overlapping zones resolve last-one-wins on entry and restore `outdoor` on exit, which is the
## behaviour a levelled exploration shooter wants: the room you are actually in is the one you hear.
class_name AudioReverbZone
extends Area3D

@export_enum("outdoor", "room", "hall") var zone: String = "room"
@export var wet_scale := 1.0
## Optional ambience set to switch to while the player is inside (island, facility, ...).
@export var ambience_set: StringName = &""
@export var duck_db := 0.0

var _occupants := 0


func _ready() -> void:
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if not _is_player(body):
		return
	_occupants += 1
	var audio := _audio()
	if audio == null:
		return
	audio.enter_reverb_zone(StringName("%d" % get_instance_id()), StringName(zone))
	if not ambience_set.is_empty():
		audio.ambience.play_set(ambience_set)
	if duck_db != 0.0:
		audio.duck("ambience", duck_db, 604800.0)


func _on_body_exited(body: Node3D) -> void:
	if not _is_player(body):
		return
	_occupants = maxi(_occupants - 1, 0)
	if _occupants > 0:
		return
	var audio := _audio()
	if audio == null:
		return
	audio.exit_reverb_zone(StringName("%d" % get_instance_id()))
	if duck_db != 0.0:
		audio.unduck("ambience")


func _is_player(body: Node3D) -> bool:
	return body is ThirdPersonCharacter or body.is_in_group(&"player")


func _audio() -> Node:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.root.get_node_or_null(^"/root/Audio")
