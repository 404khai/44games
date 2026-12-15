## Character select: real rigged models on the menu stage, one card per CharacterDefinition in
## Game.characters. Switching runners cuts the stage with a glitch band and slides the camera while
## the loadout and profile panels re-stage. The choice is written to Game (mission + intro read it)
## and persisted in the settings profile.
extends Control

var _cards: Dictionary = {}
var _group := ButtonGroup.new()
var _stage: CharacterStage
var _name: GlitchLabel
var _designation: Label
var _tagline: Label
var _readout: Label
var _preset_label: Label
var _loadout: LoadoutPanel
var _switch_overlay: ColorRect
var _switch_tween: Tween
var _shown: CharacterDefinition
var _idle_line: Label
var _placeholder_tag: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	_build()
	_preview(Game.selected, false)
	_reveal()


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)

	var kicker := DropUi.mono_bold("// RUNNER SELECT  -  DROP-01  -  %s ON RECORD" % RosterMeta.count_word(Game.characters.size()), 13, DropUi.ACID)
	kicker.position = Vector2(DropUi.MENU_MARGIN, 84)
	add_child(kicker)

	var heading := DropUi.display("SELECT RUNNER", 84, DropUi.BONE)
	heading.position = Vector2(DropUi.MENU_MARGIN - 4, 112)
	add_child(heading)

	var note := DropUi.mono("the hatch takes one frame. choose the shell you will be wearing.", 15, DropUi.STEEL)
	note.position = Vector2(DropUi.MENU_MARGIN, 214)
	add_child(note)

	_build_card_rail()
	_build_stage()
	_build_side()
	_build_footer()

	_switch_overlay = ColorRect.new()
	_switch_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_switch_overlay.color = Color(DropUi.ACID, 0.0)
	_switch_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_switch_overlay)


func _build_card_rail() -> void:
	var rail := VBoxContainer.new()
	rail.name = "CardList"
	rail.position = Vector2(DropUi.MENU_MARGIN, 262)
	rail.custom_minimum_size = Vector2(540, 0)
	rail.add_theme_constant_override(&"separation", 10)
	add_child(rail)

	for i in Game.characters.size():
		_add_card(i, Game.characters[i], rail)

	_idle_line = DropUi.mono("STAGE  //  TURNTABLE IDLE", 11, Color(DropUi.STEEL, 0.85))
	_idle_line.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_idle_line.offset_left = -580.0
	_idle_line.offset_top = 300.0
	_idle_line.offset_right = -380.0
	_idle_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_idle_line)

	_placeholder_tag = DropUi.mono_bold("MODEL PENDING  //  CAPY-18", 11, DropUi.SAFETY_ORANGE)
	_placeholder_tag.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_placeholder_tag.offset_left = -580.0
	_placeholder_tag.offset_top = 322.0
	_placeholder_tag.offset_right = -380.0
	_placeholder_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_placeholder_tag.visible = false
	add_child(_placeholder_tag)


func _add_card(index: int, definition: CharacterDefinition, rail: VBoxContainer) -> void:
	var card := Button.new()
	card.name = "Card_%s" % definition.id
	card.theme_type_variation = &"CardButton"
	card.toggle_mode = true
	card.button_group = _group
	card.custom_minimum_size = Vector2(540, 168)
	card.focus_entered.connect(_preview.bind(definition, true))
	card.mouse_entered.connect(_preview.bind(definition, true))
	card.pressed.connect(_select.bind(definition))

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	card.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 18)
	margin.add_child(row)

	var swatch := ColorRect.new()
	swatch.color = definition.primary_color
	swatch.custom_minimum_size = Vector2(12, 0)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(swatch)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", -4)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override(&"separation", 10)
	column.add_child(top)
	top.add_child(DropUi.mono_bold(DropUi.index_string(index + 1), 13, DropUi.STEEL))
	top.add_child(DropUi.chip(definition.role, definition.primary_color, DropUi.BONE))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	top.add_child(DropUi.mono(RosterMeta.count_label(definition), 10, DropUi.STEEL))

	var name_label := DropUi.display(definition.display_name, 42, DropUi.BONE)
	column.add_child(name_label)
	column.add_child(DropUi.mono(definition.designation, 11, DropUi.STEEL))
	column.add_child(DropUi.mono(definition.tagline, 11, Color(DropUi.STEEL, 0.8)))

	rail.add_child(card)
	_cards[definition.id] = card


