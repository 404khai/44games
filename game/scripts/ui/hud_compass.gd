## Compass strip (§6.2): a tape of 15-degree ticks and cardinal letters centred on the camera's
## compass heading, with objective waypoints, threat markers and interactables laid on their real
## bearings. Colour plus shape, never colour alone: objective darts, enemy squares, interact
## diamonds, ally rings. Markers outside the tape clamp to the edges as chevrons.
class_name HudCompass
extends Control

const SPAN_DEGREES := 120.0

var heading := 0.0:
	set(value):
		heading = fposmod(value, 360.0)
		queue_redraw()
## [{bearing: float, kind: StringName, label: String, range: float, active: bool}]
var markers: Array[Dictionary] = []:
	set(value):
		markers = value
		queue_redraw()

var optic := DropUi.ACID


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var px_per_degree := size.x / SPAN_DEGREES
	var centre := size.x * 0.5
	var tape_y := size.y - 18.0
	var font := DropUi.FONT_MONO

	# Tape: 2 px baseline with a heavier centre segment under the notch.
	draw_line(Vector2(0, tape_y), Vector2(size.x, tape_y), Color(DropUi.STEEL, 0.55), 1.0)
	draw_line(Vector2(centre - 90.0, 0.0), Vector2(centre + 90.0, 0.0), Color(optic, 0.55), 1.0)
	draw_rect(Rect2(centre - 1.0, 0.0, 2.0, 7.0), optic)

	# Edge brackets instead of a fade: the tape simply ends under them.
	for x: float in [0.0, size.x - 2.0]:
		draw_rect(Rect2(x, 0, 2.0, size.y * 0.55), Color(DropUi.STEEL, 0.35))

	var start := int(floorf(heading - SPAN_DEGREES * 0.5))
	for degree in range(start, start + int(SPAN_DEGREES) + 1):
		var bearing := fposmod(float(degree), 360.0)
		var x := centre + (float(degree) - heading) * px_per_degree
		if x < 8.0 or x > size.x - 8.0:
			continue
		var cardinal := _cardinal(bearing)
		if cardinal != "":
			draw_line(Vector2(x, tape_y - 11.0), Vector2(x, tape_y), Color(DropUi.BONE, 0.9), 1.5)
			draw_string(font, Vector2(x - 20.0, tape_y - 15.0), cardinal, HORIZONTAL_ALIGNMENT_CENTER, 40.0, DropUi.fs(12), DropUi.BONE)
			draw_rect(Rect2(x - 1.0, 0.0, 2.0, 4.0), Color(DropUi.BONE, 0.8))
		elif int(bearing) % 15 == 0:
			draw_line(Vector2(x, tape_y - 6.0), Vector2(x, tape_y), Color(DropUi.STEEL, 0.75), 1.0)
		elif int(bearing) % 5 == 0:
			draw_line(Vector2(x, tape_y - 3.0), Vector2(x, tape_y), Color(DropUi.STEEL, 0.4), 1.0)

	# Marker labels share one row under the tape, so they are placed in bearing order and a label
	# that would land on one already drawn is dropped: two markers close together read "14 IGATE".
	var occupied: Array[Rect2] = []
	var ordered := markers.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.get("kind", &"") == &"objective") and b.get("kind", &"") != &"objective")
	for marker in ordered:
		_draw_marker(marker, centre, px_per_degree, tape_y, occupied)


func _draw_marker(marker: Dictionary, centre: float, px_per_degree: float, tape_y: float,
		occupied: Array[Rect2]) -> void:
	var kind: StringName = marker.get("kind", &"waypoint")
	var bearing: float = float(marker.get("bearing", 0.0))
	var relative := wrapf(bearing - heading, -180.0, 180.0)
	var offscreen := absf(relative) > SPAN_DEGREES * 0.5 - 2.0
	var x := clampf(centre + relative * px_per_degree, 10.0, size.x - 10.0)
	var color := DropUi.marker_color(kind)
	var opacity := 1.0 if not offscreen else 0.55
	color.a *= opacity
	var radius := 6.0 if marker.get("active", false) else 5.0
	var y := tape_y - 26.0

	if offscreen:
		# Edge chevron pointing the way the marker lies.
		var sign_x := 1.0 if relative > 0.0 else -1.0
		var at := Vector2(x, y)
		draw_polyline(PackedVector2Array([
			at + Vector2(-6.0 * sign_x, -5.0), at + Vector2(2.0 * sign_x, 0.0),
			at + Vector2(-6.0 * sign_x, 5.0),
		]), color, 2.0, true)
	else:
		DropUi.draw_marker(self, Vector2(x, y), kind, color, radius)

	var label: String = marker.get("label", "")
	var range_text := ""
	if marker.has("range"):
		range_text = DropUi.metres_string(float(marker.range))
	# Labels hang under the tape, never above it: y - 34 put them outside the 40 px margin.
	if label != "" and kind == &"objective":
		var text := label
		var text_width := font_text_width(text, 11)
		var box := Rect2(Vector2(x - text_width * 0.5 - 4.0, y + 8.0), Vector2(text_width + 8.0, 15.0))
		if _blocked(box, occupied):
			return
		occupied.append(box)
		if DropSettings.high_contrast:
			draw_rect(box, Color(DropUi.VOID, 0.72))
		draw_string(DropUi.FONT_MONO, Vector2(box.position.x + 4.0, box.position.y + 12.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(11), color)
	elif DropSettings.marker_labels and range_text != "":
		var text_width := font_text_width(range_text, 10)
		var band := Rect2(Vector2(x - text_width * 0.5 - 2.0, y + 8.0), Vector2(text_width + 4.0, 13.0))
		if _blocked(band, occupied):
			return
		occupied.append(band)
		if DropSettings.high_contrast:
			draw_rect(Rect2(Vector2(x - text_width * 0.5 - 2.0, y + 8.0), Vector2(text_width + 4.0, 13.0)), Color(DropUi.VOID, 0.66))
		draw_string(DropUi.FONT_MONO, Vector2(x - text_width * 0.5, y + 19.0), range_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(10), Color(color, 0.9))


static func _blocked(box: Rect2, occupied: Array[Rect2]) -> bool:
	for other in occupied:
		if other.intersects(box):
			return true
	return false


static func font_text_width(text: String, font_size: int) -> float:
	return DropUi.FONT_MONO.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(font_size)).x


static func _cardinal(bearing: float) -> String:
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var index := int(round(fposmod(bearing, 360.0) / 45.0)) % 8
	if absf(fposmod(bearing, 45.0)) < 0.5 or absf(fposmod(bearing, 45.0) - 45.0) < 0.5:
		return names[index]
	return ""
