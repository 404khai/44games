## The shared HUD both runners and the mission use, in the SECTOR 44 interface language
## (docs/style-guide.md §6.2). Gameplay never mutates nodes here: it emits signals, and the HUD
## binds to them with bind(source). See game/ui/README.md for the signal contract.
##
## Direct setters exist for tests and for screens (mission results, briefing) that need to paint a
## static HUD state, but production gameplay should use the signals.
class_name RunnerHud
extends Control

signal interact_prompt_clicked
signal waypoint_reached(id: String)

const VIGNETTE_SHADER := preload("res://ui/shaders/damage_vignette.gdshader")

## Every signal gameplay may emit at this HUD (see game/ui/README.md).
const _SIGNAL_HANDLERS: Array[StringName] = [
	&"vitals_changed", &"shield_changed", &"ammo_changed", &"weapon_changed",
	&"objective_set", &"objective_state_changed", &"objectives_cleared",
	&"interact_changed", &"interact_progress", &"carry_changed", &"extraction_changed",
	&"belt_changed", &"callout", &"markers_changed", &"zone_changed", &"hud_state_changed",
	&"mission_time_changed", &"bandwidth_changed", &"tool_state_changed",
	&"quickhacks_changed", &"trace_changed", &"target_changed", &"prompts_changed",
	&"cloak_changed", &"network_changed", &"hit_registered", &"damage_taken",
	&"vision_changed", &"scan_changed", &"scan_state_changed",
]

var skin: HudSkin
var definition: CharacterDefinition
var player: ThirdPersonCharacter
var hud_state: StringName = &"contained"
var objectives: Array[Dictionary] = []
var tracked: Array[Dictionary] = []
var tracked_threats: Array[Dictionary] = []

var _bound: Array[Object] = []
var _ammo_source: Node
var _mission_time := 0.0
var _clock_external := false
var _blur: MotionBlur
var _vignette_amount := 0.0
var _vignette_target := 0.0
var _extraction_progress := 0.0
var _extraction_active := false
var _carry_active := false
var _interact_hold := 0.0
var _interact_progress := 0.0
var _magazines := 0
var _rounds := 0
var _magazine_size := 0
var _weapon_kind: StringName = &"gun"
var _bandwidth := 0
var _bandwidth_max := 12
var _tools: Array[StringName] = [&"sight", &"deck", &"tablet"]
var _tool_ready: Array[bool] = [true, true, true]

# --- Nodes ---------------------------------------------------------------------
var _scale: Control
var _crosshair: Crosshair
var _vitals: HudVitals
var _compass: HudCompass
var _belt: HudBelt
var _subtitles: HudSubtitles
var _zone_label: Label
var _zone_sub: Label
var _clock: Label
var _state_panel: HudStatePanel
var _carry_banner: Control
var _carry_label: Label
var _objective_header: Label
var _objective_rows: VBoxContainer
var _runner_name: Label
var _health_number: Label
var _weapon_name: Label
var _ammo_label: Label
var _ammo_pips: Control
var _tools_row: HBoxContainer
var _tool_chips: Array[PanelContainer] = []
var _tool_labels: Array[Label] = []
var _reserve_label: Label
var _interact_root: Control
var _interact_text: Label
var _interact_bar: ProgressBar
var _extraction_root: Control
var _extraction_label: Label
var _extraction_bar: ProgressBar
var _lighting: Label
var _plates: Array[Control] = []
var _vignette: ColorRect
var _boot: BootSequence
var _cyber: HudCyber
var _scan: HudScan
var _lock_node: Node3D
var _lock_radius := 0.9


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	DropSettings.ensure_loaded()
	skin = HudSkin.for_runner(&"killshot")
	_build()
	_apply_skin()
	apply_scale()
	resized.connect(apply_scale)
	apply_scale.call_deferred()
	DropSettings.subscribe(_on_settings_changed)
	if definition:
		set_runner(definition)


func _exit_tree() -> void:
	DropSettings.unsubscribe(_on_settings_changed)


# --- Construction --------------------------------------------------------------

func _build() -> void:
	# The motion-blur pass is the first child, so it sits under every HUD element: the world streaks
	# and the interface stays crisp.
	var blur := MotionBlur.new()
	add_child(blur)
	move_child(blur, 0)
	_blur = blur

	_vignette = ColorRect.new()
	_vignette.name = "Vignette"
	var mat := ShaderMaterial.new()
	mat.shader = VIGNETTE_SHADER
	_vignette.material = mat
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)

	_scale = Control.new()
	_scale.name = "Scale"
	# Top-left anchors: this node is resized by the accessibility scale, so a full-rect anchor set
	# would fight the engine's own size pass (and log a warning in the gated suite).
	_scale.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_scale.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scale)

	_cyber = HudCyber.new()
	_cyber.name = "CyberOverlay"
	_cyber.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cyber.visible = false
	_scale.add_child(_cyber)

	_scan = HudScan.new()
	_scan.name = "ScanOverlay"
	_scan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scale.add_child(_scan)

	_crosshair = Crosshair.new()
	_crosshair.name = "Crosshair"
	# Positioned from the scale container's size in apply_scale(): centre anchors resolved against a
	# zero-sized parent at build time and left the crosshair a stub at the top edge.
	_crosshair.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scale.add_child(_crosshair)

	_build_contrast_plates()
	_build_top_left()
	_build_top_right()
	_build_compass()
	_build_carry()
	_build_objectives()
	_build_vitals()
	_build_belt()
	_build_ammo()
	_build_interact()
	_build_extraction()
	_build_subtitles()
	_build_product_mark()

	_boot = BootSequence.new()
	add_child(_boot)
	# The crosshair is positioned by apply_scale(); animating it in fought that and parked it at the
	# top edge, so it comes up with the frame instead of a slide of its own.
	for node: Control in [_compass, _vitals, _belt, _state_panel, _ammo_label]:
		_boot.stage(node, 0.02)
	_boot.play()


