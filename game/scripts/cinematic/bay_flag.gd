## The drop bay's livery flag: a slipstream flag on a short mast at the ramp edge.
##
## The cloth is a subdivided plane displaced in the vertex shader — a travelling wave that grows
## from the pin at the pole to the fly end, plus a snap that only shows when the airspeed is high.
## It is the one thing in the bay that makes the open ramp read as an open door at 200 km/h rather
## than a hole in a static set.
class_name BayFlag
extends Node3D

const SHADER := preload("res://materials/wind_flag.gdshader")
const HAZARD := Color("#FFD21F")
const GRAPHITE := Color("#1C1E21")

var _material: ShaderMaterial
var _clock := 0.0
var _wind := 9.0


func _ready() -> void:
	_build()


func set_wind(speed: float) -> void:
	_wind = maxf(speed, 0.0)
	if _material:
		_material.set_shader_parameter(&"wind_speed", _wind)


func tick(delta: float) -> void:
	_clock += delta
	if _material:
		_material.set_shader_parameter(&"clock", _clock)


func _build() -> void:
	var mast := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.022
	rod.bottom_radius = 0.026
	rod.height = 1.5
	rod.radial_segments = 8
	mast.mesh = rod
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("#3A3F44")
	steel.metallic = 0.7
	steel.roughness = 0.35
	mast.material_override = steel
	mast.position = Vector3(0.0, 0.75, 0.0)
	add_child(mast)

	# Hazard-painted base plate, so the mast belongs to the deck furniture.
	var base := MeshInstance3D.new()
	var plate := CylinderMesh.new()
	plate.top_radius = 0.13
	plate.bottom_radius = 0.16
	plate.height = 0.06
	base.mesh = plate
	var hazard := StandardMaterial3D.new()
	hazard.albedo_color = HAZARD
	hazard.roughness = 0.55
	base.material_override = hazard
	base.position = Vector3(0.0, 0.03, 0.0)
	add_child(base)

	# The cloth: pinned at UV.x = 0 to the mast, streaming along +Z into the slipstream.
	var cloth := MeshInstance3D.new()
	cloth.name = "Cloth"
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.62, 1.05)
	plane.subdivide_width = 14
	plane.subdivide_depth = 8
	plane.orientation = PlaneMesh.FACE_X
	cloth.mesh = plane
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"cloth_color", Color("#D9DCD6"))
	_material.set_shader_parameter(&"stripe_color", Color("#E5541C"))
	_material.set_shader_parameter(&"wave_color", Color("#C8FF1E"))
	_material.set_shader_parameter(&"wind_speed", _wind)
	_material.set_shader_parameter(&"clock", 0.0)
	cloth.material_override = _material
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# PlaneMesh FACE_X lies in the local YZ plane; turn it so the cloth hangs down the mast and
	# flies aft, with its normal across the bay.
	cloth.rotation.y = 0.0
	cloth.position = Vector3(0.0, 1.28, 0.0)
	add_child(cloth)
