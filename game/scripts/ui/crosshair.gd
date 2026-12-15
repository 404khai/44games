## Four-tick crosshair (§6.2): 2 px ticks, the gap opens with speed and closes when aiming, with a
## 1 px void shadow so it holds over bright fog. Hit and kill markers are shape-coded (four ticks vs
## a crossed X) so they read without colour.
class_name Crosshair
extends Control

@export var color := DropUi.ACID
@export var shadow := Color(0, 0, 0, 0.55)
@export var tick_length := 9.0
@export var thickness := 2.0
@export var base_gap := 7.0

var spread := 0.0:
	set(value):
		spread = value
		queue_redraw()
var aiming := false:
	set(value):
		aiming = value
		queue_redraw()

var cloaked := false:
	set(value):
		cloaked = value
		queue_redraw()

var _hit_left := 0.0
var _hit_kind: StringName = &""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func flash_hit(kind: StringName = &"hit") -> void:
	_hit_kind = kind
	_hit_left = 0.22 if kind == &"kill" else 0.12
	queue_redraw()


func _process(delta: float) -> void:
	if _hit_left > 0.0:
		_hit_left -= delta
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var gap := base_gap * (0.6 if aiming else 1.0) + spread * 14.0
	var tint := Color(color, 0.55) if cloaked else color
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var a := c + dir * gap
		var b := c + dir * (gap + tick_length * (0.55 if cloaked else 1.0))
		draw_line(a + Vector2(1, 1), b + Vector2(1, 1), shadow, thickness)
		draw_line(a, b, tint, thickness)
	draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), tint)

	if _hit_left > 0.0:
		var kill := _hit_kind == &"kill"
		var hit_tint := DropUi.SIGNAL_RED if kill else DropUi.BONE
		var reach := gap + tick_length + 6.0
		var inner := reach - 5.0
		for dir: Vector2 in [Vector2(1, 1).normalized(), Vector2(1, -1).normalized(),
				Vector2(-1, 1).normalized(), Vector2(-1, -1).normalized()]:
			var a := c + dir * (reach if kill else inner)
			var b := c + dir * (reach + 6.0 if kill else reach)
			draw_line(a, b, Color(DropUi.VOID, 0.6), 3.0)
			draw_line(a, b, hit_tint, 2.0)
