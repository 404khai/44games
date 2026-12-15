## A world pickup: medkit canister, ID chip, data shard. The director decides whether it fits on
## the belt; the item only hides itself when the hand-off lands.
class_name PickupItem
extends Interactable

signal collected(pickup: PickupItem)

enum Kind { MEDKIT, CHIP, SHARD, GENERIC, MAGAZINE }

@export var kind: Kind = Kind.MEDKIT
@export var item_id: StringName = &""
@export var shard_id: StringName = &""
## Rounds a magazine carries; `count` is the generic item count.
@export var ammo_type: StringName = &"heavy"
@export var count := 1
## Objective this pickup reports when collected.
@export var objective_id: StringName = &""
@export var caption := "MED"
@export var glint_color := Color("#c8ff1e")
@export var spin_speed := 1.1
@export var bob_height := 0.05

var _model: Node3D
var _glint: Label3D
var _base_y := 0.0
var _phase := 0.0


func _ready() -> void:
	super()
	_model = get_node_or_null(^"Model") as Node3D
	if _model:
		_base_y = _model.position.y
	_body_shape()
	_build_glint()
	add_to_group(&"pickup")
	var director := MissionDirector.find(self)
	if director:
		director.register_pickup(self)


func can_interact(by: Node3D) -> bool:
	if not super(by):
		return false
	var director := MissionDirector.find(self)
	if director == null:
		return true
	if kind == Kind.MEDKIT and director.belt.medkits >= director.belt.medkit_cap:
		return false
	if kind == Kind.MAGAZINE and not director.can_take_ammo(ammo_type):
		return false
	return true


func interaction_text(_by: Node3D) -> String:
	match kind:
		Kind.MEDKIT:
			return "TAKE // MED KIT  -  BELT %s" % caption
		Kind.CHIP:
			return "RETRIEVE // %s" % caption
		Kind.SHARD:
			return "READ // %s" % caption
		Kind.MAGAZINE:
			return "TAKE // %s  -  %d RDS" % [caption, count]
		_:
			return prompt


func interact(by: Node3D) -> bool:
	# A face that was focused before the last press can still be on screen for a frame; the item
	# checks itself too, so one kit can never pay out twice.
	if not can_interact(by):
		return false
	var director := MissionDirector.find(self)
	if director == null:
		return false
	if not director.collect(self):
		return false
	set_available(false)
	visible = false
	collected.emit(self)
	return super(by)


## Puts the pickup back in the world (checkpoint restore, retry path).
func restore() -> void:
	set_available(true)
	visible = true


func _process(delta: float) -> void:
	if _model == null or not visible:
		return
	_phase += delta
	_model.rotation.y += spin_speed * delta
	_model.position.y = _base_y + sin(_phase * 2.0) * bob_height
	if _glint:
		_glint.rotation.y = -_model.rotation.y


func _body_shape() -> void:
	if get_child_count() > 0 and get_node_or_null(^"Shape") != null:
		return
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var sphere := SphereShape3D.new()
	sphere.radius = 0.36
	shape.shape = sphere
	shape.position = Vector3(0.0, 0.12, 0.0)
	add_child(shape)


func _build_glint() -> void:
	_glint = Label3D.new()
	_glint.name = "Glint"
	_glint.text = "+"
	_glint.font_size = 96
	_glint.pixel_size = 0.0022
	_glint.modulate = glint_color
	_glint.outline_size = 10
	_glint.outline_modulate = Color("#0a0b0d")
	_glint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_glint.no_depth_test = false
	_glint.position = Vector3(0.0, 0.62, 0.0)
	add_child(_glint)
	_glint.visible = false
	set_process(true)
	var timer := Timer.new()
	timer.wait_time = 1.6
	timer.autostart = true
	timer.timeout.connect(func() -> void: _glint.visible = not _glint.visible)
	add_child(timer)
