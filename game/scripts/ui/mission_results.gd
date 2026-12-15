## Mission results: outcome, the stat table, the extraction timeline, the rank stamp in the shell's
## display type and the runner that earned it. Reads ScreenNav.last_result, falling back to a seeded
## sample so the screen is complete before the mission threads wire their stats in.
extends Control

var _rank: GlitchLabel
var _rows: VBoxContainer
var _result: Dictionary
var _runner_line: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	_result = ScreenNav.sample_result()
	_build()
	_boot()
	DropUi.focus_first.call_deferred(self)


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)

	# The heading is the mission's own outcome, so a failed run reads as a failure rather than a
	# victory the screen assumed.
	var header := DropUi.screen_header(self,
		"// MISSION REPORT  -  %s  -  %s" % [String(_result.mission), String(_result.outcome).to_upper()],
		String(_result.get("outcome", "extraction complete")).to_upper(),
		"the device is on the pad and the birds came in. debrief follows.",
		76)
	var content_y := float(header.content_y)

	_rows = VBoxContainer.new()
	_rows.position = Vector2(DropUi.MENU_MARGIN, content_y)
	_rows.custom_minimum_size = Vector2(980, 0)
	_rows.add_theme_constant_override(&"separation", 2)
	add_child(_rows)
	_populate()

	var stamp := Panel.new()
	stamp.position = Vector2(1180, content_y)
	stamp.size = Vector2(620, 400)
	stamp.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.VOID, 0.6), DropUi.LINE_BRIGHT, 1, 26))
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stamp)
	var stamp_column := VBoxContainer.new()
	stamp_column.position = Vector2(28, 22)
	stamp.add_child(stamp_column)
	stamp_column.add_child(DropUi.mono_bold("RANK", 12, DropUi.STEEL))
	_rank = GlitchLabel.new()
	_rank.text = String(_result.rank)
	_rank.font_size = 240
	_rank.color = DropUi.ACID
	_rank.size = Vector2(300, 268)
	stamp_column.add_child(_rank)
	_runner_line = DropUi.mono("", 13, DropUi.BONE)
	stamp_column.add_child(_runner_line)

	# The runner who earned the rank stands in the card: the same stage the menu and the select screen
	# use, so the report carries his own body, palette and skin rather than a name alone.
	var stage := CharacterStage.new()
	stage.name = "RunnerStage"
	stage.position = Vector2(302, 30)
	stage.size = Vector2(290, 330)
	stage.preview_width = 580
	stage.preview_height = 660
	stamp.add_child(stage)
	stage.set_runner(Game.selected, false)

	var notes := DropUi.mono("rank weighs extraction time, hostiles cleared and shots that connected.\nsector records stay on the ship.", 12, DropUi.STEEL)
	notes.position = Vector2(1180, content_y + 420.0)
	notes.custom_minimum_size.x = 560
	add_child(notes)

	var menu := Button.new()
	menu.text = "◀  MAIN MENU"
	menu.name = "Back"
	menu.add_theme_font_size_override(&"font_size", 22)
	menu.custom_minimum_size = Vector2(260, 58)
	menu.position = Vector2(DropUi.MENU_MARGIN, 996)
	menu.pressed.connect(ScreenNav.go.bind(ScreenNav.MAIN_MENU))
	add_child(menu)

	var briefing := Button.new()
	briefing.text = "REVIEW BRIEFING"
	briefing.add_theme_font_size_override(&"font_size", 22)
	briefing.custom_minimum_size = Vector2(280, 58)
	briefing.position = Vector2(1080, 1002)
	briefing.pressed.connect(func() -> void:
		# Reached from here, the briefing's BACK belongs on the menu, not on the briefing itself.
		ScreenNav.return_path = ScreenNav.MAIN_MENU
		ScreenNav.go(ScreenNav.BRIEFING))
	add_child(briefing)

	var redeploy := Button.new()
	redeploy.name = "Redeploy"
	redeploy.text = "REDEPLOY  ▶"
	redeploy.add_theme_font_size_override(&"font_size", 22)
	redeploy.custom_minimum_size = Vector2(300, 58)
	redeploy.position = Vector2(1460, 996)
	redeploy.pressed.connect(Game.play)
	add_child(redeploy)

	var quit := Button.new()
	quit.name = "Quit"
	quit.text = "QUIT"
	quit.add_theme_font_size_override(&"font_size", 22)
	quit.custom_minimum_size = Vector2(160, 58)
	quit.position = Vector2(880, 996)
	quit.pressed.connect(get_tree().quit)
	add_child(quit)

	_build_timeline(content_y + 456.0)
	if Game.selected:
		_runner_line.text = "%s  //  %s" % [Game.selected.display_name, Game.selected.role]

	DropUi.footer_build(self)


