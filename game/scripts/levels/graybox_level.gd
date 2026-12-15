## Graybox test range: spawns the selected runner, wires the HUD and pause menu, and cycles
## the lighting presets (F2) so every style-guide preset can be checked in one place.
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const PRESETS: Array[Dictionary] = [
	{"name": "Exterior Haze", "scene": "res://environments/preset_exterior_haze.tscn"},
	{"name": "Drop Storm", "scene": "res://environments/preset_drop_storm.tscn"},
	{"name": "Interior Facility", "scene": "res://environments/preset_interior_facility.tscn"},
]

@export var kill_height := -25.0
@export var start_preset := 0

var player: ThirdPersonCharacter
var preset_index := 0

@onready var _spawn: Marker3D = $SpawnPoint
@onready var _hud: RunnerHud = $UI/HUD
@onready var _pause: CanvasLayer = $PauseMenu


func _ready() -> void:
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.definition = Game.selected
	add_child(player)
	_respawn()
	_hud.bind_player(player)
	apply_preset(start_preset)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_cycle_environment"):
		apply_preset((preset_index + 1) % PRESETS.size())
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(_delta: float) -> void:
	if player and player.global_position.y < kill_height:
		_respawn()


func apply_preset(index: int) -> void:
	preset_index = index
	var old := get_node_or_null(^"Lighting")
	if old:
		remove_child(old)
		old.queue_free()
	var preset: Dictionary = PRESETS[index]
	var lighting := (load(preset.scene) as PackedScene).instantiate()
	lighting.name = "Lighting"
	add_child(lighting)
	move_child(lighting, 0)
	_hud.set_lighting_name(preset.name)


func _respawn() -> void:
	player.velocity = Vector3.ZERO
	player.global_position = _spawn.global_position
	player.model_root.rotation.y = _spawn.global_rotation.y
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(_spawn.global_rotation.y)
