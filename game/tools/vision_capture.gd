## The vision modes' proof set: a dark corridor and a lit room, in each mode, plus the pulse through
## a wall.
##
##   godot --path game --resolution 1280x720 res://tools/vision_capture.tscn -- out=/abs/dir
##
## Builds a corridor and a room out of real geometry (with collision, so the heat pass's occlusion and
## the pulse's raycasts are real), spawns WARDENs into both, drops the real player with the real
## `VisionRig` into each, and writes one PNG per mode. It also prints the frame's mean luminance for
## each shot, so the night-vision claim ("lifts a dark room, does not clip a lit one") is visible in
## the log as well as in the picture.
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const INTERIOR := preload("res://environments/preset_interior_facility.tscn")
const SCOUT := preload("res://combat/archetypes/scout.tres")
const GUNNER := preload("res://combat/archetypes/gunner.tres")
const MARKSMAN := preload("res://combat/archetypes/marksman.tres")

var opts := {}
var out_dir := "/tmp/vision"
var player: ThirdPersonCharacter
var rig: VisionRig
var hud: RunnerHud
var corridor_agents: Array[EnemyAgent] = []
var room_agents: Array[EnemyAgent] = []
var wall_agent: EnemyAgent
var shots: Array[Dictionary] = []
var hud_layer: CanvasLayer


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out_dir = String(opts.get("out", out_dir))
	DirAccess.make_dir_recursive_absolute(out_dir)

	var preset := INTERIOR.instantiate()
	add_child(preset)
	_build_corridor()
	_build_room()
	_spawn_player()
	await _frames(4)
	await _corridor()
	await _room()
	if opts.has("debug"):
		_dump_sources()
	await _pulse()
	await _corpse()
	_write_log()
	await _frames(2)
	get_tree().quit(0)


# --- the two spaces ---------------------------------------------------------------

## A 3.4 m wide, 4 m high, 26 m long service corridor lit by two failing strips: the underground the
## brief wants readable.
func _build_corridor() -> void:
	var z0 := -2.0
	var length := 26.0
	_static_box("CorridorFloor", Vector3(3.6, 0.3, length), Vector3(0, -0.15, z0 - length * 0.5), "#34383d")
	_static_box("CorridorCeiling", Vector3(3.6, 0.3, length), Vector3(0, 3.6, z0 - length * 0.5), "#1c1e21")
	_static_box("CorridorLeft", Vector3(0.3, 3.6, length), Vector3(-1.9, 1.8, z0 - length * 0.5), "#8e9499")
	_static_box("CorridorRight", Vector3(0.3, 3.6, length), Vector3(1.9, 1.8, z0 - length * 0.5), "#8e9499")
	_static_box("CorridorEnd", Vector3(3.6, 3.6, 0.3), Vector3(0, 1.8, z0 - length), "#6b7177")
	# One cold bad lamp and one warm one, both dim: the corridor's whole light budget.
	_lamp(Vector3(0, 3.35, -6.0), Color("#22e0d6"), 2.4, 8.0)
	_lamp(Vector3(0, 3.35, -19.0), Color("#ff6a1a"), 1.8, 7.0)
	# Cover the runner can stand behind, and a crate to give the frame scale.
	_static_box("CorridorCover", Vector3(1.6, 1.0, 0.5), Vector3(-0.9, 0.5, -8.5), "#d9dcd6")
	_static_box("CorridorCrate", Vector3(1.2, 1.2, 1.2), Vector3(1.1, 0.6, -12.0), "#ff6a1a")


