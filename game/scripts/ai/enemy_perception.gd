## Sight cones + hearing + an awareness meter. Vision is a distance / angle / line-of-sight test
## against the runner (crouching and sprinting change how fast it is noticed); sound raises
## suspicion, and a squad alert snaps an agent straight to ALERTED at the reported position.
##
## Concealment hook: a candidate that exposes `stealth_concealment() -> float` (0..1) is harder to
## see and, through `stealth_noise()`, quieter to hear. The runner implements both from the
## vegetation field; perception never imports vegetation, so any body can opt in with the same two
## methods and anything without them is treated as fully exposed.
class_name EnemyPerception
extends Node

signal state_changed(state: int, previous: int)
signal spotted(target: Node3D)
signal lost(target: Node3D)

var view_distance := 38.0
var view_angle_degrees := 82.0
var hearing_radius := 26.0
var awareness_gain := 1.25
var awareness_decay := 0.32

var state := StealthState.State.UNAWARE
var awareness := 0.0
var target: Node3D
var last_seen := Vector3.ZERO
var last_seen_time := -999.0
var can_see_target := false
var time := 0.0

var _eye_height := 1.65
var _suspicious_at := 0.3
var _alerted_at := 1.0


func configure(archetype: EnemyArchetype, eye_height := 1.65) -> void:
	if archetype == null:
		_eye_height = eye_height
		return
	view_distance = archetype.view_distance
	view_angle_degrees = archetype.view_angle_degrees
	hearing_radius = archetype.hearing_radius
	awareness_gain = archetype.awareness_gain
	_eye_height = eye_height


func eye_position(agent: Node3D) -> Vector3:
	return agent.global_position + Vector3.UP * _eye_height


func tick(delta: float, agent: Node3D, candidates: Array[Node3D]) -> void:
	time += delta
	var best: Node3D = null
	var best_gain := 0.0
	can_see_target = false
	for candidate in candidates:
		var gain := _visibility(agent, candidate)
		if gain > best_gain:
			best_gain = gain
			best = candidate
	if best:
		can_see_target = true
		target = best
		last_seen = best.global_position
		last_seen_time = time
		awareness = clampf(awareness + best_gain * awareness_gain * delta, 0.0, 1.0)
	else:
		awareness = maxf(awareness - awareness_decay * delta, 0.0)
	_hear_candidates(delta, agent, candidates)
	_update_state()
	if state == StealthState.State.ALERTED and best == null and target and is_instance_valid(target):
		can_see_target = false


func _visibility(agent: Node3D, target_node: Node3D) -> float:
	if target_node == null or not is_instance_valid(target_node):
		return 0.0
	var eye := eye_position(agent)
	var point := target_node.global_position + Vector3.UP * 1.2
	var to_target := point - eye
	var distance := to_target.length()
	if distance > view_distance or distance < 0.01:
		return 0.0
	var facing := -agent.global_transform.basis.z
	var angle := rad_to_deg(facing.angle_to(to_target.normalized()))
	if angle > view_angle_degrees * 0.5 and state != StealthState.State.ALERTED:
		return 0.0
	if angle > view_angle_degrees:
		return 0.0
	var query := PhysicsRayQueryParameters3D.create(eye, point, CombatTeam.SIGHT_MASK)
	var hit := agent.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return 0.0
	var gain := clampf(1.6 - distance / view_distance, 0.25, 1.6)
	if angle > view_angle_degrees * 0.35:
		gain *= 0.55
	var crouch_factor := 0.55 if _is_crouching(target_node) else 1.0
	var concealment := _concealment(target_node)
	return gain * crouch_factor * (1.0 - concealment * 0.65)


## How much cover the candidate itself reports (tall grass, shrubs, leaf litter). 0 when the body
## has no opinion, so nothing has to be registered for perception to work.
func _concealment(node: Node3D) -> float:
	if node == null or not node.has_method(&"stealth_concealment"):
		return 0.0
	return clampf(float(node.call(&"stealth_concealment")), 0.0, 1.0)


func _stealth_noise(node: Node3D) -> float:
	if node == null or not node.has_method(&"stealth_noise"):
		return 0.0
	return clampf(float(node.call(&"stealth_noise")), 0.0, 1.0)


## Footsteps and foliage carry: a body moving through a stand is heard before it is seen, and the
## stand muffles it, so this gain is small. It only ever raises suspicion -- it cannot alert alone.
func _hear_candidates(delta: float, agent: Node3D, candidates: Array[Node3D]) -> void:
	if state == StealthState.State.ALERTED:
		return
	var eye := eye_position(agent)
	for candidate in candidates:
		var noise := _stealth_noise(candidate)
		if noise <= 0.02:
			continue
		var distance := eye.distance_to(candidate.global_position + Vector3.UP * 1.0)
		if distance > hearing_radius:
			continue
		var falloff := 1.0 - distance / hearing_radius
		awareness = clampf(awareness + noise * 0.55 * falloff * delta, 0.0, 0.99)
		last_seen = candidate.global_position
		last_seen_time = time


func _is_crouching(node: Node3D) -> bool:
	if node is ThirdPersonCharacter:
		return (node as ThirdPersonCharacter).is_crouching
	return false


func hear(at: Vector3, loudness := 1.0) -> void:
	if state == StealthState.State.ALERTED:
		return
	awareness = clampf(awareness + 0.22 * loudness, 0.0, 0.99)
	last_seen = at
	last_seen_time = time
	_update_state()


## A squad mate reported contact: go alert and look at the reported position.
func receive_alert(at: Vector3) -> void:
	last_seen = at
	last_seen_time = time
	awareness = 1.0
	_update_state()


func force_state(next: int) -> void:
	awareness = 1.0 if next == StealthState.State.ALERTED else (0.0 if next == StealthState.State.UNAWARE else 0.5)
	_update_state()


func _update_state() -> void:
	var next := StealthState.State.UNAWARE
	if awareness >= _alerted_at:
		next = StealthState.State.ALERTED
	elif awareness >= _suspicious_at:
		next = StealthState.State.SUSPICIOUS
	if next == state:
		return
	var previous := state
	state = next
	state_changed.emit(state, previous)
	if state == StealthState.State.ALERTED and target:
		spotted.emit(target)
	elif previous == StealthState.State.ALERTED:
		lost.emit(target)


func is_aware() -> bool:
	return state != StealthState.State.UNAWARE


func is_alerted() -> bool:
	return state == StealthState.State.ALERTED


func time_since_seen() -> float:
	return time - last_seen_time
