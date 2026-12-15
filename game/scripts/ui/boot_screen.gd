## Boot screen: the first thing the shell shows. The SECTOR 44 wordmark comes up with the boot log,
## then the screen holds on "press any key" and hands off to the first-boot setup (fresh install) or
## straight to the main menu. Any key, a controller button or a click advances it.
extends Control

const LOG_LINES := [
	["UESC SHELL", "0.7.4  -  SECTOR 44"],
	["AUDIO BUSES", "MASTER / MUSIC / SFX / UI / AMBIENCE / VOICE"],
	["LIGHTING PRESETS", "4 LOADED  -  P0-1 .. P-04"],
	["RUNNER REGISTRY", "3 FRAMES ON RECORD"],
	["LINK", "TAU CETI IV  //  ISLAND SECTOR 07"],
]

var _log: VBoxContainer
var _prompt: Label
var _bar: ProgressBar
var _boot: BootSequence
var _ready_to_advance := false
var _progress := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DropSettings.ensure_loaded()
	_build()
	_boot.play()
	get_tree().create_timer(1.9).timeout.connect(func() -> void:
		_ready_to_advance = true
		_prompt.visible = true)


func _build() -> void:
	DropUi.build_backdrop(self)
	DropUi.build_corner_marks(self)
	_boot = BootSequence.new()
	add_child(_boot)

	var kicker := DropUi.mono_bold("// UESC SHELL  -  COLD START", 13, DropUi.ACID)
	kicker.position = Vector2(DropUi.MENU_MARGIN, 140)
	add_child(kicker)
	_boot.stage(kicker, 0.0)

	var mark := GlitchLabel.new()
	mark.text = DropUi.GAME_NAME
	mark.font_size = 128
	mark.color = DropUi.BONE
	mark.position = Vector2(DropUi.MENU_MARGIN - 6, 176)
	mark.size = Vector2(1100, 154)
	add_child(mark)
	_boot.stage(mark, 0.08)

	var sub := DropUi.mono("extraction protocol  //  tau ceti iv  //  the island under the marsh", 15, DropUi.STEEL)
	sub.position = Vector2(DropUi.MENU_MARGIN, 344)
	add_child(sub)
	_boot.stage(sub, 0.16)

	var rule := ColorRect.new()
	rule.color = Color(DropUi.ACID, 0.45)
	rule.position = Vector2(DropUi.MENU_MARGIN, 380)
	rule.size = Vector2(680, 1)
	add_child(rule)
	_boot.stage(rule, 0.18)

	var log_panel := PanelContainer.new()
	log_panel.name = "BootLog"
	log_panel.position = Vector2(DropUi.MENU_MARGIN, 404)
	log_panel.custom_minimum_size = Vector2(800, 0)
	log_panel.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.72), DropUi.LINE, 1, 16, Vector4(20, 16, 20, 16)))
	add_child(log_panel)
	_log = VBoxContainer.new()
	_log.custom_minimum_size = Vector2(760, 0)
	_log.add_theme_constant_override(&"separation", 2)
	log_panel.add_child(_log)
	for i in LOG_LINES.size():
		var pair: Array = LOG_LINES[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 16)
		var key := DropUi.mono(String(pair[0]), 12, DropUi.STEEL)
		key.custom_minimum_size.x = 190.0
		row.add_child(key)
		row.add_child(DropUi.mono_bold(String(pair[1]), 12, DropUi.BONE))
		_log.add_child(row)
		_boot.stage(row, 0.26 + i * 0.14)

	var bar_box := VBoxContainer.new()
	bar_box.name = "BootBarBox"
	bar_box.position = Vector2(DropUi.MENU_MARGIN, 664)
	bar_box.custom_minimum_size = Vector2(680, 0)
	bar_box.add_theme_constant_override(&"separation", 4)
	add_child(bar_box)
	_bar = ProgressBar.new()
	_bar.name = "BootBar"
	DropUi.apply_bar(_bar, DropUi.ACID, 6)
	_bar.value = 100.0
	bar_box.add_child(_bar)
	_boot.stage(bar_box, 0.2)

	_prompt = DropUi.mono_bold("PRESS ANY KEY  //  CLICK TO CONTINUE", 14, DropUi.ACID)
	_prompt.position = Vector2(DropUi.MENU_MARGIN, 706)
	_prompt.visible = false
	add_child(_prompt)

	# Right column: the runner registry, so the boot screen already shows the product's cast.
	var rail := VBoxContainer.new()
	rail.position = Vector2(1000, 404)
	rail.custom_minimum_size = Vector2(620, 0)
	rail.add_theme_constant_override(&"separation", 10)
	add_child(rail)
	rail.add_child(DropUi.mono_bold("RUNNER REGISTRY", 11, DropUi.STEEL))
	for i in Game.characters.size():
		var definition: CharacterDefinition = Game.characters[i]
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(620, 74)
		card.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.85), DropUi.LINE, 1, 14, Vector4(16, 8, 16, 8)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 14)
		card.add_child(row)
		var swatch := ColorRect.new()
		swatch.color = definition.primary_color
		swatch.custom_minimum_size = Vector2(6, 0)
		row.add_child(swatch)
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override(&"separation", -4)
		stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(stack)
		stack.add_child(DropUi.display(definition.display_name, 30, DropUi.BONE))
		stack.add_child(DropUi.mono("%s  //  %s" % [definition.designation, definition.role], 10, DropUi.STEEL))
		row.add_child(DropUi.mono(DropUi.index_string(i + 1), 12, DropUi.ACID))
		rail.add_child(card)
		_boot.stage(card, 0.3 + i * 0.08)

	DropUi.footer_build(self)


func _process(delta: float) -> void:
	if _progress < 1.0:
		_progress = minf(_progress + delta / 1.4, 1.0)
		if _bar:
			_bar.value = _progress * 100.0


func _advance() -> void:
	if not _ready_to_advance:
		_ready_to_advance = true
		_prompt.visible = true
		_boot.skip()
		return
	ScreenNav.go(next_route())


## Where the boot hands off: first-boot setup on a fresh profile, the shell after that.
func next_route() -> String:
	return ScreenNav.MAIN_MENU if DropSettings.first_boot_done else ScreenNav.FIRST_BOOT


func _unhandled_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventJoypadButton and event.pressed) \
		or event.is_action_pressed(&"ui_accept")
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	_advance()


## Test hook: shows the boot finished and the prompt is live, without waiting on the timer.
func ready_to_advance() -> bool:
	return _ready_to_advance


## Test hook: finish the boot log animation immediately.
func finish_boot() -> void:
	_ready_to_advance = true
	_prompt.visible = true
	_boot.skip()