## A 12 x 9 m hall under four bright strips: the room night vision has to survive.
func _build_room() -> void:
	var origin := Vector3(0, 0, -60.0)
	_static_box("RoomFloor", Vector3(12, 0.3, 9), origin + Vector3(0, -0.15, 0), "#34383d")
	_static_box("RoomCeiling", Vector3(12, 0.3, 9), origin + Vector3(0, 4.2, 0), "#1c1e21")
	_static_box("RoomLeft", Vector3(0.3, 4.2, 9), origin + Vector3(-6, 2.1, 0), "#d9dcd6")
	_static_box("RoomRight", Vector3(0.3, 4.2, 9), origin + Vector3(6, 2.1, 0), "#d9dcd6")
	_static_box("RoomBack", Vector3(12, 4.2, 0.3), origin + Vector3(0, 2.1, -4.5), "#d9dcd6")
	for x in [-3.6, 3.6]:
		for z in [-2.4, 2.4]:
			_lamp(origin + Vector3(x, 3.9, z), Color("#e6e8e3"), 4.0, 14.0)
	# A partition to put a WARDEN behind: the pulse-through-a-wall shot.
	_static_box("RoomPartition", Vector3(4.0, 2.6, 0.3), origin + Vector3(0, 1.3, -2.0), "#d9dcd6")
	_static_box("RoomCrate", Vector3(1.2, 1.2, 1.2), origin + Vector3(-4.0, 0.6, 1.0), "#ff6a1a")


func _lamp(at: Vector3, colour: Color, energy: float, range_m: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = colour
	light.light_energy = energy
	light.omni_range = range_m
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	add_child(light)
	# The fixture itself, so the frame has a source and not just a floating light.
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 0.08, 0.24)
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#0a0b0d")
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = 1.8
	mesh.material_override = material
	mesh.position = at
	add_child(mesh)


