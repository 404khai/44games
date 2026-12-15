## Minimal four-tick crosshair; the gap opens with movement and tightens when aiming.
extends Control

@export var color := Color("#c8ff1e")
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


func _draw() -> void:
	var c := size * 0.5
	var gap := base_gap * (0.6 if aiming else 1.0) + spread * 14.0
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var a := c + dir * gap
		var b := c + dir * (gap + tick_length)
		draw_line(a + Vector2(1, 1), b + Vector2(1, 1), shadow, thickness)
		draw_line(a, b, color, thickness)
	draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), color)
