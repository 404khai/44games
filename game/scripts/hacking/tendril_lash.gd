## The Neuromancer's signature attack: the tendril lash.
##
## A heavy cyber ability. The right forearm opens, winds up (a beat the target can see and the runner
## cannot cancel for free), then fires a bundle of live cables that *travel* — a real cable with a
## tip that is swept forward every physics step — and latch onto the first valid thing they touch.
## On contact the wires discharge: shock damage through the combat damage system, a stagger and a
## short stun, then the current chains into up to two enemies whose bodies the wires are touching.
##
## It is priced like the rest of the deck: bandwidth out of the cyber sight's shared pool, a long
## cooldown, and a wind-up in which the runner is slow and can be interrupted. A Faraday zone stops
## the cable dead, and a shielded target shrugs it off — both with a visible failure, never a silent
## miss.
##
##	var lash := TendrilLash.new()
##	add_child(lash)
##	lash.bind(player, sight)        # sight supplies the bandwidth pool; both are optional
##	lash.trigger()
##
## Everything it touches is duck-typed (docs/hacking-contracts.md §3): damage goes through
## `QuickhackEffects` or the combat `HealthComponent`, stun through whichever method the actor has.
class_name TendrilLash
extends Node3D

enum Phase { READY, WINDUP, TRAVEL, CONTACT, RETRACT }

signal fired(target: Node3D)
signal latched(target: Node3D, point: Vector3, result: Dictionary)
signal chained(target: Node3D, damage: float)
signal grounded(point: Vector3)
signal refused(reason: int)
signal phase_changed(phase: Phase)
signal cooldown_changed(fraction: float, ready: bool)

## Bandwidth taken from the cyber sight's pool on the trigger.
@export var bandwidth_cost := 26.0
## Seconds before it can be triggered again.
@export var cooldown := 7.5
## Telegraph: the port opens and whines for this long before the cables leave.
@export var windup_seconds := 0.55
## Metres the cable can travel from the muzzle.
@export var reach := 9.0
## Metres per second the tip travels. A cable, not a hitscan: the player sees it cross the gap.
@export var cable_speed := 19.0
## Seconds the wires stay live on a target before they reel in.
@export var contact_seconds := 0.22
## Seconds the wires take to come home.
@export var retract_seconds := 0.30
## Shock payload on the first target.
@export var damage := 58.0
## Posture damage on top of it: a landed shock breaks a WARDEN's balance outright, which is the
## stagger the brief asks for, and is why the payload reads as "dangerous gadget" not "gunshot".
@export var stagger := 115.0
## Seconds the target is stunned.
@export var stun_seconds := 1.9
## How close the cable has to pass to the middle of an enemy to catch it.
@export var latch_radius := 0.45
## Chains: the wires touch the target's neighbours and shock them too, at a reduced rate.
@export var chain_count := 2
@export var chain_radius := 2.8
@export var chain_damage_scale := 0.45
@export var chain_stun_scale := 0.5
## Soft aim assist: an enemy inside this cone off the aim line gets the cable bent onto it.
@export var assist_degrees := 9.0
## Counter-intrusion weight for the sector's trace, like a quickhack's.
@export var trace := 0.12
## Camera kick and hitstop on a landing shock.
@export var kick := 0.85
@export var hitstop := 0.05
## Runner speed while the device is out (metres per second).
@export var strike_speed := 1.5
## The drooping arc of the charge as the port opens: how far the muzzle pre-arcing reads.
@export var telegraph_arcs := 3

const DAMAGE_METHODS: Array[StringName] = [&"apply_damage", &"take_damage", &"damage"]
const STUN_METHODS: Array[StringName] = [&"stun", &"stagger", &"apply_stun"]
## 1 world + 4 enemies + 16 hitboxes + 32 cover: what the wire can catch on.
const SOLID_MASK := 1 | 4 | 16 | 32

var phase: Phase = Phase.READY
var player: Node3D
var sight: CyberSight
var bundle: TendrilBundle
var last_failure := HackTypes.Failure.NONE

var _cooldown_left := 0.0
var _timer := 0.0
var _tip := Vector3.ZERO
var _dir := Vector3.FORWARD
var _assist: Node3D
var _target: Node3D
var _contact_point := Vector3.ZERO
var _travelled := 0.0
var _arcs: ElecStrand
var _space: PhysicsDirectSpaceState3D
var _discharge_count := 0
var _last_tenths := -1
var _sector_cache: StringName = &"A"
var _model_cache: Node


