## A security door: frame, two sliding leaves, a card reader and a hazard beacon. The deck (or a
## sector power cut) releases the maglock; the leaves slide into their pockets and the reader turns
## from red to acid, so the consequence is visible from across the room.
##
## `heavy` turns it into a blast door: thicker leaves, slower travel, hazard stripes, a strobe.
class_name SecurityDoor
extends Node3D

signal opened
signal closed

@export var sector: StringName = &"A"
@export var door_label := "DR-01"
@export var heavy := false
@export var open_seconds := 0.7
@export var auto_close_seconds := 0.0
@export var width := 2.56
@export var height := 2.94
## Opens by itself when the sector loses power (maglock failsafe).
@export var failsafe_on_power_loss := true

var hack_node: HackableNode
var locked := true
var is_open := false

var _left: Node3D
var _right: Node3D
var _left_body: StaticBody3D
var _right_body: StaticBody3D
var _reader: MeshInstance3D
var _beacon: MeshInstance3D
var _strobe := 0.0
var _tween: Tween


func _ready() -> void:
	add_to_group(&"security_doors")
	_build()
	hack_node = HackableNode.new()
	hack_node.name = "HackNode"
	hack_node.kind = HackTypes.Kind.BLAST_DOOR if heavy else HackTypes.Kind.DOOR
	hack_node.sector = sector
	hack_node.label = door_label
	hack_node.anchor_offset = Vector3(width * 0.5 - 0.2, 1.4, -0.42)
	hack_node.receiver_path = ^".."
	hack_node.power_required = false
	add_child(hack_node)
	var bus := Hacknet.ensure()
	bus.sector_power_changed.connect(_on_sector_power)
	_set_reader(false)
	if not Hacknet.sector_powered(sector) and failsafe_on_power_loss:
		open()


func _build() -> void:
	var leaf_paint := HackKit.paint(HackKit.GUNMETAL if heavy else HackKit.HULL_WHITE, 0.42)
	var trim := HackKit.paint(HackKit.GRAPHITE, 0.5)
	var thickness := 0.22 if heavy else 0.1
	var half := width * 0.5
	var leaf_w := half - 0.02

	# Frame: two jambs and a head, flush with the wall opening.
	HackKit.box(self, Vector3(0.16, height, 0.34), Vector3(-half - 0.08, height * 0.5, 0), trim, "JambL")
	HackKit.box(self, Vector3(0.16, height, 0.34), Vector3(half + 0.08, height * 0.5, 0), trim, "JambR")
	HackKit.box(self, Vector3(width + 0.32, 0.2, 0.34), Vector3(0, height + 0.08, 0), trim, "Head")
	if heavy:
		for side in [-1.0, 1.0]:
			var x: float = side * (half - 0.1)
			HackKit.box(self, Vector3(0.3, height, 0.36), Vector3(x, height * 0.5, 0), trim, "HazardPost")
			HackKit.label(self, "// BLAST", Vector3(x, height * 0.62, -0.2), 0.0, 44, HackKit.HAZARD_YELLOW)

	_left = Node3D.new()
	_left.name = "LeafL"
	_right = Node3D.new()
	_right.name = "LeafR"
	add_child(_left)
	add_child(_right)
	HackKit.box(_left, Vector3(leaf_w, height - 0.06, thickness), Vector3(-leaf_w * 0.5, (height - 0.06) * 0.5, 0), leaf_paint, "Panel")
	HackKit.box(_right, Vector3(leaf_w, height - 0.06, thickness), Vector3(leaf_w * 0.5, (height - 0.06) * 0.5, 0), leaf_paint, "Panel")
	# A hazard band across both leaves, per style guide §5.
	var band := HackKit.paint(HackKit.HAZARD_YELLOW, 0.5)
	HackKit.box(_left, Vector3(leaf_w, 0.18, thickness + 0.01), Vector3(-leaf_w * 0.5, height * 0.72, 0), band, "Band")
	HackKit.box(_right, Vector3(leaf_w, 0.18, thickness + 0.01), Vector3(leaf_w * 0.5, height * 0.72, 0), band, "Band")
	HackKit.label(_left, door_label, Vector3(-leaf_w * 0.5, height * 0.5, -thickness * 0.6), 0.0, 54, HackKit.BONE)
	HackKit.label(_right, "SECTOR " + String(sector), Vector3(leaf_w * 0.5, height * 0.42, -thickness * 0.6), 0.0, 30, HackKit.BONE)

	_left_body = _leaf_body(_left, leaf_w, thickness)
	_right_body = _leaf_body(_right, leaf_w, thickness)

	# Reader on the jamb and a status lamp over the head.
	HackKit.box(self, Vector3(0.14, 0.24, 0.08), Vector3(half + 0.02, 1.35, -0.19), trim, "ReaderBody")
	_reader = HackKit.box(self, Vector3(0.08, 0.04, 0.02), Vector3(half + 0.02, 1.42, -0.24),
			HackKit.glow(HackKit.SIGNAL_RED, 3.0), "ReaderLamp")
	_beacon = HackKit.box(self, Vector3(0.3, 0.06, 0.06), Vector3(0, height + 0.16, -0.2),
			HackKit.glow(HackKit.SAFETY_ORANGE, 2.5), "StatusLamp")


