## Combat checks for the smoke suite: guns damage on a real ray, WARDEN awareness travels through its
## states and drives the behaviour tree, a takedown resolves into a death (and an ID chip), and no
## agent can wedge itself in one state while the fight runs.
class_name CombatSmoke
extends Node

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const SCOUT := preload("res://combat/archetypes/scout.tres")
const GUNNER := preload("res://combat/archetypes/gunner.tres")
const MARKSMAN := preload("res://combat/archetypes/marksman.tres")
const OFFICER := preload("res://combat/archetypes/id_officer.tres")

var check: Callable


func run(check_fn: Callable) -> void:
	check = check_fn
	await _weapon_damage()
	await _enemy_states()
	await _takedown_and_chip()
	await _ai_never_stuck()


func _verify(ok: bool, label: String) -> void:
	if check.is_valid():
		check.call(ok, label)


## When a round fails to land, print the whole chain instead of only the health it left behind: where
## the aim ray went, which collider it struck, and what the damage packet carried. A miss and a
## resolved-but-absorbed hit look identical in a health number, and they fail differently.
func _dump_missed_shots(player: ThirdPersonCharacter, agent: EnemyAgent, shots: Array[Dictionary]) -> void:
	var rig := player.camera_rig
	print("  shot probe: sights %s, sight error %.2f deg, sight picture %.2f, active camera %s" % [
			"valid" if rig.sights.valid() else "invalid", rig.sight_error_degrees(),
			rig.sight_picture, rig.active_camera().name])
	print("  shot probe: aim point %s, target %s" % [
			rig.get_aim_point(), agent.global_position + Vector3(0.0, 1.35, 0.0)])
	print("  shot probe: %d rounds resolved" % shots.size())
	for result in shots:
		print("    hit=%s zone=%s bone=%s dealt=%.1f absorbed=%.1f friendly=%s ignored=%s at=%s" % [
				result.get(&"hit"), result.get(&"zone"), result.get(&"bone"),
				float(result.get(&"dealt", 0.0)), float(result.get(&"absorbed", 0.0)),
				result.get(&"friendly"), result.get(&"ignored"), result.get(&"position")])


# --- Fixtures ---------------------------------------------------------------------------------

func _arena() -> Node3D:
	var arena := Node3D.new()
	add_child(arena)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CombatTeam.LAYER_WORLD
	floor_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	arena.add_child(floor_body)
	var wall := StaticBody3D.new()
	wall.collision_layer = CombatTeam.LAYER_WORLD
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(20.0, 3.0, 1.0)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	wall.position = Vector3(0.0, 1.5, -26.0)
	arena.add_child(wall)
	return arena


func _player(arena: Node3D, at := Vector3(0.0, 0.05, 6.0)) -> ThirdPersonCharacter:
	Game.select_character(&"killshot")
	var player := PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	arena.add_child(player)
	player.global_position = at
	player.model_root.rotation.y = 0.0
	player.camera_rig.snap_to(0.0, 0.0)
	player.reset_physics_interpolation()
	await _frames(4)
	var combat := player.get_node(^"Combat") as PlayerCombat
	for i in 60:
		if combat and combat.gun and combat.gun.definition:
			break
		await get_tree().process_frame
	return player


func _enemy(arena: Node3D, archetype: EnemyArchetype, at: Vector3, yaw := 0.0) -> EnemyAgent:
	var agent := EnemyAgent.new()
	agent.archetype = archetype
	arena.add_child(agent)
	agent.global_position = at
	agent.rotation.y = yaw
	agent.reset_physics_interpolation()
	await _frames(3)
	return agent


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _tap(action: StringName) -> void:
	_press(action)
	_release(action)


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	event.strength = 1.0
	Input.parse_input_event(event)


func _release(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)


