## One behaviour tree per WARDEN archetype, ticked every physics frame, with a watchdog that breaks
## any tactic that overruns its archetype's state_timeout so an agent can never wedge itself.
##
##   SKIRMISHER (scout)   cover when shot at, push/flank when the squad outnumbers the runner
##   ANCHOR     (gunner)  takes high cover and holds it, suppressing instead of chasing
##   MARKSMAN             holds the range band, backs off when pushed, slow accurate single shots
##   OFFICER              guards his sector, calls relief, falls back when the squad is spent
class_name EnemyBrain
extends RefCounted

var agent: EnemyAgent
var root: BtNode
var state: StringName = &"idle"
var state_time := 0.0

var _delta := 0.0
var _avoid: StringName = &""
var _avoid_until := 0.0
var _last_reinforce := -99.0
var _patrol_sign := 1.0


func setup(owner: EnemyAgent) -> void:
	agent = owner
	match owner.archetype.role if owner.archetype else EnemyArchetype.Role.SKIRMISHER:
		EnemyArchetype.Role.ANCHOR:
			root = _anchor_tree()
		EnemyArchetype.Role.MARKSMAN:
			root = _marksman_tree()
		EnemyArchetype.Role.OFFICER:
			root = _officer_tree()
		_:
			root = _skirmisher_tree()


func tick(delta: float) -> StringName:
	_delta = delta
	if agent == null or not agent.is_alive():
		return state
	state_time += delta
	var timeout: float = agent.archetype.state_timeout if agent.archetype else 7.0
	if state_time > timeout and state != &"gunfight":
		_abort_tactic()
	if root:
		root.tick({})
	return state


func _abort_tactic() -> void:
	_avoid = state
	_avoid_until = agent.time + 2.5
	state = &"reassessing"
	state_time = 0.0
	agent.clear_cover()
	agent.set_fire(false)
	agent.stop_moving()
	agent.set_crouching(false)
	_emit_state(state)


# --- Trees ----------------------------------------------------------------------------------

func _skirmisher_tree() -> BtNode:
	return BtSelector.new([
		BtSequence.new([BtCondition.new(_staggered), BtAction.new(_recover)]),
		BtSequence.new([BtCondition.new(_unaware), BtAction.new(_guard_post)]),
		BtSequence.new([BtCondition.new(_suspicious), BtAction.new(_investigate)]),
		BtSequence.new([
			BtCondition.new(_alerted),
			BtSelector.new([
				BtSequence.new([BtCondition.new(_under_fire_or_hurt), BtAction.new(_seek_cover), BtAction.new(_hold_cover)]),
				BtSequence.new([BtCondition.new(_squad_advantage), BtAction.new(_flank)]),
				BtSequence.new([BtCondition.new(_target_visible), BtAction.new(_peek_and_fire)]),
				BtAction.new(_advance),
			]),
		]),
	])


func _anchor_tree() -> BtNode:
	return BtSelector.new([
		BtSequence.new([BtCondition.new(_staggered), BtAction.new(_recover)]),
		BtSequence.new([BtCondition.new(_unaware), BtAction.new(_guard_post)]),
		BtSequence.new([BtCondition.new(_suspicious), BtAction.new(_investigate)]),
		BtSequence.new([
			BtCondition.new(_alerted),
			BtSelector.new([
				BtSequence.new([BtCondition.new(_hurt_and_alone), BtAction.new(_retreat)]),
				BtAction.new(_anchor),
			]),
		]),
	])


func _marksman_tree() -> BtNode:
	return BtSelector.new([
		BtSequence.new([BtCondition.new(_staggered), BtAction.new(_recover)]),
		BtSequence.new([BtCondition.new(_unaware), BtAction.new(_guard_post)]),
		BtSequence.new([BtCondition.new(_suspicious), BtAction.new(_investigate)]),
		BtSequence.new([
			BtCondition.new(_alerted),
			BtSelector.new([
				BtSequence.new([BtCondition.new(_target_too_close), BtAction.new(_reposition)]),
				BtAction.new(_snipe),
			]),
		]),
	])


func _officer_tree() -> BtNode:
	return BtSelector.new([
		BtSequence.new([BtCondition.new(_staggered), BtAction.new(_recover)]),
		BtSequence.new([BtCondition.new(_unaware), BtAction.new(_guard_sector)]),
		BtSequence.new([BtCondition.new(_suspicious), BtAction.new(_investigate)]),
		BtSequence.new([
			BtCondition.new(_alerted),
			BtSelector.new([
				BtSequence.new([BtCondition.new(_can_reinforce), BtAction.new(_call_reinforcements)]),
				BtSequence.new([BtCondition.new(_hurt_and_alone), BtAction.new(_retreat)]),
				BtAction.new(_guard_sector_alerted),
			]),
		]),
	])


