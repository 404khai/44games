## Settings screen wrapper: the shell backdrop, the panel, and a back route to wherever it opened from.
extends Control

var _panel: SettingsPanel


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)
	_panel = SettingsPanel.new()
	_panel.position = Vector2(DropUi.MENU_MARGIN, 72)
	_panel.size = Vector2(1920 - DropUi.MENU_MARGIN * 2, 1080 - 72 - 84)
	_panel.back_requested.connect(_back)
	add_child(_panel)
	var boot := BootSequence.new()
	add_child(boot)
	boot.stage(_panel, 0.0, 14.0)
	boot.play()
	DropUi.focus_first.call_deferred(_panel)


func _back() -> void:
	ScreenNav.back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()


## Test hooks: the smoke suite drives the panel directly.
func panel() -> SettingsPanel:
	return _panel
