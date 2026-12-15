## Settings, shared by the settings screen and the pause overlay: the four lighting presets, the
## display section (mode, resolution, vsync, frame cap), the expensive-effect toggles, the six mixing
## buses the game really plays on, controls with live rebinding and conflict detection, and the
## accessibility set. A live runner preview on the right shows the chosen preset as you choose it.
class_name SettingsPanel
extends PanelContainer

signal back_requested
signal saved

const TABS := ["GRAPHICS", "AUDIO", "CONTROLS", "ACCESSIBILITY"]

var _tab_index := 0
var _tab_buttons: Array[Button] = []
var _content: VBoxContainer
var _scroll: ScrollContainer
var _stage: CharacterStage
var _preset_note: Label
var _status: Label
var _stage_name: Label
var _listening: StringName = &""
var _listening_pad := false
var _listening_row: Button
var _listening_row_origin := ""
var _preview_markers: Control
var _tone: AudioStreamPlayer


func _init() -> void:
	add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.94), DropUi.LINE_BRIGHT, 1, 22, Vector4(26, 20, 26, 20)))
	_build()


func _build() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	add_child(column)

	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 16)
	column.add_child(head)
	var title := VBoxContainer.new()
	title.add_theme_constant_override(&"separation", -4)
	head.add_child(title)
	title.add_child(DropUi.mono_bold("SYSTEM SETTINGS  //  SECTOR 44 SHELL", 12, DropUi.STEEL))
	title.add_child(DropUi.display("SETTINGS", 54, DropUi.BONE))

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override(&"separation", 6)
	head.add_child(tab_row)
	for i in TABS.size():
		var tab := Button.new()
		tab.text = "%s  %s" % [DropUi.index_string(i + 1), TABS[i]]
		tab.toggle_mode = true
		tab.add_theme_font_size_override(&"font_size", 20)
		tab.custom_minimum_size = Vector2(190, 44)
		tab.pressed.connect(_show_tab.bind(i))
		tab_row.add_child(tab)
		_tab_buttons.append(tab)

	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 20)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override(&"separation", 8)
	body.add_child(left)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	left.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override(&"separation", 10)
	_scroll.add_child(_content)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 470
	right.add_theme_constant_override(&"separation", 6)
	body.add_child(right)
	right.add_child(DropUi.mono_bold("LIVE PREVIEW", 11, DropUi.STEEL))
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(0, 470)
	frame.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.VOID, 0.65), DropUi.LINE, 1, 20))
	right.add_child(frame)
	_stage = CharacterStage.new()
	_stage.preview_width = 900
	_stage.preview_height = 900
	_stage.spin_speed = 0.28
	_stage.camera_distance = 3.2
	_stage.camera_height = 1.1
	frame.add_child(_stage)
	_stage_name = DropUi.mono("RUNNER  //  KILLSHOT", 11, DropUi.STEEL)
	right.add_child(_stage_name)
	_preset_note = DropUi.mono("", 12, DropUi.BONE)
	_preset_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preset_note.custom_minimum_size.x = 440
	right.add_child(_preset_note)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 10)
	column.add_child(footer)
	_status = DropUi.mono("CHANGES SAVE TO user://drop_settings.cfg", 11, DropUi.STEEL)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_status)
	var reset := Button.new()
	reset.text = "RESET DEFAULTS"
	reset.add_theme_font_size_override(&"font_size", 20)
	reset.custom_minimum_size = Vector2(240, 48)
	reset.pressed.connect(_reset)
	footer.add_child(reset)
	var save := Button.new()
	save.text = "SAVE & APPLY"
	save.add_theme_font_size_override(&"font_size", 20)
	save.custom_minimum_size = Vector2(260, 48)
	save.pressed.connect(_save)
	footer.add_child(save)
	var back := Button.new()
	back.text = "◀  BACK"
	back.name = "Back"
	back.add_theme_font_size_override(&"font_size", 20)
	back.custom_minimum_size = Vector2(180, 48)
	back.pressed.connect(func() -> void: back_requested.emit())
	footer.add_child(back)

	_tone = AudioStreamPlayer.new()
	_tone.bus = "ui"
	_tone.name = "TestTone"
	add_child(_tone)

	_refresh_preview()
	_show_tab(0)


# --- Tabs ----------------------------------------------------------------------

func _show_tab(index: int) -> void:
	_tab_index = index
	for i in _tab_buttons.size():
		_tab_buttons[i].button_pressed = i == index
	# The tab row is the only place focus can live across a rebuild (the content is freed and rebuilt),
	# so it follows the selected tab instead of staying on whichever tab was focused before.
	if is_inside_tree():
		_tab_buttons[index].grab_focus.call_deferred()
	for child in _content.get_children():
		child.queue_free()
	match index:
		0:
			_build_graphics()
		1:
			_build_audio()
		2:
			_build_controls()
		3:
			_build_accessibility()


