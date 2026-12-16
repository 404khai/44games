## The thermal imager: a real second camera, not a tint over the frame.
##
## A `SubViewport` shares this node's World3D and holds its own `Camera3D` whose cull mask is a single
## dedicated visual layer. Every thermal source puts that layer bit on its meshes and rides a heat
## overlay (`vision_heat.gdshader`) that writes the surface's own temperature into the red channel:
## a *number* per pixel, on black, at half resolution. The eye camera is untouched by any of it.
##
## The composite (`vision_thermal.gdshader`) then reads two things and never confuses them: the heat
## buffer is the only source of warm pixels, and the eye frame supplies the cold body of the
## picture, compressed into the imager's cold band. A bright lamp therefore cannot read as a hot
## body, and a body always reads at its own temperature.
##
## Occlusion is honest: the heat camera draws only thermal sources, so each source's meshes are
## ray-tested against the sight mask and pulled off the heat layer while they are behind geometry.
## Fog is honest too: `air_density` comes from the active preset's fog, so a contact down a fogged
## corridor fades toward the cold floor exactly as it does to the eye.
class_name ThermalView
extends Node

const HEAT_SHADER := preload("res://resources/vision/vision_heat.gdshader")
const COMPOSITE_SHADER := preload("res://resources/vision/vision_thermal.gdshader")
## The visual layer the heat camera culls to. Nothing else in the project uses it.
const HEAT_LAYER := 19
## A ceiling on how many meshes the pass will dress, so a pathological scene (a hundred corpses) cannot
## stall the frame. A full WARDEN roster is ~1,000 meshes across seven bodies, so the ceiling is
## generous: a budget that quietly ran out left whole actors with no heat at all.
const MAX_MESHES := 6000

@export var resolution_scale := 0.5
## Visual-layer toggles are cheap but a ray per mesh per frame is not; occlusion refreshes at this rate.
@export var occlusion_hz := 12.0
## How strongly the preset's fog eats the heat signal with distance.
@export var fog_bite := 1.9

var active := false
var camera: Camera3D
var viewport: SubViewport
var heat_camera: Camera3D
var layer: CanvasLayer
var rect: ColorRect
var material: ShaderMaterial
var sources: Array[ThermalSource] = []
## Counters for the capture bench and the F-key readout: how many probes ran and how many meshes
## the pass is currently drawing as covered.
var occlusion_tests := 0
var occluded_meshes := 0

var _world_env: Environment
var _occlusion_left := 0.0
var _air_density := 0.0
## Live `fired` connections into the sources, so a rebuild can take them off the guns again.
var _gun_links: Array[Dictionary] = []


func _ready() -> void:
	layer = CanvasLayer.new()
	layer.name = "ThermalComposite"
	# Above the grade layer (-1, see environments/post/grade_layer.tscn) and under the HUD (layer 1),
	# so the world is thermal but the interface stays readable bone-on-void.
	layer.layer = 0
	layer.visible = false
	add_child(layer)
	rect = ColorRect.new()
	rect.name = "Thermal"
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = ShaderMaterial.new()
	material.shader = COMPOSITE_SHADER
	rect.material = material
	layer.add_child(rect)

	viewport = SubViewport.new()
	viewport.name = "HeatPass"
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.positional_shadow_atlas_size = 0
	add_child(viewport)
	heat_camera = Camera3D.new()
	heat_camera.name = "HeatCamera"
	heat_camera.cull_mask = 1 << HEAT_LAYER
	heat_camera.environment = _heat_environment()
	heat_camera.current = true
	heat_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(heat_camera)
	material.set_shader_parameter("heat_tex", viewport.get_texture())
	set_process(false)


func bind(cam: Camera3D) -> void:
	camera = cam
	_world_env = cam.get_world_3d().environment if cam and cam.get_world_3d() else null
	_air_density = _fog_density() * fog_bite
	# The eye camera never sees the heat layer: it is the thermal pass's alone, so a flare or a
	# temperature proxy can live on it without appearing in the player's own view.
	if camera != null:
		camera.cull_mask &= ~(1 << HEAT_LAYER)


func enable() -> void:
	if active:
		return
	active = true
	viewport.world_3d = camera.get_world_3d() if camera else get_viewport().world_3d
	_resize()
	refresh_sources()
	_apply_heat()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	layer.visible = true
	set_process(true)
	_occlusion_left = 0.0


