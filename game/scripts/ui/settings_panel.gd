## Settings, shared by the settings screen and the pause overlay: graphics presets that match the
## four lighting presets, audio buses, controls with live rebinding, and accessibility toggles. A
## live runner preview on the right shows the chosen preset as you choose it.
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
var _listening_row: Button
var _listening_row_origin := ""
var _preview_markers: Control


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
	title.add_child(DropUi.mono_bold("SYSTEM SETTINGS  //  UESC SHELL", 12, DropUi.STEEL))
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
	back.add_theme_font_size_override(&"font_size", 20)
	back.custom_minimum_size = Vector2(180, 48)
	back.pressed.connect(func() -> void: back_requested.emit())
	footer.add_child(back)

	_refresh_preview()
	_show_tab(0)


# --- Tabs ----------------------------------------------------------------------

func _show_tab(index: int) -> void:
	_tab_index = index
	for i in _tab_buttons.size():
		_tab_buttons[i].button_pressed = i == index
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


# --- Graphics ------------------------------------------------------------------

func _build_graphics() -> void:
	_section("LIGHTING PRESET", "matches environments/preset_*.tscn")
	for i in DropSettings.PRESETS.size():
		var preset: Dictionary = DropSettings.PRESETS[i]
		var row := _choice_row("%s  //  %s" % [preset.code, preset.name], String(preset.note),
			DropSettings.graphics_preset == i, _set_preset.bind(i))
		row.name = "Preset_%s" % preset.id
		_content.add_child(row)

	_section("RENDERING", "performance holds 60 fps at 1080p on this machine")
	var preset_names: Array = []
	for preset: Dictionary in DropSettings.RENDER_PRESETS:
		preset_names.append(preset.name)
	_content.add_child(_options_row("PRESET", preset_names, DropSettings.render_preset,
		_set_render_preset))
	_content.add_child(_slider_row("RENDER SCALE", DropSettings.render_scale, 0.5, 1.0, 0.05, "%", _set_render_scale))
	_content.add_child(_options_row("MSAA", ["OFF", "2x", "4x"], DropSettings.msaa_index, _set_msaa))
	_content.add_child(_options_row("QUALITY", ["LOW", "MEDIUM", "HIGH"], DropSettings.quality_index, _set_quality))
	_content.add_child(_toggle_row("VOLUMETRIC FOG", DropSettings.volumetric_fog, _set_fog))
	_content.add_child(_toggle_row("GLOW / BLOOM", DropSettings.glow, _set_glow))


func _set_preset(index: int) -> void:
	DropSettings.graphics_preset = index
	_stage.set_preset(index)
	_refresh_preview()
	_show_tab(0)


func _set_render_preset(index: int) -> void:
	DropSettings.set_render_preset(index)
	_show_tab(0)


func _set_render_scale(value: float) -> void:
	DropSettings.render_scale = value
	get_viewport().scaling_3d_scale = value


func _set_msaa(index: int) -> void:
	DropSettings.msaa_index = index
	var level: int = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(index, 0, 2)]
	get_viewport().msaa_3d = level


func _set_quality(index: int) -> void:
	DropSettings.quality_index = index
	_stage.set_preset(DropSettings.graphics_preset)


func _set_fog(value: bool) -> void:
	DropSettings.volumetric_fog = value
	_stage.set_preset(DropSettings.graphics_preset)


func _set_glow(value: bool) -> void:
	DropSettings.glow = value
	_stage.set_preset(DropSettings.graphics_preset)


# --- Audio ---------------------------------------------------------------------

func _build_audio() -> void:
	_section("VOLUME BUSES", "master / music / sfx / voice")
	for bus_name in ["Master", "Music", "SFX", "Voice"]:
		_content.add_child(_slider_row(bus_name.to_upper(), DropSettings.volume(bus_name), 0.0, 1.0, 0.01, "%",
			func(value: float) -> void: DropSettings.set_volume(bus_name, value)))
	_section("REFERENCE", "signal levels for mix checks")
	_content.add_child(DropUi.mono("ACID  #C8FF1E  -  UI and objectives\nRED   #FF2A3D  -  damage and alarms\nCYAN  #22E0D6  -  shields and terminals", 13, DropUi.STEEL))


# --- Controls ------------------------------------------------------------------

func _build_controls() -> void:
	_section("KEY BINDINGS", "click a key to rebind, escape to cancel")
	for group: Dictionary in DropSettings.BIND_GROUPS:
		_content.add_child(DropUi.mono_bold(String(group.name), 11, DropUi.ACID))
		for entry: Dictionary in group.actions:
			_content.add_child(_bind_row(StringName(entry.action), String(entry.label)))
	_content.add_child(DropUi.mono("gamepad bindings stay as shipped; rebinding only replaces keyboard and mouse.", 12, DropUi.STEEL))
	var reset := Button.new()
	reset.text = "RESTORE DEFAULT BINDS"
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
	name_label.custom_minimum_size.x = 300.0
	row.add_child(name_label)
	var button := Button.new()
	button.name = "Bind_%s" % action
	button.text = DropSettings.key_bind_text(action)
	button.add_theme_font_size_override(&"font_size", 16)
	button.custom_minimum_size = Vector2(200, 40)
	button.toggle_mode = false
	button.pressed.connect(_start_listen.bind(action, button))
	row.add_child(button)
	var pad := DropUi.mono(DropSettings.bind_text(action), 11, DropUi.STEEL)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(pad)
	var conflict := DropUi.mono("CONFLICT" if DropSettings.has_conflict(action) else "", 11, DropUi.SIGNAL_RED)
	conflict.name = "Conflict_%s" % action
	row.add_child(conflict)
	return row


