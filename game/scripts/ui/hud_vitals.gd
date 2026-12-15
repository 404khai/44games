## Vitals block, bottom-left (§6.2): runner chip is drawn by the HUD, this draws the optic frame,
## the 12 px health bar, the 5 px shield line, armour segments and the state wave from
## effects.gif. The frame construction is the runner's skin: hard box optics for Killshot, an
## arched lens for Sentinel.
class_name HudVitals
extends Control

var skin: HudSkin
var health := 1.0:
	set(value):
		health = clampf(value, 0.0, 1.0)
		queue_redraw()
var shield := 1.0:
	set(value):
		shield = clampf(value, 0.0, 1.0)
		queue_redraw()
var armour_segments := 4:
	set(value):
		armour_segments = maxi(value, 0)
		queue_redraw()
var armour_max := 4:
	set(value):
		armour_max = maxi(value, 1)
		queue_redraw()
var cloaked := false:
	set(value):
		cloaked = value
		queue_redraw()
var hud_state: StringName = &"contained":
	set(value):
		hud_state = value
		queue_redraw()

const BAR_WIDTH := 268.0
const BAR_HEIGHT := 12.0
var _wave_phase := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(delta: float) -> void:
	_wave_phase += delta * TAU / 1.2
	queue_redraw()


func state_color() -> Color:
	match hud_state:
		&"unleashed":
			return DropUi.UNLEASHED_LINE
		&"trance":
			return DropUi.TRANCE_LINE
		_:
			return DropUi.CONTAINED_LINE


func _draw() -> void:
	var optic: Color = skin.accent if skin else DropUi.ACID
	var origin := Vector2(0, size.y - BAR_HEIGHT - 6.0)
	var frame := Rect2(origin + Vector2(0, -2.0), Vector2(BAR_WIDTH + 8.0, BAR_HEIGHT + 20.0))

	if DropSettings.high_contrast:
		draw_rect(Rect2(Vector2(-10, -22), Vector2(size.x + 20, size.y + 24)), Color(DropUi.VOID, 0.2))
	if cloaked:
		_draw_cloak_lens(frame)
	else:
		_draw_lens(frame, optic)
	_draw_wave(Vector2(0, 0), optic)

	# Health: acid, turns UNLEASHED red under a third.
	var health_color := DropUi.ACID if health > 0.33 else DropUi.UNLEASHED_LINE
	draw_rect(Rect2(origin, Vector2(BAR_WIDTH, BAR_HEIGHT)), Color(DropUi.GRAPHITE, 0.92))
	draw_rect(Rect2(origin, Vector2(BAR_WIDTH * health, BAR_HEIGHT)), health_color)
	# 20 % notch ticks inside the bar.
	for i in range(1, 5):
		var x := origin.x + BAR_WIDTH * 0.2 * i
		draw_line(Vector2(x, origin.y), Vector2(x, origin.y + BAR_HEIGHT), Color(DropUi.VOID, 0.75), 1.0)

	# Shield: cyan, thin (§6.1).
	var shield_rect := Rect2(origin + Vector2(0, BAR_HEIGHT + 3.0), Vector2(BAR_WIDTH, 5.0))
	draw_rect(shield_rect, Color(DropUi.GRAPHITE, 0.92))
	draw_rect(Rect2(shield_rect.position, Vector2(BAR_WIDTH * shield, 5.0)), DropUi.CYAN)

	# Armour segments: skin-tinted plates above the health bar.
	var segment_width := 30.0
	var gap := 4.0
	for i in armour_max:
		var x := size.x - (armour_max - i) * (segment_width + gap) + gap
		var cell := Rect2(Vector2(x, BAR_HEIGHT * 0.5 + 2.0), Vector2(segment_width, 9.0))
		var filled := i < armour_segments
		draw_rect(cell, optic if filled else Color(DropUi.GUNMETAL, 0.9))
		if not filled:
			draw_rect(cell, Color(optic, 0.25), false, 1.0)