## One void plate per label cluster when the accessibility setting is on: the Label-based HUD is
## the part that disappears over bright fog, and it cannot draw its own backing.
func _build_contrast_plates() -> void:
	_plates = []
	var plates := [
		Rect2(DropUi.HUD_MARGIN - 10.0, 30.0, 470.0, 74.0),
		Rect2(1920.0 - 420.0, 168.0, 380.0, 140.0),
		Rect2(1920.0 - 430.0, 900.0, 400.0, 148.0),
	]
	for rect: Rect2 in plates:
		var plate := HudPlate.new()
		plate.name = "ContrastPlate"
		plate.position = rect.position
		plate.size = rect.size
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.visible = DropSettings.high_contrast
		_scale.add_child(plate)
		_plates.append(plate)


func _build_top_left() -> void:
	var column := VBoxContainer.new()
	column.name = "TopLeft"
	column.position = Vector2(DropUi.HUD_MARGIN, 32.0)
	column.add_theme_constant_override(&"separation", 2)
	_scale.add_child(column)
	_zone_label = DropUi.shadowed(DropUi.mono_bold("// 01  //  MARSH  -  GRAYBOX", 13, DropUi.ACID))
	column.add_child(_zone_label)
	_zone_sub = DropUi.shadowed(DropUi.mono("SECTOR ENTRY  -  NO THREAT", 15, DropUi.BONE))
	column.add_child(_zone_sub)
	_clock = DropUi.shadowed(DropUi.mono("00:00", 13, DropUi.BONE))
	column.add_child(_clock)


## The product mark: the game's name and the operation on it, bottom-centre of the field, small
## enough to stay out of the way and always the same string as the shell's wordmark.
func _build_product_mark() -> void:
	var mark := DropUi.shadowed(DropUi.mono_bold("SECTOR 44", 11, Color(DropUi.STEEL, 0.9)))
	mark.name = "ProductMark"
	mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	mark.offset_left = -120.0
	mark.offset_right = 20.0
	mark.offset_top = -32.0
	mark.offset_bottom = -16.0
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_scale.add_child(mark)
	var operation := DropUi.shadowed(DropUi.mono("//  OPERATION DROP-01", 11, Color(DropUi.STEEL, 0.55)))
	operation.name = "ProductOperation"
	operation.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	operation.offset_left = 14.0
	operation.offset_right = 220.0
	operation.offset_top = -32.0
	operation.offset_bottom = -16.0
	_scale.add_child(operation)


func _build_top_right() -> void:
	_state_panel = HudStatePanel.new()
	_state_panel.name = "StatePanel"
	_state_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_state_panel.offset_left = -352.0
	_state_panel.offset_top = 32.0
	_state_panel.offset_right = -DropUi.HUD_MARGIN
	_state_panel.offset_bottom = 160.0
	_state_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scale.add_child(_state_panel)


func _build_compass() -> void:
	_compass = HudCompass.new()
	_compass.name = "Compass"
	_compass.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_compass.offset_left = -360.0
	_compass.offset_right = 360.0
	_compass.offset_top = 22.0
	_compass.offset_bottom = 86.0
	_scale.add_child(_compass)


func _build_carry() -> void:
	_carry_banner = Control.new()
	_carry_banner.name = "CarryBanner"
	_carry_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_carry_banner.offset_left = -220.0
	_carry_banner.offset_right = 220.0
	_carry_banner.offset_top = 96.0
	_carry_banner.offset_bottom = 124.0
	_carry_banner.visible = false
	_scale.add_child(_carry_banner)
	var holder := HBoxContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.alignment = BoxContainer.ALIGNMENT_CENTER
	holder.add_theme_constant_override(&"separation", 8)
	_carry_banner.add_child(holder)
	holder.add_child(DropUi.outline_chip("CARRY", DropUi.ACID, DropUi.ACID))
	_carry_label = DropUi.shadowed(DropUi.mono_bold("CYCLOPS DEVICE", 15, DropUi.ACID))
	holder.add_child(_carry_label)


func _build_objectives() -> void:
	var column := VBoxContainer.new()
	column.name = "Objectives"
	column.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	column.offset_left = -340.0
	column.offset_top = 176.0
	column.offset_right = -DropUi.HUD_MARGIN
	column.offset_bottom = 360.0
	column.add_theme_constant_override(&"separation", 4)
	_scale.add_child(column)
	_objective_header = DropUi.shadowed(DropUi.mono_bold("OBJECTIVES  //  00", 12, DropUi.BONE))
	_objective_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(_objective_header)
	_objective_rows = VBoxContainer.new()
	_objective_rows.add_theme_constant_override(&"separation", 3)
	column.add_child(_objective_rows)


func _build_vitals() -> void:
	var root := Control.new()
	root.name = "Vitals"
	root.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	root.offset_left = DropUi.HUD_MARGIN
	root.offset_right = DropUi.HUD_MARGIN + 420.0
	root.offset_top = -166.0
	root.offset_bottom = -DropUi.HUD_MARGIN
	_scale.add_child(root)

	_runner_name = DropUi.shadowed(DropUi.mono_bold("KILLSHOT", 14, DropUi.BONE))
	_runner_name.position = Vector2(0, 0)
	root.add_child(_runner_name)
	_health_number = DropUi.shadowed(DropUi.display("100", 30, DropUi.BONE))
	_health_number.position = Vector2(330.0, -8.0)
	root.add_child(_health_number)

	_vitals = HudVitals.new()
	_vitals.name = "VitalsFrame"
	_vitals.position = Vector2(0, 26.0)
	_vitals.size = Vector2(392, 92)
	root.add_child(_vitals)


