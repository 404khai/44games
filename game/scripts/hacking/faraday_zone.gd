## A shielded volume. A hack link that starts on one side of a Faraday zone and ends on the other
## is refused, which is the readable "you cannot deck through this room" rule: the deck reports
## FARADAY instead of pretending the node is out of range.
##
## Drop one in a level, size the box to the shielded volume, done. Nodes inside the zone are also
## unreachable from outside and vice versa.
class_name FaradayZone
extends Area3D

@export var zone_label := "FARADAY"


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	monitorable = true
	add_to_group(&"faraday_zones")


## True when the point sits inside the zone's box (local space, so rotation is respected).
func contains_point(point: Vector3) -> bool:
	var local := global_transform.affine_inverse() * point
	var box := _box()
	if box == null:
		return false
	return absf(local.x) <= box.size.x * 0.5 and absf(local.y) <= box.size.y * 0.5 \
			and absf(local.z) <= box.size.z * 0.5


## True when a link between two points is cut by this zone: one end inside, the other outside.
func blocks_link(from: Vector3, to: Vector3) -> bool:
	return contains_point(from) != contains_point(to)


func _box() -> BoxShape3D:
	for child in get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			return child.shape
	return null


## Convenience for the deck and the sight: is this link cut by any zone in the tree?
static func blocks(host: Node, from: Vector3, to: Vector3) -> bool:
	if host == null or not host.is_inside_tree():
		return false
	for node in host.get_tree().get_nodes_in_group(&"faraday_zones"):
		var zone := node as FaradayZone
		if zone and zone.blocks_link(from, to):
			return true
	return false