func _ready() -> void:
	set_process(true)
	_arcs = ElecStrand.new()
	_arcs.name = "Telegraph"
	_arcs.crackle_hz = 22.0
	_arcs.kinks = 3
	_arcs.jitter = 0.05
	add_child(_arcs)
	_arcs.configure(VFX.ACID, 0.010, 4.0, 1)
	_arcs.set_fade(0.0)


func bind(target: Node3D, pool: CyberSight = null) -> void:
	player = target
	sight = pool
	_model_cache = null
	if pool == null and player:
		var rig := player.get_node_or_null("HackingRig") as HackerRig
		if rig:
			sight = rig.sight


# --- state ------------------------------------------------------------------------------------


func cooldown_left() -> float:
	return maxf(_cooldown_left, 0.0)


## 0 ready .. 1 just fired, for the HUD's ring.
func cooldown_fraction() -> float:
	return clampf(_cooldown_left / maxf(cooldown, 0.01), 0.0, 1.0)


func is_ready() -> bool:
	return phase == Phase.READY and _cooldown_left <= 0.0


func busy() -> bool:
	return phase != Phase.READY


func has_pool() -> bool:
	return sight == null or sight.has_pool(bandwidth_cost)


func status() -> String:
	if _cooldown_left > 0.0:
		return "COOLING"
	if not has_pool():
		return "LOW BW"
	match phase:
		Phase.WINDUP:
			return "CHARGING"
		Phase.TRAVEL, Phase.CONTACT:
			return "LIVE"
		Phase.RETRACT:
			return "REELING"
	return "READY"


## The tag the runner's HUD prints as a prompt while the device is out.
func hud_tag() -> String:
	if _cooldown_left > 0.0:
		return "TENDRIL %04.1f" % _cooldown_left
	if not has_pool():
		return "TENDRIL LOW BW"
	return "TENDRIL"


# --- firing -----------------------------------------------------------------------------------


## Pull the trigger. Returns false and reports why when a gate refuses.
func trigger() -> bool:
	if phase != Phase.READY:
		_fail(HackTypes.Failure.INTERRUPTED)
		return false
	if _cooldown_left > 0.0:
		_fail(HackTypes.Failure.COOLING)
		return false
	if not has_pool():
		_fail(HackTypes.Failure.NO_BANDWIDTH)
		return false
	bundle = _resolve_bundle()
	if bundle == null or not bundle.available():
		_fail(HackTypes.Failure.NO_TARGET)
		return false
	if sight:
		sight.draw_pool(bandwidth_cost)
	_tip = bundle.muzzle_position()
	_assist = _pick_target(_tip)
	_dir = _assist_direction(_tip)
	_travelled = 0.0
	_target = null
	_set_phase(Phase.WINDUP)
	if bundle:
		# The whine is the wind-up's own cue: the drum spins up while nothing is out yet.
		bundle.set_state(TendrilBundle.State.WINDUP)
	_model(&"react")
	return true


## Anything that hurts the runner during the wind-up breaks it: the cost is spent, no refund.
func interrupt() -> void:
	if phase == Phase.READY:
		return
	if phase == Phase.CONTACT or phase == Phase.TRAVEL:
		_begin_retract()
		return
	_clear_telegraph()
	_model(&"retract")
	_set_phase(Phase.RETRACT)
	_timer = retract_seconds * 0.5
	if bundle:
		bundle.set_charge(0.0)


func _pick_target(from: Vector3) -> Node3D:
	if player == null or not player.is_inside_tree():
		return null
	var forward := _aim_forward()
	var best: Node3D = null
	var best_score := INF
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Node3D
		if enemy == null or not _is_valid(enemy):
			continue
		var centre := QuickhackEffects.centre(enemy)
		var offset := centre - from
		var distance := offset.length()
		if distance > reach or distance < 0.4:
			continue
		var angle := rad_to_deg(forward.angle_to(offset.normalized()))
		if angle > assist_degrees:
			continue
		if not _line_clear(from, centre):
			continue
		var score := angle * 0.5 + distance * 0.05
		if score < best_score:
			best_score = score
			best = enemy
	return best


