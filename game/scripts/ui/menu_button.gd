## A menu row in the style guide's button language (§6.1): chamfered bar, Saira caps, a mono
## two-digit index outside on the left, an optional mono caption on the right, and an acid index
## that lights up with hover and keyboard focus.
class_name DropMenuButton
extends Button

@export var index := 0
@export var caption := ""
@export var accent := DropUi.ACID:
	set(value):
		accent = value
		if _index_label:
			_tint(false)

var _index_label: Label
var _caption_label: Label


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size.y = maxf(custom_minimum_size.y, 64.0)
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_theme_constant_override(&"h_separation", 16)

	_index_label = DropUi.mono_bold(DropUi.index_string(index), 15, DropUi.STEEL)
	_index_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_index_label.position = Vector2(-58, -9)
	_index_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_index_label)

	if caption != "":
		_caption_label = DropUi.mono(caption, 12, DropUi.STEEL)
		_caption_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		_caption_label.position = Vector2(-220, -8)
		_caption_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_caption_label)

	mouse_entered.connect(_tint.bind(true))
	mouse_exited.connect(_tint.bind(false))
	focus_entered.connect(_tint.bind(true))
	focus_exited.connect(_tint.bind(false))


func _tint(lit: bool) -> void:
	if _index_label == null:
		return
	_index_label.add_theme_color_override(&"font_color", accent if lit else DropUi.STEEL)
	if _caption_label:
		_caption_label.add_theme_color_override(&"font_color", DropUi.BONE if lit else DropUi.STEEL)


func set_caption(text: String) -> void:
	caption = text
	if _caption_label:
		_caption_label.text = text
