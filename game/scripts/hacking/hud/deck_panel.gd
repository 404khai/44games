## The deck's read-out column: the selected node's identity, what the hack will cost in time and
## risk, the live session progress, and the sector's counter-intrusion state — the tension read the
## player watches while standing still with both hands on the deck.
class_name DeckPanel
extends Control

var deck: CyberDeck
var last_failure := HackTypes.Failure.NONE
var last_message := ""
var _message_until := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(target: CyberDeck) -> void:
	deck = target
	if deck:
		deck.failed.connect(func(reason: int): show_message(HackTypes.failure_text(reason), 2.6))
		deck.session_landed.connect(func(node: HackableNode, tripped: bool):
			if tripped:
				show_message("TRIPPED // ALERT +1", 3.0)
			else:
				show_message("%s COMPROMISED" % node.display_name(), 2.6))
		deck.session_cancelled.connect(func(reason: int): show_message(HackTypes.failure_text(reason), 2.6))


func show_message(text: String, seconds := 2.5) -> void:
	last_message = text
	_message_until = Time.get_ticks_msec() + int(seconds * 1000.0)
	queue_redraw()


func _process(_delta: float) -> void:
	if deck and deck.deployed:
		queue_redraw()


func _draw() -> void:
	if deck == null:
		return
	var font_display := load(HackKit.FONT_DISPLAY)
	var font_mono := load(HackKit.FONT_MONO)
	var y := 0.0
	draw_string(font_mono, Vector2(0, y), "DECK  //  NK-7", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.CYAN)
	y += 12
	var entry := deck.selected_entry()
	var rect := Rect2(Vector2(0, y), Vector2(size.x, 268))
	_box(rect)
	var inner := rect.position + Vector2(20, 32)
	if entry.is_empty():
		draw_string(font_display, inner, "NO NODE IN REACH", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(HackKit.BONE, 0.6))
		draw_string(font_mono, inner + Vector2(0, 30), "MOVE CLOSER OR TAKE A RELAY NODE FIRST.",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HackKit.STEEL)
		# The refusal: a node under the reticle that the deck cannot act on says why.
		var refused := deck.refusal()
		if not refused.is_empty():
			var reason := int(refused.get("reason", HackTypes.Failure.BLOCKED))
			var node: HackableNode = refused.node
			draw_string(font_mono, inner + Vector2(0, 60), "%s  //  %s" % [node.display_name(),
					HackTypes.failure_text(reason)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, HackKit.SIGNAL_RED)
			draw_string(font_mono, inner + Vector2(0, 80), HackTypes.failure_code(reason),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(HackKit.STEEL, 0.9))
	else:
		var node: HackableNode = entry.node
		var strength: float = entry.strength
		draw_string(font_display, inner, node.display_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, node.accent())
		draw_string(font_mono, inner + Vector2(0, 24), "%s  //  %s  //  SECTOR %s" % [node.code(),
				HackTypes.category_name(node.category()), String(node.sector)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
				HackKit.STEEL)
		draw_string(font_mono, inner + Vector2(0, 50), "SIGNAL  %s" % HackTypes.signal_text(strength),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.CYAN)
		var hops := int(entry.hops)
		draw_string(font_mono, inner + Vector2(0, 70), "ROUTE   %s" % ("DIRECT" if hops == 0 else "%d HOP(S) VIA %s" %
				[hops, String(entry.via.display_name()) if entry.via else "-"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
				HackKit.ACID if hops == 0 else HackKit.STEEL)
		var seconds := deck.hack_seconds(node, strength)
		var risk := deck.hack_risk(node, strength)
		draw_string(font_mono, inner + Vector2(0, 96), "TIME    %4.1f S" % seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				HackKit.BONE)
		draw_string(font_mono, inner + Vector2(150, 96), "RISK    %02d%%" % roundi(risk * 100.0),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HackKit.SAFETY_ORANGE)
		draw_string(font_mono, inner + Vector2(0, 118), "EFFECT  %s" % node.def().detail.to_upper(),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HackKit.ACID)
		draw_string(font_mono, inner + Vector2(0, 140), "STATE   %s" % HackTypes.state_name(node.state),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HackTypes.state_colour(node.state))
		# A risk bar, so the number has a shape.
		draw_rect(Rect2(inner + Vector2(0, 150), Vector2(size.x - 40, 4)), Color(HackKit.GRAPHITE), true)
		draw_rect(Rect2(inner + Vector2(0, 150), Vector2((size.x - 40) * risk, 4)), HackKit.SAFETY_ORANGE, true)

	# The sector / relay block below the identity card gets its own plate, so it stays readable over a
	# lit wall and is never drawn outside the panel.
	_box(Rect2(Vector2(-8.0, rect.end.y + 12.0), Vector2(size.x - 4.0, size.y - rect.end.y - 62.0)))

	# Session progress.
	if deck.is_hacking():
		var progress := 0.0
		if deck.session.has("elapsed"):
			progress = clampf(float(deck.session.elapsed) / maxf(float(deck.session.seconds), 0.01), 0.0, 1.0)
		var node: HackableNode = deck.session.node
		draw_string(font_mono, Vector2(20, rect.end.y + 34), "HACKING  %s" % node.display_name(),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16, HackKit.BONE)
		draw_rect(Rect2(20, rect.end.y + 44, size.x - 40, 6), Color(HackKit.GRAPHITE), true)
		draw_rect(Rect2(20, rect.end.y + 44, (size.x - 40) * progress, 6), node.accent(), true)
		draw_string(font_mono, Vector2(20, rect.end.y + 70), "%02d%%  //  DECK UP, NO WEAPON" % roundi(progress * 100.0),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HackKit.CYAN)

	# Sector state: alert, trace, uplink, grid.
	var sector := &"A"
	if not entry.is_empty():
		sector = entry.node.sector
	var alert := Hacknet.alert_level(sector)
	var y2 := rect.end.y + (96.0 if deck.is_hacking() else 24.0)
	draw_string(font_mono, Vector2(0, y2), "SECTOR %s   ALERT %s   TRACE %.2f" % [String(sector),
			HackTypes.alert_name(alert), Hacknet.trace(sector)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			HackKit.SIGNAL_RED if alert > 0 else HackKit.STEEL)
	var jam := Hacknet.satellite_seconds_left()
	var power_line := "GRID %s   UPLINK %s" % [
		"ON" if Hacknet.sector_powered(sector) else "CUT",
		("JAMMED %.0fS" % jam) if jam > 0.0 else "CLEAR"]
	draw_string(font_mono, Vector2(0, y2 + 20), power_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			HackKit.VIOLET if jam > 0.0 else HackKit.STEEL)

	# What we already own: the relay list the routing depends on.
	var owned: Array[String] = []
	var network := get_tree().get_first_node_in_group(&"hack_network") as HackNetwork
	if network:
		for node in network.nodes():
			if node.state == HackTypes.NodeState.COMPROMISED:
				owned.append("%s %s" % [node.code(), node.display_name()])
	var y3 := y2 + 56.0
	furniture_draw_list(font_display, font_mono, owned, y3, sector)

	# Message line, the one piece of text that has to cut through.
	if Time.get_ticks_msec() < _message_until and not last_message.is_empty():
		draw_string(font_display, Vector2(0, size.y - 40), last_message, HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
				HackKit.ACID)
	draw_string(font_mono, Vector2(0, size.y - 12), "[ ]  NODE     LMB  RUN HACK     V  STOW", HORIZONTAL_ALIGNMENT_LEFT,
			-1, 14, HackKit.STEEL)


## The compromised-node list and the trace meter, drawn as one block.
func furniture_draw_list(font_display: Font, font_mono: Font, owned: Array[String], y: float,
		sector: StringName) -> void:
	draw_string(font_display, Vector2(0, y), "RELAYS COMPROMISED  //  %02d" % owned.size(), HORIZONTAL_ALIGNMENT_LEFT,
			-1, 22, HackKit.BONE)
	var row := y + 26.0
	for entry in owned:
		draw_string(font_mono, Vector2(8, row), entry, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HackKit.ACID)
		row += 20.0
	var trace := Hacknet.trace(sector)
	draw_string(font_mono, Vector2(0, row + 16), "TRACE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HackKit.STEEL)
	draw_rect(Rect2(Vector2(60, row + 4), Vector2(240, 6)), Color(HackKit.GRAPHITE), true)
	draw_rect(Rect2(Vector2(60, row + 4), Vector2(240 * clampf(trace / 1.3, 0.0, 1.0), 6)), HackKit.MAGENTA, true)
	draw_string(font_mono, Vector2(312, row + 12), "%.2f  //  %s" % [trace, HackTypes.alert_name(Hacknet.alert_level(sector))],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HackKit.MAGENTA)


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