## Skin frame: box optics get four hard corner brackets; the arched lens sweeps over the block.
func _draw_lens(frame: Rect2, optic: Color) -> void:
	if skin and skin.lens == &"arched_lens":
		# A shallow arch over the top edge of the block, not a dome around the bars.
		var radius := frame.size.x * 0.42
		var centre := Vector2(frame.get_center().x, frame.position.y + 26.0)
		draw_arc(centre, radius, PI + 0.55, TAU - 0.55, 40, Color(optic, 0.85), 2.0, true)
		draw_arc(centre, radius - 4.0, PI + 0.62, TAU - 0.62, 32, Color(optic, 0.35), 1.0, true)
		# Red face-glyph plate on the lens crown.
		if skin.glyph != "":
			var glyph_box := Rect2(centre + Vector2(-13, -radius - 4.0), Vector2(26, 22))
			draw_rect(glyph_box, Color(DropUi.VOID, 0.85))
			draw_rect(glyph_box, skin.glyph_color, false, 1.0)
			var font := DropUi.FONT_MONO_BOLD
			draw_string(font, glyph_box.position + Vector2(5, 17), skin.glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, skin.glyph_color)
	else:
		var cut := 10.0
		var corner := 14.0
		for point: Vector2 in [frame.position, Vector2(frame.end.x - corner, frame.position.y),
				Vector2(frame.position.x, frame.end.y - corner), frame.end - Vector2(corner, corner)]:
			var x_sign := 1.0 if point.x <= frame.position.x + 1.0 else -1.0
			var y_sign := 1.0 if point.y <= frame.position.y + 1.0 else -1.0
			draw_line(point, point + Vector2(cut * x_sign, 0), Color(optic, 0.9), 2.0)
			draw_line(point, point + Vector2(0, cut * y_sign), Color(optic, 0.9), 2.0)
		draw_line(Vector2(frame.position.x, frame.position.y - 3.0), Vector2(frame.position.x + 62.0, frame.position.y - 3.0), Color(optic, 0.5), 1.0)


## Cloaked: the optics frame goes dashed and dim, and the bars step back so the shell reads as a
## ghost in the field rather than a solid panel.
func _draw_cloak_lens(frame: Rect2) -> void:
	var tint := Color(DropUi.CYAN, 0.5)
	_dashed_rect(frame.grow(2.0), tint, 1.0, 6.0, 5.0)
	var tag := Rect2(frame.position + Vector2(0, -18.0), Vector2(84, 15))
	draw_rect(tag, Color(DropUi.VOID, 0.7))
	draw_rect(tag, Color(tint, 0.8), false, 1.0)
	draw_string(DropUi.FONT_MONO_BOLD, tag.position + Vector2(6, 11), "CLOAK", HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(9), tint)


func _dashed_rect(box: Rect2, tint: Color, width: float, dash: float, gap: float) -> void:
	for edge in 4:
		var from := box.position
		var to := Vector2(box.end.x, box.position.y)
		match edge:
			1:
				from = Vector2(box.end.x, box.position.y)
				to = box.end
			2:
				from = box.end
				to = Vector2(box.position.x, box.end.y)
			3:
				from = Vector2(box.position.x, box.end.y)
				to = box.position
		var length := from.distance_to(to)
		var direction := (to - from) / maxf(length, 0.001)
		var travelled := 0.0
		while travelled < length:
			var end := minf(travelled + dash, length)
			draw_line(from + direction * travelled, from + direction * end, tint, width)
			travelled = end + gap


## effects.gif's sine-wave state meter, left of the bars.
func _draw_wave(at: Vector2, optic: Color) -> void:
	var box := Rect2(at, Vector2(72, 26))
	draw_rect(box, Color(DropUi.VOID, 0.82))
	draw_rect(box, Color(optic, 0.35), false, 1.0)
	var points := PackedVector2Array()
	var tint := state_color()
	for i in 25:
		var t := float(i) / 24.0
		var x := box.position.x + 4.0 + t * (box.size.x - 8.0)
		var amplitude := 6.0 + (2.0 if hud_state == &"unleashed" else 0.0)
		var y := box.get_center().y + sin(_wave_phase + t * TAU * 1.5) * amplitude * (0.6 + 0.4 * sin(t * PI))
		points.append(Vector2(x, y))
	draw_polyline(points, tint, 1.6, true)
	var bar := Rect2(box.position + Vector2(-6.0, 0.0), Vector2(3.0, box.size.y))
	draw_rect(bar, tint)
