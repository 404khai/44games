## Persisted player settings for SECTOR 44: display, the four lighting presets, the six audio buses
## the game actually mixes on, accessibility, HUD scale, key/pad binds and the chosen runner.
##
## Loaded once by the DropUI autoload (scripts/ui/drop_ui_boot.gd), which also applies it before the
## first scene runs. Screens call DropSettings.save() then notify() after a change, and the HUD
## re-reads scale/contrast through the subscription instead of polling.
class_name DropSettings
extends RefCounted

const PATH := "user://drop_settings.cfg"

## The audio buses of audio/default_bus_layout.tres, in mixer order. `bus` is the real AudioServer
## name, which is lowercase; the label is what the settings screen shows. Every slider drives its
## bus directly — there are no shadow buses invented here.
const BUSES: Array[Dictionary] = [
	{"id": "Master", "label": "MASTER", "bus": "Master", "note": "everything below"},
	{"id": "Music", "label": "MUSIC", "bus": "music", "note": "score and stingers"},
	{"id": "SFX", "label": "SFX", "bus": "sfx", "note": "weapons, impacts, movement"},
	{"id": "UI", "label": "UI", "bus": "ui", "note": "shell and HUD feedback"},
	{"id": "Ambience", "label": "AMBIENCE", "bus": "ambience", "note": "marsh, facility, weather"},
	{"id": "Voice", "label": "VOICE", "bus": "voice", "note": "radio and control chatter"},
]

## The four lighting presets of docs/style-guide.md §3.2, in menu order.
const PRESETS: Array[Dictionary] = [
	{
		"id": "exterior_haze", "name": "EXTERIOR HAZE", "code": "P-01",
		"env": "res://environments/env_exterior_haze.tres",
		"scene": "res://environments/preset_exterior_haze.tscn",
		"note": "island daylight - bright cyan fog, one hard sun",
	},
	{
		"id": "drop_storm", "name": "DROP STORM", "code": "P-02",
		"env": "res://environments/env_drop_storm.tres",
		"scene": "res://environments/preset_drop_storm.tscn",
		"note": "airship drop - cold rim light, heavy stream fog",
	},
	{
		"id": "interior_facility", "name": "INTERIOR FACILITY", "code": "P-03",
		"env": "res://environments/env_interior_facility.tres",
		"scene": "res://environments/preset_interior_facility.tscn",
		"note": "dark voids, practical strips, coloured omnis",
	},
	{
		"id": "menu", "name": "MENU STAGE", "code": "P-04",
		"env": "res://environments/env_menu.tres",
		"scene": "res://environments/preset_menu.tscn",
		"note": "runner stage - white key, acid rim, 0.03 fog",
	},
]

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(2560, 1440), Vector2i(3840, 2160),
]
const RESOLUTION_NAMES := ["1280 x 720", "1600 x 900", "1920 x 1080", "2560 x 1440", "3840 x 2160"]
const WINDOW_MODES := ["WINDOWED", "BORDERLESS", "FULLSCREEN"]
## Frames per second, 0 meaning "let the display decide".
const FPS_CAPS: Array[int] = [30, 60, 90, 120, 144, 240, 0]
const FPS_CAP_NAMES := ["30", "60", "90", "120", "144", "240", "UNCAPPED"]
const PARTICLE_LEVELS: Array[float] = [1.0, 0.5, 0.0]
const PARTICLE_LEVEL_NAMES := ["HIGH", "HALF", "OFF"]

## The two shipped render presets. PERFORMANCE is the default because it is what holds 60 fps at
## 1920x1080 on the target machine (Apple M3) - measured at 20.1 ms/frame native, 17.8 ms at 0.85 -
## and NATIVE keeps full resolution and 4x MSAA for anyone who would rather have the sharpness.
const RENDER_PRESETS: Array[Dictionary] = [
	{
		"name": "PERFORMANCE", "note": "0.85 scale + 2x MSAA - holds 60 fps at 1080p",
		"scale": 0.85, "msaa": 1,
	},
	{
		"name": "NATIVE", "note": "native resolution + 4x MSAA - sharpest, ~50 fps at 1080p",
		"scale": 1.0, "msaa": 2,
	},
]

