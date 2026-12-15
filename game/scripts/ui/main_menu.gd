## Main menu shell: Play, Character Select, Quit, plus the selected runner card.
extends Control

@onready var _play: Button = %Play
@onready var _title: Label = %Title
@onready var _ghost_a: Label = %GhostA
@onready var _ghost_b: Label = %GhostB
@onready var _runner_name: Label = %RunnerName
@onready var _runner_meta: Label = %RunnerMeta
@onready var _runner_role: Label = %RunnerRole
@onready var _runner_swatch: ColorRect = %RunnerSwatch
@onready var _runner_weapons: Label = %RunnerWeapons

var _glitch_timer := 2.5


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_play.pressed.connect(Game.play)
	%CharacterSelect.pressed.connect(Game.open_character_select)
	%Quit.pressed.connect(get_tree().quit)
	_show_runner(Game.selected)
	_play.grab_focus.call_deferred()


func _process(delta: float) -> void:
	_glitch_timer -= delta
	var glitching := _glitch_timer < 0.0
	_ghost_a.visible = glitching
	_ghost_b.visible = glitching
	if glitching:
		var jitter := randf_range(-10.0, 10.0)
		_ghost_a.position = _title.position + Vector2(jitter - 6.0, 0.0)
		_ghost_b.position = _title.position + Vector2(-jitter + 6.0, 0.0)
		if _glitch_timer < -0.14:
			_glitch_timer = randf_range(2.5, 5.0)


func _show_runner(definition: CharacterDefinition) -> void:
	_runner_name.text = definition.display_name
	_runner_meta.text = definition.designation
	_runner_role.text = definition.role
	_runner_swatch.color = definition.primary_color
	_runner_weapons.text = "\n".join(definition.weapons)
