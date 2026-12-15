## Grass lab: a stand built from the island's own grass, reed and shrub meshes on a flat shelf, with
## the runner, a WARDEN walking a lane through it and the dropship's wash passing overhead.
##
## It is the proof scene for docs/vegetation-interaction.md. `tests/vegetation_test.tscn` loads it
## headless and asserts the movers register, the displacement buffer moves and the surfaces resolve;
## `tools/grass_capture.tscn` walks, sprints and crouches the runner across the stand and writes a
## per-frame capture set.
extends Node3D

const PLAYER_SCENE := "res://scenes/player/player.tscn"
const WASH_SCENE := "res://scenes/vfx/airship_wash.tscn"
const WALKER_SCENE := "res://scripts/test/mover_walker.gd"
const PRESET := "res://environments/preset_exterior_haze.tscn"

## The stand: a 30 x 14 m field the runner can cross in about six seconds at a walk.
const STAND_CENTRE := Vector3(0.0, 0.0, 0.0)
const STAND_HALF := Vector2(15.0, 7.0)
const CLUMPS := 620
const REEDS := 70
const SHRUBS := 9
const SEED := 44044

var player: ThirdPersonCharacter
var walker: Node3D
var wash: VFXAirshipWash
var view_camera: Camera3D
var clump_count := 0
var build_msec := 0


func _ready() -> void:
	var started := Time.get_ticks_msec()
	add_child((load(PRESET) as PackedScene).instantiate())
	_build_ground()
	_build_stand()
	_spawn_player()
	_spawn_walker()
	_spawn_wash()
	_build_camera()
	build_msec = Time.get_ticks_msec() - started


