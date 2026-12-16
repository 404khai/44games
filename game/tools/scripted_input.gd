## The one way a script or a test presses a key.
##
## A capture rig, a probe and a suite all drive the game the same way a player does, and there are
## two ways to do it that look identical in code and are not:
##
##	Input.action_press(&"vision_thermal")   sets a held state, raises no event
##	ScriptedInput.tap(&"vision_thermal")    raises a real press and release
##
## Every system bound in `_unhandled_input` reads `event.is_action_pressed`, so only the second
## reaches it. A rig that pressed the first way filmed a mode that was never on — the visor's thermal,
## night and scan and the facility sheet were "staged, not captured" for exactly this reason — while
## the systems that read a held state in `_process` (aim, movement) worked fine. Both are here, named
## for what they are, so a call site has to choose on purpose.
class_name ScriptedInput
extends RefCounted


## A press and a release in one frame: what a key tap delivers to `_unhandled_input`.
static func tap(action: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	press.strength = 1.0
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


## Holds an action down: what a drawn-out trigger, a stick or a held key delivers.
static func hold(action: StringName) -> void:
	Input.action_press(action)


static func release(action: StringName) -> void:
	if Input.is_action_pressed(action):
		Input.action_release(action)