func _build_belt() -> void:
	_belt = HudBelt.new()
	_belt.name = "Belt"
	_belt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_belt.offset_left = DropUi.HUD_MARGIN
	_belt.offset_top = -232.0
	_belt.offset_right = DropUi.HUD_MARGIN + 216.0
	_belt.offset_bottom = -186.0
	_scale.add_child(_belt)


func _build_ammo() -> void:
	var root := VBoxContainer.new()
	root.name = "Ammo"
	root.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	root.offset_left = -420.0
	root.offset_top = -176.0
	root.offset_right = -DropUi.HUD_MARGIN
	root.offset_bottom = -DropUi.HUD_MARGIN
	root.alignment = BoxContainer.ALIGNMENT_END
	root.add_theme_constant_override(&"separation", 0)
	_scale.add_child(root)

	_weapon_name = DropUi.shadowed(DropUi.mono("QDC LONGARM  //  RIFLE", 13, DropUi.BONE))
	_weapon_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_weapon_name)

	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_END
	line.add_theme_constant_override(&"separation", 10)
	root.add_child(line)
	_ammo_label = DropUi.shadowed(DropUi.display("30", 56, DropUi.BONE))
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(_ammo_label)
	_reserve_label = DropUi.shadowed(DropUi.mono_bold("/ 120", 16, DropUi.BONE))
	_reserve_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	line.add_child(_reserve_label)

	var tool_spacer := Control.new()
	tool_spacer.custom_minimum_size = Vector2(0, 4)
	root.add_child(tool_spacer)
	_tools_row = HBoxContainer.new()
	_tools_row.alignment = BoxContainer.ALIGNMENT_END
	_tools_row.add_theme_constant_override(&"separation", 6)
	_tools_row.visible = false
	root.add_child(_tools_row)

	_ammo_pips = Control.new()
	_ammo_pips.custom_minimum_size = Vector2(0, 10)
	_ammo_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_pips.draw.connect(_draw_pips)
	root.add_child(_ammo_pips)


func _build_interact() -> void:
	_interact_root = Control.new()
	_interact_root.name = "Interact"
	_interact_root.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_interact_root.offset_left = -220.0
	_interact_root.offset_top = 96.0
	_interact_root.offset_right = 220.0
	_interact_root.offset_bottom = 168.0
	_interact_root.visible = false
	_scale.add_child(_interact_root)
	_interact_text = DropUi.shadowed(DropUi.display("[E]  INTERACT", 26, DropUi.BONE))
	_interact_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_text.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_interact_text.offset_bottom = 34.0
	_interact_root.add_child(_interact_text)
	_interact_bar = ProgressBar.new()
	_interact_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_interact_bar.offset_left = -90.0
	_interact_bar.offset_right = 90.0
	_interact_bar.offset_top = 40.0
	_interact_bar.offset_bottom = 48.0
	DropUi.apply_bar(_interact_bar, DropUi.ACID, 6)
	_interact_root.add_child(_interact_bar)


func _build_extraction() -> void:
	_extraction_root = Control.new()
	_extraction_root.name = "Extraction"
	_extraction_root.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_extraction_root.offset_left = -280.0
	_extraction_root.offset_right = 280.0
	_extraction_root.offset_top = -118.0
	_extraction_root.offset_bottom = -70.0
	_extraction_root.visible = false
	_scale.add_child(_extraction_root)
	_extraction_label = DropUi.shadowed(DropUi.mono_bold("EXTRACTION  //  00%", 13, DropUi.ACID))
	_extraction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_extraction_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_extraction_label.offset_bottom = 20.0
	_extraction_root.add_child(_extraction_label)
	_extraction_bar = ProgressBar.new()
	_extraction_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_extraction_bar.offset_top = 26.0
	_extraction_bar.offset_bottom = 34.0
	DropUi.apply_bar(_extraction_bar, DropUi.ACID, 8)
	_extraction_root.add_child(_extraction_bar)


func _build_subtitles() -> void:
	_subtitles = HudSubtitles.new()
	_subtitles.name = "Subtitles"
	_subtitles.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitles.offset_left = -520.0
	_subtitles.offset_right = 520.0
	_subtitles.offset_top = -190.0
	_subtitles.offset_bottom = -120.0
	_scale.add_child(_subtitles)

	_lighting = DropUi.shadowed(DropUi.mono("LIGHTING  EXTERIOR HAZE  [F2]", 11, Color(DropUi.BONE, 0.8)))
	_lighting.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_lighting.offset_left = DropUi.HUD_MARGIN
	_lighting.offset_top = -26.0
	_lighting.offset_right = 400.0
	_lighting.offset_bottom = -12.0
	_scale.add_child(_lighting)


# --- Skin / scale ---------------------------------------------------------------

func set_runner(definition_in: CharacterDefinition) -> void:
	definition = definition_in
	if definition == null:
		return
	skin = HudSkin.for_runner(definition.id)
	_apply_skin()
	_runner_name.text = definition.display_name
	if _state_panel:
		_state_panel.runner_line = definition.designation
	if definition.weapons.size() > 0:
		_weapon_name.text = definition.weapons[definition.weapons.size() - 1]
	_weapon_kind = &"blade" if definition.role == "INFILTRATOR" else &"gun"
	if skin and skin.resource_mode == &"bandwidth":
		_weapon_kind = &"deck"
		_build_tools()
		set_bandwidth(0, 12)
		_weapon_name.text = "CYBERDECK  //  BANDWIDTH"
	elif _weapon_kind == &"blade":
		set_ammo(-1, 0, 0, definition.weapons[0] if definition.weapons.size() > 0 else "BLADE")


