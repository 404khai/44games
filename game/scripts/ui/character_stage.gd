## The 3D runner stage used by character select, the main menu and the briefing: a real character
## model on a lit turntable stage under one of the style guide's lighting presets (§3.2). Plays an
## idle animation when the model has one and turns the stage slowly when it does not.
class_name CharacterStage
extends Control

const MODEL_FALLBACK := preload("res://scenes/player/placeholder_model.tscn")

@export var preview_width := 760
@export var preview_height := 1000
@export var spin_speed := 0.32
@export var preset_index := 3
@export var camera_distance := 3.05
@export var camera_height := 1.02
@export var focus_height := 0.98
@export var show_plinth := true

var definition: CharacterDefinition
var viewport: SubViewport
var model: Node3D
var _pivot: Node3D
var _camera: Camera3D
var _world_env: WorldEnvironment
var _key: DirectionalLight3D
var _rim: OmniLight3D
var _bounce: OmniLight3D
var _fill: OmniLight3D
var _spot: SpotLight3D
var _animation: AnimationPlayer
var _idle := ""
var _spinning := true
var _swap_tween: Tween
var _camera_tween: Tween
var _camera_offset := Vector2.ZERO
var _focus_x := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(64, 64)
	_build()
	if definition:
		set_runner(definition, false)


func _build() -> void:
	viewport = SubViewport.new()
	viewport.name = "Viewport"
	viewport.size = Vector2i(preview_width, preview_height)
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	add_child(viewport)

	_world_env = WorldEnvironment.new()
	_world_env.environment = DropSettings.environment_for_preset(preset_index)
	viewport.add_child(_world_env)

	# The stage renders into its own viewport, so the shared grade runs inside it too: the character
	# select is graded with the same chain and the menu colour script as every level.
	var grade := (load("res://environments/post/grade_layer.tscn") as PackedScene).instantiate()
	grade.name = "Grade"
	grade.set("preset", "menu")
	viewport.add_child(grade)

	_pivot = Node3D.new()
	_pivot.name = "Turntable"
	viewport.add_child(_pivot)

	_camera = Camera3D.new()
	_camera.fov = 34.0
	_camera.position = Vector3(0, camera_height, camera_distance)
	viewport.add_child(_camera)
	_camera.look_at_from_position(Vector3(0, camera_height, camera_distance), Vector3(0, focus_height, 0))

	_key = DirectionalLight3D.new()
	_key.light_color = Color("#f2f4ef")
	_key.light_energy = 2.1
	_key.shadow_enabled = true
	_key.rotation_degrees = Vector3(-33, 20, 0)
	_key.directional_shadow_max_distance = 14.0
	viewport.add_child(_key)

	_rim = OmniLight3D.new()
	_rim.light_color = DropUi.ACID
	_rim.light_energy = 1.15
	_rim.omni_range = 4.5
	_rim.position = Vector3(-1.9, 2.1, -1.6)
	viewport.add_child(_rim)

	_bounce = OmniLight3D.new()
	_bounce.light_color = DropUi.CYAN
	_bounce.light_energy = 0.32
	_bounce.omni_range = 4.0
	_bounce.position = Vector3(1.8, 0.8, 1.4)
	viewport.add_child(_bounce)

	_fill = OmniLight3D.new()
	_fill.light_color = Color("#e8eef5")
	_fill.light_energy = 0.95
	_fill.omni_range = 4.6
	_fill.position = Vector3(0.7, 1.45, 2.5)
	viewport.add_child(_fill)

	_spot = SpotLight3D.new()
	_spot.light_color = Color("#f2f4ef")
	_spot.light_energy = 2.4
	_spot.spot_range = 8.0
	_spot.spot_angle = 16.0
	_spot.position = Vector3(0, 4.4, 0.6)
	_spot.rotation_degrees = Vector3(-90, 0, 0)
	_spot.shadow_enabled = true
	viewport.add_child(_spot)

	if show_plinth:
		_build_stage()

	var texture := TextureRect.new()
	texture.name = "Preview"
	texture.texture = viewport.get_texture()
	texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(texture)
	resized.connect(_match_viewport_to_control)