# --- Conditions -----------------------------------------------------------------------------

func _staggered() -> bool:
	return agent.is_staggered()


func _unaware() -> bool:
	return not agent.perception.is_aware()


func _suspicious() -> bool:
	return agent.perception.state == StealthState.State.SUSPICIOUS


func _alerted() -> bool:
	return agent.perception.is_alerted()


func _target_visible() -> bool:
	return agent.can_see_target()


func _hurt() -> bool:
	return agent.health_fraction() < 0.45


func _alone() -> bool:
	return agent.squad == null or agent.squad.alive_members() <= 1


func _hurt_and_alone() -> bool:
	return _hurt() or _alone()


func _under_fire_or_hurt() -> bool:
	return agent.under_fire() or _hurt()


func _squad_advantage() -> bool:
	return agent.squad != null and agent.squad.alive_members() >= 2


func _target_too_close() -> bool:
	var range := agent.archetype.min_range if agent.archetype else 5.0
	return agent.global_position.distance_to(agent.target_position()) < range


func _can_reinforce() -> bool:
	if agent.archetype == null or agent.archetype.role != EnemyArchetype.Role.OFFICER:
		return false
	if agent.time - _last_reinforce < 14.0:
		return false
	return agent.squad == null or agent.squad.alive_members() <= 2


# --- Actions --------------------------------------------------------------------------------

func _recover(_ctx: Dictionary) -> int:
	if not _enter(&"recover"):
		return BehaviourTree.Status.FAILURE
	agent.stop_moving()
	agent.set_fire(false)
	if not agent.is_staggered():
		return BehaviourTree.Status.SUCCESS
	return BehaviourTree.Status.RUNNING


func _guard_post(_ctx: Dictionary) -> int:
	if not _enter(&"guard"):
		return BehaviourTree.Status.FAILURE
	agent.set_fire(false)
	agent.set_crouching(false)
	if agent.global_position.distance_to(agent.post) > 1.2:
		agent.move_to(agent.post, agent.archetype.walk_speed, _delta, 0.9)
		return BehaviourTree.Status.RUNNING
	# Scan the arc in front of the post: the classic "unaware guard" read.
	var scan := agent.post + Vector3(sin(agent.time * 0.5 + agent.rng.randf_range(0.0, 0.5)) * 6.0, 0.0, -6.0)
	agent._face_toward(scan, _delta, 2.0)
	return BehaviourTree.Status.RUNNING


func _investigate(_ctx: Dictionary) -> int:
	if not _enter(&"investigate"):
		return BehaviourTree.Status.FAILURE
	agent.set_fire(false)
	var point := agent.perception.last_seen
	if agent.global_position.distance_to(point) > 1.4:
		agent.move_to(point, agent.archetype.run_speed * 0.75, _delta, 1.0)
		return BehaviourTree.Status.RUNNING
	agent.stop_moving()
	agent._face_toward(agent.global_position + Vector3(cos(agent.time * 1.2) * 5.0, 0.0, sin(agent.time * 1.2) * 5.0), _delta, 3.0)
	if state_time > 3.0:
		return BehaviourTree.Status.SUCCESS
	return BehaviourTree.Status.RUNNING


func _seek_cover(_ctx: Dictionary) -> int:
	if not _enter(&"seek_cover"):
		return BehaviourTree.Status.FAILURE
	agent.set_fire(false)
	if agent.has_cover() and agent.at_cover() and agent.cover_age < 4.0:
		return BehaviourTree.Status.SUCCESS
	if not agent.has_cover() or agent.cover_age > 4.0:
		agent.cover_age = 0.0
		if not agent.request_cover(agent.archetype.preferred_range):
			return BehaviourTree.Status.FAILURE
	agent.cover_age += _delta
	agent.move_to_cover(_delta)
	if state_time > 3.2:
		agent.clear_cover()
		return BehaviourTree.Status.FAILURE
	return BehaviourTree.Status.RUNNING


