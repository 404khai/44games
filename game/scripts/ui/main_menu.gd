## Main menu: the shell's front door (docs/style-guide.md §6). Title with the glitch accent, numbered
## chamfered rows, the active runner's card, and a live runner bay on the right so the shell always
## shows the character the player is about to drop with.
extends Control

var ROWS := [
	{"label": "PLAY", "caption": "DROP-01", "action": "play"},
	{"label": "CHARACTER SELECT", "caption": "", "action": "select"},
	{"label": "SETTINGS", "caption": "SYS / AUDIO / CTRL", "action": "settings"},
	{"label": "QUIT", "caption": "CLOSE LINK", "action": "quit"},
]

var _title: GlitchLabel
var _boot: BootSequence
var _stage: CharacterStage
var _bay_label: Label
var _rows: Array[DropMenuButton] = []
var _runner_name: Label
var _runner_meta: Label
var _runner_weapons: Label
var _swatch: HBoxContainer
var _role_chip_holder: PanelContainer
var _bay: Control


func _ready() -> void:
	# The debug entry boots past the menu: no shell, no cinematic, straight into the level.
	if Game.demo_requested():
		Game.launch_demo()
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	# Only the shell restores the saved pick. A menu instantiated as a test subject or a capture
	# must not rewrite Game.selected, or every later suite check runs against the wrong runner.
	if DropSettings.runner_id != "" and get_tree() != null and get_tree().current_scene == self:
		Game.select_character(StringName(DropSettings.runner_id))
	_build()
	_boot.play()
	if _rows.size() > 0:
		_rows[0].grab_focus()
	_apply_runner()


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)

	var kicker := DropUi.mono_bold("// EXTRACTION PROTOCOL  -  TAU CETI IV  -  ISLAND SECTOR 07", 13, DropUi.ACID)
	kicker.position = Vector2(DropUi.MENU_MARGIN, 96)
	add_child(kicker)

	_title = GlitchLabel.new()
	_title.text = "DROP"
	_title.font_size = 196
	_title.position = Vector2(DropUi.MENU_MARGIN - 8, 112)
	_title.size = Vector2(760, 214)
	add_child(_title)

	var tagline := DropUi.mono("somewhere above the island, the hatch is opening.", 17, DropUi.STEEL)
	tagline.position = Vector2(DropUi.MENU_MARGIN + 4, 340)
	add_child(tagline)

	var rule := ColorRect.new()
	rule.color = Color(DropUi.ACID, 0.5)
	rule.position = Vector2(DropUi.MENU_MARGIN + 4, 376)
	rule.size = Vector2(560, 1)
	add_child(rule)

	var menu := VBoxContainer.new()
	menu.name = "Menu"
	menu.position = Vector2(DropUi.MENU_MARGIN + 58, 404)
	menu.custom_minimum_size = Vector2(520, 0)
	menu.add_theme_constant_override(&"separation", 10)
	add_child(menu)

	var boot := BootSequence.new()
	add_child(boot)
	_boot = boot
	boot.stage(kicker, 0.0)
	boot.stage(tagline, 0.12)

	ROWS[1].caption = "%02d RUNNERS" % Game.characters.size()
	for i in ROWS.size():
		var row_data: Dictionary = ROWS[i]
		var button := DropMenuButton.new()
		button.index = i + 1
		button.text = row_data.label
		button.caption = row_data.caption
		button.custom_minimum_size = Vector2(520, 66)
		button.pressed.connect(_on_row.bind(StringName(row_data.action)))
		menu.add_child(button)
		button.index = i + 1
		_rows.append(button)
		boot.stage(button, 0.18 + i * 0.06)
	_boot = boot

	_build_runner_card()
	_build_bay()
	_build_footer()


func _build_runner_card() -> void:
	var card := PanelContainer.new()
	card.name = "RunnerCard"
	card.position = Vector2(DropUi.MENU_MARGIN, 726)
	card.custom_minimum_size = Vector2(622, 232)
	card.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.92), DropUi.LINE_BRIGHT, 1, 20, Vector4(24, 18, 24, 18)))
	add_child(card)

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 3)
	card.add_child(column)
	column.add_child(DropUi.mono_bold("ACTIVE RUNNER  //  01", 12, DropUi.STEEL))

	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 14)
	column.add_child(head)
	_runner_name = DropUi.display("KILLSHOT", 44, DropUi.BONE)
	head.add_child(_runner_name)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_role_chip_holder = PanelContainer.new()
	_role_chip_holder.add_theme_stylebox_override(&"panel", DropUi.chamfer(DropUi.ACID, DropUi.ACID, 0, 6, Vector4(8, 1, 8, 1)))
	var role_label := DropUi.mono_bold("ASSAULT", 13, DropUi.VOID)
	_role_chip_holder.add_child(role_label)
	head.add_child(_role_chip_holder)

	_runner_meta = DropUi.mono("KR-01 // KIRCHHOFF FRAME", 13, DropUi.STEEL)
	column.add_child(_runner_meta)

	_swatch = HBoxContainer.new()
	_swatch.add_theme_constant_override(&"separation", 4)
	column.add_child(_swatch)

	_runner_weapons = DropUi.mono("SIDEARM // BLANK SLATE V11", 13, DropUi.BONE)
	column.add_child(_runner_weapons)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override(&"separation", 10)
	column.add_child(actions)
	var swap := Button.new()
	swap.text = "▼  SWAP RUNNER"
	swap.theme_type_variation = &"Button"
	swap.custom_minimum_size = Vector2(0, 40)
	swap.add_theme_font_size_override(&"font_size", 18)
	swap.pressed.connect(_on_row.bind(&"select"))
	actions.add_child(swap)
	var deploy := Button.new()
	deploy.text = "DEPLOY  ▶"
	deploy.custom_minimum_size = Vector2(0, 40)
	deploy.add_theme_font_size_override(&"font_size", 18)
	deploy.pressed.connect(_on_row.bind(&"play"))
	actions.add_child(deploy)


