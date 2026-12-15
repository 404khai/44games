## The works' service lift: one car on a three-stop shaft, from the yard down to the core deck and
## the service deck. It is the readable way down — its headframe is the compound's landmark — and
## the fast way back up when a runner is carrying a charge.
##
## Stops are set in metres below the yard (L0 = 0). A landing calls the car by standing in its
## call volume, the car parks at the lowest call when idle, and the car is an AnimatableBody3D so a
## runner standing in it rides with it.
class_name ServiceLift
extends Node3D

signal arrived(stop: int)

const CAGE := "lift_cage"

## Stop heights in local metres, ascending. Index 0 is the deepest.
@export var stops: Array[float] = [-32.0, -24.0, 0.0]
@export var speed := 4.5
@export var call_radius := 3.0

var car: AnimatableBody3D
var target_stop := 0
var travel_seconds := 0.0

var _target_y := 0.0
var _settled := true


func _ready() -> void:
	_build_car()
	_build_calls()
	target_stop = 0
	_target_y = stops[0] + 0.1
	car.position.y = _target_y


func _build_car() -> void:
	car = AnimatableBody3D.new()
	car.name = "Car"
	car.collision_layer = 1
	car.collision_mask = 0
	var mesh: Mesh = FacilityKit.meshes().get(CAGE)
	if mesh != null:
		var visual := MeshInstance3D.new()
		visual.name = "Cage"
		visual.mesh = mesh
		car.add_child(visual)
	# The cage's own collider table: floor, roof and a post. A single box around the whole car
	# turns the lift into a 3 m wall a runner cannot board.
	for entry in FacilityKit.COLLIDERS.get(CAGE, []):
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = entry[0]
		shape.shape = box
		shape.position = entry[1]
		car.add_child(shape)
	add_child(car)
	car.position = Vector3.ZERO


func _build_calls() -> void:
	for i in stops.size():
		var area := Area3D.new()
		area.name = "Call_%d" % i
		area.collision_layer = 0
		area.collision_mask = 1
		area.monitoring = true
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(call_radius * 2.0, 2.6, call_radius * 2.0)
		shape.shape = box
		area.add_child(shape)
		area.position = Vector3(0.0, stops[i] + 1.3, 0.0)
		area.body_entered.connect(_on_call.bind(i))
		add_child(area)


func _on_call(body: Node3D, stop: int) -> void:
	if body == null or not body.is_in_group(&"player"):
		return
	call_stop(stop)


## Sends the car to a stop. Returns true when the car has to move.
func call_stop(stop: int) -> bool:
	var index := clampi(stop, 0, stops.size() - 1)
	target_stop = index
	if absf(stops[index] + 0.1 - car.position.y) < 0.02:
		return false
	_target_y = stops[index] + 0.1
	_settled = false
	travel_seconds = 0.0
	return true


## The car's height now, in local metres.
func car_height() -> float:
	return car.position.y


func is_settled() -> bool:
	return _settled


func _physics_process(delta: float) -> void:
	if _settled:
		return
	var y := car.position.y
	var next := move_toward(y, _target_y, speed * delta)
	car.position.y = next
	travel_seconds += delta
	if absf(next - _target_y) < 0.005:
		car.position.y = _target_y
		_settled = true
		arrived.emit(target_stop)
	# A rider leaves the floor as the car accelerates; the car's own floor carries the body, so
	# nothing else has to be moved here.
