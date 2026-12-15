## A structure luminaire: the fixture mesh plus the light that actually lights the room.
##
## The kits keep every luminaire out of the merged geometry (`light_*` in StructureKit) so lighting
## can be driven at runtime: `set_power(0)` kills a room, `flicker()` makes a failing fitting stutter,
## and the electricity feature dims the nearest fixtures when an arc fires.
class_name StructureLight
extends Node3D

@export var energy := 1.8
@export var light_range := 6.0
@export var colour := Color("E8F4F8")
## Spot lights are used for down-lights over server racks and gantries.
@export var spot := false
## 0 keeps the light steady; higher values add a random per-frame wobble.
@export var flicker_amount := 0.0

var lamp: Light3D
var power := 1.0
var _flicker_time := 0.0
var _flicker_strength := 0.0
var _rng := RandomNumberGenerator.new()


func build_light(offset: Vector3, spot_angle := 42.0) -> void:
	_rng.randomize()
	if spot:
		var light := SpotLight3D.new()
		light.spot_range = light_range
		light.spot_angle = spot_angle
		light.spot_attenuation = 1.4
		light.rotation_degrees = Vector3(-90, 0, 0)
		lamp = light
	else:
		var light := OmniLight3D.new()
		light.omni_range = light_range
		light.omni_attenuation = 1.2
		lamp = light
	lamp.name = "Lamp"
	lamp.position = offset
	lamp.light_color = colour
	lamp.light_energy = energy
	# A fixture is a practical, not a fog lamp: at 1.6 volumetric energy a deck flood of 2.4 energy
	# renders as a ball of lit fog (the two white blobs the CAPY-29 review measured on the oil
	# platform), so the haze gets only what a real fixture scatters. Down-lights cast the shadow that
	# gives a room its terminator; wash omnis stay shadowless, because a shadow map per omni in a room
	# with a dozen fittings is the whole frame's budget.
	lamp.shadow_enabled = spot
	if spot:
		lamp.shadow_bias = 0.06
		lamp.shadow_normal_bias = 1.8
	lamp.light_volumetric_fog_energy = 0.45
	add_child(lamp)


func set_power(value: float) -> void:
	power = clampf(value, 0.0, 4.0)
	if lamp:
		lamp.light_energy = energy * power


## A stutter: dims and recovers over `seconds`, the way a failing ballast behaves.
func flicker(seconds := 0.4, strength := 0.55) -> void:
	_flicker_time = seconds
	_flicker_strength = strength


func is_lit() -> bool:
	return power > 0.01


func _process(delta: float) -> void:
	if lamp == null:
		return
	var value := power
	if _flicker_time > 0.0:
		_flicker_time -= delta
		value *= 1.0 - _flicker_strength * absf(sin(_flicker_time * 42.0 + _rng.randf() * 0.4))
	if flicker_amount > 0.0:
		value *= 1.0 - flicker_amount * _rng.randf()
	lamp.light_energy = energy * value
