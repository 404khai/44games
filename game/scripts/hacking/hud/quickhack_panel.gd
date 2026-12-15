## The quickhack list: numbered rows down the left edge, each with its glyph, name, bandwidth cost
## and a READY / TRACED / TAGGED chip. Selection is a chamfered acid bar, never a rounded pill.
class_name QuickhackPanel
extends Control

var sight: CyberSight

var _row_height := 66.0
var _row_gap := 6.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(target: CyberSight) -> void:
	sight = target


func _process(_delta: float) -> void:
	if sight:
		queue_redraw()


func _draw() -> void:
	if sight == null or sight.library.is_empty():
		return
	var font_display := load(HackKit.FONT_DISPLAY)
	var font_mono := load(HackKit.FONT_MONO)
	draw_string(font_mono, Vector2(0, 0), "QUICKHACKS  //  %02d" % sight.library.size(), HORIZONTAL_ALIGNMENT_LEFT, -1,
			16, HackKit.STEEL)
	var y := 18.0
	for i in sight.library.size():
		var hack: QuickhackDefinition = sight.library[i]
		var selected := i == sight.selected
		var status := sight.status_of(hack)
		var rect := Rect2(Vector2(0, y), Vector2(360, _row_height))
		var fill := Color(HackKit.GRAPHITE, 0.92) if not selected else Color(HackKit.ACID, 0.14)
		# Chamfered frame: square top-left and bottom-right, cut the other two corners.
		_chamfer(rect, fill, Color(HackKit.STEEL, 0.35) if not selected else HackKit.ACID)
		if selected:
			draw_rect(Rect2(rect.position + Vector2(0, 0), Vector2(4, rect.size.y)), HackKit.ACID, true)
		draw_string(font_mono, rect.position + Vector2(14, 24), "%02d" % hack.index, HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
				HackKit.ACID if selected else HackKit.STEEL)
		draw_string(font_display, rect.position + Vector2(46, 34), hack.hack_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
				HackKit.BONE if selected else Color(HackKit.BONE, 0.75))
		draw_string(font_mono, rect.position + Vector2(46, 54), "%s  %s" % [hack.code, hack.description.substr(0, 24)],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(HackKit.STEEL, 0.9))
		# Cost sits on the name line, so the description can run the width of the row.
		draw_string(font_mono, rect.position + Vector2(rect.size.x - 82, 30), "%03d BW" % roundi(hack.bandwidth),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HackKit.CYAN)
		# Glyph box.
		var glyph_rect := Rect2(rect.position + Vector2(rect.size.x - 56, 8), Vector2(22, 22))
		draw_rect(glyph_rect, Color(hack.colour, 0.18), true)
		draw_rect(glyph_rect, Color(hack.colour, 0.7), false, 1.0)
		draw_string(font_mono, glyph_rect.position + Vector2(5, 17), hack.icon, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				hack.colour)
		# State chip, bottom right of the row.
		var chip := status
		var chip_colour := HackKit.ACID
		if chip == "TRACED":
			chip_colour = HackKit.SAFETY_ORANGE
		elif chip == "TAGGED":
			chip_colour = HackKit.CYAN
		var chip_rect := Rect2(rect.position + Vector2(rect.size.x - 156, 42), Vector2(84, 17))
		draw_rect(chip_rect, Color(chip_colour, 0.9), true)
		draw_string(font_mono, chip_rect.position + Vector2(7, 12), chip, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HackKit.VOID)
		y += _row_height + _row_gap
	# Selection hint in the keycap language.
	draw_string(font_mono, Vector2(0, y + 18), "[ 1-5 ]  SELECT     LMB  EXECUTE     E  TAG",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HackKit.STEEL)


func _chamfer(rect: Rect2, fill: Color, border: Color) -> void:
	var cut := 12.0
	var points := PackedVector2Array([
		rect.position,
		Vector2(rect.end.x - cut, rect.position.y),
		Vector2(rect.end.x, rect.position.y + cut),
		rect.end,
		Vector2(rect.position.x + cut, rect.end.y),
		Vector2(rect.position.x, rect.end.y - cut),
	])
	draw_colored_polygon(points, fill)
	for i in points.size():
		draw_line(points[i], points[(i + 1) % points.size()], border, 1.0)
