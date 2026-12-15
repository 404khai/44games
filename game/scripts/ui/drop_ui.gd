## Shared UI language for SECTOR 44 (docs/style-guide.md §2, §5, §6): palette, type, chamfer
## geometry, bars, chips, marker shapes, the registration/scanline backdrop and the screen header
## every shell screen is built on. Every screen and the HUD build from these helpers so the shell
## and the field interface cannot drift apart.
class_name DropUi
extends RefCounted

# --- Brand ---------------------------------------------------------------------
## The product name. The game is SECTOR 44; DROP-01 is the operation inside it.
const GAME_NAME := "SECTOR 44"
const OPERATION := "OPERATION DROP-01"
const PUBLISHER := "UESC"
const BUILD := "0.7.4"
const BUILD_LINE := "UESC  //  BUILD " + BUILD + "  -  SECTOR 44 / SHELL"

# --- Palette (§2) --------------------------------------------------------------
const VOID := Color("#0a0b0d")
const GRAPHITE := Color("#1c1e21")
const GUNMETAL := Color("#34383d")
const CONCRETE := Color("#6b7177")
const STEEL := Color("#8e9499")
const HULL_WHITE := Color("#d9dcd6")
const BONE := Color("#e6e8e3")
const ACID := Color("#c8ff1e")
const SIGNAL_RED := Color("#ff2a3d")
const SAFETY_ORANGE := Color("#ff6a1a")
const HAZARD_YELLOW := Color("#ffd21f")
const MAGENTA := Color("#ff1e9e")
const CYAN := Color("#22e0d6")
const VIOLET := Color("#7a2cff")
const FOG_HAZE := Color("#a9c4d3")

const PANEL := Color("#111316")
const PANEL_FILL := Color(0.066667, 0.07451, 0.086275, 0.92)
const LINE := Color("#2a2e33")
const LINE_BRIGHT := Color("#3a3f45")
const TEXT_OFF := Color("#4a4f55")

# HUD state colours (§2.5).
const CONTAINED_LINE := Color("#eddd5c")
const CONTAINED_FILL := Color(0.070588, 0.058824, 0.039216, 0.85)
const UNLEASHED_LINE := Color("#ff3b2f")
const UNLEASHED_FILL := Color(0.078431, 0.039216, 0.043137, 0.85)
const TRANCE_LINE := Color("#f153f9")
const TRANCE_FILL := Color(0.054902, 0.039216, 0.086275, 0.85)

# --- Type (§5.1) ---------------------------------------------------------------
const FONT_DISPLAY := preload("res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf")
const FONT_DISPLAY_SEMI := preload("res://assets/ui/fonts/SairaExtraCondensed-SemiBold.ttf")
const FONT_MONO := preload("res://assets/ui/fonts/SpaceMono-Regular.ttf")
const FONT_MONO_BOLD := preload("res://assets/ui/fonts/SpaceMono-Bold.ttf")

# --- Metrics (§6.1) ------------------------------------------------------------
const MENU_MARGIN := 120
const HUD_MARGIN := 40
const GRID := 16


