## Graybox stand-in for a runner model: reads facing, palette and crouch at a glance.
## Real character scenes replace this through CharacterDefinition.model_scene.
extends Node3D

var _height := 1.85
var _crouch := 0.0
var _body_pivot: Node3D
var _materials: Dictionary = {}


func _ready() -> void:
	_build()


func apply_definition(definition: CharacterDefinition) -> void:
	if _materials.is_empty():
		_build()
	(_materials[&"primary"] as StandardMaterial3D).albedo_color = definition.primary_color
	(_materials[&"secondary"] as StandardMaterial3D).albedo_color = definition.secondary_color
	var accent := _materials[&"accent"] as StandardMaterial3D
	accent.albedo_color = definition.accent_color
	accent.emission = definition.accent_color


func set_height(height: float) -> void:
	_height = height
	_update_pose()


func set_crouch_amount(amount: float) -> void:
	_crouch = clampf(amount, 0.0, 1.0)
	_update_pose()


func _build() -> void:
	if _body_pivot:
		return
	_materials[&"primary"] = _material(Color("#b3121f"), 0.42, 0.0)
	_materials[&"secondary"] = _material(Color("#222428"), 0.3, 0.2)
	var accent := _material(Color("#c8ff1e"), 0.25, 0.0)
	accent.emission_enabled = true
	accent.emission = Color("#c8ff1e")
	accent.emission_energy_multiplier = 2.0
	_materials[&"accent"] = accent

	_body_pivot = Node3D.new()
	_body_pivot.name = "Body"
	add_child(_body_pivot)
	var torso := CapsuleMesh.new()
	torso.radius = 0.3
	torso.height = 1.0
	_part("Torso", torso, &"primary", Vector3(0, 1.3, 0))
	var hips := CapsuleMesh.new()
	hips.radius = 0.24
	hips.height = 0.9
	_part("Legs", hips, &"secondary", Vector3(0, 0.45, 0))
	_part("Head", _box(Vector3(0.26, 0.3, 0.3)), &"secondary", Vector3(0, 1.72, -0.02))
	_part("Visor", _box(Vector3(0.28, 0.07, 0.16)), &"accent", Vector3(0, 1.75, -0.12))
	_part("ChestPlate", _box(Vector3(0.44, 0.34, 0.12)), &"secondary", Vector3(0, 1.38, -0.24))
	_part("Pack", _box(Vector3(0.4, 0.5, 0.2)), &"secondary", Vector3(0, 1.32, 0.3))
	_part("PackStripe", _box(Vector3(0.08, 0.42, 0.02)), &"primary", Vector3(0.1, 1.32, 0.41))
	_update_pose()


func _update_pose() -> void:
	if _body_pivot == null:
		return
	var stand_scale := _height / 1.9
	_body_pivot.scale = Vector3(1.0, stand_scale * lerpf(1.0, 0.62, _crouch), 1.0)


func _part(part_name: String, mesh: Mesh, material_key: StringName, at: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.material_override = _materials[material_key]
	instance.position = at
	_body_pivot.add_child(instance)


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material
