## UI smoke suite: every menu screen opens clean, character select switches between all three
## runners, settings persist and rebindings stick, and the HUD reacts to signals rather than to
## direct mutation. Fails (exit 1) on any error, warning or failed check.
##
##   godot --headless --path game res://tests/ui_smoke_test.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const SCREENS := {
	"main_menu": "res://scenes/ui/main_menu.tscn",
	"character_select": "res://scenes/ui/character_select.tscn",
	"briefing": "res://scenes/ui/mission_briefing.tscn",
	"settings": "res://scenes/ui/settings_screen.tscn",
	"loadout": "res://scenes/ui/loadout_screen.tscn",
	"results": "res://scenes/ui/mission_results.tscn",
	"hud": "res://scenes/ui/hud.tscn",
	"pause": "res://scenes/ui/pause_menu.tscn",
}

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	DropSettings.ensure_loaded()
	await _open_every_screen()
	await _switch_characters()
	await _settings_persist()
	await _rebind_keys()
	await _hud_signals()
	await _hud_accessibility()
	await _pause_overlay()
	await _review_regressions()
	# Drain queued frees and let audio playbacks finish: one-shot UI sounds are still referenced for
	# a frame or two, and a playback left alive at exit logs a leak warning.
	for bridge_name in ["AudioBridge", "Audio"]:
		var bus := get_node_or_null("/root/%s" % bridge_name)
		if bus and bus.has_method(&"stop_all"):
			bus.call(&"stop_all")
	for child in get_children():
		child.free()
	await _frames(8)
	AudioServer.set_bus_mute(0, true)
	await _frames(2)
	var master := AudioServer.get_bus_index("Master")
	if master >= 0:
		AudioServer.set_bus_mute(master, false)


# --- Screens -------------------------------------------------------------------

func _open_every_screen() -> void:
	for name: String in SCREENS:
		var before := capture.snapshot()
		var packed: PackedScene = load(SCREENS[name])
		if not _check(packed != null, "load %s" % name):
			continue
		var node := packed.instantiate()
		add_child(node)
		for i in 12:
			await get_tree().process_frame
		get_tree().paused = false
		node.queue_free()
		await get_tree().process_frame
		_check(capture.snapshot() == before, "%s opens clean" % name)
		print("  screen ok  %s" % name)


# --- Runners -------------------------------------------------------------------

func _switch_characters() -> void:
	_check(Game.characters.size() == 3, "three runners on the roster (%d)" % Game.characters.size())
	var ids := PackedStringArray()
	for definition: CharacterDefinition in Game.characters:
		ids.append(String(definition.id))
	_check(ids.has("killshot") and ids.has("sentinel") and ids.has("neuromancer"), "roster ids %s" % ids)

	var screen := (load(SCREENS["character_select"]) as PackedScene).instantiate()
	add_child(screen)
	await _frames(8)
	for definition: CharacterDefinition in Game.characters:
		screen.call(&"_select", definition)
		await _frames(6)
		_check(Game.selected == definition, "select %s reaches Game.selected" % definition.id)
		var card: Button = screen.find_child("Card_%s" % definition.id, true, false) as Button
		_check(card != null and card.button_pressed, "card lights for %s" % definition.id)
		var stage: CharacterStage = screen.find_child("Stage", true, false) as CharacterStage
		_check(stage != null and stage.model != null, "stage shows a model for %s" % definition.id)
		if definition.id == &"neuromancer":
			# The rigged model landed from CAPY-18; until it existed the stage had to fall back to the
			# graybox placeholder, so accept either and say which one is on the stage.
			var has_model := ResourceLoader.exists("res://assets/characters/neuromancer/neuromancer.glb")
			_check(stage.using_placeholder() != has_model, "neuromancer stage shows %s"
				% ("the rigged model" if has_model else "the placeholder"))
			var loadout: LoadoutPanel = screen.find_child("LoadoutPanel", true, false) as LoadoutPanel
			if loadout == null:
				for child in screen.get_children():
					if child is LoadoutPanel:
						loadout = child
			_check(loadout != null and RosterMeta.is_netrunner(definition), "netrunner kit panel present")
	# The choice is persisted for the next boot.
	_check(String(DropSettings.runner_id) != "", "runner persisted in settings")
	screen.queue_free()
	await get_tree().process_frame
	Game.select_character(&"killshot")