## Chamfered panel: top-right and bottom-left corners cut, the other two square (§6.1).
static func chamfer(fill: Color, border: Color, border_width := 1, cut := 14,
		margins := Vector4(22, 10, 22, 10)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.corner_radius_top_right = cut
	box.corner_radius_bottom_left = cut
	box.corner_detail = 1
	box.anti_aliasing = true
	box.content_margin_left = margins.x
	box.content_margin_top = margins.y
	box.content_margin_right = margins.z
	box.content_margin_bottom = margins.w
	return box


## Flat square-ended bar pair: backing `#1c1e21`, fill in the caller's colour (§6.1).
static func bar_styles(fill: Color, height := 12) -> Array[StyleBoxFlat]:
	var back := StyleBoxFlat.new()
	back.bg_color = Color("#1c1e21")
	back.content_margin_top = height
	var fore := StyleBoxFlat.new()
	fore.bg_color = fill
	fore.content_margin_top = height
	return [back, fore]


static func apply_bar(bar: ProgressBar, fill: Color, height := 12) -> void:
	var styles := bar_styles(fill, height)
	bar.add_theme_stylebox_override(&"background", styles[0])
	bar.add_theme_stylebox_override(&"fill", styles[1])
	bar.custom_minimum_size.y = height
	bar.show_percentage = false
	bar.max_value = 100.0


# --- Text ----------------------------------------------------------------------

static func label(text: String, variation: StringName, color := Color(0, 0, 0, 0)) -> Label:
	var node := Label.new()
	node.text = text
	node.theme_type_variation = variation
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if color.a > 0.0:
		node.add_theme_color_override(&"font_color", color)
	return node


static func mono(text: String, size := 13, color := STEEL) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_override(&"font", FONT_MONO)
	node.add_theme_font_size_override(&"font_size", size)
	node.add_theme_color_override(&"font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func mono_bold(text: String, size := 13, color := BONE) -> Label:
	var node := mono(text, size, color)
	node.add_theme_font_override(&"font", FONT_MONO_BOLD)
	return node


static func display(text: String, size := 34, color := BONE) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_override(&"font", FONT_DISPLAY_SEMI)
	node.add_theme_font_size_override(&"font_size", size)
	node.add_theme_color_override(&"font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## In-world / HUD text gets a 1 px void shadow instead of a panel (§6.2).
static func shadowed(node: Label) -> Label:
	node.add_theme_color_override(&"font_shadow_color", Color(VOID, 0.8))
	node.add_theme_constant_override(&"shadow_offset_x", 1)
	node.add_theme_constant_override(&"shadow_offset_y", 1)
	node.add_theme_constant_override(&"shadow_outline_size", 3)
	return node


# --- Chips ---------------------------------------------------------------------

static func chip(text: String, fill := ACID, text_color := VOID) -> PanelContainer:
	var holder := PanelContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := chamfer(fill, fill, 0, 6, Vector4(8, 1, 8, 1))
	holder.add_theme_stylebox_override(&"panel", box)
	holder.add_child(mono_bold(text, 13, text_color))
	return holder


static func outline_chip(text: String, line := ACID, text_color := ACID) -> PanelContainer:
	var holder := PanelContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_theme_stylebox_override(&"panel", chamfer(Color(VOID, 0.6), line, 1, 6, Vector4(8, 1, 8, 1)))
	holder.add_child(mono_bold(text, 13, text_color))
	return holder


## Multiplier applied to every canvas-drawn string by the HUD drawers, so the accessibility type
## scale reaches text that is not a Label. Kept in sync by RunnerHud.apply_scale().
static var type_scale := 1.0


## A canvas-drawn font size, scaled by the accessibility type setting.
static func fs(size: int) -> int:
	return maxi(int(round(float(size) * type_scale)), 6)


# --- Marker shapes (accessibility: shape in addition to colour) -----------------

## Draws one HUD marker. `kind` picks both the shape and the semantic the style guide assigns:
## objective = dart, enemy = square, interact = diamond, pickup = plus, extraction = chevron,
## ally = circle, waypoint = ring. Shapes stay readable without colour.
static func draw_marker(ci: CanvasItem, at: Vector2, kind: StringName, color: Color,
		radius := 6.0, filled := true, width := 2.0) -> void:
	# Colour-only mode: everything collapses to a dot, which is the mode the switch turns off.
	if not DropSettings.colourblind_markers:
		if filled:
			ci.draw_circle(at, radius * 0.75, color)
		else:
			ci.draw_arc(at, radius * 0.8, 0.0, TAU, 24, color, width, true)
		return
	match kind:
		&"objective":
			var dart := PackedVector2Array([
				at + Vector2(0, -radius), at + Vector2(radius, radius * 0.8),
				at + Vector2(0, radius * 0.35), at + Vector2(-radius, radius * 0.8),
			])
			if filled:
				ci.draw_colored_polygon(dart, color)
			else:
				ci.draw_polyline(dart + PackedVector2Array([dart[0]]), color, width, true)
		&"enemy":
			var box := Rect2(at - Vector2(radius, radius) * 0.85, Vector2(radius, radius) * 1.7)
			if filled:
				ci.draw_rect(box, color)
			else:
				ci.draw_rect(box, color, false, width)
		&"interact":
			var diamond := PackedVector2Array([
				at + Vector2(0, -radius), at + Vector2(radius, 0),
				at + Vector2(0, radius), at + Vector2(-radius, 0),
			])
			if filled:
				ci.draw_colored_polygon(diamond, color)
			else:
				ci.draw_polyline(diamond + PackedVector2Array([diamond[0]]), color, width, true)
		&"pickup":
			ci.draw_line(at + Vector2(-radius, 0), at + Vector2(radius, 0), color, width, true)
			ci.draw_line(at + Vector2(0, -radius), at + Vector2(0, radius), color, width, true)
		&"extraction":
			ci.draw_polyline(PackedVector2Array([
				at + Vector2(-radius, -radius * 0.5), at + Vector2(0, radius * 0.5),
				at + Vector2(radius, -radius * 0.5),
			]), color, width, true)
		&"ally":
			ci.draw_arc(at, radius * 0.85, 0.0, TAU, 20, color, width, true)
		_:
			if filled:
				ci.draw_circle(at, radius * 0.7, color)
			else:
				ci.draw_arc(at, radius * 0.8, 0.0, TAU, 24, color, width, true)


## Semantic colour per marker kind (§6.2: objectives acid, threats red, allies cyan).
static func marker_color(kind: StringName) -> Color:
	match kind:
		&"objective", &"extraction":
			return ACID
		&"enemy":
			return SIGNAL_RED
		&"ally":
			return CYAN
		&"interact", &"pickup":
			return SAFETY_ORANGE
		_:
			return BONE


# --- Backdrop ------------------------------------------------------------------

const GRID_SHADER := preload("res://ui/shaders/grid_backdrop.gdshader")
const HAZARD_SHADER := preload("res://ui/shaders/hazard_stripes.gdshader")


## Full-bleed void backdrop: acid registration grid with scanlines and vignette (§6.1), plus the
## scrolling hazard band on the bottom edge.
static func build_backdrop(parent: Control, hazard := true) -> Control:
	var root := Control.new()
	root.name = "Backdrop"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(root)
	_layered(root, GRID_SHADER, "Grid")
	if hazard:
		var band := ColorRect.new()
		band.name = "HazardBand"
		var mat := ShaderMaterial.new()
		mat.shader = HAZARD_SHADER
		band.material = mat
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		band.offset_top = -14.0
		band.offset_bottom = 0.0
		root.add_child(band)
	return root


static func _layered(parent: Control, shader: Shader, node_name: String) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = node_name
	var mat := ShaderMaterial.new()
	mat.shader = shader
	rect.material = mat
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(rect)
	return rect


## Corner registration marks that frame a screen (§6.1's 64 px acid `+` grid accents).
static func build_corner_marks(parent: Control, margin := MENU_MARGIN) -> Control:
	var root := Control.new()
	root.name = "CornerMarks"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.draw.connect(func() -> void:
		var size := root.size
		var color := Color(ACID, 0.55)
		for corner: Vector2 in [Vector2(margin, margin), Vector2(size.x - margin, margin),
				Vector2(margin, size.y - margin - 14), Vector2(size.x - margin, size.y - margin - 14)]:
			root.draw_line(corner - Vector2(9, 0), corner + Vector2(9, 0), color, 1.0)
			root.draw_line(corner - Vector2(0, 9), corner + Vector2(0, 9), color, 1.0)
	)
	parent.add_child(root)
	return root


# --- Settings widgets ----------------------------------------------------------

## A settings stepper: title on the left, ◀ value ▶ on the right. The readout is the truth, so
## screens ask the row for its value instead of keeping a second copy.
class StepperRow:
	extends HBoxContainer

	var value: float
	var step: float
	var minimum: float
	var maximum: float
	var formatter: Callable
	var callback: Callable
	var readout: Label
	var value_label: Label

	func _init(title: String, initial: float, min_value: float, max_value: float, step_size: float,
			value_formatter: Callable, on_change: Callable, label_width := 300.0) -> void:
		value = initial
		step = step_size
		minimum = min_value
		maximum = max_value
		formatter = value_formatter
		callback = on_change
		add_theme_constant_override(&"separation", 8)
		value_label = DropUi.mono(title, 13, DropUi.BONE)
		value_label.custom_minimum_size.x = label_width
		value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(value_label)
		var back := _arrow("◀", -1.0)
		add_child(back)
		readout = DropUi.mono_bold("", 16, DropUi.ACID)
		readout.custom_minimum_size.x = 132.0
		readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(readout)
		add_child(_arrow("▶", 1.0))
		refresh()

	func _arrow(glyph: String, direction: float) -> Button:
		var button := Button.new()
		button.text = glyph
		button.add_theme_font_size_override(&"font_size", 18)
		button.custom_minimum_size = Vector2(52, 40)
		button.pressed.connect(func() -> void: nudge(step * direction))
		return button

	func nudge(amount: float) -> void:
		set_value(snappedf(value + amount, step), true)

	func set_value(next: float, fire := false) -> void:
		value = clampf(next, minimum, maximum)
		refresh()
		if fire:
			callback.call(value)

	func refresh() -> void:
		if readout:
			readout.text = String(formatter.call(value))


## An inline option set: the selected option is acid-filled, the rest are dark bars (§6.1).
static func option_row(title: String, options: Array, selected: int, callback: Callable,
		label_width := 300.0, option_width := 104.0) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var label := mono(title, 13, BONE)
	label.custom_minimum_size.x = label_width
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var buttons: Array[Button] = []
	for i in options.size():
		var button := Button.new()
		button.text = String(options[i])
		button.toggle_mode = true
		button.button_pressed = i == selected
		button.add_theme_font_size_override(&"font_size", 16)
		button.custom_minimum_size = Vector2(option_width, 40)
		button.set_meta(&"option_index", i)
		button.pressed.connect(func() -> void:
			for other in buttons:
				other.button_pressed = other == button
			callback.call(i))
		row.add_child(button)
		buttons.append(button)
	row.set_meta(&"option_buttons", buttons)
	row.set_meta(&"select_option", func(index: int) -> void:
		for i in buttons.size():
			buttons[i].button_pressed = i == index)
	return row


## An on/off row. The switch itself is the button, so a mouse click and a pad confirm do the same
## thing, and the label says the state in words as well as colour.
static func toggle_row(title: String, value: bool, callback: Callable,
		label_width := 300.0) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var label := mono(title, 13, BONE)
	label.custom_minimum_size.x = label_width
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var button := Button.new()
	button.toggle_mode = true
	button.button_pressed = value
	button.text = "ON" if value else "OFF"
	button.add_theme_font_size_override(&"font_size", 16)
	button.custom_minimum_size = Vector2(104, 40)
	button.name = "Toggle_%s" % title.to_lower().replace(" ", "_")
	button.pressed.connect(func() -> void:
		var next := not button.button_pressed
		button.button_pressed = next
		button.text = "ON" if next else "OFF"
		callback.call(next))
	row.add_child(button)
	return row


## Puts focus on the first focusable control, so keyboard and controller navigation always have
## somewhere to start on a screen the player just landed on (§6.1: focus is always shown).
static func focus_first(parent: Node) -> Control:
	for node in parent.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if button and button.is_visible_in_tree() and button.focus_mode != Control.FOCUS_NONE:
			button.grab_focus()
			return button
	for node in parent.find_children("*", "Control", true, false):
		var control := node as Control
		if control and control.focus_mode != Control.FOCUS_NONE and control.is_visible_in_tree():
			control.grab_focus()
			return control
	return null


# --- Screen header -------------------------------------------------------------

## The chassis every shell screen shares: backdrop, corner marks, kicker, hero title, lowercase note
## and the acid rule. Returns the pieces so a screen can stage them in its own boot sequence, plus
## `content_y`, the first row of free space below the header. Metrics are derived from the title size
## so a heading can never grow into the note line.
static func screen_header(parent: Control, kicker: String, title: String, note: String,
		title_size := 76) -> Dictionary:
	var kicker_label := mono_bold(kicker, 13, ACID)
	kicker_label.position = Vector2(MENU_MARGIN, 84)
	parent.add_child(kicker_label)

	var heading := GlitchLabel.new()
	heading.text = title
	heading.font_size = title_size
	heading.color = BONE
	heading.min_interval = 5.0
	heading.max_interval = 9.0
	heading.position = Vector2(MENU_MARGIN - 4, 98)
	heading.size = Vector2(1500, int(title_size * 1.16))
	parent.add_child(heading)

	var note_label := mono(note, 15, STEEL)
	note_label.position = Vector2(MENU_MARGIN, 98 + int(title_size * 1.2) + 2)
	parent.add_child(note_label)

	var rule_y := 98 + int(title_size * 1.2) + 30
	var rule := ColorRect.new()
	rule.color = Color(ACID, 0.45)
	rule.position = Vector2(MENU_MARGIN, rule_y)
	rule.size = Vector2(1680, 1)
	parent.add_child(rule)

	return {
		"kicker": kicker_label, "title": heading, "note": note_label, "rule": rule,
		"content_y": float(rule_y + 18),
	}


## The one-line key hint every screen prints bottom-right, so hints never contradict the binds.
static func footer_hint(parent: Control, text: String) -> Label:
	var hint := mono(text, 11, Color(STEEL, 0.75))
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.offset_right = -MENU_MARGIN
	hint.offset_top = -46.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(hint)
	return hint


## The build stamp every screen prints: top-right, on the kicker line, where a bottom action row
## cannot cover it.
static func footer_build(parent: Control) -> Label:
	var build := mono(BUILD_LINE, 11, Color(STEEL, 0.7))
	build.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	build.offset_right = -MENU_MARGIN
	build.offset_top = 84.0
	build.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(build)
	return build


# --- Formatting ----------------------------------------------------------------

static func index_string(value: int) -> String:
	return "%02d" % value


static func time_string(seconds: float) -> String:
	var whole := int(maxf(seconds, 0.0))
	return "%02d:%02d" % [whole / 60, whole % 60]


static func metres_string(metres: float) -> String:
	if metres >= 1000.0:
		return "%.1f KM" % (metres / 1000.0)
	return "%d M" % int(round(metres))