func _build_bay() -> void:
	_bay = Control.new()
	_bay.name = "RunnerBay"
	_bay.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_bay.offset_left = -880.0
	_bay.offset_top = 84.0
	_bay.offset_right = -DropUi.MENU_MARGIN
	_bay.offset_bottom = 1010.0
	_bay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bay)

	var frame := Panel.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.VOID, 0.55), DropUi.LINE_BRIGHT, 1, 26))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bay.add_child(frame)

	_stage = CharacterStage.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.offset_left = 24.0
	_stage.offset_top = 54.0
	_stage.offset_right = -24.0
	_stage.offset_bottom = -70.0
	_stage.preview_width = 900
	_stage.preview_height = 1160
	_stage.spin_speed = 0.18
	_stage.camera_distance = 3.35
	_stage.camera_height = 1.15
	_stage.focus_height = 1.0
	_bay.add_child(_stage)

	_bay_label = DropUi.mono_bold("RUNNER BAY  //  01  -  STANDING BY", 12, DropUi.STEEL)
	_bay_label.position = Vector2(26, 22)
	_bay.add_child(_bay_label)

	var readout := DropUi.mono("TURNTABLE  0.18 RAD/S", 11, Color(DropUi.STEEL, 0.8))
	readout.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	readout.offset_left = 26.0
	readout.offset_top = -44.0
	_bay.add_child(readout)

	var gear := DropUi.mono("KIT  //  FIELD LOADOUT  -  NO ATTACHMENTS", 11, Color(DropUi.STEEL, 0.8))
	gear.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	gear.offset_right = -26.0
	gear.offset_top = -44.0
	gear.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bay.add_child(gear)


func _build_footer() -> void:
	var build := DropUi.mono("UESC  //  BUILD 0.7.2  -  44G/UI", 11, Color(DropUi.STEEL, 0.7))
	build.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	build.offset_left = DropUi.MENU_MARGIN
	build.offset_top = -44.0
	add_child(build)

	var hints := DropUi.mono("↑ ↓  SELECT     ENTER  CONFIRM     ← →  RUNNER", 11, Color(DropUi.STEEL, 0.7))
	hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hints.offset_right = -DropUi.MENU_MARGIN
	hints.offset_top = -44.0
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(hints)


func _apply_runner() -> void:
	var definition := Game.selected
	if definition == null:
		return
	_stage.set_runner(definition, false)
	_runner_name.text = definition.display_name
	_runner_name.add_theme_color_override(&"font_color", definition.primary_color.lightened(0.35))
	_runner_meta.text = "%s  -  %s" % [definition.designation, definition.tagline]
	_runner_weapons.text = "\n".join(definition.weapons)
	_bay_label.text = "RUNNER BAY  //  %s  -  STANDING BY" % definition.display_name
	var chip := DropUi.chamfer(definition.primary_color, definition.primary_color, 0, 6, Vector4(8, 1, 8, 1))
	_role_chip_holder.add_theme_stylebox_override(&"panel", chip)
	var label: Label = _role_chip_holder.get_child(0)
	label.text = definition.role
	label.add_theme_color_override(&"font_color", DropUi.BONE if definition.primary_color.get_luminance() < 0.5 else DropUi.VOID)
	for child in _swatch.get_children():
		child.queue_free()
	for color: Color in [definition.primary_color, definition.secondary_color, definition.accent_color]:
		var block := ColorRect.new()
		block.color = color
		block.custom_minimum_size = Vector2(46, 8)
		_swatch.add_child(block)


func _on_row(action: StringName) -> void:
	match action:
		&"play":
			ScreenNav.open_from(ScreenNav.MAIN_MENU, ScreenNav.BRIEFING)
		&"select":
			Game.open_character_select()
		&"settings":
			ScreenNav.open_from(ScreenNav.MAIN_MENU, ScreenNav.SETTINGS)
		&"quit":
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_rows[0].grab_focus()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"ui_right"):
		Game.open_character_select()
