## A door with a clearance reader. Closed until the director grants the matching token; slides into
## its pocket and turns the reader from red to acid when it opens.
class_name ClearanceGate
extends Node3D

signal gate_opened(id: StringName)

@export var id: StringName = &"gate"
@export var requires_clearance: StringName = &"ID"
@export var open_distance := 2.6
@export var open_seconds := 0.6
## Closed door leaf position, in local space.
@export var closed_offset := Vector3.ZERO
@export var slide_axis := Vector3.LEFT

var opened := false
var _leaf: MeshInstance3D
var _leaf_body: StaticBody3D
var _reader: MeshInstance3D
var _tween: Tween


func configure(leaf_mesh: Mesh, reader_material: Material) -> void:
	_leaf = MeshInstance3D.new()
	_leaf.name = "Leaf"
	_leaf.mesh = leaf_mesh
	_leaf.position = closed_offset
	add_child(_leaf)
	_leaf_body = StaticBody3D.new()
	_leaf_body.collision_layer = 1
	_leaf_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.56, 2.94, 0.12)
	cs.shape = shape
	cs.position = Vector3(0, 1.47, 0)
	_leaf_body.add_child(cs)
	_leaf.add_child(_leaf_body)
	_reader = MeshInstance3D.new()
	_reader.name = "ReaderLamp"
	var lamp := BoxMesh.new()
	lamp.size = Vector3(0.16, 0.06, 0.06)
	_reader.mesh = lamp
	if reader_material:
		_reader.material_override = reader_material
	_reader.position = Vector3(1.64, 1.46, -0.2)
	add_child(_reader)
	_set_reader(false)


func _set_reader(granted: bool) -> void:
	if _reader == null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("C8FF1E") if granted else Color("FF2A3D")
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 2.6
	_reader.material_override = mat


func can_open(clearances: Dictionary) -> bool:
	return clearances.has(requires_clearance)


func open(instant := false) -> void:
	if opened:
		return
	opened = true
	_set_reader(true)
	if _leaf_body:
		_leaf_body.process_mode = Node.PROCESS_MODE_DISABLED
		_leaf_body.collision_layer = 0
	if _leaf == null:
		gate_opened.emit(id)
		return
	var target := _leaf.position + slide_axis * open_distance
	if instant:
		_leaf.position = target
	else:
		if _tween and _tween.is_valid():
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(_leaf, "position", target, open_seconds).set_trans(Tween.TRANS_CUBIC)
	gate_opened.emit(id)