func _assist_direction(from: Vector3) -> Vector3:
	if _assist and is_instance_valid(_assist):
		return (QuickhackEffects.centre(_assist) - from).normalized()
	var camera := _camera()
	var forward := _aim_forward()
	if camera == null:
		return forward
	var aim := camera.global_position + forward * reach
	return (aim - from).normalized()


func _aim_forward() -> Vector3:
	var camera := _camera()
	if camera == null:
		return -global_transform.basis.z
	return -camera.global_transform.basis.z


func _camera() -> Camera3D:
	if player and "camera_rig" in player:
		var rig = player.get("camera_rig")
		if rig and "camera" in rig:
			return rig.get("camera")
	return get_viewport().get_camera_3d() if is_inside_tree() else null


# --- frame ------------------------------------------------------------------------------------


func _process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	var tenths := int(ceil(_cooldown_left * 10.0))
	if tenths != _last_tenths:
		_last_tenths = tenths
		cooldown_changed.emit(cooldown_fraction(), _cooldown_left <= 0.0)
	match phase:
		Phase.WINDUP:
			_step_windup(delta)
		Phase.TRAVEL:
			_step_travel(delta)
		Phase.CONTACT:
			_step_contact(delta)
		Phase.RETRACT:
			_step_retract(delta)


func _step_windup(delta: float) -> void:
	_timer += delta
	var t := clampf(_timer / maxf(windup_seconds, 0.01), 0.0, 1.0)
	if bundle:
		bundle.set_port(1.0)
		bundle.set_charge(t)
		bundle.push_tip(bundle.muzzle_position() + _dir * 0.01)
	_draw_telegraph(t)
	if _timer >= windup_seconds:
		_timer = 0.0
		_tip = bundle.muzzle_position() if bundle else _tip
		if bundle:
			bundle.set_state(TendrilBundle.State.OUT)
		_set_phase(Phase.TRAVEL)
		_model(&"fire")
		fired.emit(_assist)
		_play(&"tech.tendril.fire", _tip)


## Crackle crawling over the still-sealed port: the tell that the gadget is about to go off.
func _draw_telegraph(charge: float) -> void:
	if _arcs == null:
		return
	var origin := bundle.muzzle_position() if bundle else global_position
	var points := PackedVector3Array()
	var local := PackedVector3Array()
	for i in telegraph_arcs + 1:
		var t := float(i) / maxf(telegraph_arcs, 1)
		var p := origin + _dir * (0.02 + t * 0.22 * charge)
		points.append(p)
	for p in points:
		local.append(global_transform.affine_inverse() * p)
	_arcs.set_path(local)
	_arcs.set_fade(charge)


func _step_travel(delta: float) -> void:
	if bundle == null:
		_set_phase(Phase.READY)
		return
	var step := cable_speed * delta
	var next := _tip + _dir * step
	_travelled += step
	bundle.push_tip(next)
	bundle.set_charge(1.0)
	# Faraday first: the shell refuses the link before the wire reaches anything behind it.
	for node in get_tree().get_nodes_in_group(&"faraday_zones"):
		var zone := node as FaradayZone
		if zone and zone.blocks_link(bundle.muzzle_position(), next):
			_refuse_at(zone, next, HackTypes.Failure.FARADAY)
			return
	# Physics: the first thing the wire actually touches.
	if _space == null and is_inside_tree():
		_space = get_world_3d().direct_space_state
	var hit := _cast(_tip, next)
	if not hit.is_empty():
		var enemy := _enemy_of(hit.get("collider"))
		if enemy:
			_latch(enemy, hit.get("position", next))
			return
		_tip = next
		_ground(hit.get("position", next))
		return
	# Contract-tolerant catch: enemies with no collider are still catchable by proximity.
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Node3D
		if enemy == null or not _is_valid(enemy):
			continue
		var centre := QuickhackEffects.centre(enemy)
		var closest := Geometry3D.get_closest_point_to_segment(centre, _tip, next)
		if closest.distance_to(centre) <= latch_radius:
			_latch(enemy, closest)
			return
	_tip = next
	if _travelled >= reach:
		_ground(_tip)


func _step_contact(delta: float) -> void:
	_timer += delta
	if bundle:
		bundle.push_tip(_contact_point)
	if _target and is_instance_valid(_target):
		_contact_point = QuickhackEffects.centre(_target)
		if bundle:
			bundle.push_tip(_contact_point)
	if _timer >= contact_seconds:
		_begin_retract()


