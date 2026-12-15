## Pause overlay. Toggled by the "pause" action; pauses the tree and frees the mouse.
extends CanvasLayer

signal resumed

@onready var _resume: Button = %Resume


func _ready() -> void:
	visible = false
	%Resume.pressed.connect(close)
	%MainMenu.pressed.connect(Game.open_main_menu)
	%Quit.pressed.connect(get_tree().quit)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	resumed.emit()