## Point the camera at `point`. `snap_to` turns the rig, and the camera sits a shoulder's width off the
## rig's pivot, so the camera's own ray lands beside the target: the yaw/pitch are solved against where
## the camera actually looks, not where the pivot points. Four passes converge to a few millimetres.
##
## Aiming down the sights moves the view onto the weapon's optical line, which sits at the eye rather
## than at the shoulder, so the solve is against the camera the runner is looking through and each
## pass lets that view settle: a harness that aimed one camera while the player looked through the
## other would report a miss the player cannot make.
func _aim_at(player: ThirdPersonCharacter, point: Vector3) -> void:
	var rig := player.camera_rig
	## Solved against the camera the shot is fired through: aiming down the sights means the bore owns
	## the aim, and the sight camera sits a shoulder's width from the chase view, so a solve against the
	## chase camera sends the shot about 8 degrees past a target six metres away.
	for i in 6:
		var camera := rig.active_camera()
		var to := point - camera.global_position
		var flat := Vector2(to.x, to.z).length()
		var error_yaw := wrapf(atan2(-to.x, -to.z) - rig.get_yaw(), -PI, PI)
		var error_pitch := wrapf(atan2(to.y, maxf(flat, 0.01)) - rig.get_pitch(), -PI, PI)
		if absf(error_yaw) < 0.0005 and absf(error_pitch) < 0.0005:
			break
		rig.snap_to(rig.get_yaw() + error_yaw, rig.get_pitch() + error_pitch)
		player._update_aim_offset(1.0 / 60.0)
		await _frames(1)


# --- 1. A gun fires a real round and damages a target ----------------------------------------

func _weapon_damage() -> void:
	var arena := _arena()
	var player := await _player(arena, Vector3(0.0, 0.05, 6.0))
	var combat := player.get_node(^"Combat") as PlayerCombat
	_verify(combat != null and combat.gun != null and combat.gun.definition != null, "runner carries a gun")
	if combat == null or combat.gun.definition == null:
		arena.queue_free()
		return
	var gun := combat.gun
	var agent := await _enemy(arena, SCOUT, Vector3(0.0, 0.05, 0.0))
	# Aim after the aiming pose has settled: raising the weapon moves the shoulder camera, so a pose
	# solved before it lands points a shoulder's width off the target.
	_press(&"aim")
	await _frames(20)
	_aim_at(player, Vector3(0.0, 1.35, 0.0))
	await _frames(4)
	agent.set_physics_process(false)
	var start_health := agent.health.health
	var start_mag := gun.instance.mag_ammo
	_verify(agent.hitboxes.hitboxes.size() >= 8, "WARDEN carries %d zone hitboxes" % agent.hitboxes.hitboxes.size())
	var peak_bloom := 0.0
	var shots: Array[Dictionary] = []
	gun.shot_resolved.connect(func(result: Dictionary) -> void: shots.append(result))
	for i in 24:
		# Re-solve the aim every round: recoil pitches the view off the targets as the trigger is
		# held, and a runner who kept tracking the WARDEN is what this check is about.
		await _aim_at(player, Vector3(0.0, 1.35, 0.0))
		_tap(&"fire")
		await _frames(2)
		peak_bloom = maxf(peak_bloom, gun.instance.bloom)
		await _frames(4)
		if agent.health.health < start_health:
			break
	await _frames(4)
	_verify(gun.instance.mag_ammo < start_mag, "firing spends rounds (%d -> %d)" % [start_mag, gun.instance.mag_ammo])
	_verify(agent.health.health < start_health, "rounds damage the WARDEN (%.1f -> %.1f)" % [start_health, agent.health.health])
	if agent.health.health >= start_health:
		_dump_missed_shots(player, agent, shots)
	_verify(peak_bloom > 0.0, "shot bloom grows on fire (peak %.2f deg)" % peak_bloom)

	# Reload refills the magazine from the reserve.
	var reserve_before := gun.reserve()
	var mag_before := gun.instance.mag_ammo
	_tap(&"reload")
	await _frames(120)
	var refilled := gun.instance.mag_ammo - mag_before
	_verify(gun.instance.mag_ammo == gun.definition.magazine_size, "reload refills to %d (%d)" % [gun.definition.magazine_size, gun.instance.mag_ammo])
	_verify(gun.reserve() == reserve_before - refilled, "reload draws %d from the reserve (%d -> %d)" % [refilled, reserve_before, gun.reserve()])
	gun.set_trigger(false)
	_release(&"aim")
	arena.queue_free()
	await get_tree().process_frame


