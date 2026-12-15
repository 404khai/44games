## The movement gym: spawns the selected runner at station 01 and walks them up the whole parkour
## kit. HUD speed readout is live, F2 cycles the lighting presets, R respawns, and falling off the
## lane puts you back at the spawn.
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const PRESETS: Array[Dictionary] = [
	{"name": "Exterior Haze", "scene": "res://environments/preset_exterior_haze.tscn"},
	{"name": "Interior Facility", "scene": "res://environments/preset_interior_facility.tscn"},
	{"name": "Drop Storm", "scene": "res://environments/preset_drop_storm.tscn"},
]

@export var kill_height := -22.0
@export var start_preset := 0
@export var title := "// SECTOR 44  -  MOVEMENT GYM"

var player: ThirdPersonCharacter
var preset_index := 0

@onready var _spawn: Marker3D = $SpawnPoint
@onready var _hud: RunnerHud = $UI/HUD
@onready var _pause: CanvasLayer = $PauseMenu

var _readout: Label


func _ready() -> void:
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.definition = Game.selected
	add_child(player)
	_respawn()
	_hud.bind_player(player)
	_hud.set_zone("DROP", title.to_upper())
	_build_readout()
	apply_preset(start_preset)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The movement readout the shared HUD does not carry: gait, stamina and the thruster charge,
## in the HUD's own type. Skin-agnostic so it survives a HUD redesign.
func _build_readout() -> void:
	_readout = Label.new()
	_readout.name = "MotionReadout"
	_readout.theme_type_variation = &"MicroAccent"
	_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_readout.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_readout.position = Vector2(-170.0, -52.0)
	_readout.custom_minimum_size = Vector2(340.0, 20.0)
	$UI.add_child(_readout)


func _process(_delta: float) -> void:
	if _readout == null or player == null:
		return
	_readout.text = "%s  //  STAMINA %3.0f  //  THRUST %s%s" % [
		_gait(), player.stamina,
		"#" if player.thruster_charges > 0 else "-",
		"  BURN" if player.thruster_exhaust > 0.0 else ""]


func _gait() -> String:
	if player.state == &"slide":
		return "SLIDE"
	if player.is_sprinting:
		return "SPRINT"
	if player.is_crouching:
		return "CROUCH"
	if player.get_horizontal_speed() > player.walk_speed + 0.2:
		return "RUN"
	if player.get_horizontal_speed() > 0.2:
		return "WALK"
	return "IDLE"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_cycle_environment"):
		apply_preset((preset_index + 1) % PRESETS.size())
	elif event is InputEventKey and event.pressed and event.keycode == KEY_R:
		_respawn()
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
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
	player.reset_movement_state()
	player.global_position = _spawn.global_position
	player.model_root.rotation.y = _spawn.global_rotation.y
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(_spawn.global_rotation.y)


## Put the runner at a station's approach marker, facing down the lane. Used by the gym and tests.
func warp_to(marker_name: String) -> bool:
	var marker := find_child(marker_name, true, false) as Marker3D
	if marker == null:
		return false
	player.velocity = Vector3.ZERO
	player.global_position = marker.global_position
	player.model_root.rotation.y = marker.global_rotation.y
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(marker.global_rotation.y)
	return true


func station_markers() -> PackedStringArray:
	var out: PackedStringArray = []
	for node in find_children("Approach_*", "Marker3D", true, false):
		out.append(node.name)
	out.sort()
	return out
