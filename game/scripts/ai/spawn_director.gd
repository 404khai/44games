## Spawns an encounter from a resource: budgeted waves, a live cap, reinforcements on an officer's
## call, and hooks an encounter area (or the lab) can drive. Agents it spawns share one squad, so
## their alerts, callouts and outnumber checks are coordinated.
class_name SpawnDirector
extends Node3D

signal encounter_started
signal wave_started(index: int, count: int)
signal agent_spawned(agent: EnemyAgent)
signal encounter_cleared
signal reinforcement_called(position: Vector3)
signal mix_changed(label: String)

@export var encounter: EncounterDefinition
@export var mix := 0
@export var auto_start := false
## When true the whole table deploys at once (a room that is already manned) instead of wave-by-wave.
@export var spawn_all_at_start := false
@export var spawn_points_parent: NodePath

var squad: EnemySquad
var active: Array[EnemyAgent] = []
var started := false
var cleared := false
var spent := 0
var wave_index := 0
var reinforcement_spent := 0

var _spawn_points: Array[Marker3D] = []
var _pending_waves: Array[Dictionary] = []


func _ready() -> void:
	squad = EnemySquad.new()
	squad.name = "Squad"
	add_child(squad)
	squad.reinforcement_requested.connect(_on_reinforcement_requested)
	_collect_spawn_points()
	if auto_start:
		start_encounter()


func _collect_spawn_points() -> void:
	_spawn_points.clear()
	var parent: Node = get_node_or_null(spawn_points_parent) if not spawn_points_parent.is_empty() else self
	if parent == null:
		parent = self
	for child in parent.get_children():
		if child is Marker3D:
			_spawn_points.append(child as Marker3D)


func start_encounter() -> void:
	if started or encounter == null:
		return
	started = true
	cleared = false
	wave_index = 0
	spent = 0
	reinforcement_spent = 0
	var waves := encounter.waves_for(mix)
	_pending_waves.clear()
	for wave in waves:
		_pending_waves.append(wave)
	encounter_started.emit()
	mix_changed.emit(encounter.label_for(mix))
	_spawn_next_wave()
	if spawn_all_at_start:
		while not _pending_waves.is_empty():
			_spawn_next_wave()


func set_mix(index: int) -> void:
	mix = maxi(index, 0)
	if started:
		started = false
		start_encounter()
	else:
		mix_changed.emit(encounter.label_for(mix) if encounter else "STANDARD")


func remaining_waves() -> int:
	return _pending_waves.size()


func alive_count() -> int:
	active = active.filter(func(agent: EnemyAgent) -> bool: return is_instance_valid(agent))
	var count := 0
	for agent in active:
		if agent.is_alive():
			count += 1
	return count


func _spawn_next_wave() -> void:
	if _pending_waves.is_empty():
		return
	var wave: Dictionary = _pending_waves[0]
	var archetype: EnemyArchetype = wave.get("archetype")
	var count := int(wave.get("count", 1))
	var spawned := 0
	for i in count:
		if encounter.max_alive > 0 and alive_count() >= encounter.max_alive:
			break
		if archetype and spawn_agent(archetype):
			spawned += 1
			spent += int(wave.get("cost", 1))
	_pending_waves.remove_at(0)
	wave_index += 1
	wave_started.emit(wave_index, spawned)


## Spawn one agent at the least recently used point; returns null when there are no spawn points.
func spawn_agent(archetype: EnemyArchetype, at: Vector3 = Vector3.INF) -> EnemyAgent:
	if archetype == null:
		return null
	var position := at
	if position == Vector3.INF:
		if _spawn_points.is_empty():
			position = global_position
		else:
			position = _spawn_points[randi() % _spawn_points.size()].global_position
	var agent := EnemyAgent.new()
	agent.archetype = archetype
	agent.name = "%s_%d" % [archetype.id, get_child_count()]
	get_parent().add_child(agent)
	agent.global_position = position
	agent.post = position
	agent.squad = squad
	squad.register(agent)
	agent.died.connect(_on_agent_died)
	active.append(agent)
	agent_spawned.emit(agent)
	return agent


func notify_killed(agent: EnemyAgent) -> void:
	_on_agent_died(agent)


func _on_agent_died(agent: EnemyAgent) -> void:
	active.erase(agent)
	if not started:
		return
	if _pending_waves.is_empty() and alive_count() == 0:
		cleared = true
		encounter_cleared.emit()
	else:
		_spawn_next_wave()


func _on_reinforcement_requested(position: Vector3) -> void:
	if encounter == null or reinforcement_spent >= encounter.reinforcement_budget:
		return
	reinforcement_spent += 1
	reinforcement_called.emit(position)
	var pool := encounter.reinforcements
	if pool.is_empty():
		return
	var pick: Dictionary = pool[randi() % pool.size()]
	var archetype: EnemyArchetype = pick.get("archetype")
	if archetype:
		spawn_agent(archetype, _nearest_spawn(position))


func _nearest_spawn(from: Vector3) -> Vector3:
	var best := global_position
	var best_distance := INF
	for point in _spawn_points:
		var distance := point.global_position.distance_to(from)
		if distance < best_distance:
			best_distance = distance
			best = point.global_position
	return best
