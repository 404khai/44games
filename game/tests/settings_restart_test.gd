## Process-level restart proof for the settings profile. Run it twice: `phase=write` sets a distinctive
## value in every section and quits; `phase=read` boots a fresh engine process, loads the profile from
## disk and fails if any of it is missing. This is the only check that proves persistence across a real
## restart rather than a reload of the loader's own statics.
##
##   godot --headless --path game res://tests/settings_restart_test.tscn -- phase=write
##   godot --headless --path game res://tests/settings_restart_test.tscn -- phase=read
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")

## Every value the write phase sets, in the order the read phase reports it.
const EXPECTED := {
	"graphics_preset": 2,
	"resolution_index": 3,
	"window_mode": 2,
	"vsync": false,
	"fps_cap_index": 4,
	"render_scale": 0.6,
	"msaa_index": 0,
	"quality_index": 1,
	"volumetric_fog": false,
	"bloom": false,
	"particle_index": 2,
	"motion_blur": true,
	"hud_scale_index": 3,
	"text_scale_index": 2,
	"colourblind_markers": false,
	"subtitles": false,
	"reduce_motion": true,
	"pause_on_focus_loss": false,
	"master_volume": 0.05,
	"music_volume": 0.15,
	"sfx_volume": 0.25,
	"ui_volume": 0.35,
	"ambience_volume": 0.45,
	"voice_volume": 0.65,
	"runner_id": "sentinel",
	"first_boot_done": true,
}

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	var phase := "write"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("phase="):
			phase = arg.substr(6)
	if phase == "read":
		_read()
	else:
		_write()
	_report()
	OS.remove_logger(capture)
	get_tree().quit(1 if not failures.is_empty() or not capture.errors.is_empty() else 0)


func _write() -> void:
	DropSettings.ensure_loaded()
	DropSettings.reset()
	DropSettings.graphics_preset = 2
	DropSettings.resolution_index = 3
	DropSettings.window_mode = 2
	DropSettings.vsync = false
	DropSettings.fps_cap_index = 4
	DropSettings.render_scale = 0.6
	DropSettings.msaa_index = 0
	DropSettings.quality_index = 1
	DropSettings.volumetric_fog = false
	DropSettings.bloom = false
	DropSettings.particle_index = 2
	DropSettings.motion_blur = true
	DropSettings.hud_scale_index = 3
	DropSettings.text_scale_index = 2
	DropSettings.colourblind_markers = false
	DropSettings.subtitles = false
	DropSettings.reduce_motion = true
	DropSettings.pause_on_focus_loss = false
	DropSettings.master_volume = 0.05
	DropSettings.music_volume = 0.15
	DropSettings.sfx_volume = 0.25
	DropSettings.ui_volume = 0.35
	DropSettings.ambience_volume = 0.45
	DropSettings.voice_volume = 0.65
	DropSettings.runner_id = "sentinel"
	DropSettings.first_boot_done = true
	var key := InputEventKey.new()
	key.physical_keycode = KEY_J
	DropSettings.rebind(&"reload", key)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_X
	DropSettings.rebind(&"heal", pad)
	DropSettings.save()
	_check(FileAccess.file_exists(DropSettings.PATH), "profile written to %s" % DropSettings.PATH)
	print("  wrote %d keys" % EXPECTED.size())


func _read() -> void:
	# A fresh process: the DropUI autoload loads the profile from disk before any scene runs.
	_check(DropSettings.loaded, "the autoload loads the profile before the first scene")
	DropSettings.ensure_loaded()
	for key: String in EXPECTED:
		var expected: Variant = EXPECTED[key]
		var actual: Variant = _value(key)
		if expected is float:
			_check(absf(float(actual) - float(expected)) < 0.001, "%s restarts at %s (got %s)" % [key, expected, actual])
		else:
			_check(actual == expected, "%s restarts at %s (got %s)" % [key, expected, actual])
	_check(DropSettings.key_bind_text(&"reload") == "J", "a rebound key survives the restart (%s)" % DropSettings.key_bind_text(&"reload"))
	_check(DropSettings.pad_bind_text(&"heal") == "PAD X", "a rebound pad button survives the restart (%s)" % DropSettings.pad_bind_text(&"heal"))
	# Leave the machine on the shipped defaults so the next suite run starts clean.
	DropSettings.reset()
	DropSettings.runner_id = "killshot"
	DropSettings.first_boot_done = true
	DropSettings.save()


## Static classes have no reflection over their own statics, so the reader is explicit. Adding a
## setting to EXPECTED without adding it here fails loudly on the first read.
func _value(key: String) -> Variant:
	match key:
		"graphics_preset": return DropSettings.graphics_preset
		"resolution_index": return DropSettings.resolution_index
		"window_mode": return DropSettings.window_mode
		"vsync": return DropSettings.vsync
		"fps_cap_index": return DropSettings.fps_cap_index
		"render_scale": return DropSettings.render_scale
		"msaa_index": return DropSettings.msaa_index
		"quality_index": return DropSettings.quality_index
		"volumetric_fog": return DropSettings.volumetric_fog
		"bloom": return DropSettings.bloom
		"particle_index": return DropSettings.particle_index
		"motion_blur": return DropSettings.motion_blur
		"hud_scale_index": return DropSettings.hud_scale_index
		"text_scale_index": return DropSettings.text_scale_index
		"colourblind_markers": return DropSettings.colourblind_markers
		"subtitles": return DropSettings.subtitles
		"reduce_motion": return DropSettings.reduce_motion
		"pause_on_focus_loss": return DropSettings.pause_on_focus_loss
		"master_volume": return DropSettings.master_volume
		"music_volume": return DropSettings.music_volume
		"sfx_volume": return DropSettings.sfx_volume
		"ui_volume": return DropSettings.ui_volume
		"ambience_volume": return DropSettings.ambience_volume
		"voice_volume": return DropSettings.voice_volume
		"runner_id": return DropSettings.runner_id
		"first_boot_done": return DropSettings.first_boot_done
		_:
			push_error("settings_restart_test: no reader for %s" % key)
			return null


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("  FAIL  " + label)
	else:
		print("  pass  " + label)


func _report() -> void:
	print("")
	print("checks: %d  failures: %d  errors: %d" % [checks, failures.size(), capture.errors.size()])
	for e in capture.errors:
		print("  ERROR   " + e)
	print("SETTINGS RESTART TESTS %s" % ("PASSED" if failures.is_empty() and capture.errors.is_empty() else "FAILED"))
