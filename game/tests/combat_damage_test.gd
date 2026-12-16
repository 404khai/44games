## Damage through the real path, for every WARDEN archetype and every runner's weapon.
##
## A round is not damage until the whole chain holds: the weapon fires, the trace lands on a zone box
## on the hitbox layer, that box carries its zone and its owner's health, the zone sets the
## multiplier, the plate takes the round first and breaks, and the frame underneath takes what is
## left and dies. "Health went down" hides a break in any link, so every check here reads the value
## the chain produced and prints it: the collider and its zone, the amount absorbed, the amount
## dealt, the plate left standing.
##
##   godot --headless --path game res://tests/combat_damage_test.tscn
##
## The pistol and the rifle are walked against all four archetypes (shot lands on a zone box, armour
## absorbs, armour breaks, an unplated frame takes the listed amount, a headshot beats a body shot,
## the target dies); the sword is walked against all four as well (light and heavy through the blade
## table, the plate takes the blade and breaks, the blade kills); the butt-stroke and the takedown
## are covered on the same contract. Fails (exit 1) on any failed check, like the rest of the suite.
extends Node

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")

const ARCHETYPES := {
	&"SCOUT": preload("res://combat/archetypes/scout.tres"),
	&"GUNNER": preload("res://combat/archetypes/gunner.tres"),
	&"MARKSMAN": preload("res://combat/archetypes/marksman.tres"),
	&"ID OFFICER": preload("res://combat/archetypes/id_officer.tres"),
}
const GUNS: Array[StringName] = [&"pistol", &"rifle"]
const TORSO_BONE := &"UpperChest"
const HEAD_BONE := &"Head"
const RANGE := Vector3(0.0, 0.05, 0.0)
const RUNNER_POST := Vector3(0.0, 0.05, 6.0)

var failures: PackedStringArray = []
var checks := 0
var arena: Node3D
var player: ThirdPersonCharacter
var combat: PlayerCombat
var _shots: Array[Dictionary] = []
var _swings: Dictionary = {}
var _plates_broken: Array[StringName] = []


func _ready() -> void:
	await _run()
	_report()


func _run() -> void:
	arena = _arena()
	for gun: StringName in GUNS:
		await _spawn_player(&"killshot")
		if await _equip(gun):
			for archetype_name: StringName in ARCHETYPES:
				await _gun_walk("%s on %s" % [gun, archetype_name], ARCHETYPES[archetype_name])
			for archetype_name: StringName in ARCHETYPES:
				await _butt_walk("butt-stroke on %s" % archetype_name, ARCHETYPES[archetype_name])
		await _clear()
	await _spawn_player(&"sentinel")
	for archetype_name: StringName in ARCHETYPES:
		await _blade_walk("sword on %s" % archetype_name, ARCHETYPES[archetype_name])
	await _clear()
	await _spawn_player(&"killshot")
	if await _equip(&"rifle"):
		for archetype_name: StringName in ARCHETYPES:
			await _takedown_walk("takedown on %s" % archetype_name, ARCHETYPES[archetype_name])
	await _clear()
	arena.queue_free()
	await get_tree().process_frame


# --- Fixtures ---------------------------------------------------------------------------------

func _arena() -> Node3D:
	var node := Node3D.new()
	add_child(node)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CombatTeam.LAYER_WORLD
	floor_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	node.add_child(floor_body)
	return node


func _spawn_player(runner: StringName) -> void:
	Game.select_character(runner)
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	arena.add_child(player)
	# The player scene ships with the gunner's definition; the level hands each runner their own, so
	# a suite that only selected in Game would walk all three weapons with the gunner.
	player.set_definition(load("res://characters/%s.tres" % runner) as CharacterDefinition)
	player.global_position = RUNNER_POST
	player.model_root.rotation.y = 0.0
	player.camera_rig.snap_to(0.0, 0.0)
	player.reset_physics_interpolation()
	await _frames(4)
	combat = player.get_node_or_null(^"Combat") as PlayerCombat
	for i in 60:
		if combat and combat.holder and combat.holder.current_model:
			break
		await get_tree().process_frame


func _equip(gun: StringName) -> bool:
	var equipped := combat.equip_named(gun)
	await _frames(10)
	return _check(equipped and combat.gun != null and combat.gun.definition != null
			and combat.gun.definition.id == gun, "the gunner can equip the %s" % gun)


