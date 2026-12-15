## Finds what the runner is looking at. A short ray from the camera picks interactables on
## layer 4; a proximity pass over the same group catches the small props (the ID chip is 7 cm)
## that the central ray slips past.
class_name InteractSensor
extends Node3D

signal target_changed(target: Interactable)

@export var reach := 3.4
@export var proximity := 2.2
## Interactables behind this dot product with the view direction are ignored in the fallback pass.
@export var cone_dot := 0.25

var player: Node3D
var target: Interactable


func _ready() -> void:
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	var found := _ray_target()
	if found == null:
		found = _nearest_target()
	if found == target:
		return
	if is_instance_valid(target):
		target.set_focused(false)
	target = found
	if is_instance_valid(target):
		target.set_focused(true)
	target_changed.emit(target)


func current() -> Interactable:
	if is_instance_valid(target) and target.can_interact(player):
		return target
	return null


func clear() -> void:
	if is_instance_valid(target):
		target.set_focused(false)
	target = null
	target_changed.emit(null)


func _ray_target() -> Interactable:
	if not is_inside_tree() or player == null:
		return null
	var space := get_world_3d().direct_space_state
	if space == null:
		return null
	var from := global_position
	var to := from - global_basis.z * reach
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = 8
	if player is CollisionObject3D:
		query.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return null
	var node := hit.get("collider") as Interactable
	if node == null or not node.can_interact(player):
		return null
	return node


func _nearest_target() -> Interactable:
	if player == null or not is_inside_tree():
		return null
	var view := -global_basis.z
	var origin := player.global_position
	var best: Interactable = null
	var best_distance := proximity
	for node in get_tree().get_nodes_in_group(&"interactable"):
		var one := node as Interactable
		if one == null or not one.can_interact(player):
			continue
		var to_item := one.global_position - origin
		var distance := to_item.length()
		if distance > proximity:
			continue
		var flat := Vector3(to_item.x, 0.0, to_item.z)
		if flat.length() > 0.4 and view.normalized().dot(flat.normalized()) < cone_dot:
			continue
		if distance < best_distance:
			best = one
			best_distance = distance
	return best