func _hold_cover(_ctx: Dictionary) -> int:
	if not _enter(&"hold_cover"):
		return BehaviourTree.Status.FAILURE
	agent.cover_age += _delta
	if not agent.at_cover(1.1):
		agent.move_to_cover(_delta)
		return BehaviourTree.Status.RUNNING
	agent.stop_moving()
	agent.set_crouching(true)
	if agent.can_see_target():
		agent.aim_at(agent.target_position())
		agent.set_fire(true)
	else:
		agent.set_fire(false)
	if state_time > 3.6 or agent.perception.time_since_seen() > 4.0:
		agent.set_fire(false)
		return BehaviourTree.Status.SUCCESS
	return BehaviourTree.Status.RUNNING


func _peek_and_fire(_ctx: Dictionary) -> int:
	if not _enter(&"peek_and_fire"):
		return BehaviourTree.Status.FAILURE
	agent.cover_age += _delta
	if not agent.can_see_target():
		agent.set_fire(false)
		if agent.perception.time_since_seen() > 2.5:
			return BehaviourTree.Status.SUCCESS
		agent.move_to(agent.perception.last_seen, agent.archetype.run_speed * 0.8, _delta, 1.5)
		return BehaviourTree.Status.RUNNING
	agent.stop_moving()
	agent.aim_at(agent.target_position())
	agent._face_toward(agent.target_position(), _delta, 8.0)
	# Fire in bursts and duck between them so the exchange reads as a fight, not a laser.
	var cycle := fmod(state_time, 1.7)
	agent.set_crouching(cycle > 1.15)
	agent.set_fire(cycle < 1.15)
	if state_time > 5.0:
		return BehaviourTree.Status.SUCCESS
	return BehaviourTree.Status.RUNNING


func _advance(_ctx: Dictionary) -> int:
	if not _enter(&"advance"):
		return BehaviourTree.Status.FAILURE
	agent.set_crouching(false)
	var target := agent.target_position()
	var distance := agent.global_position.distance_to(target)
	if distance <= (agent.archetype.preferred_range if agent.archetype else 12.0):
		return BehaviourTree.Status.SUCCESS
	agent.move_to(target, agent.archetype.run_speed, _delta, 1.2)
	if agent.can_see_target():
		agent.aim_at(target)
		agent.set_fire(true)
	else:
		agent.set_fire(false)
	return BehaviourTree.Status.RUNNING


func _flank(_ctx: Dictionary) -> int:
	if not _enter(&"flank"):
		return BehaviourTree.Status.FAILURE
	agent.set_crouching(false)
	var target := agent.target_position()
	var to_target := target - agent.global_position
	var side := to_target.normalized().cross(Vector3.UP) * (1.0 if _patrol_sign > 0.0 else -1.0)
	var goal := target + side * 6.5 - to_target.normalized() * 2.0
	agent.move_to(goal, agent.archetype.run_speed, _delta, 1.0)
	if agent.can_see_target():
		agent.aim_at(target)
		agent.set_fire(true)
	else:
		agent.set_fire(false)
	if agent.global_position.distance_to(goal) < 1.4 or state_time > 6.0:
		_patrol_sign *= -1.0
		return BehaviourTree.Status.SUCCESS
	return BehaviourTree.Status.RUNNING


func _anchor(_ctx: Dictionary) -> int:
	if not _enter(&"anchor"):
		return BehaviourTree.Status.FAILURE
	if not agent.has_cover() or agent.cover_age > 6.0:
		agent.cover_age = 0.0
		if agent.request_cover(agent.archetype.preferred_range * 1.3):
			agent.say("HOLDING")
	if agent.has_cover() and not agent.at_cover(1.2):
		agent.cover_age += _delta
		agent.move_to_cover(_delta, agent.archetype.walk_speed * 1.2)
		return BehaviourTree.Status.RUNNING
	agent.stop_moving()
	agent.set_crouching(not agent.can_see_target())
	if agent.can_see_target():
		agent.aim_at(agent.target_position())
		var cycle := fmod(state_time, 2.4)
		agent.set_fire(cycle < 1.8)
	else:
		# Suppression: keep punching rounds at the last known position.
		agent.aim_at(agent.perception.last_seen)
		agent.set_fire(fmod(state_time, 3.0) < 1.0)
	return BehaviourTree.Status.RUNNING


