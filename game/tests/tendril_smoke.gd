## Tendril lash suite: the signature attack on the lab stage, end to end.
##
## Asserts the rules the design brief sets: the cables travel and reach only valid targets (a body in
## range, never one behind cover or past the reach), a landing shock damages and staggers, the
## current chains to a neighbour at a reduced rate, a Faraday cage refuses it with no damage, and the
## bandwidth and cooldown gates hold. It also checks the device itself — the port opens on the react,
## the wire tips arrive where the cable says they are, and the arm goes through the animation states.
##
## Run: godot --headless --path game res://tests/tendril_smoke.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const LAB := "res://scenes/test/tendril_lab.tscn"

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0
var lab: Node3D
var player: ThirdPersonCharacter
var rig: HackerRig
var lash: TendrilLash
var bundle: TendrilBundle
var sight: CyberSight


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	await _spawn()
	await _device_checks()
	await _lash_checks()
	await _chain_checks()
	await _gates_checks()
	await _faraday_checks()
	await _cover_checks()
	await _reach_checks()
	await _animation_checks()
	await _regression_checks()
	lab.queue_free()
	await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout


func _spawn() -> void:
	Hacknet.reset()
	var before := capture.snapshot()
	var packed: PackedScene = load(LAB)
	if not _check(packed != null, "load the tendril lab"):
		return
	lab = packed.instantiate() as Node3D
	lab.set("capture_mouse", false)
	add_child(lab)
	await _physics(20)
	player = lab.get("player")
	rig = lab.get("rig")
	lash = lab.get("tendril")
	sight = rig.sight if rig else null
	bundle = lash.bundle if lash else null
	_check(player != null and rig != null and lash != null, "the lab spawns the runner and the rig")
	_check(capture.snapshot() == before, "the lab spawns without errors")


# --- the device -------------------------------------------------------------------------------


func _device_checks() -> void:
	if lash == null:
		return
	if bundle == null:
		bundle = lash._resolve_bundle()
	_check(bundle != null and bundle.available(), "the port asset loads and binds to the skeleton")
	if bundle == null:
		return
	_check(bundle.strands == 4 and bundle.segments == 10,
			"the bundle carries 4 strands of 10 bones (%d/%d)" % [bundle.strands, bundle.segments])
	var hand := _bone_position("RightHand")
	var muzzle := bundle.muzzle_position()
	_check(hand != Vector3.ZERO and muzzle.distance_to(hand) < 0.55,
			"the port rides the right forearm (%.2f m from the hand)" % muzzle.distance_to(hand))
	_check(bundle.open_amount < 0.05, "the port is sealed at rest")
	_check(bundle.state == TendrilBundle.State.STOWED or bundle.state == TendrilBundle.State.WINDUP,
			"the wires are home at rest")


# --- the attack -------------------------------------------------------------------------------


func _lash_checks() -> void:
	if lash == null or bundle == null:
		return
	var near := _warden(&"near")
	var health := near.get_health()
	var before := health.health
	# Lambdas capture by value, so the signal's payload is collected into arrays, not locals.
	var contact: Array = [Vector3.ZERO]
	var latched_target: Array = [null]
	lash.latched.connect(func(target: Node3D, point: Vector3, _result: Dictionary) -> void:
		latched_target[0] = target
		contact[0] = point)
	_check(lab.call("attack", &"near"), "the lash fires at the near warden")
	_check(lash.phase == TendrilLash.Phase.WINDUP, "it winds up before the cables leave")
	_check(lash.trigger() == false and lash.last_failure == HackTypes.Failure.INTERRUPTED,
			"a second trigger during the wind-up is refused")
	await _wait(0.30)
	_check(bundle.open_amount > 0.5, "the port opens on the react (%.2f)" % bundle.open_amount)
	# wait for the contact itself rather than a fixed delay, so the read below happens while the
	# wires are live (they are home again a third of a second later)
	var frames := 0
	while latched_target[0] == null and frames < 240:
		await get_tree().physics_frame
		frames += 1
	Engine.time_scale = 1.0
	_check(latched_target[0] == near, "the cable latches onto the near warden")
	_check(health.health < before - 40.0,
			"the shock damages it through the combat system (%.0f -> %.0f)" % [before, health.health])
	_check(near.is_staggered(), "the shock staggers it")
	_check(health.health > 0.0 and near.is_alive(), "the payload is heavy, not a finisher")
	var tip := bundle.tip_of(0)
	var point: Vector3 = contact[0]
	_check(point != Vector3.ZERO and tip.distance_to(point) < 0.8,
			"the wire tips reach the contact point (%.2f m)" % tip.distance_to(point))
	await _wait(0.6)
	_check(lash.cooldown_left() > 0.0, "the cooldown starts on the landing")


func _chain_checks() -> void:
	if lash == null:
		return
	var pair := _warden(&"pair")
	var near := _warden(&"near")
	var pair_hp := pair.get_health()
	_check(pair_hp.health < pair_hp.max_health,
			"the current chains to the neighbour the wires touch (%.0f/%.0f)"
			% [pair_hp.health, pair_hp.max_health])
	var near_damage := near.get_health().max_health - near.get_health().health
	var pair_damage := pair_hp.max_health - pair_hp.health
	_check(pair_damage > 0.0 and pair_damage < near_damage * 0.75,
			"chain damage lands at a reduced rate (%.0f vs %.0f)" % [pair_damage, near_damage])


# --- gates ------------------------------------------------------------------------------------