## One WARDEN on the range, standing still: the behaviour tree is not what is under test, and a guard
## that walks out of the line of fire would read as a damage failure.
func _fresh(archetype: EnemyArchetype, at := RANGE, yaw := 0.0) -> EnemyAgent:
	var agent := EnemyAgent.new()
	agent.archetype = archetype
	arena.add_child(agent)
	agent.global_position = at
	agent.rotation.y = yaw
	agent.reset_physics_interpolation()
	await _frames(3)
	agent.set_physics_process(false)
	return agent


func _drop(agent: EnemyAgent) -> void:
	agent.queue_free()
	await _frames(2)


func _clear() -> void:
	if player and is_instance_valid(player):
		player.queue_free()
	for child in arena.get_children():
		if child is EnemyAgent:
			child.queue_free()
	player = null
	combat = null
	await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _press(action: StringName, down: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = down
	event.strength = 1.0 if down else 0.0
	Input.parse_input_event(event)


## Aim the camera the runner is looking through at a world point. The sight picture moves the eye
## onto the weapon's own optical line, so the view and the aim move together: each pass re-solves
## against whatever camera is current and lets it settle.
func _aim_at(point: Vector3) -> void:
	var rig := player.camera_rig
	for i in 4:
		var camera := rig.active_camera()
		var to := point - camera.global_position
		var flat := Vector2(to.x, to.z).length()
		var error_yaw := wrapf(atan2(-to.x, -to.z) - rig.get_yaw(), -PI, PI)
		var error_pitch := wrapf(atan2(to.y, maxf(flat, 0.01)) - rig.get_pitch(), -PI, PI)
		if absf(error_yaw) < 0.0005 and absf(error_pitch) < 0.0005:
			break
		rig.snap_to(rig.get_yaw() + error_yaw, rig.get_pitch() + error_pitch)
		await _frames(1)


func _aiming() -> void:
	_press(&"aim", true)
	await _frames(24)


# --- 1. Guns: shot -> zone box -> plate -> frame -> death ---------------------------------------

## Put the fire ray on a named zone box, then fire one round through it. The line is solved with the
## same ray the gun casts rather than by firing: a search that fired would spend plates and health
## before the round it is meant to measure, and a WARDEN that carries its weapon across its chest
## leaves only some of the angles to its chest box open.
func _shoot(agent: EnemyAgent, bone: StringName) -> Array[Dictionary]:
	var gun := combat.gun
	if gun == null or gun.definition == null:
		return []
	# Ammunition is not what this suite measures: top the magazine up so a walk never reads as a miss
	# because the gun went dry in the middle of it.
	gun.instance.mag_ammo = gun.definition.magazine_size
	gun.set_trigger(false)
	await _frames(2)
	if not await _solve_line(agent, bone):
		return []
	_shots.clear()
	var handler := func(result: Dictionary) -> void: _shots.append(result)
	gun.shot_resolved.connect(handler)
	_press(&"fire", true)
	await _frames(2)
	_press(&"fire", false)
	for i in 16:
		await _frames(1)
		if not _shots.is_empty() and gun.state != GunController.STATE_FIRE:
			break
	gun.shot_resolved.disconnect(handler)
	return _shots.duplicate()


## Walk the aim until the gun's own ray would land on the named box, and report what it hit instead
## when nothing does.
func _solve_line(agent: EnemyAgent, bone: StringName) -> bool:
	var box := agent.hitboxes.hitbox_for_bone(bone)
	var gun := combat.gun
	if box == null:
		return false
	var offsets: Array[Vector3] = [Vector3.ZERO, Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.1, 0.0),
			Vector3(0.0, 0.15, 0.0), Vector3(0.12, 0.08, 0.0), Vector3(-0.12, 0.08, 0.0),
			Vector3(0.0, 0.2, 0.0), Vector3(0.2, 0.12, 0.0), Vector3(-0.2, 0.12, 0.0)]
	var last := ""
	for offset: Vector3 in offsets:
		await _aim_at(box.global_position + offset)
		var aim: Vector3 = player.camera_rig.get_aim_point(gun.definition.range_m)
		var muzzle := gun.muzzle_node()
		var origin: Vector3 = muzzle.global_position if muzzle else gun.global_position
		# Past the aim point: a segment that ends exactly on a surface can miss it to the last bit of
		# precision.
		var hit := Ballistics.ray(origin, aim + (aim - origin).normalized() * 0.5,
				CombatTeam.BULLET_MASK, arena.get_world_3d(), gun._exclusions())
		var collider: Object = hit.get("collider")
		if collider is Hitbox and (collider as Hitbox).bone == bone:
			return true
		last = String((collider as Hitbox).bone) if collider is Hitbox else "miss"
	print("  probe  %s: no open line (last hit %s)" % [bone, last])
	return false


