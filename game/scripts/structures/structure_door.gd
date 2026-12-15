## A hinged structure door. Owns nothing but the swing: the animation thread's door logic can drive
## `set_open()` (or replace this script) while the mesh and the `Door_Pivot` node stay as built.
##
## The level builder parents the leaf mesh to a node named `Door_Pivot` at the hinge line, with the
## leaf extending along its +X axis, so a rotation about Y swings it open. The runner opens a door by
## pressing `interact` within `lever_radius`.
class_name StructureDoor
extends Node3D

signal toggled(open: bool)

@export var open_angle := 96.0
@export var open_seconds := 0.55
@export var lever_radius := 3.2
## Seconds before it swings shut again on its own; 0 keeps it where the runner left it.
@export var close_after := 0.0
@export var starts_open := false
## Shown as a prompt label on approach, e.g. "PUMP CONTROL".
@export var label := ""

var pivot: Node3D
var is_open := false

var _tween: Tween
var _close_timer := 0.0
var _closed_yaw := 0.0


func bind() -> void:
	_closed_yaw = pivot.rotation.y
	set_process(label != "")
	if starts_open:
		set_open(true, true)


func set_open(value: bool, instant := false) -> void:
	if pivot == null or (value == is_open and not instant):
		return
	is_open = value
	var target := _closed_yaw + (deg_to_rad(open_angle) if value else 0.0)
	if _tween and _tween.is_valid():
		_tween.kill()
	if instant:
		pivot.rotation.y = target
	else:
		_tween = create_tween()
		_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_property(pivot, "rotation:y", target, open_seconds)
	_close_timer = close_after if value else 0.0
	toggled.emit(value)


func toggle() -> void:
	set_open(not is_open)


func _process(delta: float) -> void:
	if _close_timer > 0.0:
		_close_timer -= delta
		if _close_timer <= 0.0:
			set_open(false)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact"):
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return
	if player.global_position.distance_to(global_position) <= lever_radius:
		toggle()
		get_viewport().set_input_as_handled()
