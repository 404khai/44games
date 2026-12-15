## Character select: one card per CharacterDefinition in Game.characters, a turntable preview
## and a detail panel. Adding a runner only needs a new .tres in Game.characters.
extends Control

const PLACEHOLDER_SCENE := preload("res://scenes/player/placeholder_model.tscn")

var _shown: CharacterDefinition
var _cards: Dictionary = {}
var _preview_model: Node3D
var _group := ButtonGroup.new()

@onready var _card_list: VBoxContainer = %CardList
@onready var _turntable: Node3D = %Turntable
@onready var _name: Label = %RunnerName
@onready var _designation: Label = %Designation
@onready var _tagline: Label = %Tagline
@onready var _weapons: Label = %Weapons
@onready var _role: Label = %Role
@onready var _swatch: ColorRect = %Swatch
@onready var _mobility: ProgressBar = %Mobility
@onready var _armor: ProgressBar = %Armor
@onready var _range: ProgressBar = %Range


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in Game.characters.size():
		_add_card(i, Game.characters[i])
	%Back.pressed.connect(Game.open_main_menu)
	%Confirm.pressed.connect(_confirm)
	%Deploy.pressed.connect(_deploy)
	_preview(Game.selected)
	var card: Button = _cards[Game.selected.id]
	card.button_pressed = true
	card.grab_focus.call_deferred()


func _process(delta: float) -> void:
	_turntable.rotate_y(delta * 0.45)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
		Game.open_main_menu()
		get_viewport().set_input_as_handled()


func _add_card(index: int, definition: CharacterDefinition) -> void:
	var card := Button.new()
	card.name = "Card_%s" % definition.display_name.to_pascal_case()
	card.theme_type_variation = &"CardButton"
	card.toggle_mode = true
	card.button_group = _group
	card.custom_minimum_size = Vector2(0, 128)
	card.focus_entered.connect(_preview.bind(definition))
	card.mouse_entered.connect(_preview.bind(definition))
	card.pressed.connect(_select.bind(definition))

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 20)
	var swatch := ColorRect.new()
	swatch.color = definition.primary_color
	swatch.custom_minimum_size = Vector2(14, 0)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_constant_override(&"separation", 0)
	text.add_child(_label("%02d  //  %s" % [index + 1, definition.role], &"Index"))
	text.add_child(_label(definition.display_name, &"Subheading"))
	text.add_child(_label(definition.designation, &"Micro"))
	row.add_child(swatch)
	row.add_child(text)
	margin.add_child(row)
	card.add_child(margin)
	_card_list.add_child(card)
	_cards[definition.id] = card


func _label(text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _preview(definition: CharacterDefinition) -> void:
	if _shown == definition:
		return
	_shown = definition
	_name.text = definition.display_name
	_name.add_theme_color_override(&"font_color", definition.primary_color.lightened(0.25))
	_designation.text = definition.designation
	_tagline.text = definition.tagline
	_weapons.text = "\n".join(definition.weapons)
	_role.text = definition.role
	_swatch.color = definition.primary_color
	_mobility.value = definition.stat_mobility * 100.0
	_armor.value = definition.stat_armor * 100.0
	_range.value = definition.stat_range * 100.0
	if _preview_model:
		_preview_model.queue_free()
	var scene := definition.model_scene if definition.model_scene else PLACEHOLDER_SCENE
	_preview_model = scene.instantiate() as Node3D
	_turntable.add_child(_preview_model)
	_preview_model.scale = Vector3.ONE * definition.model_scale
	if _preview_model.has_method(&"apply_definition"):
		_preview_model.call(&"apply_definition", definition)
	if _preview_model.has_method(&"set_height"):
		_preview_model.call(&"set_height", definition.stand_height)


func _select(definition: CharacterDefinition) -> void:
	Game.select_character(definition.id)
	_preview(definition)


func _confirm() -> void:
	if _shown:
		Game.select_character(_shown.id)
	Game.open_main_menu()


func _deploy() -> void:
	if _shown:
		Game.select_character(_shown.id)
	Game.play()
