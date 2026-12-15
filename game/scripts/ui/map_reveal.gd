## What the runner has actually seen of the works. The map's fog is this dictionary: an area is
## drawn once it has been visited, and an amenity once the runner has come within reach of it.
##
## It is static because three different owners read it — the HUD map draws it, the mission writes it
## into a checkpoint, and a restart reads it back — and none of them owns the other two. Reset per
## mission entry (`reset()`), never per frame.
class_name MapReveal
extends RefCounted

## How close the runner has to come to a pickup before the map marks it as found.
const AMENITY_RANGE := 5.0
## How much of an area's neighbourhood one visit uncovers: the room he is in and the one he can see.
const REVEAL_RADIUS := 6.0

static var visited: Dictionary = {}
static var found: Dictionary = {}


static func reset() -> void:
	visited.clear()
	found.clear()


static func is_visited(area_id: StringName) -> bool:
	return visited.has(String(area_id))


static func amenity_found(amenity_id: StringName) -> bool:
	return found.has(String(amenity_id))


## Marks every area of `deck_id` within `radius` of a plan-space point. Returns the ids that were
## new this call, so a caller can post "SECTOR B // MAPPED" the moment it matters.
static func visit(plan_point: Vector2, deck_id: StringName, radius := REVEAL_RADIUS) -> Array:
	var fresh: Array = []
	for area in FacilityPlan.areas(deck_id):
		if area.get("shell", false):
			continue
		var cells: Rect2i = area.cells
		var rect := Rect2(Vector2(cells.position) * FacilityPlan.M, Vector2(cells.size) * FacilityPlan.M)
		var nearest := Vector2(clampf(plan_point.x, rect.position.x, rect.end.x),
				clampf(plan_point.y, rect.position.y, rect.end.y))
		if nearest.distance_to(plan_point) > radius:
			continue
		var id := String(area.id)
		if visited.has(id):
			continue
		visited[id] = true
		fresh.append(area.id)
	return fresh


## Marks an amenity found. Only pickups the runner has been near are recorded, so the map never
## hands out the level's whole loot table.
static func find_amenity(amenity_id: StringName) -> bool:
	var key := String(amenity_id)
	if found.has(key):
		return false
	found[key] = true
	return true


static func count_visited(deck_id := &"") -> int:
	if deck_id == &"":
		return visited.size()
	var total := 0
	for area in FacilityPlan.areas(deck_id):
		if area.get("shell", false):
			continue
		if visited.has(String(area.id)):
			total += 1
	return total


static func count_areas(deck_id := &"") -> int:
	if deck_id == &"":
		var total := 0
		for area in FacilityPlan.AREAS:
			if not area.get("shell", false):
				total += 1
		return total
	var total := 0
	for area in FacilityPlan.areas(deck_id):
		if not area.get("shell", false):
			total += 1
	return total


## Checkpoint form: ids only, so a save never carries the level's geometry.
static func to_dict() -> Dictionary:
	var areas_out: Array = []
	for key in visited:
		areas_out.append(key)
	areas_out.sort()
	var found_out: Array = []
	for key in found:
		found_out.append(key)
	found_out.sort()
	return {"areas": areas_out, "amenities": found_out}


static func from_dict(data: Dictionary) -> void:
	visited.clear()
	found.clear()
	for one in data.get("areas", []):
		visited[String(one)] = true
	for one in data.get("amenities", []):
		found[String(one)] = true
