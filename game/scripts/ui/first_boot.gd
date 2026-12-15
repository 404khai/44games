## First-boot setup: what a fresh install asks before the player starts. Step 01 sets the window mode
## and resolution (applied live, so the player sees the choice), step 02 sets the six mixing buses with
## a reference tone per bus, step 03 confirms and writes the profile. Reachable from the boot screen
## only while the profile has not been finished; every step can be skipped without losing defaults.
extends Control

const STEPS := ["DISPLAY", "AUDIO", "CONFIRM"]

var _step := 0
var _content: VBoxContainer
var _rail: VBoxContainer
var _next: Button
var _back: Button
var _note: Label
var _tone: AudioStreamPlayer
var _aspect: AspectPreview


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	_build()
	_show_step(0)
	_next.grab_focus.call_deferred()


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)

	var header := DropUi.screen_header(self,
		"// FIRST BOOT  -  SECTOR 44  -  TWO DECISIONS BEFORE THE HATCH",
		"FIRST BOOT SETUP",
		"the shell needs to know how big the window is and how loud the island is.",
		76)

	# The three-part body is centred in the space between the header and the footer, so a step with
	# three rows does not leave half the screen empty.
	var body_top := float(header.content_y) + 118.0

	_rail = VBoxContainer.new()
	_rail.position = Vector2(DropUi.MENU_MARGIN, body_top)
	_rail.custom_minimum_size = Vector2(360, 0)
	_rail.add_theme_constant_override(&"separation", 10)
	add_child(_rail)
	for i in STEPS.size():
		var chip := DropUi.mono_bold("%s  //  %s" % [DropUi.index_string(i + 1), STEPS[i]], 13, DropUi.STEEL)
		chip.custom_minimum_size = Vector2(360, 24)
		chip.name = "Step_%d" % i
		_rail.add_child(chip)

	var frame := PanelContainer.new()
	frame.position = Vector2(DropUi.MENU_MARGIN + 400, body_top)
	frame.custom_minimum_size = Vector2(740, 472)
	frame.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.92), DropUi.LINE_BRIGHT, 1, 22, Vector4(26, 20, 26, 20)))
	add_child(frame)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override(&"separation", 12)
	frame.add_child(_content)

	# The live runner stage stays beside the setup: the shell shows what the player came for.
	var stage_frame := Panel.new()
	stage_frame.position = Vector2(1330, body_top)
	stage_frame.size = Vector2(460, 472)
	stage_frame.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.VOID, 0.5), DropUi.LINE_BRIGHT, 1, 26))
	stage_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage_frame)
	var stage := CharacterStage.new()
	stage.position = Vector2(12, 12)
	stage.size = Vector2(436, 448)
	stage.preview_width = 872
	stage.preview_height = 896
	stage.spin_speed = 0.24
	stage.camera_distance = 3.3
	stage.camera_height = 1.1
	stage_frame.add_child(stage)
	if Game.selected:
		stage.set_runner(Game.selected, false)

	_note = DropUi.mono("", 12, DropUi.STEEL)
	_note.position = Vector2(DropUi.MENU_MARGIN, body_top + 488.0)
	add_child(_note)

	_back = Button.new()
	_back.text = "◀  BACK"
	_back.add_theme_font_size_override(&"font_size", 22)
	_back.custom_minimum_size = Vector2(200, 56)
	_back.position = Vector2(DropUi.MENU_MARGIN, 996)
	_back.pressed.connect(_previous)
	add_child(_back)

	var skip := Button.new()
	skip.text = "SKIP SETUP"
	skip.add_theme_font_size_override(&"font_size", 20)
	skip.custom_minimum_size = Vector2(240, 56)
	skip.position = Vector2(440, 996)
	skip.pressed.connect(_finish)
	add_child(skip)

	_next = Button.new()
	_next.text = "NEXT  ▶"
	_next.add_theme_font_size_override(&"font_size", 24)
	_next.custom_minimum_size = Vector2(380, 56)
	_next.position = Vector2(1330, 996)
	_next.pressed.connect(_advance)
	add_child(_next)

	_tone = AudioStreamPlayer.new()
	_tone.bus = "ui"
	_tone.name = "TestTone"
	add_child(_tone)

	DropUi.footer_build(self)