func current_tab() -> int:
	return _tab_index


## Test hook: the widgets currently built for the open tab.
func rows() -> Array:
	return _content.get_children()


# --- Graphics ------------------------------------------------------------------

func _build_graphics() -> void:
	_section("LIGHTING PRESET", "matches environments/preset_*.tscn")
	for i in DropSettings.PRESETS.size():
		var preset: Dictionary = DropSettings.PRESETS[i]
		var row := _choice_row("%s  //  %s" % [preset.code, preset.name], String(preset.note),
			DropSettings.graphics_preset == i, _set_preset.bind(i))
		row.name = "Preset_%s" % preset.id
		_content.add_child(row)

	_section("DISPLAY", "the window the shell runs in")
	_content.add_child(DropUi.option_row("WINDOW MODE", DropSettings.WINDOW_MODES, DropSettings.window_mode,
		func(index: int) -> void:
			DropSettings.window_mode = index
			_apply_and_save(), 220.0, 150.0))
	var resolution_row := DropUi.option_row("RESOLUTION", DropSettings.RESOLUTION_NAMES, DropSettings.resolution_index,
		func(index: int) -> void:
			DropSettings.resolution_index = index
			_apply_and_save(), 220.0, 132.0)
	resolution_row.name = "Resolution"
	_content.add_child(resolution_row)
	_content.add_child(DropUi.toggle_row("VERTICAL SYNC", DropSettings.vsync, func(value: bool) -> void:
		DropSettings.vsync = value
		_apply_and_save(), 220.0))
	_content.add_child(DropUi.option_row("FPS CAP", DropSettings.FPS_CAP_NAMES, DropSettings.fps_cap_index,
		func(index: int) -> void:
			DropSettings.fps_cap_index = index
			_apply_and_save(), 220.0, 92.0))

	_section("RENDERING", "what the frame costs")
	_section("RENDERING", "performance holds 60 fps at 1080p, native keeps the sharpness")
	var preset_names: Array = []
	for preset: Dictionary in DropSettings.RENDER_PRESETS:
		preset_names.append(preset.name)
	var preset_row := DropUi.option_row("PRESET", preset_names, DropSettings.render_preset,
		_set_render_preset, 220.0, 150.0)
	preset_row.name = "RenderPreset"
	_content.add_child(preset_row)
	_content.add_child(_slider_row("RENDER SCALE", DropSettings.render_scale, 0.5, 1.0, 0.05, "%", _set_render_scale))
	_content.add_child(DropUi.option_row("MSAA", ["OFF", "2x", "4x"], DropSettings.msaa_index, _set_msaa, 220.0, 92.0))
	_content.add_child(DropUi.option_row("QUALITY", ["LOW", "MEDIUM", "HIGH"], DropSettings.quality_index, _set_quality, 220.0, 104.0))

	_section("EXPENSIVE EFFECTS", "turn off to hold frame rate on a small machine")
	_content.add_child(DropUi.toggle_row("VOLUMETRIC FOG", DropSettings.volumetric_fog, _set_fog, 220.0))
	_content.add_child(DropUi.toggle_row("BLOOM / GLOW", DropSettings.glow, _set_bloom, 220.0))
	_content.add_child(DropUi.option_row("PARTICLES", DropSettings.PARTICLE_LEVEL_NAMES, DropSettings.particle_index, _set_particles, 220.0, 92.0))
	_content.add_child(DropUi.toggle_row("MOTION BLUR", DropSettings.motion_blur, _set_motion_blur, 220.0))


func _apply_and_save() -> void:
	DropSettings.apply_display()
	DropSettings.save()
	DropSettings.notify()
	_status.text = "APPLIED  //  %s  %s" % [DropSettings.WINDOW_MODES[DropSettings.window_mode],
		DropSettings.RESOLUTION_NAMES[DropSettings.resolution_index]]


func _set_preset(index: int) -> void:
	DropSettings.graphics_preset = index
	_stage.set_preset(index)
	_refresh_preview()
	_apply_and_save()
	_show_tab(0)


func _set_render_preset(index: int) -> void:
	DropSettings.set_render_preset(index)
	_apply_and_save()
	_show_tab(0)


func _set_render_scale(value: float) -> void:
	DropSettings.render_scale = value
	_apply_and_save()


func _set_msaa(index: int) -> void:
	DropSettings.msaa_index = index
	_apply_and_save()