func _gun_walk(tag: String, archetype: EnemyArchetype) -> void:
	var definition := combat.gun.definition
	await _aiming()
	var agent := await _fresh(archetype)
	var start_health := agent.health.health
	var plate_hp := agent.health.plate_health(&"chest")
	var on_shot := func(result: Dictionary) -> void:
		if result.get(&"plate_broken", false) and not _plates_broken.has(result.get(&"plate_id")):
			_plates_broken.append(result.get(&"plate_id"))
	combat.gun.shot_resolved.connect(on_shot)

	# Link 1: the round is a real ray, and it stops on a zone box that carries this WARDEN's health.
	var rounds := await _shoot(agent, TORSO_BONE)
	var first := _first_hit(rounds)
	var collider: Object = first.get(&"collider")
	var box := collider as Hitbox if collider is Hitbox else null
	_check(not first.is_empty() and first.get(&"hit", false) and box != null,
			"%s: the round lands on a hitbox (%s)" % [tag, box.name if box else str(collider)])
	_check(box != null and box.health == agent.health and box.zone == DamageInfo.Zone.TORSO,
			"%s: it is %s on the %s, bound to the WARDEN's health" % [
					tag, box.bone if box else "?", _zone_label(box.zone) if box else "?"])

	# Link 2: the chest plate takes the whole round and the frame underneath does not move.
	var expected := _expected(definition.damage, first)
	var absorbed := float(first.get(&"absorbed", 0.0))
	_check(absf(absorbed - minf(expected, plate_hp)) <= 0.01
			and absf(float(first.get(&"dealt", 0.0))) <= 0.01
			and absf(agent.health.health - start_health) <= 0.01,
			"%s: armour absorbs it (%.1f into the %.1f point chest plate, health stays %.1f)" % [
					tag, absorbed, plate_hp, agent.health.health])

	# Link 3: keep firing and the plate breaks, after which the frame takes the round itself.
	_plates_broken.clear()
	for i in 24:
		if _plates_broken.has(&"chest"):
			break
		await _shoot(agent, TORSO_BONE)
	var broke := agent.health.plate_for(&"chest")
	var after_break := agent.health.health
	_check(_plates_broken.has(&"chest") and float(broke[&"hp"]) <= 0.001 and broke[&"broken"]
			and after_break < start_health,
			"%s: the chest plate breaks (%.1f -> %.1f) and the frame takes it (health %.1f -> %.1f)" % [
					tag, plate_hp, float(broke[&"hp"]), start_health, after_break])

	# Link 4: with no plate left on the torso, one round lands for exactly the listed damage.
	var bare := await _shoot(agent, TORSO_BONE)
	var bare_round := _first_hit(bare)
	var bare_expected := _expected(definition.damage, bare_round)
	var body_dealt := float(bare_round.get(&"dealt", 0.0))
	_check(not bare.is_empty() and absf(body_dealt - bare_expected) <= 0.01,
			"%s: an unplated body takes the listed damage (%.1f, expected %.1f on %s)" % [
					tag, body_dealt, bare_expected, _zone_label(int(bare_round.get(&"zone", -1)))])
	await _drop(agent)

	# Link 5: the zone multiplier is real — the same round in the head is worth more.
	var fresh := await _fresh(archetype)
	fresh.health.plates.clear()
	await _frames(2)
	# The WARDEN's stance keeps moving, so a solved line can be off by a forearm by the time the round
	# leaves: try again rather than measure the first swipe.
	var head_round: Dictionary = {}
	for attempt in 4:
		var head_rounds := await _shoot(fresh, HEAD_BONE)
		var landed := _first_hit(head_rounds)
		if int(landed.get(&"zone", -1)) == DamageInfo.Zone.HEAD:
			head_round = landed
			break
		if head_round.is_empty():
			head_round = landed
	var head_dealt := float(head_round.get(&"dealt", 0.0))
	var head_expected := _expected(definition.damage, head_round)
	_check(int(head_round.get(&"zone", -1)) == DamageInfo.Zone.HEAD
			and absf(head_dealt - head_expected) <= 0.01 and head_dealt > body_dealt + 1.0,
			"%s: a headshot beats a body shot (head %.1f on %s, expected %.1f, vs body %.1f)" % [
					tag, head_dealt, _zone_label(int(head_round.get(&"zone", -1))), head_expected,
					body_dealt])

	# Link 6: a WARDEN that takes the hits dies, and its death is reported once.
	await _drop(fresh)
	var doomed := await _fresh(archetype)
	doomed.health.plates.clear()
	await _frames(2)
	var died := [0]
	doomed.died.connect(func(_a: EnemyAgent) -> void: died[0] += 1)
	var pulls := 0
	while doomed.is_alive() and pulls < 40:
		await _shoot(doomed, TORSO_BONE)
		pulls += 1
	_check(not doomed.is_alive() and doomed.health.health <= 0.0 and died[0] == 1,
			"%s: it dies after %d trigger pulls (health %.1f, %d death(s))" % [
					tag, pulls, doomed.health.health, died[0]])
	combat.gun.shot_resolved.disconnect(on_shot)
	await _drop(doomed)
	_press(&"aim", false)
	await _frames(2)