func _show_step(index: int) -> void:
	_step = clampi(index, 0, STEPS.size() - 1)
	for child in _content.get_children():
		child.queue_free()
	for i in _rail.get_child_count():
		var chip := _rail.get_child(i) as Label
		chip.add_theme_color_override(&"font_color", DropUi.ACID if i == _step else DropUi.STEEL)
	_back.disabled = _step == 0
	_next.text = "ENTER THE SHELL  ▶" if _step == STEPS.size() - 1 else "NEXT  ▶"
	match _step:
		0:
			_build_display()
		1:
			_build_audio()
		_:
			_build_confirm()


func _build_display() -> void:
	_content.add_child(DropUi.mono_bold("DISPLAY", 12, DropUi.ACID))
	_content.add_child(DropUi.mono("the shell starts at 1920 x 1080. change it now or later in settings.", 12, DropUi.STEEL))
	_content.add_child(DropUi.option_row("WINDOW MODE", DropSettings.WINDOW_MODES, DropSettings.window_mode,
		func(index: int) -> void:
			DropSettings.window_mode = index
			DropSettings.apply_display(), 220.0, 150.0))
	_content.add_child(DropUi.option_row("RESOLUTION", DropSettings.RESOLUTION_NAMES, DropSettings.resolution_index,
		func(index: int) -> void:
			DropSettings.resolution_index = index
			DropSettings.apply_display()
			_refresh_aspect(), 220.0, 132.0))
	_content.add_child(DropUi.toggle_row("VERTICAL SYNC", DropSettings.vsync, func(value: bool) -> void:
		DropSettings.vsync = value
		DropSettings.apply_display(), 220.0))
	var aspect := AspectPreview.new()
	aspect.name = "AspectPreview"
	aspect.custom_minimum_size = Vector2(0, 132)
	_content.add_child(aspect)
	_aspect = aspect
	_refresh_aspect()
	_content.add_child(DropUi.mono("fullscreen ignores the resolution and uses the display's own.", 11, DropUi.STEEL))


func _refresh_aspect() -> void:
	if _aspect:
		_aspect.resolution = DropSettings.resolution()
		_aspect.queue_redraw()


