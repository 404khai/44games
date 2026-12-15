## Mission chain for the vertical slice: owns the objectives, the clearance tokens and the gates,
## and exposes hooks the gameplay threads drive later (`complete`, `grant_clearance`, `open_gate`).
## It also advances itself on proximity, so the slice plays end to end with no mission code.
class_name SliceDirector
extends Node3D

signal objective_activated(objective: LevelObjective)
signal objective_completed(objective: LevelObjective)
signal clearance_granted(clearance: StringName)
signal gate_opened(gate_id: StringName)

@export var player_path: NodePath
@export var auto_advance := true
@export var marker_scene_path := ""
@export var show_markers := true

var objectives: Array[LevelObjective] = []
var clearances: Dictionary = {}
var gates: Dictionary = {}
var active_id: StringName = &""
var completed: Dictionary = {}
var player: Node3D

var _markers: Dictionary = {}
var _marker_host: Node3D


func setup(player_node: Node3D, chain: Array[LevelObjective]) -> void:
	player = player_node
	objectives = chain
	_marker_host = Node3D.new()
	_marker_host.name = "Markers"
	add_child(_marker_host)
	_activate_next()


func register_gate(gate: ClearanceGate) -> void:
	gates[gate.id] = gate
	gate.gate_opened.connect(func(id: StringName) -> void: gate_opened.emit(id))


func grant_clearance(token: StringName) -> void:
	clearances[token] = true
	clearance_granted.emit(token)
	_try_gates()


func _try_gates() -> void:
	for key in gates:
		var gate: ClearanceGate = gates[key]
		if not gate.opened and gate.can_open(clearances):
			gate.open()


## Called by gameplay code (or by proximity, when `auto_advance` is on).
func complete(id: StringName) -> void:
	if completed.has(id):
		return
	var objective := find_objective(id)
	if objective == null or not _prerequisites_met(objective):
		return
	completed[id] = true
	_clear_marker(id)
	if objective.clearance != &"" and objective.kind in [LevelObjective.Kind.CLEARANCE,
			LevelObjective.Kind.RETRIEVE, LevelObjective.Kind.EXTRACT]:
		grant_clearance(objective.clearance)
	objective_completed.emit(objective)
	if id == active_id:
		active_id = &""
		_activate_next()


func find_objective(id: StringName) -> LevelObjective:
	for o in objectives:
		if o.id == id:
			return o
	return null


func active_objective() -> LevelObjective:
	return find_objective(active_id)


func _prerequisites_met(o: LevelObjective) -> bool:
	for req in o.requires:
		if not completed.has(req):
			return false
	return true


func _activate_next() -> void:
	if active_id != &"":
		return
	for o in objectives:
		if completed.has(o.id):
			continue
		if _prerequisites_met(o):
			active_id = o.id
			_mark(o)
			objective_activated.emit(o)
			return


func _mark(o: LevelObjective) -> void:
	if not show_markers or _markers.has(o.id):
		return
	var marker := ObjectiveMarker.new()
	marker.title = o.title
	marker.position = o.position
	marker.colour = Color("C8FF1E") if o.kind != LevelObjective.Kind.RETRIEVE else Color("FF6A1A")
	_marker_host.add_child(marker)
	_markers[o.id] = marker


func _clear_marker(id: StringName) -> void:
	var marker: Node3D = _markers.get(id)
	if marker:
		marker.queue_free()
		_markers.erase(id)


func _physics_process(_delta: float) -> void:
	if not auto_advance or player == null or active_id == &"":
		return
	var objective := active_objective()
	if objective == null:
		return
	if player.global_position.distance_to(objective.position) <= objective.radius:
		complete(objective.id)
