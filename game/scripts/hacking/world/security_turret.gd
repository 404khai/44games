## An automated turret. It sweeps the corridor on red scan light while it has power; the deck powers
## it down and it droops, its eye dies and its lamp turns acid. Damage is the combat thread's: this
## actor only owns the powered / dead state and the world read.
class_name SecurityTurret
extends Node3D

signal power_changed(powered: bool)

@export var sector: StringName = &"A"
@export var turret_label := "TRT-01"
@export var track_targets := true
@export var track_range := 18.0

var hack_node: HackableNode
var powered := true

var _head: Node3D
var _barrels: Node3D
var _eye: MeshInstance3D
var _lamp: MeshInstance3D
var _scan: SpotLight3D
var _sweep := 0.0
var _target: Node3D


func _ready() -> void:
	_build()
	hack_node = HackableNode.new()
	hack_node.name = "HackNode"
	hack_node.kind = HackTypes.Kind.TURRET
	hack_node.sector = sector
	hack_node.label = turret_label
	hack_node.anchor_offset = Vector3(0.0, 1.2, 0.0)
	hack_node.receiver_path = ^".."
	add_child(hack_node)
	Hacknet.ensure().sector_power_changed.connect(_on_sector_power)
	if not Hacknet.sector_powered(sector):
		set_powered(false)


func _build() -> void:
	var shell := HackKit.paint(HackKit.GUNMETAL, 0.4)
	var dark := HackKit.paint(HackKit.GRAPHITE, 0.3)
	var steel := HackKit.metal(HackKit.STEEL)
	HackKit.cylinder(self, 0.42, 0.12, Vector3(0, 0.06, 0), dark, "Base")
	HackKit.cylinder(self, 0.3, 0.62, Vector3(0, 0.4, 0), shell, "Pedestal")
	HackKit.box(self, Vector3(0.9, 0.1, 0.9), Vector3(0, 0.74, 0), dark, "Shoulder")
	HackKit.label(self, turret_label, Vector3(0, 0.5, -0.31), 0, 40, HackKit.BONE)
	HackKit.label(self, "AUTO", Vector3(0, 0.32, -0.31), 0, 26, HackKit.HAZARD_YELLOW)

	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0, 0.92, 0)
	add_child(_head)
	HackKit.box(_head, Vector3(0.62, 0.36, 0.5), Vector3.ZERO, shell, "Housing")
	HackKit.box(_head, Vector3(0.2, 0.12, 0.34), Vector3(0, 0.12, -0.32), dark, "Sensor")
	_eye = HackKit.cylinder(_head, 0.05, 0.03, Vector3(0, 0.12, -0.5), HackKit.glow(HackKit.SIGNAL_RED, 4.0),
			"Eye", Vector3.FORWARD)
	_barrels = Node3D.new()
	_barrels.name = "Barrels"
	_barrels.position = Vector3(0.16, -0.06, -0.28)
	_head.add_child(_barrels)
	HackKit.cylinder(_barrels, 0.045, 0.66, Vector3(0, 0, -0.2), steel, "BarrelL", Vector3.FORWARD)
	HackKit.cylinder(_barrels, 0.045, 0.66, Vector3(0.12, 0, -0.2), steel, "BarrelR", Vector3.FORWARD)
	_lamp = HackKit.box(self, Vector3(0.1, 0.05, 0.05), Vector3(0.32, 0.78, 0), HackKit.glow(HackKit.SIGNAL_RED, 3.0),
			"StatusLamp")

	_scan = SpotLight3D.new()
	_scan.name = "Scan"
	_scan.light_color = HackKit.SIGNAL_RED
	_scan.light_energy = 1.3
	_scan.spot_range = minf(track_range, 14.0)
	_scan.spot_angle = 9.0
	# A red spot at full fog energy turns the whole hall pink through the volumetrics.
	_scan.light_volumetric_fog_energy = 0.6
	_scan.position = Vector3(0, 0.12, -0.5)
	_scan.rotation_degrees = Vector3(-90, 0, 0)
	_head.add_child(_scan)


func _process(delta: float) -> void:
	if _head == null:
		return
	if not powered:
		_head.rotation = _head.rotation.lerp(Vector3(deg_to_rad(28.0), 0, 0), 1.0 - exp(-4.0 * delta))
		return
	_target = _find_target()
	if _target:
		var to := _target.global_position - _head.global_position
		var yaw := atan2(-to.x, -to.z)
		_head.rotation.y = lerp_angle(_head.rotation.y, yaw, 1.0 - exp(-6.0 * delta))
		_head.rotation.x = lerp_angle(_head.rotation.x, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.5, 0.5),
				1.0 - exp(-4.0 * delta))
	else:
		_sweep += delta
		_head.rotation.y = sin(_sweep * 0.6) * deg_to_rad(48.0)
		_head.rotation.x = lerp_angle(_head.rotation.x, 0.0, 1.0 - exp(-3.0 * delta))


func _find_target() -> Node3D:
	if not track_targets or not is_inside_tree():
		return null
	var candidates := get_tree().get_nodes_in_group(&"player")
	if candidates.is_empty():
		return null
	var candidate := candidates[0] as Node3D
	if candidate == null:
		return null
	if candidate.global_position.distance_to(global_position) > track_range:
		return null
	return candidate


## Power state. The deck calls this with false; the grid calls it through the sector signal.
func set_powered(value: bool) -> void:
	if powered == value:
		return
	powered = value
	if _eye:
		_eye.material_override = HackKit.glow(HackKit.SIGNAL_RED, 4.0) if value else HackKit.paint(HackKit.VOID, 0.9)
	if _scan:
		_scan.visible = value
	if _lamp:
		_lamp.material_override = HackKit.glow(HackKit.SIGNAL_RED, 3.0) if value \
				else HackKit.paint(HackKit.VOID, 0.9)
	power_changed.emit(value)


func is_powered() -> bool:
	return powered


func disarm() -> void:
	set_powered(false)


func hack_compromise(_node: Node) -> void:
	set_powered(false)
	if _lamp:
		_lamp.material_override = HackKit.glow(HackKit.ACID, 2.4)


func hack_restore(_node: Node) -> void:
	set_powered(true)


func _on_sector_power(powered_sector: StringName, is_powered_now: bool) -> void:
	if powered_sector == sector and not is_powered_now:
		set_powered(false)