func _start_listen(action: StringName, button: Button) -> void:
	if _listening != &"" and _listening_row:
		_listening_row.text = _listening_row_origin
	_listening = action
	_listening_row = button
	_listening_row_origin = button.text
	button.text = "PRESS A KEY"


func _input(event: InputEvent) -> void:
	if _listening == &"":
		return
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		if _listening_row:
			_listening_row.text = _listening_row_origin
		_listening = &""
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_apply_bind(event as InputEventKey)
	elif event is InputEventMouseButton and event.pressed:
		_apply_bind(event as InputEventMouseButton)


func _apply_bind(event: InputEvent) -> void:
	var stolen := DropSettings.rebind(_listening, event)
	var action := _listening
	_listening = &""
	if _listening_row:
		_listening_row.text = DropSettings.key_bind_text(action)
	_status.text = "REBOUND  %s  ->  %s%s" % [String(action).to_upper(), DropSettings.key_bind_text(action),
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


# --- Accessibility -------------------------------------------------------------

func _build_accessibility() -> void:
	_section("HUD SCALE", "scales the whole field interface, 1920x1080 reference")
	_content.add_child(_options_row("HUD SCALE", DropSettings.HUD_SCALE_NAMES, DropSettings.hud_scale_index, _set_hud_scale))
	_content.add_child(_options_row("TEXT SCALE", DropSettings.TEXT_SCALE_NAMES, DropSettings.text_scale_index, _set_text_scale))

	_section("MARKERS AND CONTRAST", "shape codes in addition to colour - off means colour only")
	_content.add_child(_toggle_row("COLOURBLIND MARKER SHAPES", DropSettings.colourblind_markers, _set_markers))
	_content.add_child(_toggle_row("MARKER DISTANCE LABELS", DropSettings.marker_labels, _set_marker_labels))
	_content.add_child(_toggle_row("HIGH-CONTRAST PLATES", DropSettings.high_contrast, _set_contrast))
	_content.add_child(_toggle_row("COMPASS HOSTILE MARKERS", DropSettings.compass_enemies, _set_compass_enemies))
	_preview_markers = MarkerPreview.new()
	_preview_markers.custom_minimum_size = Vector2(0, 76)
	_content.add_child(_preview_markers)

	_section("READING", "")
	_content.add_child(_toggle_row("SUBTITLED CALLOUTS", DropSettings.subtitles, _set_subtitles))
	_content.add_child(_toggle_row("REDUCED GLITCH MOTION", DropSettings.reduced_glitch, _set_reduced_glitch))
	_content.add_child(_toggle_row("DAMAGE VIGNETTE", DropSettings.damage_vignette, _set_vignette))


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


func _set_reduced_glitch(value: bool) -> void:
	DropSettings.reduced_glitch = value
	DropSettings.save_and_notify()


func _set_vignette(value: bool) -> void:
	DropSettings.damage_vignette = value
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


func _options_row(title: String, options: Array, selected: int, callback: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var label := DropUi.mono(title, 13, DropUi.BONE)
	label.custom_minimum_size.x = 260.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var buttons: Array[Button] = []
	for i in options.size():
		var button := Button.new()
		button.text = String(options[i])
		button.toggle_mode = true
		button.button_pressed = i == selected
		button.add_theme_font_size_override(&"font_size", 16)
		button.custom_minimum_size = Vector2(104, 40)
		button.pressed.connect(func() -> void:
			for other in buttons:
				other.button_pressed = other == button
			callback.call(i))
		row.add_child(button)
		buttons.append(button)
	return row


func _toggle_row(title: String, value: bool, callback: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var label := DropUi.mono(title, 13, DropUi.BONE)
	label.custom_minimum_size.x = 260.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var button := Button.new()
	button.toggle_mode = true
	button.button_pressed = value
	button.text = "ON" if value else "OFF"
	button.add_theme_font_size_override(&"font_size", 16)
	button.custom_minimum_size = Vector2(104, 40)
	button.name = "Toggle_%s" % title.to_lower().replace(" ", "_")
	button.pressed.connect(func() -> void:
		var next := not button.button_pressed
		button.button_pressed = next
		button.text = "ON" if next else "OFF"
		callback.call(next))
	row.add_child(button)
	var hint := DropUi.mono("", 11, DropUi.STEEL)
	row.add_child(hint)
	return row


## Stepper rather than a slider: stock Godot grabbers and tracks do not exist in this interface.
func _slider_row(title: String, value: float, min_value: float, max_value: float, step: float,
		suffix: String, callback: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	var label := DropUi.mono(title, 13, DropUi.BONE)
	label.custom_minimum_size.x = 260.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var current := [value]
	var readout := DropUi.mono_bold("", 16, DropUi.ACID)
	readout.custom_minimum_size.x = 96.0
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	readout.name = "Readout_%s" % title.to_lower().replace(" ", "_")
	var paint := func() -> void:
		readout.text = ("%d%s" % [int(round(current[0] * 100)), suffix]) if suffix == "%" else ("%.2f" % current[0])
	paint.call()
	var step_button := func(glyph: String, amount: float) -> Button:
		var button := Button.new()
		button.text = glyph
		button.add_theme_font_size_override(&"font_size", 18)
		button.custom_minimum_size = Vector2(52, 40)
		button.pressed.connect(func() -> void:
			current[0] = clampf(snappedf(current[0] + amount, step), min_value, max_value)
			paint.call()
			callback.call(current[0]))
		return button
	row.add_child(step_button.call("◀", -step))
	row.add_child(readout)
	row.add_child(step_button.call("▶", step))
	return row


# --- Actions -------------------------------------------------------------------

func _save() -> void:
	DropSettings.save()
	DropSettings.notify()
	_status.text = "SAVED  //  %s" % Time.get_datetime_string_from_system()
	saved.emit()


func _reset() -> void:
	DropSettings.reset()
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
