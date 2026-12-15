## The ID chip that comes off a cleared WARDEN (references/chip.jpeg): a graphite cartridge with a
## pink CAPTAIN label, gold contacts and a pink pickup glow. Mission objectives consume
## TakedownSystem.chip_retrieved; this node only owns the prop and its pickup state.
class_name IdChip
extends Node3D

signal collected(chip_id: StringName)

const GLOW := Color("#e64367")

var chip_id: StringName = &"captain"
var _time := 0.0
var _model: Node3D
var _label: Label3D
var _taken := false


func _ready() -> void:
	add_to_group(&"id_chip")
	var scene := load("res://assets/props/chip/chip.glb") as PackedScene
	if scene:
		_model = scene.instantiate() as Node3D
		_model.scale = Vector3.ONE * 0.85
		add_child(_model)
	_label = Label3D.new()
	_label.text = "ID // CAPTAIN\n[ E ] TAKE"
	_label.font = load("res://assets/ui/fonts/SpaceMono-Bold.ttf") as Font
	_label.font_size = 42
	_label.pixel_size = 0.0016
	_label.modulate = GLOW
	_label.outline_size = 8
	_label.outline_modulate = Color(0, 0, 0, 0.85)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3.UP * 0.28
	add_child(_label)
	var light := OmniLight3D.new()
	light.light_color = GLOW
	light.light_energy = 1.4
	light.omni_range = 2.2
	add_child(light)


func setup(id: StringName) -> void:
	chip_id = id


func _process(delta: float) -> void:
	_time += delta
	if _model:
		_model.rotation.y = _time * 1.6
		_model.position.y = sin(_time * 2.2) * 0.03
	if _label:
		_label.modulate.a = 0.7 + sin(_time * 4.0) * 0.3


func collect() -> StringName:
	if _taken:
		return &""
	_taken = true
	collected.emit(chip_id)
	queue_free()
	return chip_id
