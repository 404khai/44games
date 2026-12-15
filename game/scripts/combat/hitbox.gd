## A zone hitbox: an Area3D pinned to one bone that reports its zone and bone to a HealthComponent.
## Bullet traces and blade cones query the hitbox layer with collide_with_areas, so they read the
## zone instead of the character's movement capsule.
class_name Hitbox
extends Area3D

@export var zone := DamageInfo.Zone.TORSO
var bone: StringName = &""
var health: HealthComponent
var body: Node


func _ready() -> void:
	collision_layer = CombatTeam.LAYER_HITBOXES
	collision_mask = 0
	monitoring = false
	monitorable = true


func take_hit(info: DamageInfo) -> Dictionary:
	if health == null or not is_instance_valid(health):
		return {}
	info.zone = zone
	info.hit_bone = bone
	info.hitbox = self
	return health.apply_damage(info)