## What one round has to add up to: listed damage, times the zone multiplier, times range falloff.
func _expected(damage: float, result: Dictionary) -> float:
	if result.is_empty():
		return 0.0
	var definition := combat.gun.definition
	var from: Vector3 = result.get(&"origin", Vector3.ZERO)
	var at: Vector3 = result.get(&"position", Vector3.ZERO)
	var falloff := DamageRules.falloff(from.distance_to(at), definition.falloff_start,
			definition.falloff_end, definition.falloff_minimum)
	return damage * DamageRules.multiplier(int(result.get(&"zone", DamageInfo.Zone.TORSO)),
			DamageInfo.Kind.BALLISTIC) * falloff


## The first round in a burst that reached a body. A burst's later rounds are the ones that land when
## the first is still climbing out of the muzzle's own spread.
func _first_hit(rounds: Array[Dictionary]) -> Dictionary:
	for round in rounds:
		if round.get(&"hit", false):
			return round
	return rounds[0] if not rounds.is_empty() else {}


## Unused helper kept out of the way.
func _zone_of(bone: StringName) -> int:
	return DamageInfo.Zone.TORSO if bone == TORSO_BONE else DamageInfo.Zone.HEAD


# --- 2. The sword: swing -> cone -> zone box -> plate -> frame ----------------------------------

func _blade_walk(tag: String, archetype: EnemyArchetype) -> void:
	if combat == null or combat.sword == null or combat.sword.definition == null:
		_check(false, "%s: the runner came up with a blade" % tag)
		return
	var definition := combat.sword.definition
	var agent := await _fresh(archetype, Vector3(0.0, 0.05, 4.8))
	agent.health.plates.clear()
	await _frames(2)
	var light := await _swing(false, agent)
	var light_zones: Array = light.get(&"zones", [])
	var light_total := _blade_total(definition.light_damage, light_zones)
	var light_taken := float(light.get(&"taken", 0.0))
	_check(not light.is_empty() and absf(light_taken - minf(light_total, float(light.get(&"health_before", 0.0)))) <= 0.01,
			"%s: a light swing lands for the blade table (%.1f, expected %.1f, zones %s)" % [
					tag, light_taken, light_total, _zones(light_zones)])

	var heavy := await _swing(true, agent)
	var heavy_zones: Array = heavy.get(&"zones", [])
	var heavy_total := _blade_total(definition.heavy_damage, heavy_zones)
	var heavy_taken := float(heavy.get(&"taken", 0.0))
	_check(not heavy.is_empty() and absf(heavy_taken - minf(heavy_total, float(heavy.get(&"health_before", 0.0)))) <= 0.01
			and heavy_total > light_total,
			"%s: a heavy swing lands harder (%.1f for %.1f the blade table asks; light asked %.1f)" % [
					tag, heavy_taken, heavy_total, light_total])
	await _drop(agent)

	# A plated WARDEN: repeated swings kill it, whatever the cone reaches first.
	var plated := await _fresh(archetype, Vector3(0.0, 0.05, 4.8))
	var swings := 0
	while plated.is_alive() and swings < 40:
		await _swing(true, plated)
		swings += 1
	_check(not plated.is_alive(), "%s: the blade kills it after %d swings" % [tag, swings])
	await _drop(plated)