func disable() -> void:
	if not active:
		return
	active = false
	set_process(false)
	layer.visible = false
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for source in sources:
		source.detach_heat()


## Rebuilds the source list from the world: the runners, the WARDEN roster, anything a level tagged
## `thermal_machinery`, and every weapon the actors are holding.
func refresh_sources() -> void:
	for link in _gun_links:
		# Untyped: a gun whose owner has been freed is a freed object, and assigning one to a typed
		# variable is itself an engine error.
		var gun = link.get("gun")
		if not is_instance_valid(gun):
			continue
		if gun.has_signal(&"fired") and gun.is_connected(&"fired", link["call"]):
			gun.disconnect(&"fired", link["call"])
	_gun_links.clear()
	for source in sources:
		source.detach_heat()
		source.queue_free()
	sources.clear()
	var seen: Dictionary = {}
	for node in get_tree().get_nodes_in_group(&"player"):
		_add_actor(node, seen)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		_add_actor(node, seen)
	for node in get_tree().get_nodes_in_group(&"thermal_machinery"):
		var model := node as Node3D
		if model == null or seen.has(model.get_instance_id()):
			continue
		seen[model.get_instance_id()] = true
		_add_source(model, VisionTypes.Source.MACHINE, VisionTypes.MACHINE_C, 0.18, false)
	if active:
		_apply_heat()


func _add_actor(actor: Node, seen: Dictionary) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var model: Node3D = actor.get(&"model_root") if actor.get(&"model_root") is Node3D else null
	if model == null and actor.get(&"model") is Node3D:
		model = actor.get(&"model")
	if model == null:
		model = actor as Node3D
	if model == null or seen.has(model.get_instance_id()):
		return
	seen[model.get_instance_id()] = true
	_add_source(model, VisionTypes.Source.LIVING, VisionTypes.BODY_C, 0.12, true)
	# The weapon in his hands carries its own temperature: a burst makes the barrel the hottest thing
	# in the picture, and it cools in seconds.
	var holder = actor.get(&"holder")
	var weapon: Node3D = null
	if holder != null and holder.get(&"current_model") is Node3D:
		weapon = holder.get(&"current_model")
	if weapon != null and not seen.has(weapon.get_instance_id()):
		seen[weapon.get_instance_id()] = true
		var barrel := _add_source(weapon, VisionTypes.Source.WEAPON, VisionTypes.AMBIENT_C, 0.06, false)
		var gun = actor.get(&"gun")
		if is_instance_valid(gun) and gun.has_signal(&"fired") and barrel != null:
			var shot := func(_result = null) -> void: barrel.flash(VisionTypes.BARREL_C, 6.0)
			gun.connect(&"fired", shot)
			_gun_links.append({"gun": gun, "call": shot})


func _add_source(host: Node3D, kind: int, temperature_c: float, sky_bias: float,
		cools: bool) -> ThermalSource:
	var source := ThermalSource.new()
	source.name = "Thermal:" + host.name
	source.kind = kind
	source.temperature_c = temperature_c
	source.sky_bias = sky_bias
	source.cools_on_death = cools
	add_child(source)
	source.bind_host(host)
	sources.append(source)
	return source


func _apply_heat() -> void:
	var budget := MAX_MESHES
	for source in sources:
		if budget <= 0:
			break
		source.attach_heat(HEAT_SHADER, HEAT_LAYER, _air_density)
		budget -= source.meshes.size()


func _process(delta: float) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	_sync_camera()
	var now := Time.get_ticks_msec() / 1000.0
	for source in sources:
		if source.kind == VisionTypes.Source.LIVING and not source.is_dead() and _host_dead(source):
			source.note_death(now)
		source.update_heat(_air_density)
	_occlusion_left -= delta
	if _occlusion_left <= 0.0:
		_occlusion_left = 1.0 / maxf(1.0, occlusion_hz)
		_update_occlusion()


func _host_dead(source: ThermalSource) -> bool:
	var host := source.host
	if host == null or not is_instance_valid(host):
		return true
	var owner_node := host.get_parent()
	if owner_node == null:
		return false
	if owner_node.get(&"dead") is bool:
		return bool(owner_node.get(&"dead"))
	if owner_node.has_method(&"is_alive"):
		return not bool(owner_node.call(&"is_alive"))
	return false


