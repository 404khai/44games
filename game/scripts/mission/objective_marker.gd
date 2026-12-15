## Acid waypoint over whatever the mission wants the runner to look at. Markers hide themselves
## when their objective is locked or done, and can follow a carried item.
class_name ObjectiveMarker
extends Node3D

enum Kind { WAYPOINT, ITEM, DOOR, EXIT }

@export var objective_id: StringName = &""
@export var caption := "OBJECTIVE"
@export var kind: Kind = Kind.WAYPOINT
@export var color := Color("#c8ff1e")
@export var beam_height := 3.2
## Keeps pointing at the target after the objective completes (a dropped charge, an open door).
@export var persist_after_complete := false
## Hide while the runner holds this item (the charge you are carrying needs no arrow).
@export var hide_on_hold: StringName = &""
@export var label_offset := 3.5

var _beam: MeshInstance3D
var _ring: MeshInstance3D
var _label: Label3D
var _shown := true


func _ready() -> void:
	_build()
	add_to_group(&"objective_marker")
	var director := MissionDirector.find(self)
	if director:
		director.register_marker(self)


func should_show(state: MissionState, belt: BeltInventory) -> bool:
	if state == null or objective_id == &"":
		return true
	if hide_on_hold != &"" and belt and belt.has_item(hide_on_hold):
		return false
	if state.is_active(objective_id):
		return true
	if state.is_complete(objective_id) and persist_after_complete:
		return true
	if state.is_failed(objective_id):
		return true
	return false


func set_shown(value: bool) -> void:
	if _shown == value:
		return
	_shown = value
	visible = value
	set_process(value)


func _process(delta: float) -> void:
	if _ring:
		_ring.rotate_y(delta * 1.4)


func _build() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 4.0
	material.no_depth_test = false

	_beam = MeshInstance3D.new()
	_beam.name = "Beam"
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.035
	beam_mesh.bottom_radius = 0.035
	beam_mesh.height = beam_height
	_beam.mesh = beam_mesh
	_beam.material_override = material
	_beam.position = Vector3(0.0, beam_height * 0.5, 0.0)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)

	_ring = MeshInstance3D.new()
	_ring.name = "Ring"
	var ring_mesh := BoxMesh.new()
	ring_mesh.size = Vector3(0.72, 0.02, 0.02)
	_ring.mesh = ring_mesh
	_ring.material_override = material
	_ring.position = Vector3(0.0, 0.06, 0.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

	var cross := MeshInstance3D.new()
	cross.name = "RingCross"
	cross.mesh = ring_mesh
	cross.material_override = material
	cross.position = Vector3(0.0, 0.06, 0.0)
	cross.rotation.y = PI * 0.5
	cross.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cross)

	_label = Label3D.new()
	_label.name = "Caption"
	_label.text = caption
	_label.font = preload("res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf")
	_label.font_size = 64
	_label.pixel_size = 0.006
	_label.modulate = color
	_label.outline_size = 14
	_label.outline_modulate = Color("#0a0b0d")
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = false
	_label.position = Vector3(0.0, label_offset, 0.0)
	add_child(_label)
