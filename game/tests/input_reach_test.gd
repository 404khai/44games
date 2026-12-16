## Scripted-input reach: the path a capture rig, a probe or a tester drives the game through.
##
## Two presses look the same in code and are not:
##
##	Input.action_press(&"vision_thermal")   a held state, no event  -> nothing
##	ScriptedInput.tap(&"vision_thermal")    a real press/release    -> the visor toggles
##
## Every system bound in `_unhandled_input` reads `event.is_action_pressed`, so only the second
## reaches it. A rig that used the first photographed a mode that was never on, which is why the
## thermal, night-vision and scan stills were "staged, not captured" and the facility sheet could not
## be opened to camera at all. This suite presses the real way in the real campaign level and asserts
## each system actually turned on; it also proves the negative, so a game-side shortcut cannot make
## the harness look fixed while the path is still dead.
##
## Run: godot --headless --path game res://tests/input_reach_test.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const LEVEL := "res://scenes/levels/campaign.tscn"

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0
var level: CampaignLevel
var player: ThirdPersonCharacter
var rig: VisionRig
var hud: RunnerHud


func _ready() -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	await _boot()
	if level == null:
		_report()
		return
	await _visor()
	await _facility_sheet()
	await _binding_hygiene()
	await _clean_console()


func _boot() -> void:
	MissionSave.clear_checkpoint()
	MissionSave.clear_progress()
	Game.select_character(&"killshot")
	var packed := load(LEVEL) as PackedScene
	if not _check(packed != null, "the campaign level loads"):
		return
	level = packed.instantiate() as CampaignLevel
	add_child(level)
	for i in 180:
		await get_tree().physics_frame
		if level.player != null:
			break
	player = level.get(&"player") as ThirdPersonCharacter
	hud = level.get_node_or_null(^"UI/HUD") as RunnerHud
	_check(player != null, "the level stands up a runner")
	if player == null:
		return
	player.input_enabled = true
	# The visor is suit technology: the campaign puts one on every runner, a few frames after boot.
	for i in 60:
		await get_tree().physics_frame
		rig = player.find_child("VisionRig", true, false) as VisionRig
		if rig != null:
			break
	_check(rig != null, "the runner carries a visor")
	_check(hud != null, "the level has a HUD")
	await _frames(4)


# --- the visor -------------------------------------------------------------------------------

## Thermal, night vision and the scan pulse, each driven by the press a player makes.
func _visor() -> void:
	if rig == null:
		return
	_check(VisionTypes.mode_id(rig.mode) == &"none", "the visor starts off (%s)"
			% VisionTypes.mode_id(rig.mode))

	# The negative first: the harness's old press, which reaches nothing. If this ever toggles the
	# visor, the modes are reading a held state somewhere and the rig's own press is not the path.
	Input.action_press(&"vision_thermal")
	await _frames(4)
	_check(rig.mode == VisionTypes.Mode.NONE,
			"a held key alone does not turn the visor on (the harness's old press)")
	Input.action_release(&"vision_thermal")

	ScriptedInput.tap(&"vision_thermal")
	await _frames(4)
	_check(rig.mode == VisionTypes.Mode.THERMAL, "a scripted press turns thermal on (%s)"
			% VisionTypes.mode_id(rig.mode))
	_check(rig.thermal.active, "the heat pass is running under it")
	_check(rig.thermal.viewport != null and rig.thermal.viewport.size.x > 0,
			"the heat buffer is sized (%s)" % str(rig.thermal.viewport.size if rig.thermal else "none"))

	ScriptedInput.tap(&"vision_thermal")
	await _frames(4)
	_check(rig.mode == VisionTypes.Mode.NONE, "a second press turns thermal off (%s)"
			% VisionTypes.mode_id(rig.mode))
	_check(not rig.thermal.active, "the heat pass stops with it")

	ScriptedInput.tap(&"vision_night")
	await _frames(4)
	_check(rig.mode == VisionTypes.Mode.NIGHT, "a scripted press turns night vision on (%s)"
			% VisionTypes.mode_id(rig.mode))
	_check(rig.night.active, "the intensifier is running under it")
	_check(not rig.thermal.active, "the two modes are exclusive")

	ScriptedInput.tap(&"vision_night")
	await _frames(4)
	_check(rig.mode == VisionTypes.Mode.NONE, "a second press turns night vision off (%s)"
			% VisionTypes.mode_id(rig.mode))

	rig.power.charge = rig.power.capacity
	rig.pulse.cooldown_left = 0.0
	var charge_before := rig.power.charge
	ScriptedInput.tap(&"scan_pulse")
	await _frames(4)
	_check(rig.pulse.cooldown_left > 0.0, "a scripted press fires the scan pulse (cooldown %.1f s)"
			% rig.pulse.cooldown_left)
	_check(rig.power.charge < charge_before or rig.power.empty(),
			"the pulse spends the cell (%.2f -> %.2f)" % [charge_before, rig.power.charge])


