## The objective log, compact by default: one chamfered panel that holds the objective the runner is
## on — its two-digit index, its state colour and its title, big enough to read at a glance — and
## counts the rest behind a key. `expanded` opens the whole list in place, in the same panel, so the
## log never becomes the wall of text that ate the frame.
class_name HudObjectives
extends Control

## Design metrics, in HUD units at 1080p. `HudLayout` reads these to reserve the panel's rect, so
## the sheet and the space it is given can never disagree.
const HEADER_H := 20.0
const CURRENT_H := 52.0
const QUEUED_H := 22.0
const ROW_H := 21.0
const PAD := 10.0
const HINT_H := 20.0
## The open log shows at most this many objectives: the sheet's right column has to leave room for
## Neuromancer's scan readout, and a nine-row log covered it. The rest is counted.
const MAX_ROWS := 5

var objectives: Array[Dictionary] = []
var expanded := false:
	set(value):
		expanded = value
		queue_redraw()
var accent := DropUi.ACID
var width := 356.0
var _flash := 0.0
var _pulse := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_pulse += delta
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 1.6, 0.0)
		queue_redraw()


## The height this panel wants for `count` objectives at a given width. Both the layout and the
## draw path call it, so the reserved rect is exactly what is painted.
static func height_for(count: int, is_open: bool) -> float:
	if count == 0:
		return 0.0
	if not is_open:
		return PAD + HEADER_H + CURRENT_H + QUEUED_H + PAD
	var rows := mini(count, MAX_ROWS)
	return PAD + HEADER_H + rows * ROW_H + HINT_H + PAD


## The tallest the open log can ever be, for the layout that has to keep the scan readout clear of it.
static func max_height() -> float:
	return height_for(MAX_ROWS + 1, true)


func set_objectives(list: Array[Dictionary]) -> void:
	var before := current_id()
	objectives = list.duplicate(true)
	if current_id() != before:
		_flash = 1.0
	queue_redraw()


func current() -> Dictionary:
	for objective in objectives:
		var state := StringName(objective.get("state", &"active"))
		if state != &"complete" and state != &"failed":
			return objective
	if objectives.size() > 0:
		return objectives[objectives.size() - 1]
	return {}


func current_id() -> String:
	var found := current()
	return String(found.get("id", "")) if not found.is_empty() else ""


func pending_count() -> int:
	var count := 0
	for objective in objectives:
		var state := StringName(objective.get("state", &"active"))
		if state != &"complete" and state != &"failed":
			count += 1
	return count


func preferred_height() -> float:
	return height_for(objectives.size(), expanded)


## Two-digit index of an objective as the log numbers it, from its own id when the mission gives one
## ("01", "02"), otherwise from its position.
func index_of(objective: Dictionary) -> String:
	var id := String(objective.get("id", ""))
	if id.length() == 2 and id.is_valid_int():
		return id
	for i in objectives.size():
		if objectives[i] == objective:
			return DropUi.index_string(i + 1)
	return "--"


func _draw() -> void:
	if objectives.is_empty():
		return
	var plate := Rect2(Vector2.ZERO, Vector2(width, preferred_height()))
	# The open log is an overlay over the rest of the sheet, so it is opaque; the compact panel keeps
	# a little of the world showing through.
	draw_style_box(DropUi.chamfer(Color(DropUi.PANEL, 0.95 if expanded else 0.86),
			Color(DropUi.LINE_BRIGHT, 0.85), 1, 12, Vector4(10, 8, 10, 8)), plate)
	# Header: the log's name and count on the left, the key that opens the rest on the right.
	var header_y := PAD + 12.0
	_text(Vector2(PAD, header_y), "OBJECTIVES  //  %02d" % objectives.size(),
			Color(DropUi.STEEL, 0.95), 10)
	_draw_key_chip(Vector2(width - PAD - 30.0, header_y - 11.0), "TAB", expanded)

	if expanded:
		_draw_list()
		var close := "TAB  //  CLOSE LOG"
		var close_width := DropUi.FONT_MONO.get_string_size(close, HORIZONTAL_ALIGNMENT_LEFT, -1,
				DropUi.fs(10)).x
		_text(Vector2(width - PAD - close_width, size.y - 6.0), close,
				Color(DropUi.STEEL, 0.8), 10)
		return

	var subject := current()
	if subject.is_empty():
		return
	var state := StringName(subject.get("state", &"active"))
	var tint := _state_color(state)
	var top := PAD + HEADER_H
	# The state rail: the one colour statement the compact panel makes, in the guide's state hues.
	draw_rect(Rect2(0.0, top + 4.0, 3.0, CURRENT_H - 8.0), tint)
	if _flash > 0.0:
		draw_rect(Rect2(0.0, top + 4.0, 3.0 + _flash * 6.0, CURRENT_H - 8.0), Color(tint, _flash))
	_text(Vector2(PAD + 8.0, top + 20.0), index_of(subject), tint, 15)
	var meta := String(subject.get("meta", "")).to_upper()
	var meta_width := 0.0
	if meta != "":
		meta_width = DropUi.FONT_MONO_BOLD.get_string_size(meta, HORIZONTAL_ALIGNMENT_LEFT, -1,
				DropUi.fs(10)).x
	var title := String(subject.get("text", "")).to_upper()
	draw_string(DropUi.FONT_DISPLAY_SEMI, Vector2(PAD + 34.0, top + 22.0), title,
			HORIZONTAL_ALIGNMENT_LEFT, width - PAD * 2.0 - 34.0 - meta_width - 10.0, DropUi.fs(23),
			DropUi.BONE)
	_text(Vector2(PAD + 34.0, top + 40.0), _state_word(state), tint, 10)
	if meta != "":
		_text(Vector2(width - PAD - meta_width, top + 40.0), meta, Color(DropUi.BONE, 0.9), 10)
	# Collapsed remainder.
	var queued_y := top + CURRENT_H + 14.0
	var more := pending_count() - 1
	var summary := "%02d COMPLETE" % (objectives.size() - pending_count())
	if more > 0:
		summary = "+%02d MORE" % more
	_text(Vector2(PAD, queued_y), summary, Color(DropUi.STEEL, 0.85), 10, false)
	draw_line(Vector2(PAD, queued_y - 12.0), Vector2(width - PAD, queued_y - 12.0),
			Color(DropUi.LINE, 0.9), 1.0)


