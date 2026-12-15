## Controls and help: the whole input map as the game actually binds it, keyboard and controller side
## by side, plus the movement verbs the shell does not have a key for (parkour, takedowns, the deck).
## Rebinding lives in Settings → Controls; this screen is the reference and links there.
extends Control

var _columns: VBoxContainer


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	_build()
	DropUi.focus_first.call_deferred(self)


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)

	var header := DropUi.screen_header(self,
		"// FIELD MANUAL  -  SECTOR 44  -  INPUT AND MOVEMENT",
		"CONTROLS",
		"what the shell listens for. rebind any of it in settings, on keyboard, mouse or pad.",
		76)
	var content_y := float(header.content_y)

	var boot := BootSequence.new()
	add_child(boot)
	boot.stage(header.kicker, 0.0)
	boot.stage(header.note, 0.1)

	_columns = VBoxContainer.new()
	_columns.position = Vector2(DropUi.MENU_MARGIN, content_y + 4.0)
	_columns.custom_minimum_size = Vector2(1080, 0)
	_columns.add_theme_constant_override(&"separation", 4)
	add_child(_columns)

	for group: Dictionary in DropSettings.BIND_GROUPS:
		_columns.add_child(_group_header(String(group.name)))
		for entry: Dictionary in group.actions:
			var action := StringName(entry.action)
			_columns.add_child(_bind_line(String(entry.label), DropSettings.key_bind_text(action),
				DropSettings.pad_bind_text(action), DropSettings.has_conflict(action)))

	var moves := PanelContainer.new()
	moves.position = Vector2(DropUi.MENU_MARGIN + 1120, content_y + 4.0)
	moves.custom_minimum_size = Vector2(560, 560)
	moves.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.9), DropUi.LINE_BRIGHT, 1, 20, Vector4(22, 16, 22, 16)))
	add_child(moves)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 4)
	moves.add_child(stack)
	stack.add_child(DropUi.mono_bold("CONTEXTUAL VERBS", 11, DropUi.ACID))
	stack.add_child(DropUi.mono("taken from the same action, by what the runner is doing:", 11, DropUi.STEEL))
	for line in [
		["JUMP AT A LEDGE", "mantle, up to 2.35 m"],
		["JUMP AT A RAILING", "hurdle or speed vault"],
		["JUMP AT A CRATE", "crate vault, up to 1.45 m"],
		["JUMP AT A WINDOW", "window dive"],
		["HOLD JUMP", "thruster burst, 8 m of gap"],
		["ATTACK FROM BEHIND", "takedown, ID carrier first"],
		["INTERACT ON A DOOR", "hold to seal or open"],
		["SWAP ON A BODY", "lift the chip, then the gate"],
	]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		var key := DropUi.mono(String(line[0]), 11, DropUi.BONE)
		key.custom_minimum_size.x = 230.0
		row.add_child(key)
		row.add_child(DropUi.mono(String(line[1]), 11, DropUi.STEEL))
		stack.add_child(row)

	stack.add_child(DropUi.mono("", 6, DropUi.STEEL))
	stack.add_child(DropUi.mono_bold("SHELL NAVIGATION", 11, DropUi.ACID))
	for line in [
		["MOUSE / PAD STICK", "move the focus ring"],
		["ENTER / PAD A", "confirm"],
		["ESC / PAD B", "back out of any screen"],
		["LEFT RIGHT", "switch the highlighted value"],
		["TAB", "next field"],
	]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		var key := DropUi.mono(String(line[0]), 11, DropUi.BONE)
		key.custom_minimum_size.x = 230.0
		row.add_child(key)
		row.add_child(DropUi.mono(String(line[1]), 11, DropUi.STEEL))
		stack.add_child(row)

	# Vertical order of the last four rows is chosen so the two columns end level at 1080p.
	var back := Button.new()
	back.text = "◀  BACK"
	back.name = "Back"
	back.add_theme_font_size_override(&"font_size", 22)
	back.custom_minimum_size = Vector2(200, 56)
	back.position = Vector2(DropUi.MENU_MARGIN, 996)
	back.pressed.connect(ScreenNav.back)
	add_child(back)

	var rebind := Button.new()
	rebind.text = "REBIND IN SETTINGS  ▶"
	rebind.add_theme_font_size_override(&"font_size", 22)
	rebind.custom_minimum_size = Vector2(380, 56)
	rebind.position = Vector2(1460, 996)
	rebind.pressed.connect(func() -> void:
		ScreenNav.return_path = ScreenNav.CONTROLS
		ScreenNav.go(ScreenNav.SETTINGS))
	add_child(rebind)

	var reset := Button.new()
	reset.text = "RESTORE DEFAULT BINDS"
	reset.add_theme_font_size_override(&"font_size", 18)
	reset.custom_minimum_size = Vector2(320, 56)
	reset.position = Vector2(1120, 996)
	reset.pressed.connect(func() -> void:
		DropSettings.restore_defaults()
		get_tree().reload_current_scene())
	add_child(reset)

	DropUi.footer_build(self)


func _group_header(title: String) -> Control:
	var block := VBoxContainer.new()
	block.add_theme_constant_override(&"separation", 2)
	var label := DropUi.mono_bold(title, 11, DropUi.ACID)
	label.custom_minimum_size = Vector2(0, 18)
	block.add_child(label)
	var rule := ColorRect.new()
	rule.color = Color(DropUi.LINE, 0.9)
	rule.custom_minimum_size = Vector2(0, 1)
	block.add_child(rule)
	return block


func _bind_line(label: String, key_text: String, pad_text: String, conflict: bool) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(1080, 32)
	row.add_theme_constant_override(&"separation", 12)
	var name_label := DropUi.mono(label, 13, DropUi.BONE)
	name_label.custom_minimum_size.x = 380.0
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)
	var key := DropUi.mono(key_text, 13, DropUi.STEEL if key_text != "--" else DropUi.TEXT_OFF)
	key.custom_minimum_size.x = 180.0
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(key)
	var pad := DropUi.mono(pad_text, 13, DropUi.STEEL if pad_text != "--" else DropUi.TEXT_OFF)
	pad.custom_minimum_size.x = 180.0
	pad.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(pad)
	if conflict:
		row.add_child(DropUi.mono_bold("CONFLICT", 11, DropUi.SIGNAL_RED))
	return row


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		ScreenNav.back()
		get_viewport().set_input_as_handled()