func _apply_skin() -> void:
	if skin == null:
		return
	var cyber_active := skin.resource_mode == &"bandwidth"
	if _cyber:
		_cyber.visible = cyber_active
		_cyber.accent = skin.accent
		_cyber.bandwidth_max = _bandwidth_max
		_cyber.bandwidth = _bandwidth
		_compass.offset_top = 48.0 if cyber_active else 32.0
		_compass.offset_bottom = 112.0 if cyber_active else 96.0
		_carry_banner.offset_top = 176.0 if cyber_active else 96.0
		_carry_banner.offset_bottom = 204.0 if cyber_active else 124.0
	_crosshair.color = DropUi.ACID
	_vitals.skin = skin
	_compass.optic = skin.accent
	_belt.optic = skin.accent
	_runner_name.add_theme_color_override(&"font_color", skin.accent)
	_state_panel.skin = skin
	_health_number.add_theme_color_override(&"font_color", DropUi.BONE)
	_vitals.queue_redraw()


func apply_scale() -> void:
	if _scale == null:
		return
	var factor := maxf(DropSettings.hud_scale(), 0.5)
	var base := size if size.x > 16.0 else Vector2(1920, 1080)
	_scale.scale = Vector2.ONE * factor
	_scale.size = base / factor
	if _crosshair:
		_crosshair.size = Vector2(80, 80)
		_crosshair.position = _scale.size * 0.5 - Vector2(40, 40)
	_scale.position = Vector2((base.x - _scale.size.x * factor) * 0.5, (base.y - _scale.size.y * factor) * 0.5)
	_apply_text_scale()


## Type scale is separate from the layout scale: every label keeps its designed size as a baseline,
## and the accessibility setting multiplies that baseline.
func _apply_text_scale() -> void:
	var type_scale := DropSettings.text_scale()
	DropUi.type_scale = type_scale
	for node in _scale.find_children("*", "Label", true, false):
		var label := node as Label
		if label == null:
			continue
		if not label.has_meta(&"base_font_size"):
			label.set_meta(&"base_font_size", label.get_theme_font_size(&"font_size"))
		var base: int = label.get_meta(&"base_font_size")
		label.add_theme_font_size_override(&"font_size", int(round(base * type_scale)))


func _on_settings_changed() -> void:
	apply_scale()
	for plate in _plates:
		plate.visible = DropSettings.high_contrast
	if _blur:
		_blur.refresh()
	DropSettings.apply_particle_budget(get_tree())


# --- Binding (signals, not mutation) ---------------------------------------------

## Connects every HUD signal the source actually has. Gameplay emits; the HUD listens.
func bind(source: Object) -> void:
	if source == null:
		return
	if not _bound.has(source):
		_bound.append(source)
	for signal_name: StringName in _SIGNAL_HANDLERS:
		if not source.has_signal(signal_name):
			continue
		var handler := _handler_for(signal_name)
		if handler.is_valid() and not source.is_connected(signal_name, handler):
			source.connect(signal_name, handler)


## The binding contract, in one table: every signal gameplay may emit and the HUD method that takes
## it. Argument lists match exactly (see game/ui/README.md); optional handler arguments keep older
## emitters working.
func _handler_for(signal_name: StringName) -> Callable:
	match signal_name:
		&"vitals_changed":
			return _on_vitals
		&"shield_changed":
			return _on_shield
		&"ammo_changed":
			return _on_ammo
		&"weapon_changed":
			return _on_weapon
		&"objective_set":
			return _on_objective_set
		&"objective_state_changed":
			return _on_objective_state
		&"objectives_cleared":
			return _on_objectives_cleared
		&"interact_changed":
			return _on_interact
		&"interact_progress":
			return _on_interact_progress
		&"carry_changed":
			return _on_carry
		&"extraction_changed":
			return _on_extraction
		&"belt_changed":
			return _on_belt
		&"callout":
			return _on_callout
		&"markers_changed":
			return _on_markers
		&"zone_changed":
			return _on_zone
		&"hud_state_changed":
			return _on_state
		&"mission_time_changed":
			return _on_mission_time
		&"bandwidth_changed":
			return set_bandwidth
		&"quickhacks_changed":
			return set_quickhacks
		&"trace_changed":
			return set_trace
		&"target_changed":
			return set_target
		&"prompts_changed":
			return set_prompts
		&"cloak_changed":
			return set_cloak
		&"network_changed":
			return set_network
		&"tool_state_changed":
			return set_tool_ready
		&"hit_registered":
			return _on_hit
		&"damage_taken":
			return _on_damage
		&"vision_changed":
			return set_vision
		&"scan_changed":
			return set_scan
		&"scan_state_changed":
			return set_scan_state
	return Callable()


func unbind(source: Object) -> void:
	if source == null:
		return
	for signal_name: StringName in _SIGNAL_HANDLERS:
		var handler: Callable = _handler_for(signal_name)
		if handler.is_valid() and source.has_signal(signal_name) and source.is_connected(signal_name, handler):
			source.disconnect(signal_name, handler)
	_bound.erase(source)


## Legacy/ergonomic binding used by the level scripts: takes the controller, applies the runner
## skin and mirrors movement state into the status readout.
func bind_player(target: ThirdPersonCharacter) -> void:
	player = target
	if player == null:
		return
	set_runner(player.definition)
	player.action_triggered.connect(_on_action)
	_on_zone("// 01  //  MARSH  -  FIELD", "SECTOR ENTRY")


