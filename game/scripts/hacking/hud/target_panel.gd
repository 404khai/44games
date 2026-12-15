## The target scan panel: who or what the sight has resolved, in the HUD's language. Enemy data comes
## from the enemy's own hack_intel(), so the panel shows the archetype, affiliation, abilities and
## threat the combat thread authored, not a name this layer invented.
class_name TargetPanel
extends Control

var sight: CyberSight


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(target: CyberSight) -> void:
	sight = target


func _process(_delta: float) -> void:
	if sight:
		queue_redraw()


func _draw() -> void:
	if sight == null:
		return
	var font_display := load(HackKit.FONT_DISPLAY)
	var font_mono := load(HackKit.FONT_MONO)
	var width := 400.0
	var x := size.x - width
	var y := 0.0
	draw_string(font_mono, Vector2(x, y), "TARGET ANALYSIS", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, HackKit.STEEL)
	y += 10
	var rect := Rect2(Vector2(x, y), Vector2(width, 340))
	_box(rect)
	var inner := rect.position + Vector2(20, 30)

	if sight.lock_target == null:
		draw_string(font_display, inner + Vector2(0, 10), "NO TARGET", HORIZONTAL_ALIGNMENT_LEFT, -1, 34,
				Color(HackKit.BONE, 0.6))
		draw_string(font_mono, inner + Vector2(0, 40), "HOLD X AND LOOK AT A CONTACT OR A NODE.",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.STEEL)
		_draw_failure(inner + Vector2(0, 84), font_mono)
		return

	if sight.lock_kind == &"enemy":
		_draw_enemy(inner, font_display, font_mono)
	else:
		_draw_node(inner, font_display, font_mono)

	# Resolve progress while the sight is still resolving.
	if not sight.lock_resolved:
		var progress := sight.scan
		draw_rect(Rect2(rect.position + Vector2(20, rect.size.y - 40), Vector2(width - 40, 3)), Color(HackKit.GRAPHITE), true)
		draw_rect(Rect2(rect.position + Vector2(20, rect.size.y - 40), Vector2((width - 40) * progress, 3)),
				HackKit.MAGENTA, true)
		draw_string(font_mono, rect.position + Vector2(20, rect.size.y - 14), "RESOLVING  %02d%%" % roundi(progress * 100.0),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HackKit.MAGENTA)
	_draw_failure(Vector2(x + 20, rect.end.y + 26), font_mono)


