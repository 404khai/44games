## Pause overlay: pauses the tree, frees the mouse, and hosts the loadout and settings panels in place
## so a player never has to leave the mission to change a bind or check the belt.
extends CanvasLayer

signal resumed

var _root: Control
var _dim: ColorRect
var _menu_column: VBoxContainer
var _rows: Array[DropMenuButton] = []
var _panel_host: Control
var _stage: CharacterStage
var _runner_name: Label
var _runner_meta: Label
var _clock: Label
var _restart_button: DropMenuButton
var _checkpoint := ""
var _view: StringName = &"menu"
var _settings: SettingsPanel
var _loadout: LoadoutPanel
var _runner_block: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	visible = false
	add_to_group(&"pause_overlay")
	_build()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	_dim = ColorRect.new()
	_dim.color = Color(DropUi.VOID, 0.62)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dim)

	# Keep the paused mission visible behind the overlay: the shell's grid sits at 55 % so the
	# world still reads, and the dim does the rest.
	var backdrop := DropUi.build_backdrop(_root, true)
	backdrop.modulate.a = 0.55

	var kicker := DropUi.mono_bold("// MISSION PAUSED  -  OPERATION DROP-01  -  LINK HELD", 13, DropUi.ACID)
	kicker.position = Vector2(DropUi.MENU_MARGIN, 84)
	_root.add_child(kicker)
	var heading := DropUi.display("PAUSED", 96, DropUi.BONE)
	heading.position = Vector2(DropUi.MENU_MARGIN - 4, 104)
	_root.add_child(heading)

	_menu_column = VBoxContainer.new()
	_menu_column.position = Vector2(DropUi.MENU_MARGIN + 58, 260)
	_menu_column.custom_minimum_size = Vector2(420, 0)
	_menu_column.add_theme_constant_override(&"separation", 8)
	_root.add_child(_menu_column)

	var rows := [
		{"label": "RESUME", "caption": "ESC", "action": &"resume"},
		{"label": "RESTART", "caption": "CHECKPOINT", "action": &"restart"},
		{"label": "LOADOUT", "caption": "BELT", "action": &"loadout"},
		{"label": "SETTINGS", "caption": "SYS", "action": &"settings"},
		{"label": "MAIN MENU", "caption": "ABORT", "action": &"menu"},
		{"label": "QUIT", "caption": "CLOSE", "action": &"quit"},
	]
	for i in rows.size():
		var button := DropMenuButton.new()
		button.index = i + 1
		button.text = rows[i].label
		button.caption = rows[i].caption
		button.custom_minimum_size = Vector2(420, 60)
		button.pressed.connect(_on_row.bind(rows[i].action))
		_menu_column.add_child(button)
		_rows.append(button)
		if rows[i].action == &"restart":
			_restart_button = button

	# The runner block lives under the turntable, not under the rows: the menu can gain a row without
	# the block covering it, and the right column had the room.
	_build_runner_block()

	_panel_host = Control.new()
	_panel_host.name = "PanelHost"
	_panel_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_host.visible = false
	_root.add_child(_panel_host)

	# Runner bay behind the panels, hidden while a sub-panel is open.
	_stage = CharacterStage.new()
	_stage.name = "Stage"
	_stage.position = Vector2(920, 150)
	_stage.size = Vector2(560, 700)
	_stage.preview_width = 1120
	_stage.preview_height = 1400
	_stage.spin_speed = 0.12
	_stage.camera_distance = 3.4
	_stage.camera_height = 1.15
	_root.add_child(_stage)


## Names the checkpoint the RESTART row goes back to. The mission banks a checkpoint on every cleared
## hook and tells the overlay, so the row says where it will put the runner back.
func set_checkpoint(tag: String) -> void:
	_checkpoint = tag
	if _restart_button and is_instance_valid(_restart_button):
		_restart_button.caption = "CHECKPOINT  //  %s" % tag.to_upper() if tag != "" else "CHECKPOINT"


