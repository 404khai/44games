## The visor's input map, registered at runtime so the layer needs no project.godot edit (the shared
## file belongs to other threads). An action the project already defines wins: nothing here steals a
## binding, which is why the modes sit on 4 / 5 / 6 rather than the weapon-slot digits.
##
##	Thermal  4     Night vision  5     Scan pulse  6
##
## The HUD prints these as keycaps in the style guide's language.
class_name VisionInput
extends RefCounted

const ACTIONS := {
	&"vision_thermal": [KEY_4],
	&"vision_night": [KEY_5],
	&"scan_pulse": [KEY_6],
}

## Every face button and dpad direction is already allocated by the controller and the hacking
## layer (see tools/build_input_map.gd), so the visor asks for the buttons a pad has spare: the
## paddles and misc buttons on an Elite/Steam-style pad. Each action tries its list in order and
## takes the first button nothing else holds; on a stock pad nothing is free and the visor stays
## keyboard-first, which is stated in docs/vision-modes.md rather than faked here.
const PAD_ACTIONS := {
	&"vision_thermal": [JOY_BUTTON_PADDLE1, JOY_BUTTON_MISC1],
	&"vision_night": [JOY_BUTTON_PADDLE2, JOY_BUTTON_MISC2],
	&"scan_pulse": [JOY_BUTTON_PADDLE3, JOY_BUTTON_MISC3],
}

const KEYCAPS := {
	&"vision_thermal": "4",
	&"vision_night": "5",
	&"scan_pulse": "6",
}


static func ensure() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		# A binding the player has moved wins: re-adding the default alongside it would leave the
		# action on two keys, and the settings tab could never take the visor off 4 / 5 / 6.
		if not _bound_to(action, false):
			for key in ACTIONS[action]:
				if _key_taken(action, key):
					continue
				var event := InputEventKey.new()
				event.physical_keycode = key
				InputMap.action_add_event(action, event)
		if _bound_to(action, true):
			continue
		for button in PAD_ACTIONS.get(action, []):
			if _pad_taken(action, button):
				continue
			var pad := InputEventJoypadButton.new()
			pad.button_index = button
			InputMap.action_add_event(action, pad)
			break


## Whether the action already carries a binding from one device: `pad` picks the joypad events, and
## anything else means the keyboard and mouse ones.
static func _bound_to(action: StringName, pad: bool) -> bool:
	for event in InputMap.action_get_events(action):
		if (event is InputEventJoypadButton) == pad:
			return true
	return false


static func _key_taken(action: StringName, key: int) -> bool:
	for other in InputMap.get_actions():
		if other == action or _is_ui_nav(other):
			continue
		for event in InputMap.action_get_events(other):
			if event is InputEventKey and (event as InputEventKey).physical_keycode == key:
				return true
	return false


static func _pad_taken(action: StringName, button: int) -> bool:
	for other in InputMap.get_actions():
		if other == action or _is_ui_nav(other):
			continue
		for event in InputMap.action_get_events(other):
			if event is InputEventJoypadButton \
					and (event as InputEventJoypadButton).button_index == button:
				return true
	return false


static func _is_ui_nav(action: StringName) -> bool:
	return String(action).begins_with("ui_")


static func keycap(action: StringName) -> String:
	if KEYCAPS.has(action):
		return KEYCAPS[action]
	if not InputMap.has_action(action):
		return "?"
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := (event as InputEventKey).physical_keycode
			if key != KEY_NONE:
				return OS.get_keycode_string(key)
	return "?"