# --- 2. Perception and the behaviour tree move through states --------------------------------

func _enemy_states() -> void:
	var arena := _arena()
	var player := await _player(arena, Vector3(0.0, 0.05, 6.0))
	var agent := await _enemy(arena, SCOUT, Vector3(0.0, 0.05, -2.0), PI)
	var seen_states: Array[int] = []
	agent.stealth_changed.connect(func(_a: EnemyAgent, state: int) -> void:
		if not seen_states.has(state):
			seen_states.append(state))
	var seen_brain: Array[StringName] = []
	agent.brain_state_changed.connect(func(_a: EnemyAgent, state: StringName) -> void:
		if not seen_brain.has(state):
			seen_brain.append(state))
	_verify(agent.perception.state == StealthState.State.UNAWARE, "WARDEN starts unaware")
	agent.receive_sound(player.global_position)
	await _frames(2)
	_verify(agent.perception.state != StealthState.State.UNAWARE, "hearing raises suspicion")
	# Facing the runner in the open must reach full alert.
	agent.rotation.y = 0.0
	await _frames(120)
	_verify(agent.perception.state == StealthState.State.ALERTED, "sight reaches UNLEASHED (%s)" % StealthState.label(agent.perception.state))
	_verify(seen_states.size() >= 2, "awareness passes through states (%s)" % [seen_states])
	await _frames(180)
	_verify(seen_brain.size() >= 2, "behaviour tree changes tactic (%s)" % [seen_brain])
	_verify(agent.brain_state != &"dead", "agent still fighting")

	# Every archetype ticks: guards, anchors, marksmen and the officer all pick a tactic.
	for archetype: EnemyArchetype in [GUNNER, MARKSMAN, OFFICER]:
		var other := await _enemy(arena, archetype, Vector3(3.0 if archetype == GUNNER else -3.0, 0.05, -4.0), 0.0)
		other.receive_squad_alert(player.global_position)
		await _frames(90)
		_verify(other.brain_state != &"idle", "%s runs a behaviour (%s)" % [archetype.display_name, other.brain_state])
	arena.queue_free()
	await get_tree().process_frame


# --- 3. A takedown resolves, kills, and drops the ID chip -----------------------------------

func _takedown_and_chip() -> void:
	var arena := _arena()
	var player := await _player(arena, Vector3(0.0, 0.05, 6.0))
	var combat := player.get_node(^"Combat") as PlayerCombat
	var officer := await _enemy(arena, OFFICER, Vector3(0.0, 0.05, 4.0), 0.0)
	officer.perception.force_state(StealthState.State.UNAWARE)
	# Behind the officer: on the +Z side while it faces -Z.
	player.global_position = officer.global_position + Vector3(0.0, 0.0, 1.2)
	player.reset_physics_interpolation()
	await _frames(6)
	var candidate := combat.takedown.candidate()
	_verify(candidate != null, "takedown prompt available behind an unaware WARDEN")
	var chips: Array[StringName] = []
	combat.id_chip_collected.connect(func(id: StringName) -> void: chips.append(id))
	var killed := [false]
	officer.died.connect(func(_a: EnemyAgent) -> void: killed[0] = true)
	var started: bool = combat.takedown.try_takedown()
	_verify(started, "takedown starts")
	await _frames(140)
	_verify(killed[0] or not officer.is_alive(), "takedown resolves into a kill")
	_verify(chips.is_empty() or chips[0] == &"captain", "chip id reports the officer's CAPTAIN clearance")
	var chip_nodes := get_tree().get_nodes_in_group(&"id_chip")
	if not chip_nodes.is_empty():
		var chip := chip_nodes[0] as Node3D
		player.global_position = chip.global_position + Vector3(0.0, -1.0, 0.6)
		await _frames(2)
		var taken := combat.takedown.try_collect_chip()
		_verify(taken == &"captain", "chip can be retrieved after the takedown (%s)" % taken)
	else:
		_verify(not chips.is_empty(), "chip retrieved during the takedown")
	arena.queue_free()
	await get_tree().process_frame


