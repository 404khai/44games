## A travelling round for weapons with a projectile_speed. Sweeps a short ray each physics tick so
## it cannot tunnel through thin cover, and hands the hit to the same code path as a hitscan.
class_name WeaponProjectile
extends Node3D

var speed := 60.0
var max_life := 4.0
var damage: DamageInfo
var exclude: Array[RID] = []
var direction := Vector3.FORWARD
var _world: World3D
var _left := 4.0


func launch(from: Vector3, dir: Vector3, launch_speed: float, info: DamageInfo, skip: Array[RID]) -> void:
	global_position = from
	direction = dir.normalized()
	speed = launch_speed
	damage = info
	exclude = skip
	max_life = clampf(400.0 / maxf(speed, 1.0), 0.6, 6.0)
	_left = max_life
	_world = get_world_3d()


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	var step := direction * speed * delta
	var hit := Ballistics.ray(global_position, global_position + step, CombatTeam.BULLET_MASK, _world, exclude)
	if hit.is_empty():
		global_position += step
		return
	var collider: Object = hit.get("collider")
	damage.position = hit.get("position", global_position)
	damage.normal = hit.get("normal", -direction)
	if collider is Hitbox:
		(collider as Hitbox).take_hit(damage)
	VfxBridge.impact(damage.position, damage.normal, Color("#ffd21f"), collider, direction)
	queue_free()
