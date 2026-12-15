## The squad: shared alerting, outnumber checks, callouts and reinforcement requests.
## Agents of one encounter share a squad, so a shot fired in a room wakes the room.
class_name EnemySquad
extends Node

signal callout(agent: Node, line: String, position: Vector3)
signal member_died(agent: Node)
signal reinforcement_requested(position: Vector3)

var members: Array[Node] = []
var alerted_total := 0
var squad_id: StringName = &"warden-1"


func _ready() -> void:
	add_to_group(&"enemy_squads")


## Any loud event (gunfire, a shell hitting the floor) reaches every squad in earshot.
static func report_sound(tree: SceneTree, position: Vector3, source: Node = null) -> void:
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"enemy_squads"):
		var squad := node as EnemySquad
		if squad:
			squad.broadcast_sound(position, source)


func register(agent: Node) -> void:
	if agent not in members:
		members.append(agent)


func unregister(agent: Node) -> void:
	members.erase(agent)


func alive_members() -> int:
	var count := 0
	for member in members:
		if is_instance_valid(member) and member.has_method(&"is_alive") and bool(member.call(&"is_alive")):
			count += 1
	return count


func members_near(position: Vector3, radius: float) -> int:
	var count := 0
	for member in members:
		if not is_instance_valid(member) or not member.has_method(&"is_alive"):
			continue
		if not bool(member.call(&"is_alive")):
			continue
		if (member as Node3D).global_position.distance_to(position) <= radius:
			count += 1
	return count


## One agent saw something: everyone within earshot turns to look at that spot.
func broadcast_alert(position: Vector3, source: Node = null, radius := 40.0) -> void:
	alerted_total += 1
	for member in members:
		if not is_instance_valid(member) or member == source:
			continue
		if not member.has_method(&"receive_squad_alert"):
			continue
		if (member as Node3D).global_position.distance_to(position) <= radius:
			member.call(&"receive_squad_alert", position)


func broadcast_sound(position: Vector3, source: Node = null, radius := 22.0) -> void:
	for member in members:
		if not is_instance_valid(member) or member == source:
			continue
		if not member.has_method(&"receive_sound"):
			continue
		if (member as Node3D).global_position.distance_to(position) <= radius:
			member.call(&"receive_sound", position)


func say(agent: Node, line: String) -> void:
	if agent:
		callout.emit(agent, line, (agent as Node3D).global_position)


func notify_death(agent: Node) -> void:
	unregister(agent)
	member_died.emit(agent)


func request_reinforcements(position: Vector3) -> void:
	reinforcement_requested.emit(position)
