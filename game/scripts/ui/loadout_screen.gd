## Loadout screen: the selected runner's weapons, belt, colourway and profile, with a live stage so the
## kit reads against the character wearing it.
extends Control

var _panel: LoadoutPanel
var _stage: CharacterStage
var _runner_name: Label
var _notes: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	_build()
	_apply()


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)

	var kicker := DropUi.mono_bold("// FIELD LOADOUT  -  DROP-01  -  BELT AND SLINGS", 13, DropUi.ACID)
	kicker.position = Vector2(DropUi.MENU_MARGIN, 84)
	add_child(kicker)
	var heading := DropUi.display("LOADOUT", 84, DropUi.BONE)
	heading.position = Vector2(DropUi.MENU_MARGIN - 4, 112)
	add_child(heading)
	var note := DropUi.mono("what goes down the hatch with you. the belt holds what the mission asks for.", 15, DropUi.STEEL)
	note.position = Vector2(DropUi.MENU_MARGIN, 210)
	add_child(note)

	var frame := Panel.new()
	frame.position = Vector2(760, 250)
	frame.size = Vector2(600, 700)
	frame.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.VOID, 0.5), DropUi.LINE_BRIGHT, 1, 26))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_stage = CharacterStage.new()
	_stage.position = Vector2(12, 14)
	_stage.size = Vector2(576, 672)
	_stage.preview_width = 1150
	_stage.preview_height = 1340
	_stage.spin_speed = 0.34
	_stage.camera_distance = 3.1
	_stage.camera_height = 1.06
	frame.add_child(_stage)

	_panel = LoadoutPanel.new()
	_panel.position = Vector2(DropUi.MENU_MARGIN, 250)
	_panel.custom_minimum_size = Vector2(604, 700)
	add_child(_panel)

	_runner_name = DropUi.display("KILLSHOT", 46, DropUi.BONE)
	_runner_name.position = Vector2(1400, 250)
	add_child(_runner_name)
	_notes = DropUi.mono("", 13, DropUi.BONE)
	_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notes.custom_minimum_size.x = 380
	_notes.position = Vector2(1400, 310)
	add_child(_notes)

	var tips := DropUi.mono("belt slots 1-4 map to the medkit and chip pickups in the mission.\nweapon slots swap with 1 / mouse wheel.", 12, DropUi.STEEL)
	tips.position = Vector2(1400, 470)
	add_child(tips)

	var back := Button.new()
	back.text = "◀  BACK"
	back.add_theme_font_size_override(&"font_size", 22)
	back.custom_minimum_size = Vector2(200, 56)
	back.position = Vector2(DropUi.MENU_MARGIN, 1004)
	back.pressed.connect(ScreenNav.back)
	add_child(back)

	var swap := Button.new()
	swap.text = "CHANGE RUNNER  ▶"
	swap.add_theme_font_size_override(&"font_size", 22)
	swap.custom_minimum_size = Vector2(300, 56)
	swap.position = Vector2(1484, 1004)
	swap.pressed.connect(Game.open_character_select)
	add_child(swap)


func _apply() -> void:
	var definition := Game.selected
	if definition == null:
		return
	_panel.show_runner(definition)
	_stage.set_runner(definition, false)
	_runner_name.text = definition.display_name
	_runner_name.add_theme_color_override(&"font_color", definition.primary_color.lightened(0.35))
	_notes.text = "%s\n\n%s\n\nrole  //  %s" % [definition.designation, definition.tagline, definition.role]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		ScreenNav.back()
		get_viewport().set_input_as_handled()