func vitals_health() -> float:
	return _vitals.health if _vitals else -1.0


func ammo_text() -> String:
	return _ammo_label.text if _ammo_label else ""


func reserve_text() -> String:
	return _reserve_label.text if _reserve_label else ""


## The gun's ammunition readout. PlayerCombat emits (mag, reserve); the HUD needs the magazine size
## and the weapon name too, so it reads them back from the kit the signal came from. Every route a
## round takes — firing, reloading, a magazine pickup, a weapon swap — lands here.
func bind_ammo(combat: Node) -> void:
	if combat == null or not combat.has_signal(&"ammo_changed"):
		return
	_ammo_source = combat
	if not combat.is_connected(&"ammo_changed", _on_combat_ammo):
		combat.connect(&"ammo_changed", _on_combat_ammo)
	refresh_ammo()


func refresh_ammo() -> void:
	if _ammo_source == null or not is_instance_valid(_ammo_source):
		return
	var definition: WeaponDefinition = _ammo_source.call(&"current_weapon") if _ammo_source.has_method(&"current_weapon") else null
	if definition == null:
		return
	var inventory: WeaponInventory = _ammo_source.get(&"inventory")
	var held := inventory.current() if inventory else null
	if held == null:
		return
	_hud_ammo(held.mag_ammo, definition.magazine_size, inventory.reserve_for(definition.ammo_type),
			definition.display_name)


func _on_combat_ammo(mag: int, reserve: int) -> void:
	var definition: WeaponDefinition = _ammo_source.call(&"current_weapon") if _ammo_source and _ammo_source.has_method(&"current_weapon") else null
	_hud_ammo(mag, definition.magazine_size if definition else _magazine_size, reserve,
			definition.display_name if definition else "")


func bandwidth_state() -> Vector2i:
	return Vector2i(_bandwidth, _bandwidth_max)


func cyber_active() -> bool:
	return _cyber != null and _cyber.visible


func objective_count() -> int:
	return objectives.size()


func set_lighting_name(preset_name: String) -> void:
	_lighting.text = "LIGHTING  %s  [F2]" % preset_name.to_upper()


# --- Setters (signals and tests) -------------------------------------------------

func set_zone(code: String, sub: String) -> void:
	_on_zone(code, sub)


func set_vitals(health: float, armour := -1, armour_max := -1) -> void:
	_on_vitals(health, armour, armour_max)


func set_ammo(rounds: int, magazine: int, reserve: int, weapon_name := "") -> void:
	_on_ammo(rounds, magazine, reserve, weapon_name)


func set_objectives(list: Array[Dictionary]) -> void:
	objectives = list.duplicate(true)
	_render_objectives()


func add_objective(id: String, text: String, state: StringName = &"active", meta := "") -> void:
	_on_objective_set(id, text, state, meta)


func set_carry(label: String, active: bool) -> void:
	_on_carry(label, active)


func set_extraction(progress: float, active: bool) -> void:
	_on_extraction(progress, active)


func set_belt(items: Array) -> void:
	_on_belt(items)


func set_markers(waypoints: Array, threats: Array) -> void:
	_on_markers(waypoints, threats)


func push_callout(text: String, tone: StringName = &"neutral", speaker := "") -> void:
	_subtitles.push_line(text, speaker, tone)


func set_state(state: StringName) -> void:
	_on_state(state)


func set_mission_time(seconds: float) -> void:
	_on_mission_time(seconds)


func flash_hit(kind: StringName = &"hit") -> void:
	_crosshair.flash_hit(kind)


## Cyber overlay (Neuromancer): quickhacks, trace, scan target, prompts, network furniture. These
## mirror the signals CAPY-19 emits; gameplay binds rather than calling the setters directly.
func set_quickhacks(hacks: Array) -> void:
	if _cyber:
		_cyber.hacks = hacks
		_cyber.queue_redraw()


func set_trace(value: float, state: StringName = &"tracing") -> void:
	if _cyber:
		_cyber.trace = clampf(value, 0.0, 1.0)
		_cyber.trace_state = state
		_cyber.queue_redraw()


func set_target(data: Dictionary) -> void:
	if _cyber:
		_cyber.target = data
		_cyber.queue_redraw()


func set_prompts(prompts: Array) -> void:
	if _cyber:
		_cyber.prompts = prompts
		_cyber.queue_redraw()


## Cloak: how exposed the runner is, whether the cloak is holding, and whether a hostile has marked
## him. The frame itself changes state, not only the meter.
func set_cloak(exposure: float, cloaked_in := false, marked := false) -> void:
	if _cyber:
		_cyber.exposure = clampf(exposure, 0.0, 1.0)
		_cyber.cloaked = cloaked_in
		_cyber.marked = marked
		_cyber.queue_redraw()
	if _vitals:
		_vitals.cloaked = cloaked_in
	if _crosshair:
		_crosshair.cloaked = cloaked_in


func set_network(data: Dictionary) -> void:
	if _cyber:
		_cyber.network = String(data.get("network", _cyber.network))
		_cyber.cameras = int(data.get("cameras", _cyber.cameras))
		_cyber.cameras_max = int(data.get("cameras_max", _cyber.cameras_max))
		_cyber.recording = bool(data.get("recording", _cyber.recording))
		_cyber.uplink = float(data.get("uplink", _cyber.uplink))
		_cyber.queue_redraw()


## The visor: which sensor is on and what the cell has left (scripts/vision/vision_rig.gd).
func set_vision(mode: StringName, active: bool, charge: float, capacity: float) -> void:
	if _scan == null:
		return
	_scan.mode = mode if active else &"none"
	_scan.charge = clampf(charge, 0.0, maxf(1.0, capacity))
	_scan.capacity = maxf(1.0, capacity)
	_scan.queue_redraw()