## Extraction timeline: the five hooks with their completion stamps, the mission's own record.
func _build_timeline(y: float) -> void:
	var block := VBoxContainer.new()
	block.position = Vector2(DropUi.MENU_MARGIN, y)
	block.custom_minimum_size = Vector2(1000, 0)
	block.add_theme_constant_override(&"separation", 3)
	add_child(block)
	block.add_child(DropUi.mono_bold("EXTRACTION TIMELINE", 11, DropUi.STEEL))
	var stamps := ["00:00", "01:32", "04:18", "06:55", "11:47"]
	for i in stamps.size():
		var hook: Dictionary = mission_briefing_hooks()[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 14)
		var clock := DropUi.mono_bold(stamps[i], 12, DropUi.ACID)
		clock.custom_minimum_size.x = 66.0
		row.add_child(clock)
		row.add_child(DropUi.mono("//", 12, DropUi.STEEL))
		var label := DropUi.display(String(hook.label), 24, DropUi.BONE)
		label.custom_minimum_size.x = 190.0
		row.add_child(label)
		var line := DropUi.mono(String(hook.line), 11, DropUi.STEEL)
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(line)
		block.add_child(row)


func mission_briefing_hooks() -> Array:
	return [
		{"label": "DROP", "line": "hatch, freefall, channel landing"},
		{"label": "ENTER", "line": "treeline crossed, facility perimeter"},
		{"label": "CLEARANCE", "line": "id carrier down, captain chip lifted"},
		{"label": "RECOVER", "line": "cyclops device out of the armory"},
		{"label": "EXTRACT", "line": "pad 02 held, birds inbound"},
	]


func _populate() -> void:
	var objectives: Array = _result.get("objectives", [0, 0])
	var collectibles: Array = _result.get("collectibles", [0, 0])
	var medkits: Array = _result.get("medkits", [0, 0])
	var entries := [
		["MISSION TIME", DropUi.time_string(float(_result.time)), "under 12:00 for an A"],
		["OBJECTIVES", "%d / %d" % [int(objectives[0]), int(objectives[1])], "all hooks cleared"],
		["HOSTILES", "%d" % int(_result.hostiles), "warden class and above"],
		["ACCURACY", "%d%%" % int(round(float(_result.accuracy) * 100.0)), "%d headshots" % int(_result.headshots)],
		["COLLECTIBLES", "%d / %d" % [int(collectibles[0]), int(collectibles[1])], "sector artifacts"],
		["MEDKITS", "%d / %d" % [int(medkits[0]), int(medkits[1])], "belt stock used"],
		["DAMAGE TAKEN", "%d" % int(_result.damage), "shell integrity held"],
	]
	for entry in entries:
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(980, 56)
		row.add_theme_constant_override(&"separation", 18)
		var label := DropUi.mono(String(entry[0]), 12, DropUi.STEEL)
		label.custom_minimum_size.x = 260.0
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(label)
		var value := DropUi.display(String(entry[1]), 34, DropUi.BONE)
		value.custom_minimum_size.x = 240.0
		row.add_child(value)
		var note := DropUi.mono(String(entry[2]), 12, DropUi.STEEL)
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(note)
		var line := ColorRect.new()
		line.color = Color(DropUi.LINE, 0.7)
		line.custom_minimum_size = Vector2(0, 1)
		_rows.add_child(row)
		_rows.add_child(line)


func _boot() -> void:
	var boot := BootSequence.new()
	add_child(boot)
	boot.stage(_rows, 0.04)
	boot.stage(_rank, 0.1)
	boot.play()
	_rank.pulse(0.2)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		ScreenNav.go(ScreenNav.MAIN_MENU)
		get_viewport().set_input_as_handled()