func _snipe(_ctx: Dictionary) -> int:
	if not _enter(&"snipe"):
		return BehaviourTree.Status.FAILURE
	agent.set_crouching(false)
	if not agent.can_see_target():
		agent.set_fire(false)
		if agent.perception.time_since_seen() > 2.0:
			agent.move_to(agent.perception.last_seen, agent.archetype.walk_speed, _delta, 3.0)
		return BehaviourTree.Status.RUNNING
	agent.stop_moving()
	agent.aim_at(agent.target_position())
	agent._face_toward(agent.target_position(), _delta, 6.0)
	# Slow, deliberate shots: marksman rpm does the pacing, the pause adds the tell.
	var cycle := fmod(state_time, 2.2)
	agent.set_fire(cycle < 0.35)
	if state_time > 9.0:
		return BehaviourTree.Status.SUCCESS
	return BehaviourTree.Status.RUNNING


func _reposition(_ctx: Dictionary) -> int:
	if not _enter(&"reposition"):
		return BehaviourTree.Status.FAILURE
	agent.set_fire(false)
	agent.set_crouching(false)
	var target := agent.target_position()
	var away := (agent.global_position - target)
	away.y = 0.0
	if away.length() < 0.5:
		away = agent.get_facing() * -1.0
	var goal := target + away.normalized() * ((agent.archetype.max_range if agent.archetype else 26.0) * 0.85)
	agent.move_to(goal, agent.archetype.run_speed, _delta, 1.5)
	if agent.global_position.distance_to(target) >= (agent.archetype.min_range if agent.archetype else 5.0) * 1.4:
		return BehaviourTree.Status.SUCCESS
	if state_time > 5.0:
		return BehaviourTree.Status.SUCCESS
	return BehaviourTree.Status.RUNNING


func _retreat(_ctx: Dictionary) -> int:
	if not _enter(&"retreat"):
		return BehaviourTree.Status.FAILURE
	agent.set_fire(false)
	agent.set_crouching(false)
	if not agent.has_cover():
		if not agent.request_cover(agent.archetype.preferred_range * 1.6):
			var target := agent.target_position()
			var away := agent.global_position - target
			away.y = 0.0
			agent.move_to(agent.global_position + away.normalized() * 3.0, agent.archetype.run_speed, _delta, 0.5)
			if state_time > 2.5:
				return BehaviourTree.Status.SUCCESS
			return BehaviourTree.Status.RUNNING
	agent.move_to_cover(_delta)
	if state_time > 4.0:
		return BehaviourTree.Status.SUCCESS
	return BehaviourTree.Status.RUNNING


func _call_reinforcements(_ctx: Dictionary) -> int:
	if not _enter(&"call_reinforcements"):
		return BehaviourTree.Status.FAILURE
	agent.stop_moving()
	agent.set_fire(false)
	agent.aim_at(agent.target_position())
	agent.request_reinforcements()
	_last_reinforce = agent.time
	return BehaviourTree.Status.SUCCESS


func _guard_sector(_ctx: Dictionary) -> int:
	if not _enter(&"guard"):
		return BehaviourTree.Status.FAILURE
	agent.set_fire(false)
	agent.set_crouching(false)
	var phase := fmod(agent.time * 0.12, 1.0)
	var offset := Vector3(sin(phase * TAU) * 3.4, 0.0, cos(phase * TAU) * 3.4)
	var goal := agent.post + offset
	agent.move_to(goal, agent.archetype.walk_speed, _delta, 0.9)
	return BehaviourTree.Status.RUNNING


func _guard_sector_alerted(_ctx: Dictionary) -> int:
	if not _enter(&"hold_sector"):
		return BehaviourTree.Status.FAILURE
	if not agent.has_cover():
		agent.request_cover(agent.archetype.preferred_range)
	if agent.has_cover() and not agent.at_cover(1.2):
		agent.move_to_cover(_delta)
		return BehaviourTree.Status.RUNNING
	agent.stop_moving()
	agent.set_crouching(not agent.can_see_target())
	if agent.can_see_target():
		agent.aim_at(agent.target_position())
		agent.set_fire(fmod(state_time, 2.8) < 1.6)
	else:
		agent.set_fire(false)
		agent.move_to(agent.post, agent.archetype.walk_speed, _delta, 1.2)
	if state_time > 6.0:
		return BehaviourTree.Status.SUCCESS
	return BehaviourTree.Status.RUNNING


# --- Helpers --------------------------------------------------------------------------------

func _enter(name: StringName) -> bool:
	if name == _avoid and agent.time < _avoid_until:
		return false
	if state != name:
		state = name
		state_time = 0.0
		_emit_state(name)
	return true


func _emit_state(name: StringName) -> void:
	if agent == null:
		return
	if agent.brain_state == name:
		return
	agent.brain_state = name
	agent.brain_state_changed.emit(agent, name)
