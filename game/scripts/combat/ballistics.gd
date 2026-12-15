## Hitscan / projectile ballistics. Every shot is a real ray against the world plus the hitbox
## layer, so zone, armour plate and range falloff all resolve from where the round actually lands.
class_name Ballistics
extends RefCounted

## Fired by any weapon that is not hitscan; travels from the muzzle and sweeps for hits per tick.
const PROJECTILE_SCENE := preload("res://scenes/combat/weapon_projectile.tscn")


static func spread_direction(direction: Vector3, spread_degrees: float, rng: RandomNumberGenerator) -> Vector3:
	if spread_degrees <= 0.001:
		return direction
	var basis := Basis.looking_at(direction, Vector3.UP)
	var radius := tan(deg_to_rad(spread_degrees))
	var angle := rng.randf() * TAU
	var offset := Vector2(cos(angle), sin(angle)) * sqrt(rng.randf()) * radius
	return (basis * Vector3(offset.x, offset.y, -1.0)).normalized()


static func ray(from: Vector3, to: Vector3, mask: int, world: World3D, exclude: Array[RID]) -> Dictionary:
	if world == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	return world.direct_space_state.intersect_ray(query)


static func spawn_projectile(
		parent: Node,
		from: Vector3,
		direction: Vector3,
		speed: float,
		info: DamageInfo,
		exclude: Array[RID] = []
) -> Node3D:
	var projectile := PROJECTILE_SCENE.instantiate()
	parent.add_child(projectile)
	projectile.call(&"launch", from, direction, speed, info, exclude)
	return projectile
