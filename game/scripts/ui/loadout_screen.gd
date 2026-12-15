## Loadout screen: the selected runner's weapons, belt, colourway and profile, with a live stage so the
## kit reads against the character wearing it, and the mission fit beside it.
extends Control

var _panel: LoadoutPanel
var _stage: CharacterStage
var _runner_name: Label
var _notes: Label
var _kit_box: VBoxContainer


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	_build()
	_apply()
	DropUi.focus_first.call_deferred(self)


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)

	var header := DropUi.screen_header(self,
		"// FIELD LOADOUT  -  OPERATION DROP-01  -  BELT AND SLINGS",
		"LOADOUT",
		"what goes down the hatch with you. the belt holds what the mission asks for.",
		84)
	var content_y := float(header.content_y)

	var frame := Panel.new()
	frame.position = Vector2(760, content_y)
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
	_panel.position = Vector2(DropUi.MENU_MARGIN, content_y)
	_panel.custom_minimum_size = Vector2(604, 700)
	add_child(_panel)

	_runner_name = DropUi.display("KILLSHOT", 46, DropUi.BONE)
	_runner_name.position = Vector2(1400, content_y)
	add_child(_runner_name)
	_notes = DropUi.mono("", 13, DropUi.BONE)
	_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notes.custom_minimum_size.x = 396
	_notes.position = Vector2(1400, content_y + 58.0)
	add_child(_notes)

	var kit_panel := PanelContainer.new()
	kit_panel.position = Vector2(1400, content_y + 236.0)
	kit_panel.custom_minimum_size = Vector2(400, 0)
	kit_panel.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.9), DropUi.LINE, 1, 16, Vector4(20, 14, 20, 14)))
	add_child(kit_panel)
	_kit_box = VBoxContainer.new()
	_kit_box.add_theme_constant_override(&"separation", 4)
	kit_panel.add_child(_kit_box)

	var tips := DropUi.mono("belt slots 1-4 map to the medkit and chip pickups in the mission.\nweapon slots swap with 1 / mouse wheel.", 12, DropUi.STEEL)
	tips.position = Vector2(1400, content_y + 560.0)
	add_child(tips)

	var back := Button.new()
	back.text = "◀  BACK"
	back.name = "Back"
	back.add_theme_font_size_override(&"font_size", 22)
	back.custom_minimum_size = Vector2(200, 56)
	back.position = Vector2(DropUi.MENU_MARGIN, 996)
	back.pressed.connect(ScreenNav.back)
	add_child(back)

	var swap := Button.new()
	swap.text = "CHANGE RUNNER  ▶"
	swap.add_theme_font_size_override(&"font_size", 22)
	swap.custom_minimum_size = Vector2(300, 56)
	swap.position = Vector2(1500, 996)
	swap.pressed.connect(Game.open_character_select)
	add_child(swap)

	var deploy := Button.new()
	deploy.text = "BRIEFING  ▶"
	deploy.add_theme_font_size_override(&"font_size", 22)
	deploy.custom_minimum_size = Vector2(260, 56)
	deploy.position = Vector2(1180, 996)
	deploy.pressed.connect(func() -> void:
		ScreenNav.return_path = ScreenNav.LOADOUT
		ScreenNav.go(ScreenNav.BRIEFING))
	add_child(deploy)

	DropUi.footer_build(self)


func _apply() -> void:
	var definition := Game.selected
	if definition == null:
		return
	_panel.show_runner(definition)
	_stage.set_runner(definition, false)
	_runner_name.text = definition.display_name
	_runner_name.add_theme_color_override(&"font_color", definition.primary_color.lightened(0.35))
	_notes.text = "%s\n\n%s\n\nrole  //  %s" % [definition.designation, definition.tagline, definition.role]
	for child in _kit_box.get_children():
		child.queue_free()
	_kit_box.add_child(DropUi.mono_bold("MISSION FIT", 11, DropUi.ACID))
	for entry in RosterMeta.attachments(definition):
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		var key := DropUi.mono(String(entry).get_slice("//", 0).strip_edges(), 10, DropUi.STEEL)
		key.custom_minimum_size.x = 128.0
		row.add_child(key)
		row.add_child(DropUi.mono_bold(String(entry).get_slice("//", 1).strip_edges(), 11, DropUi.BONE))
		_kit_box.add_child(row)
	_kit_box.add_child(DropUi.mono("carried down the hatch, not chosen in the bay.", 10, DropUi.STEEL))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		ScreenNav.back()
		get_viewport().set_input_as_handled()
