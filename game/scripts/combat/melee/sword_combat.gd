## Sentinel's blade. Light and heavy swings resolve on the animation's hit frame (never on a timer),
## the strike is a cone test in front of the runner, connecting costs a few frames of hitstop, and
## guard / parry / finisher are driven by posture and stamina rather than by damage sponges.
class_name SwordCombat
extends Node3D

signal swing_started(heavy: bool)
signal swing_resolved(targets: Array, kills: int)
signal guard_changed(active: bool)
signal parried(attacker: Node)
signal guard_broken
signal stamina_changed(current: float, maximum: float)
signal stagger_started(duration: float)
signal finisher_resolved(target: Node)
signal recoil_hint(strength: float)

const STATE_READY := &"ready"
const STATE_WINDUP := &"windup"
const STATE_STRIKE := &"strike"
const STATE_RECOVERY := &"recovery"
const STATE_STAGGER := &"staggered"

@export var max_stamina := 100.0
@export var stamina_regen := 20.0
@export var light_cost := 12.0
@export var heavy_cost := 26.0
@export var guard_drain := 6.0
@export var recovery_time := 0.18
@export var stagger_time := 0.7

var definition: WeaponDefinition
var animator: CombatAnimation
var attacker: Node3D
var team := CombatTeam.Team.RUNNER
var stamina := 100.0
var state: StringName = STATE_READY
var guarding := false
var posture_broken := false

var _guard_time := 0.0
var _heavy := false
var _finisher_target: Node = null
var _stagger_left := 0.0
var _recovery_left := 0.0
var _cooldown := 0.0


func configure(new_definition: WeaponDefinition, new_attacker: Node3D, new_animator: CombatAnimation) -> void:
	definition = new_definition
	attacker = new_attacker
	animator = new_animator
	stamina = max_stamina
	state = STATE_READY
	if animator and not animator.hit_frame.is_connected(_on_hit_frame):
		animator.hit_frame.connect(_on_hit_frame)
	if animator and not animator.finished.is_connected(_on_animation_finished):
		animator.finished.connect(_on_animation_finished)
	if animator:
		animator.weapon_kind = WeaponDefinition.Kind.BLADE


func is_attacking() -> bool:
	return state == STATE_WINDUP or state == STATE_STRIKE or state == STATE_RECOVERY


func can_attack() -> bool:
	if definition == null or is_attacking() or state == STATE_STAGGER:
		return false
	if _cooldown > 0.0:
		return false
	return stamina >= light_cost * 0.5


func attack(heavy := false) -> bool:
	if not can_attack():
		return false
	var cost := heavy_cost if heavy else light_cost
	if stamina < cost:
		return false
	_heavy = heavy
	stamina -= cost
	stamina_changed.emit(stamina, max_stamina)
	state = STATE_WINDUP
	posture_broken = false
	_finisher_target = _finisher_candidate() if heavy else null
	var action: StringName = &"finisher" if _finisher_target else (&"swing_heavy" if heavy else &"swing_light")
	if animator:
		animator.play(action)
	swing_started.emit(heavy)
	return true


func set_guard(active: bool) -> void:
	if state == STATE_STAGGER:
		active = false
	if guarding == active:
		return
	guarding = active
	_guard_time = 0.0 if active else _guard_time
	if animator:
		animator.guarding = active
	guard_changed.emit(active)


## HealthComponent calls this before applying a hit, so a guard or a parry can rewrite it.
func intercept_damage(info: DamageInfo) -> DamageInfo:
	if not guarding or definition == null:
		return info
	if _guard_time <= definition.parry_window and info.kind == DamageInfo.Kind.BLADE:
		parried.emit(info.source)
		if animator:
			animator.play(&"parry")
		info.amount = 0.0
		info.stagger = 0.0
		posture_broken = false
		return info
	var absorbed := info.amount * definition.guard_absorb
	info.amount -= absorbed
	var drain := absorbed * 1.3
	stamina = maxf(stamina - drain, 0.0)
	stamina_changed.emit(stamina, max_stamina)
	info.stagger = info.stagger * 0.25
	if animator:
		animator.play(&"guard_hit")
	recoil_hint.emit(absorbed)
	if stamina <= 0.0:
		guarding = false
		guard_changed.emit(false)
		guard_broken.emit()
		stagger(stagger_time)
	return info