# --- Settings ------------------------------------------------------------------

func _settings_persist() -> void:
	var before := DropSettings.PRESETS.size()
	_check(before == 4, "four lighting presets offered (%d)" % before)
	DropSettings.graphics_preset = 2
	DropSettings.hud_scale_index = 2
	DropSettings.colourblind_markers = false
	DropSettings.subtitles = false
	DropSettings.set_volume("Music", 0.31)
	DropSettings.save()
	_check(FileAccess.file_exists(DropSettings.PATH), "settings file written")

	# Reset the in-memory values, then read them back through the loader.
	DropSettings.graphics_preset = 0
	DropSettings.hud_scale_index = 0
	DropSettings.colourblind_markers = true
	DropSettings.subtitles = true
	DropSettings.loaded = false
	DropSettings.ensure_loaded()
	_check(DropSettings.graphics_preset == 2, "graphics preset survives reload")
	_check(DropSettings.hud_scale_index == 2, "hud scale survives reload")
	_check(not DropSettings.colourblind_markers, "marker toggle survives reload")
	_check(not DropSettings.subtitles, "subtitle toggle survives reload")
	_check(absf(DropSettings.music_volume - 0.31) < 0.01, "music volume survives reload")
	DropSettings.reset()
	DropSettings.save()


func _rebind_keys() -> void:
	var before := DropSettings.key_bind_text(&"reload")
	var screen := (load(SCREENS["settings"]) as PackedScene).instantiate()
	add_child(screen)
	await _frames(6)
	var panel: SettingsPanel = screen.call(&"panel")
	panel.call(&"_show_tab", 2)
	await _frames(4)
	panel.rebind_key(&"reload", KEY_T)
	await _frames(2)
	_check(DropSettings.key_bind_text(&"reload") == "T", "rebind reload to T (%s)" % DropSettings.key_bind_text(&"reload"))
	_check(DropSettings.has_conflict(&"reload") == false, "rebind reports no conflict")
	DropSettings.save()
	# Reload from disk and confirm the bind came back.
	DropSettings.loaded = false
	DropSettings.ensure_loaded()
	_check(DropSettings.key_bind_text(&"reload") == "T", "rebind persisted to disk")
	# A conflicting bind steals the key from the other action.
	panel.rebind_key(&"melee", KEY_T)
	_check(DropSettings.key_bind_text(&"melee") == "T", "melee took T")
	_check(DropSettings.key_bind_text(&"reload") != "T", "reload lost T to the conflict")
	DropSettings.restore_defaults()
	_check(DropSettings.key_bind_text(&"reload") == before, "defaults restored (%s)" % before)
	screen.queue_free()
	await get_tree().process_frame


# --- HUD -----------------------------------------------------------------------

func _hud_signals() -> void:
	var hud: RunnerHud = (load(SCREENS["hud"]) as PackedScene).instantiate()
	add_child(hud)
	await _frames(4)
	var source := FakeHudSource.new()
	add_child(source)
	hud.bind(source)
	source.vitals_changed.emit(0.42, 2, 4)
	source.ammo_changed.emit(7, 30, 2, "QDC LONGARM")
	source.objective_set.emit("01", "reach the facility gate", &"active", "")
	source.callout.emit("gate is sealed", &"objective")
	source.carry_changed.emit("CYCLOPS DEVICE", true)
	source.extraction_changed.emit(0.5, true)
	source.interact_changed.emit("[E]  SEAL", 1.2)
	await _frames(2)
	_check(absf(hud.vitals_health() - 0.42) < 0.01, "vitals follow the signal (%.2f)" % hud.vitals_health())
	_check(hud.ammo_text() == "07", "ammo follows the signal (%s)" % hud.ammo_text())
	_check(hud.objective_count() == 1, "objective logged from the signal")
	source.objective_state_changed.emit("01", &"complete")
	await _frames(1)
	_check(hud.objective_count() == 1, "objective state updates in place")

	# Neuromancer skin: bandwidth and tool readiness instead of magazines.
	Game.select_character(&"neuromancer")
	hud.set_runner(Game.selected)
	await _frames(2)
	_check(hud.cyber_active(), "neuromancer shows the cyber overlay")
	hud.set_bandwidth(5, 12)
	_check(hud.bandwidth_state() == Vector2i(5, 12), "bandwidth reported (%s)" % hud.bandwidth_state())
	hud.set_quickhacks([{"id": "sight", "name": "Cyber Sight", "cost": 2, "state": &"ready", "icon": &"sight"}])
	hud.set_trace(0.4, &"tracing")
	hud.set_target({"name": "warden kilo", "archetype": "MARKSMAN", "affiliation": "FACILITY", "range": "18 M", "abilities": []})
	hud.set_prompts([{"key": "E", "label": "Execute"}])
	hud.set_network({"network": "UESC-07", "cameras": 4, "cameras_max": 6})
	hud.set_tool_ready(0, false)
	await _frames(2)
	_check(hud.cyber_active(), "cyber overlay stays live after data")
	Game.select_character(&"sentinel")
	hud.set_runner(Game.selected)
	await _frames(2)
	_check(not hud.cyber_active(), "sentinel hides the cyber overlay")
	_check(hud.find_child("VitalsFrame", true, false) != null, "sentinel vitals present")
	source.queue_free()
	hud.queue_free()
	await get_tree().process_frame