func _step_retract(delta: float) -> void:
	_timer += delta
	var t := clampf(_timer / maxf(retract_seconds, 0.01), 0.0, 1.0)
	if bundle:
		var home := bundle.muzzle_position()
		bundle.set_charge(1.0 - t)
		bundle.push_tip(home.lerp(_contact_point if _contact_point != Vector3.ZERO else _tip, 1.0 - t))
		if t < 0.5:
			bundle.set_state(TendrilBundle.State.OUT)
		else:
			bundle.set_state(TendrilBundle.State.RETRACT)
	if t >= 1.0:
		if bundle:
			bundle.set_state(TendrilBundle.State.STOWED)
			bundle.set_charge(0.0)
			bundle.set_port(0.0)
		_contact_point = Vector3.ZERO
		_target = null
		_set_phase(Phase.READY)


func _begin_retract() -> void:
	_timer = 0.0
	_clear_telegraph()
	_set_phase(Phase.RETRACT)
	_model(&"retract")


# --- contact ----------------------------------------------------------------------------------


func _latch(enemy: Node3D, point: Vector3) -> void:
	_target = enemy
	_tip = point
	_contact_point = point
	var result := _shock(enemy, point)
	if result.is_empty():
		# The target is up but refused the current (a shield): a visible failure, not a silent miss.
		_refuse_at(enemy, point, HackTypes.Failure.BLOCKED)
		return
	if bundle:
		bundle.set_state(TendrilBundle.State.OUT)
		bundle.push_tip(point)
	_discharge(point, _dir, enemy)
	_chain(enemy, point)
	_cooldown_left = cooldown
	Hitstop.freeze(hitstop, 0.06)
	_kick(kick)
	latched.emit(enemy, point, result)
	if trace > 0.0 and sight:
		Hacknet.ensure().add_trace(_sector(), trace, sight.trace_marks)
	_set_phase(Phase.CONTACT)


## The chain: the wires are touching the target, so the neighbours within reach of that body get the
## current too. Measured from the body rather than from the point the wires landed on, so the side the
## runner happens to hold the bundle on cannot decide whether the person beside the target is shocked.
func _chain(origin: Node3D, point: Vector3) -> void:
	if chain_count <= 0 or chain_damage_scale <= 0.0:
		return
	var centre := QuickhackEffects.centre(origin)
	var nearby := QuickhackEffects.enemies_near(centre, chain_radius, [origin])
	var hit := 0
	for enemy in nearby:
		if hit >= chain_count:
			break
		var neighbour := QuickhackEffects.centre(enemy as Node3D)
		if not _line_clear(centre, neighbour):
			continue
		if FaradayZone.blocks(self, centre, neighbour):
			continue
		var result := _apply_shock(enemy as Node3D, neighbour, damage * chain_damage_scale,
				stagger * chain_damage_scale, stun_seconds * chain_stun_scale)
		if result:
			hit += 1
			chained.emit(enemy as Node3D, damage * chain_damage_scale)
			_discharge(neighbour, (neighbour - centre).normalized(), enemy as Node3D, true)


## Applies the shock to one enemy. Returns {} when the target refused it (shielded).
func _shock(enemy: Node3D, point: Vector3) -> Dictionary:
	var dealt := _apply_shock(enemy, point, damage, stagger, stun_seconds)
	if not dealt:
		return {}
	return {"damage": damage, "stun": stun_seconds, "stagger": stagger}


## Shock through the combat damage system, with the hacking contract as the fallback path.
func _apply_shock(enemy: Node3D, point: Vector3, amount: float, posture: float,
		stun: float) -> bool:
	if enemy == null or not _is_valid(enemy):
		return false
	if _shock_shielded(enemy):
		return false
	var health := _health_of(enemy)
	if health:
		var info := DamageInfo.make(amount, _zone_for(enemy, point), DamageInfo.Kind.SHOCK,
				CombatTeam.Team.RUNNER, player, (point - _origin()).normalized(), point, &"tendril")
		info.stagger = posture
		health.apply_damage(info)
	else:
		for method in DAMAGE_METHODS:
			if enemy.has_method(method):
				enemy.call(method, amount, &"shock", player, point)
				break
	for method in STUN_METHODS:
		if enemy.has_method(method):
			enemy.call(method, stun)
			break
	return true


