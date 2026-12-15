## Cover selection against real geometry: sample the ground around the agent, keep the points whose
## low line of fire is blocked by something within a couple of metres, that still have a clear lateral
## peek, and score them by protection, travel distance and the range band the archetype wants.
class_name CoverFinder
extends RefCounted

const SAMPLE_RADII: Array[float] = [1.6, 2.6, 3.8, 5.2, 7.0]
const DIRECTIONS := 12


static func find_cover(
		agent: Node3D,
		threat: Vector3,
		wanted_range := 12.0,
		occupied: Array[Vector3] = []
) -> Dictionary:
	var space := agent.get_world_3d().direct_space_state
	var origin := agent.global_position
	var best := {}
	var best_score := -INF
	for radius in SAMPLE_RADII:
		for i in DIRECTIONS:
			var angle := TAU * (float(i) / float(DIRECTIONS)) + radius * 0.7
			var candidate := origin + Vector3(cos(angle), 0.0, sin(angle)) * radius
			var grounded: Variant = _ground(space, candidate)
			if grounded == null:
				continue
			candidate = grounded as Vector3
			if not _is_free(space, candidate, agent):
				continue
			if _too_close_to_occupied(candidate, occupied):
				continue
			var protection := _protection(space, candidate, threat)
			if protection <= 0.0:
				continue
			var peek := _peek(space, candidate, threat)
			if peek.is_empty():
				continue
			var distance_to_threat := candidate.distance_to(threat)
			var score := protection * 2.0
			score -= absf(distance_to_threat - wanted_range) * 0.12
			score -= radius * 0.15
			if score > best_score:
				best_score = score
				best = {
					&"position": candidate,
					&"peek": peek[&"point"],
					&"side": peek[&"side"],
					&"score": score,
					&"protection": protection,
				}
	if best.is_empty():
		return {}
	return best


## A point to lean out and shoot from: lateral offsets where the threat is visible.
static func find_peek(agent: Node3D, cover: Vector3, threat: Vector3) -> Vector3:
	return _peek(agent.get_world_3d().direct_space_state, cover, threat).get(&"point", cover)


static func has_line_of_fire(agent: Node3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.4, to + Vector3.UP * 1.1, CombatTeam.SIGHT_MASK)
	return agent.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


static func _ground(space: PhysicsDirectSpaceState3D, at: Vector3) -> Variant:
	var from := at + Vector3.UP * 3.0
	var to := at + Vector3.DOWN * 2.0
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, CombatTeam.SIGHT_MASK))
	if hit.is_empty():
		return null
	if Vector3(hit.get("normal", Vector3.UP)).y < 0.7:
		return null
	return hit.get("position", Vector3.ZERO)


static func _is_free(space: PhysicsDirectSpaceState3D, at: Vector3, agent: Node3D) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.9)
	query.collision_mask = CombatTeam.LAYER_WORLD | CombatTeam.LAYER_ENEMIES | CombatTeam.LAYER_PLAYER
	if agent is CollisionObject3D:
		query.exclude = [(agent as CollisionObject3D).get_rid()]
	return space.intersect_shape(query, 1).is_empty()


static func _too_close_to_occupied(at: Vector3, occupied: Array[Vector3]) -> bool:
	for other in occupied:
		if at.distance_to(other) < 1.1:
			return true
	return false


## 1.0 when a low shot at the cover point is blocked within ~2 m, 0 when exposed.
static func _protection(space: PhysicsDirectSpaceState3D, at: Vector3, threat: Vector3) -> float:
	var from := at + Vector3.UP * 0.85
	var to := threat + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(from, to, CombatTeam.SIGHT_MASK)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return 0.0
	var distance := at.distance_to(hit.get("position", at))
	if distance > 2.2:
		return 0.0
	return clampf(1.0 - distance / 3.0, 0.3, 1.0)


static func _peek(space: PhysicsDirectSpaceState3D, at: Vector3, threat: Vector3) -> Dictionary:
	var to_threat := threat - at
	to_threat.y = 0.0
	if to_threat.length() < 0.01:
		return {}
	var side := to_threat.normalized().cross(Vector3.UP)
	for offset in [0.9, -0.9, 1.4, -1.4]:
		var point: Vector3 = at + side * float(offset)
		var from: Vector3 = point + Vector3.UP * 1.45
		var to := threat + Vector3.UP * 1.1
		var query := PhysicsRayQueryParameters3D.create(from, to, CombatTeam.SIGHT_MASK)
		if space.intersect_ray(query).is_empty():
			return {&"point": point, &"side": signf(offset)}
	return {}
