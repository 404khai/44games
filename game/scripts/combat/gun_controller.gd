## Per-weapon state machine for guns: fire modes (single / burst / auto), real spread bloom,
## magazine and reserve model, reload and swap timing, ADS, and the animation parameters each state
## writes. The same node drives the player's guns and an enemy's, so AI and player share the ballistics.
class_name GunController
extends Node3D

signal fired(result: Dictionary)
signal shot_resolved(result: Dictionary)
signal state_changed(state: StringName)
signal reload_started(duration: float)
signal reload_finished
signal dry_fire
signal recoil_requested(pitch: float, yaw: float, recovery: float, punch: float)
signal ammo_changed(mag: int, reserve: int)

const STATE_IDLE := &"idle"
const STATE_FIRE := &"fire"
const STATE_RELOAD := &"reload"
const STATE_EMPTY := &"empty"
const STATE_SWAP := &"swap"

const ANIM_STATE := {
	STATE_IDLE: 0,
	STATE_FIRE: 1,
	STATE_RELOAD: 2,
	STATE_SWAP: 3,
	STATE_EMPTY: 4,
}

var definition: WeaponDefinition
var instance: WeaponInstance
var inventory: WeaponInventory
var holder: WeaponHolder
var animator: CombatAnimation
var shooter: Node3D
var aim_camera: ShoulderCamera
## The shooter's own zone boxes. A round is traced from the muzzle, which sits beside his chest, so
## they have to be skipped or a shot aimed across his own body is spent on it.
var shooter_rig: HitboxRig
var team := CombatTeam.Team.RUNNER

var trigger_held := false
var aiming := false
var state: StringName = STATE_IDLE
## 0..1 of the shooter's run speed, used to widen spread while moving.
var movement_ratio := 0.0
## External aim point for AI shooters; when unset, the shoulder camera's ray decides.
var aim_point_override := Vector3.ZERO
var has_aim_point_override := false
## Extra aim error in degrees, applied before spread (AI accuracy).
var aim_error_degrees := 0.0
## AI weapons carry effectively unlimited ammunition; the player's come from the inventory pool.
var infinite_reserve := false
## Set while a weapon swap is running: the gun cannot fire or reload.
var blocked := false

var rng := RandomNumberGenerator.new()
var shots_fired := 0

var _cooldown := 0.0
var _press_queued := false
var _burst_left := 0
var _burst_timer := 0.0
var _reload_timer := 0.0
var _reload_total := 0.0
var _swap_left := 0.0
var _aim_blend := 0.0
var _exclude: Array[RID] = []
var _aim_point := Vector3.ZERO
var _last_hit_frame := -1


func configure(
		new_definition: WeaponDefinition,
		new_holder: WeaponHolder,
		new_shooter: Node3D,
		new_inventory: WeaponInventory = null,
		new_animator: CombatAnimation = null,
		seed := 1
) -> void:
	definition = new_definition
	holder = new_holder
	shooter = new_shooter
	inventory = new_inventory
	animator = new_animator
	rng.seed = seed
	# The loadout's own WeaponInstance is the live magazine: a swap re-binds the gun to it instead of
	# minting a full one, so holstering a weapon cannot refill it for free.
	instance = null
	if new_inventory:
		for held in new_inventory.weapons:
			if held.definition == definition:
				instance = held
				break
	if instance == null:
		instance = WeaponInstance.new(definition)
	shots_fired = 0
	state = STATE_IDLE
	_cooldown = 0.0
	_burst_left = 0
	_aim_blend = 0.0
	if shooter is CollisionObject3D:
		_exclude = [(shooter as CollisionObject3D).get_rid()]
	if animator:
		animator.weapon_kind = definition.kind if definition else WeaponDefinition.Kind.GUN


func set_trigger(held: bool) -> void:
	if held and not trigger_held:
		_press_queued = true
	trigger_held = held


## Enter the swap state for the equip animation; the gun is inert until it ends.
func begin_swap(duration: float) -> void:
	_swap_left = maxf(duration, 0.01)
	_set_state(STATE_SWAP)
	if animator:
		animator.play(&"swap")


func press_trigger() -> void:
	set_trigger(true)


func release_trigger() -> void:
	trigger_held = false


