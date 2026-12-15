## The hacking debug draw (F3): the whole network in the world — nodes labelled with their code,
## state and live signal, mesh links, and the route the deck would take — plus a corner read-out of
## sectors, alerts, trace and the uplink window.
##
## Level threads use this to check a network they placed in the editor: place HackableNodes, press
## F3 in play, and the graph (and any gap that breaks a route) is visible.
class_name HackDebugOverlay
extends Node3D

const REFRESH := 0.3

var shown := false

var _mesh: MeshInstance3D
var _readout: Label
var _labels: Dictionary = {}
var _refresh_t := 0.0


func _ready() -> void:
	visible = false
	_mesh = MeshInstance3D.new()
	_mesh.name = "Lines"
	_mesh.top_level = true
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	var layer := CanvasLayer.new()
	layer.name = "Readout"
	add_child(layer)
	_readout = Label.new()
	_readout.position = Vector2(24, 108)
	_readout.add_theme_font_override("font", load(HackKit.FONT_MONO))
	_readout.add_theme_font_size_override("font_size", 15)
	_readout.add_theme_color_override("font_color", HackKit.ACID)
	_readout.add_theme_color_override("font_shadow_color", Color(HackKit.VOID, 0.8))
	_readout.add_theme_constant_override("shadow_offset_x", 1)
	_readout.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_readout)
	layer.visible = false
	_readout.get_parent().name = "HackDebugReadout"


func toggle() -> void:
	shown = not shown
	visible = shown
	var layer := get_node_or_null(^"Readout") as CanvasLayer
	if layer:
		layer.visible = shown
	for label in _labels.values():
		if is_instance_valid(label):
			label.visible = shown
	if shown:
		_refresh()


func _process(delta: float) -> void:
	if not shown:
		return
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = REFRESH
		_refresh()


func _refresh() -> void:
	if not is_inside_tree():
		return
	var network := get_tree().get_first_node_in_group(&"hack_network") as HackNetwork
	var nodes: Array[HackableNode] = network.nodes() if network else []
	var mesh := ImmediateMesh.new()
	var material := HackKit.glow(HackKit.CYAN, 1.6)
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	if network:
		for link in network.links():
			var a: HackableNode = nodes[link.x]
			var b: HackableNode = nodes[link.y]
			var owned := a.state == HackTypes.NodeState.COMPROMISED and b.state == HackTypes.NodeState.COMPROMISED
			mesh.surface_set_color(HackKit.ACID if owned else HackKit.STEEL)
			mesh.surface_add_vertex(a.anchor_position())
			mesh.surface_add_vertex(b.anchor_position())
	# Vertical stakes so a node behind furniture still reads in the graph.
	for node in nodes:
		var at := node.anchor_position()
		mesh.surface_set_color(HackTypes.state_colour(node.state))
		mesh.surface_add_vertex(at)
		mesh.surface_add_vertex(at + Vector3.UP * 1.4)
		mesh.surface_add_vertex(at)
		mesh.surface_add_vertex(at + Vector3.RIGHT * 0.18)
		mesh.surface_add_vertex(at)
		mesh.surface_add_vertex(at - Vector3.RIGHT * 0.18)
	mesh.surface_end()
	_mesh.mesh = mesh
	_mesh.global_transform = Transform3D.IDENTITY

	var seen := {}
	for node in nodes:
		seen[node.node_id] = true
		var label: Label3D = _labels.get(node.node_id)
		if label == null or not is_instance_valid(label):
			label = HackKit.label(self, "", Vector3.ZERO, 0, 32, HackKit.BONE, true, true)
			_labels[node.node_id] = label
		label.text = "%s %s\n%s  %s\n%s" % [node.code(), node.display_name(), HackTypes.state_name(node.state),
				String(node.sector), _signal_text(node)]
		label.modulate = HackTypes.state_colour(node.state)
		label.global_position = node.anchor_position() + Vector3.UP * 1.6
		label.visible = shown
	for key in _labels.keys():
		if not seen.has(key):
			var stale: Label3D = _labels[key]
			if is_instance_valid(stale):
				stale.queue_free()
			_labels.erase(key)

	if network:
		var lines := PackedStringArray()
		lines.append("NETWORK %d NODES // %d COMPROMISED" % [nodes.size(), network.compromised_count()])
		for sector in network.sectors():
			lines.append("SECTOR %s  ALERT %s  TRACE %.2f  GRID %s  NODES %d" % [String(sector),
					HackTypes.alert_name(Hacknet.alert_level(sector)), Hacknet.trace(sector),
					"ON" if Hacknet.sector_powered(sector) else "CUT", network.nodes_in(sector).size()])
		var jam := Hacknet.satellite_seconds_left()
		lines.append("UPLINK %s" % (("JAMMED %.1fS" % jam) if jam > 0.0 else "CLEAR"))
		_readout.text = "\n".join(lines)


func _signal_text(node: HackableNode) -> String:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	var eye := global_position
	var players := get_tree().get_nodes_in_group(&"player")
	if not players.is_empty() and players[0] is Node3D:
		eye = (players[0] as Node3D).global_position + Vector3.UP * 1.6
	return HackTypes.signal_text(node.signal_from(eye, space, 1, []))
