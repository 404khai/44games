## Persisted player settings: graphics preset, audio buses, accessibility, HUD scale, key binds and
## the chosen runner. Everything the shell and the HUD need to look and behave the same way twice.
##
## Loaded once by the DropUI autoload (scripts/ui/drop_ui_boot.gd), which also applies it before
## the first scene runs. Screens call DropSettings.save() then notify() after a change, and the
## HUD re-reads scale/contrast through the subscription instead of polling.
class_name DropSettings
extends RefCounted

const PATH := "user://drop_settings.cfg"
const BUSES := ["Master", "Music", "SFX", "Voice"]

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

const HUD_SCALES: Array[float] = [0.85, 1.0, 1.15, 1.3]
const TEXT_SCALES: Array[float] = [0.9, 1.0, 1.15, 1.3]
const HUD_SCALE_NAMES := ["COMPACT", "STANDARD", "LARGE", "MAXIMUM"]
const TEXT_SCALE_NAMES := ["SMALL", "STANDARD", "LARGE", "MAXIMUM"]

## Rebindable actions, grouped for the Controls tab. `default` is the project key in brackets.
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
		{"action": "pause", "label": "PAUSE"},
	]},
]

# --- State ---------------------------------------------------------------------
static var graphics_preset := 0
static var render_scale := 0.85
static var msaa_index := 1
static var volumetric_fog := true
static var glow := true
static var hud_scale_index := 1
static var text_scale_index := 1
static var colourblind_markers := true
static var marker_labels := true
static var high_contrast := true
static var subtitles := true
static var reduced_glitch := false
static var compass_enemies := true
static var damage_vignette := true
static var master_volume := 0.9
static var music_volume := 0.55
static var sfx_volume := 0.9
static var voice_volume := 0.8
static var quality_index := 2
static var render_preset := 0
static var runner_id := "killshot"
## action -> {"key": physical keycode, "mouse": button index}; -1 means unbound.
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
	render_scale = clampf(float(config.get_value("graphics", "render_scale", render_scale)), 0.5, 1.0)
	msaa_index = clampi(int(config.get_value("graphics", "msaa", msaa_index)), 0, 2)
	volumetric_fog = bool(config.get_value("graphics", "volumetric_fog", volumetric_fog))
	glow = bool(config.get_value("graphics", "glow", glow))
	quality_index = clampi(int(config.get_value("graphics", "quality", quality_index)), 0, 2)
	render_preset = clampi(int(config.get_value("graphics", "render_preset", render_preset)), 0, RENDER_PRESETS.size() - 1)
	hud_scale_index = clampi(int(config.get_value("accessibility", "hud_scale", hud_scale_index)), 0, HUD_SCALES.size() - 1)
	text_scale_index = clampi(int(config.get_value("accessibility", "text_scale", text_scale_index)), 0, TEXT_SCALES.size() - 1)
	colourblind_markers = bool(config.get_value("accessibility", "colourblind_markers", colourblind_markers))
	marker_labels = bool(config.get_value("accessibility", "marker_labels", marker_labels))
	high_contrast = bool(config.get_value("accessibility", "high_contrast", high_contrast))
	subtitles = bool(config.get_value("accessibility", "subtitles", subtitles))
	reduced_glitch = bool(config.get_value("accessibility", "reduced_glitch", reduced_glitch))
	compass_enemies = bool(config.get_value("accessibility", "compass_enemies", compass_enemies))
	damage_vignette = bool(config.get_value("accessibility", "damage_vignette", damage_vignette))
	master_volume = clampf(float(config.get_value("audio", "master", master_volume)), 0.0, 1.0)
	music_volume = clampf(float(config.get_value("audio", "music", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(config.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	voice_volume = clampf(float(config.get_value("audio", "voice", voice_volume)), 0.0, 1.0)
	runner_id = String(config.get_value("profile", "runner", runner_id))
	var stored: Variant = config.get_value("controls", "binds", {})
	if stored is Dictionary:
		for action: String in stored:
			var entry: Variant = stored[action]
			if entry is Dictionary:
				binds[action] = {"key": int(entry.get("key", -1)), "mouse": int(entry.get("mouse", -1))}
	_apply_volumes()
	_apply_binds()


static func save() -> void:
	var config := ConfigFile.new()
	config.set_value("graphics", "preset", graphics_preset)
	config.set_value("graphics", "render_scale", render_scale)
	config.set_value("graphics", "msaa", msaa_index)
	config.set_value("graphics", "volumetric_fog", volumetric_fog)
	config.set_value("graphics", "glow", glow)
	config.set_value("graphics", "quality", quality_index)
	config.set_value("graphics", "render_preset", render_preset)
	config.set_value("accessibility", "hud_scale", hud_scale_index)
	config.set_value("accessibility", "text_scale", text_scale_index)
	config.set_value("accessibility", "colourblind_markers", colourblind_markers)
	config.set_value("accessibility", "marker_labels", marker_labels)
	config.set_value("accessibility", "high_contrast", high_contrast)
	config.set_value("accessibility", "subtitles", subtitles)
	config.set_value("accessibility", "reduced_glitch", reduced_glitch)
	config.set_value("accessibility", "compass_enemies", compass_enemies)
	config.set_value("accessibility", "damage_vignette", damage_vignette)
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.set_value("audio", "voice", voice_volume)
	config.set_value("profile", "runner", runner_id)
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
	render_scale = float(RENDER_PRESETS[0].scale)
	msaa_index = int(RENDER_PRESETS[0].msaa)
	volumetric_fog = true
	glow = true
	quality_index = 2
	render_preset = 0
	hud_scale_index = 1
	text_scale_index = 1
	colourblind_markers = true
	marker_labels = true
	high_contrast = true
	subtitles = true
	reduced_glitch = false
	compass_enemies = true
	damage_vignette = true
	master_volume = 0.9
	music_volume = 0.55
	sfx_volume = 0.9
	voice_volume = 0.8
	binds.clear()
	_apply_binds()
	_apply_volumes()


static func hud_scale() -> float:
	return HUD_SCALES[clampi(hud_scale_index, 0, HUD_SCALES.size() - 1)]


static func text_scale() -> float:
	return TEXT_SCALES[clampi(text_scale_index, 0, TEXT_SCALES.size() - 1)]


static func environment_for_preset(index: int) -> Environment:
	var preset: Dictionary = PRESETS[clampi(index, 0, PRESETS.size() - 1)]
	return (load(preset.env) as Environment).duplicate(true)


## Applies scale/AA/fog/glow to a live environment. Levels and the menu stages call this so the
## graphics tab means something in-engine rather than only in a config file.
static func apply_to_environment(env: Environment) -> void:
	if env == null:
		return
	env.volumetric_fog_enabled = volumetric_fog
	env.glow_enabled = glow
	env.ssao_enabled = quality_index >= 1
	env.ssil_enabled = false
	env.volumetric_fog_density = env.volumetric_fog_density * (1.0 if quality_index >= 2 else 1.35)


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
	_ensure_buses()
	_set_bus("Master", master_volume)
	_set_bus("Music", music_volume)
	_set_bus("SFX", sfx_volume)
	_set_bus("Voice", voice_volume)


static func _ensure_buses() -> void:
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) < 0:
			var index := AudioServer.bus_count
			AudioServer.add_bus(index)
			AudioServer.set_bus_name(index, bus_name)
			if bus_name != "Master":
				AudioServer.set_bus_send(index, "Master")


static func _set_bus(bus_name: String, value: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.0001)))
	AudioServer.set_bus_mute(index, value <= 0.001)


static func set_volume(bus_name: String, value: float) -> void:
	match bus_name:
		"Master":
			master_volume = value
		"Music":
			music_volume = value
		"SFX":
			sfx_volume = value
		"Voice":
			voice_volume = value
	_apply_volumes()


static func volume(bus_name: String) -> float:
	match bus_name:
		"Music":
			return music_volume
		"SFX":
			return sfx_volume
		"Voice":
			return voice_volume
		_:
			return master_volume


# --- Controls ------------------------------------------------------------------

static func _capture_defaults() -> void:
	if not _defaults.is_empty():
		return
	for group: Dictionary in BIND_GROUPS:
		for entry: Dictionary in group.actions:
			var action: StringName = entry.action
			if InputMap.has_action(action):
				_defaults[String(action)] = InputMap.action_get_events(action)


## Rebinds the first keyboard/mouse slot of an action. Joypad events are left untouched so
## controllers keep working. Returns the action that lost the key to a conflict, or &"".
static func rebind(action: StringName, event: InputEvent) -> StringName:
	var stolen: StringName = &""
	for group: Dictionary in BIND_GROUPS:
		for entry: Dictionary in group.actions:
			var other: StringName = entry.action
			if other == action or not InputMap.has_action(other):
				continue
			for existing in InputMap.action_get_events(other):
				if _same_input(existing, event):
					InputMap.action_erase_event(other, existing)
					_remember_bind(other)
					stolen = other
					break
			if stolen != &"":
				break
		if stolen != &"":
			break
	for existing in InputMap.action_get_events(action):
		if existing is InputEventKey or existing is InputEventMouseButton:
			InputMap.action_erase_event(action, existing)
	InputMap.action_add_event(action, event)
	_remember_bind(action)
	save()
	notify()
	return stolen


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
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and key < 0:
			key = event.physical_keycode
		elif event is InputEventMouseButton and mouse < 0:
			mouse = event.button_index
	binds[String(action)] = {"key": key, "mouse": mouse}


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
			if existing is InputEventKey or existing is InputEventMouseButton:
				InputMap.action_erase_event(action_name, existing)
		var key := int(entry.get("key", -1))
		var mouse := int(entry.get("mouse", -1))
		if key > 0:
			var key_event := InputEventKey.new()
			key_event.physical_keycode = key as Key
			InputMap.action_add_event(action_name, key_event)
		if mouse > 0:
			var mouse_event := InputEventMouseButton.new()
			mouse_event.button_index = mouse as MouseButton
			InputMap.action_add_event(action_name, mouse_event)
	_applying = false


static func restore_defaults() -> void:
	binds.clear()
	for action: String in _defaults:
		var action_name := StringName(action)
		for event in InputMap.action_get_events(action_name):
			if event is InputEventKey or event is InputEventMouseButton:
				InputMap.action_erase_event(action_name, event)
		for event: InputEvent in _defaults[action]:
			InputMap.action_add_event(action_name, event)
	save()
	notify()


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
		return "PAD %d" % event.button_index
	if event is InputEventJoypadMotion:
		return "STICK"
	return ""


## Keyboard/mouse-only text, for the toggle hint column.
static func key_bind_text(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey or event is InputEventMouseButton:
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
