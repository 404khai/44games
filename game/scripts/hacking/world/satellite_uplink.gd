## The facility's satellite uplink dish. Jamming it opens a window in which the AI cannot call
## reinforcements and the mission's alarm cannot escalate: the AI asks Hacknet.satellite_jammed()
## before any backup call, and the mission reads the same flag for its escalation chain.
class_name SatelliteUplink
extends Node3D

signal jammed_started(seconds: float)
signal jammed_ended

@export var sector: StringName = &"A"
@export var uplink_label := "SAT-01"
@export var jam_seconds := 45.0

var hack_node: HackableNode
var jammed := false

var _dish: Node3D
var _beacon: MeshInstance3D
var _status: Label3D
var _track := 0.0
var _t := 0.0


func _ready() -> void:
	_build()
	hack_node = HackableNode.new()
	hack_node.name = "HackNode"
	hack_node.kind = HackTypes.Kind.SATELLITE
	hack_node.sector = sector
	hack_node.label = uplink_label
	hack_node.anchor_offset = Vector3(0.0, 1.6, 0.0)
	hack_node.receiver_path = ^".."
	hack_node.power_required = false
	add_child(hack_node)
	if Hacknet.satellite_jammed():
		jammed = true
		_apply_visuals()
	# The bus window expires on its own; the world has to follow it, not keep claiming a jam.
	var bus := Hacknet.ensure()
	if not bus.satellite_jam_changed.is_connected(_on_jam_changed):
		bus.satellite_jam_changed.connect(_on_jam_changed)


## The jam window belongs to Hacknet: when it closes, the dish comes back without a second call.
func _on_jam_changed(active: bool, _seconds_left: float) -> void:
	if active == jammed:
		return
	jammed = active
	_apply_visuals()
	if active:
		jammed_started.emit(Hacknet.satellite_seconds_left())
	else:
		jammed_ended.emit()


func _build() -> void:
	var shell := HackKit.paint(HackKit.HULL_WHITE, 0.45)
	var dark := HackKit.paint(HackKit.GRAPHITE, 0.35)
	var steel := HackKit.metal(HackKit.STEEL)
	HackKit.cylinder(self, 0.5, 0.16, Vector3(0, 0.08, 0), dark, "Foot")
	HackKit.cylinder(self, 0.14, 2.2, Vector3(0, 1.2, 0), steel, "Mast")

	_dish = Node3D.new()
	_dish.name = "Dish"
	_dish.position = Vector3(0, 2.3, 0)
	_dish.rotation = Vector3(deg_to_rad(-52.0), 0, 0)
	add_child(_dish)
	var bowl := SphereMesh.new()
	bowl.radius = 1.05
	bowl.height = 0.55
	bowl.is_hemisphere = true
	bowl.radial_segments = 24
	bowl.rings = 8
	var bowl_instance := MeshInstance3D.new()
	bowl_instance.name = "Bowl"
	bowl_instance.mesh = bowl
	bowl_instance.material_override = shell
	bowl_instance.scale = Vector3(1.0, 1.0, 1.0)
	bowl_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_dish.add_child(bowl_instance)
	HackKit.cylinder(_dish, 0.05, 0.9, Vector3(0, 0.55, 0), steel, "Horn")
	HackKit.cylinder(_dish, 0.07, 0.12, Vector3(0, 1.02, 0), dark, "Feed")
	var torus := TorusMesh.new()
	torus.inner_radius = 1.0
	torus.outer_radius = 1.08
	torus.rings = 32
	torus.ring_segments = 6
	var rim := MeshInstance3D.new()
	rim.name = "Rim"
	rim.mesh = torus
	rim.material_override = HackKit.paint(HackKit.SAFETY_ORANGE, 0.5)
	rim.position = Vector3(0, 0.06, 0)
	rim.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_dish.add_child(rim)

	HackKit.box(self, Vector3(0.7, 0.5, 0.5), Vector3(0, 0.45, 0.34), dark, "Transceiver")
	HackKit.label(self, uplink_label, Vector3(0, 0.48, 0.6), PI, 40, HackKit.BONE)
	HackKit.label(self, "UPLINK // L-BAND", Vector3(0, 0.34, 0.6), PI, 22, HackKit.STEEL)
	_beacon = HackKit.box(self, Vector3(0.12, 0.12, 0.12), Vector3(0, 2.75, 0), HackKit.glow(HackKit.CYAN, 3.5),
			"StatusLamp")
	_status = HackKit.label(self, "LINK  OK", Vector3(0, 0.62, 0.6), PI, 30, HackKit.CYAN)


func _process(delta: float) -> void:
	_t += delta
	if _dish == null:
		return
	if jammed:
		_dish.rotation.x = lerp_angle(_dish.rotation.x, deg_to_rad(-8.0), 1.0 - exp(-3.0 * delta))
		_dish.rotation.z = lerp_angle(_dish.rotation.z, deg_to_rad(18.0), 1.0 - exp(-3.0 * delta))
	else:
		_track += delta
		_dish.rotation.y = sin(_track * 0.25) * 0.5
		_dish.rotation.x = lerp_angle(_dish.rotation.x, deg_to_rad(-52.0), 1.0 - exp(-2.0 * delta))


## Jam for `seconds` (0 uses the exported default). The AI and the mission read the flag.
func jam(seconds := 0.0) -> void:
	var window := seconds if seconds > 0.0 else jam_seconds
	jammed = true
	_apply_visuals()
	Hacknet.ensure().jam_satellite(window)
	jammed_started.emit(window)


func unjam() -> void:
	if not jammed:
		return
	jammed = false
	_apply_visuals()
	Hacknet.ensure().clear_satellite_jam()
	jammed_ended.emit()


func is_jammed() -> bool:
	return jammed


func _apply_visuals() -> void:
	if _beacon:
		_beacon.material_override = HackKit.glow(HackKit.VIOLET if jammed else HackKit.CYAN, 3.5)
	if _status:
		_status.text = "JAMMED  // NO UPLINK" if jammed else "LINK  OK"
		_status.modulate = HackKit.VIOLET if jammed else HackKit.CYAN


func hack_compromise(_node: Node) -> void:
	jam()


func hack_restore(_node: Node) -> void:
	unjam()


func _exit_tree() -> void:
	var bus := Hacknet.instance
	if is_instance_valid(bus) and bus.satellite_jam_changed.is_connected(_on_jam_changed):
		bus.satellite_jam_changed.disconnect(_on_jam_changed)
	# The jam window belongs to the level; leaving the level must not strand the AI's flag.
	if jammed:
		Hacknet.ensure().clear_satellite_jam()