## UI scales. MINIMAL exists because the shipped HUD read too large on a 1080p screen: a player who
## wants the interface out of the way can now take it to three quarters.
const HUD_SCALES: Array[float] = [0.75, 0.85, 1.0, 1.15, 1.3]
const TEXT_SCALES: Array[float] = [0.9, 1.0, 1.15, 1.3]
const HUD_SCALE_NAMES := ["MINIMAL", "COMPACT", "STANDARD", "LARGE", "MAXIMUM"]
## The HUD scale list gained a step at the front; a profile written before that has its index moved
## up one so the player keeps the size they chose.
const SCALE_VERSION := 2
const TEXT_SCALE_NAMES := ["SMALL", "STANDARD", "LARGE", "MAXIMUM"]

## Rebindable actions, grouped for the Controls tab. Each action carries a keyboard/mouse slot and a
## gamepad slot; rebinding replaces the slot of the device the new input came from.
const BIND_GROUPS: Array[Dictionary] = [
	{"name": "LOCOMOTION", "actions": [
		{"action": "move_forward", "label": "FORWARD"},
		{"action": "move_back", "label": "BACK"},
		{"action": "move_left", "label": "LEFT"},
		{"action": "move_right", "label": "RIGHT"},
		{"action": "jump", "label": "JUMP"},
		{"action": "crouch", "label": "CROUCH"},
		{"action": "sprint", "label": "SPRINT"},
		{"action": "walk_toggle", "label": "WALK LOCK"},
	]},
	{"name": "COMBAT", "actions": [
		{"action": "fire", "label": "FIRE"},
		{"action": "aim", "label": "AIM"},
		{"action": "reload", "label": "RELOAD"},
		{"action": "melee", "label": "MELEE"},
		{"action": "weapon_swap", "label": "SWAP WEAPON"},
		{"action": "heal", "label": "USE MEDKIT"},
	]},
	{"name": "SYSTEM", "actions": [
		{"action": "interact", "label": "INTERACT"},
		{"action": "drop_item", "label": "DROP CHARGE"},
		{"action": "pause", "label": "PAUSE"},
		{"action": "facility_map", "label": "FACILITY MAP"},
		{"action": "objective_log", "label": "OBJECTIVE LOG"},
	]},
	# The visor is keyboard-first on 4 / 5 / 6 (docs/vision-modes.md): the HUD prints those keycaps,
	# so the tab has to own the keys a player might want to move off them.
	{"name": "VISOR", "actions": [
		{"action": "vision_thermal", "label": "THERMAL"},
		{"action": "vision_night", "label": "NIGHT VISION"},
		{"action": "scan_pulse", "label": "SCAN PULSE"},
	]},
]

# --- State ---------------------------------------------------------------------
static var graphics_preset := 0

# Display (graphics tab, DISPLAY section).
static var resolution_index := 2
static var window_mode := 0
static var vsync := true
static var fps_cap_index := 5
## The render preset bundles the pair below; setting either by hand afterwards is allowed and simply
## leaves the preset index where it was.
static var render_preset := 0
static var render_scale := 0.85
static var msaa_index := 1
static var quality_index := 2

# Expensive effects.
static var volumetric_fog := true
static var glow := true
static var particle_index := 0
static var motion_blur := false

# Audio, one field per bus in BUSES.
static var master_volume := 0.9
static var music_volume := 0.55
static var sfx_volume := 0.9
static var ui_volume := 0.8
static var ambience_volume := 0.6
static var voice_volume := 0.8

# Accessibility.
static var hud_scale_index := 2
static var text_scale_index := 1
static var colourblind_markers := true
static var marker_labels := true
static var high_contrast := false
static var subtitles := true
static var reduce_motion := false
static var pause_on_focus_loss := true
static var compass_enemies := true
static var damage_vignette := true

# Profile.
static var runner_id := "killshot"
static var first_boot_done := false

## action -> {"key": physical keycode, "mouse": button index, "pad": button index}; -1 is unbound.
static var binds: Dictionary = {}
static var loaded := false

static var _defaults: Dictionary = {}
static var _listeners: Array[Callable] = []
static var _applying := false


