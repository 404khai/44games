## The magazine a WARDEN sheds when gunfire kills it: one pickup, placed under the body, that times
## out so a long fight does not leave the deck littered. Melee, takedowns and blasts never call this:
## the drop belongs to a gunfight.
class_name AmmoDrop
extends RefCounted

const SCENE := preload("res://scenes/mission/pickup_magazine.tscn")
## Long enough to find after the firing stops, short enough that a cleared room tidies itself.
const DEFAULT_LIFETIME := 45.0
const DROP_HEIGHT := 0.30


static func spawn(host: Node, at: Vector3, ammo_type: StringName, rounds: int,
		source: StringName = &"warden") -> MagazinePickup:
	if host == null or ammo_type == &"" or rounds <= 0:
		return null
	var pickup := SCENE.instantiate() as MagazinePickup
	if pickup == null:
		return null
	pickup.ammo_type = ammo_type
	pickup.count = rounds
	pickup.source = source
	pickup.lifetime = DEFAULT_LIFETIME
	host.add_child(pickup)
	pickup.global_position = _grounded(host, at)
	return pickup


## Puts the magazine on the deck under the body instead of trusting the death position: a WARDEN
## that dies against a rack or over a ledge would otherwise leave its drop inside the geometry.
static func _grounded(host: Node, at: Vector3) -> Vector3:
	if not (host is Node3D):
		return at
	var world := (host as Node3D).get_world_3d()
	if world == null:
		return at
	var space := world.direct_space_state
	if space == null:
		return at
	# Straight down from above the body: the first world surface under it is the deck the magazine
	# belongs on.
	var from := at + Vector3.UP * 1.4
	var query := PhysicsRayQueryParameters3D.create(from, from - Vector3.UP * 3.0,
			CombatTeam.LAYER_WORLD)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return at
	var floor_at: Vector3 = hit["position"]
	return floor_at + Vector3.UP * 0.06
