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
	await _input_checks()
	await _model_checks()
	await _lash_checks()
	await _chain_checks()
	await _gates_checks()
	await _faraday_checks()
	await _cover_checks()
	await _reach_checks()
	await _animation_checks()
	await _regression_checks()
	await _arc_checks()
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
	# The control check above fired a real shot: a station is only ever attacked from a cold device.
	await _settle_lash()
	_ready_lash()
	var near := _warden(&"near")
	var health := near.get_health()
	var before := health.health
	# Lambdas capture by value, so the signal's payload is collected into arrays, not locals.
	var contact: Array = [Vector3.ZERO]
	var latched_target: Array = [null]
	lash.latched.connect(func(target: Node3D, point: Vector3, _result: Dictionary) -> void:
		latched_target[0] = target
		contact[0] = point)
	var fired: bool = lab.call("attack", &"near")
	_check(fired, "the lash fires at the near warden (failure %d)" % lash.last_failure)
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
	# A shell covers the neighbours the wires wrap, not only the body they are aimed at.
	var cage := FaradayZone.new()
	cage.name = "ChainCage"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 2.4, 1.8)
	shape.shape = box
	cage.add_child(shape)
	lab.add_child(cage)
	cage.global_position = pair.global_position + Vector3(0.0, 1.2, 0.0)
	await get_tree().physics_frame
	var caged_before := pair_hp.health
	lash._chain(near, QuickhackEffects.centre(near))
	_check(absf(pair_hp.health - caged_before) < 0.01,
			"a Faraday cage stops the current wrapping a neighbour")
	cage.queue_free()
	await get_tree().physics_frame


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
	var spent_before := sight.bandwidth if sight else 0.0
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
	var after_refusal := sight.bandwidth if sight else spent_before
	_check(sight == null or after_refusal >= spent_before - 0.5,
			"a refused link costs no bandwidth (%.1f -> %.1f)" % [spent_before, after_refusal])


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
	var grounded := [false]
	var handler := func(_point: Vector3) -> void: grounded[0] = true
	lash.grounded.connect(handler)
	_ready_lash()
	# Aimed at the far warden the wire catches one of the nearer bodies first (every level line
	# through the stage crosses one), so the reach case is shot down a line with nothing on it.
	_check(lab.call("attack_point", Vector3(0.0, 6.0, -8.0)),
			"the lash fires past its reach down a clear line")
	await _wait(1.4)
	Engine.time_scale = 1.0
	lash.grounded.disconnect(handler)
	_check(absf(health.health - before) < 0.01, "a target past the reach takes no shock")
	_check(grounded[0], "the cable falls short of the reach and grounds")


# --- the control ------------------------------------------------------------------------------


## The brief's control has to be reachable in play: the action exists, no other action already owns
## its key or its pad button, and a real press fires the lash through the rig.
func _input_checks() -> void:
	HackInput.ensure()
	if lash == null:
		return
	_check(InputMap.has_action(&"tendril_lash"), "the lash has an input action")
	var keys: Array = []
	var pads: Array = []
	for event in InputMap.action_get_events(&"tendril_lash"):
		if event is InputEventKey:
			keys.append((event as InputEventKey).physical_keycode)
		elif event is InputEventJoypadButton:
			pads.append((event as InputEventJoypadButton).button_index)
	_check(not keys.is_empty(), "the lash has a keyboard binding")
	_check(not pads.is_empty(), "the lash has a pad binding")
	var clashes: Array = []
	for other in InputMap.get_actions():
		if other == &"tendril_lash" or String(other).begins_with("ui_"):
			continue
		for event in InputMap.action_get_events(other):
			if event is InputEventKey and keys.has((event as InputEventKey).physical_keycode):
				clashes.append("%s/%s" % [OS.get_keycode_string(
						(event as InputEventKey).physical_keycode), other])
			elif event is InputEventJoypadButton and pads.has(
					(event as InputEventJoypadButton).button_index):
				clashes.append("pad%d/%s" % [(event as InputEventJoypadButton).button_index, other])
	_check(clashes.is_empty(), "no other action owns the lash's bindings (%s)"
			% ", ".join(clashes))
	_check(HackInput.keycap(&"tendril_lash") != String(&"tendril_lash").to_upper(),
			"the HUD keycap names the real control (%s)" % HackInput.keycap(&"tendril_lash"))
	# A press on the action has to reach the ability: this is the path that shipped broken. The lab
	# turns the rig's own input off (nothing has the keyboard in a headless run), so it comes back on
	# for this check and off again afterwards.
	var auto_run: bool = rig.auto_run
	rig.auto_run = true
	_ready_lash()
	Input.action_press(&"tendril_lash")
	await _physics(3)
	Input.action_release(&"tendril_lash")
	_check(lash.busy(), "a lash press reaches the ability through the rig")
	rig.auto_run = auto_run
	await _settle_lash()