## Graphite plinth, acid ring and a matte stage floor: the style guide's runner stage (§9,
## lobby-runner-select still).
func _build_stage() -> void:
	var stage := Node3D.new()
	stage.name = "Stage"
	viewport.add_child(stage)

	var plinth_mat := StandardMaterial3D.new()
	plinth_mat.albedo_color = Color("#1c1e21")
	plinth_mat.roughness = 0.34
	plinth_mat.metallic = 0.55
	var plinth_mesh := CylinderMesh.new()
	plinth_mesh.top_radius = 0.92
	plinth_mesh.bottom_radius = 0.96
	plinth_mesh.height = 0.1
	plinth_mesh.radial_segments = 64
	plinth_mesh.material = plinth_mat
	var plinth := MeshInstance3D.new()
	plinth.mesh = plinth_mesh
	plinth.position = Vector3(0, -0.05, 0)
	stage.add_child(plinth)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = DropUi.ACID
	ring_mat.emission_enabled = true
	ring_mat.emission = DropUi.ACID
	ring_mat.emission_energy_multiplier = 0.8
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.94
	ring_mesh.outer_radius = 0.975
	ring_mesh.rings = 96
	ring_mesh.material = ring_mat
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.position = Vector3(0, 0.006, 0)
	stage.add_child(ring)

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("#0a0b0d")
	floor_mat.roughness = 0.9
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = 3.9
	floor_mesh.bottom_radius = 3.9
	floor_mesh.height = 0.05
	floor_mesh.radial_segments = 64
	floor_mesh.material = floor_mat
	var floor_mesh_instance := MeshInstance3D.new()
	floor_mesh_instance.mesh = floor_mesh
	floor_mesh_instance.position = Vector3(0, -0.11, 0)
	stage.add_child(floor_mesh_instance)

	# Registration marks on the floor, like the lobby still's red x marks.
	var mark_mat := StandardMaterial3D.new()
	mark_mat.albedo_color = DropUi.SIGNAL_RED
	mark_mat.emission_enabled = true
	mark_mat.emission = DropUi.SIGNAL_RED
	mark_mat.emission_energy_multiplier = 1.1
	for i in 4:
		var angle := TAU * float(i) / 4.0 + PI * 0.25
		var tick_mesh := BoxMesh.new()
		tick_mesh.size = Vector3(0.04, 0.006, 0.2)
		tick_mesh.material = mark_mat
		var tick := MeshInstance3D.new()
		tick.mesh = tick_mesh
		tick.position = Vector3(cos(angle) * 1.45, -0.073, sin(angle) * 1.45)
		tick.rotation.y = -angle
		stage.add_child(tick)


# --- Runner ---------------------------------------------------------------------

func set_runner(definition_in: CharacterDefinition, animated := true) -> void:
	definition = definition_in
	if definition == null or viewport == null:
		return
	var previous := model
	if previous:
		if animated:
			_swap_out(previous)
		else:
			previous.queue_free()
	model = _instantiate_model(definition)
	_pivot.add_child(model)
	model.scale = Vector3.ONE * definition.model_scale
	_pick_animation()
	_frame_model()
	if animated:
		_swap_in(model)
	if definition.id == &"killshot":
		_rim.light_color = DropUi.ACID
	else:
		_rim.light_color = Color("#5f74ff")
	_pivot.rotation.y = 0.0


var _used_placeholder := false


func using_placeholder() -> bool:
	return _used_placeholder


func _instantiate_model(source: CharacterDefinition) -> Node3D:
	var scene: PackedScene = source.model_scene
	if scene == null:
		scene = _model_scene_for(source.id)
	if scene == null:
		scene = MODEL_FALLBACK
		_used_placeholder = true
	else:
		_used_placeholder = false
	var instance := scene.instantiate() as Node3D
	if instance.has_method(&"apply_definition"):
		instance.call(&"apply_definition", source)
	if instance.has_method(&"set_height"):
		instance.call(&"set_height", source.stand_height)
	return instance


## Character definition resources may not carry a model scene yet (the gameplay threads own that).
## The shipped rigged GLBs are picked up by id so the stage always shows the real runner.
func _model_scene_for(id: StringName) -> PackedScene:
	var path := "res://assets/characters/%s/%s.glb" % [id, id]
	if ResourceLoader.exists(path):
		return load(path)
	return null


func _pick_animation() -> void:
	_animation = null
	_idle = ""
	for child in model.find_children("*", "AnimationPlayer", true, false):
		var player := child as AnimationPlayer
		if player == null:
			continue
		for animation_name in player.get_animation_list():
			var lower := String(animation_name).to_lower()
			if lower.contains("idle"):
				_animation = player
				_idle = animation_name
				break
		if _animation:
			break
	_spinning = _animation == null
	if _animation:
		_animation.play(_idle, 0.3)
		_animation.speed_scale = 1.0
	else:
		_apply_stage_pose()


## With no animation authored yet, the rest pose is a T-pose. The stage relaxes the arms into an
## A-pose and adds a slow breathing sway so the character reads as standing rather than rigged.
func _apply_stage_pose() -> void:
	var skeleton: Skeleton3D = null
	for child in model.find_children("*", "Skeleton3D", true, false):
		skeleton = child as Skeleton3D
		break
	if skeleton == null:
		return
	_sway_bones.clear()
	var pose := {
		"LeftUpperArm": Vector3(-52, 0, -3), "RightUpperArm": Vector3(-52, 0, 3),
		"LeftLowerArm": Vector3(-18, 0, 0), "RightLowerArm": Vector3(-18, 0, 0),
		"LeftHand": Vector3(-4, 0, 0), "RightHand": Vector3(-4, 0, 0),
		"LeftShoulder": Vector3(-4, 0, 0), "RightShoulder": Vector3(-4, 0, 0),
	}
	for bone_name: String in pose:
		var index := skeleton.find_bone(bone_name)
		if index < 0:
			continue
		var rest := skeleton.get_bone_rest(index).basis.get_rotation_quaternion()
		var offset: Vector3 = pose[bone_name]
		var twist := Quaternion.from_euler(Vector3(deg_to_rad(offset.x), deg_to_rad(offset.y), deg_to_rad(offset.z)))
		skeleton.set_bone_pose_rotation(index, rest * twist)
		_sway_bones.append({"skeleton": skeleton, "index": index, "rest": rest, "base": rest * twist, "amount": 1.6})


