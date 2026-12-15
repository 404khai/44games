## Bootstraps ui/theme/drop_theme.tres from the HUD/UI language in docs/style-guide.md.
## Run: tools/run_tool.sh build_theme
extends RefCounted

const VOID := Color("#0a0b0d")
const PANEL := Color("#111316")
const LINE := Color("#2a2e33")
const LINE_BRIGHT := Color("#3a3f45")
const TEXT := Color("#e6e8e3")
const TEXT_DIM := Color("#8e9499")
const TEXT_OFF := Color("#4a4f55")
const ACID := Color("#c8ff1e")

const MONO := "res://assets/ui/fonts/SpaceMono-Regular.ttf"
const MONO_BOLD := "res://assets/ui/fonts/SpaceMono-Bold.ttf"
const DISPLAY := "res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf"
const DISPLAY_SEMI := "res://assets/ui/fonts/SairaExtraCondensed-SemiBold.ttf"


func run() -> int:
	var theme := Theme.new()
	var mono: Font = load(MONO)
	var mono_bold: Font = load(MONO_BOLD)
	var display: Font = load(DISPLAY)
	var display_semi: Font = load(DISPLAY_SEMI)
	theme.default_font = mono
	theme.default_font_size = 18

	theme.set_color("font_color", "Label", TEXT)

	# Buttons: chamfered bars (top-right / bottom-left), acid fill when pressed.
	theme.set_font("font", "Button", display_semi)
	theme.set_font_size("font_size", "Button", 36)
	theme.set_stylebox("normal", "Button", _chamfer(Color(VOID, 0.9), LINE_BRIGHT, 1, 12))
	var hover := _chamfer(Color("#15180f"), ACID, 1, 12)
	hover.border_width_left = 6
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", _chamfer(ACID, ACID, 1, 12))
	theme.set_stylebox("hover_pressed", "Button", _chamfer(ACID, ACID, 1, 12))
	var focus := _chamfer(Color(0, 0, 0, 0), ACID, 2, 12)
	focus.draw_center = false
	theme.set_stylebox("focus", "Button", focus)
	theme.set_stylebox("disabled", "Button", _chamfer(Color(VOID, 0.6), LINE, 1, 12))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", ACID)
	theme.set_color("font_focus_color", "Button", ACID)
	theme.set_color("font_pressed_color", "Button", VOID)
	theme.set_color("font_hover_pressed_color", "Button", VOID)
	theme.set_color("font_disabled_color", "Button", TEXT_OFF)
	theme.set_constant("h_separation", "Button", 16)

	# Panels.
	theme.set_stylebox("panel", "PanelContainer", _chamfer(Color(PANEL, 0.92), LINE, 1, 14))
	theme.set_stylebox("panel", "Panel", _chamfer(Color(PANEL, 0.92), LINE, 1, 14))

	# Progress bars: flat, square, acid fill.
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color("#1c1e21")
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = ACID
	theme.set_stylebox("background", "ProgressBar", bar_bg)
	theme.set_stylebox("fill", "ProgressBar", bar_fill)
	theme.set_color("font_color", "ProgressBar", VOID)
	theme.set_font_size("font_size", "ProgressBar", 1)

	# Label variations.
	_label_variation(theme, "Title", display, 220, ACID)
	_label_variation(theme, "Heading", display, 72, TEXT)
	_label_variation(theme, "Subheading", display_semi, 34, TEXT)
	_label_variation(theme, "Micro", mono, 13, TEXT_DIM)
	_label_variation(theme, "MicroAccent", mono_bold, 13, ACID)
	_label_variation(theme, "Body", mono, 16, TEXT)
	_label_variation(theme, "Index", mono_bold, 15, TEXT_DIM)

	# Accent chip: small acid tag with black text.
	theme.set_type_variation("AccentChip", "PanelContainer")
	var chip := _chamfer(ACID, ACID, 0, 6)
	chip.content_margin_left = 8
	chip.content_margin_right = 8
	chip.content_margin_top = 1
	chip.content_margin_bottom = 1
	theme.set_stylebox("panel", "AccentChip", chip)
	_label_variation(theme, "ChipLabel", mono_bold, 13, VOID)

	# Character cards: big selectable buttons.
	theme.set_type_variation("CardButton", "Button")
	theme.set_stylebox("normal", "CardButton", _chamfer(Color("#0e1013"), LINE_BRIGHT, 1, 22))
	theme.set_stylebox("hover", "CardButton", _chamfer(Color("#121510"), ACID, 2, 22))
	theme.set_stylebox("pressed", "CardButton", _chamfer(Color("#121510"), ACID, 3, 22))
	theme.set_stylebox("hover_pressed", "CardButton", _chamfer(Color("#121510"), ACID, 3, 22))
	var card_focus := _chamfer(Color(0, 0, 0, 0), ACID, 2, 22)
	card_focus.draw_center = false
	theme.set_stylebox("focus", "CardButton", card_focus)

	var err := ResourceSaver.save(theme, "res://ui/theme/drop_theme.tres")
	print("theme written (err %d)" % err)
	return err


func _chamfer(fill: Color, border: Color, border_width: int, cut: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.corner_radius_top_right = cut
	box.corner_radius_bottom_left = cut
	box.corner_detail = 1
	box.anti_aliasing = true
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box


func _label_variation(theme: Theme, variation: String, font: Font, size: int, color: Color) -> void:
	theme.set_type_variation(variation, "Label")
	theme.set_font("font", variation, font)
	theme.set_font_size("font_size", variation, size)
	theme.set_color("font_color", variation, color)