func _gates_checks() -> void:
	if lash == null or sight == null:
		return
	_check(lash.trigger() == false, "the lash refuses a second shot on cooldown")
	_check(lash.last_failure == HackTypes.Failure.COOLING, "the refusal is COOLING")
	_check(lash.status() == "COOLING", "the HUD reads COOLING")
	_check(lash.hud_tag().begins_with("TENDRIL"), "the HUD tag carries the device name (%s)"
			% lash.hud_tag())
	var spent := sight.bandwidth
	sight.bandwidth = lash.bandwidth_cost - 1.0
	var cooling := lash.cooldown_left()
	lash._cooldown_left = 0.0
	_check(lash.trigger() == false and lash.last_failure == HackTypes.Failure.NO_BANDWIDTH,
			"a dry pool refuses the lash")
	sight.bandwidth = spent
	lash._cooldown_left = cooling
	await _wait(0.1)


func _faraday_checks() -> void:
	if lash == null:
		return
	var shielded := _warden(&"shielded")
	var health := shielded.get_health()
	var before := health.health
	var failures: Array = []
	var handler := func(reason: int) -> void: failures.append(reason)
	lash.refused.connect(handler)
	_ready_lash()
	_check(lab.call("attack", &"shielded"), "the lash fires at the caged warden")
	await _wait(1.2)
	Engine.time_scale = 1.0
	lash.refused.disconnect(handler)
	_check(failures.has(HackTypes.Failure.FARADAY), "the Faraday cage refuses the link")
	_check(absf(health.health - before) < 0.01, "the caged warden takes no shock")
	_check(lash.cooldown_left() > 0.0, "a refused link still costs the cooldown")


func _cover_checks() -> void:
	if lash == null:
		return
	var covered := _warden(&"covered")
	var health := covered.get_health()
	var before := health.health
	var grounded := [false]
	var handler := func(_point: Vector3) -> void: grounded[0] = true
	lash.grounded.connect(handler)
	_ready_lash()
	_check(lab.call("attack", &"covered"), "the lash fires at the covered warden")
	await _wait(1.2)
	Engine.time_scale = 1.0
	lash.grounded.disconnect(handler)
	_check(grounded[0], "the wire catches the cover instead of the body")
	_check(absf(health.health - before) < 0.01, "the warden behind cover takes no shock")


func _reach_checks() -> void:
	if lash == null:
		return
	var far := _warden(&"far")
	var health := far.get_health()
	var before := health.health
	var distance := far.global_position.distance_to(player.global_position)
	_check(distance > lash.reach, "the far warden is outside reach (%.1f m > %.1f m)"
			% [distance, lash.reach])
	_ready_lash()
	_check(lab.call("attack", &"far"), "the lash fires at the far warden")
	await _wait(1.3)
	Engine.time_scale = 1.0
	_check(absf(health.health - before) < 0.01, "a target past the reach takes no shock")


# --- animation and housekeeping ---------------------------------------------------------------


func _animation_checks() -> void:
	var model := _model()
	_check(model != null, "the runner is the Neuromancer and carries his animation model")
	if model == null:
		return
	var states: Array = model.call("all_states")
	for state: StringName in [&"tendril_react", &"tendril_fire", &"tendril_retract",
			&"tendril_idle"]:
		_check(states.has(state), "the tree has the %s state" % state)
	var tree := player.find_child("AnimationTree", true, false) as AnimationTree
	var path := "parameters/conditions/tendril"
	_check(tree != null and tree.get(path) != null, "the ability's tendril condition exists")
	model.call("tendril_react")
	await _physics(4)
	_check(model.call("current_state") == &"tendril_react" or model.call("is_busy"),
			"the react state plays when the device arms")
	model.call("tendril_fire")
	await _physics(4)
	_check(model.call("current_state") == &"tendril_fire", "the live hold is a held state")
	model.call("end_tendril")
	await _physics(10)
	_check(not model.get("tendriled"), "the model lets go of the device")


func _regression_checks() -> void:
	if lash == null or bundle == null:
		return
	# the device settles home, and the pool refills for the next engagement
	await _wait(1.0)
	_check(bundle.open_amount < 0.2, "the port seals after the retract (%.2f)" % bundle.open_amount)
	_check(not bundle.is_live(), "the wires are home and dark")
	_check(lash.cooldown_fraction() <= 1.0, "the cooldown fraction stays in range")
	var tip := bundle.tip_of(0)
	_check(tip.distance_to(bundle.muzzle_position()) < 0.2, "the strands collapse into the drum")


# --- helpers ----------------------------------------------------------------------------------


## Clears the cooldown so a later station can be tried on a fresh shot.
func _ready_lash() -> void:
	lash._cooldown_left = 0.0
	Engine.time_scale = 1.0
	if sight:
		sight.bandwidth = sight.bandwidth_max


func _warden(key: StringName) -> EnemyAgent:
	var wardens: Dictionary = lab.get("wardens")
	return wardens.get(key) as EnemyAgent


## The runner's animation model: whichever child of the player owns the tendril animation API.
func _model() -> Node:
	for node in player.find_children("*", "", true, false):
		if node.has_method(&"tendril_react") and node.has_method(&"all_states"):
			return node
	return null


func _bone_position(bone: String) -> Vector3:
	var skeleton := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return Vector3.ZERO
	var index := skeleton.find_bone(bone)
	if index < 0:
		return Vector3.ZERO
	return skeleton.global_transform * skeleton.get_bone_global_pose(index).origin


func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()
	Engine.time_scale = 1.0


func _physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if ok:
		print("  pass  " + label)
	else:
		failures.append(label)
		print("  FAIL  " + label)
	return ok


func _report() -> void:
	print("\nchecks: %d  failures: %d" % [checks, failures.size()])
	for failure in failures:
		print("  FAILED: %s" % failure)
	if failures.is_empty():
		print("TENDRIL SMOKE PASSED")
	else:
		print("TENDRIL SMOKE FAILED")
	get_tree().quit(0 if failures.is_empty() else 1)
