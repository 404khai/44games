## Callouts as subtitle-style text (§6.2: in-world text gets a 1 px void shadow, not a panel). Up to
## three live lines, each with a speaker tag, tone colour and a four-second life. Honours the
## accessibility subtitle toggle.
class_name HudSubtitles
extends Control

const MAX_LINES := 3
const LIFETIME := 4.0

var lines: Array[Dictionary] = []

var _font: Font = DropUi.FONT_MONO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func push_line(text: String, speaker := "", tone: StringName = &"neutral") -> void:
	if DropSettings.loaded and not DropSettings.subtitles:
		return
	lines.append({"text": text, "speaker": speaker, "tone": tone, "age": 0.0})
	while lines.size() > MAX_LINES:
		lines.pop_front()
	queue_redraw()


func clear() -> void:
	lines.clear()
	queue_redraw()


func _process(delta: float) -> void:
	if lines.is_empty():
		return
	var changed := false
	for line in lines:
		line.age = float(line.age) + delta
	for i in range(lines.size() - 1, -1, -1):
		if float(lines[i].age) >= LIFETIME:
			lines.remove_at(i)
			changed = true
	if changed:
		queue_redraw()


func _draw() -> void:
	if lines.is_empty():
		return
	var y := size.y
	for i in range(lines.size() - 1, -1, -1):
		var line: Dictionary = lines[i]
		var age := float(line.age)
		var alpha := clampf(1.0 - (age - LIFETIME + 0.5) / 0.5, 0.0, 1.0)
		var text: String = line.text
		var speaker: String = line.speaker
		var color := _tone_color(line.tone)
		var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		if speaker != "":
			width += _font.get_string_size(speaker + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var x := size.x * 0.5 - width * 0.5
		if speaker != "":
			draw_string(DropUi.FONT_MONO_BOLD, Vector2(x + 1, y + 1), speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(12), Color(DropUi.VOID, 0.85 * alpha))
			draw_string(DropUi.FONT_MONO_BOLD, Vector2(x, y), speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(12), Color(color, alpha))
			x += _font.get_string_size(speaker + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(_font, Vector2(x + 1, y + 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(16), Color(DropUi.VOID, 0.85 * alpha))
		draw_string(_font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(16), Color(DropUi.BONE, alpha))
		y -= 22.0


func _tone_color(tone: StringName) -> Color:
	match tone:
		&"danger":
			return DropUi.SIGNAL_RED
		&"objective":
			return DropUi.ACID
		&"system":
			return DropUi.STEEL
		&"intel":
			return DropUi.CYAN
		_:
			return DropUi.BONE
