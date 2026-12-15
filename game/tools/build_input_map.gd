## Writes the SECTOR 44 input map into project.godot.
## Run: tools/run_tool.sh build_input_map
extends RefCounted

const DEADZONE := 0.2
const ALL_DEVICES := -1


func run() -> int:
	var actions := {
		"move_forward": [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)],
		"move_back": [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)],
		"move_left": [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)],
		"move_right": [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)],
		"look_up": [_axis(JOY_AXIS_RIGHT_Y, -1.0)],
		"look_down": [_axis(JOY_AXIS_RIGHT_Y, 1.0)],
		"look_left": [_axis(JOY_AXIS_RIGHT_X, -1.0)],
		"look_right": [_axis(JOY_AXIS_RIGHT_X, 1.0)],
		"sprint": [_key(KEY_SHIFT), _button(JOY_BUTTON_LEFT_STICK)],
		"walk_toggle": [_key(KEY_ALT), _button(JOY_BUTTON_DPAD_LEFT)],
		"jump": [_key(KEY_SPACE), _button(JOY_BUTTON_A)],
		"crouch": [_key(KEY_C), _key(KEY_CTRL), _button(JOY_BUTTON_B)],
		"interact": [_key(KEY_E), _button(JOY_BUTTON_LEFT_SHOULDER)],
		"fire": [_mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		"aim": [_mouse(MOUSE_BUTTON_RIGHT), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		"reload": [_key(KEY_R), _button(JOY_BUTTON_X)],
		"melee": [_key(KEY_F), _button(JOY_BUTTON_RIGHT_SHOULDER)],
		"weapon_swap": [_key(KEY_1), _mouse(MOUSE_BUTTON_WHEEL_UP), _mouse(MOUSE_BUTTON_WHEEL_DOWN), _button(JOY_BUTTON_Y)],
		"heal": [_key(KEY_Q), _button(JOY_BUTTON_DPAD_DOWN)],
		"pause": [_key(KEY_ESCAPE), _button(JOY_BUTTON_START)],
		"debug_cycle_environment": [_key(KEY_F2)],
		"drop_item": [_key(KEY_G), _button(JOY_BUTTON_DPAD_UP)],
		"mission_debug": [_key(KEY_F3)],
	}
	for action: String in actions:
		ProjectSettings.set_setting("input/" + action, {"deadzone": DEADZONE, "events": actions[action]})
	var err := ProjectSettings.save()
	print("input map written: %d actions (err %d)" % [actions.size(), err])
	return err


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.device = ALL_DEVICES
	e.physical_keycode = code
	return e


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.device = ALL_DEVICES
	e.button_index = button
	return e


func _button(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = ALL_DEVICES
	e.button_index = button
	return e


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = ALL_DEVICES
	e.axis = axis
	e.axis_value = value
	return e