func set_aiming(value: bool) -> void:
	aiming = value


func set_aim_point(point: Vector3) -> void:
	aim_point_override = point
	has_aim_point_override = true


func clear_aim_point() -> void:
	has_aim_point_override = false


func current_spread() -> float:
	if definition == null or instance == null:
		return 0.0
	var base := lerpf(definition.hip_spread, definition.ads_spread, _aim_blend)
	var moving := definition.moving_spread * clampf(movement_ratio, 0.0, 1.0)
	return base + moving + instance.bloom


func aim_blend() -> float:
	return _aim_blend


func can_reload() -> bool:
	if definition == null or instance == null or state == STATE_RELOAD:
		return false
	if instance.mag_ammo >= definition.magazine_size:
		return false
	return reserve() > 0


func reserve() -> int:
	if inventory and definition:
		return inventory.reserve_for(definition.ammo_type)
	return 999 if infinite_reserve else 0


func reload() -> bool:
	if not can_reload():
		return false
	_reload_total = definition.reload_empty_time if instance.mag_ammo <= 0 else definition.reload_time
	_reload_timer = _reload_total
	_set_state(STATE_RELOAD)
	if animator:
		animator.play(&"reload_empty" if instance.mag_ammo <= 0 else &"reload")
	reload_started.emit(_reload_total)
	return true


func stop() -> void:
	trigger_held = false
	_burst_left = 0
	_press_queued = false
	_reload_timer = 0.0
	_set_state(STATE_IDLE)


func muzzle_node() -> Node3D:
	if holder:
		return holder.muzzle()
	return self


func _physics_process(delta: float) -> void:
	if definition == null or instance == null:
		return
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _swap_left > 0.0:
		_swap_left = maxf(_swap_left - delta, 0.0)
		if _swap_left <= 0.0:
			_set_state(STATE_IDLE)
		instance.settle(delta)
		_push_anim_state()
		return
	if blocked:
		instance.settle(delta)
		_push_anim_state()
		return
	instance.settle(delta)
	_aim_blend = move_toward(_aim_blend, 1.0 if aiming else 0.0, delta / maxf(definition.ads_time, 0.01))
	_push_anim_state()

	if state == STATE_RELOAD:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()
		return

	if _burst_left > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			_fire_round()
			_burst_left -= 1
			_burst_timer = definition.burst_interval()
			if _burst_left <= 0:
				_release_state()
		return

	var wants := false
	match definition.fire_mode:
		WeaponDefinition.FireMode.AUTO:
			wants = trigger_held
		WeaponDefinition.FireMode.SINGLE:
			wants = _press_queued
		WeaponDefinition.FireMode.BURST:
			# A held trigger keeps the burst pattern running, like any burst weapon.
			wants = _press_queued or trigger_held
	if not wants:
		if state == STATE_FIRE and _cooldown <= 0.0:
			_release_state()
		return
	if _cooldown > 0.0:
		return
	_press_queued = false
	if instance.mag_ammo <= 0:
		dry_fire.emit()
		_set_state(STATE_EMPTY)
		if reserve() > 0:
			reload()
		return
	if definition.fire_mode == WeaponDefinition.FireMode.BURST:
		_burst_left = maxi(definition.burst_count - 1, 0)
		_burst_timer = definition.burst_interval()
	_fire_round()


