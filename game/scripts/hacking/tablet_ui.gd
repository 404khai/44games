## The tablet: the non-hacking device. Works while walking, where the deck pins the runner down.
## Four tabs in the HUD language — MAP (waypoints, objectives, contacts, the network on the floor
## plan), NET (what we own, sector alert and power, the satellite window), INTEL (enemies spotted by
## the sight or tagged from a camera) and LOG (the objective queue).
class_name TabletUI
extends Control

const PAGE_MAP := &"MAP"
const PAGE_NET := &"NET"
const PAGE_INTEL := &"INTEL"
const PAGE_LOG := &"LOG"
const PAGES: Array[StringName] = [PAGE_MAP, PAGE_NET, PAGE_INTEL, PAGE_LOG]
const FONT_DISPLAY := "res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf"
const FONT_MONO := "res://assets/ui/fonts/SpaceMono-Regular.ttf"

var page := PAGE_MAP
var player: Node3D
var log_lines: Array[Dictionary] = []
var waypoint_counter := 0

var _t := 0.0
var _map_rect := Rect2(80, 190, 1000, 780)
var _right_rect := Rect2(1120, 190, 720, 780)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	Hacknet.ensure()
	Hacknet.instance.hack_completed.connect(func(node: Node, _s: float): _log("HACK", "%s // %s" % [_node_label(node), "COMPROMISED"]))
	Hacknet.instance.alert_changed.connect(func(sector: StringName, level: int): _log("ALERT", "%s %s" % [String(sector), HackTypes.alert_name(level)]))
	Hacknet.instance.satellite_jam_changed.connect(func(jammed: bool, seconds: float): _log("UPLINK", ("JAMMED %.0fS" % seconds) if jammed else "RESTORED"))
	Hacknet.instance.sector_power_changed.connect(func(sector: StringName, powered: bool): _log("GRID", "%s %s" % [String(sector), "OFF" if not powered else "ON"]))


func open(player_node: Node3D) -> void:
	player = player_node
	visible = true
	page = PAGE_MAP
	queue_redraw()


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible


func next_page(step: int) -> void:
	page = PAGES[posmod(PAGES.find(page) + step, PAGES.size())]
	queue_redraw()


func set_page(target: StringName) -> void:
	if PAGES.has(target):
		page = target
		queue_redraw()


## Drop a waypoint at the runner's feet; the map and the bearing line both pick it up.
func add_waypoint_here() -> Vector3:
	var at := player.global_position if player else Vector3.ZERO
	waypoint_counter += 1
	Hacknet.ensure().add_waypoint(at, "WP-%02d" % waypoint_counter)
	_log("WAYPOINT", "WP-%02d SET" % waypoint_counter)
	queue_redraw()
	return at


func clear_waypoints() -> void:
	Hacknet.ensure().clear_waypoints()
	waypoint_counter = 0
	queue_redraw()


func _log(tag: String, text: String) -> void:
	log_lines.append({"tag": tag, "text": text, "at": Time.get_ticks_msec()})
	if log_lines.size() > 40:
		log_lines = log_lines.slice(log_lines.size() - 40)
	queue_redraw()


func _node_label(node: Node) -> String:
	if node is HackableNode:
		return (node as HackableNode).display_name()
	return String(node.name).to_upper()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	queue_redraw()


# --- drawing ------------------------------------------------------------------------------------

