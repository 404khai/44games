## The sector's breaker cabinet. Compromising it cuts mains power to the sector: every powered
## HackableNode in that sector goes offline (turrets, readers, cameras), the door maglocks release,
## and the level darkens through Hacknet's sector_power_changed signal (the lab hands that to the
## lighting preset, which is the documented contract in docs/hacking-contracts.md).
class_name PowerGrid
extends Node3D

signal power_cut
signal power_restored

@export var sector: StringName = &"A"
@export var grid_label := "PWR-A"
## Seconds of darkness after which the sector's backup bus restores power. 0 stays dark forever.
@export var backup_seconds := 0.0

var hack_node: HackableNode
var cut := false

var _lamps: Array[MeshInstance3D] = []
var _screen: MeshInstance3D
var _lever: Node3D
var _sparks: GPUParticles3D


func _ready() -> void:
	_build()
	hack_node = HackableNode.new()
	hack_node.name = "HackNode"
	hack_node.kind = HackTypes.Kind.GRID
	hack_node.sector = sector
	hack_node.label = grid_label
	hack_node.anchor_offset = Vector3(0.0, 1.25, -0.3)
	hack_node.receiver_path = ^".."
	hack_node.power_required = false
	add_child(hack_node)
	if not Hacknet.sector_powered(sector):
		cut = true
		_apply_power_visuals()


func _build() -> void:
	var shell := HackKit.paint(HackKit.HULL_WHITE, 0.5)
	var dark := HackKit.paint(HackKit.GRAPHITE, 0.35)
	var hazard := HackKit.paint(HackKit.HAZARD_YELLOW, 0.5)
	HackKit.box(self, Vector3(1.16, 1.72, 0.42), Vector3(0, 0.86, 0), shell, "Cabinet")
	HackKit.box(self, Vector3(1.2, 0.16, 0.46), Vector3(0, 1.76, 0), dark, "Cap")
	HackKit.box(self, Vector3(1.16, 0.1, 0.44), Vector3(0, 0.05, 0), hazard, "KickStrip")
	HackKit.box(self, Vector3(0.86, 0.5, 0.04), Vector3(0, 1.24, -0.22), dark, "Panel")
	_screen = HackKit.box(self, Vector3(0.5, 0.24, 0.02), Vector3(0, 1.3, -0.25),
			HackKit.screen(HackKit.SAFETY_ORANGE, 0.9), "BusScreen")
	for i in 3:
		_lamps.append(HackKit.box(self, Vector3(0.16, 0.05, 0.04), Vector3(-0.32 + i * 0.18, 1.05, -0.23),
				HackKit.glow(HackKit.ACID, 3.0), "StatusLamp" if i == 0 else "PhaseLamp%d" % i))
	_lever = Node3D.new()
	_lever.name = "Lever"
	_lever.position = Vector3(0.42, 1.05, -0.24)
	add_child(_lever)
	HackKit.box(_lever, Vector3(0.06, 0.26, 0.06), Vector3(0, -0.1, 0), HackKit.metal(HackKit.STEEL), "Handle")
	HackKit.cylinder(_lever, 0.05, 0.07, Vector3.ZERO, dark, "Pivot", Vector3.RIGHT)
	HackKit.label(self, grid_label, Vector3(0, 1.58, -0.24), 0, 62, HackKit.BONE)
	HackKit.label(self, "SECTOR " + String(sector) + " // MAINS", Vector3(0, 1.44, -0.24), 0, 30, HackKit.STEEL)
	HackKit.label(self, "// CUT", Vector3(0, 0.86, -0.24), 0, 34, HackKit.HAZARD_YELLOW)

	_sparks = GPUParticles3D.new()
	_sparks.name = "Sparks"
	_sparks.emitting = false
	_sparks.amount = 24
	_sparks.lifetime = 0.5
	_sparks.one_shot = true
	_sparks.explosiveness = 0.9
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0, 1, -1)
	process.spread = 55.0
	process.initial_velocity_min = 1.5
	process.initial_velocity_max = 4.5
	process.gravity = Vector3(0, -9.8, 0)
	process.scale_min = 0.03
	process.scale_max = 0.07
	process.color = HackKit.CYAN
	_sparks.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var mat := HackKit.glow(HackKit.BONE, 6.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	_sparks.draw_pass_1 = quad
	_sparks.position = Vector3(0, 1.2, -0.3)
	add_child(_sparks)


func _process(delta: float) -> void:
	if _lever:
		var target := deg_to_rad(52.0) if cut else 0.0
		_lever.rotation.x = lerp_angle(_lever.rotation.x, target, 1.0 - exp(-8.0 * delta))


func cut_power() -> void:
	if cut:
		return
	cut = true
	_apply_power_visuals()
	Hacknet.ensure().set_sector_power(sector, false)
	if _sparks:
		_sparks.restart()
		_sparks.emitting = true
	power_cut.emit()
	if backup_seconds > 0.0:
		get_tree().create_timer(backup_seconds).timeout.connect(restore_power)


func restore_power() -> void:
	if not cut:
		return
	cut = false
	_apply_power_visuals()
	Hacknet.ensure().set_sector_power(sector, true)
	power_restored.emit()


func is_cut() -> bool:
	return cut


func _apply_power_visuals() -> void:
	for lamp in _lamps:
		lamp.material_override = HackKit.paint(HackKit.VOID, 0.9) if cut else HackKit.glow(HackKit.ACID, 3.0)
	if _screen:
		_screen.material_override = HackKit.screen(HackKit.SAFETY_ORANGE, 0.9) if not cut \
				else HackKit.paint(HackKit.VOID, 0.9)


func hack_compromise(_node: Node) -> void:
	cut_power()


func hack_restore(_node: Node) -> void:
	restore_power()