# --- the facility sheet ----------------------------------------------------------------------

## The map a player opens with M, which no still could show: the press has to reach the level and the
## sheet has to come up on screen, not merely be flagged open.
func _facility_sheet() -> void:
	if hud == null:
		return
	_check(not hud.map_open(), "the facility sheet starts closed")
	ScriptedInput.tap(&"facility_map")
	await _frames(6)
	_check(hud.map_open(), "a scripted press opens the facility sheet")
	var map := hud.map_node()
	_check(map != null and map.visible, "the sheet is on screen (%s)"
			% ("visible" if map != null and map.visible else "not drawn"))
	_check(map != null and map.size.x > 0.0 and map.size.y > 0.0,
			"the sheet has a drawn area (%s)" % str(map.size if map != null else Vector2.ZERO))
	ScriptedInput.tap(&"facility_map")
	await _frames(6)
	_check(not hud.map_open(), "a second press closes it")


# --- bindings ---------------------------------------------------------------------------------

## The actions this suite presses are the ones the HUD prints and the rebind table offers, and none of
## them is missing from the map (a missing action logs an engine error on every key event).
func _binding_hygiene() -> void:
	for action in [&"vision_thermal", &"vision_night", &"scan_pulse", &"facility_map", &"tablet"]:
		_check(InputMap.has_action(action), "the %s action exists" % action)
	_check(not InputMap.action_get_events(&"vision_thermal").is_empty(),
			"thermal has a real binding, not only a keycap")
	_check(VisionInput.keycap(&"vision_thermal") == "4", "the keycap names the real control (%s)"
			% VisionInput.keycap(&"vision_thermal"))
	# The controls tab has to own every key a player might want to move: the charge drop and the three
	# visor keys were on no row, so a player could not rebind them at all.
	var listed := {}
	for group: Dictionary in DropSettings.BIND_GROUPS:
		for entry: Dictionary in group.actions:
			listed[String(entry.action)] = true
	_check(listed.has("drop_item"), "the controls tab offers the charge drop")
	for action in [&"vision_thermal", &"vision_night", &"scan_pulse"]:
		_check(listed.has(action), "the controls tab offers %s" % action)
	# And a moved key has to stay moved: the visor's own ensure() runs every boot and used to add its
	# default alongside the player's binding, leaving thermal on two keys.
	var moved := InputEventKey.new()
	moved.physical_keycode = KEY_K
	DropSettings.rebind(&"vision_thermal", moved)
	VisionInput.ensure()
	var keys: Array = []
	for event in InputMap.action_get_events(&"vision_thermal"):
		if event is InputEventKey:
			keys.append((event as InputEventKey).physical_keycode)
	_check(keys.size() == 1, "a rebound visor key is the only key on it (%d: %s)"
			% [keys.size(), str(keys)])
	_check(keys.has(KEY_K), "...and it is the player's own key")
	DropSettings.reset()
	await _frames(2)


# --- the console ------------------------------------------------------------------------------

## The whole run, on the real level: a scripted session must not raise one error or warning.
func _clean_console() -> void:
	var counts := capture.snapshot()
	_check(counts.x == 0, "the scripted session raises no engine errors (%d)" % counts.x)
	_check(counts.y == 0, "the scripted session raises no engine warnings (%d)" % counts.y)


# --- helpers ----------------------------------------------------------------------------------

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if ok:
		print("  pass  %s" % label)
	else:
		print("  FAIL  %s" % label)
		failures.append(label)
	return ok


func _report() -> void:
	if level != null:
		level.queue_free()
	print("checks: %d  failures: %d  errors: %d  warnings: %d"
			% [checks, failures.size(), capture.errors.size(), capture.warnings.size()])
	if failures.is_empty() and capture.errors.is_empty() and capture.warnings.is_empty():
		print("INPUT REACH TESTS PASSED")
		get_tree().quit(0)
	else:
		for failure in failures:
			print("  - %s" % failure)
		for error in capture.errors:
			print("  ! %s" % error)
		for warning in capture.warnings:
			print("  ~ %s" % warning)
		get_tree().quit(1)
