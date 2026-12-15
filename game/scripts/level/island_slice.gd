## The vertical slice, played end to end: drop zone on the plateau, the exterior traverse, the
## facility's four levels and the bomb chamber, then out through the shaft to the extraction point.
##
## The mission chain is exposed through SliceDirector; combat, AI and inventory threads can drive
## it with `complete(id)`, `grant_clearance(token)` and the objective resources it owns.
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")

@export var start_area := "drop"
@export var spawn_player := true
@export var auto_advance := true

var player: ThirdPersonCharacter
var director: SliceDirector
var terrain: IslandTerrain
var hooks: Dictionary = {}

var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _interior_env: Environment
var _exterior_env: Environment
var _inside := false

@onready var _hud: RunnerHud = get_node_or_null(^"UI/HUD")
@onready var _pause: CanvasLayer = get_node_or_null(^"PauseMenu")


func _ready() -> void:
	terrain = LevelParts.make_terrain(self)
	_merge(LevelParts.make_exterior(self, terrain))
	_merge(LevelParts.make_facility(self))
	LevelParts.make_vegetation(self, terrain)
	LevelParts.tune_environment(self)
	_setup_lighting()
	_setup_director()
	_setup_gates()
	if spawn_player:
		_spawn_player()
	if _hud:
		_hud.set_lighting_name("Island + Facility")


func _merge(part_hooks: Dictionary) -> void:
	for key in part_hooks:
		hooks[key] = part_hooks[key]


## Two gate hooks the mission chain drives: the clearance door into sector B, and the pressure lock
## on the shaft's upper landing that only releases once the bomb is out.
func _setup_gates() -> void:
	var leaf: Mesh = FacilityKit.meshes().get("door_leaf")
	if leaf == null:
		return
	_add_gate(&"sector_b_gate", "ID", hooks.get("gate_door"))
	_add_gate(&"shaft_lock", "BOMB", hooks.get("shaft_door"))


func _add_gate(id: StringName, token: StringName, at: Variant) -> void:
	if at == null:
		return
	var gate := ClearanceGate.new()
	gate.name = String(id)
	gate.id = id
	gate.requires_clearance = token
	add_child(gate)
	gate.global_position = at
	gate.rotation.y = -PI * 0.5
	gate.configure(FacilityKit.meshes().get("door_leaf"), null)
	director.register_gate(gate)


func _setup_lighting() -> void:
	for node in find_children("*", "WorldEnvironment", true, false):
		_world_env = node as WorldEnvironment
		break
	for node in find_children("*", "DirectionalLight3D", true, false):
		_sun = node as DirectionalLight3D
		break
	if _world_env:
		_exterior_env = _world_env.environment
		_interior_env = (load(LevelParts.ENV_INTERIOR) as Environment).duplicate()
		for key in LevelParts.INTERIOR_FOG:
			_interior_env.set(key, LevelParts.INTERIOR_FOG[key])


func _setup_director() -> void:
	director = SliceDirector.new()
	director.name = "Director"
	director.auto_advance = auto_advance
	add_child(director)


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	var definition: CharacterDefinition = Game.selected if Game else null
	if definition:
		player.definition = definition
	add_child(player)
	player.global_position = _start_position()
	director.setup(player, LevelParts.objective_chain(hooks))
	if _hud:
		_hud.bind_player(player)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _start_position() -> Vector3:
	match start_area:
		"L0":
			return _facility_floor(Vector3(14.0, 0.2, 8.0))
		"L1":
			return _facility_floor(Vector3(14.0, -8.0 + 0.2, 10.0))
		"L2":
			return _facility_floor(Vector3(14.0, -16.0 + 0.2, 8.0))
		"L3":
			return _facility_floor(Vector3(14.0, -24.0 + 0.2, 12.0))
		_:
			return hooks.get("drop", Vector3.ZERO) + Vector3(0, 1.2, 0)


func _facility_floor(local: Vector3) -> Vector3:
	return LevelParts.FACILITY_ORIGIN + local + Vector3(0, 1.1, 0)


func _physics_process(_delta: float) -> void:
	if player and player.global_position.y < -80.0:
		player.global_position = _start_position()
		player.velocity = Vector3.ZERO
	if player and _world_env:
		var p := player.global_position
		var local := p - LevelParts.FACILITY_ORIGIN
		var should_be_inside := local.y < 1.5 and absf(local.x - 18.0) < 22.0 \
				and absf(local.z - 16.0) < 20.0
		if should_be_inside != _inside:
			_inside = should_be_inside
			_world_env.environment = _interior_env if _inside else _exterior_env
			if _sun:
				_sun.visible = not _inside