static func ensure_loaded() -> void:
	if loaded:
		return
	loaded = true
	_capture_defaults()
	if not FileAccess.file_exists(PATH):
		_apply_volumes()
		return
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		_apply_volumes()
		return
	graphics_preset = clampi(int(config.get_value("graphics", "preset", graphics_preset)), 0, PRESETS.size() - 1)
	resolution_index = clampi(int(config.get_value("display", "resolution", resolution_index)), 0, RESOLUTIONS.size() - 1)
	window_mode = clampi(int(config.get_value("display", "window_mode", window_mode)), 0, WINDOW_MODES.size() - 1)
	vsync = bool(config.get_value("display", "vsync", vsync))
	fps_cap_index = clampi(int(config.get_value("display", "fps_cap", fps_cap_index)), 0, FPS_CAPS.size() - 1)
	render_scale = clampf(float(config.get_value("graphics", "render_scale", render_scale)), 0.5, 1.0)
	msaa_index = clampi(int(config.get_value("graphics", "msaa", msaa_index)), 0, 2)
	quality_index = clampi(int(config.get_value("graphics", "quality", quality_index)), 0, 2)
	render_preset = clampi(int(config.get_value("graphics", "render_preset", render_preset)), 0, RENDER_PRESETS.size() - 1)
	volumetric_fog = bool(config.get_value("graphics", "volumetric_fog", volumetric_fog))
	# `bloom` was this key's first name; reads still accept it so an older profile keeps its setting.
	glow = bool(config.get_value("graphics", "glow", config.get_value("graphics", "bloom", glow)))
	particle_index = clampi(int(config.get_value("graphics", "particles", particle_index)), 0, PARTICLE_LEVELS.size() - 1)
	motion_blur = bool(config.get_value("graphics", "motion_blur", motion_blur))
	hud_scale_index = clampi(int(config.get_value("accessibility", "hud_scale", hud_scale_index)), 0, HUD_SCALES.size() - 1)
	if int(config.get_value("accessibility", "scale_version", 1)) < SCALE_VERSION:
		hud_scale_index = clampi(hud_scale_index + 1, 0, HUD_SCALES.size() - 1)
	text_scale_index = clampi(int(config.get_value("accessibility", "text_scale", text_scale_index)), 0, TEXT_SCALES.size() - 1)
	colourblind_markers = bool(config.get_value("accessibility", "colourblind_markers", colourblind_markers))
	marker_labels = bool(config.get_value("accessibility", "marker_labels", marker_labels))
	high_contrast = bool(config.get_value("accessibility", "high_contrast", high_contrast))
	subtitles = bool(config.get_value("accessibility", "subtitles", subtitles))
	reduce_motion = bool(config.get_value("accessibility", "reduce_motion", reduce_motion))
	pause_on_focus_loss = bool(config.get_value("accessibility", "pause_on_focus_loss", pause_on_focus_loss))
	compass_enemies = bool(config.get_value("accessibility", "compass_enemies", compass_enemies))
	damage_vignette = bool(config.get_value("accessibility", "damage_vignette", damage_vignette))
	master_volume = clampf(float(config.get_value("audio", "master", master_volume)), 0.0, 1.0)
	music_volume = clampf(float(config.get_value("audio", "music", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(config.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	ui_volume = clampf(float(config.get_value("audio", "ui", ui_volume)), 0.0, 1.0)
	ambience_volume = clampf(float(config.get_value("audio", "ambience", ambience_volume)), 0.0, 1.0)
	voice_volume = clampf(float(config.get_value("audio", "voice", voice_volume)), 0.0, 1.0)
	runner_id = String(config.get_value("profile", "runner", runner_id))
	first_boot_done = bool(config.get_value("profile", "first_boot_done", first_boot_done))
	var stored: Variant = config.get_value("controls", "binds", {})
	if stored is Dictionary:
		for action: String in stored:
			var entry: Variant = stored[action]
			if entry is Dictionary:
				binds[action] = {
					"key": int(entry.get("key", -1)),
					"mouse": int(entry.get("mouse", -1)),
					"pad": int(entry.get("pad", -1)),
				}
	_apply_volumes()
	_apply_binds()


static func save() -> void:
	var config := ConfigFile.new()
	config.set_value("graphics", "preset", graphics_preset)
	config.set_value("graphics", "render_scale", render_scale)
	config.set_value("graphics", "msaa", msaa_index)
	config.set_value("graphics", "quality", quality_index)
	config.set_value("graphics", "render_preset", render_preset)
	config.set_value("graphics", "volumetric_fog", volumetric_fog)
	config.set_value("graphics", "glow", glow)
	config.set_value("graphics", "particles", particle_index)
	config.set_value("graphics", "motion_blur", motion_blur)
	config.set_value("display", "resolution", resolution_index)
	config.set_value("display", "window_mode", window_mode)
	config.set_value("display", "vsync", vsync)
	config.set_value("display", "fps_cap", fps_cap_index)
	config.set_value("accessibility", "hud_scale", hud_scale_index)
	config.set_value("accessibility", "scale_version", SCALE_VERSION)
	config.set_value("accessibility", "text_scale", text_scale_index)
	config.set_value("accessibility", "colourblind_markers", colourblind_markers)
	config.set_value("accessibility", "marker_labels", marker_labels)
	config.set_value("accessibility", "high_contrast", high_contrast)
	config.set_value("accessibility", "subtitles", subtitles)
	config.set_value("accessibility", "reduce_motion", reduce_motion)
	config.set_value("accessibility", "pause_on_focus_loss", pause_on_focus_loss)
	config.set_value("accessibility", "compass_enemies", compass_enemies)
	config.set_value("accessibility", "damage_vignette", damage_vignette)
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.set_value("audio", "ui", ui_volume)
	config.set_value("audio", "ambience", ambience_volume)
	config.set_value("audio", "voice", voice_volume)
	config.set_value("profile", "runner", runner_id)
	config.set_value("profile", "first_boot_done", first_boot_done)
	config.set_value("controls", "binds", binds)
	config.save(PATH)


static func save_and_notify() -> void:
	save()
	_apply_volumes()
	notify()


## Publishes a change to every subscribed HUD/screen. Screens call this after mutating a field.
static func notify() -> void:
	for listener in _listeners.duplicate():
		if listener.is_valid():
			listener.call()
		else:
			_listeners.erase(listener)


static func subscribe(listener: Callable) -> void:
	if not _listeners.has(listener):
		_listeners.append(listener)


static func unsubscribe(listener: Callable) -> void:
	_listeners.erase(listener)


static func reset() -> void:
	graphics_preset = 0
	resolution_index = 2
	window_mode = 0
	vsync = true
	fps_cap_index = 5
	render_scale = float(RENDER_PRESETS[0].scale)
	msaa_index = int(RENDER_PRESETS[0].msaa)
	render_preset = 0
	quality_index = 2
	volumetric_fog = true
	glow = true
	particle_index = 0
	motion_blur = false
	hud_scale_index = 2
	text_scale_index = 1
	colourblind_markers = true
	marker_labels = true
	high_contrast = false
	subtitles = true
	reduce_motion = false
	pause_on_focus_loss = true
	compass_enemies = true
	damage_vignette = true
	master_volume = 0.9
	music_volume = 0.55
	sfx_volume = 0.9
	ui_volume = 0.8
	ambience_volume = 0.6
	voice_volume = 0.8
	_restore_default_binds()
	_apply_volumes()
	apply_graphics()
	notify()


static func hud_scale() -> float:
	return HUD_SCALES[clampi(hud_scale_index, 0, HUD_SCALES.size() - 1)]


static func text_scale() -> float:
	return TEXT_SCALES[clampi(text_scale_index, 0, TEXT_SCALES.size() - 1)]


static func particle_scale() -> float:
	return PARTICLE_LEVELS[clampi(particle_index, 0, PARTICLE_LEVELS.size() - 1)]


static func resolution() -> Vector2i:
	return RESOLUTIONS[clampi(resolution_index, 0, RESOLUTIONS.size() - 1)]


static func fps_cap() -> int:
	return FPS_CAPS[clampi(fps_cap_index, 0, FPS_CAPS.size() - 1)]


static func environment_for_preset(index: int) -> Environment:
	var preset: Dictionary = PRESETS[clampi(index, 0, PRESETS.size() - 1)]
	return (load(preset.env) as Environment).duplicate(true)


## Applies fog/glow/quality to a live environment. Levels and the menu stages call this so the graphics
## tab means something in-engine rather than only in a config file. Idempotent: the fog density is
## measured from the preset it started with, so applying twice does not thin it twice.
static func apply_to_environment(env: Environment) -> void:
	if env == null:
		return
	# The authored density is remembered once: this runs again every time a screen or a level applies
	# its settings, and multiplying the live value in place made the fog thicken with each visit.
	if not env.has_meta(&"drop_base_fog"):
		env.set_meta(&"drop_base_fog", env.volumetric_fog_density)
	env.volumetric_fog_enabled = volumetric_fog
	env.glow_enabled = glow
	env.ssao_enabled = quality_index >= 1
	env.ssil_enabled = false
	env.volumetric_fog_density = float(env.get_meta(&"drop_base_fog")) * (1.0 if quality_index >= 2 else 1.35)


# --- Display -------------------------------------------------------------------

## Pushes the display section at the running window: mode, size, vsync, frame cap, resolution scale,
## MSAA and the world-effects toggles. Safe to call on a headless server, where the window calls are
## skipped and only the engine-level values are set.
static func apply_display() -> void:
	var headless := DisplayServer.get_name() == "headless"
	if not headless:
		match window_mode:
			1:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			2:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			_:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				var size := resolution()
				DisplayServer.window_set_size(size)
				var screen := DisplayServer.screen_get_size()
				var usable := DisplayServer.screen_get_usable_rect()
				DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)
				if screen.x <= 0:
					DisplayServer.window_set_size(size)
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = fps_cap()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		var root := tree.root
		root.scaling_3d_scale = render_scale * resolution_fit()
		root.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(msaa_index, 0, 2)]
	apply_particle_budget(tree)


## How far the render preset's scale has to come down for the window the game actually has. The
## resolution setting is the rendering budget, not only the windowed size: a borderless fullscreen
## window takes the panel's resolution, so on a 3024x1898 MacBook the 3D pass otherwise shades 2.8x
## the pixels of 1080p and the PERFORMANCE preset stops being the preset that holds 60 fps. Returns
## 1.0 whenever the window is at or under the chosen resolution.
static func resolution_fit() -> float:
	# A fullscreen window takes its size from the display, and the window may not have resized yet on
	# the frame the mode is set, so fullscreen measures the screen instead.
	var win := DisplayServer.screen_get_size() if window_mode != 0 else DisplayServer.window_get_size()
	var budget := resolution()
	if win.x <= 0 or win.y <= 0:
		return 1.0
	var ratio := float(budget.x * budget.y) / float(win.x * win.y)
	return clampf(sqrt(ratio), 0.4, 1.0)


## Applies the effects section to every particle system in the tree and publishes the motion-blur
## switch to the post chain. Called on boot and on every change to the effects section.
static func apply_particle_budget(tree: SceneTree = null) -> void:
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var ratio := particle_scale()
	for node in tree.root.find_children("*", "GPUParticles3D", true, false):
		(node as GPUParticles3D).amount_ratio = ratio
	if tree.root.has_method(&"refresh_motion_blur"):
		tree.root.call(&"refresh_motion_blur")


# --- Audio ---------------------------------------------------------------------

## Pushes the render preset onto the live viewport. Called at boot so a saved choice (or the shipped
## default) is in force before the first frame of the first level, not only after visiting settings.
static func apply_graphics() -> void:
	var viewport := (Engine.get_main_loop() as SceneTree).root
	if viewport == null:
		return
	viewport.scaling_3d_scale = render_scale
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(msaa_index, 0, 2)]


## Selects one of RENDER_PRESETS and applies its scale and MSAA together, so the pair cannot drift.
static func set_render_preset(index: int) -> void:
	render_preset = clampi(index, 0, RENDER_PRESETS.size() - 1)
	render_scale = float(RENDER_PRESETS[render_preset].scale)
	msaa_index = int(RENDER_PRESETS[render_preset].msaa)
	apply_graphics()


static func _apply_volumes() -> void:
	for entry: Dictionary in BUSES:
		_set_bus(String(entry.bus), volume(String(entry.id)))


static func _set_bus(bus_name: String, value: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.0001)))
	AudioServer.set_bus_mute(index, value <= 0.001)
	# The audio manager works every duck from its own base level, so a slider move has to reach it or
	# the next duck would restore the level the game booted with.
	var audio := _audio_manager()
	if audio and audio.has_method(&"set_base_volume"):
		audio.call(&"set_base_volume", bus_name, value)


