## What the runner carries on the belt and in the rig: medkit canisters, data shards, the ID chip
## and the clearance level the chip buys. Save-safe through to_dict/from_dict.
class_name BeltInventory
extends RefCounted

signal changed
signal medkits_changed(count: int, capacity: int)
signal shards_changed(collected: int, total_ids: Array[StringName])

const MEDKIT_CAP := 3
const ITEM_CHIP := &"chip"
const ITEM_BOMB := &"bomb"

var medkits := 0
var medkit_cap := MEDKIT_CAP
var shards: Array[StringName] = []
var clearance_level := 0
var items: Dictionary = {}
## Shard ids the mission knows about, so the HUD can show "03/08" across the whole drop.
var shard_catalog: Array[StringName] = []


func add_medkit(count := 1) -> int:
	var before := medkits
	medkits = mini(medkits + count, medkit_cap)
	if medkits != before:
		changed.emit()
		medkits_changed.emit(medkits, medkit_cap)
	return medkits - before


func take_medkit() -> bool:
	if medkits <= 0:
		return false
	medkits -= 1
	changed.emit()
	medkits_changed.emit(medkits, medkit_cap)
	return true


func add_shard(shard_id: StringName) -> bool:
	if shards.has(shard_id):
		return false
	shards.append(shard_id)
	changed.emit()
	shards_changed.emit(shards.size(), shard_catalog)
	return true


func has_shard(shard_id: StringName) -> bool:
	return shards.has(shard_id)


func add_item(item_id: StringName, count := 1) -> void:
	items[item_id] = int(items.get(item_id, 0)) + count
	changed.emit()


func remove_item(item_id: StringName, count := 1) -> bool:
	var held := int(items.get(item_id, 0))
	if held < count:
		return false
	if held == count:
		items.erase(item_id)
	else:
		items[item_id] = held - count
	changed.emit()
	return true


func has_item(item_id: StringName) -> bool:
	return int(items.get(item_id, 0)) > 0


func item_count(item_id: StringName) -> int:
	return int(items.get(item_id, 0))


func raise_clearance(level: int) -> bool:
	if level <= clearance_level:
		return false
	clearance_level = level
	changed.emit()
	return true


func has_clearance(level: int) -> bool:
	return clearance_level >= level


func item_ids() -> Array:
	var out: Array = []
	for key in items:
		if int(items[key]) > 0:
			out.append(key)
	return out


func to_dict() -> Dictionary:
	var shard_out: Array = []
	for shard in shards:
		shard_out.append(String(shard))
	var item_out: Dictionary = {}
	for key in items:
		item_out[String(key)] = int(items[key])
	return {
		"medkits": medkits,
		"medkit_cap": medkit_cap,
		"shards": shard_out,
		"clearance": clearance_level,
		"items": item_out,
	}


func from_dict(data: Dictionary) -> void:
	medkits = clampi(int(data.get("medkits", 0)), 0, medkit_cap)
	shards.clear()
	for shard in data.get("shards", []):
		shards.append(StringName(shard))
	clearance_level = int(data.get("clearance", 0))
	items.clear()
	var item_in: Dictionary = data.get("items", {})
	for key in item_in:
		items[StringName(key)] = int(item_in[key])
	changed.emit()
	medkits_changed.emit(medkits, medkit_cap)
	shards_changed.emit(shards.size(), shard_catalog)