func _draw_list() -> void:
	var y := PAD + HEADER_H + 6.0
	var shown := mini(objectives.size(), MAX_ROWS)
	for i in shown:
		var objective: Dictionary = objectives[i]
		var state := StringName(objective.get("state", &"active"))
		var tint := _state_color(state)
		var row := Rect2(PAD, y - 13.0, width - PAD * 2.0, ROW_H - 2.0)
		if state == &"active" and i == _current_index():
			draw_rect(row, Color(accent, 0.08))
			draw_rect(Rect2(row.position, Vector2(2.0, row.size.y)), tint)
		_text(Vector2(row.position.x + 6.0, y), index_of(objective), tint, 10)
		_text(Vector2(row.position.x + 30.0, y), _state_glyph(state), tint, 10)
		var label := String(objective.get("text", "")).to_upper()
		var dim := state == &"complete" or state == &"failed"
		draw_string(DropUi.FONT_DISPLAY_SEMI, Vector2(row.position.x + 48.0, y + 2.0), label,
				HORIZONTAL_ALIGNMENT_LEFT, row.size.x - 96.0, DropUi.fs(16),
				Color(DropUi.BONE, 0.55) if dim else DropUi.BONE)
		var meta := String(objective.get("meta", "")).to_upper()
		if meta != "":
			var meta_width := DropUi.FONT_MONO_BOLD.get_string_size(meta, HORIZONTAL_ALIGNMENT_LEFT,
					-1, DropUi.fs(10)).x
			_text(Vector2(row.end.x - meta_width - 4.0, y), meta, Color(DropUi.STEEL, 0.9), 10)
		y += ROW_H
	if objectives.size() > shown:
		_text(Vector2(PAD + 6.0, y), "+%02d MORE" % (objectives.size() - shown),
				Color(DropUi.STEEL, 0.85), 10, false)


func _current_index() -> int:
	var subject := current()
	for i in objectives.size():
		if objectives[i] == subject:
			return i
	return 0


func _draw_key_chip(at: Vector2, key: String, lit: bool) -> void:
	var width := maxf(24.0, DropUi.FONT_MONO_BOLD.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1,
			DropUi.fs(10)).x + 10.0)
	var box := Rect2(at, Vector2(width, 15.0))
	draw_rect(box, Color(DropUi.VOID, 0.8))
	draw_rect(box, Color(accent, 0.75 if lit else 0.4), false, 1.0)
	_text(box.position + Vector2(5.0, 11.0), key, accent if lit else Color(DropUi.STEEL, 0.9), 10)


func _state_word(state: StringName) -> String:
	match state:
		&"complete":
			return "COMPLETE"
		&"failed":
			return "FAILED"
		&"optional":
			return "OPTIONAL"
		_:
			return "ACTIVE"


func _state_glyph(state: StringName) -> String:
	match state:
		&"complete":
			return "✓"
		&"failed":
			return "×"
		&"optional":
			return "◇"
		_:
			return "▸"


## The guide's state hues: acid on the objective you are on, steel once it is behind you, signal red
## when it has failed, and steel for the optional line.
func _state_color(state: StringName) -> Color:
	match state:
		&"complete":
			return DropUi.STEEL
		&"failed":
			return DropUi.SIGNAL_RED
		&"optional":
			return DropUi.STEEL
		_:
			return accent


func _text(at: Vector2, text: String, color: Color, font_size := 10, bold := true) -> void:
	var font: Font = DropUi.FONT_MONO_BOLD if bold else DropUi.FONT_MONO
	draw_string(font, at + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			DropUi.fs(font_size), Color(DropUi.VOID, 0.8 * color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, DropUi.fs(font_size), color)
