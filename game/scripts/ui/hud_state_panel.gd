## State cluster for the HUD's top-right corner, after the CONTAINED / UNLEASHED / TRANCE panels in
## references/effects.gif (§6.3): a chamfered frame, an icon box sitting on top of it, a glowing sine
## wave inside, and the state name in display type. The wave recolours and the frame flickers through
## a couple of displaced frames on every state change.
class_name HudStatePanel
extends Control

var skin: HudSkin
var hud_state: StringName = &"contained":
	set(value):
		if hud_state != value:
			_flicker()
		hud_state = value
		queue_redraw()
var system_line := "SYS NOMINAL  //  LINK 100%"
var runner_line := "KR-01 KILLSHOT"

var _phase := 0.0
var _flicker_left := 0.0
var _flash := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(delta: float) -> void:
	_phase += delta * TAU / 1.2
	if _flicker_left > 0.0:
		_flicker_left -= delta
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 2.2, 0.0)
	queue_redraw()


func _flicker() -> void:
	_flicker_left = 0.14 if not DropSettings.reduced_glitch else 0.06
	_flash = 1.0


func state_color() -> Color:
	match hud_state:
		&"unleashed":
			return DropUi.UNLEASHED_LINE
		&"trance":
			return DropUi.TRANCE_LINE
		_:
			return DropUi.CONTAINED_LINE


func _state_fill() -> Color:
	match hud_state:
		&"unleashed":
			return DropUi.UNLEASHED_FILL
		&"trance":
			return DropUi.TRANCE_FILL
		_:
			return DropUi.CONTAINED_FILL


func _draw() -> void:
	var tint := state_color()
	var cut := 16 if skin == null else skin.frame_cut
	var offset := 0.0
	if _flicker_left > 0.0:
		offset = sin(_phase * 40.0) * 4.0 * (_flicker_left / 0.14)
	var frame := Rect2(Vector2(offset, 30.0), Vector2(size.x, size.y - 30.0))
	var box := DropUi.chamfer(_state_fill(), Color(tint, 0.55 + 0.35 * _flash), 1, cut, Vector4(0, 0, 0, 0))
	draw_style_box(box, frame)

	# Icon box on top of the frame (§6.3: "an icon box sits on top of the main frame").
	var icon := Rect2(Vector2(frame.position.x + 14.0, 8.0), Vector2(38, 30))
	draw_rect(icon, Color(DropUi.VOID, 0.92))
	draw_rect(icon, Color(tint, 0.85), false, 1.0)
	match hud_state:
		&"unleashed":
			draw_colored_polygon(PackedVector2Array([
				icon.position + Vector2(19, 8), icon.position + Vector2(30, 22),
				icon.position + Vector2(8, 22),
			]), tint)
		&"trance":
			for i in 3:
				var y := icon.position.y + 10.0 + i * 5.0
				draw_line(Vector2(icon.position.x + 10.0, y), Vector2(icon.position.x + 28.0, y), tint, 1.6)
		_:
			draw_circle(icon.get_center(), 5.0, tint)

	var text_x := frame.position.x + 62.0
	draw_string(DropUi.FONT_MONO_BOLD, Vector2(text_x, frame.position.y + 22.0), String(hud_state).to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tint)
	draw_string(DropUi.FONT_MONO, Vector2(text_x, frame.position.y + 38.0), system_line,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DropUi.STEEL)
	draw_string(DropUi.FONT_MONO, Vector2(text_x, frame.position.y + 52.0), runner_line,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DropUi.STEEL)

	# Glowing wave across the lower half of the frame.
	var wave := Rect2(frame.position + Vector2(12.0, 60.0), Vector2(frame.size.x - 24.0, frame.size.y - 70.0))
	if wave.size.y > 6.0:
		_draw_wave(wave, tint)


func _draw_wave(box: Rect2, tint: Color) -> void:
	var centre := box.position.y + box.size.y * 0.5
	var amplitude := box.size.y * 0.38
	var glow := PackedVector2Array()
	var core := PackedVector2Array()
	var steps := 48
	for i in steps + 1:
		var t := float(i) / float(steps)
		var x := box.position.x + t * box.size.x
		var envelope := 0.55 + 0.45 * sin(t * PI)
		var y := centre + sin(_phase + t * TAU * 1.6) * amplitude * envelope
		var point := Vector2(x, y)
		core.append(point)
		glow.append(point)
	draw_polyline(glow, Color(tint, 0.28), 6.0, true)
	draw_polyline(core, tint, 1.8, true)
	# Baseline ticks so the wave reads as an instrument, not a doodle.
	draw_line(Vector2(box.position.x, box.end.y), Vector2(box.end.x, box.end.y), Color(tint, 0.25), 1.0)