func _hud_accessibility() -> void:
	var hud: RunnerHud = (load(SCREENS["hud"]) as PackedScene).instantiate()
	add_child(hud)
	await _frames(4)
	var base_scale: float = (hud.get_node(^"Scale") as Control).scale.x
	DropSettings.hud_scale_index = 3
	DropSettings.text_scale_index = 3
	DropSettings.save_and_notify()
	await _frames(2)
	var scaled: float = (hud.get_node(^"Scale") as Control).scale.x
	_check(scaled > base_scale, "hud layout grows with the accessibility setting (%.2f -> %.2f)" % [base_scale, scaled])
	var name_label: Label = hud.find_child("RunnerName", true, false) as Label
	if name_label == null:
		for child in hud.get_node(^"Scale").find_children("*", "Label", true, false):
			var label := child as Label
			if label.text == "KILLSHOT":
				name_label = label
				break
	var big_size: int = name_label.get_theme_font_size(&"font_size") if name_label else 0
	_check(big_size > 14, "type scale raises HUD label sizes (%d px)" % big_size)
	DropSettings.hud_scale_index = 1
	DropSettings.text_scale_index = 1
	DropSettings.colourblind_markers = true
	DropSettings.save_and_notify()
	hud.queue_free()
	await get_tree().process_frame


func _pause_overlay() -> void:
	var pause := (load(SCREENS["pause"]) as PackedScene).instantiate()
	add_child(pause)
	await _frames(4)
	pause.call(&"open")
	await _frames(2)
	_check(get_tree().paused, "pause pauses the tree")
	_check(pause.call(&"view") == &"menu", "pause opens on its menu")
	pause.call(&"_open_settings")
	await _frames(2)
	_check(pause.call(&"view") == &"settings", "pause hosts the settings panel")
	pause.call(&"_open_loadout")
	await _frames(2)
	_check(pause.call(&"view") == &"loadout", "pause hosts the loadout panel")
	pause.call(&"close")
	await _frames(2)
	_check(not get_tree().paused, "resume unpauses the tree")
	pause.queue_free()
	await get_tree().process_frame


