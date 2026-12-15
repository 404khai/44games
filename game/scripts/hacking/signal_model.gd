## Signal strength between the deck and a node: distance falloff plus occlusion by the world.
##
## One place decides what a link is worth, so the deck, the cyber sight, the debug draw and the
## tests all agree. Occlusion is a three-ray probe (centre, and two shoulder offsets) against the
## level's collision; a fully blocked probe kills the link, a partially blocked one halves it.
class_name SignalModel
extends RefCounted

## Falloff curve: full strength out to 30% of reach, then a smooth drop to nothing at 1.55x reach.
const FULL_FRACTION := 0.30
const CUTOFF_FRACTION := 1.55
## Multiply per blocked probe ray.
const OCCLUSION_PENALTY := 0.42
## Below this the deck reports "no link".
const FLOOR := 0.045
## Probe offset from the centre line, in metres, so a doorway or railing does not kill a link.
const PROBE_SPREAD := 0.28
## A hit this close to the far end is the node's own housing, not a wall between us. Without this,
## a door mounted flush in a wall reads as permanently occluded by itself.
const SURFACE_TOLERANCE := 0.55


## 0..1 strength for a link `reach` metres long over distance `distance`. Pure function for tests.
static func distance_falloff(distance: float, reach: float) -> float:
	if reach <= 0.0:
		return 0.0
	var r := distance / reach
	if r <= FULL_FRACTION:
		return 1.0
	if r >= CUTOFF_FRACTION:
		return 0.0
	var t := (r - FULL_FRACTION) / (CUTOFF_FRACTION - FULL_FRACTION)
	# Smoothstep keeps the read-out stable near full signal and near the edge of the link.
	return clampf(1.0 - (t * t * (3.0 - 2.0 * t)), 0.0, 1.0)


## Strength for a straight link with no occlusion, from a deck at `from` to a node at `to`.
static func open_strength(from: Vector3, to: Vector3, reach: float) -> float:
	return distance_falloff(from.distance_to(to), reach)


## Strength including the world in between. `space` may be null (headless, or no physics), in which
## case the link reads as open. `exclude` is the RIDs of anything that must not count as a wall.
static func strength(from: Vector3, to: Vector3, reach: float, space: PhysicsDirectSpaceState3D,
		collision_mask: int, exclude: Array) -> float:
	var base := open_strength(from, to, reach)
	if base <= 0.0 or space == null:
		return base
	var dir := (to - from)
	if dir.length() < 0.01:
		return base
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := dir.cross(side).normalized()
	var blocked := 0
	var probes := [Vector3.ZERO, side * PROBE_SPREAD, up * PROBE_SPREAD]
	for offset in probes:
		var query := PhysicsRayQueryParameters3D.create(from + offset, to + offset, collision_mask, exclude)
		query.hit_from_inside = false
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		if (hit.position as Vector3).distance_to(to + offset) <= SURFACE_TOLERANCE:
			continue
		blocked += 1
	if blocked >= probes.size():
		return 0.0
	return base * pow(OCCLUSION_PENALTY, blocked)
