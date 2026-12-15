## Display type with the style guide's glitch accent: every 2.5-5 s the type splits into magenta and
## cyan ghosts for 140 ms (§6.3). Body text never glitches, and the accessibility toggle damps it to
## state changes only.
class_name GlitchLabel
extends Control

@export var text := "":
	set(value):
		text = value
		_refresh()
@export var font_size := 220
@export var color := DropUi.ACID
@export var track := 0.0
@export var min_interval := 2.5
@export var max_interval := 5.0
@export var burst := 0.14

var _main: Label
var _ghost_a: Label
var _ghost_b: Label
var _timer := 2.5
var _burst_left := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main = _make(color)
	_ghost_a = _make(Color(DropUi.MAGENTA, 0.75))
	_ghost_b = _make(Color("#18e6f0", 0.75))
	_add(_ghost_a)
	_add(_ghost_b)
	_add(_main)
	_refresh()
	_timer = randf_range(min_interval, max_interval)


func _make(tint: Color) -> Label:
	var node := Label.new()
	node.add_theme_font_override(&"font", DropUi.FONT_DISPLAY)
	node.add_theme_font_size_override(&"font_size", font_size)
	node.add_theme_color_override(&"font_color", tint)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


func _add(node: Label) -> void:
	add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _refresh() -> void:
	if _main == null:
		return
	for node: Label in [_main, _ghost_a, _ghost_b]:
		node.text = text
		if track != 0.0:
			node.add_theme_constant_override(&"extra_spacing_glyph", int(track))


## Fires an immediate split, for state changes (never for body text).
func pulse(duration := 0.14) -> void:
	_burst_left = maxf(_burst_left, duration)


func _process(delta: float) -> void:
	var damped := DropSettings.loaded and DropSettings.reduced_glitch
	if not damped:
		_timer -= delta
		if _timer <= 0.0:
			pulse(burst)
			_timer = randf_range(min_interval, max_interval)
	if _burst_left > 0.0:
		_burst_left -= delta
		var scale := burst if damped else 1.0
		var jitter := randf_range(-10.0, 10.0) * scale
		_ghost_a.position = Vector2(jitter - 7.0 * scale, 0)
		_ghost_b.position = Vector2(-jitter + 7.0 * scale, 0)
		_main.position = Vector2.ZERO
		_set_visible(true)
		if _burst_left <= 0.0:
			_set_visible(false)
	else:
		_set_visible(false)


func _set_visible(glitching: bool) -> void:
	var damped := DropSettings.loaded and DropSettings.reduced_glitch
	_ghost_a.visible = glitching
	_ghost_b.visible = glitching
	_ghost_a.modulate.a = 0.45 if damped else 0.75
	_ghost_b.modulate.a = _ghost_a.modulate.a