var _sway_bones: Array[Dictionary] = []
var _sway_time := 0.0


func _sway(delta: float) -> void:
	if _sway_bones.is_empty():
		return
	_sway_time += delta
	var breathe := sin(_sway_time * 1.1) * 0.012
	for entry in _sway_bones:
		var skeleton: Skeleton3D = entry.skeleton
		if not is_instance_valid(skeleton):
			continue
		var base: Quaternion = entry.base
		var wobble := Quaternion.from_euler(Vector3(breathe, sin(_sway_time * 0.6 + float(entry.index)) * 0.004, 0))
		skeleton.set_bone_pose_rotation(entry.index, base * wobble)


func has_idle() -> bool:
	return _animation != null


func idle_name() -> String:
	return _idle


# --- Motion ---------------------------------------------------------------------

func _process(delta: float) -> void:
	if _spinning and _pivot and _swap_tween == null:
		_pivot.rotate_y(delta * spin_speed)
	_sway(delta)


func _swap_out(node: Node3D) -> void:
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(node, ^"scale", Vector3.ONE * 0.86, 0.12)
	tween.tween_callback(node.queue_free).set_delay(0.13)


func _swap_in(node: Node3D) -> void:
	node.scale = Vector3.ONE * 0.9
	var tween := create_tween()
	_swap_tween = tween
	tween.set_parallel(true)
	tween.tween_property(node, ^"scale", Vector3.ONE * (definition.model_scale if definition else 1.0), 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(_slide_camera, -0.28, 0.0, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(func() -> void: _swap_tween = null)


## The stage renders at its own on-screen size (1:1, crisp at 1080p) instead of a fixed preview
## resolution, so a bay and a full-screen stage frame the runner identically.
func _match_viewport_to_control() -> void:
	if viewport == null:
		return
	var target := Vector2i(maxi(int(size.x), 32), maxi(int(size.y), 32))
	if viewport.size != target:
		viewport.size = target
		preview_width = target.x
		preview_height = target.y
		_frame_model()


## Frames the real model bounds with a margin so both runners sit the same size in the bay,
## whatever the aspect of the stage.
func _frame_model() -> void:
	if _camera == null or model == null:
		return
	var bounds := _model_bounds()
	if bounds.size.y <= 0.01:
		return
	var aspect := float(preview_width) / float(preview_height)
	focus_height = bounds.position.y + bounds.size.y * 0.5
	var half_height := bounds.size.y * 0.5 * 1.14
	var half_width := maxf(bounds.size.x, bounds.size.z) * 0.5 * 1.2
	var vertical_half := maxf(half_height, half_width / maxf(aspect, 0.01))
	camera_distance = vertical_half / tan(deg_to_rad(_camera.fov * 0.5))
	_focus_x = bounds.position.x + bounds.size.x * 0.5
	_camera.position = Vector3(_focus_x, focus_height, camera_distance)
	_camera.look_at_from_position(_camera.position, Vector3(_focus_x, focus_height, 0), Vector3.UP)


func _model_bounds() -> AABB:
	var box := AABB()
	var first := true
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var local := model.global_transform.affine_inverse() * mesh_instance.global_transform
		var aabb: AABB = local * mesh_instance.get_aabb()
		if first:
			box = aabb
			first = false
		else:
			box = box.merge(aabb)
	if first:
		return AABB(Vector3(0, 0, 0), Vector3(0.6, 1.85, 0.6))
	return box


## Camera sway on a character switch, in stage units, so the swap reads as a cut-and-settle.
func _slide_camera(offset: float) -> void:
	if _camera == null:
		return
	_camera.position = Vector3(_focus_x + offset, focus_height, camera_distance)
	_camera.look_at_from_position(_camera.position, Vector3(_focus_x, focus_height, 0), Vector3.UP)


func set_preset(index: int) -> void:
	preset_index = clampi(index, 0, DropSettings.PRESETS.size() - 1)
	if _world_env:
		var env := DropSettings.environment_for_preset(preset_index)
		DropSettings.apply_to_environment(env)
		_world_env.environment = env


func set_spin(enabled: bool) -> void:
	_spinning = enabled


func set_camera(distance: float, height: float, focus: float, yaw_degrees := 0.0) -> void:
	camera_distance = distance
	camera_height = height
	focus_height = focus
	var yaw := deg_to_rad(yaw_degrees)
	_camera.position = Vector3(_focus_x + sin(yaw) * distance, height, cos(yaw) * distance)
	_camera.look_at_from_position(_camera.position, Vector3(_focus_x, focus, 0), Vector3.UP)


func set_backdrop_transparent(transparent: bool) -> void:
	viewport.transparent_bg = transparent
