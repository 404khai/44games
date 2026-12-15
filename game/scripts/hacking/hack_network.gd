## A sector network: the graph of every HackableNode in the level, and the routing rules the deck
## uses to reach one. Direct links need line of sight and signal; a node we already own relay-hops
## the deck onward, which is what makes an early camera worth taking before the door behind it.
##
## One HackNetwork per level (or per sector group) in the tree. The deck finds it through the
## &"hack_network" group; with none present the deck falls back to direct-only links.
class_name HackNetwork
extends Node3D

## Node graph changed (a level added or removed nodes, or a rebuild found new links).
signal refreshed

## Two nodes are considered meshed when their anchors are this close.
@export var auto_link_radius := 28.0
## Require clear line of sight between two node anchors to mesh them. Off by default so mesh links
## survive the rails and pipes that fill a facility corridor.
@export var require_los_for_links := false
## Each relay hop multiplies the link's strength by this.
@export var hop_penalty := 0.82
## Hops the deck will route through before giving up.
@export var max_hops := 3
## Collision layer used for occlusion and link tests.
@export_flags_3d_physics var occlusion_mask := 1

var _nodes: Array[HackableNode] = []
var _links: Array[Vector2i] = []


func _ready() -> void:
	add_to_group(&"hack_network")
	refresh()


# --- graph --------------------------------------------------------------------------------------

func refresh() -> void:
	_nodes.clear()
	_links.clear()
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"hackable"):
		var hackable := node as HackableNode
		if hackable:
			_nodes.append(hackable)
			if not hackable.removed.is_connected(_on_node_removed):
				hackable.removed.connect(_on_node_removed)
	for i in _nodes.size():
		for j in range(i + 1, _nodes.size()):
			if _meshed(_nodes[i], _nodes[j]):
				_links.append(Vector2i(i, j))
	refreshed.emit()


## Drop every node a level or a firefight has freed. Combat destroys devices, and one dead
## reference must not blind the deck to the rest of the level.
func _prune() -> bool:
	var keep := {}
	var alive: Array[HackableNode] = []
	for i in _nodes.size():
		if is_instance_valid(_nodes[i]):
			keep[i] = alive.size()
			alive.append(_nodes[i])
	if alive.size() == _nodes.size():
		return false
	_nodes = alive
	var kept: Array[Vector2i] = []
	for link in _links:
		if keep.has(link.x) and keep.has(link.y):
			kept.append(Vector2i(keep[link.x], keep[link.y]))
	_links = kept
	return true


func _on_node_removed(_node: HackableNode) -> void:
	# The node emits this from _exit_tree, so its own references are still valid right now.
	_prune()


func nodes() -> Array[HackableNode]:
	_prune()
	return _nodes.duplicate()


func links() -> Array[Vector2i]:
	_prune()
	return _links.duplicate()


func node_index(id: String) -> int:
	_prune()
	for i in _nodes.size():
		if _nodes[i].node_id == id:
			return i
	return -1


func node_by_id(id: String) -> HackableNode:
	var i := node_index(id)
	return _nodes[i] if i >= 0 else null


func sectors() -> Array[StringName]:
	_prune()
	var out: Array[StringName] = []
	for node in _nodes:
		if not out.has(node.sector):
			out.append(node.sector)
	return out


func nodes_in(sector: StringName) -> Array[HackableNode]:
	_prune()
	var out: Array[HackableNode] = []
	for node in _nodes:
		if node.sector == sector:
			out.append(node)
	return out


func compromised_count() -> int:
	_prune()
	var count := 0
	for node in _nodes:
		if node.state == HackTypes.NodeState.COMPROMISED:
			count += 1
	return count


func neighbours(node: HackableNode) -> Array[HackableNode]:
	_prune()
	var out: Array[HackableNode] = []
	var i := _nodes.find(node)
	if i < 0:
		return out
	for link in _links:
		if link.x == i:
			out.append(_nodes[link.y])
		elif link.y == i:
			out.append(_nodes[link.x])
	return out


func _meshed(a: HackableNode, b: HackableNode) -> bool:
	if a.global_position.distance_to(b.global_position) > auto_link_radius:
		return false
	if not require_los_for_links:
		return true
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(a.anchor_position(), b.anchor_position(), occlusion_mask)
	return space.intersect_ray(query).is_empty()


