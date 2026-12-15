## A hovering security drone. It bobs along a patrol leg with a searchlight and dies visibly when
## the deck grounds it: rotors stop, the body drops, the lamp goes dark and it kicks sparks when it
## hits the floor.
class_name SecurityDrone
extends Node3D

signal grounded
signal power_changed(powered: bool)

@export var sector: StringName = &"A"
@export var drone_label := "DRN-01"
@export var hover_height := 2.1
@export var patrol_axis := Vector3(1, 0, 0)
@export var patrol_length := 4.0
@export var patrol_period := 9.0

var hack_node: HackableNode
var powered := true
var landed := false

var _body: Node3D
var _rotors: Array[Node3D] = []
var _eye: MeshInstance3D
var _beam: SpotLight3D
var _sparks: GPUParticles3D
var _t := 0.0
var _fall_speed := 0.0
var _home := Vector3.ZERO


func _ready() -> void:
	_home = Vector3.ZERO
	_build()
	hack_node = HackableNode.new()
	hack_node.name = "HackNode"
	hack_node.kind = HackTypes.Kind.DRONE
	hack_node.sector = sector
	hack_node.label = drone_label
	hack_node.anchor_offset = Vector3(0.0, 0.1, 0.0)
	hack_node.receiver_path = ^".."
	hack_node.power_required = false
	add_child(hack_node)
	Hacknet.ensure().sector_power_changed.connect(_on_sector_power)


func _build() -> void:
	var shell := HackKit.paint(HackKit.GRAPHITE, 0.3)
	var trim := HackKit.paint(HackKit.HULL_WHITE, 0.45)
	_body = Node3D.new()
	_body.name = "Body"
	_body.position = Vector3(0, hover_height, 0)
	add_child(_body)
	HackKit.box(_body, Vector3(0.44, 0.18, 0.58), Vector3.ZERO, shell, "Chassis")
	HackKit.box(_body, Vector3(0.24, 0.1, 0.3), Vector3(0, 0.13, -0.1), trim, "Cap")
	HackKit.label(_body, drone_label, Vector3(0, -0.02, -0.31), PI, 22, HackKit.BONE)
	_eye = HackKit.cylinder(_body, 0.05, 0.04, Vector3(0, -0.02, -0.32), HackKit.glow(HackKit.SIGNAL_RED, 4.0),
			"Eye", Vector3.FORWARD)
	HackKit.box(_body, Vector3(0.06, 0.04, 0.04), Vector3(0.18, 0.08, 0.2), HackKit.glow(HackKit.SIGNAL_RED, 3.0),
			"StatusLamp")
	for corner in [Vector3(-0.32, 0.06, -0.32), Vector3(0.32, 0.06, -0.32), Vector3(-0.32, 0.06, 0.32),
			Vector3(0.32, 0.06, 0.32)]:
		var arm := HackKit.box(_body, Vector3(0.28, 0.04, 0.05), corner * 0.62, shell, "Arm")
		arm.rotation.y = atan2(corner.x, corner.z)
		var rotor := Node3D.new()
		rotor.name = "Rotor"
		rotor.position = corner
		_body.add_child(rotor)
		HackKit.cylinder(rotor, 0.2, 0.012, Vector3.ZERO, HackKit.paint(HackKit.VOID, 0.6), "Blade")
		_rotors.append(rotor)

	_beam = SpotLight3D.new()
	_beam.name = "Searchlight"
	_beam.light_color = Color("#F2F4EF")
	_beam.light_energy = 2.2
	_beam.spot_range = 12.0
	_beam.spot_angle = 14.0
	_beam.light_volumetric_fog_energy = 0.8
	_beam.position = Vector3(0, -0.05, -0.3)
	_beam.rotation_degrees = Vector3(-72, 0, 0)
	_body.add_child(_beam)

	_sparks = GPUParticles3D.new()
	_sparks.name = "Sparks"
	_sparks.emitting = false
	_sparks.amount = 26
	_sparks.lifetime = 0.45
	_sparks.one_shot = true
	_sparks.explosiveness = 0.95
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0, 1, 0)
	process.spread = 80.0
	process.initial_velocity_min = 1.0
	process.initial_velocity_max = 3.5
	process.gravity = Vector3(0, -9.8, 0)
	process.scale_min = 0.025
	process.scale_max = 0.06
	_sparks.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var mat := HackKit.glow(HackKit.CYAN, 6.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	_sparks.draw_pass_1 = quad
	add_child(_sparks)


func _process(delta: float) -> void:
	_t += delta
	if _body == null:
		return
	if powered:
		var offset := patrol_axis.normalized() * sin(_t / patrol_period * TAU) * patrol_length * 0.5
		_body.position = Vector3(offset.x, hover_height + sin(_t * 1.7) * 0.06, offset.z)
		for rotor in _rotors:
			rotor.rotation.y += delta * 46.0
	elif not landed:
		_fall_speed += 9.8 * delta
		_body.position.y = maxf(_body.position.y - _fall_speed * delta, 0.14)
		if _body.position.y <= 0.1401:
			landed = true
			_body.rotation.z = deg_to_rad(24.0)
			_sparks.restart()
			_sparks.emitting = true
			grounded.emit()
	for rotor in _rotors:
		if not powered:
			rotor.rotation.y = lerp_angle(rotor.rotation.y, 0.0, 1.0 - exp(-6.0 * delta))


func set_powered(value: bool) -> void:
	if powered == value:
		return
	powered = value
	if _eye:
		_eye.material_override = HackKit.glow(HackKit.SIGNAL_RED, 4.0) if value else HackKit.paint(HackKit.VOID, 0.9)
	if _beam:
		_beam.visible = value
	power_changed.emit(value)
	if not value:
		_fall_speed = 0.0


func is_powered() -> bool:
	return powered


func hack_compromise(_node: Node) -> void:
	set_powered(false)


func hack_restore(_node: Node) -> void:
	if landed:
		return
	set_powered(true)


func _on_sector_power(_sector: StringName, _is_powered: bool) -> void:
	# The drone runs on its own cell: a grid cut does not drop it, which is what makes it a threat
	# worth spending a hack on.
	pass
