## The hacking input map, registered at runtime so the layer needs no project.godot edit (other
## threads own that file). Existing bindings win: if a level or the project already defines an
## action, nothing is overwritten.
##
##	Cyber sight   hold X        Cyberdeck  hold V      Tablet   hold T     Tendril  H
##	Quickhack     LMB (fire)    Tag        E           Help     R
##	Select hack   F5-F9, wheel Debug net  F3
##
## The overlay prints these in the style guide's keycap language.
class_name HackInput
extends RefCounted

const ACTIONS := {
	&"cyber_sight": [KEY_X],
	&"cyberdeck": [KEY_V],
	&"tablet": [KEY_T],
	&"hack_select_1": [KEY_F5],
	&"hack_select_2": [KEY_F6],
	&"hack_select_3": [KEY_F7],
	&"hack_select_4": [KEY_F8],
	&"hack_select_5": [KEY_F9],
	&"hack_next": [KEY_BRACKETRIGHT],
	&"hack_prev": [KEY_BRACKETLEFT],
	&"hack_debug": [KEY_F3],
	&"hack_cloak": [KEY_Z],
	&"tendril_lash": [KEY_H],
}

const PAD_ACTIONS := {
	&"cyber_sight": [JOY_BUTTON_LEFT_STICK],
	&"cyberdeck": [JOY_BUTTON_RIGHT_STICK],
	&"tablet": [JOY_BUTTON_BACK],
	&"hack_debug": [JOY_BUTTON_DPAD_UP],
	&"tendril_lash": [JOY_BUTTON_DPAD_RIGHT],
}

const KEYCAPS := {
	&"cyber_sight": "X",
	&"cyberdeck": "V",
	&"tablet": "T",
	&"fire": "LMB",
	&"interact": "E",
	&"reload": "R",
	&"hack_debug": "F3",
	&"hack_cloak": "Z",
	&"tendril_lash": "H",
	&"hack_select_1": "F5",
	&"hack_select_2": "F6",
	&"hack_select_3": "F7",
	&"hack_select_4": "F8",
	&"hack_select_5": "F9",
}


static func ensure() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for key in ACTIONS[action]:
			if _key_taken(action, key):
				continue
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
		for button in PAD_ACTIONS.get(action, []):
			if _pad_taken(action, button):
				continue
			var pad := InputEventJoypadButton.new()
			pad.button_index = button
			InputMap.action_add_event(action, pad)


## A key already bound to another action stays with it: the layer never steals a game binding.
## That is why the quickhack row is F5-F9 and not 1-5 (weapon_swap owns 1).
static func _key_taken(action: StringName, key: int) -> bool:
	for other in InputMap.get_actions():
		if other == action or _is_ui_nav(other):
			continue
		for event in InputMap.action_get_events(other):
			if event is InputEventKey and (event as InputEventKey).physical_keycode == key:
				return true
	return false


## Same rule for the pad: a button the game already uses (A jumps, L1 interacts) stays with it.
static func _pad_taken(action: StringName, button: int) -> bool:
	for other in InputMap.get_actions():
		if other == action or _is_ui_nav(other):
			continue
		for event in InputMap.action_get_events(other):
			if event is InputEventJoypadButton \
					and (event as InputEventJoypadButton).button_index == button:
				return true
	return false


## Godot's own `ui_*` actions own the dpad and the face buttons for menu navigation. They are not
## game bindings: a gameplay action may share a button with the UI layer, which only reads it while
## the tree is unpaused and a menu has focus.
static func _is_ui_nav(action: StringName) -> bool:
	return String(action).begins_with("ui_")


static func keycap(action: StringName) -> String:
	if KEYCAPS.has(action):
		return KEYCAPS[action]
	if InputMap.has_action(action):
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				var code := (event as InputEventKey).physical_keycode
				if code != 0:
					var text := OS.get_keycode_string(code)
					if not text.is_empty():
						return text.to_upper()
			elif event is InputEventJoypadButton:
				return "PAD %d" % (event as InputEventJoypadButton).button_index
	return String(action).to_upper()