func _draw_enemy(inner: Vector2, font_display: Font, font_mono: Font) -> void:
	var intel := QuickhackEffects.intel(sight.lock_target)
	draw_string(font_display, inner + Vector2(0, 20), String(intel.get("name", "UNKNOWN")), HORIZONTAL_ALIGNMENT_LEFT,
			-1, 32, HackKit.BONE)
	draw_string(font_mono, inner + Vector2(0, 44), "ARCHETYPE  %s" % String(intel.get("archetype", "-")),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.STEEL)
	draw_string(font_mono, inner + Vector2(0, 64), String(intel.get("affiliation", "FACTION // UNLISTED")),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.STEEL)
	var distance := sight.lock_target.global_position.distance_to(sight._eye())
	var threat := int(intel.get("threat", 1))
	draw_string(font_mono, inner + Vector2(0, 88), "RANGE  %03d M     THREAT  %s" % [roundi(distance),
			"\u25c6".repeat(clampi(threat, 1, 5))], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.BONE)
	var hp := float(intel.get("max_hp", 1.0))
	var hp_fraction := clampf(float(intel.get("hp", 1.0)) / maxf(hp, 1.0), 0.0, 1.0) if hp > 0.0 else 1.0
	draw_string(font_mono, inner + Vector2(0, 112), "VITALS", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HackKit.STEEL)
	draw_rect(Rect2(inner + Vector2(70, 101), Vector2(240, 10)), Color(HackKit.GRAPHITE), true)
	draw_rect(Rect2(inner + Vector2(70, 101), Vector2(240 * hp_fraction, 10)), HackKit.ACID, true)
	draw_string(font_mono, inner + Vector2(0, 138), "ABILITIES", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HackKit.STEEL)
	var abilities: Array = intel.get("abilities", [])
	var y := 158.0
	for ability in abilities:
		draw_string(font_mono, inner + Vector2(8, y), "// %s" % String(ability), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
				HackKit.ACID)
		y += 20.0
	draw_string(font_mono, inner + Vector2(0, 250), "STATE  %s" % String(intel.get("state", "ACTIVE")),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HackKit.STEEL)
	var hack := sight.current_hack()
	if hack:
		draw_string(font_mono, inner + Vector2(0, 272), "SELECTED  %s  //  %03d BW  //  %s" % [hack.hack_name,
				roundi(hack.bandwidth), sight.status_of(hack)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, hack.colour)


func _draw_node(inner: Vector2, font_display: Font, font_mono: Font) -> void:
	var node := sight.lock_target as HackableNode
	if node == null:
		return
	var strength := float(_route_strength(node))
	draw_string(font_display, inner + Vector2(0, 20), node.display_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 32,
			HackKit.CYAN)
	draw_string(font_mono, inner + Vector2(0, 44), "%s  //  SECTOR %s" % [node.code(), String(node.sector)],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.STEEL)
	draw_string(font_mono, inner + Vector2(0, 66), node.def().detail.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			HackKit.STEEL)
	draw_string(font_mono, inner + Vector2(0, 92), "STATE  %s" % HackTypes.state_name(node.state),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackTypes.state_colour(node.state))
	draw_string(font_mono, inner + Vector2(0, 114), "SIGNAL  %s" % HackTypes.signal_text(strength),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.CYAN)
	draw_string(font_mono, inner + Vector2(0, 136), "HACK  %4.1f S  //  RISK  %02d%%" % [node.def().seconds,
			roundi(node.def().risk * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.SAFETY_ORANGE)
	draw_string(font_mono, inner + Vector2(0, 172), "DECK REQUIRED", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, HackKit.ACID)
	draw_string(font_mono, inner + Vector2(0, 192), "HOLD V AND SELECT THIS NODE.", HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			HackKit.STEEL)


## The routed strength to a node, cached on the sight's own refresh so the panel does not rebuild a
## whole reachability graph every frame.
func _route_strength(node: HackableNode) -> float:
	if sight.lock_route.has(node.get_instance_id()):
		return float(sight.lock_route[node.get_instance_id()])
	var network := sight.get_tree().get_first_node_in_group(&"hack_network") as HackNetwork
	if network == null:
		return 0.0
	return float(network.route_to(node, sight._eye(), sight.exclude_rids()).strength)


func _draw_failure(at: Vector2, font_mono: Font) -> void:
	if sight.last_failure == HackTypes.Failure.NONE:
		return
	draw_string(font_mono, at, HackTypes.failure_text(sight.last_failure), HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			HackKit.SIGNAL_RED)
	draw_string(font_mono, at + Vector2(0, 18), HackTypes.failure_code(sight.last_failure), HORIZONTAL_ALIGNMENT_LEFT,
			-1, 12, Color(HackKit.STEEL, 0.9))


func _box(rect: Rect2) -> void:
	var cut := 16.0
	var points := PackedVector2Array([
		rect.position,
		Vector2(rect.end.x - cut, rect.position.y),
		Vector2(rect.end.x, rect.position.y + cut),
		rect.end,
		Vector2(rect.position.x + cut, rect.end.y),
		Vector2(rect.position.x, rect.end.y - cut),
	])
	draw_colored_polygon(points, Color(HackKit.GRAPHITE, 0.9))
	for i in points.size():
		draw_line(points[i], points[(i + 1) % points.size()], Color(HackKit.STEEL, 0.35), 1.0)
