## The world half of the cyber sight: wireframe cages built from real geometry on every enemy and
## every hackable surface in reach, and a denser cage with a sweeping scan band on whatever the
## sight is resolving. Enemies read in the Neuromancer's magenta, hackables in their own state
## colour, so a compromised camera is visibly ours from across the room.
class_name CyberSightVisuals
extends Node3D

const ENEMY_COLOUR := Color("#FF1E9E")
const NODE_SECURE := Color("#22E0D6")
const SCAN_RANGE := 34.0
const REFRESH := 0.22

var sight: CyberSight

var _cages: Dictionary = {}
var _refresh_t := 0.0
var _sweep := 0.0


func _process(delta: float) -> void:
	if sight == null:
		return
	if not sight.active:
		_set_visible(false)
		return
	_set_visible(true)
	_sweep += delta
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = REFRESH
		_refresh()
	_drive_scan()


func _set_visible(value: bool) -> void:
	for key in _cages.keys():
		var outline: GeometryOutline = _cages[key].outline
		if is_instance_valid(outline):
			outline.visible = value


func _refresh() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var eye := _eye()
	var wanted := {}
	for node in tree.get_nodes_in_group(&"enemies"):
		if _in_range(node, eye) and QuickhackEffects.is_alive(node):
			wanted[_root_of(node).get_instance_id()] = {"root": _root_of(node), "colour": ENEMY_COLOUR}
	for node in tree.get_nodes_in_group(&"hackable"):
		var hackable := node as HackableNode
		if hackable == null or hackable.state == HackTypes.NodeState.OFFLINE:
			continue
		if not _in_range(hackable, eye):
			continue
		var root := _root_of(hackable)
		wanted[root.get_instance_id()] = {"root": root, "colour": _node_colour(hackable)}
	if sight.lock_target != null and is_instance_valid(sight.lock_target):
		var target_root := _root_of(sight.lock_target)
		var id := target_root.get_instance_id()
		var colour: Color = ENEMY_COLOUR if sight.lock_kind == &"enemy" else NODE_SECURE
		if wanted.has(id):
			colour = wanted[id].colour
		wanted[id] = {"root": target_root, "colour": colour, "dense": true}
	# Drop cages whose object died or left the sight.
	for key in _cages.keys():
		if not wanted.has(key):
			var stale: GeometryOutline = _cages[key].outline
			if is_instance_valid(stale):
				stale.queue_free()
			_cages.erase(key)
	# Build or upgrade cages.
	for key in wanted:
		var entry: Dictionary = wanted[key]
		var root: Node3D = entry.root
		var dense: bool = entry.get("dense", false)
		if _cages.has(key):
			var existing: Dictionary = _cages[key]
			var outline: GeometryOutline = existing.outline
			if is_instance_valid(outline):
				outline.set_colour(entry.colour)
				if bool(existing.get("dense", false)) == dense:
					continue
				outline.queue_free()
			_cages.erase(key)
		var fresh := GeometryOutline.build(root, entry.colour, dense, 3.4 if dense else 1.8)
		if fresh == null:
			continue
		fresh.set_alpha(1.0 if dense else 0.55)
		_cages[key] = {"outline": fresh, "dense": dense}


func _drive_scan() -> void:
	var target := sight.lock_target
	for key in _cages.keys():
		var entry: Dictionary = _cages[key]
		var outline: GeometryOutline = entry.outline
		if not is_instance_valid(outline):
			continue
		if target != null and is_instance_valid(target) and key == _root_of(target).get_instance_id():
			var span := outline.height()
			var progress := sight.scan if not sight.lock_resolved else 0.5 + 0.5 * sin(_sweep * 2.6)
			outline.set_scan(-span * 0.1 + span * 1.2 * clampf(progress, 0.0, 1.0))
			outline.set_alpha(1.0)
		else:
			outline.set_scan(-999.0)


func _node_colour(hackable: HackableNode) -> Color:
	match hackable.state:
		HackTypes.NodeState.COMPROMISED:
			return HackKit.ACID
		HackTypes.NodeState.LOCKED_OUT:
			return HackKit.SIGNAL_RED
	return NODE_SECURE


## The node a cage hangs on: the hackable component itself may be an empty marker beside the prop.
func _root_of(node: Node) -> Node3D:
	if node is Node3D and node.get_child_count() > 0 and _has_meshes(node):
		return node as Node3D
	var parent := node.get_parent()
	if parent is Node3D:
		return parent as Node3D
	return node as Node3D


func _has_meshes(node: Node) -> bool:
	for child in node.find_children("*", "MeshInstance3D", true, false):
		if (child as MeshInstance3D).name != "HackOutline":
			return true
	return false


func _in_range(node: Node, eye: Vector3) -> bool:
	if not node is Node3D:
		return false
	return (node as Node3D).global_position.distance_to(eye) <= SCAN_RANGE


func _eye() -> Vector3:
	if sight and sight.camera and is_instance_valid(sight.camera):
		return sight.camera.global_position
	return global_position