func _fire_round() -> void:
	if instance.mag_ammo <= 0:
		dry_fire.emit()
		return
	var muzzle := muzzle_node()
	var origin: Vector3 = muzzle.global_position if muzzle else global_position
	_aim_point = _resolve_aim_point()
	var direction := (_aim_point - origin)
	if direction.length() < 0.05:
		direction = -global_transform.basis.z
	direction = direction.normalized()
	if aim_error_degrees > 0.0:
		direction = Ballistics.spread_direction(direction, aim_error_degrees, rng)
	direction = Ballistics.spread_direction(direction, current_spread(), rng)

	instance.consume()
	shots_fired += 1
	_cooldown = definition.shot_interval()
	_set_state(STATE_FIRE)
	if animator:
		animator.play(&"fire")
	if holder:
		holder.kick_back(1.0)
	if muzzle:
		VfxBridge.muzzle_flash(muzzle.global_transform, VfxBridge.MUZZLE_COLOR, _vfx_kind())
	EnemySquad.report_sound(get_tree(), origin)
	recoil_requested.emit(
		definition.recoil_pitch * (1.0 - 0.35 * _aim_blend),
		definition.recoil_yaw * (1.0 - 0.4 * _aim_blend),
		definition.recoil_recovery,
		definition.view_kick)
	ammo_changed.emit(instance.mag_ammo, reserve())

	var info := DamageInfo.make(
		definition.damage, DamageInfo.Zone.TORSO, DamageInfo.Kind.BALLISTIC, team, shooter,
		direction, origin, definition.id)
	info.stagger = definition.stagger

	var result := {}
	var world := get_world_3d()
	if definition.projectile_speed > 0.0:
		var host: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
		Ballistics.spawn_projectile(host, origin, direction, definition.projectile_speed, info, _exclusions())
		result = {&"hit": false, &"position": origin + direction * definition.range_m, &"projectile": true}
	else:
		var hit := Ballistics.ray(origin, origin + direction * definition.range_m, CombatTeam.BULLET_MASK, world, _exclusions())
		if hit.is_empty():
			VfxBridge.tracer(origin, origin + direction * definition.range_m,
					VfxBridge.TRACER_COLOR, _vfx_kind())
			result = {&"hit": false, &"position": origin + direction * definition.range_m}
		else:
			var at: Vector3 = hit.get("position", origin)
			var normal: Vector3 = hit.get("normal", -direction)
			var distance := origin.distance_to(at)
			info.amount *= DamageRules.falloff(
				distance, definition.falloff_start, definition.falloff_end, definition.falloff_minimum)
			info.position = at
			info.normal = normal
			info.direction = direction
			var collider: Object = hit.get("collider")
			VfxBridge.tracer(origin, at, VfxBridge.TRACER_COLOR, _vfx_kind())
			VfxBridge.impact(at, normal, VfxBridge.TRACER_COLOR, collider, direction)
			result = {&"hit": false, &"position": at, &"normal": normal, &"collider": collider, &"distance": distance}
			if collider is Hitbox:
				result.merge((collider as Hitbox).take_hit(info), true)
				result[&"zone"] = info.zone
				result[&"bone"] = info.hit_bone
				result[&"hit"] = true
	result[&"weapon"] = definition.id
	result[&"zone"] = info.zone
	result[&"origin"] = origin
	fired.emit(result)
	shot_resolved.emit(result)


## Which flash and tracer the library should draw. A pistol's is smaller and acid-tinted, the
## rifle's wider and orange; the weapon definition's id is the only place that distinction lives.
func _vfx_kind() -> VFX.Weapon:
	return VFX.Weapon.PISTOL if String(definition.id).contains("pistol") else VFX.Weapon.RIFLE


## Everything a round must not stop on: the shooter's movement body and his own zone boxes.
func _exclusions() -> Array[RID]:
	var out := _exclude.duplicate()
	if shooter_rig and is_instance_valid(shooter_rig):
		out.append_array(shooter_rig.rids())
	return out


func _resolve_aim_point() -> Vector3:
	if has_aim_point_override:
		return aim_point_override
	if aim_camera:
		return aim_camera.get_aim_point(definition.range_m if definition else 100.0)
	var muzzle := muzzle_node()
	var from: Vector3 = muzzle.global_position if muzzle else global_position
	var forward := -global_transform.basis.z
	return from + forward * 60.0


func _finish_reload() -> void:
	if definition == null or instance == null:
		return
	var needed := definition.magazine_size - instance.mag_ammo
	var taken := needed
	if inventory:
		taken = inventory.take_reserve(definition.ammo_type, needed)
	instance.mag_ammo += taken
	_set_state(STATE_IDLE)
	_release_state()
	reload_finished.emit()
	ammo_changed.emit(instance.mag_ammo, reserve())


func _release_state() -> void:
	_set_state(STATE_IDLE)


func _set_state(next: StringName) -> void:
	if state == next:
		return
	state = next
	_push_anim_state()
	state_changed.emit(state)


func _push_anim_state() -> void:
	if animator == null:
		return
	animator.aim_blend = _aim_blend
	animator.weapon_state = int(ANIM_STATE.get(state, 0))