# --- the arm -----------------------------------------------------------------------------------


## The ability drives the runner's own arm: it resolves the model itself (the rig's `model_root` is
## a container, not the model) and walks the react, the live hold, the recoil and the stowed idle.
func _model_checks() -> void:
	var model := _model()
	_check(model != null, "the runner carries the Neuromancer model")
	if model == null or lash == null:
		return
	await _settle_lash()
	model.call("end_tendril")
	await _await_free(model, 180)
	lash._model(&"react")
	await _physics(4)
	_check(bool(model.get("tendriled")), "the ability resolves the model and arms it")
	var reacted := await _await_state(model, &"tendril_react", 60)
	_check(reacted, "the react clip plays from the ability (got %s)" % model.call("current_state"))
	lash._model(&"fire")
	var held := await _await_state(model, &"tendril_fire", 60)
	_check(held, "the live hold follows the react (got %s)" % model.call("current_state"))
	lash._model(&"retract")
	await _physics(4)
	_check(not bool(model.get("tendriled")) and bool(model.get("tendril_stowed")),
			"the recoil hands the arm back to the stowed idle")
	var idle := await _await_state(model, &"tendril_idle", 120)
	_check(idle, "the stowed idle holds the arm (got %s)" % model.call("current_state"))
	await _wait(float(model.get("tendril_idle_seconds")) + 0.4)
	_check(model.call("current_state") != &"tendril_idle",
			"the idle gives the device back on its own (got %s)" % model.call("current_state"))


# --- animation and housekeeping ---------------------------------------------------------------


func _animation_checks() -> void:
	# Nothing else may drive the arm while this checks the beats on its own: a live shot would land
	# its own react/fire calls in the middle of the sequence.
	await _settle_lash()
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
	await _await_free(model, 180)
	model.call("tendril_react")
	var reacted := await _await_state(model, &"tendril_react", 60)
	_check(reacted, "the react state plays when the device arms (got %s)"
			% model.call("current_state"))
	model.call("tendril_fire")
	var held := await _await_state(model, &"tendril_fire", 60)
	_check(held, "the live hold is a held state (got %s)" % model.call("current_state"))
	model.call("end_tendril")
	await _physics(10)
	_check(not model.get("tendriled"), "the model lets go of the device")


func _regression_checks() -> void:
	if lash == null or bundle == null:
		return
	# Every way a cast can end hands the arm back: a grounded wire and a refused link used to leave
	# the runner running around with the port open and the arm out in the live hold. Both are real
	# casts, so the model is genuinely armed before the ending has to let go of it.
	var model := _model()
	if model:
		await _settle_lash()
		_ready_lash()
		_check(lab.call("attack_point", Vector3(0.0, 6.0, -8.0)),
				"a clear-line shot fires for the arm check")
		await _settle_lash()
		_check(not bool(model.get("tendriled")),
				"a grounded wire hands the arm back (state %s)" % model.call("current_state"))
		_ready_lash()
		_check(lab.call("attack", &"shielded"), "a caged shot fires for the arm check")
		await _settle_lash()
		_check(not bool(model.get("tendriled")),
				"a refused link hands the arm back (state %s)" % model.call("current_state"))
		_ready_lash()
	# the device settles home, and the pool refills for the next engagement
	await _wait(1.0)
	_check(bundle.open_amount < 0.2, "the port seals after the retract (%.2f)" % bundle.open_amount)
	_check(not bundle.is_live(), "the wires are home and dark")
	lash._cooldown_left = 0.0
	_check(lash.cooldown_fraction() <= 0.01, "the HUD ring is empty when it is ready (%.2f)"
			% lash.cooldown_fraction())
	lash._cooldown_left = lash.cooldown * 0.5
	_check(absf(lash.cooldown_fraction() - 0.5) < 0.01,
			"the HUD ring tracks the cooldown (%.2f)" % lash.cooldown_fraction())
	lash._cooldown_left = 0.0
	var near := _warden(&"near")
	# The posture stagger already holds a warden for 1.5 s, so the read has to be longer than that to
	# prove the lash's own stun landed.
	_check(near.has_method(&"stun") and near.stun_left() >= lash.stun_seconds - 0.05,
			"the shock's stun lands on a real warden (%.2f s, lash says %.2f)"
			% [near.stun_left(), lash.stun_seconds])
	var tip := bundle.tip_of(0)
	_check(tip.distance_to(bundle.muzzle_position()) < 0.2, "the strands collapse into the drum")


