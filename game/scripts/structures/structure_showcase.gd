## Shared shell for the CAPY-20 structure showcase levels.
##
## Each showcase is a small playable slice of one structure kit standing on its own grid: it spawns
## the selected runner with the shared third-person controller, wires the HUD and pause menu, and
## switches lighting presets (F2 / `debug_cycle_environment`) so the same geometry can be judged
## under every style-guide preset. Subclasses fill `build_world()` and report their spawn point.
##
## The levels are art and traversal proof, not missions: they never depend on the objective chain.
class_name StructureShowcase
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const PRESETS: Array[Dictionary] = [
	{"name": "Exterior Haze", "scene": "res://environments/preset_exterior_haze.tscn"},
	{"name": "Drop Storm", "scene": "res://environments/preset_drop_storm.tscn"},
	{"name": "Interior Facility", "scene": "res://environments/preset_interior_facility.tscn"},
]

## Fog tuning per preset index. The presets are authored for the whole island; a 60 m structure
## needs the haze pulled back to the style guide's target (a landmark at 40-90 m keeps 30-60% of its
## contrast) or the kit disappears into grey soup by the second deck.
const FOG_TUNING := {
	0: {"volumetric_fog_density": 0.0068, "volumetric_fog_gi_inject": 0.3,
		"volumetric_fog_ambient_inject": 0.06, "volumetric_fog_length": 110.0,
		"fog_density": 0.0021, "fog_light_color": Color("9FB9C9")},
	1: {"volumetric_fog_density": 0.011, "volumetric_fog_ambient_inject": 0.03,
		"volumetric_fog_length": 120.0, "fog_density": 0.0035, "fog_light_color": Color("4D6B74")},
	2: {"volumetric_fog_density": 0.009, "volumetric_fog_ambient_inject": 0.02,
		"volumetric_fog_length": 80.0},
}

## Grading per preset. The island presets lift shadow into pastel haze, which suits its own shots but
## turns a 60 m kit into grey soup: an independent review asked for true blacks, saturated accents and
## practicals that read at distance. Each entry scales the preset's ambient and adds a contrast and
## saturation grade, leaving the preset's own sun, sky and fog colour alone.
const GRADING := {
	0: {"ambient": 0.55, "exposure": 1.0, "contrast": 1.14, "saturation": 1.2},
	1: {"ambient": 0.45, "exposure": 1.08, "contrast": 1.18, "saturation": 1.22},
	2: {"ambient": 0.62, "exposure": 1.0, "contrast": 1.1, "saturation": 1.16},
}

## Which preset the level opens on.
@export var start_preset := 0
@export var spawn_player := true
@export var kill_height := -40.0

var player: ThirdPersonCharacter
var preset_index := 0
var builder: StructureBuilder
var sparks: SparkSpawner
## Named anchors other systems (captures, objectives) can snap to, keyed by name.
var hooks: Dictionary = {}

@onready var _hud: RunnerHud = get_node_or_null(^"UI/HUD")
@onready var _pause: CanvasLayer = get_node_or_null(^"PauseMenu")


func _ready() -> void:
	_build()
	if spawn_player:
		_spawn_player()
	apply_preset(start_preset)


func _build() -> void:
	var root := Node3D.new()
	root.name = "Structure"
	add_child(root)
	_add_ground()
	builder = StructureBuilder.new(root, kit_id())
	sparks = SparkSpawner.new()
	sparks.name = "Sparks"
	root.add_child(sparks)
	build_world()
	builder.commit()
	hooks["spawn"] = spawn_point()


## The surface the structure stands on. Empty means the kit floats, which no showcase should do.
func ground() -> Dictionary:
	return {}


## A slab or sea surface under the kit, so a showcase never reads as geometry in grey fog.
func _add_ground() -> void:
	var spec := ground()
	if spec.is_empty():
		return
	var size := float(spec.get("size", 260.0))
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = spec.get("colour", Color("2A2E2E"))
	mat.roughness = float(spec.get("roughness", 0.94))
	mat.metallic = float(spec.get("metallic", 0.0))
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = plane
	mi.material_override = mat
	mi.position = Vector3(0.0, float(spec.get("height", 0.0)), 0.0)
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(size, 1.0, size)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.position = mi.position - Vector3(0.0, 0.5, 0.0)
	body.add_child(cs)
	add_child(body)


## The kit id this level assembles ("oil", "derelict", "facility" or "future").
func kit_id() -> String:
	return "oil"


## Places the level's geometry with `builder` and its electricity with `sparks`.
func build_world() -> void:
	pass


## Where the runner starts, in world space.
func spawn_point() -> Vector3:
	return Vector3(0, 1, 0)


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.name = "Player"
	player.definition = Game.selected
	add_child(player)
	var spawn := spawn_point()
	player.global_position = spawn
	player.model_root.rotation.y = float(hooks.get("spawn_yaw", 0.0))
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(float(hooks.get("spawn_yaw", 0.0)))
	if _hud:
		_hud.bind_player(player)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_cycle_environment"):
		apply_preset((preset_index + 1) % PRESETS.size())
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(_delta: float) -> void:
	if player and player.global_position.y < kill_height:
		_respawn()


func _respawn() -> void:
	if player == null:
		return
	player.velocity = Vector3.ZERO
	player.global_position = spawn_point()
	player.reset_physics_interpolation()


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
	_tune_fog()
	_grade()
	if _hud:
		_hud.set_lighting_name(preset.name)


func _tune_fog() -> void:
	var table: Dictionary = FOG_TUNING.get(preset_index, {})
	if table.is_empty():
		return
	for node in find_children("*", "WorldEnvironment", true, false):
		var world := node as WorldEnvironment
		if world.environment == null:
			continue
		var env: Environment = world.environment.duplicate()
		for key in table:
			env.set(key, table[key])
		world.environment = env
		return


## Crushes the preset's shadow lift and saturates its accents, so lit cells and painted bands read.
func _grade() -> void:
	var table: Dictionary = GRADING.get(preset_index, {})
	if table.is_empty():
		return
	for node in find_children("*", "WorldEnvironment", true, false):
		var world := node as WorldEnvironment
		if world.environment == null:
			continue
		var env: Environment = world.environment
		env.ambient_light_energy *= float(table.get("ambient", 1.0))
		env.tonemap_exposure = float(table.get("exposure", 1.0))
		env.adjustment_enabled = true
		env.adjustment_contrast = float(table.get("contrast", 1.0))
		env.adjustment_saturation = float(table.get("saturation", 1.0))
		return


## Length of the level's intended route in metres, used by the smoke suite to report traversal.
func route_length() -> float:
	return float(hooks.get("route_length", 0.0))
