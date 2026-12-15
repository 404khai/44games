## Credits: who built SECTOR 44, what it is built on, and the licences the shipping build carries.
## Same chamfered panels and mono microtext as the rest of the shell, boot-staged in columns.
extends Control

const COLUMNS := [
	{
		"title": "PROTOCOL",
		"rows": [
			["DIRECTION", "404KHDI"],
			["DESIGN", "EXTRACTION, CLEARANCE, EXFIL"],
			["ART DIRECTION", "MARATHON GRAPHIC REALISM"],
			["PRODUCTION", "CAPY CREW"],
		],
	},
	{
		"title": "BUILD",
		"rows": [
			["ENGINE", "GODOT 4.7  -  FORWARD+"],
			["PHYSICS", "JOLT"],
			["CHARACTERS", "KILLSHOT, SENTINEL, NEUROMANCER"],
			["ENEMIES", "WARDEN CLASS  -  GUNNER, SCOUT, MARKSMAN, OFFICER"],
		],
	},
	{
		"title": "SYSTEMS",
		"rows": [
			["MODELLING", "BLENDER 5.3  -  44 ASSET KITS"],
			["LIGHTING", "FOUR PRESETS  -  P-01 .. P-04"],
			["AUDIO", "SIX BUSES  -  SYNTHESISED IN REPO"],
			["REVIEW", "OPUS AND NEON, CROSS-CHECKED"],
		],
	},
	{
		"title": "LICENCES",
		"rows": [
			["GODOT ENGINE", "MIT"],
			["SAIRA EXTRACONDENSED", "SIL OFL 1.1"],
			["SPACE MONO", "SIL OFL 1.1"],
			["BUNGIE MARATHON", "ART REFERENCE ONLY"],
		],
	},
]

var _boot: BootSequence


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	_build()
	DropUi.focus_first.call_deferred(self)


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)
	_boot = BootSequence.new()
	add_child(_boot)

	var header := DropUi.screen_header(self,
		"// CREDITS  -  SECTOR 44  -  OPERATION DROP-01",
		"CREDITS",
		"a UESC extraction protocol. built in the shell, tested on the island.",
		76)
	_boot.stage(header.kicker, 0.0)
	_boot.stage(header.note, 0.1)

	var content_y := float(header.content_y) + 6.0
	for i in COLUMNS.size():
		var column_data: Dictionary = COLUMNS[i]
		var panel := PanelContainer.new()
		panel.position = Vector2(DropUi.MENU_MARGIN + i * 420, content_y)
		panel.custom_minimum_size = Vector2(392, 392)
		panel.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.9), DropUi.LINE_BRIGHT, 1, 18, Vector4(22, 16, 22, 16)))
		add_child(panel)
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override(&"separation", 6)
		panel.add_child(stack)
		stack.add_child(DropUi.mono_bold(String(column_data.title), 11, DropUi.ACID))
		for row_data: Array in column_data.rows:
			var row := VBoxContainer.new()
			row.add_theme_constant_override(&"separation", -4)
			row.add_child(DropUi.mono(String(row_data[0]), 10, DropUi.STEEL))
			var value := DropUi.mono_bold(String(row_data[1]), 12, DropUi.BONE)
			value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			value.custom_minimum_size.x = 348
			row.add_child(value)
			stack.add_child(row)
		_boot.stage(panel, 0.14 + i * 0.07)

	var rule_y := content_y + 424.0
	var rule := ColorRect.new()
	rule.color = Color(DropUi.ACID, 0.35)
	rule.position = Vector2(DropUi.MENU_MARGIN, rule_y)
	rule.size = Vector2(1680, 1)
	add_child(rule)

	var wordmark := GlitchLabel.new()
	wordmark.text = DropUi.GAME_NAME
	wordmark.font_size = 96
	wordmark.color = Color(DropUi.BONE, 0.9)
	wordmark.position = Vector2(DropUi.MENU_MARGIN - 6, rule_y + 16.0)
	wordmark.size = Vector2(760, 116)
	add_child(wordmark)
	_boot.stage(wordmark, 0.4)

	var line := DropUi.mono("the hatch opens over the marsh. somewhere above the island, the hatch is opening.", 13, DropUi.STEEL)
	line.position = Vector2(DropUi.MENU_MARGIN, rule_y + 140.0)
	add_child(line)

	var back := Button.new()
	back.text = "◀  BACK"
	back.name = "Back"
	back.add_theme_font_size_override(&"font_size", 22)
	back.custom_minimum_size = Vector2(200, 56)
	back.position = Vector2(DropUi.MENU_MARGIN, 996)
	back.pressed.connect(ScreenNav.back)
	add_child(back)

	DropUi.footer_build(self)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		ScreenNav.back()
		get_viewport().set_input_as_handled()
