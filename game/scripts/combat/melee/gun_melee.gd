## A gun's close-range strike: the rifle butt with the rifle, the pistol whip with the pistol.
## It resolves on the animation's hit frame like the blade does, is a short cone test in front of the
## runner, and costs nothing but time — no round, no magazine, so a dry gunner still has an answer.
class_name GunMelee
extends Node3D

signal strike_started(weapon_id: StringName)
signal strike_resolved(targets: Array, kills: int)
signal recoil_hint(strength: float)

const ACTION := &"melee_butt"
const HITSTOP := 0.045

@export var recovery := 0.12

var definition: WeaponDefinition
var animator: CombatAnimation
var attacker: Node3D
var team := CombatTeam.Team.RUNNER
var swinging := false

var _cooldown := 0.0


func configure(new_definition: WeaponDefinition, new_attacker: Node3D, new_animator: CombatAnimation) -> void:
	definition = new_definition
	attacker = new_attacker
	animator = new_animator
	_cooldown = 0.0
	swinging = false
	if animator and new_definition and new_definition.butt_clip != &"":
		animator.visual_clips[ACTION] = new_definition.butt_clip
	if animator and not animator.hit_frame.is_connected(_on_hit_frame):
		animator.hit_frame.connect(_on_hit_frame)
	if animator and not animator.finished.is_connected(_on_animation_finished):
		animator.finished.connect(_on_animation_finished)


func can_attack() -> bool:
	if definition == null or attacker == null:
		return false
	if swinging or _cooldown > 0.0:
		return false
	return animator == null or not animator.is_locked()


func attack() -> bool:
	if not can_attack():
		return false
	if animator and not animator.play(ACTION):
		return false
	swinging = true
	strike_started.emit(definition.id)
	return true


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)


func _on_hit_frame(action: StringName) -> void:
	if action == ACTION:
		resolve_strike()


func _on_animation_finished(action: StringName) -> void:
	# Any one-shot that ends while a strike is running means the strike was interrupted (a reload or
	# a shot took the animation layer); the swing has to clear or the melee is dead for the run.
	if action != ACTION and not swinging:
		return
	swinging = false
	_cooldown = recovery


## The same cone contract as the blade: hitboxes inside the arc, nearest first, capped by the
## weapon's butt_max_targets, damage and stagger carried in the DamageInfo.
func resolve_strike() -> Array[Hitbox]:
	if attacker == null or definition == null:
		return []
	var origin := attacker.global_position + Vector3.UP * 1.15
	var facing: Vector3 = attacker.get_facing() if attacker.has_method(&"get_facing") else -attacker.global_transform.basis.z
	var space := attacker.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = definition.butt_reach
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, origin)
	query.collision_mask = CombatTeam.LAYER_HITBOXES
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hits := space.intersect_shape(query, 24)
	var half_angle := cos(deg_to_rad(definition.butt_cone_degrees * 0.5))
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
	for entry in scored.slice(0, maxi(definition.butt_max_targets, 1)):
		var box: Hitbox = entry[&"box"]
		var info := DamageInfo.make(
			definition.butt_damage, box.zone, DamageInfo.Kind.BLADE, team, attacker,
			(box.global_position - origin).normalized(), box.global_position, definition.id)
		info.stagger = definition.butt_stagger
		var result := box.take_hit(info)
		applied.append(box)
		if bool(result.get(&"killed", false)):
			kills += 1
	if not applied.is_empty():
		Hitstop.freeze(HITSTOP)
		recoil_hint.emit(0.7)
		var at: Vector3 = applied[0].global_position
		VfxBridge.impact(at, (origin - at).normalized(), VfxBridge.MUZZLE_COLOR, applied[0])
	strike_resolved.emit(applied, kills)
	return applied