func _build_ground() -> void:
	var body := StaticBody3D.new()
	# named like the island's terrain, and deliberately *not* labelled with a surface: the resolver's
	# own order then lets the planted stand answer for what the sole lands on, exactly as in a level
	body.name = "Terrain"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# big enough that a capture run at a slow frame rate cannot walk off it: software rendering gives
	# one process frame up to 0.13 s of physics, so a scripted walk covers metres per frame
	box.size = Vector3(600.0, 1.0, 600.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(shape)
	add_child(body)
	var plane := MeshInstance3D.new()
	plane.name = "GroundMesh"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(600.0, 600.0)
	plane.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("3B3F37")
	material.roughness = 0.95
	plane.material_override = material
	add_child(plane)


## One MultiMesh per species, dressed in the real interaction shader, and a matching cover mask for
## every instance so the audio and stealth queries read the same stand the shader bends.
func _build_stand() -> void:
	Vegetation.begin_world(null, self)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var cache := {}
	var root := Node3D.new()
	root.name = "Stand"
	add_child(root)
	var layout := {
		"grass_a": [], "grass_b": [], "reed_a": [], "shrub_a": [], "pine_a": [],
	}
	for i in CLUMPS:
		var at := Vector2(
			STAND_CENTRE.x + rng.randf_range(-STAND_HALF.x, STAND_HALF.x),
			STAND_CENTRE.z + rng.randf_range(-STAND_HALF.y, STAND_HALF.y)
		)
		var height := rng.randf_range(0.85, 1.5)
		layout["grass_a" if rng.randf() < 0.62 else "grass_b"].append(_instance(at, height, rng))
		Vegetation.register_cover(Vector3(at.x, 0.0, at.y),
			Vegetation.Cover.GRASS | Vegetation.Cover.THIN, 1.1)
	for i in REEDS:
		var at := Vector2(rng.randf_range(-STAND_HALF.x, STAND_HALF.x),
			STAND_CENTRE.z + rng.randf_range(3.5, STAND_HALF.y))
		layout["reed_a"].append(_instance(at, rng.randf_range(0.9, 1.3), rng))
		Vegetation.register_cover(Vector3(at.x, 0.0, at.y),
			Vegetation.Cover.REED | Vegetation.Cover.THIN, 1.6)
	for i in SHRUBS:
		var at := Vector2(STAND_CENTRE.x + rng.randf_range(-STAND_HALF.x, STAND_HALF.x),
			STAND_CENTRE.z + rng.randf_range(-STAND_HALF.y, -0.5))
		layout["shrub_a"].append(_instance(at, rng.randf_range(0.9, 1.25), rng))
		Vegetation.register_cover(Vector3(at.x, 0.0, at.y),
			Vegetation.Cover.SHRUB | Vegetation.Cover.LEAF, 1.7)
	# Litter shelf: two pines and a shrub on ground the grass never reached, so leaf litter is a
	# surface a body can actually stand on rather than something hidden under the stand.
	for at in [Vector2(-19.0, -12.0), Vector2(-12.0, -13.0)]:
		layout["pine_a"].append(_instance(at, 1.0, rng))
		Vegetation.register_cover(Vector3(at.x, 0.0, at.y), Vegetation.Cover.LEAF, 3.4)
	layout["shrub_a"].append(_instance(Vector2(-16.0, -14.5), 1.1, rng))
	Vegetation.register_cover(Vector3(-16.0, 0.0, -14.5),
		Vegetation.Cover.SHRUB | Vegetation.Cover.LEAF, 1.7)
	clump_count = 0
	for species: String in layout:
		var list: Array = layout[species]
		if list.is_empty():
			continue
		var mesh := VegetationArt.mesh(species, 0)
		if mesh == null:
			continue
		VegetationArt.dress(mesh, species, cache)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
			var tint := 0.86 + rng.randf() * 0.26
			mm.set_instance_custom_data(i, Color(tint, tint * (0.95 + rng.randf() * 0.1),
				tint * (0.9 + rng.randf() * 0.14), 1.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = species
		mmi.multimesh = mm
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(mmi)
		if species.begins_with("grass"):
			clump_count += list.size()


func _instance(at: Vector2, height: float, rng: RandomNumberGenerator) -> Transform3D:
	var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * height)
	return Transform3D(basis, Vector3(at.x, -0.05, at.y))


const KILLSHOT_MODEL := "res://characters/killshot/killshot.tscn"


func _spawn_player() -> void:
	player = (load(PLAYER_SCENE) as PackedScene).instantiate() as ThirdPersonCharacter
	player.name = "Runner"
	player.input_enabled = true
	# The proof is about a body pushing grass aside, so the lab wears the runner's real model
	# rather than the greybox placeholder the player scene falls back to.
	if player.definition != null and player.definition.model_scene == null:
		var definition: CharacterDefinition = player.definition.duplicate()
		definition.model_scene = load(KILLSHOT_MODEL)
		player.definition = definition
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, STAND_HALF.y + 5.0)
	player.model_root.rotation.y = 0.0
	player.reset_movement_state()
	player.reset_physics_interpolation()


func _spawn_walker() -> void:
	walker = (load(WALKER_SCENE) as GDScript).new() as Node3D
	walker.name = "WardenWalker"
	add_child(walker)
	walker.global_position = Vector3(-4.5, 0.1, -STAND_HALF.y + 1.0)
	walker.set(&"lane", Vector2(-4.5, STAND_HALF.y - 1.0))
	walker.set(&"speed", 1.7)


func _spawn_wash() -> void:
	wash = (load(WASH_SCENE) as PackedScene).instantiate() as VFXAirshipWash
	wash.name = "Wash"
	wash.intensity = 0.85
	wash.wash_radius = 11.0
	wash.wash_strength = 0.45
	add_child(wash)
	wash.global_position = Vector3(6.0, 5.5, 1.0)


## A fixed vantage for the capture set: low and to the side, so blades parting towards the camera
## read as a gap with bent stems on both sides of it.
func _build_camera() -> void:
	view_camera = Camera3D.new()
	view_camera.name = "LabCamera"
	view_camera.fov = 52.0
	view_camera.near = 0.05
	view_camera.far = 400.0
	add_child(view_camera)
	view_camera.global_position = Vector3(-6.0, 1.35, 9.4)
	view_camera.look_at(Vector3(-1.2, 0.35, -1.0), Vector3.UP)
	view_camera.current = true


## Re-usable driving hooks for the capture tool and the test suite.
func walk(seconds: float) -> void:
	await _hold(&"move_forward", seconds)


func sprint(seconds: float) -> void:
	Input.action_press(&"sprint")
	await _hold(&"move_forward", seconds)
	Input.action_release(&"sprint")


func crouch(seconds: float) -> void:
	toggle_crouch()
	await _hold(&"move_forward", seconds)
	toggle_crouch()


## Crouch is an input event, not a held action, so it has to be sent as one.
func toggle_crouch() -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = &"crouch"
		event.pressed = pressed
		Input.parse_input_event(event)


func _hold(action: StringName, seconds: float) -> void:
	Input.action_press(action)
	var ticks := int(seconds * 60.0)
	for i in ticks:
		await get_tree().physics_frame
	Input.action_release(action)


func place_runner(at: Vector3, yaw := 0.0) -> void:
	player.global_position = at
	player.model_root.rotation.y = yaw
	player.camera_rig.snap_to(yaw, 0.0)
	player.reset_movement_state()
	player.reset_physics_interpolation()