func _build_stage() -> void:
	var frame := Panel.new()
	frame.name = "StageFrame"
	frame.position = Vector2(760, 240)
	frame.size = Vector2(620, 580)
	frame.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.VOID, 0.5), DropUi.LINE_BRIGHT, 1, 26))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

	_stage = CharacterStage.new()
	_stage.name = "Stage"
	_stage.position = Vector2(14, 40)
	_stage.size = Vector2(592, 524)
	_stage.preview_width = 1180
	_stage.preview_height = 1310
	_stage.spin_speed = 0.42
	_stage.camera_distance = 3.15
	_stage.camera_height = 1.08
	_stage.focus_height = 0.98
	frame.add_child(_stage)

	var bay_tag := DropUi.mono_bold("BAY 01  //  HOLD", 11, DropUi.STEEL)
	bay_tag.position = Vector2(20, 16)
	frame.add_child(bay_tag)

	_preset_label = DropUi.mono("PRESET  P-04  MENU STAGE", 10, Color(DropUi.STEEL, 0.85))
	_preset_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_preset_label.offset_left = -220.0
	_preset_label.offset_top = 16.0
	_preset_label.offset_right = -20.0
	_preset_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	frame.add_child(_preset_label)

	_name = GlitchLabel.new()
	_name.position = Vector2(DropUi.MENU_MARGIN, 838)
	_name.size = Vector2(700, 76)
	_name.font_size = 66
	add_child(_name)

	_designation = DropUi.mono("KR-01 // KIRCHHOFF FRAME", 14, DropUi.STEEL)
	_designation.position = Vector2(DropUi.MENU_MARGIN + 2, 924)
	add_child(_designation)

	_tagline = DropUi.mono("heavy assault chassis. holds the line, breaks the line.", 15, DropUi.BONE)
	_tagline.position = Vector2(DropUi.MENU_MARGIN + 2, 950)
	add_child(_tagline)

	_readout = DropUi.mono("TURNTABLE  0.42 RAD/S  -  GAME PLAY  -  ARROWS  X  ROTATE", 11, Color(DropUi.STEEL, 0.8))
	_readout.position = Vector2(DropUi.MENU_MARGIN + 2, 974)
	add_child(_readout)


func _build_side() -> void:
	_loadout = LoadoutPanel.new()
	_loadout.compact = true
	_loadout.position = Vector2(1420, 240)
	_loadout.custom_minimum_size = Vector2(372, 512)
	add_child(_loadout)

	var compare := PanelContainer.new()
	compare.position = Vector2(1420, 776)
	compare.custom_minimum_size = Vector2(372, 226)
	compare.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.85), DropUi.LINE, 1, 16, Vector4(20, 14, 20, 14)))
	add_child(compare)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 4)
	compare.add_child(column)
	column.add_child(DropUi.mono_bold("FIELD NOTES", 11, DropUi.STEEL))
	var note_lines := PackedStringArray()
	for runner: CharacterDefinition in Game.characters:
		note_lines.append(RosterMeta.note(runner))
	var notes := DropUi.mono("\n".join(note_lines), 12, DropUi.BONE)
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.custom_minimum_size.x = 330
	column.add_child(notes)


func _build_footer() -> void:
	var back := Button.new()
	back.text = "◀  BACK"
	back.add_theme_font_size_override(&"font_size", 22)
	back.custom_minimum_size = Vector2(200, 56)
	back.position = Vector2(DropUi.MENU_MARGIN, 1008)
	back.pressed.connect(_back)
	add_child(back)

	var deploy := Button.new()
	deploy.text = "CONFIRM & DEPLOY  ▶"
	deploy.add_theme_font_size_override(&"font_size", 22)
	deploy.custom_minimum_size = Vector2(360, 56)
	deploy.position = Vector2(1432, 1008)
	deploy.pressed.connect(_deploy)
	add_child(deploy)

	var hints := DropUi.mono("← →  SWITCH RUNNER     ENTER  DEPLOY     ESC  BACK", 11, Color(DropUi.STEEL, 0.75))
	hints.position = Vector2(720, 1022)
	add_child(hints)


func _preview(definition: CharacterDefinition, animated := true) -> void:
	if definition == null:
		return
	_shown = definition
	_stage.set_runner(definition, animated)
	_loadout.show_runner(definition)
	_name.text = definition.display_name
	_name.color = DropUi.BONE
	_designation.text = definition.designation
	_tagline.text = definition.tagline.to_lower()
	_idle_line.text = "STAGE  //  %s" % ("IDLE  " + _stage.idle_name().to_upper() if _stage.has_idle() else "TURNTABLE IDLE")
	var card: Button = _cards.get(definition.id)
	if card:
		card.button_pressed = true
	if _placeholder_tag:
		_placeholder_tag.visible = _stage.using_placeholder()
	if animated:
		_name.pulse(0.16)
		_glitch_cut()


func _glitch_cut() -> void:
	if _switch_tween and _switch_tween.is_valid():
		_switch_tween.kill()
	var resist := 0.35 if DropSettings.reduced_glitch else 1.0
	_switch_overlay.color = Color(DropUi.ACID, 0.10 * resist)
	_switch_tween = create_tween()
	_switch_tween.tween_property(_switch_overlay, ^"color:a", 0.0, 0.18 * resist)


func _select(definition: CharacterDefinition) -> void:
	Game.select_character(definition.id)
	DropSettings.runner_id = String(definition.id)
	DropSettings.save()
	_preview(definition, true)


func _deploy() -> void:
	if _shown:
		Game.select_character(_shown.id)
		DropSettings.runner_id = String(_shown.id)
		DropSettings.save()
	ScreenNav.open_from(ScreenNav.CHARACTER_SELECT, ScreenNav.BRIEFING)


func _back() -> void:
	Game.open_main_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_left"):
		_cycle(-1)
	elif event.is_action_pressed(&"ui_right"):
		_cycle(1)


func _cycle(direction: int) -> void:
	var index := Game.characters.find(Game.selected)
	index = posmod(index + direction, Game.characters.size())
	_select(Game.characters[index])
	get_viewport().set_input_as_handled()


func _reveal() -> void:
	var boot := BootSequence.new()
	add_child(boot)
	boot.stage(_loadout, 0.06)
	boot.stage(_stage.get_parent() as Control, 0.0)
	boot.stage(_name, 0.1)
	boot.play()
