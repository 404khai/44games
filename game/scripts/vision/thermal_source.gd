## One thing with a temperature: a runner, a WARDEN, a weapon barrel, a pump, a sign.
##
## The thermal view builds a heat overlay per source and writes `temperature_c` into it, so "warm
## surfaces are warmer where they are warm" is literal rather than a tint over the frame. A corpse
## keeps a start temperature and time of death and cools exponentially toward ambient from then on
## (VisionTypes.COOL_TAU), which is the only per-frame work a source does.
class_name ThermalSource
extends Node

## A sentinel rather than -1: the clock a test or a capture pins can be any value, including one
## before the engine started, and "not dead" must not be confused with "dead at t = -5 s".
const NO_DEATH := -1.0e12

## Emitted when the source crosses between the warm and cold halves of the band, so the level can
## react (a lamp that dies stops reading warm, a cooling body stops reading hot).
signal band_changed(band_name: StringName)

@export var kind := VisionTypes.Source.LIVING
@export var temperature_c := VisionTypes.BODY_C
@export var ambient_c := VisionTypes.AMBIENT_C
@export var cools_on_death := true
@export var cooling_tau := VisionTypes.COOL_TAU
## How much of the body's own temperature gradient across its surface the heat pass shows. Living
## things read hot all over; a machine housing is warmer at the exhaust than at its cold end.
@export var sky_bias := 0.12

var host: Node3D
## Every mesh under `host` that draws into the heat pass.
var meshes: Array[GeometryInstance3D] = []
var overlay: ShaderMaterial
var band_name: StringName = &"hot"

var _heat_layer := 0
var _overlay_on := false
## Whatever overlay the mesh already carried (the cloak puts one on the runner), so the heat pass
## hands it back instead of clearing it.
var _saved_overlays: Array = []
var _dead_at := NO_DEATH
var _dead_temperature := 0.0
var _cooled := false


## Points the source at an actor and collects its meshes. Safe to call again after a model change.
func bind_host(node: Node3D) -> void:
	host = node
	meshes.clear()
	if host == null:
		return
	# The host may be the mesh itself (a prop, a weapon, an arc flare), not only a model root.
	if host is MeshInstance3D:
		meshes.append(host as MeshInstance3D)
	_collect(host)


func _collect(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			meshes.append(child as MeshInstance3D)
		_collect(child)


## Called by the view when a host is found dead. Idempotent: the first call sets the clock.
func note_death(now: float) -> void:
	if is_dead() or not cools_on_death:
		return
	_dead_at = now
	_dead_temperature = temperature_c


func is_dead() -> bool:
	return _dead_at > NO_DEATH


## Temperature at a given clock, so a test can walk a corpse forward an hour in one call.
func temperature_at(now: float) -> float:
	if not is_dead():
		return temperature_c
	var excess := (_dead_temperature - ambient_c) * exp(-(now - _dead_at) / maxf(1.0, cooling_tau))
	return ambient_c + excess


func temperature() -> float:
	return temperature_at(_clock())


func set_temperature(value_c: float, now := -1.0) -> void:
	temperature_c = value_c
	if is_dead():
		_dead_at = now if now >= 0.0 else _clock()
		_dead_temperature = value_c


## A working surface: set hot now and let cooling_on_death's ramp bring it back down. A barrel is
## cooled by the same exponential, with a short tau, so a burst is a flare in the picture.
func flash(value_c: float, tau: float) -> void:
	temperature_c = value_c
	cooling_tau = tau
	_dead_at = _clock()
	_dead_temperature = value_c


func band() -> StringName:
	return VisionTypes.band(temperature())


# --- heat pass plumbing ---------------------------------------------------------

## Builds the overlay and puts it on every mesh. `layer` is the visual layer the heat camera sees.
func attach_heat(shader: Shader, layer: int, air_density: float) -> void:
	_heat_layer = layer
	if overlay == null:
		overlay = ShaderMaterial.new()
		overlay.shader = shader
	if _overlay_on:
		# Already dressed: a second attach must not record our own overlay as the mesh's original.
		_heat_layer = layer
		update_heat(air_density)
		return
	overlay.set_shader_parameter("ambient_c", ambient_c)
	overlay.set_shader_parameter("hot_c", VisionTypes.HOT_C)
	overlay.set_shader_parameter("sky_bias", sky_bias)
	overlay.set_shader_parameter("air_density", air_density)
	_saved_overlays.clear()
	for mesh in meshes:
		if not is_instance_valid(mesh):
			continue
		var previous := mesh.material_overlay
		_saved_overlays.append(previous if is_instance_valid(previous) else null)
		mesh.layers |= 1 << layer
		mesh.material_overlay = overlay
	_overlay_on = true
	update_heat(air_density)


func detach_heat() -> void:
	for index in meshes.size():
		var mesh := meshes[index]
		if not is_instance_valid(mesh):
			continue
		# Only hand the slot back if it is still ours: another layer may have taken it meanwhile.
		if mesh.material_overlay == overlay:
			var restore: Material = null
			if index < _saved_overlays.size() and is_instance_valid(_saved_overlays[index]):
				restore = _saved_overlays[index]
			mesh.material_overlay = restore
		if _heat_layer > 0:
			mesh.layers &= ~(1 << _heat_layer)
	_saved_overlays.clear()
	_overlay_on = false


func update_heat(air_density: float) -> void:
	if overlay == null or not _overlay_on:
		return
	var value := temperature()
	overlay.set_shader_parameter("temperature_c", value)
	overlay.set_shader_parameter("air_density", air_density)
	overlay.set_shader_parameter("work_heat", 0.0 if kind == VisionTypes.Source.LIVING else 0.12)
	var next := VisionTypes.band(value)
	if next != band_name:
		band_name = next
		band_changed.emit(band_name)


## The heat camera only renders meshes whose layer bit it culls to. A mesh with no exposed surface
## facing the runner is pulled off that layer for this frame instead of being drawn through a wall.
func show_in_heat(mesh: GeometryInstance3D, visible_now: bool) -> void:
	if not is_instance_valid(mesh) or _heat_layer <= 0:
		return
	if visible_now:
		mesh.layers |= 1 << _heat_layer
	else:
		mesh.layers &= ~(1 << _heat_layer)


func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0
