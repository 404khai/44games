## Main menu: the shell's front door (docs/style-guide.md §6). The SECTOR 44 wordmark with the glitch
## accent, numbered chamfered rows for every screen the shell owns, the active runner's strip, and a
## live runner bay on the right so the shell always shows the character the player is about to drop
## with.
extends Control

var ROWS := [
	{"label": "PLAY", "caption": "OPERATION DROP-01", "action": "play"},
	{"label": "CHARACTER SELECT", "caption": "", "action": "select"},
	{"label": "LOADOUT", "caption": "BELT AND SLINGS", "action": "loadout"},
	{"label": "SETTINGS", "caption": "SYS / AUDIO / CTRL", "action": "settings"},
	{"label": "CONTROLS", "caption": "KEYS AND PAD", "action": "controls"},
	{"label": "CREDITS", "caption": "UESC TEAM", "action": "credits"},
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
var _swatch: HBoxContainer = null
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
	if not Game.runner_chosen and DropSettings.runner_id != "" and get_tree() != null \
			and get_tree().current_scene == self:
		Game.select_character(StringName(DropSettings.runner_id))
	_build()
	_boot.play()
	if _rows.size() > 0:
		_rows[0].grab_focus()
	_apply_runner()


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)

	var header := DropUi.screen_header(self,
		"// EXTRACTION PROTOCOL  -  TAU CETI IV  -  ISLAND SECTOR 07",
		DropUi.GAME_NAME,
		"somewhere above the island, the hatch is opening.",
		168)
	_title = header.title

	var menu := VBoxContainer.new()
	menu.name = "Menu"
	menu.position = Vector2(DropUi.MENU_MARGIN + 58, float(header.content_y) + 6.0)
	menu.custom_minimum_size = Vector2(640, 0)
	menu.add_theme_constant_override(&"separation", 6)
	add_child(menu)

	var boot := BootSequence.new()
	add_child(boot)
	_boot = boot
	boot.stage(header.kicker, 0.0)
	boot.stage(header.note, 0.12)

	ROWS[1].caption = "%02d RUNNERS" % Game.characters.size()
	for i in ROWS.size():
		var row_data: Dictionary = ROWS[i]
		var button := DropMenuButton.new()
		button.index = i + 1
		button.text = row_data.label
		button.caption = row_data.caption
		button.custom_minimum_size = Vector2(640, 64)
		button.pressed.connect(_on_row.bind(StringName(row_data.action)))
		menu.add_child(button)
		_rows.append(button)
		boot.stage(button, 0.18 + i * 0.05)

	# The runner strip sits under the rows at a distance the theme decides, not a guessed number: the
	# theme's button padding is what sets a row's height, so the rows are measured once they are in.
	var rows_height := menu.get_combined_minimum_size().y
	_build_runner_strip(float(menu.position.y) + rows_height + 16.0)
	_build_bay()
	DropUi.footer_build(self)
	DropUi.footer_hint(self, "↑ ↓  SELECT     ENTER  CONFIRM     ← →  RUNNER     ESC  CLEAR")


## The active runner as one horizontal band under the rows: who is staged, their kit, their colourway,
## and the two things a player wants from it (swap the runner, deploy). The turntable on the right is
## where the runner is actually looked at, so this stays one line.
func _build_runner_strip(top: float) -> void:
	var card := PanelContainer.new()
	card.name = "RunnerCard"
	card.position = Vector2(DropUi.MENU_MARGIN, top)
	card.custom_minimum_size = Vector2(720, 92)
	card.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.92), DropUi.LINE_BRIGHT, 1, 18, Vector4(22, 12, 22, 12)))
	add_child(card)
	_boot.stage(card, 0.5)

	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	card.add_child(row)

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", -2)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	column.add_child(DropUi.mono_bold("ACTIVE RUNNER", 10, DropUi.STEEL))

	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 12)
	column.add_child(head)
	_runner_name = DropUi.display("KILLSHOT", 34, DropUi.BONE)
	head.add_child(_runner_name)
	_role_chip_holder = PanelContainer.new()
	_role_chip_holder.add_theme_stylebox_override(&"panel", DropUi.chamfer(DropUi.ACID, DropUi.ACID, 0, 6, Vector4(8, 1, 8, 1)))
	_role_chip_holder.add_child(DropUi.mono_bold("ASSAULT", 12, DropUi.VOID))
	head.add_child(_role_chip_holder)

	_runner_meta = DropUi.mono("KR-01 // KIRCHHOFF FRAME", 11, DropUi.STEEL)
	column.add_child(_runner_meta)
	_runner_weapons = DropUi.mono("BLANK SLATE V11  //  QDC LONGARM", 11, DropUi.BONE)
	column.add_child(_runner_weapons)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override(&"separation", 8)
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(actions)
	var swap := Button.new()
	swap.text = "▼  SWAP"
	swap.custom_minimum_size = Vector2(148, 40)
	swap.add_theme_font_size_override(&"font_size", 16)
	swap.pressed.connect(_on_row.bind(&"select"))
	actions.add_child(swap)
	var deploy := Button.new()
	deploy.text = "DEPLOY  ▶"
	deploy.custom_minimum_size = Vector2(148, 40)
	deploy.add_theme_font_size_override(&"font_size", 16)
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


func _apply_runner() -> void:
	var definition := Game.selected
	if definition == null:
		return
	_stage.set_runner(definition, false)
	_runner_name.text = definition.display_name
	_runner_name.add_theme_color_override(&"font_color", definition.primary_color.lightened(0.35))
	_runner_meta.text = "%s  -  %s" % [definition.designation, definition.tagline]
	_runner_weapons.text = "  //  ".join(definition.weapons)
	_bay_label.text = "RUNNER BAY  //  %s  -  STANDING BY" % definition.display_name
	var chip := DropUi.chamfer(definition.primary_color, definition.primary_color, 0, 6, Vector4(8, 1, 8, 1))
	_role_chip_holder.add_theme_stylebox_override(&"panel", chip)
	var label: Label = _role_chip_holder.get_child(0)
	label.text = definition.role
	label.add_theme_color_override(&"font_color", DropUi.BONE if definition.primary_color.get_luminance() < 0.5 else DropUi.VOID)
	if _swatch:
		for child in _swatch.get_children():
			child.queue_free()
		for color: Color in [definition.primary_color, definition.secondary_color, definition.accent_color]:
			var block := ColorRect.new()
			block.color = color
			block.custom_minimum_size = Vector2(42, 6)
			_swatch.add_child(block)


func _on_row(action: StringName) -> void:
	match action:
		&"play":
			ScreenNav.open_from(ScreenNav.MAIN_MENU, ScreenNav.BRIEFING)
		&"select":
			Game.open_character_select()
		&"loadout":
			ScreenNav.open_from(ScreenNav.MAIN_MENU, ScreenNav.LOADOUT)
		&"settings":
			ScreenNav.open_from(ScreenNav.MAIN_MENU, ScreenNav.SETTINGS)
		&"controls":
			ScreenNav.open_from(ScreenNav.MAIN_MENU, ScreenNav.CONTROLS)
		&"credits":
			ScreenNav.open_from(ScreenNav.MAIN_MENU, ScreenNav.CREDITS)
		&"quit":
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_rows[0].grab_focus()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"ui_right"):
		Game.open_character_select()