# --- 4. The AI never wedges itself in one state ---------------------------------------------

func _ai_never_stuck() -> void:
	var arena := _arena()
	var player := await _player(arena, Vector3(0.0, 0.05, 8.0))
	var squad := EnemySquad.new()
	squad.name = "SmokeSquad"
	arena.add_child(squad)
	var agents: Array[EnemyAgent] = []
	var spots := [Vector3(-4.0, 0.05, -2.0), Vector3(5.0, 0.05, -3.0), Vector3(0.0, 0.05, -7.0), Vector3(7.0, 0.05, 2.0)]
	var archetypes: Array[EnemyArchetype] = [SCOUT, SCOUT, GUNNER, MARKSMAN]
	for i in archetypes.size():
		var agent := await _enemy(arena, archetypes[i], spots[i], 0.0)
		agent.squad = squad
		squad.register(agent)
		agents.append(agent)
	for agent in agents:
		agent.receive_squad_alert(player.global_position)
	var state_log: Array[Dictionary] = []
	for agent in agents:
		var entry := {&"agent": agent, &"states": [agent.brain_state], &"last_change": 0, &"longest": 0.0}
		state_log.append(entry)
		agent.brain_state_changed.connect(func(a: EnemyAgent, state: StringName) -> void:
			for record in state_log:
				if record[&"agent"] == a:
					record[&"states"].append(state)
					record[&"last_change"] = Engine.get_physics_frames())
	var start_positions: Array[Vector3] = []
	for agent in agents:
		start_positions.append(agent.global_position)
	var last_seen: Array[StringName] = []
	for agent in agents:
		last_seen.append(agent.brain_state)
	var longest: Array[float] = []
	for agent in agents:
		longest.append(0.0)
	var frame_start := Engine.get_physics_frames()
	for frame in 540:
		await get_tree().physics_frame
		var elapsed := float(Engine.get_physics_frames() - frame_start) / 60.0
		for i in agents.size():
			var agent := agents[i]
			if not is_instance_valid(agent) or not agent.is_alive():
				continue
			if agent.brain_state != last_seen[i]:
				last_seen[i] = agent.brain_state
				longest[i] = 0.0
			else:
				longest[i] = maxf(longest[i], elapsed - float(state_log[i][&"last_change"]) / 60.0)
	var changed := 0
	for i in agents.size():
		var states: Array = state_log[i][&"states"]
		if states.size() >= 2:
			changed += 1
		var timeout: float = agents[i].archetype.state_timeout if is_instance_valid(agents[i]) else 7.0
		_verify(longest[i] <= timeout + 2.5, "%s never wedged (longest %.1fs, timeout %.1fs)" % [
			agents[i].archetype.display_name if is_instance_valid(agents[i]) else "agent", longest[i], timeout])
	_verify(changed == agents.size(), "every WARDEN re-evaluated its tactic (%d/%d)" % [changed, agents.size()])
	var moved := 0
	for i in agents.size():
		if is_instance_valid(agents[i]) and agents[i].global_position.distance_to(start_positions[i]) > 0.4:
			moved += 1
	_verify(moved >= 2, "agents reposition in cover (%d moved)" % moved)
	arena.queue_free()
	await get_tree().process_frame