func _set_quality(index: int) -> void:
	DropSettings.quality_index = index
	_stage.set_preset(DropSettings.graphics_preset)
	_apply_and_save()


func _set_fog(value: bool) -> void:
	DropSettings.volumetric_fog = value
	_stage.set_preset(DropSettings.graphics_preset)
	_apply_and_save()


func _set_bloom(value: bool) -> void:
	DropSettings.glow = value
	_stage.set_preset(DropSettings.graphics_preset)
	_apply_and_save()


func _set_particles(index: int) -> void:
	DropSettings.particle_index = index
	DropSettings.apply_particle_budget(get_tree())
	_apply_and_save()


func _set_motion_blur(value: bool) -> void:
	DropSettings.motion_blur = value
	DropSettings.apply_particle_budget(get_tree())
	_apply_and_save()


# --- Audio ---------------------------------------------------------------------

func _build_audio() -> void:
	_section("VOLUME BUSES", "every slider drives its own mixing bus in audio/default_bus_layout.tres")
	for entry: Dictionary in DropSettings.BUSES:
		var id := String(entry.id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		var stepper := _slider_row(String(entry.label), DropSettings.volume(id), 0.0, 1.0, 0.05, "%",
			func(value: float) -> void: DropSettings.set_volume(id, value))
		stepper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(stepper)
		var note := DropUi.mono(String(entry.note), 11, DropUi.STEEL)
		note.custom_minimum_size.x = 230.0
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(note)
		var test := Button.new()
		test.text = "▶ TEST"
		test.name = "Test_%s" % id
		test.add_theme_font_size_override(&"font_size", 14)
		test.custom_minimum_size = Vector2(104, 40)
		test.pressed.connect(_play_test.bind(id))
		row.add_child(test)
		_content.add_child(row)

	_section("LIVENESS CHECK", "one tone per bus, so a level can be set by ear")
	var check := Button.new()
	check.text = "RUN ALL SIX TONES"
	check.name = "TestAll"
	check.add_theme_font_size_override(&"font_size", 18)
	check.custom_minimum_size = Vector2(320, 44)
	check.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	check.pressed.connect(_test_all)
	_content.add_child(check)
	_content.add_child(DropUi.mono("bus levels are read back from the mixer, not repeated from the slider.", 11, DropUi.STEEL))


func _play_test(bus_id: String) -> void:
	var index := 0
	for i in DropSettings.BUSES.size():
		if String(DropSettings.BUSES[i].id) == bus_id:
			index = i
	_tone.bus = DropSettings.bus_name(bus_id)
	_tone.stream = DropSettings.test_tone(392.0 + float(index) * 66.0, 0.35)
	_tone.play()
	_status.text = "TEST  //  %s  ->  bus %s  %+.1f dB" % [bus_id.to_upper(), _tone.bus, DropSettings.bus_db(bus_id)]


func _test_all() -> void:
	for i in DropSettings.BUSES.size():
		await get_tree().create_timer(0.42 * float(i)).timeout
		if not is_instance_valid(self):
			return
		_play_test(String(DropSettings.BUSES[i].id))


# --- Controls ------------------------------------------------------------------

func _build_controls() -> void:
	_section("KEY BINDINGS", "click a slot to rebind, escape to cancel; keyboard and pad bind separately")
	for group: Dictionary in DropSettings.BIND_GROUPS:
		_content.add_child(DropUi.mono_bold(String(group.name), 11, DropUi.ACID))
		for entry: Dictionary in group.actions:
			_content.add_child(_bind_row(StringName(entry.action), String(entry.label)))
	var reset := Button.new()
	reset.text = "RESTORE DEFAULT BINDS"
	reset.name = "ResetBinds"
	reset.add_theme_font_size_override(&"font_size", 18)
	reset.custom_minimum_size = Vector2(340, 44)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(func() -> void:
		DropSettings.restore_defaults()
		_show_tab(2))
	_content.add_child(reset)


func _bind_row(action: StringName, label: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	var name_label := DropUi.mono(label, 13, DropUi.BONE)
	name_label.custom_minimum_size.x = 260.0
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)
	row.add_child(_bind_button(action, false))
	row.add_child(_bind_button(action, true))
	var conflict := DropUi.mono("", 11, DropUi.SIGNAL_RED)
	conflict.name = "Conflict_%s" % action
	conflict.custom_minimum_size.x = 110.0
	conflict.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(conflict)
	_refresh_conflict(action, conflict)
	return row


func _bind_button(action: StringName, pad: bool) -> Button:
	var button := Button.new()
	button.name = "Bind_%s%s" % [action, "_pad" if pad else ""]
	button.text = DropSettings.pad_bind_text(action) if pad else DropSettings.key_bind_text(action)
	button.add_theme_font_size_override(&"font_size", 16)
	button.custom_minimum_size = Vector2(180, 40)
	button.toggle_mode = false
	button.pressed.connect(_start_listen.bind(action, button, pad))
	button.set_meta(&"action", String(action))
	button.set_meta(&"pad", pad)
	return button


func _refresh_conflict(action: StringName, label: Label) -> void:
	var conflict := DropSettings.has_pad_conflict(action) or DropSettings.has_conflict(action)
	label.text = "CONFLICT" if conflict else ""


func _start_listen(action: StringName, button: Button, pad: bool) -> void:
	if _listening != &"" and _listening_row:
		_listening_row.text = _listening_row_origin
	_listening = action
	_listening_pad = pad
	_listening_row = button
	_listening_row_origin = button.text
	button.text = "PRESS A BUTTON" if pad else "PRESS A KEY"


func _input(event: InputEvent) -> void:
	if _listening == &"":
		return
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		if _listening_row:
			_listening_row.text = _listening_row_origin
		_listening = &""
		get_viewport().set_input_as_handled()
		return
	if _listening_pad and event is InputEventJoypadButton and event.pressed:
		_apply_bind(event as InputEventJoypadButton)
	elif not _listening_pad and event is InputEventKey and event.pressed and not event.echo:
		_apply_bind(event as InputEventKey)
	elif not _listening_pad and event is InputEventMouseButton and event.pressed:
		_apply_bind(event as InputEventMouseButton)


func _apply_bind(event: InputEvent) -> void:
	var stolen := DropSettings.rebind(_listening, event)
	var action := _listening
	_listening = &""
	if _listening_row:
		_listening_row.text = DropSettings.pad_bind_text(action) if _listening_pad else DropSettings.key_bind_text(action)
	_status.text = "REBOUND  %s  ->  %s%s" % [String(action).to_upper(), DropSettings.bind_text(action),
		"   (stolen from %s)" % String(stolen).to_upper() if stolen != &"" else ""]
	if _tab_index == 2:
		_show_tab(2)
	get_viewport().set_input_as_handled()


## Programmatic rebind for tests: sets a physical key for an action.
func rebind_key(action: StringName, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	DropSettings.rebind(action, event)
	if _tab_index == 2:
		_show_tab(2)


## Programmatic rebind for tests: sets a pad button for an action.
func rebind_pad(action: StringName, button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	DropSettings.rebind(action, event)
	if _tab_index == 2:
		_show_tab(2)


# --- Accessibility -------------------------------------------------------------

func _build_accessibility() -> void:
	_section("UI SCALE", "scales the whole shell and field interface, 1920x1080 reference")
	_content.add_child(DropUi.option_row("HUD SCALE", DropSettings.HUD_SCALE_NAMES, DropSettings.hud_scale_index, _set_hud_scale, 220.0, 104.0))
	_content.add_child(DropUi.option_row("TEXT SCALE", DropSettings.TEXT_SCALE_NAMES, DropSettings.text_scale_index, _set_text_scale, 220.0, 104.0))

	_section("MARKERS AND CONTRAST", "shape codes in addition to colour - off means colour only")
	_content.add_child(DropUi.toggle_row("COLOURBLIND MARKER SHAPES", DropSettings.colourblind_markers, _set_markers, 220.0))
	_content.add_child(DropUi.toggle_row("MARKER DISTANCE LABELS", DropSettings.marker_labels, _set_marker_labels, 220.0))
	_content.add_child(DropUi.toggle_row("HIGH-CONTRAST PLATES", DropSettings.high_contrast, _set_contrast, 220.0))
	_content.add_child(DropUi.toggle_row("COMPASS HOSTILE MARKERS", DropSettings.compass_enemies, _set_compass_enemies, 220.0))
	_preview_markers = MarkerPreview.new()
	_preview_markers.custom_minimum_size = Vector2(0, 76)
	_content.add_child(_preview_markers)

	_section("READING AND MOTION", "")
	_content.add_child(DropUi.toggle_row("SUBTITLED CALLOUTS", DropSettings.subtitles, _set_subtitles, 220.0))
	_content.add_child(DropUi.toggle_row("REDUCE MOTION", DropSettings.reduce_motion, _set_reduce_motion, 220.0))
	_content.add_child(DropUi.toggle_row("DAMAGE VIGNETTE", DropSettings.damage_vignette, _set_vignette, 220.0))
	_content.add_child(DropUi.toggle_row("PAUSE ON FOCUS LOSS", DropSettings.pause_on_focus_loss, _set_pause_focus, 220.0))


func _set_hud_scale(index: int) -> void:
	DropSettings.hud_scale_index = index
	DropSettings.save_and_notify()
	_show_tab(3)


func _set_text_scale(index: int) -> void:
	DropSettings.text_scale_index = index
	DropSettings.save_and_notify()
	_show_tab(3)


func _set_markers(value: bool) -> void:
	DropSettings.colourblind_markers = value
	DropSettings.save_and_notify()


func _set_marker_labels(value: bool) -> void:
	DropSettings.marker_labels = value
	DropSettings.save_and_notify()


func _set_contrast(value: bool) -> void:
	DropSettings.high_contrast = value
	DropSettings.save_and_notify()


func _set_compass_enemies(value: bool) -> void:
	DropSettings.compass_enemies = value
	DropSettings.save_and_notify()


func _set_subtitles(value: bool) -> void:
	DropSettings.subtitles = value
	DropSettings.save_and_notify()


func _set_reduce_motion(value: bool) -> void:
	DropSettings.reduce_motion = value
	DropSettings.save_and_notify()


func _set_vignette(value: bool) -> void:
	DropSettings.damage_vignette = value
	DropSettings.save_and_notify()


func _set_pause_focus(value: bool) -> void:
	DropSettings.pause_on_focus_loss = value
	DropSettings.save_and_notify()


# --- Widgets -------------------------------------------------------------------

func _section(title: String, note: String) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override(&"separation", -2)
	row.add_child(DropUi.mono_bold(title, 12, DropUi.ACID))
	if note != "":
		row.add_child(DropUi.mono(note, 11, DropUi.STEEL))
	_content.add_child(row)


func _choice_row(title: String, note: String, selected: bool, callback: Callable) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.button_pressed = selected
	button.custom_minimum_size = Vector2(0, 66)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(func() -> void: callback.call())
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	button.add_child(margin)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 14)
	margin.add_child(row)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override(&"separation", -2)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(stack)
	stack.add_child(DropUi.display(title, 24, DropUi.VOID if selected else DropUi.BONE))
	stack.add_child(DropUi.mono(note, 11, Color(DropUi.VOID, 0.72) if selected else DropUi.STEEL))
	row.add_child(DropUi.mono("ACTIVE" if selected else "", 11, DropUi.VOID if selected else DropUi.ACID))
	return button


## Stepper rather than a slider: stock Godot grabbers and tracks do not exist in this interface.
func _slider_row(title: String, value: float, min_value: float, max_value: float, step: float,
		suffix: String, callback: Callable) -> Control:
	return DropUi.StepperRow.new(title, value, min_value, max_value, step,
		func(current: float) -> String: return "%d%s" % [int(round(current * 100.0)), suffix],
		callback, 220.0)


# --- Actions -------------------------------------------------------------------

func _save() -> void:
	DropSettings.apply_display()
	DropSettings.save()
	DropSettings.notify()
	_status.text = "SAVED  //  %s" % Time.get_datetime_string_from_system()
	saved.emit()


func _reset() -> void:
	DropSettings.reset()
	DropSettings.apply_display()
	DropSettings.save()
	_stage.set_preset(DropSettings.graphics_preset)
	_show_tab(_tab_index)
	_status.text = "RESET TO SHIPPED DEFAULTS"


func _refresh_preview() -> void:
	if Game.selected:
		_stage.set_runner(Game.selected, false)
		_stage_name.text = "RUNNER  //  %s  -  %s" % [Game.selected.display_name, Game.selected.role]
	var preset: Dictionary = DropSettings.PRESETS[DropSettings.graphics_preset]
	_preset_note.text = "%s  //  %s\nexposure and fog: %s" % [preset.code, preset.name, String(preset.note)]


func show_saved(text: String) -> void:
	_status.text = text


## Draws the marker shape codes so the accessibility rule is visible, not just described.
class MarkerPreview:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		queue_redraw()

	func _draw() -> void:
		var kinds: Array[StringName] = [&"objective", &"enemy", &"interact", &"ally", &"pickup", &"extraction"]
		var labels := ["OBJECTIVE", "HOSTILE", "INTERACT", "ALLY", "PICKUP", "EXFIL"]
		var x := 4.0
		for i in kinds.size():
			DropUi.draw_marker(self, Vector2(x + 10, 26), kinds[i], DropUi.marker_color(kinds[i]), 8.0)
			draw_string(DropUi.FONT_MONO, Vector2(x, 52), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DropUi.STEEL)
			x += 116.0