func _leaf_body(host: Node3D, leaf_w: float, thickness: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "LeafBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(leaf_w, height, thickness)
	shape.shape = box
	shape.position = Vector3(0, height * 0.5, 0)
	body.add_child(shape)
	host.add_child(body)
	return body


func _set_reader(granted: bool) -> void:
	if _reader == null:
		return
	var colour := HackKit.ACID if granted else HackKit.SIGNAL_RED
	_reader.material_override = HackKit.glow(colour, 3.4)


# --- the contract level threads and the deck both use -------------------------------------------

func set_locked(value: bool) -> void:
	locked = value
	_set_reader(not value)
	if not value:
		open()


func unlock() -> void:
	set_locked(false)


func lock() -> void:
	set_locked(true)


func open(instant := false) -> void:
	if is_open:
		return
	is_open = true
	locked = false
	_set_reader(true)
	for body in [_left_body, _right_body]:
		if body:
			body.collision_layer = 0
	var travel := width * 0.5 + 0.05
	_slide(_left, Vector3(-travel, 0, 0), instant)
	_slide(_right, Vector3(travel, 0, 0), instant)
	opened.emit()
	if auto_close_seconds > 0.0:
		get_tree().create_timer(auto_close_seconds).timeout.connect(close)


func close(instant := false) -> void:
	if not is_open:
		return
	is_open = false
	for body in [_left_body, _right_body]:
		if body:
			body.collision_layer = 1
	_slide(_left, Vector3.ZERO, instant)
	_slide(_right, Vector3.ZERO, instant)
	closed.emit()


func _slide(leaf: Node3D, to: Vector3, instant: bool) -> void:
	if leaf == null:
		return
	if instant:
		leaf.position = to
		return
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	var seconds := open_seconds * (1.8 if heavy else 1.0)
	_tween.tween_property(leaf, "position", to, seconds).set_trans(Tween.TRANS_CUBIC)


func hack_compromise(_node: Node) -> void:
	unlock()


func hack_restore(_node: Node) -> void:
	lock()
	close()


func _on_sector_power(powered_sector: StringName, powered: bool) -> void:
	if powered_sector != sector:
		return
	if not powered:
		_set_reader(false)
		if failsafe_on_power_loss:
			open()
	elif locked:
		_set_reader(false)


func _process(delta: float) -> void:
	if _beacon == null:
		return
	if heavy and not locked:
		_strobe = fmod(_strobe + delta * 3.0, 1.0)
		var on := _strobe < 0.5
		_beacon.material_override = HackKit.glow(HackKit.SAFETY_ORANGE if on else HackKit.GRAPHITE, 3.0 if on else 0.2)
