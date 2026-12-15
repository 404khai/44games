## Mission briefing (DROP-01): the objective hook list in the shell's language, the deployment
## package for the selected runner, and the graphics preset the mission will open under.
extends Control

const HOOKS := [
	{
		"code": "01", "label": "DROP", "state": "ENTRY",
		"line": "the hatch opens 400 m over the marsh. freefall, then land inside the channel.",
		"meta": "ZONE  //  APPROACH",
	},
	{
		"code": "02", "label": "ENTER", "state": "ACCESS",
		"line": "cross the treeline into the hull-white facility, below the fog line.",
		"meta": "ZONE  //  PERIMETER",
	},
	{
		"code": "03", "label": "CLEARANCE", "state": "GATED",
		"line": "the sector is sealed. take down an ID carrier and lift the CAPTAIN chip.",
		"meta": "ITEM  //  ID CHIP",
	},
	{
		"code": "04", "label": "RECOVER", "state": "PRIMARY",
		"line": "go down two levels and extract the cyclops device from the armory.",
		"meta": "ITEM  //  CYCLOPS",
	},
	{
		"code": "05", "label": "EXTRACT", "state": "EXFIL",
		"line": "carry it up and out. hold the extraction point until the birds come in.",
		"meta": "ZONE  //  PAD",
	},
]

var _stage: CharacterStage
var _runner_name: Label
var _runner_meta: Label
var _preset_label: Label
var _boot: BootSequence
var _hooks_box: VBoxContainer


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	_build()
	_apply()
	_boot.play()
	DropUi.focus_first.call_deferred(self)


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)

	var header := DropUi.screen_header(self,
		"// MISSION BRIEFING  -  %s  -  ISLAND SECTOR 07" % DropUi.OPERATION,
		"THE FACILITY UNDER THE MARSH",
		"objective hooks, in order. the sector gate will not open without a captain's chip.",
		76)

	_hooks_box = VBoxContainer.new()
	_hooks_box.position = Vector2(DropUi.MENU_MARGIN, float(header.content_y))
	_hooks_box.custom_minimum_size = Vector2(1060, 0)
	_hooks_box.add_theme_constant_override(&"separation", 8)
	add_child(_hooks_box)

	_boot = BootSequence.new()
	add_child(_boot)

	for i in HOOKS.size():
		var hook: Dictionary = HOOKS[i]
		var row := _hook_row(hook)
		_hooks_box.add_child(row)
		_boot.stage(row, 0.05 + i * 0.05)

	_build_package(float(header.content_y))
	_build_mission_band(float(header.content_y) + 524.0)
	_build_footer()


func _hook_row(hook: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(1060, 96)
	var fill := Color(DropUi.PANEL, 0.9)
	if String(hook.state) == "PRIMARY":
		fill = Color("#141a0b")
	card.add_theme_stylebox_override(&"panel", DropUi.chamfer(fill, DropUi.LINE_BRIGHT, 1, 16, Vector4(18, 12, 18, 12)))

	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 18)
	card.add_child(row)

	var code := DropUi.display(String(hook.code), 46, Color(DropUi.ACID, 0.9))
	code.custom_minimum_size.x = 62.0
	row.add_child(code)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", -2)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(stack)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override(&"separation", 12)
	stack.add_child(title_row)
	title_row.add_child(DropUi.display(String(hook.label), 30, DropUi.BONE))
	var state_text := String(hook.state)
	var chip_tint := DropUi.ACID if state_text == "PRIMARY" else DropUi.STEEL
	title_row.add_child(DropUi.outline_chip(state_text, chip_tint, chip_tint))
	stack.add_child(DropUi.mono(String(hook.line), 13, DropUi.BONE))

	var meta := DropUi.mono(String(hook.meta), 11, DropUi.STEEL)
	meta.custom_minimum_size.x = 190.0
	meta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(meta)
	return card