func stagger(duration := stagger_time) -> void:
	state = STATE_STAGGER
	_stagger_left = duration
	if animator:
		animator.staggered = true
	stagger_started.emit(duration)


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if guarding:
		_guard_time += delta
		stamina = maxf(stamina - guard_drain * delta, 0.0)
	else:
		stamina = minf(stamina + stamina_regen * delta, max_stamina)
	stamina_changed.emit(stamina, max_stamina)
	if state == STATE_STAGGER:
		_stagger_left -= delta
		if _stagger_left <= 0.0:
			state = STATE_READY
			if animator:
				animator.staggered = false
	if state == STATE_RECOVERY:
		_recovery_left -= delta
		if _recovery_left <= 0.0:
			state = STATE_READY


func _on_hit_frame(action: StringName) -> void:
	if action == &"swing_light" or action == &"swing_heavy" or action == &"finisher":
		resolve_strike(action == &"swing_heavy" or action == &"finisher")


func _on_animation_finished(action: StringName) -> void:
	if action == &"swing_light" or action == &"swing_heavy" or action == &"finisher":
		state = STATE_RECOVERY
		_recovery_left = recovery_time
		_cooldown = recovery_time


## The cone test: every hitbox inside the arc, nearest first, capped by the weapon's cleave count.
func resolve_strike(heavy: bool) -> Array[Hitbox]:
	if attacker == null or definition == null:
		return []
	var origin := attacker.global_position + Vector3.UP * 1.15
	var facing: Vector3 = attacker.get_facing() if attacker.has_method(&"get_facing") else -attacker.global_transform.basis.z
	var reach := definition.reach * (1.15 if heavy else 1.0)
	var space := attacker.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = reach
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, origin)
	query.collision_mask = CombatTeam.LAYER_HITBOXES
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hits := space.intersect_shape(query, 24)
	var half_angle := cos(deg_to_rad(definition.cone_degrees * 0.5))
	var scored: Array[Dictionary] = []
	for hit in hits:
		var collider: Object = hit.get("collider")
		if not (collider is Hitbox):
			continue
		var box := collider as Hitbox
		if box.health == null or box.health.team == team or not box.health.alive:
			continue
		var to_target := box.global_position - origin
		if to_target.length() < 0.05:
			continue
		if facing.dot(to_target.normalized()) < half_angle:
			continue
		scored.append({&"box": box, &"distance": to_target.length()})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a[&"distance"] < b[&"distance"])
	var applied: Array[Hitbox] = []
	var kills := 0
	for entry in scored.slice(0, definition.max_targets):
		var box: Hitbox = entry[&"box"]
		var info := DamageInfo.make(
			definition.heavy_damage if heavy else definition.light_damage,
			box.zone, DamageInfo.Kind.BLADE, team, attacker,
			(box.global_position - origin).normalized(), box.global_position, definition.id)
		info.stagger = definition.heavy_stagger if heavy else definition.light_stagger
		info.is_finisher = heavy and _finisher_target != null and box.health == _health_of(_finisher_target)
		if _finisher_target != null and info.is_finisher:
			info.amount = definition.finisher_damage
			finisher_resolved.emit(_finisher_target)
		var result := box.take_hit(info)
		applied.append(box)
		if bool(result.get(&"killed", false)):
			kills += 1
	if not applied.is_empty():
		Hitstop.freeze(0.06 if heavy else 0.045)
		recoil_hint.emit(1.0 if heavy else 0.5)
		VfxBridge.blade_arc(Transform3D(Basis.looking_at(facing, Vector3.UP), origin), VfxBridge.BLADE_COLOR)
	swing_resolved.emit(applied, kills)
	return applied


func _health_of(node: Node) -> HealthComponent:
	if node == null:
		return null
	if node.has_method(&"get_health"):
		return node.call(&"get_health")
	return null


func _finisher_candidate() -> Node:
	if attacker == null:
		return null
	var origin := attacker.global_position
	for node in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(node) or not node.has_method(&"get_health"):
			continue
		var health: HealthComponent = node.call(&"get_health")
		if health == null or not health.alive:
			continue
		if node.is_in_group("takedown_ready") or health.posture <= health.max_posture * 0.02:
			if node.global_position.distance_to(origin) <= definition.reach + 0.4:
				return node
	return null