# --- the heat layer's arc flare ----------------------------------------------------------------

## Every way a lash can land leaves a flare in the thermal picture, and none of them may log.
##
## On the shipped tree a ground hit called the imager on a node outside the tree and raised
## `Condition "!is_inside_tree()" is true` once per hit — the campaign logged it whenever the
## Neuromancer's wire met the deck. A live visor is attached here so the three strikes go through the
## path the campaign takes, and the console is compared before and after.
func _arc_checks() -> void:
	if lash == null or player == null:
		return
	var visor := VisionRig.new()
	visor.name = "VisionRig"
	player.add_child(visor)
	await _physics(6)
	_check(visor.thermal != null and visor.thermal.is_inside_tree(),
			"the lab runner carries a visor, live in the tree")
	visor.set_mode(VisionTypes.Mode.THERMAL)
	await _physics(4)
	var before := capture.snapshot()
	# On the deck: a wire that meets the floor.
	var flares := visor.thermal.sources.size()
	_ready_lash()
	_check(lab.call("attack_point", Vector3(0.0, 0.0, -6.0)), "a strike on the ground fires")
	await _settle_lash()
	_check(visor.thermal.sources.size() > flares, "the ground strike leaves a flare on the heat layer")
	# On a wall: the cover block, which is geometry and not a body.
	_ready_lash()
	_check(lab.call("attack_point", Vector3(6.6, 1.2, -2.2)), "a strike on a wall fires")
	await _settle_lash()
	# On an enemy: the near station's WARDEN.
	_ready_lash()
	_check(lab.call("attack", &"near"), "a strike on an enemy fires")
	await _settle_lash()
	var after := capture.snapshot()
	_check(after.x == before.x,
			"a ground, wall and enemy strike raise no engine errors (%d new)" % (after.x - before.x))
	_check(after.y == before.y,
			"a ground, wall and enemy strike raise no engine warnings (%d new)" % (after.y - before.y))
	# The callee's own guard: an imager that was never attached declines a flare instead of building
	# one with no world to place it in.
	var detached := ThermalView.new()
	detached.flash_arc(Vector3.ZERO, 1.0)
	_check(detached.get_child_count() == 0, "a detached imager declines a flare")
	detached.free()
	var guarded := capture.snapshot()
	_check(guarded.x == before.x and guarded.y == before.y,
			"the detached flare raises nothing either (%d/%d)" % [guarded.x - before.x, guarded.y - before.y])
	visor.set_mode(VisionTypes.Mode.NONE)
	await _physics(2)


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


## Waits for the attack to finish and come home, so the next station starts from a clean device.
func _settle_lash() -> void:
	var frames := 0
	while lash and lash.phase != TendrilLash.Phase.READY and frames < 300:
		await get_tree().physics_frame
		frames += 1
	Engine.time_scale = 1.0
	await _physics(2)


## Waits for any one-shot to finish: the `animation_finished` of the previous clip would otherwise
## clear the beat that was just requested.
func _await_free(model: Node, frames: int) -> void:
	for i in frames:
		if not bool(model.call("is_busy")):
			return
		await get_tree().physics_frame


## Waits for the tree to actually reach a state: a crossfade out of a held loop takes a few frames.
func _await_state(model: Node, wanted: StringName, frames: int) -> bool:
	for i in frames:
		if model.call("current_state") == wanted:
			return true
		await get_tree().physics_frame
	return model.call("current_state") == wanted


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