func _draw() -> void:
	if not visible:
		return
	var font_display := load(FONT_DISPLAY)
	var font_mono := load(FONT_MONO)
	draw_rect(Rect2(Vector2.ZERO, size), Color(HackKit.VOID, 0.88))
	# Header: device name, page tabs, clock.
	draw_string(font_display, Vector2(80, 182), "TABLET // NEUROMANCER", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, HackKit.BONE)
	draw_string(font_mono, Vector2(80, 208), "OFFLINE MIRROR  //  NO DECK UPLINK WHILE MOVING",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, HackKit.STEEL)
	var x := 80.0
	for i in PAGES.size():
		var tab: StringName = PAGES[i]
		var active := tab == page
		var rect := Rect2(Vector2(x, 222), Vector2(180, 36))
		draw_rect(rect, HackKit.ACID if active else Color(HackKit.GRAPHITE, 0.9), active)
		draw_rect(rect, Color(HackKit.STEEL, 0.5), false, 1.0)
		draw_string(font_mono, rect.position + Vector2(14, 27), "%02d // %s" % [i + 1, String(tab)],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HackKit.VOID if active else HackKit.STEEL)
		x += 192.0
	draw_string(font_mono, Vector2(size.x - 420, 182), _clock(), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HackKit.BONE)
	draw_string(font_mono, Vector2(size.x - 420, 208), "BATTERY 82%  //  GPS NOMINAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.STEEL)

	match page:
		PAGE_MAP:
			_draw_map(font_display, font_mono)
		PAGE_NET:
			_draw_net(font_display, font_mono)
		PAGE_INTEL:
			_draw_intel(font_display, font_mono)
		PAGE_LOG:
			_draw_log(font_display, font_mono)

	draw_string(font_mono, Vector2(80, size.y - 48),
			"[ ]  PAGE     E  WAYPOINT HERE     R  CLEAR WAYPOINTS     T  STOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			HackKit.STEEL)


func _clock() -> String:
	var total := int(Time.get_ticks_msec() / 1000.0)
	return "%02d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]


func _draw_map(font_display: Font, font_mono: Font) -> void:
	var rect := _map_rect
	draw_rect(rect, Color(HackKit.GRAPHITE, 0.55))
	draw_rect(rect, Color(HackKit.STEEL, 0.4), false, 1.0)
	var bounds := _map_bounds()
	var span := maxf(maxf(bounds.size.x, bounds.size.y), 10.0)
	var scale := minf(rect.size.x, rect.size.y) / span
	var origin := rect.position + rect.size * 0.5 - bounds.get_center() * scale

	# 10 m grid.
	var step := 10.0
	var gx := floorf(bounds.position.x / step) * step
	while gx <= bounds.end.x:
		var px := origin.x + gx * scale
		draw_line(Vector2(px, rect.position.y), Vector2(px, rect.end.y), Color(HackKit.STEEL, 0.12), 1.0)
		gx += step
	var gz := floorf(bounds.position.y / step) * step
	while gz <= bounds.end.y:
		var pz := origin.y + gz * scale
		draw_line(Vector2(rect.position.x, pz), Vector2(rect.end.x, pz), Color(HackKit.STEEL, 0.12), 1.0)
		gz += step

	# Hackable nodes.
	for node in get_tree().get_nodes_in_group(&"hackable"):
		var hackable := node as HackableNode
		if hackable == null:
			continue
		var p := origin + Vector2(hackable.global_position.x, hackable.global_position.z) * scale
		var colour := HackTypes.state_colour(hackable.state)
		_diamond(p, 7.0, colour)
		draw_string(font_mono, p + Vector2(12, 5), hackable.code(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
				Color(colour, 0.9))
	# Intel contacts and live enemies.
	for entry in Hacknet.intel().values():
		var at: Vector3 = entry.get("last_position", Vector3.ZERO)
		var p := origin + Vector2(at.x, at.z) * scale
		draw_circle(p, 5.0, Color(HackKit.MAGENTA, 0.85))
	# Waypoints.
	var i := 0
	for waypoint in Hacknet.waypoints():
		i += 1
		var at: Vector3 = waypoint.position
		var p := origin + Vector2(at.x, at.z) * scale
		draw_line(p + Vector2(-9, -9), p + Vector2(9, 9), HackKit.ACID, 2.0)
		draw_line(p + Vector2(-9, 9), p + Vector2(9, -9), HackKit.ACID, 2.0)
		draw_string(font_mono, p + Vector2(14, -10), String(waypoint.label), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
				HackKit.ACID)
	# Objective markers, if a mission thread has placed any.
	for node in get_tree().get_nodes_in_group(&"objective_markers"):
		if not node is Node3D:
			continue
		var p := origin + Vector2((node as Node3D).global_position.x, (node as Node3D).global_position.z) * scale
		draw_arc(p, 12.0, 0.0, TAU, 24, HackKit.ACID, 2.0)
	# The runner.
	if player:
		var p := origin + Vector2(player.global_position.x, player.global_position.z) * scale
		var facing: Vector3 = -player.get("model_root").global_basis.z if "model_root" in player else Vector3.FORWARD
		var dir := Vector2(facing.x, facing.z).normalized()
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([p + dir * 14.0, p - dir * 8.0 + side * 9.0, p - dir * 8.0 - side * 9.0]),
				HackKit.ACID)
		# Bearing line to the newest waypoint.
		var wps := Hacknet.waypoints()
		if not wps.is_empty():
			var target: Vector3 = wps[wps.size() - 1].position
			var tp := origin + Vector2(target.x, target.z) * scale
			draw_dashed_line(p, tp, Color(HackKit.ACID, 0.5), 1.5, 8.0)
			var distance := Vector2(player.global_position.x, player.global_position.z).distance_to(
					Vector2(target.x, target.z))
			draw_string(font_mono, tp + Vector2(12, 18), "%03d M" % roundi(distance), HORIZONTAL_ALIGNMENT_LEFT,
					-1, 16, HackKit.ACID)

	# Scale bar.
	draw_line(rect.position + Vector2(20, rect.size.y - 24), rect.position + Vector2(20 + 10 * scale, rect.size.y - 24),
			HackKit.BONE, 2.0)
	draw_string(font_mono, rect.position + Vector2(20, rect.size.y - 34), "10 M", HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			HackKit.BONE)
	draw_string(font_display, rect.position + Vector2(20, 34), "SECTOR PLAN", HORIZONTAL_ALIGNMENT_LEFT, -1, 30,
			HackKit.BONE)

	# Right column: the objective log digest.
	var y := _right_rect.position.y + 40
	draw_string(font_display, Vector2(_right_rect.position.x, y), "OBJECTIVE LOG", HORIZONTAL_ALIGNMENT_LEFT, -1, 34,
			HackKit.BONE)
	y += 44
	var lines: Array[String] = []
	for node in get_tree().get_nodes_in_group(&"objective_markers"):
		if node is Node3D:
			lines.append("OBJECTIVE  %s" % String(node.name).to_upper().replace("_", " "))
	if lines.is_empty():
		lines.append("OBJECTIVE  TAKE THE BOMB DEEPER")
		lines.append("CLEARANCE  SECTOR GATE NEEDS AN ID")
	for line in lines:
		draw_string(font_mono, Vector2(_right_rect.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
				HackKit.STEEL)
		y += 30
	y += 24
	draw_string(font_display, Vector2(_right_rect.position.x, y), "CONTACTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 34,
			HackKit.BONE)
	y += 40
	for entry in Hacknet.intel().values():
		draw_string(font_mono, Vector2(_right_rect.position.x, y), "%s  //  %s" % [entry.get("name", "UNKNOWN"),
				entry.get("archetype", "")], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HackKit.MAGENTA)
		y += 26
	if Hacknet.intel().is_empty():
		draw_string(font_mono, Vector2(_right_rect.position.x, y), "NONE TAGGED // HOLD X TO SCAN",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HackKit.STEEL)


func _draw_net(font_display: Font, font_mono: Font) -> void:
	var network := _network()
	var y := 220.0
	draw_string(font_display, Vector2(80, y), "NETWORK", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, HackKit.BONE)
	y += 50
	var sectors: Array = []
	if network:
		sectors = network.sectors()
	if sectors.is_empty():
		sectors = [&"A"]
	for sector in sectors:
		var level := Hacknet.alert_level(sector)
		var powered := Hacknet.sector_powered(sector)
		draw_rect(Rect2(Vector2(80, y - 24), Vector2(1760, 1)), Color(HackKit.STEEL, 0.3))
		var nodes: Array = network.nodes_in(sector) if network else []
		var owned := 0
		for node in nodes:
			if node.state == HackTypes.NodeState.COMPROMISED:
				owned += 1
		draw_string(font_mono, Vector2(80, y), "SECTOR %s" % String(sector), HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
				HackKit.BONE)
		draw_string(font_mono, Vector2(420, y), "ALERT  %s" % HackTypes.alert_name(level), HORIZONTAL_ALIGNMENT_LEFT,
				-1, 22, HackKit.SIGNAL_RED if level > 0 else HackKit.STEEL)
		draw_string(font_mono, Vector2(760, y), "GRID  %s" % ("ON" if powered else "CUT"), HORIZONTAL_ALIGNMENT_LEFT,
				-1, 22, HackKit.ACID if powered else HackKit.SAFETY_ORANGE)
		draw_string(font_mono, Vector2(1020, y), "NODES  %d/%d OWNED" % [owned, nodes.size()],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HackKit.CYAN)
		draw_string(font_mono, Vector2(1440, y), "TRACE  %.2f" % Hacknet.trace(sector), HORIZONTAL_ALIGNMENT_LEFT,
				-1, 22, HackKit.MAGENTA)
		y += 34
		for node in nodes:
			var colour := HackTypes.state_colour(node.state)
			draw_string(font_mono, Vector2(110, y), "%s  %-22s %-12s %s" % [node.code(), node.display_name(),
					String(node.sector), HackTypes.state_name(node.state)], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, colour)
			y += 24
		y += 18
	var jam := Hacknet.satellite_seconds_left()
	draw_string(font_display, Vector2(80, y + 30), "UPLINK", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, HackKit.BONE)
	draw_string(font_mono, Vector2(300, y + 30), "JAMMED  %03.1f S" % jam if jam > 0.0 else "UPLINK  CLEAR",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 22, HackKit.VIOLET if jam > 0.0 else HackKit.STEEL)


func _draw_intel(font_display: Font, font_mono: Font) -> void:
	var y := 220.0
	draw_string(font_display, Vector2(80, y), "ENEMY INTEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, HackKit.BONE)
	y += 54
	_draw_collections(font_display, font_mono)
	var entries: Array = Hacknet.intel().values()
	if entries.is_empty():
		draw_string(font_mono, Vector2(80, y), "NO CONTACTS. HOLD X ON AN ENEMY, OR TAG ONE FROM A CAMERA.",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HackKit.STEEL)
		return
	for entry in entries:
		draw_rect(Rect2(Vector2(80, y - 22), Vector2(1760, 1)), Color(HackKit.STEEL, 0.25))
		draw_string(font_display, Vector2(80, y + 8), String(entry.get("name", "UNKNOWN")), HORIZONTAL_ALIGNMENT_LEFT,
				-1, 30, HackKit.MAGENTA)
		draw_string(font_mono, Vector2(620, y + 4), "ARCHETYPE  %s" % entry.get("archetype", "-"),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HackKit.STEEL)
		draw_string(font_mono, Vector2(1100, y + 4), String(entry.get("affiliation", "")), HORIZONTAL_ALIGNMENT_LEFT,
				-1, 20, HackKit.STEEL)
		var at: Vector3 = entry.get("last_position", Vector3.ZERO)
		if player:
			var me := player.global_position
			var distance := Vector2(me.x, me.z).distance_to(Vector2(at.x, at.z))
			var bearing := rad_to_deg(atan2(at.x - me.x, -(at.z - me.z)))
			draw_string(font_mono, Vector2(1560, y + 4), "%03d M  %03d\u00b0" % [roundi(distance), roundi(bearing)],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HackKit.BONE)
		draw_string(font_mono, Vector2(110, y + 36), "ABILITIES  %s" % ", ".join(entry.get("abilities", [])),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HackKit.ACID)
		draw_string(font_mono, Vector2(1100, y + 36), "THREAT  %s   STATE  %s" % [entry.get("threat", 1),
				entry.get("state", "UNKNOWN")], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HackKit.STEEL)
		y += 74


## Collectibles: the level owns the artifacts and registers them in the &"collectibles" group with a
## `collected` flag, so the tablet counts the real ones instead of inventing a total.
func _draw_collections(font_display: Font, font_mono: Font) -> void:
	var counts := collections()
	var found := counts.x
	var total := counts.y
	draw_string(font_display, Vector2(size.x - 620, 260), "COLLECTIONS", HORIZONTAL_ALIGNMENT_LEFT, -1, 30,
			HackKit.BONE)
	var line := "NO ARTIFACT REGISTRY IN THIS SECTOR"
	if total > 0:
		line = "ARTIFACTS FOUND  %02d / %02d" % [found, total]
	draw_string(font_mono, Vector2(size.x - 620, 292), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			HackKit.ACID if total > 0 and found >= total else HackKit.STEEL)


## Artifacts found / registered, as (found, total).
func collections() -> Vector2i:
	var found := 0
	var total := 0
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group(&"collectibles"):
			total += 1
			if "collected" in node and bool(node.get("collected")):
				found += 1
	return Vector2i(found, total)


func _draw_log(font_display: Font, font_mono: Font) -> void:
	var y := 220.0
	draw_string(font_display, Vector2(80, y), "LOG", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, HackKit.BONE)
	y += 50
	if log_lines.is_empty():
		draw_string(font_mono, Vector2(80, y), "QUIET. NOTHING HACKED YET.", HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
				HackKit.STEEL)
	var start := maxi(log_lines.size() - 18, 0)
	for i in range(start, log_lines.size()):
		var line: Dictionary = log_lines[i]
		var seconds := int(line.at / 1000.0)
		draw_string(font_mono, Vector2(80, y), "%02d:%02d  %-10s %s" % [seconds / 60, seconds % 60, line.tag, line.text],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 20, HackKit.ACID if line.tag == "HACK" else HackKit.STEEL)
		y += 30


# --- helpers ------------------------------------------------------------------------------------

func _network() -> HackNetwork:
	if not is_inside_tree():
		return null
	var nodes := get_tree().get_nodes_in_group(&"hack_network")
	return nodes[0] as HackNetwork if not nodes.is_empty() else null


func _map_bounds() -> Rect2:
	var points: Array[Vector2] = []
	if player:
		points.append(Vector2(player.global_position.x, player.global_position.z))
	for node in get_tree().get_nodes_in_group(&"hackable"):
		if node is Node3D:
			points.append(Vector2((node as Node3D).global_position.x, (node as Node3D).global_position.z))
	for waypoint in Hacknet.waypoints():
		var at: Vector3 = waypoint.position
		points.append(Vector2(at.x, at.z))
	if points.is_empty():
		return Rect2(-20, -20, 40, 40)
	var rect := Rect2(points[0], Vector2.ZERO)
	for p in points:
		rect = rect.expand(p)
	return rect.grow(maxf(rect.size.x, rect.size.y) * 0.12 + 4.0)


func _diamond(at: Vector2, radius: float, colour: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -radius), at + Vector2(radius, 0),
			at + Vector2(0, radius), at + Vector2(-radius, 0)]), colour)
