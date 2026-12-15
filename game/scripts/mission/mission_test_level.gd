## Mission test bed: the whole objective chain on placeholder geometry, from the apron gate through
## SEC-02, three decks down to the charge, and back out through the extraction hold.
## Autopilot (for the recorded systems run): godot ... -- scene=... autopilot=1
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const MISSION_LAYER := preload("res://scenes/mission/mission_layer.tscn")
const PRESETS: Array[Dictionary] = [
	{"name": "Exterior Haze", "scene": "res://environments/preset_exterior_haze.tscn"},
	{"name": "Interior Facility", "scene": "res://environments/preset_interior_facility.tscn"},
	{"name": "Drop Storm", "scene": "res://environments/preset_drop_storm.tscn"},
]

@export var kill_height := -30.0
@export var autopilot := false

var player: ThirdPersonCharacter
var mission_layer: MissionLayer
var director: MissionDirector
var preset_index := 0

@onready var _spawn: Marker3D = $SpawnPoint
@onready var _pause: CanvasLayer = $PauseMenu
@onready var _hud: RunnerHud = $UI/HUD
@onready var _extraction: ExtractionZone = $Extraction/Zone


func _ready() -> void:
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.definition = Game.selected
	add_child(player)
	player.add_to_group(&"player")
	_respawn()
	_hud.bind_player(player)
	apply_preset(preset_index)
	mission_layer = MISSION_LAYER.instantiate() as MissionLayer
	add_child(mission_layer)
	director = mission_layer.director
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _autopilot_requested():
		_run_autopilot()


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
	if _hud:
		_hud.set_lighting_name(preset.name)


func _respawn() -> void:
	player.velocity = Vector3.ZERO
	player.global_position = _spawn.global_position
	player.model_root.rotation.y = _spawn.global_rotation.y
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(_spawn.global_rotation.y)


# --- Recorded systems run -----------------------------------------------------

func _autopilot_requested() -> bool:
	if autopilot:
		return true
	for arg in OS.get_cmdline_user_args():
		if arg == "autopilot=1":
			return true
	return false


func _run_autopilot() -> void:
	await _wait(0.6)
	print("autopilot: throw the gate")
	await _walk_to(Vector3(0.0, 0.0, 24.0))
	await _walk_to(Vector3(0.0, 0.0, 15.0))
	await _wait(0.5)
	print("autopilot: take down WD-00")
	_stand_at(Vector3(4.6, 0.2, 7.6), $Facility/Officer)
	await _wait(0.4)
	_interact()
	await _wait(1.0)
	print("autopilot: take the chip")
	_stand_at(Vector3(5.1, 0.2, 7.4), $Facility/Officer/Chip)
	await _wait(0.35)
	_interact()
	await _wait(0.4)
	print("autopilot: slice the duty log")
	_stand_at(Vector3(-5.9, 0.2, 2.3), $Facility/DutyTerminal)
	await _wait(0.3)
	_interact()
	await _wait(0.3)
	print("autopilot: SEC-02 reader")
	await _walk_to(Vector3(0.0, 0.0, -3.4))
	await _wait(1.4)
	print("autopilot: deck one")
	await _walk_to(Vector3(0.0, 0.0, -12.0))
	await _wait(0.3)
	print("autopilot: med kit on deck two")
	_teleport(Vector3(0.0, -3.6, -30.0))
	await _wait(0.3)
	_stand_at(Vector3(5.6, -4.0, -35.4), $DeckTwo/Medkit_DeckTwo)
	await _wait(0.35)
	_interact()
	await _wait(0.3)
	print("autopilot: three decks down")
	_teleport(Vector3(0.0, -7.6, -54.5))
	await _wait(0.4)
	print("autopilot: the chamber")
	await _walk_to(Vector3(0.0, -8.0, -62.0))
	await _wait(0.4)
	print("autopilot: lift the charge")
	_stand_at(Vector3(0.0, -7.8, -67.4), $Bomb)
	await _wait(0.4)
	_interact()
	await _wait(0.9)
	print("autopilot: drop it, take it back up")
	director.drop_carried()
	await _wait(0.9)
	_stand_at(Vector3(0.0, -7.8, -67.4), $Bomb)
	await _wait(0.3)
	_interact()
	await _wait(0.6)
	print("autopilot: carry it out")
	_teleport(Vector3(-16.0, 0.1, 34.5))
	await _wait(0.4)
	await _walk_to(Vector3(-16.0, 0.0, 40.0))
	var healed := false
	var guard := 0
	while not director.finished and guard < 2400:
		await get_tree().physics_frame
		guard += 1
		if not healed and guard == 240 and director.bridge.health < director.bridge.max_health:
			healed = true
			director.heal_runner()
	await _wait(1.6)
	print("autopilot: done, stats %s" % [director.mission_stats()])


func _walk_to(target: Vector3) -> void:
	var flat := Vector3(target.x - player.global_position.x, 0.0, target.z - player.global_position.z)
	if flat.length() < 0.4:
		return
	player.camera_rig.snap_to(atan2(-flat.x, -flat.z))
	Input.action_press(&"move_forward")
	for i in 900:
		await get_tree().physics_frame
		var here := player.global_position
		if Vector2(here.x - target.x, here.z - target.z).length() < 0.8:
			break
	Input.action_release(&"move_forward")
	await get_tree().physics_frame


func _stand_at(at: Vector3, look_at_node: Node3D) -> void:
	_teleport(at)
	if look_at_node:
		var to := look_at_node.global_position - player.global_position
		player.camera_rig.snap_to(atan2(-to.x, -to.z), deg_to_rad(-14.0))
		player.model_root.rotation.y = atan2(-to.x, -to.z)


func _teleport(at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	player.reset_physics_interpolation()


func _interact() -> void:
	if not director.try_interact():
		push_warning("autopilot: nothing to interact with")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