func _build_package(content_y: float) -> void:
	var package := PanelContainer.new()
	package.position = Vector2(1240, content_y)
	package.custom_minimum_size = Vector2(552, 0)
	package.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.92), DropUi.LINE_BRIGHT, 1, 22, Vector4(22, 18, 22, 18)))
	add_child(package)
	_boot.stage(package, 0.1)

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 6)
	package.add_child(column)
	column.add_child(DropUi.mono_bold("DEPLOYMENT PACKAGE  //  D-01", 12, DropUi.STEEL))

	_runner_name = DropUi.display("KILLSHOT", 52, DropUi.BONE)
	column.add_child(_runner_name)
	_runner_meta = DropUi.mono("KR-01 // KIRCHOFF FRAME", 12, DropUi.STEEL)
	column.add_child(_runner_meta)

	var stage_holder := PanelContainer.new()
	stage_holder.custom_minimum_size = Vector2(0, 360)
	stage_holder.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.VOID, 0.6), DropUi.LINE, 1, 20))
	column.add_child(stage_holder)
	_stage = CharacterStage.new()
	_stage.preview_width = 1040
	_stage.preview_height = 720
	_stage.spin_speed = 0.3
	_stage.camera_distance = 3.9
	_stage.camera_height = 1.0
	_stage.custom_minimum_size = Vector2(0, 356)
	stage_holder.add_child(_stage)

	var facts := GridContainer.new()
	facts.columns = 2
	facts.add_theme_constant_override(&"h_separation", 24)
	facts.add_theme_constant_override(&"v_separation", 4)
	column.add_child(facts)
	for entry in [
		["ORBIT", "4 HOURS"],
		["HOSTILES", "4 WARDEN CLASS + 1 OFFICER"],
		["CLEARANCE", "CAPTAIN CHIP  -  GATED"],
		["PRIMARY", "CYCLOPS DEVICE, ARMORY B2"],
		["EXFIL", "PAD 02  -  ACID FLARE"],
		["SECTOR", "07  //  ISLAND UNDER THE MARSH"],
	]:
		facts.add_child(DropUi.mono(String(entry[0]), 10, DropUi.STEEL))
		facts.add_child(DropUi.mono_bold(String(entry[1]), 12, DropUi.BONE))

	_preset_label = DropUi.mono("PRESET  P-01  //  EXTERIOR HAZE", 10, DropUi.ACID)
	column.add_child(_preset_label)
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(0, 6)
	column.add_child(tail)


## The band under the hooks: the three facts a runner checks before the hatch opens. It also fills
## the column, so the briefing does not read as a list that ran out of content.
func _build_mission_band(y: float) -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(DropUi.MENU_MARGIN, y)
	row.add_theme_constant_override(&"separation", 12)
	add_child(row)
	for entry in [
		["AUTHORISED BY", "UESC CONTROL  //  CHANNEL 07"],
		["WINDOW", "04:00 ORBIT  -  STORM FRONT PASSING"],
		["PAYLOAD", "CYCLOPS DEVICE  -  118 KG  -  TWO HANDS"],
	]:
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(344, 64)
		card.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.8), DropUi.LINE, 1, 12, Vector4(16, 10, 16, 10)))
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override(&"separation", -2)
		card.add_child(stack)
		stack.add_child(DropUi.mono(String(entry[0]), 10, DropUi.STEEL))
		stack.add_child(DropUi.mono_bold(String(entry[1]), 11, DropUi.BONE))
		row.add_child(card)


func _build_footer() -> void:
	var back := Button.new()
	back.text = "◀  BACK"
	back.name = "Back"
	back.add_theme_font_size_override(&"font_size", 22)
	back.custom_minimum_size = Vector2(200, 58)
	back.position = Vector2(DropUi.MENU_MARGIN, 992)
	back.pressed.connect(ScreenNav.back)
	add_child(back)
	_boot.stage(back, 0.3)

	var swap := Button.new()
	swap.text = "CHANGE RUNNER"
	swap.add_theme_font_size_override(&"font_size", 22)
	swap.custom_minimum_size = Vector2(280, 58)
	swap.position = Vector2(360, 992)
	swap.pressed.connect(Game.open_character_select)
	add_child(swap)

	var deploy := Button.new()
	deploy.name = "Deploy"
	deploy.text = "BEGIN DEPLOYMENT  ▶"
	deploy.add_theme_font_size_override(&"font_size", 24)
	deploy.custom_minimum_size = Vector2(420, 58)
	deploy.position = Vector2(1372, 992)
	deploy.pressed.connect(_begin)
	add_child(deploy)

	var quit := Button.new()
	quit.name = "Quit"
	quit.text = "QUIT"
	quit.add_theme_font_size_override(&"font_size", 22)
	quit.custom_minimum_size = Vector2(180, 58)
	quit.position = Vector2(660, 992)
	quit.pressed.connect(get_tree().quit)
	add_child(quit)


func _apply() -> void:
	var definition := Game.selected
	if definition == null:
		return
	_stage.set_runner(definition, false)
	_runner_name.text = definition.display_name
	_runner_name.add_theme_color_override(&"font_color", definition.primary_color.lightened(0.35))
	_runner_meta.text = "%s  -  %s" % [definition.designation, definition.role]
	var preset: Dictionary = DropSettings.PRESETS[DropSettings.graphics_preset]
	_preset_label.text = "PRESET  %s  //  %s" % [preset.code, preset.name]


## Deployment: the chosen runner carries through the opening sequence into the level.
func _begin() -> void:
	if Game.selected:
		DropSettings.runner_id = String(Game.selected.id)
		DropSettings.save()
	ScreenNav.return_path = ScreenNav.BRIEFING
	Game.play_from_briefing()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		ScreenNav.back()
		get_viewport().set_input_as_handled()