func _build_runner_block() -> void:
	var panel := PanelContainer.new()
	_runner_block = panel
	panel.position = Vector2(920, 872)
	panel.custom_minimum_size = Vector2(560, 156)
	panel.add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.PANEL, 0.9), DropUi.LINE_BRIGHT, 1, 18, Vector4(20, 16, 20, 16)))
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 3)
	panel.add_child(column)
	column.add_child(DropUi.mono_bold("ACTIVE RUNNER", 11, DropUi.STEEL))
	_runner_name = DropUi.display("KILLSHOT", 40, DropUi.BONE)
	column.add_child(_runner_name)
	_runner_meta = DropUi.mono("KR-01 // KIRCHHOFF FRAME", 11, DropUi.STEEL)
	column.add_child(_runner_meta)
	_clock = DropUi.mono("MISSION TIME  00:00", 12, DropUi.BONE)
	column.add_child(_clock)
	var hints := DropUi.mono("↑ ↓  SELECT     ENTER  CONFIRM     ESC  RESUME", 11, Color(DropUi.STEEL, 0.8))
	column.add_child(hints)


func _apply_runner() -> void:
	var definition := Game.selected
	if definition == null:
		return
	_runner_name.text = definition.display_name
	_runner_name.add_theme_color_override(&"font_color", definition.primary_color.lightened(0.35))
	_runner_meta.text = "%s  -  %s" % [definition.designation, definition.role]
	_stage.set_runner(definition, false)


func open() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_menu()
	_apply_runner()
	_rows[0].grab_focus()


func close() -> void:
	visible = false
	_view = &"menu"
	_clear_panel()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	resumed.emit()


func _clear_panel() -> void:
	_panel_host.visible = false
	for child in _panel_host.get_children():
		child.queue_free()
	_settings = null
	_loadout = null
	_menu_column.visible = true
	_stage.visible = true
	if _runner_block:
		_runner_block.visible = true


func _show_menu() -> void:
	_view = &"menu"
	_clear_panel()
	_rows[0].grab_focus()


func _open_loadout() -> void:
	_view = &"loadout"
	_clear_panel()
	_menu_column.visible = false
	_stage.visible = false
	if _runner_block:
		_runner_block.visible = false
	_panel_host.visible = true
	_loadout = LoadoutPanel.new()
	_loadout.position = Vector2(DropUi.MENU_MARGIN, 250)
	_loadout.custom_minimum_size = Vector2(700, 720)
	_loadout.show_runner(Game.selected)
	_panel_host.add_child(_loadout)
	var back := Button.new()
	back.text = "◀  BACK"
	back.add_theme_font_size_override(&"font_size", 22)
	back.custom_minimum_size = Vector2(180, 52)
	back.position = Vector2(1600, 960)
	back.pressed.connect(_show_menu)
	_panel_host.add_child(back)


func _open_settings() -> void:
	_view = &"settings"
	_clear_panel()
	_menu_column.visible = false
	_stage.visible = false
	if _runner_block:
		_runner_block.visible = false
	_panel_host.visible = true
	_settings = SettingsPanel.new()
	_settings.position = Vector2(80, 60)
	_settings.size = Vector2(1760, 920)
	_settings.back_requested.connect(_show_menu)
	_panel_host.add_child(_settings)


func _on_row(action: StringName) -> void:
	match action:
		&"resume":
			close()
		&"restart":
			_restart()
		&"loadout":
			_open_loadout()
		&"settings":
			_open_settings()
		&"menu":
			close()
			ScreenNav.go(ScreenNav.MAIN_MENU)
		&"quit":
			get_tree().quit()


## Restart from the last checkpoint: the mission director owns the respawn point and the objective
## state, so the reload keeps both instead of starting the level from the top.
func _restart() -> void:
	var director := MissionDirector.find(self)
	close()
	if director:
		director.restart()
		return
	var tree := get_tree()
	tree.paused = false
	tree.reload_current_scene()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"pause"):
		if _view == &"menu":
			close()
		else:
			_show_menu()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel"):
		if _view == &"menu":
			close()
		else:
			_show_menu()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible and _clock and is_instance_valid(_clock):
		var hud := get_tree().get_first_node_in_group(&"runner_hud")
		if hud and hud.has_method(&"mission_time"):
			_clock.text = "MISSION TIME  %s" % DropUi.time_string(hud.call(&"mission_time"))


## Test hook: which panel the overlay is showing right now.
func view() -> StringName:
	return _view