func _health_of(enemy: Node) -> HealthComponent:
	if enemy.has_method(&"get_health"):
		return enemy.call(&"get_health") as HealthComponent
	return null


## A target can carry its own Faraday shell: it shakes the current off with a bright flare.
func _shock_shielded(enemy: Node) -> bool:
	if enemy.has_method(&"is_shock_shielded"):
		return bool(enemy.call(&"is_shock_shielded"))
	if &"shock_shielded" in enemy:
		return bool(enemy.get(&"shock_shielded"))
	return false


func _enemy_of(collider: Variant) -> Node3D:
	var node := collider as Node
	while node:
		if node.is_in_group(&"enemies") and node is Node3D:
			return node as Node3D
		node = node.get_parent()
	return null


func _is_valid(enemy: Node3D) -> bool:
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_inside_tree():
		return false
	return QuickhackEffects.is_alive(enemy)


func _line_clear(from: Vector3, to: Vector3) -> bool:
	var hit := _cast(from, to, 1 | 32)
	return hit.is_empty() or (hit.get("position", Vector3.ZERO) as Vector3).distance_to(to) < 0.35


func _cast(from: Vector3, to: Vector3, mask := SOLID_MASK) -> Dictionary:
	if _space == null and is_inside_tree():
		_space = get_world_3d().direct_space_state
	if _space == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	query.hit_from_inside = false
	if player is CollisionObject3D:
		query.exclude = [(player as CollisionObject3D).get_rid()]
	return _space.intersect_ray(query)


func _origin() -> Vector3:
	if bundle:
		return bundle.muzzle_position()
	return global_position


# --- outcomes ---------------------------------------------------------------------------------


func _ground(point: Vector3) -> void:
	if bundle:
		bundle.set_state(TendrilBundle.State.OUT)
		bundle.push_tip(point)
	_clear_telegraph()
	_contact_point = point
	_cooldown_left = cooldown * 0.5
	grounded.emit(point)
	_spawn(VFX.Surface.CONCRETE, point)
	_play(&"tech.tendril.ground", point)
	_model(&"retract")
	_set_phase(Phase.RETRACT)
	_timer = retract_seconds * 0.4


func _refuse_at(zone: Node, point: Vector3, reason: int) -> void:
	if bundle:
		bundle.set_state(TendrilBundle.State.OUT)
		bundle.push_tip(point)
	_clear_telegraph()
	# A shell that shakes the current off costs the runner nothing but the attempt: the bandwidth
	# the trigger drew goes straight back into the pool.
	_refund(bandwidth_cost)
	_contact_point = point
	_cooldown_left = cooldown * 0.6
	last_failure = reason
	_fail(reason)
	# The refusal is loud: a cold cyan flare on the shell and a dead servo.
	_discharge(point, (_origin() - point).normalized(), null, false, VFX.CYAN)
	_play(&"tech.tendril.dry", point)
	_model(&"retract")
	_set_phase(Phase.RETRACT)
	_timer = retract_seconds * 0.4


func _fail(reason: int) -> void:
	last_failure = reason
	refused.emit(reason)
	Hacknet.ensure().fail(reason, null)


func _set_phase(value: Phase) -> void:
	if value == phase:
		return
	phase = value
	phase_changed.emit(value)


func _clear_telegraph() -> void:
	if _arcs:
		_arcs.set_fade(0.0)


# --- presentation -----------------------------------------------------------------------------


## The discharge: the library's impact for the surface, plus the attack's own bright beat.
func _discharge(point: Vector3, direction: Vector3, enemy: Node3D, small := false,
		colour := VFX.ACID) -> void:
	if colour == VFX.CYAN:
		# A Faraday refusal: the shell throws the current back, so no body impact and no sparks
		# from armour, only the cold flare on the boundary.
		var spawner := VFXSpawner.instance
		if spawner:
			spawner.spawn_tendril_discharge(point, colour, 0.9)
	else:
		_spawn(VFX.Surface.ARMOR, point, direction, small)
	if bundle and enemy and is_instance_valid(enemy):
		_live_arcs(point, enemy, colour)
	_play(&"tech.tendril.crackle", point)


func _spawn(surface: VFX.Surface, point: Vector3, direction := Vector3.UP, small := false) -> void:
	var spawner := VFXSpawner.instance
	if spawner == null:
		return
	var normal := -direction if surface == VFX.Surface.CONCRETE else _direction_to_camera(point)
	spawner.spawn_impact(surface, point, normal, direction)
	spawner.spawn_tendril_discharge(point, VFX.ACID, 0.7 if small else 1.0)


