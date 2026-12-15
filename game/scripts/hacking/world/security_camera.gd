## A facility CCTV camera: housing, lens, mount, status lamp and a real Camera3D behind the lens.
## Take the node over with the deck and the lens turns cyan and stops sweeping, so the world shows
## who owns the feed. The CCTVFeed overlay renders this camera's view and pans it.
##
## Place it in a level, set `sector` and `cam_label`; it registers its own HackableNode.
class_name SecurityCamera
extends Node3D

signal feed_available(camera: SecurityCamera)

@export var sector: StringName = &"A"
@export var cam_label := "CAM 01"
## Sweep while the sector owns this camera.
@export var sweeping := true
@export var sweep_arc_deg := 58.0
@export var sweep_period := 11.0
@export var feed_fov := 64.0
@export var anchor_height := 0.0

var hack_node: HackableNode
var owned := false
var feed_camera: Camera3D

var _yaw := 0.0
var _t := 0.0
var _housing: Node3D
var _lens: MeshInstance3D
var _lamp: MeshInstance3D
var _bodies: Array[Node] = []


func _ready() -> void:
	add_to_group(&"security_cameras")
	_build()
	hack_node = HackableNode.new()
	hack_node.name = "HackNode"
	hack_node.kind = HackTypes.Kind.CCTV
	hack_node.sector = sector
	hack_node.label = cam_label
	hack_node.anchor_offset = Vector3(0.0, 0.0, -0.2)
	hack_node.receiver_path = ^".."
	add_child(hack_node)
	hack_node.compromised.connect(_on_compromised)
	hack_node.restored.connect(_on_restored)


func _build() -> void:
	var paint := HackKit.paint(HackKit.HULL_WHITE, 0.48)
	var dark := HackKit.paint(HackKit.GRAPHITE, 0.35)
	var steel := HackKit.metal(HackKit.STEEL)

	# Wall mount arm and pivot.
	HackKit.cylinder(self, 0.06, 0.5, Vector3(0, 0.15, 0.3), steel, "Arm", Vector3.FORWARD)
	HackKit.box(self, Vector3(0.22, 0.22, 0.16), Vector3(0, 0.12, 0.34), dark, "Pivot")

	_housing = Node3D.new()
	_housing.name = "Housing"
	_housing.position = Vector3(0, 0.12, 0.18)
	add_child(_housing)
	HackKit.box(_housing, Vector3(0.36, 0.24, 0.54), Vector3(0, 0, -0.12), paint, "Body")
	HackKit.box(_housing, Vector3(0.38, 0.06, 0.44), Vector3(0, 0.15, -0.14), dark, "Hood")
	HackKit.cylinder(_housing, 0.075, 0.1, Vector3(0, 0, -0.42), dark, "LensRing", Vector3.FORWARD)
	_lens = HackKit.cylinder(_housing, 0.058, 0.045, Vector3(0, 0, -0.445), HackKit.glow(HackKit.CYAN, 0.4),
			"Lens", Vector3.FORWARD)
	HackKit.label(_housing, cam_label, Vector3(0.19, 0.02, -0.3), PI * 0.5, 26, HackKit.BONE)
	HackKit.label(_housing, "CCTV", Vector3(-0.19, 0.02, -0.3), -PI * 0.5, 32, HackKit.STEEL)
	_lamp = HackKit.box(_housing, Vector3(0.06, 0.03, 0.03), Vector3(0.14, -0.1, -0.4),
			HackKit.glow(HackKit.SIGNAL_RED, 3.0), "StatusLamp")

	feed_camera = Camera3D.new()
	feed_camera.name = "FeedCamera"
	feed_camera.fov = feed_fov
	feed_camera.near = 0.05
	feed_camera.far = 220.0
	feed_camera.position = Vector3(0, 0, -0.46)
	# The feed mirrors this camera's transform into its own viewport every frame; physics
	# interpolation would make that read a stale interpolated transform and warn.
	feed_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_housing.add_child(feed_camera)
	_bodies = [_housing]


func _process(delta: float) -> void:
	_t += delta
	if sweeping and not owned:
		_yaw = sin(_t / sweep_period * TAU) * deg_to_rad(sweep_arc_deg)
		_housing.rotation.y = _yaw


## The deck's receiver contract.
func hack_compromise(_node: Node) -> void:
	owned = true
	_lens.material_override = HackKit.glow(HackKit.ACID, 2.2)
	if feed_camera:
		feed_camera.current = false
	feed_available.emit(self)


func hack_restore(_node: Node) -> void:
	owned = false
	_lens.material_override = HackKit.glow(HackKit.CYAN, 0.4)


func _on_compromised(_node: Node) -> void:
	pass


func _on_restored(_node: Node) -> void:
	pass


## Pan the feed camera: degrees, clamped to the housing's real travel.
func pan(yaw_deg: float, pitch_deg: float) -> void:
	if feed_camera == null:
		return
	_housing.rotation.y = clampf(_housing.rotation.y + deg_to_rad(yaw_deg), deg_to_rad(-110.0), deg_to_rad(110.0))
	feed_camera.rotation.x = clampf(feed_camera.rotation.x + deg_to_rad(pitch_deg),
			deg_to_rad(-70.0), deg_to_rad(35.0))


func zoom(steps: float) -> void:
	if feed_camera:
		feed_camera.fov = clampf(feed_camera.fov - steps, 18.0, 90.0)


func is_feed_ready() -> bool:
	return owned and hack_node != null and hack_node.state == HackTypes.NodeState.COMPROMISED
