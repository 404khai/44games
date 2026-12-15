## Pure objective graph runtime: no nodes, no input. MissionDirector drives it; tests poke it
## directly. Objectives are LOCKED until their dependencies complete, then ACTIVE, then COMPLETE
## or FAILED. A FAILED objective keeps its dependency on the graph intact so it can be retried.
class_name MissionState
extends RefCounted

signal objective_state_changed(id: StringName, state: int, previous: int)
signal objective_progress_changed(id: StringName, count: int, required: int)
signal objective_failed(id: StringName, reason: String)
signal mission_completed

enum State { LOCKED, ACTIVE, COMPLETE, FAILED }

var definition: MissionDefinition
var finished := false
var states: Dictionary = {}
var counts: Dictionary = {}
var fail_reasons: Dictionary = {}


func setup(source: MissionDefinition) -> void:
	definition = source
	states.clear()
	counts.clear()
	fail_reasons.clear()
	finished = false
	if definition == null:
		return
	for one in definition.objectives:
		states[one.id] = State.LOCKED
		counts[one.id] = 0
	_refresh()


func state_of(objective_id: StringName) -> int:
	return states.get(objective_id, State.LOCKED)


func is_active(objective_id: StringName) -> bool:
	return state_of(objective_id) == State.ACTIVE


func is_complete(objective_id: StringName) -> bool:
	return state_of(objective_id) == State.COMPLETE


func is_failed(objective_id: StringName) -> bool:
	return state_of(objective_id) == State.FAILED


func count_of(objective_id: StringName) -> int:
	return counts.get(objective_id, 0)


func fail_reason(objective_id: StringName) -> String:
	return str(fail_reasons.get(objective_id, ""))


func active_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	if definition == null:
		return out
	for one in definition.objectives:
		if state_of(one.id) == State.ACTIVE:
			out.append(one.id)
	return out


## The objective the runner should be looking at: the first active required one in log order.
func focus_objective() -> ObjectiveDefinition:
	if definition == null:
		return null
	for one in definition.objectives:
		if not one.optional and state_of(one.id) == State.ACTIVE:
			return one
	for one in definition.objectives:
		if not one.optional and state_of(one.id) == State.FAILED:
			return one
	return null


func can_complete(objective_id: StringName, context: Dictionary = {}) -> bool:
	var one := definition.objective(objective_id) if definition else null
	if one == null:
		return false
	var held: Array = context.get("items", [])
	for needed in one.required_items:
		if not held.has(needed):
			return false
	return true


## Completes an active objective if its conditions hold. Returns true when it landed.
func report(objective_id: StringName, context: Dictionary = {}) -> bool:
	if state_of(objective_id) != State.ACTIVE:
		return false
	if not can_complete(objective_id, context):
		return false
	var one := definition.objective(objective_id)
	if one.required_count > 1 and count_of(objective_id) + 1 < one.required_count:
		return progress(objective_id, 1, context)
	var count: int = maxi(one.required_count, 1)
	counts[objective_id] = count
	_set_state(objective_id, State.COMPLETE)
	if objective_id == definition.final_objective:
		finished = true
		mission_completed.emit()
	return true


## Adds progress to a counted objective; completes it on reaching required_count.
func progress(objective_id: StringName, amount := 1, context: Dictionary = {}) -> bool:
	if state_of(objective_id) != State.ACTIVE:
		return false
	if not can_complete(objective_id, context):
		return false
	var one := definition.objective(objective_id)
	var goal: int = maxi(one.required_count, 1)
	var next: int = mini(count_of(objective_id) + amount, goal)
	if next == count_of(objective_id):
		return false
	counts[objective_id] = next
	objective_progress_changed.emit(objective_id, next, goal)
	if next >= goal:
		_set_state(objective_id, State.COMPLETE)
		if objective_id == definition.final_objective:
			finished = true
			mission_completed.emit()
	return true


func fail(objective_id: StringName, reason := "") -> bool:
	var current := state_of(objective_id)
	if current == State.COMPLETE or current == State.FAILED:
		return false
	fail_reasons[objective_id] = reason
	_set_state(objective_id, State.FAILED)
	objective_failed.emit(objective_id, reason)
	return true


## Puts a failed objective back in play so the runner can go back for what they missed.
func retry(objective_id: StringName) -> bool:
	if state_of(objective_id) != State.FAILED:
		return false
	fail_reasons.erase(objective_id)
	_set_state(objective_id, State.ACTIVE)
	return true


## Debug/test hook: move one objective to a state without conditions, keeping the graph emitting.
func force(objective_id: StringName, next: int) -> void:
	if definition == null or definition.objective(objective_id) == null:
		return
	_set_state(objective_id, next)


func completed_required() -> int:
	if definition == null:
		return 0
	var done := 0
	for one in definition.objectives:
		if not one.optional and state_of(one.id) == State.COMPLETE:
			done += 1
	return done


func total_required() -> int:
	return definition.required_ids().size() if definition else 0


func to_dict() -> Dictionary:
	var state_out: Dictionary = {}
	var count_out: Dictionary = {}
	var reason_out: Dictionary = {}
	for key in states:
		state_out[String(key)] = int(states[key])
		count_out[String(key)] = int(counts.get(key, 0))
		if fail_reasons.has(key):
			reason_out[String(key)] = str(fail_reasons[key])
	return {
		"mission": String(definition.id) if definition else "",
		"states": state_out,
		"counts": count_out,
		"reasons": reason_out,
		"finished": finished,
	}


func from_dict(data: Dictionary) -> bool:
	if definition == null or data.is_empty():
		return false
	if str(data.get("mission", "")) != String(definition.id):
		return false
	var state_in: Dictionary = data.get("states", {})
	var count_in: Dictionary = data.get("counts", {})
	var reason_in: Dictionary = data.get("reasons", {})
	for one in definition.objectives:
		var key := String(one.id)
		states[one.id] = int(state_in.get(key, State.LOCKED))
		counts[one.id] = int(count_in.get(key, 0))
		if reason_in.has(key):
			fail_reasons[one.id] = str(reason_in[key])
	finished = bool(data.get("finished", false))
	return true


func _set_state(objective_id: StringName, next: int) -> void:
	var previous: int = state_of(objective_id)
	if previous == next:
		return
	states[objective_id] = next
	objective_state_changed.emit(objective_id, next, previous)
	if next == State.COMPLETE:
		_refresh()


func _refresh() -> void:
	if definition == null:
		return
	for one in definition.objectives:
		if state_of(one.id) != State.LOCKED:
			continue
		var ready := true
		for dep in one.depends_on:
			if not is_complete(dep):
				ready = false
				break
		if ready:
			_set_state(one.id, State.ACTIVE)