func _build_audio() -> void:
	_content.add_child(DropUi.mono_bold("AUDIO", 12, DropUi.ACID))
	_content.add_child(DropUi.mono("every slider drives its mixing bus. play a reference tone to set a level.", 12, DropUi.STEEL))
	for entry: Dictionary in DropSettings.BUSES:
		var id := String(entry.id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		var stepper := DropUi.StepperRow.new(String(entry.label), DropSettings.volume(id), 0.0, 1.0, 0.05,
			func(value: float) -> String: return "%d%%" % int(round(value * 100.0)),
			func(value: float) -> void: DropSettings.set_volume(id, value), 220.0)
		stepper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(stepper)
		var test := Button.new()
		test.text = "▶ TEST"
		test.name = "Test_%s" % id
		test.add_theme_font_size_override(&"font_size", 14)
		test.custom_minimum_size = Vector2(104, 40)
		test.pressed.connect(_play_test.bind(id))
		row.add_child(test)
		_content.add_child(row)


func _build_confirm() -> void:
	_content.add_child(DropUi.mono_bold("READY", 12, DropUi.ACID))
	var facts := GridContainer.new()
	facts.columns = 2
	facts.add_theme_constant_override(&"h_separation", 28)
	facts.add_theme_constant_override(&"v_separation", 6)
	_content.add_child(facts)
	for pair in [
		["WINDOW", DropSettings.WINDOW_MODES[DropSettings.window_mode]],
		["RESOLUTION", DropSettings.RESOLUTION_NAMES[DropSettings.resolution_index]],
		["MASTER", "%d%%" % int(round(DropSettings.master_volume * 100.0))],
		["MUSIC", "%d%%" % int(round(DropSettings.music_volume * 100.0))],
		["SFX", "%d%%" % int(round(DropSettings.sfx_volume * 100.0))],
		["UI", "%d%%" % int(round(DropSettings.ui_volume * 100.0))],
		["AMBIENCE", "%d%%" % int(round(DropSettings.ambience_volume * 100.0))],
		["VOICE", "%d%%" % int(round(DropSettings.voice_volume * 100.0))],
	]:
		facts.add_child(DropUi.mono(String(pair[0]), 11, DropUi.STEEL))
		facts.add_child(DropUi.mono_bold(String(pair[1]), 13, DropUi.BONE))
	_content.add_child(DropUi.mono("these are written to user://drop_settings.cfg and survive a restart.\neverything here is also in settings, including graphics and accessibility.", 12, DropUi.STEEL))


func _play_test(bus_id: String) -> void:
	var index := 0
	for i in DropSettings.BUSES.size():
		if String(DropSettings.BUSES[i].id) == bus_id:
			index = i
	_tone.bus = DropSettings.bus_name(bus_id)
	_tone.stream = DropSettings.test_tone(440.0 + float(index) * 90.0, 0.35)
	_tone.play()
	_note.text = "TEST  //  %s  ->  bus %s at %+.1f dB" % [bus_id.to_upper(), _tone.bus, DropSettings.bus_db(bus_id)]


## Draws the chosen resolution as a frame with its ratio and pixel count, so the choice is visible
## rather than a number on a bar.
class AspectPreview:
	extends Control

	var resolution := Vector2i(1920, 1080)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var ratio := float(resolution.x) / float(maxi(resolution.y, 1))
		var height := size.y - 24.0
		var width := minf(height * ratio, size.x - 24.0)
		height = width / ratio
		var box := Rect2(Vector2(12.0, (size.y - height) * 0.5), Vector2(width, height))
		draw_rect(box, Color(DropUi.VOID, 0.8))
		draw_rect(box, Color(DropUi.ACID, 0.75), false, 1.0)
		var mid := box.get_center()
		draw_line(Vector2(mid.x, box.position.y), Vector2(mid.x, box.end.y), Color(DropUi.LINE_BRIGHT, 0.9), 1.0)
		draw_line(Vector2(box.position.x, mid.y), Vector2(box.end.x, mid.y), Color(DropUi.LINE_BRIGHT, 0.9), 1.0)
		for corner: Vector2 in [box.position, Vector2(box.end.x, box.position.y), box.end,
				Vector2(box.position.x, box.end.y)]:
			draw_line(corner - Vector2(8, 0), corner + Vector2(8, 0), Color(DropUi.ACID, 0.8), 1.0)
			draw_line(corner - Vector2(0, 8), corner + Vector2(0, 8), Color(DropUi.ACID, 0.8), 1.0)
		var label := "%d x %d  //  %.2f:1" % [resolution.x, resolution.y, ratio]
		draw_string(DropUi.FONT_MONO, box.position + Vector2(10, 18), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DropUi.BONE)


func _advance() -> void:
	if _step >= STEPS.size() - 1:
		_finish()
		return
	_show_step(_step + 1)


func _previous() -> void:
	_show_step(_step - 1)


## Writes the profile and applies the display choice. Split from navigation so the smoke suite can
## prove the write without swapping the scene under itself.
func complete_setup() -> void:
	DropSettings.first_boot_done = true
	DropSettings.apply_display()
	DropSettings.save()
	DropSettings.notify()


func _finish() -> void:
	complete_setup()
	ScreenNav.go(ScreenNav.MAIN_MENU)


## Test hook: the step the panel is showing.
func step() -> int:
	return _step


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_finish()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_right"):
		_advance()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_left"):
		_previous()
		get_viewport().set_input_as_handled()