## Arcs that hold between the contact point and the body the current is running through.
func _live_arcs(point: Vector3, enemy: Node3D, colour: Color) -> void:
	var centre := QuickhackEffects.centre(enemy)
	var strand := ElecStrand.new()
	strand.name = "LiveArc"
	add_child(strand)
	strand.configure(colour, 0.014, 6.0, 2)
	var local := PackedVector3Array([global_transform.affine_inverse() * point,
			global_transform.affine_inverse() * centre])
	strand.set_path(local)
	var tween := create_tween()
	tween.tween_interval(0.12)
	tween.tween_method(func(v: float): strand.set_fade(v), 1.0, 0.0, 0.18)
	tween.tween_callback(strand.queue_free)


func _direction_to_camera(point: Vector3) -> Vector3:
	var camera := _camera()
	if camera == null:
		return Vector3.UP
	return (camera.global_position - point).normalized()


func _kick(strength: float) -> void:
	if player == null:
		return
	var rig = player.get("camera_rig")
	if rig and rig.has_method(&"impact"):
		rig.call(&"impact", strength)


## Drives the runner's own arm through the animation pipeline (docs/neuromancer-animation.md).
## The model is optional: a level with a different runner still gets the attack and its VFX.
func _model(beat: StringName) -> void:
	var model := _model_node()
	if model == null:
		return
	match beat:
		&"react":
			model.call(&"tendril_react")
		&"fire":
			model.call(&"tendril_fire")
		&"retract":
			model.call(&"tendril_retract")
		&"stow":
			model.call(&"end_tendril")


## The runner's own model. `model_root` is the rig's attachment container, not the model itself, so
## the lookup walks underneath it rather than trusting it to answer for the arm.
func _model_node() -> Node:
	if is_instance_valid(_model_cache):
		return _model_cache
	if player == null:
		return null
	var root: Node = player.get("model_root") if "model_root" in player else null
	var searched: Array[Node] = [player]
	if root:
		searched.append(root)
		searched.append_array(root.find_children("*", "", true, false))
	searched.append_array(player.find_children("*", "", true, false))
	for node in searched:
		if node.has_method(&"tendril_react"):
			_model_cache = node
			return node
	return null


## Gives the pool back what a refused attempt drew (the sight owns the pool, not the attack).
func _refund(amount: float) -> void:
	if sight and "bandwidth" in sight:
		sight.set("bandwidth", minf(float(sight.get("bandwidth")) + amount,
				float(sight.get("bandwidth_max"))))


## Where on the body the wires landed: a strand that wraps an ankle reads as a limb, one that
## catches the head takes the head multiplier.
func _zone_for(enemy: Node3D, point: Vector3) -> int:
	var height := 1.8
	if enemy.has_method(&"height"):
		height = float(enemy.call(&"height"))
	var t := clampf((point.y - enemy.global_position.y) / maxf(height, 0.5), 0.0, 1.0)
	if t >= 0.82:
		return DamageInfo.Zone.HEAD
	if t <= 0.34:
		return DamageInfo.Zone.LIMB
	return DamageInfo.Zone.TORSO


## Which sector the runner is standing in, for the trace (levels expose `sector_at`).
func _sector() -> StringName:
	if player and is_inside_tree() and get_tree().current_scene \
			and get_tree().current_scene.has_method(&"sector_at"):
		_sector_cache = get_tree().current_scene.call(&"sector_at", player.global_position)
	return _sector_cache


func _play(event: StringName, at: Vector3) -> void:
	if not is_inside_tree():
		return
	var engine: Node = get_node_or_null(^"/root/Audio")
	if engine == null or not engine.has_method(&"has_event"):
		return
	if bool(engine.call(&"has_event", event)):
		engine.call(&"play", event, at)


func _resolve_bundle() -> TendrilBundle:
	if bundle and is_instance_valid(bundle):
		return bundle
	if player == null:
		return null
	var model: Node = player.get("model_root") if "model_root" in player else null
	if model:
		var found := model.find_child("TendrilBundle", true, false) as TendrilBundle
		if found:
			bundle = found
			return bundle
	for node in player.find_children("*", "TendrilBundle", true, false):
		bundle = node as TendrilBundle
		return bundle
	return null