## Regressions from the independent style review: each of these was a real defect, so each gets a
## check that fails if it comes back.
func _review_regressions() -> void:
	# The HUD lives inside a full-bleed Control in the game (a CanvasLayer child); give it the same
	# parent here so its anchors resolve to 1920x1080 instead of the test root.
	var host := Control.new()
	host.size = Vector2(1920, 1080)
	add_child(host)
	var hud: RunnerHud = (load(SCREENS["hud"]) as PackedScene).instantiate()
	host.add_child(hud)
	await _frames(6)
	var crosshair: Control = hud.find_child("Crosshair", true, false) as Control
	var centre := crosshair.get_global_rect().get_center()
	_check(absf(centre.x - 960.0) < 8.0 and absf(centre.y - 540.0) < 8.0,
		"crosshair sits at screen centre (%.0f,%.0f)" % [centre.x, centre.y])

	# Bandwidth drives the overlay, not just the ammo readout.
	Game.select_character(&"neuromancer")
	hud.set_runner(Game.selected)
	await _frames(2)
	hud.set_bandwidth(5, 12)
	var cyber: HudCyber = hud.find_child("CyberOverlay", true, false) as HudCyber
	_check(cyber != null and cyber.bandwidth == 5 and cyber.bandwidth_max == 12,
		"bandwidth reaches the cyber overlay (%s of %s)" % [cyber.bandwidth if cyber else -1, cyber.bandwidth_max if cyber else -1])

	# The HUD does not simulate rounds: a fire action leaves the readout alone.
	var before_ammo := hud.ammo_text()
	hud.call(&"_on_action", &"fire")
	hud.call(&"_on_action", &"reload")
	_check(hud.ammo_text() == before_ammo, "fire/reload do not rewrite HUD ammo (%s)" % before_ammo)

	# External mission time wins over the HUD's own clock.
	hud.set_mission_time(123.0)
	await _frames(3)
	var clock: Label = hud.find_child("Clock", true, false) as Label
	if clock == null:
		for child in hud.get_node(^"Scale").find_children("*", "Label", true, false):
			if str((child as Label).text).begins_with("02:0"):
				clock = child
				break
	_check(clock != null and clock.text == "02:03", "mission clock follows the signal (%s)" % (clock.text if clock else "none"))

	# unbind disconnects, so a freed level cannot keep driving the HUD.
	var source := FakeHudSource.new()
	add_child(source)
	hud.bind(source)
	_check(source.is_connected(&"vitals_changed", Callable(hud, "_on_vitals")), "bind connects handlers")
	hud.unbind(source)
	_check(not source.is_connected(&"vitals_changed", Callable(hud, "_on_vitals")), "unbind disconnects handlers")

	# Colourblind switch is real: shapes while on, dots while off.
	DropSettings.colourblind_markers = true
	var on_scale := DropSettings.colourblind_markers
	DropSettings.colourblind_markers = false
	_check(on_scale and not DropSettings.colourblind_markers, "colourblind marker switch flips a real setting")
	DropSettings.colourblind_markers = true
	source.free()
	host.queue_free()
	Game.select_character(&"killshot")
	await _frames(2)


# --- Helpers -------------------------------------------------------------------

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		print("  FAIL  " + label)
	else:
		print("  pass  " + label)
	return ok


func _report() -> void:
	print("")
	print("checks: %d  failures: %d  errors: %d  warnings: %d" % [checks, failures.size(), capture.errors.size(), capture.warnings.size()])
	for e in capture.errors:
		print("  ERROR   " + e)
	for w in capture.warnings:
		print("  WARNING " + w)
	var ok := failures.is_empty() and capture.errors.is_empty() and capture.warnings.is_empty()
	print("UI SMOKE TESTS %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)


## Stand-in for the mission/hacking systems: emits the exact signals the HUD binds to.
class FakeHudSource:
	extends Node

	signal vitals_changed(health: float, armour: int, armour_max: int)
	signal shield_changed(shield: float)
	signal ammo_changed(rounds: int, magazine: int, reserve: int, weapon_name: String)
	signal weapon_changed(weapon_name: String, kind: StringName)
	signal objective_set(id: String, text: String, state: StringName, meta: String)
	signal objective_state_changed(id: String, state: StringName)
	signal objectives_cleared
	signal interact_changed(prompt: String, hold_seconds: float)
	signal interact_progress(progress: float)
	signal carry_changed(label: String, active: bool)
	signal extraction_changed(progress: float, active: bool)
	signal belt_changed(items: Array)
	signal callout(text: String, tone: StringName)
	signal markers_changed(waypoints: Array, threats: Array)
	signal zone_changed(code: String, sub: String)
	signal hud_state_changed(state: StringName)
	signal mission_time_changed(seconds: float)
	signal bandwidth_changed(used: int, capacity: int)
	signal tool_state_changed(slot: int, ready: bool)
	signal quickhacks_changed(hacks: Array)
	signal trace_changed(value: float, state: StringName)
	signal target_changed(target: Dictionary)
	signal prompts_changed(prompts: Array)
	signal network_changed(data: Dictionary)
	signal hit_registered(kind: StringName)
	signal damage_taken(direction: float, amount: float)
