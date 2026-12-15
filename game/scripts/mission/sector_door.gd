## A sector airlock with a clearance reader. The reader checks the belt's clearance; the door
## leaves only part when it reads enough, and the denial is loud and readable so a runner who
## missed the chip knows to go back for it.
class_name SectorDoor
extends Node3D

signal opened
signal denied(required_level: int)

@export var required_clearance := 2
@export var clearance_label := "T2 // SEC-02"
@export var room_code := "SEC-02"
## Slide distance per leaf.
@export var slide := 1.45
@export var open_time := 0.55
## Unlocks on approach once the belt holds the clearance; the reader stays pressable either way.
@export var auto_open := true
@export var objective_id: StringName = &"sector_clearance"

var is_open := false
var denied_count := 0

@onready var _left: Node3D = get_node_or_null(^"LeftLeaf")
@onready var _right: Node3D = get_node_or_null(^"RightLeaf")
@onready var _reader: Interactable = get_node_or_null(^"Reader")
@onready var _lamp: MeshInstance3D = get_node_or_null(^"Reader/Lamp")
@onready var _label: Label3D = get_node_or_null(^"Reader/Label")

var _base_left := Vector3.ZERO
var _base_right := Vector3.ZERO


func _ready() -> void:
	if _left:
		_base_left = _left.position
	if _right:
		_base_right = _right.position
	if _reader:
		_reader.interacted.connect(_on_reader_pressed)
		_reader.prompt = "READ // %s" % clearance_label


func _physics_process(_delta: float) -> void:
	if not auto_open or is_open:
		return
	var director := MissionDirector.find(self)
	if director == null or director.player == null:
		return
	if global_position.distance_to(director.player.global_position) < 2.6:
		if director.belt.has_clearance(required_clearance):
			open()


## True when the lane is walkable for this runner right now.
func try_unlock() -> bool:
	var director := MissionDirector.find(self)
	if director == null:
		return false
	if director.belt.has_clearance(required_clearance):
		var reported := director.report(objective_id)
		open()
		if reported:
			director.post_message("CLEARANCE ACCEPTED // %s" % room_code, &"accepted")
		return true
	denied_count += 1
	denied.emit(required_clearance)
	director.post_message("DENIED // %s REQUIRED" % clearance_label, &"denied")
	director.note_clearance_retry(required_clearance)
	_deny_flash()
	return false


func open() -> void:
	if is_open:
		return
	is_open = true
	var tween := create_tween().set_parallel(true)
	if _left:
		tween.tween_property(_left, ^"position", _base_left + Vector3(-slide, 0.0, 0.0), open_time)
	if _right:
		tween.tween_property(_right, ^"position", _base_right + Vector3(slide, 0.0, 0.0), open_time)
	for leaf in [_left, _right]:
		var body := leaf as CollisionObject3D
		if body:
			body.collision_layer = 0
	_set_lamp(Color("#c8ff1e"))
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	var tween := create_tween().set_parallel(true)
	if _left:
		tween.tween_property(_left, ^"position", _base_left, open_time)
	if _right:
		tween.tween_property(_right, ^"position", _base_right, open_time)
	for leaf in [_left, _right]:
		var body := leaf as CollisionObject3D
		if body:
			body.collision_layer = 1
	_set_lamp(Color("#ff2a3d"))


func _on_reader_pressed(_by: Node3D) -> void:
	try_unlock()


func _deny_flash() -> void:
	_set_lamp(Color("#ff2a3d"))
	if _label:
		_label.text = "%s\nDENIED" % clearance_label
	var tween := create_tween()
	tween.tween_interval(0.9)
	tween.tween_callback(func() -> void:
		if _label:
			_label.text = "%s\nHOLD CHIP" % clearance_label)


func _set_lamp(color: Color) -> void:
	if _lamp == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.6
	_lamp.material_override = material