static func _audio_manager() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null(^"Audio")


static func set_volume(bus_id: String, value: float) -> void:
	match bus_id:
		"Master":
			master_volume = value
		"Music":
			music_volume = value
		"SFX":
			sfx_volume = value
		"UI":
			ui_volume = value
		"Ambience":
			ambience_volume = value
		"Voice":
			voice_volume = value
	_apply_volumes()


static func volume(bus_id: String) -> float:
	match bus_id:
		"Music":
			return music_volume
		"SFX":
			return sfx_volume
		"UI":
			return ui_volume
		"Ambience":
			return ambience_volume
		"Voice":
			return voice_volume
		_:
			return master_volume


## The real AudioServer bus name for a mixing id, e.g. "UI" -> "ui".
static func bus_name(bus_id: String) -> String:
	for entry: Dictionary in BUSES:
		if String(entry.id) == bus_id:
			return String(entry.bus)
	return "Master"


## Renderer-side dB of a bus, so the settings screen can show what the mixer is really at rather
## than repeating the slider value back.
static func bus_db(bus_id: String) -> float:
	var index := AudioServer.get_bus_index(bus_name(bus_id))
	if index < 0:
		return -80.0
	return AudioServer.get_bus_volume_db(index)


## Band-limited reference tone for the loudness check. Built in memory so the test needs no asset,
## and played by the caller on whichever bus it is checking.
static func test_tone(frequency := 440.0, seconds := 0.4, sample_rate := 22050) -> AudioStreamWAV:
	var frames := int(seconds * sample_rate)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var fade := int(sample_rate * 0.02)
	for i in frames:
		var t := float(i) / float(sample_rate)
		var envelope := 1.0
		if i < fade:
			envelope = float(i) / float(fade)
		elif i > frames - fade:
			envelope = float(frames - i) / float(fade)
		var sample := sin(TAU * frequency * t) * 0.55 + sin(TAU * frequency * 2.0 * t) * 0.12
		var value := int(clampf(sample * envelope, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream


# --- Controls ------------------------------------------------------------------

static func _capture_defaults() -> void:
	if not _defaults.is_empty():
		return
	for group: Dictionary in BIND_GROUPS:
		for entry: Dictionary in group.actions:
			var action: StringName = entry.action
			if InputMap.has_action(action):
				_defaults[String(action)] = InputMap.action_get_events(action)


## Rebinds one device slot of an action: keyboard/mouse inputs replace the keyboard and mouse events,
## joypad inputs replace the joypad events, so a bind set never loses either device. Returns the
## action that lost the input to a conflict, or &"".
static func rebind(action: StringName, event: InputEvent) -> StringName:
	var pad := event is InputEventJoypadButton
	var stolen: StringName = &""
	for group: Dictionary in BIND_GROUPS:
		if stolen != &"":
			break
		for entry: Dictionary in group.actions:
			var other: StringName = entry.action
			if other == action or not InputMap.has_action(other):
				continue
			for existing in InputMap.action_get_events(other):
				if (existing is InputEventJoypadButton) != pad:
					continue
				if _same_input(existing, event):
					InputMap.action_erase_event(other, existing)
					_remember_bind(other)
					stolen = other
					break
			if stolen != &"":
				break
	for existing in InputMap.action_get_events(action):
		if (existing is InputEventJoypadButton) == pad and _is_bindable(existing):
			InputMap.action_erase_event(action, existing)
	InputMap.action_add_event(action, event)
	_remember_bind(action)
	save()
	notify()
	return stolen


static func _is_bindable(event: InputEvent) -> bool:
	return event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton


static func _same_input(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return a.physical_keycode == b.physical_keycode
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return a.button_index == b.button_index
	if a is InputEventJoypadButton and b is InputEventJoypadButton:
		return a.button_index == b.button_index
	return false


static func _remember_bind(action: StringName) -> void:
	var key := -1
	var mouse := -1
	var pad := -1
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and key < 0:
			key = event.physical_keycode
		elif event is InputEventMouseButton and mouse < 0:
			mouse = event.button_index
		elif event is InputEventJoypadButton and pad < 0:
			pad = event.button_index
	binds[String(action)] = {"key": key, "mouse": mouse, "pad": pad}


static func _apply_binds() -> void:
	if _applying:
		return
	_applying = true
	for action: String in binds:
		var entry: Dictionary = binds[action]
		var action_name := StringName(action)
		if not InputMap.has_action(action_name):
			continue
		for existing in InputMap.action_get_events(action_name):
			if _is_bindable(existing):
				InputMap.action_erase_event(action_name, existing)
		var key := int(entry.get("key", -1))
		var mouse := int(entry.get("mouse", -1))
		var pad := int(entry.get("pad", -1))
		if key > 0:
			var key_event := InputEventKey.new()
			key_event.physical_keycode = key as Key
			InputMap.action_add_event(action_name, key_event)
		if mouse > 0:
			var mouse_event := InputEventMouseButton.new()
			mouse_event.button_index = mouse as MouseButton
			InputMap.action_add_event(action_name, mouse_event)
		if pad > 0:
			var pad_event := InputEventJoypadButton.new()
			pad_event.button_index = pad as JoyButton
			InputMap.action_add_event(action_name, pad_event)
	_applying = false


static func restore_defaults() -> void:
	_restore_default_binds()
	save()
	notify()


## Puts the shipped bindings back on every action in the table. Shared by RESTORE DEFAULT BINDS and
## by RESET DEFAULTS, so a full reset cannot leave a custom key live in the session.
static func _restore_default_binds() -> void:
	binds.clear()
	for action: String in _defaults:
		var action_name := StringName(action)
		for event in InputMap.action_get_events(action_name):
			if _is_bindable(event):
				InputMap.action_erase_event(action_name, event)
		for event: InputEvent in _defaults[action]:
			InputMap.action_add_event(action_name, event)


static func bind_text(action: StringName) -> String:
	var parts := PackedStringArray()
	for event in InputMap.action_get_events(action):
		var text := event_text(event)
		if text != "":
			parts.append(text)
	return " / ".join(parts)


static func event_text(event: InputEvent) -> String:
	if event is InputEventKey:
		if event.physical_keycode == 0:
			return ""
		return OS.get_keycode_string(event.physical_keycode).to_upper()
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				return "LMB"
			MOUSE_BUTTON_RIGHT:
				return "RMB"
			MOUSE_BUTTON_MIDDLE:
				return "MMB"
			MOUSE_BUTTON_WHEEL_UP:
				return "WHEEL UP"
			MOUSE_BUTTON_WHEEL_DOWN:
				return "WHEEL DN"
			_:
				return "MB%d" % event.button_index
	if event is InputEventJoypadButton:
		return pad_button_name(event.button_index)
	if event is InputEventJoypadMotion:
		return "STICK"
	return ""


## Controller glyph names as the game prints them, so the help screen and the bind list agree.
static func pad_button_name(index: int) -> String:
	match index:
		JOY_BUTTON_A:
			return "PAD A"
		JOY_BUTTON_B:
			return "PAD B"
		JOY_BUTTON_X:
			return "PAD X"
		JOY_BUTTON_Y:
			return "PAD Y"
		JOY_BUTTON_BACK:
			return "PAD VIEW"
		JOY_BUTTON_GUIDE:
			return "PAD GUIDE"
		JOY_BUTTON_START:
			return "PAD START"
		JOY_BUTTON_LEFT_STICK:
			return "PAD L3"
		JOY_BUTTON_RIGHT_STICK:
			return "PAD R3"
		JOY_BUTTON_LEFT_SHOULDER:
			return "PAD LB"
		JOY_BUTTON_RIGHT_SHOULDER:
			return "PAD RB"
		JOY_BUTTON_DPAD_UP:
			return "PAD UP"
		JOY_BUTTON_DPAD_DOWN:
			return "PAD DOWN"
		JOY_BUTTON_DPAD_LEFT:
			return "PAD LEFT"
		JOY_BUTTON_DPAD_RIGHT:
			return "PAD RIGHT"
		_:
			return "PAD %d" % index


## Keyboard/mouse-only text, for the toggle hint column.
static func key_bind_text(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey or event is InputEventMouseButton:
			return event_text(event)
	return "--"


static func pad_bind_text(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			return event_text(event)
	return "--"


static func has_conflict(action: StringName) -> bool:
	var mine := key_bind_text(action)
	if mine == "--":
		return false
	for group: Dictionary in BIND_GROUPS:
		for entry: Dictionary in group.actions:
			var other: StringName = entry.action
			if other != action and key_bind_text(other) == mine:
				return true
	return false


static func has_pad_conflict(action: StringName) -> bool:
	var mine := pad_bind_text(action)
	if mine == "--":
		return false
	for group: Dictionary in BIND_GROUPS:
		for entry: Dictionary in group.actions:
			var other: StringName = entry.action
			if other != action and pad_bind_text(other) == mine:
				return true
	return false
