## The acid marker that steers the player: a light column, a ground ring and a mono label. Only the
## active objective shows one, so the fog never turns into a field of beacons.
class_name ObjectiveMarker
extends Node3D

const FONT_MONO := "res://assets/ui/fonts/SpaceMono-Bold.ttf"
const FONT_DISPLAY := "res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf"

@export var title := ""
@export var height := 7.0
@export var colour := Color("C8FF1E")

var _beam: MeshInstance3D
var _ring: MeshInstance3D
var _label: Label3D
var _t := 0.0


func _ready() -> void:
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.16
	beam_mesh.bottom_radius = 0.34
	beam_mesh.height = height
	beam_mesh.radial_segments = 8
	_beam = MeshInstance3D.new()
	_beam.mesh = beam_mesh
	_beam.position = Vector3(0, height * 0.5, 0)
	_beam.material_override = _glow_material(colour, 2.4)
	_beam.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.15
	ring_mesh.outer_radius = 1.3
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 6
	_ring = MeshInstance3D.new()
	_ring.mesh = ring_mesh
	_ring.position = Vector3(0, 0.08, 0)
	_ring.material_override = _glow_material(colour, 3.0)
	_ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

	_label = Label3D.new()
	_label.text = title.to_upper()
	_label.font = load(FONT_DISPLAY)
	_label.font_size = 96
	_label.pixel_size = 0.006
	_label.modulate = colour
	_label.outline_size = 8
	_label.outline_modulate = Color(0.04, 0.05, 0.06, 0.9)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = false
	_label.position = Vector3(0, height * 0.55, 0)
	add_child(_label)


func _glow_material(c: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = energy
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _process(delta: float) -> void:
	_t += delta
	if _ring:
		_ring.rotation.y += delta * 0.6
		var s := 1.0 + sin(_t * 2.2) * 0.06
		_ring.scale = Vector3(s, 1.0, s)
	if _beam:
		_beam.scale = Vector3(1.0, 1.0 + sin(_t * 1.7) * 0.02, 1.0)