## What the scan pulse resolved, as `ScanPulse.contacts_for()` builds it. `coherence` is 1.0 while
## the wave is out and falls to 0 as the picture decays, so the panel empties itself.
func set_scan(contacts: Array, radius: float, coherence: float) -> void:
	if _scan == null:
		return
	_scan.radius = radius
	_scan.coherence = coherence
	_scan.wave = coherence
	_scan.contacts = contacts if coherence > 0.0 else []
	_scan.queue_redraw()


## The pulse's availability: ready, cooling for `cooldown_left` of `cooldown_max`, for `cost` of the
## cell. The HUD states a refusal in words rather than doing nothing.
func set_scan_state(ready: bool, cooldown_left: float, cooldown_max: float, cost: float) -> void:
	if _scan == null:
		return
	_scan.scan_ready = ready
	_scan.cooldown_left = maxf(0.0, cooldown_left)
	_scan.cooldown_max = maxf(0.01, cooldown_max)
	_scan.pulse_cost = cost
	_scan.queue_redraw()


## Locks the wireframe onto a world node (the scanned enemy) and tracks it to screen space.
func lock_target(node: Node3D, radius := 0.9) -> void:
	_lock_node = node
	_lock_radius = radius


func clear_lock() -> void:
	_lock_node = null
	if _cyber:
		_cyber.lock_visible = false


## Tracks a world marker (objective, threat, pickup) so the compass derives its own bearing/range
## every frame from the player's camera.
func track_marker(target: Node3D, kind: StringName, label := "") -> void:
	tracked.append({"node": target, "kind": kind, "label": label})


func untrack_marker(target: Node3D) -> void:
	for i in range(tracked.size() - 1, -1, -1):
		if tracked[i].node == target:
			tracked.remove_at(i)


# --- Signal handlers -------------------------------------------------------------

func _on_vitals(health: float, armour := -1, armour_max := -1) -> void:
	_vitals.health = health
	if armour >= 0:
		_vitals.armour_segments = armour
	if armour_max >= 0:
		_vitals.armour_max = armour_max
	_health_number.text = "%d" % int(round(health * 100.0))
	_health_number.add_theme_color_override(&"font_color", DropUi.ACID if health > 0.33 else DropUi.UNLEASHED_LINE)
	if health <= 0.33 and hud_state == &"contained":
		_on_state(&"unleashed")
	_vignette_target = clampf((0.45 - health) * 2.2, 0.0, 0.85) if DropSettings.damage_vignette else 0.0


func _on_shield(shield: float) -> void:
	_vitals.shield = shield


## Neuromancer's resource: deck bandwidth rather than magazines, with three named tools.
func set_bandwidth(used: int, capacity: int) -> void:
	_bandwidth = clampi(used, 0, capacity)
	_bandwidth_max = maxi(capacity, 1)
	_ammo_label.text = "%02d" % maxi(_bandwidth_max - _bandwidth, 0)
	_reserve_label.text = "BW / %02d" % _bandwidth_max
	_ammo_pips.queue_redraw()
	if _cyber:
		_cyber.bandwidth = _bandwidth
		_cyber.bandwidth_max = _bandwidth_max
		_cyber.queue_redraw()


func set_tool_ready(slot: int, ready: bool) -> void:
	if slot < 0 or slot >= _tool_ready.size():
		return
	_tool_ready[slot] = ready
	_paint_tools()


func _build_tools() -> void:
	if not _tool_chips.is_empty():
		return
	var names := ["SIGHT", "DECK", "TABLET"]
	for i in names.size():
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := DropUi.mono_bold(names[i], 10, DropUi.BONE)
		chip.add_child(label)
		_tools_row.add_child(chip)
		_tool_chips.append(chip)
		_tool_labels.append(label)
	_tools_row.visible = true
	_paint_tools()


func _paint_tools() -> void:
	var tint: Color = skin.accent if skin else DropUi.ACID
	for i in _tool_chips.size():
		var ready := _tool_ready[i]
		var line := tint if ready else DropUi.LINE_BRIGHT
		_tool_chips[i].add_theme_stylebox_override(&"panel", DropUi.chamfer(Color(DropUi.VOID, 0.75), Color(line, 0.85), 1, 6, Vector4(6, 1, 6, 1)))
		_tool_labels[i].add_theme_color_override(&"font_color", tint if ready else DropUi.TEXT_OFF)


func _hud_ammo(rounds: int, magazine: int, reserve: int, weapon_name := "") -> void:
	_on_ammo(rounds, magazine, reserve, weapon_name)


func _on_ammo(rounds: int, magazine: int, reserve: int, weapon_name := "") -> void:
	_rounds = rounds
	_magazine_size = magazine
	_magazines = reserve
	if weapon_name != "":
		_weapon_name.text = weapon_name
	if rounds < 0:
		_ammo_label.text = "--"
		_reserve_label.text = "READY"
	else:
		_ammo_label.text = "%02d" % rounds
		_reserve_label.text = "x%d" % maxi(reserve, 0)
	_ammo_pips.queue_redraw()


func _on_weapon(weapon_name: String, kind: StringName = &"gun") -> void:
	_weapon_kind = kind
	_weapon_name.text = weapon_name
	if kind == &"blade":
		_ammo_label.text = "--"
		_reserve_label.text = "EDGE"
	_ammo_pips.queue_redraw()


