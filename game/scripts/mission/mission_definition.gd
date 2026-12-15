## The mission contract: a directed graph of objectives with one final objective.
## Levels reference it; MissionState runs it.
class_name MissionDefinition
extends Resource

@export var id: StringName = &""
## Display codename, e.g. "DROP 01".
@export var codename := ""
## Mission name in display caps, e.g. "SALT VAULT".
@export var title := ""
@export_multiline var briefing := ""
@export var objectives: Array[ObjectiveDefinition] = []
## Objective whose completion ends the mission.
@export var final_objective: StringName = &""
## Clearance level -> reader label, e.g. {2: "T2 // SEC-02"}.
@export var clearance_labels: Dictionary = {}


func objective(objective_id: StringName) -> ObjectiveDefinition:
	for candidate in objectives:
		if candidate.id == objective_id:
			return candidate
	return null


func index_of(objective_id: StringName) -> int:
	for i in objectives.size():
		if objectives[i].id == objective_id:
			return i
	return -1


func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for one in objectives:
		out.append(one.id)
	return out


func clearance_label(level: int) -> String:
	return str(clearance_labels.get(level, "T%d CLEARANCE" % level))


func required_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for one in objectives:
		if not one.optional:
			out.append(one.id)
	return out


## Returns one line per structural problem; empty means the graph is sound.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	var seen: Dictionary = {}
	for one in objectives:
		if one.id == &"":
			problems.append("objective with an empty id")
			continue
		if seen.has(one.id):
			problems.append("duplicate objective id: %s" % one.id)
		seen[one.id] = true
	for one in objectives:
		for dep in one.depends_on:
			if not seen.has(dep):
				problems.append("%s depends on unknown objective %s" % [one.id, dep])
	if not seen.has(final_objective):
		problems.append("final_objective %s is not in the graph" % final_objective)
	problems.append_array(_cycles(seen))
	return problems


func _cycles(seen: Dictionary) -> PackedStringArray:
	var problems: PackedStringArray = []
	var visiting: Dictionary = {}
	var done: Dictionary = {}
	for one in objectives:
		_visit(one.id, seen, visiting, done, problems)
	return problems


func _visit(objective_id: StringName, seen: Dictionary, visiting: Dictionary, done: Dictionary,
		problems: PackedStringArray) -> void:
	if done.has(objective_id) or not seen.has(objective_id):
		return
	if visiting.has(objective_id):
		problems.append("dependency cycle through %s" % objective_id)
		return
	visiting[objective_id] = true
	var node := objective(objective_id)
	if node:
		for dep in node.depends_on:
			_visit(dep, seen, visiting, done, problems)
	visiting.erase(objective_id)
	done[objective_id] = true
