## A WARDEN-sized body that walks a lane through the stand, for the grass lab and its tests.
##
## In the game the movers are the runner (`player` group) and real `EnemyAgent`s; this stand-in
## registers itself in the `enemies` group and carries an `archetype`, so the vegetation field treats
## it exactly like an agent and its footfalls resolve to `footstep.<archetype>.<surface>`.
class_name VegetationMoverWalker
extends Node3D

@export var archetype: EnemyArchetype
@export var speed := 1.7
## The lane runs along Z from -lane.y to +lane.y at lane.x.
@export var lane := Vector2(-4.5, 6.0)
@export var walk_back := true

var _distance := 0.0
var _direction := 1.0


func _ready() -> void:
	add_to_group(&"enemies")
	if archetype == null:
		archetype = EnemyArchetype.new()
		archetype.id = &"scout"
	_build_body()


## Graphite plates over a dark under-suit with a signal-red chest band, at real scale (1.88 m): a
## body that reads as a WARDEN at gameplay distance without importing the character pipeline.
func _build_body() -> void:
	var height := archetype.stand_height if archetype != null else 1.88
	var suit := StandardMaterial3D.new()
	suit.albedo_color = Color("1C1E21")
	suit.roughness = 0.62
	var plate := StandardMaterial3D.new()
	plate.albedo_color = Color("34383D")
	plate.roughness = 0.45
	plate.metallic = 0.35
	var band := StandardMaterial3D.new()
	band.albedo_color = Color("FF2A3D")
	band.roughness = 0.5
	var parts := [
		["Legs", Vector3(0.34, height * 0.44, 0.26), Vector3(0.0, height * 0.22, 0.0), suit],
		["Torso", Vector3(0.46, height * 0.34, 0.30), Vector3(0.0, height * 0.60, 0.0), plate],
		["Band", Vector3(0.47, 0.09, 0.31), Vector3(0.0, height * 0.66, 0.0), band],
		["Head", Vector3(0.24, 0.26, 0.26), Vector3(0.0, height * 0.88, 0.0), suit],
	]
	for part: Array in parts:
		var mesh := BoxMesh.new()
		mesh.size = part[1]
		var instance := MeshInstance3D.new()
		instance.name = String(part[0])
		instance.mesh = mesh
		instance.material_override = part[3]
		instance.position = part[2]
		add_child(instance)


func _physics_process(delta: float) -> void:
	var span := lane.y * 2.0
	_distance += speed * _direction * delta
	if _distance > span:
		if walk_back:
			_distance = span
			_direction = -1.0
		else:
			_distance = 0.0
	elif _distance < 0.0 and walk_back:
		_distance = 0.0
		_direction = 1.0
	global_position.z = -lane.y + _distance
	rotation.y = 0.0 if _direction > 0.0 else PI