func _on_objective_set(id: String, text: String, state: StringName = &"active", meta := "") -> void:
	for objective in objectives:
		if objective.id == id:
			objective.text = text
			objective.state = state
			objective.meta = meta
			_render_objectives()
			return
	objectives.append({"id": id, "text": text, "state": state, "meta": meta})
	_subtitles.push_line(text, "OBJECTIVE", &"objective")
	_render_objectives()


func _on_objective_state(id: String, state: StringName) -> void:
	for objective in objectives:
		if objective.id == id:
			objective.state = state
			_render_objectives()
			if state == &"complete":
				_subtitles.push_line("%s  complete" % objective.text, "OBJECTIVE", &"objective")
			return


func _on_objectives_cleared() -> void:
	objectives.clear()
	_render_objectives()


func _on_interact(prompt: String, hold_seconds := 0.0) -> void:
	_interact_hold = hold_seconds
	_interact_root.visible = prompt != ""
	_interact_text.text = prompt
	_interact_bar.visible = hold_seconds > 0.0
	_interact_bar.value = 0.0


func _on_interact_progress(progress: float) -> void:
	_interact_progress = clampf(progress, 0.0, 1.0)
	_interact_bar.value = _interact_progress * 100.0


func _on_carry(label: String, active: bool) -> void:
	_carry_active = active
	_carry_banner.visible = active
	_carry_label.text = label


func _on_extraction(progress: float, active: bool) -> void:
	_extraction_progress = clampf(progress, 0.0, 1.0)
	_extraction_active = active
	_extraction_root.visible = active
	_extraction_bar.value = _extraction_progress * 100.0
	_extraction_label.text = "EXTRACTION  //  %02d%%" % int(round(_extraction_progress * 100.0))
	_extraction_bar.add_theme_stylebox_override(&"fill", DropUi.bar_styles(DropUi.ACID, 8)[1])


func _on_belt(items: Array) -> void:
	_belt.items = items


func _on_callout(text: String, tone: StringName = &"neutral") -> void:
	_subtitles.push_line(text, "", tone)


func _on_markers(waypoints: Array, threats: Array) -> void:
	tracked.clear()
	tracked_threats.clear()
	for waypoint: Dictionary in waypoints:
		tracked.append(waypoint.duplicate())
	for threat: Dictionary in threats:
		tracked_threats.append(threat.duplicate())
	_refresh_compass()


func _on_zone(code: String, sub := "") -> void:
	_zone_label.text = code
	_zone_sub.text = sub


func _on_state(state: StringName) -> void:
	hud_state = state
	_vitals.hud_state = state
	var line := DropUi.CONTAINED_LINE
	var fill := DropUi.CONTAINED_FILL
	match state:
		&"unleashed":
			line = DropUi.UNLEASHED_LINE
			fill = DropUi.UNLEASHED_FILL
		&"trance":
			line = DropUi.TRANCE_LINE
			fill = DropUi.TRANCE_FILL
	if _state_panel:
		_state_panel.hud_state = state


func _on_mission_time(seconds: float) -> void:
	_clock_external = true
	_mission_time = seconds
	_clock.text = DropUi.time_string(seconds)


func _on_hit(kind: StringName) -> void:
	_crosshair.flash_hit(kind)


func _on_damage(direction: float, amount: float) -> void:
	if DropSettings.damage_vignette:
		_vignette_amount = clampf(_vignette_amount + amount, 0.0, 1.0)
	if player:
		var speaker := "UESC"
		if player and player.definition:
			speaker = String(player.definition.display_name)
		_subtitles.push_line("taking fire", speaker, &"danger")


## The controller only forwards intent. Round counts, reloads and health are gameplay state and come
## in through ammo_changed / vitals_changed; a HUD that decrements its own ammo would double-count
## every shot the weapon system also reports.
func _on_action(action: StringName) -> void:
	if action == &"interact":
		interact_prompt_clicked.emit()


# --- Frame ---------------------------------------------------------------------

func _process(delta: float) -> void:
	if player:
		var speed := player.get_horizontal_speed()
		_crosshair.spread = clampf(speed / maxf(player.sprint_speed, 0.1), 0.0, 1.0)
		_crosshair.aiming = player.is_aiming
		var flags := PackedStringArray()
		if player.walk_mode:
			flags.append("WALK-LOCK")
		if player.is_crouching:
			flags.append("CROUCH")
		if player.is_aiming:
			flags.append("ADS")
		if _state_panel:
			_state_panel.system_line = "%s  %4.1f M/S  %s" % [String(player.state).to_upper(), speed, " ".join(flags)]
	if not _clock_external:
		_mission_time += delta
		_clock.text = DropUi.time_string(_mission_time)
	_update_lock()
	_refresh_compass()
	_vignette_amount = maxf(_vignette_amount - delta * 0.9, _vignette_target * 0.55)
	var mat := _vignette.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("amount", maxf(_vignette_amount, 0.0))


func _update_lock() -> void:
	if _cyber == null or not _cyber.visible:
		return
	_cyber.clock = DropUi.time_string(_mission_time)
	if _lock_node == null or not is_instance_valid(_lock_node):
		_cyber.lock_visible = false
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null and player and player.camera_rig:
		camera = player.camera_rig.camera
	if camera == null:
		_cyber.lock_visible = false
		return
	var origin := _lock_node.global_position + Vector3(0, _lock_radius, 0)
	if camera.is_position_behind(origin):
		_cyber.lock_visible = false
		return
	var screen := camera.unproject_position(origin)
	var distance := camera.global_position.distance_to(origin)
	var size_px := clampf(1400.0 * _lock_radius / maxf(distance, 1.0), 26.0, 420.0)
	_cyber.lock_screen = screen
	_cyber.lock_size = size_px
	_cyber.lock_visible = true