func _static_box(name: String, size: Vector3, at: Vector3, colour: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.collision_layer = CombatTeam.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(colour)
	material.roughness = 0.62
	mesh.material_override = material
	body.add_child(mesh)
	body.position = at
	add_child(body)
	return body


# --- actors -------------------------------------------------------------------------

func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.name = "Player"
	add_child(player)
	player.add_to_group(&"player")
	player.global_position = Vector3(0.0, 0.1, -3.0)
	player.model_root.rotation.y = PI
	player.camera_rig.snap_to(PI, deg_to_rad(-6.0))
	player.reset_physics_interpolation()
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 1
	add_child(hud_layer)
	hud = HUD_SCENE.instantiate() as RunnerHud
	hud_layer.add_child(hud)
	rig = VisionRig.new()
	rig.name = "VisionRig"
	player.add_child(rig)


func _spawn_warden(archetype: EnemyArchetype, at: Vector3, yaw: float) -> EnemyAgent:
	var agent := EnemyAgent.new()
	agent.archetype = archetype
	add_child(agent)
	agent.global_position = at
	agent.rotation.y = yaw
	agent.reset_physics_interpolation()
	# A capture is a still of a moment, not a fight: the body is held where it was placed so the frame
	# is the same every run. The hold comes a few frames later, once the skeleton has a pose -- taken
	# straight away it is left unposed and the model reads as nothing.
	_freeze(agent)
	return agent


func _freeze(agent: EnemyAgent) -> void:
	await _frames(6)
	if is_instance_valid(agent):
		agent.set_physics_process(false)


func _place_player(at: Vector3, yaw: float, pitch := -6.0) -> void:
	player.global_position = at
	player.model_root.rotation.y = yaw
	player.camera_rig.snap_to(yaw, deg_to_rad(pitch))
	player.reset_physics_interpolation()
	await _frames(4)


# --- the shots -----------------------------------------------------------------------

func _corridor() -> void:
	corridor_agents.append(_spawn_warden(SCOUT, Vector3(-0.75, 0.05, -7.6), PI))
	corridor_agents.append(_spawn_warden(GUNNER, Vector3(-0.2, 0.05, -11.8), PI))
	corridor_agents.append(_spawn_warden(MARKSMAN, Vector3(0.85, 0.05, -16.5), PI * 0.92))
	await _frames(4)
	await _place_player(Vector3(0.75, 0.05, -3.2), 0.0, -4.0)
	await _shot("01_corridor_eye")
	rig.set_mode(VisionTypes.Mode.THERMAL)
	await _frames(8)
	if opts.has("debug"):
		_dump_heat("corridor")
	await _shot("02_corridor_thermal")
	rig.set_mode(VisionTypes.Mode.NIGHT)
	await _frames(8)
	await _shot("03_corridor_night")
	rig.set_mode(VisionTypes.Mode.NONE)
	await _frames(3)


func _room() -> void:
	var origin := Vector3(0, 0, -60.0)
	room_agents.append(_spawn_warden(SCOUT, origin + Vector3(-2.0, 0.05, -0.8), PI * 0.9))
	room_agents.append(_spawn_warden(GUNNER, origin + Vector3(2.3, 0.05, -1.4), -0.4 + PI))
	wall_agent = _spawn_warden(MARKSMAN, origin + Vector3(0.5, 0.05, -3.8), PI)
	await _frames(4)
	await _place_player(origin + Vector3(0.3, 0.05, 2.6), 0.0, -4.0)
	await _shot("04_room_eye")
	rig.set_mode(VisionTypes.Mode.THERMAL)
	await _frames(8)
	if opts.has("debug"):
		_dump_heat("room")
	await _shot("05_room_thermal")
	rig.set_mode(VisionTypes.Mode.NIGHT)
	await _frames(8)
	await _shot("06_room_night")
	rig.set_mode(VisionTypes.Mode.NONE)
	await _frames(3)


## The pulse leaves the runner, crosses the partition and resolves the MARKSMAN behind it: the wave
## itself, then the through-geometry cage and the HUD's scan panel.
func _pulse() -> void:
	var origin := Vector3(0, 0, -60.0)
	await _place_player(origin + Vector3(0.3, 0.05, 2.4), 0.0, -3.0)
	rig.power.charge = rig.power.capacity
	rig.pulse.cooldown_left = 0.0
	# A still has to catch a wave that crosses 18 m in 0.7 s: slow it and hold the cages so one frame
	# shows the wave and the next shows what it resolved.
	rig.pulse.travel_seconds = 24.0
	rig.pulse.hold_seconds = 60.0
	rig.scan()
	await _frames(3)
	await _shot("07_pulse_wave")
	await _frames(6)
	await _shot("08_pulse_through_wall")
	rig.pulse.travel_seconds = 0.7
	rig.pulse.hold_seconds = 4.0


## A WARDEN killed in the corridor: the heat pass takes him six degrees above ambient in four minutes,
## which is the difference between a target and a body the imager has stopped caring about.
func _corpse() -> void:
	var corpse := corridor_agents[0]
	corpse.get_health().apply_damage(DamageInfo.make(999.0, DamageInfo.Zone.TORSO,
			DamageInfo.Kind.BALLISTIC, CombatTeam.Team.RUNNER, player, Vector3.FORWARD,
			corpse.global_position + Vector3.UP))
	await _frames(6)
	rig.set_mode(VisionTypes.Mode.THERMAL)
	await _frames(6)
	for source in rig.thermal.sources:
		if source.host == corpse.get(&"model"):
			source.temperature_c = VisionTypes.BODY_C
			source.note_death(Time.get_ticks_msec() / 1000.0)
			source._dead_at -= 240.0
	await _frames(3)
	await _place_player(Vector3(0.75, 0.05, -4.4), 0.0, -8.0)
	await _shot("09_corpse_cooling")
	rig.set_mode(VisionTypes.Mode.NONE)


# --- capture -------------------------------------------------------------------------

func _dump_heat(name: String) -> void:
	var image := rig.thermal.viewport.get_texture().get_image()
	var total := 0.0
	var peak := 0.0
	var count := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			total += image.get_pixel(x, y).r
			peak = maxf(peak, image.get_pixel(x, y).r)
			count += 1
	for source in rig.thermal.sources:
		var on_layer := 0
		for mesh in source.meshes:
			if (mesh.layers & (1 << ThermalView.HEAT_LAYER)) != 0:
				on_layer += 1
		var covered := 0
		for mesh in source.meshes:
			if (mesh.layers & (1 << ThermalView.HEAT_LAYER)) == 0:
				covered += 1
		print("  src %s  meshes %d on-layer %d off-layer %d temp %.1f at %s" % [
			source.host.name if source.host else "?", source.meshes.size(), on_layer, covered,
			source.temperature(), source.host.global_position if source.host else Vector3.ZERO])
		if not source.meshes.is_empty() and source.host and source.host.global_position.z < -55.0:
			var probe := source.meshes[0]
			var point := probe.global_transform * probe.get_aabb().get_center()
			var q := PhysicsRayQueryParameters3D.create(rig.thermal.camera.global_position, point,
				CombatTeam.SIGHT_MASK)
			var hit := rig.thermal.camera.get_world_3d().direct_space_state.intersect_ray(q)
			print("     probe %s -> %s : %s" % [source.host.name, point,
				hit.get("collider") if hit else "clear"])
		if not source.meshes.is_empty():
			var first := source.meshes[0]
			print("     first mesh %s vis %s/%s layers %d range %.1f-%.1f parent_vis %s overlay %s" % [
				first.name, first.visible, first.is_visible_in_tree(), first.layers,
				first.visibility_range_begin, first.visibility_range_end,
				first.get_parent().name if first.get_parent() else "?",
				first.material_overlay != null])
	image.save_png(out_dir.path_join("heat_" + name + ".png"))
	var warm := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			if image.get_pixel(x, y).r > 0.2:
				warm += 1
	print("  occlusion: %d tests, %d occluded; warm pixels %d; camera %s" % [
		rig.thermal.occlusion_tests, rig.thermal.occluded_meshes, warm,
		rig.thermal.camera.global_position if rig.thermal.camera else Vector3.ZERO])
	print("heat[%s] %dx%d mean %.3f peak %.3f centre %s" % [name, image.get_width(),
		image.get_height(), total / maxf(1.0, float(count)), peak,
		image.get_pixel(image.get_width() / 2, image.get_height() / 2)])


func _dump_sources() -> void:
	print("thermal sources: %d" % rig.thermal.sources.size())
	for source in rig.thermal.sources:
		var on_layer := 0
		for mesh in source.meshes:
			if (mesh.layers & (1 << ThermalView.HEAT_LAYER)) != 0:
				on_layer += 1
		print("  %s  meshes %d  on-layer %d  host %s  temp %.1f  overlay %s  occluded %d" % [
			source.name, source.meshes.size(), on_layer, source.host.name if source.host else "?",
			source.temperature(), source.overlay != null, rig.thermal.occluded_meshes])
		for mesh in source.meshes.slice(0, 3):
			print("     mesh %s at %s aabb %s visible %s" % [mesh.name, mesh.global_position,
				mesh.get_aabb().get_center(), mesh.is_visible_in_tree()])


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(out_dir.path_join(name + ".png"))
	var luma := _mean_luma(image)
	shots.append({"name": name, "mean": luma, "peak": _peak(image)})
	print("%s  mean %.3f  peak %.3f" % [name, luma, _peak(image)])


func _mean_luma(image: Image) -> float:
	var total := 0.0
	var count := 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var c := image.get_pixel(x, y)
			total += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			count += 1
	return total / maxf(1.0, float(count))


func _peak(image: Image) -> float:
	var peak := 0.0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var c := image.get_pixel(x, y)
			peak = maxf(peak, 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b)
	return peak


func _write_log() -> void:
	var file := FileAccess.open(out_dir.path_join("shots.txt"), FileAccess.WRITE)
	if file == null:
		return
	for shot in shots:
		file.store_line("%s  mean %.4f  peak %.4f" % [shot["name"], shot["mean"], shot["peak"]])


func _frames(count: int) -> void:
	for _frame in count:
		await get_tree().process_frame