# --- routing ------------------------------------------------------------------------------------

## Every node the deck can act on from `origin`, nearest-safe first. Each entry is
## {node, strength, hops, via} where `via` is the compromised node the deck hopped through (or
## null for a direct link), and `strength` already carries the hop penalties.
func reachable_from(origin: Vector3, exclude: Array = [], include_busy := false) -> Array[Dictionary]:
	_prune()
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	var entries: Array[Dictionary] = []
	var direct := {}
	var relays: Array[HackableNode] = []
	for node in _nodes:
		if node.state == HackTypes.NodeState.OFFLINE:
			continue
		var strength := node.signal_from(origin, space, occlusion_mask, exclude)
		if strength <= SignalModel.FLOOR:
			continue
		direct[node.node_id] = strength
		if node.state == HackTypes.NodeState.COMPROMISED:
			relays.append(node)
		if node.is_actionable() or (include_busy and node.state == HackTypes.NodeState.SECURE):
			entries.append({"node": node, "strength": strength, "hops": 0, "via": null})
	# Relay hops: only compromised nodes forward the deck's link onward.
	var best := {}
	for node in relays:
		best[node.node_id] = {"hops": 0, "via": null, "strength": float(direct.get(node.node_id, 1.0))}
	var frontier: Array[HackableNode] = relays.duplicate()
	var hops := 0
	while not frontier.is_empty() and hops < max_hops:
		hops += 1
		var next: Array[HackableNode] = []
		for relay in frontier:
			var relay_best: Dictionary = best.get(relay.node_id, {})
			var relay_strength := float(relay_best.get("strength", 1.0)) * hop_penalty
			for neighbour in neighbours(relay):
				if neighbour.state == HackTypes.NodeState.OFFLINE:
					continue
				if _hop_blocked(relay, neighbour):
					continue
				var known: Dictionary = best.get(neighbour.node_id, {})
				if known and int(known.hops) <= hops:
					continue
				best[neighbour.node_id] = {"hops": hops, "via": relay, "strength": relay_strength}
				if neighbour.state == HackTypes.NodeState.COMPROMISED:
					next.append(neighbour)
				elif (neighbour.is_actionable() or (include_busy and neighbour.state == HackTypes.NodeState.SECURE)) \
						and not _has_entry(entries, neighbour):
					entries.append({"node": neighbour, "strength": relay_strength,
							"hops": hops, "via": relay})
		frontier = next
	entries.sort_custom(func(a, b): return float(a.strength) > float(b.strength))
	return entries


## A relay hop is a physical link between two devices too: it cannot cross a Faraday cage, and with
## link occlusion on it has to clear the same geometry a direct link does.
func _hop_blocked(from: HackableNode, to: HackableNode) -> bool:
	var scene := get_tree().current_scene if is_inside_tree() else null
	if FaradayZone.blocks(scene, from.anchor_position(), to.anchor_position()):
		return true
	if not require_los_for_links or not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from.anchor_position(), to.anchor_position(), occlusion_mask)
	return not space.intersect_ray(query).is_empty()


func _has_entry(entries: Array[Dictionary], node: HackableNode) -> bool:
	for entry in entries:
		if entry.node == node:
			return true
	return false


## The routed link for one node: {reachable, strength, hops, via}.
func route_to(node: HackableNode, origin: Vector3, exclude: Array = []) -> Dictionary:
	for entry in reachable_from(origin, exclude, true):
		if entry.node == node:
			return {"reachable": true, "strength": entry.strength, "hops": entry.hops, "via": entry.via}
	return {"reachable": false, "strength": 0.0, "hops": -1, "via": null}


## Why a node cannot be reached, for the HUD's diagnosis line.
func unreachable_reason(node: HackableNode, origin: Vector3, exclude: Array = []) -> int:
	if node.faraday_blocked(origin):
		return HackTypes.Failure.FARADAY
	if node.state == HackTypes.NodeState.OFFLINE:
		return HackTypes.Failure.BLOCKED
	if origin.distance_to(node.anchor_position()) > node.reach() * SignalModel.CUTOFF_FRACTION:
		return HackTypes.Failure.OUT_OF_RANGE
	return HackTypes.Failure.BLOCKED