func _refresh_compass() -> void:
	if _compass == null:
		return
	var source := player
	if source == null and tracked.size() > 0 and tracked[0].get("node"):
		source = null
	var origin: Node3D = null
	var heading := 0.0
	if player and player.camera_rig and player.camera_rig.camera:
		var cam := player.camera_rig.camera
		origin = cam
		var forward := -cam.global_basis.z
		heading = fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)
	elif camera_owner:
		origin = camera_owner
		var forward := -camera_owner.global_basis.z
		heading = fposmod(rad_to_deg(atan2(forward.x, -forward.z)), 360.0)
	_compass.heading = heading
	var markers: Array[Dictionary] = []
	if origin:
		for entry in tracked:
			var node: Node3D = entry.get("node")
			if node == null or not is_instance_valid(node):
				continue
			markers.append(_marker_for(entry, origin))
		if DropSettings.compass_enemies:
			for entry in tracked_threats:
				var node: Node3D = entry.get("node")
				if node == null or not is_instance_valid(node):
					continue
				markers.append(_marker_for(entry, origin))
	_compass.markers = markers


## A camera the HUD should read its heading from when no player is bound (briefings, previews).
var camera_owner: Node3D


func _marker_for(entry: Dictionary, origin: Node3D) -> Dictionary:
	var node: Node3D = entry.node
	var to := node.global_position - origin.global_position
	var bearing := fposmod(rad_to_deg(atan2(to.x, -to.z)), 360.0)
	return {
		"bearing": bearing,
		"kind": entry.get("kind", &"waypoint"),
		"label": entry.get("label", ""),
		"range": to.length(),
		"active": entry.get("active", false),
	}


func _render_objectives() -> void:
	for child in _objective_rows.get_children():
		child.queue_free()
	_objective_header.text = "OBJECTIVES  //  %02d" % objectives.size()
	var shown := objectives.slice(0, 5)
	for objective: Dictionary in shown:
		var state: StringName = objective.state
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_END
		row.add_theme_constant_override(&"separation", 8)
		var glyph := _state_glyph(state)
		var tint := _state_color(state)
		var code := DropUi.shadowed(DropUi.mono_bold(glyph, 12, tint))
		code.custom_minimum_size.x = 18.0
		row.add_child(code)
		var text := DropUi.shadowed(DropUi.mono(objective.text, 13, DropUi.BONE if state != &"complete" else DropUi.STEEL))
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(text)
		if objective.meta != "":
			row.add_child(DropUi.shadowed(DropUi.mono(objective.meta, 11, DropUi.STEEL)))
		_objective_rows.add_child(row)
	if objectives.size() > shown.size():
		var more := DropUi.shadowed(DropUi.mono("+%d MORE" % (objectives.size() - shown.size()), 11, DropUi.STEEL))
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_objective_rows.add_child(more)


func _state_glyph(state: StringName) -> String:
	match state:
		&"complete":
			return "✓"
		&"failed":
			return "×"
		&"optional":
			return "◇"
		_:
			return "▸"


func _state_color(state: StringName) -> Color:
	match state:
		&"complete":
			return DropUi.STEEL
		&"failed":
			return DropUi.SIGNAL_RED
		&"optional":
			return DropUi.STEEL
		_:
			return DropUi.ACID


## A translucent chamfered backing for the Label clusters, used only when high-contrast plates are
## on: the same geometry as every other panel, at a weight that keeps the world readable.
class HudPlate:
	extends Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cut := 12.0
		var rect := Rect2(Vector2.ZERO, size)
		var chamfered := PackedVector2Array([
			rect.position, Vector2(rect.end.x - cut, rect.position.y), Vector2(rect.end.x, rect.position.y + cut),
			rect.end, Vector2(rect.position.x + cut, rect.end.y), Vector2(rect.position.x, rect.end.y - cut),
		])
		draw_colored_polygon(chamfered, Color(DropUi.VOID, 0.2))
		draw_polyline(chamfered + PackedVector2Array([chamfered[0]]), Color(DropUi.STEEL, 0.22), 1.0, true)


func _draw_pips() -> void:
	if _ammo_pips == null:
		return
	var width := _ammo_pips.size.x
	if _weapon_kind == &"deck":
		# Bandwidth reads as a segment strip: filled = spent by the running hack.
		var cells := _bandwidth_max
		var cell_width := maxf(6.0, (width - (cells - 1) * 3.0) / float(cells))
		for i in cells:
			var x := width - (cells - i) * (cell_width + 3.0) + 3.0
			var spent := i < _bandwidth
			_ammo_pips.draw_rect(Rect2(x, 2, cell_width, 8), Color(DropUi.GRAPHITE, 0.95))
			if spent:
				_ammo_pips.draw_rect(Rect2(x, 2, cell_width, 8), skin.accent if skin else DropUi.ACID)
		return
	if _weapon_kind == &"blade":
		# Blade charge reads as one long temper bar instead of magazine pips.
		_ammo_pips.draw_rect(Rect2(0, 3, width, 6), Color(DropUi.GRAPHITE, 0.9))
		_ammo_pips.draw_rect(Rect2(0, 3, width, 6), Color(DropUi.ACID, 0.85))
		return
	if _magazine_size <= 0:
		return
	var pip_width := 4.0
	var gap := 2.0
	var count := mini(_magazine_size, int(width / (pip_width + gap)))
	var start := width - count * (pip_width + gap)
	for i in count:
		var filled := i < int(round(float(count) * float(_rounds) / float(_magazine_size)))
		var color := DropUi.BONE if filled else Color(DropUi.GUNMETAL, 0.9)
		_ammo_pips.draw_rect(Rect2(start + i * (pip_width + gap), 2, pip_width, 8), color)
