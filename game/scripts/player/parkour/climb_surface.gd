## A climbable region: a wall run, a pipe, or a ladder.
##
## Level kits flag surfaces two ways. Either drop one of these areas in front of the geometry (its
## local +Z points away from the wall, local +Y is up) and the runner can climb it, or set
## `meta("climb", "wall" | "ladder" | "pipe")` on any collider and the controller will treat that
## collider as climbable with no area at all.
class_name ClimbSurface
extends Area3D

enum Kind {
	WALL,   ## short free climb, ends in a ledge grab or a mantle
	LADDER, ## attached climb with a top exit
	PIPE,   ## a vertical pipe run: free climb, wider side tolerance
}

@export var kind := Kind.WALL
## How high the climb runs above the area's own origin. 0 means: use the geometry above the attach.
@export var climb_height := 0.0
## Distance the body hangs out from the wall face while climbing.
@export var stand_off := 0.34
## How far off the region's centre line the body may drift before it lets go.
@export var lateral_tolerance := 1.1


## Layer 5, named "climb" in project.godot. The controller queries this layer for areas.
const CLIMB_LAYER := 1 << 6


func _ready() -> void:
	monitoring = false
	monitorable = true
	collision_layer = CLIMB_LAYER
	collision_mask = 0


## Face normal in world space: the direction the climber approaches from.
func face_normal() -> Vector3:
	return global_basis.z.normalized()


func climb_top() -> float:
	if climb_height > 0.0:
		return global_position.y + climb_height
	return global_position.y


## Where the climb actually runs out: the configured height, or the top of the geometry in front.
func resolve_top(space: PhysicsDirectSpaceState3D, mask: int, exclude: Array[RID]) -> float:
	if climb_height > 0.0:
		return global_position.y + climb_height
	var face := global_position - face_normal() * 0.1
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(face.x, global_position.y + 8.0, face.z),
			Vector3(face.x, global_position.y + 0.2, face.z), mask, exclude))
	if hit.is_empty():
		return global_position.y + 8.0
	return hit.position.y


func accepts(body_kind: Kind) -> bool:
	return kind == body_kind


func kind_name() -> StringName:
	return StringName(Kind.keys()[kind].to_lower())