func _sync_camera() -> void:
	heat_camera.global_transform = camera.global_transform
	heat_camera.fov = camera.fov
	heat_camera.near = camera.near
	heat_camera.far = camera.far
	heat_camera.keep_aspect = camera.keep_aspect
	_resize()


func _resize() -> void:
	var window := get_viewport()
	var target := Vector2i(maxi(64, int(window.size.x * resolution_scale)),
			maxi(36, int(window.size.y * resolution_scale)))
	if viewport.size != target:
		viewport.size = target


## Visibility in the heat pass: a body behind a wall has no heat to show.
##
## Three probes up the body -- feet, chest, head -- and the source only goes dark when all three are
## behind geometry, so a WARDEN half out of cover still shows the half that is out. Probing the
## body's own height rather than its node origin matters: a character's meshes all sit on the model
## root at his feet, and a ray to the feet runs into the deck.
func _update_occlusion() -> void:
	if camera == null:
		return
	var origin := camera.global_position
	occlusion_tests = 0
	occluded_meshes = 0
	for source in sources:
		if source.meshes.is_empty():
			continue
		if not is_instance_valid(source.host) or not is_instance_valid(source.meshes[0]):
			continue
		var base := source.host.global_position
		var height := 1.8 if source.kind == VisionTypes.Source.LIVING else 0.9
		var open := 0
		for step in [0.35, 0.6, 0.95]:
			var point := base + Vector3.UP * height * float(step)
			occlusion_tests += 1
			if _clear_line(origin, point):
				open += 1
		if open == 0:
			occluded_meshes += source.meshes.size()
		for mesh in source.meshes:
			if is_instance_valid(mesh):
				source.show_in_heat(mesh, open > 0)


func _clear_line(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, CombatTeam.SIGHT_MASK)
	query.collide_with_areas = false
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()


## An electric arc is hot for about a second: the Neuromancer's discharge leaves a flare in the
## picture where it lands. The flare is a small sphere on the heat layer alone (the eye camera does
## not render that layer), so the player sees nothing of it in normal view.
##
## A flare is only worth drawing on a live imager: called on a node outside the tree (a rig being
## torn down, or a level that never attached one) there is no heat pass to feed, and a flare built
## there has no world to be placed in — so it declines instead of raising an engine error.
func flash_arc(at: Vector3, intensity := 1.0) -> void:
	if not is_inside_tree():
		return
	var sphere := SphereMesh.new()
	sphere.radius = 0.30 * intensity
	sphere.height = 0.60 * intensity
	var mesh := MeshInstance3D.new()
	mesh.name = "ArcFlare"
	mesh.mesh = sphere
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mesh.layers = 1 << HEAT_LAYER
	# In the tree before its world position is set: a detached node has no global transform to write.
	add_child(mesh)
	mesh.global_position = at
	var source := ThermalSource.new()
	source.kind = VisionTypes.Source.WEAPON
	source.cooling_tau = 1.2
	add_child(source)
	source.bind_host(mesh)
	source.flash(VisionTypes.BARREL_C * intensity, 1.2)
	sources.append(source)
	if active:
		source.attach_heat(HEAT_SHADER, HEAT_LAYER, _air_density)
	_expire_arc(source, mesh)


func _expire_arc(source: ThermalSource, mesh: MeshInstance3D) -> void:
	await get_tree().create_timer(2.2).timeout
	sources.erase(source)
	if is_instance_valid(source):
		source.queue_free()
	if is_instance_valid(mesh):
		mesh.queue_free()


func _fog_density() -> float:
	if _world_env == null:
		return 0.0
	var density := 0.0
	if _world_env.volumetric_fog_enabled:
		density = maxf(density, _world_env.volumetric_fog_density)
	if _world_env.fog_enabled:
		density = maxf(density, _world_env.fog_density)
	return density


## The heat pass's own environment: black, linear, no glow, no fog of its own. It has to be its own
## because the eye's AgX curve and glow would blur the temperature numbers the composite reads.
func _heat_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0, 0, 0)
	env.ambient_light_energy = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.glow_enabled = false
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	return env