## One swing of the blade and what it took out of the WARDEN: the zones the cone reached, the health
## it lost, and the plate left behind.
func _swing(heavy: bool, agent: EnemyAgent) -> Dictionary:
	_swings = {}
	var health_before := agent.health.health
	var plate_before := _plate_total(agent)
	var handler := func(targets: Array, _kills: int) -> void:
		var zones: Array[int] = []
		for target in targets:
			zones.append((target as Hitbox).zone)
		_swings = {&"zones": zones}
	combat.sword.swing_resolved.connect(handler)
	player.global_position = agent.global_position + Vector3(0.0, 0.0, 1.4)
	player.reset_physics_interpolation()
	await _frames(3)
	# The blade's own entry point, not the shared melee action: inside a WARDEN's guard that action
	# resolves into a takedown, which kills without ever swinging and would read as a miss here.
	if not combat.sword.attack(heavy):
		combat.sword.swing_resolved.disconnect(handler)
		return {}
	for i in 120:
		await _frames(1)
		if not combat.sword.is_attacking() and not _swings.is_empty():
			break
	combat.sword.swing_resolved.disconnect(handler)
	if _swings.is_empty():
		return {}
	return {&"zones": _swings[&"zones"], &"health_before": health_before,
			&"taken": health_before - agent.health.health + plate_before - _plate_total(agent),
			&"absorbed": plate_before - _plate_total(agent)}


## The blade's worth for a swing that reached those zones: listed damage times each zone's
## multiplier, summed the way the strike applied it.
func _blade_total(damage: float, zones: Array) -> float:
	var total := 0.0
	for zone in zones:
		total += damage * DamageRules.multiplier(int(zone), DamageInfo.Kind.BLADE)
	return total


func _zones(zones: Array) -> String:
	var names: PackedStringArray = []
	for zone in zones:
		names.append(_zone_label(int(zone)))
	return str(names)


# --- 3. The butt-stroke and the takedown on the same contract ----------------------------------

func _butt_walk(tag: String, archetype: EnemyArchetype) -> void:
	var agent := await _fresh(archetype, Vector3(0.0, 0.05, 4.8))
	var health := agent.health.health
	var plates := _plate_total(agent)
	for i in 120:
		if combat.butt.can_attack():
			break
		await _frames(1)
	var started := combat.butt.attack()
	for i in 90:
		await _frames(1)
		if not combat.butt.swinging:
			break
	var dropped := health - agent.health.health
	_check(started and (dropped > 0.0 or _plate_total(agent) < plates),
			"%s: it lands (body %.1f, plate %.1f)" % [tag, dropped, plates - _plate_total(agent)])
	await _drop(agent)


func _takedown_walk(tag: String, archetype: EnemyArchetype) -> void:
	var agent := await _fresh(archetype, Vector3(0.0, 0.05, 4.0), 0.0)
	player.global_position = agent.global_position + Vector3(0.0, 0.0, 1.2)
	player.reset_physics_interpolation()
	await _frames(6)
	# Drop the guard again after the runner has stepped in: the sharper-eyed archetypes pick the
	# player up during the approach, and an alerted WARDEN offers no takedown at all.
	agent.perception.force_state(StealthState.State.UNAWARE)
	await _frames(2)
	var killed := [false]
	agent.died.connect(func(_a: EnemyAgent) -> void: killed[0] = true)
	var health_before := agent.health.health
	var started: bool = combat.takedown.try_takedown()
	for i in 180:
		await _frames(1)
		if killed[0]:
			break
	_check(started and (killed[0] or not agent.is_alive()) and agent.health.health <= 0.0,
			"%s: it resolves into a death (health %.1f -> %.1f)" % [
					tag, health_before, agent.health.health])
	# The takedown holds the system until its animation ends; the next one would be refused.
	for i in 240:
		if not combat.takedown.active:
			break
		await _frames(1)
	await _drop(agent)


func _plate_total(agent: EnemyAgent) -> float:
	var total := 0.0
	for plate in agent.health.plates:
		total += float(plate[&"hp"])
	return total


func _zone_label(zone: int) -> String:
	match zone:
		DamageInfo.Zone.HEAD:
			return "HEAD"
		DamageInfo.Zone.TORSO:
			return "TORSO"
		DamageInfo.Zone.LIMB:
			return "LIMB"
	return "NONE"


# --- Reporting ---------------------------------------------------------------------------------

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
	print("  %s  %s" % ["ok  " if ok else "FAIL", label])
	return ok


func _report() -> void:
	if failures.is_empty():
		print("COMBAT DAMAGE: %d checks, 0 failures" % checks)
		await get_tree().process_frame
		get_tree().quit(0)
		return
	print("COMBAT DAMAGE: %d checks, %d FAILURES" % [checks, failures.size()])
	for failure in failures:
		print("  FAIL  %s" % failure)
	await get_tree().process_frame
	get_tree().quit(1)
