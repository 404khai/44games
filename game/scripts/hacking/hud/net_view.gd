## The deck's network view: a polar graph of every node the deck can reach, centred on the runner.
## Distance from the centre is link distance, ring count is hops through nodes we already own, and
## the route to the selected node is drawn as a bright acid path. The same widget draws into the
## HUD panel and (through a SubViewport) onto the deck's own screen.
class_name NetView
extends Control

var deck: CyberDeck

var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(target: CyberDeck) -> void:
	deck = target


func _process(delta: float) -> void:
	if deck and deck.deployed:
		_t += delta
		queue_redraw()


func _draw() -> void:
	var font_display := load(HackKit.FONT_DISPLAY)
	var font_mono := load(HackKit.FONT_MONO)
	draw_rect(Rect2(Vector2.ZERO, size), Color(HackKit.VOID, 0.86))
	# Frame and grid.
	_border()
	var centre := size * 0.5
	var radius := minf(size.x, size.y) * 0.42
	draw_string(font_mono, Vector2(14, 22), "NETWORK  //  DECK LINK", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.CYAN)
	if deck == null:
		return
	# Rings by hop count.
	var rings: Array[float] = [1.0, 2.0, 3.0]
	for hop in rings:
		var r: float = radius * 0.34 * hop
		draw_arc(centre, r, 0.0, TAU, 64, Color(HackKit.STEEL, 0.14), 1.0)
		draw_string(font_mono, Vector2(centre.x + r - 30, centre.y - 4), "%d HOP" % int(hop) if hop == 1.0 else "%d HOPS" % int(hop),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(HackKit.STEEL, 0.35))
	# Sector spokes.
	for sector in _sectors():
		var angle := _sector_angle(sector)
		draw_line(centre, centre + Vector2(cos(angle), sin(angle)) * radius, Color(HackKit.STEEL, 0.08), 1.0)
	# Links between nodes.
	var positions := _positions(centre, radius)
	var network := _network()
	if network:
		var graph := network.nodes()
		for link in network.links():
			if link.x >= graph.size() or link.y >= graph.size():
				continue
			if not is_instance_valid(graph[link.x]) or not is_instance_valid(graph[link.y]):
				continue
			var a: HackableNode = graph[link.x]
			var b: HackableNode = graph[link.y]
			if positions.has(a) and positions.has(b):
				var owned := a.state == HackTypes.NodeState.COMPROMISED or b.state == HackTypes.NodeState.COMPROMISED
				draw_line(positions[a], positions[b], Color(HackKit.ACID if owned else HackKit.STEEL, 0.22), 1.0)
	# Runner at the centre.
	draw_circle(centre, 6.0, HackKit.ACID)
	draw_string(font_mono, centre + Vector2(12, 5), "DECK", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HackKit.ACID)
	# Route to the selection.
	var entry := deck.selected_entry()
	if not entry.is_empty():
		var node: HackableNode = entry.node
		if positions.has(node):
			var target: Vector2 = positions[node]
			if entry.get("via"):
				var via: HackableNode = entry.via
				if positions.has(via):
					draw_line(centre, positions[via], Color(HackKit.ACID, 0.8), 2.0)
					draw_line(positions[via], target, Color(HackKit.ACID, 0.8), 2.0)
			else:
				draw_dashed_line(centre, target, Color(HackKit.ACID, 0.8), 2.0, 6.0)
	# Nodes.
	for node in positions:
		var pos: Vector2 = positions[node]
		var colour := HackTypes.state_colour(node.state)
		var selected: bool = entry.get("node", null) == node
		var size_px := 9.0 if selected else 6.0
		draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -size_px), pos + Vector2(size_px, 0),
				pos + Vector2(0, size_px), pos + Vector2(-size_px, 0)]), colour)
		if selected:
			draw_arc(pos, 16.0, _t * 1.8, _t * 1.8 + PI * 1.2, 16, HackKit.ACID, 2.0)
			draw_arc(pos, 22.0, -_t * 1.2, -_t * 1.2 + PI * 0.7, 16, Color(HackKit.ACID, 0.4), 1.0)
		var label := "%s %s" % [node.code(), node.display_name()]
		draw_string(font_mono, pos + Vector2(12, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				HackKit.BONE if selected else Color(HackKit.BONE, 0.7))
		if selected:
			var strength: float = 0.0
			if network:
				strength = float(network.route_to(node, _eye(), deck._exclude()).strength)
			draw_string(font_mono, pos + Vector2(12, 18), HackTypes.signal_text(strength), HORIZONTAL_ALIGNMENT_LEFT, -1,
					11, HackKit.CYAN)
	# Legend.
	var y := size.y - 54
	draw_string(font_mono, Vector2(14, y), "\u25c6 SECURE   \u25c6 COMPROMISED   \u25c6 LOCKED OUT   \u25c6 OFFLINE",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HackKit.STEEL)
	draw_string(font_display, Vector2(14, size.y - 18), "SECTOR %s  //  %d NODES IN REACH" % [
			String(entry.node.sector) if not entry.is_empty() else "-", positions.size()],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HackKit.BONE)


func _positions(centre: Vector2, radius: float) -> Dictionary:
	var out := {}
	if deck == null:
		return out
	var eye := _eye()
	# Even angular spacing by world bearing keeps labels apart; hop count sets the ring, so a relay
	# chain reads outward from the deck.
	var bearing := []
	for entry in deck.entries:
		var node: HackableNode = entry.node
		if node == null or not is_instance_valid(node):
			continue
		var to := node.anchor_position() - eye
		bearing.append({"node": node, "angle": atan2(to.x, -to.z), "hops": int(entry.hops)})
	if bearing.is_empty():
		return out
	bearing.sort_custom(func(a, b): return float(a.angle) < float(b.angle))
	var count := bearing.size()
	for i in count:
		var item: Dictionary = bearing[i]
		var angle := TAU * i / count - PI * 0.5
		var ring: float = 0.34 + 0.26 * clampf(item.hops, 0, 3)
		out[item.node] = centre + Vector2(cos(angle), sin(angle)) * radius * ring
	return out


func _sectors() -> Array:
	var network := _network()
	return network.sectors() if network else []


func _sector_angle(sector: StringName) -> float:
	var sectors := _sectors()
	if sectors.is_empty():
		return 0.0
	return TAU * sectors.find(sector) / float(sectors.size()) - PI * 0.5


func _network() -> HackNetwork:
	if not is_inside_tree():
		return null
	var nodes := get_tree().get_nodes_in_group(&"hack_network")
	return nodes[0] as HackNetwork if not nodes.is_empty() else null


func _camera() -> Camera3D:
	if deck == null or deck.player == null:
		return null
	var rig: Node = deck.player.get("camera_rig") if "camera_rig" in deck.player else null
	if rig == null:
		return null
	return rig.get("camera") as Camera3D


func _eye() -> Vector3:
	if deck:
		return deck._eye()
	return Vector3.ZERO


func _forward() -> Vector3:
	var camera := _camera()
	return -camera.global_basis.z if camera else Vector3.FORWARD


func _border() -> void:
	var rect := Rect2(Vector2(1, 1), size - Vector2(2, 2))
	draw_rect(rect, Color(HackKit.CYAN, 0.35), false, 1.0)
	var arm := 18.0
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var sx := 1.0 if corner.x < size.x * 0.5 else -1.0
		var sy := 1.0 if corner.y < size.y * 0.5 else -1.0
		draw_line(corner, corner + Vector2(arm * sx, 0), HackKit.CYAN, 2.0)
		draw_line(corner, corner + Vector2(0, arm * sy), HackKit.CYAN, 2.0)
