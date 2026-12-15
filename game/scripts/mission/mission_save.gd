## Two saves: the checkpoint (objective state, belt, cleared encounters, respawn transform) and the
## long-lived progress file (data shards, completed missions) that survives a new drop.
class_name MissionSave
extends RefCounted

const CHECKPOINT_PATH := "user://mission_checkpoint.json"
const PROGRESS_PATH := "user://drop_progress.json"
const VERSION := 2


static func write_checkpoint(data: Dictionary) -> bool:
	return _write(CHECKPOINT_PATH, data)


static func read_checkpoint(mission_id: StringName) -> Dictionary:
	var data := _read(CHECKPOINT_PATH)
	if data.is_empty():
		return {}
	if str(data.get("mission", "")) != String(mission_id):
		return {}
	return data


static func has_checkpoint(mission_id: StringName) -> bool:
	return not read_checkpoint(mission_id).is_empty()


static func clear_checkpoint() -> void:
	if FileAccess.file_exists(CHECKPOINT_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CHECKPOINT_PATH))


static func write_progress(data: Dictionary) -> bool:
	var merged := read_progress()
	for key in data:
		merged[key] = data[key]
	merged["version"] = VERSION
	return _write(PROGRESS_PATH, merged)


static func read_progress() -> Dictionary:
	return _read(PROGRESS_PATH)


static func shard_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for shard in read_progress().get("shards", []):
		out.append(StringName(shard))
	return out


static func record_shard(shard_id: StringName) -> void:
	var known := shard_ids()
	if known.has(shard_id):
		return
	var serialized: Array = []
	for one in known:
		serialized.append(String(one))
	serialized.append(String(shard_id))
	write_progress({"shards": serialized})


static func record_completion(mission_id: StringName, stats: Dictionary) -> void:
	var progress_data := read_progress()
	var runs: Dictionary = progress_data.get("completed", {})
	runs[String(mission_id)] = int(runs.get(String(mission_id), 0)) + 1
	write_progress({"completed": runs, "last_stats": stats})


static func clear_progress() -> void:
	if FileAccess.file_exists(PROGRESS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS_PATH))


static func _write(path: String, data: Dictionary) -> bool:
	data["version"] = VERSION
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("mission save: cannot write %s" % path)
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return {}
