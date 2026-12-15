## Ledge detection: is there an edge in hand right now, and where.
##
## Generous but honest. The fan sweeps the whole catchable band rather than one ray, the reach
## grows with speed so a fast approach catches an edge a slow one cannot, and a probe that finds a
## lip also proves the wall under it is solid and the space beside the body is free. A lip whose top
## cannot be stood on is still catchable: the runner hangs and can shimmy or drop.
class_name LedgeProbe
extends RefCounted

const ROWS := 12

var found := false
## The lip itself, world space.
var point := Vector3.ZERO
## Outward face normal of the wall (pointing at the runner).
var normal := Vector3.BACK
## Lip height above the runner's feet.
var height := 0.0
## Where the body hangs: feet position, `ledge_hang_offset` out from the wall.
var hang := Vector3.ZERO
## Where a pull-up would put the feet.
var stand := Vector3.ZERO
## True when the top has room to stand on.
var standable := false
var reason := "none"


static func describe(p: LedgeProbe) -> String:
	return "ledge=%s h=%.2f stand=%s (%s)" % [p.found, p.height, p.standable, p.reason]


## Look for a catchable lip ahead of `origin` (the runner's feet).
static func find(space: PhysicsDirectSpaceState3D, origin: Vector3, forward: Vector3,
		radius: float, mask: int, exclude: Array[RID], tuning: MovementTuning,
		speed := 0.0) -> LedgeProbe:
	var out := LedgeProbe.new()
	var dir := Vector3(forward.x, 0.0, forward.z)
	if dir.length() < 0.01:
		out.reason = "no-direction"
		return out
	dir = dir.normalized()
	var reach := radius + tuning.ledge_reach + speed * tuning.ledge_reach_per_speed

	# Sweep the catchable band from top down; the first lip found is the one the hands meet.
	var band := tuning.ledge_max_height - tuning.ledge_min_height
	var step := band / float(ROWS)
	var face := Vector3.ZERO
	var normal_out := Vector3.ZERO
	var hit := false
	var lip_y := 0.0
	for i in ROWS + 1:
		var h := tuning.ledge_min_height + step * float(i)
		var from := origin + Vector3.UP * h
		var probe := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				from, from + dir * reach, mask, exclude))
		if probe.is_empty() or absf(probe.normal.y) > 0.5:
			continue
		face = probe.position
		normal_out = probe.normal
		lip_y = h
		hit = true
		break
	if not hit:
		out.reason = "no-face"
		return out

	var flat := Vector3(normal_out.x, 0.0, normal_out.z)
	if flat.length() < 0.3:
		out.reason = "odd-normal"
		return out
	flat = flat.normalized()
	# The wall's top runs away from the runner: inward is -flat.
	var inward := -flat
	# Step down from above the face to find the actual lip, a hair inside it.
	var inner := face - flat * 0.09
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(inner.x, origin.y + tuning.ledge_max_height + 0.35, inner.z),
			Vector3(inner.x, origin.y + 0.2, inner.z), mask, exclude))
	if down.is_empty() or down.normal.y < 0.7:
		out.reason = "no-lip"
		return out
	var height: float = down.position.y - origin.y
	if height < tuning.ledge_min_height - 0.15 or height > tuning.ledge_max_height + 0.15:
		out.reason = "lip-out-of-band"
		return out
	out.point = down.position
	out.normal = flat
	out.height = height
	out.hang = Vector3(down.position.x, down.position.y - tuning.ledge_hang_drop, down.position.z) \
			+ flat * (radius + tuning.ledge_hang_offset - 0.02)

	# The wall under the lip must be solid for a body's height, or this is a shelf in mid-air.
	var below := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			out.point - flat * 0.06 + Vector3.UP * 0.02,
			out.point - flat * 0.06 - Vector3.UP * (tuning.ledge_hang_drop + 0.2), mask, exclude))
	if below.is_empty():
		out.reason = "no-wall"
		return out
	# The body must fit where it will hang.
	if not _fits(space, out.hang + flat * 0.02, tuning.crouch_height, radius, mask, exclude):
		out.reason = "hang-clips"
		return out
	# Standable top: room behind the lip and head clearance for the full body.
	var top_probe := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			out.point + inward * 0.45 + Vector3.UP * 0.05,
			out.point + inward * 0.45 - Vector3.UP * 1.2, mask, exclude))
	var top_y: float = top_probe.position.y if not top_probe.is_empty() else -INF
	var level := not top_probe.is_empty() and absf(top_y - down.position.y) < 0.2
	out.stand = Vector3(out.point.x, down.position.y + 0.01, out.point.z) + inward * (radius + 0.24)
	out.standable = level and _fits(space, out.stand, tuning.stand_height, radius, mask, exclude) \
			and _fits(space, out.stand + inward * 0.35, tuning.stand_height, radius, mask, exclude)
	out.found = true
	out.reason = "ok" if out.standable else "hang-only"
	return out


## Which way can the runner shimmy from a hang: -1 left, 1 right, 0 neither.
static func shimmy(space: PhysicsDirectSpaceState3D, hang_feet: Vector3, normal: Vector3,
		side: float, radius: float, mask: int, exclude: Array[RID], tuning: MovementTuning) -> bool:
	var along := normal.cross(Vector3.UP).normalized() * side
	var from := hang_feet + Vector3.UP * (tuning.ledge_hang_drop - 0.1)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			from + Vector3.UP * 0.6, from + Vector3.UP * 0.6 + along * 0.55, mask, exclude))
	if hit.is_empty() or absf(hit.normal.y) > 0.5:
		return false
	var beyond := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			hang_feet + Vector3.UP * (tuning.ledge_hang_drop + 0.05) + along * (radius * 0.9),
			hang_feet + Vector3.UP * (tuning.ledge_hang_drop + 0.05) + along * (radius * 0.9)
			+ normal * (radius + 0.3), mask, exclude))
	return not beyond.is_empty()


static func _fits(space: PhysicsDirectSpaceState3D, at: Vector3, height: float, radius: float,
		mask: int, exclude: Array[RID]) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = radius * 0.9
	shape.height = maxf(height, radius * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (shape.height * 0.5 + 0.03))
	query.collision_mask = mask
	query.exclude = exclude
	query.collide_with_areas = false
	return space.intersect_shape(query, 1).is_empty()


## Count the ledges on a structure: used by the gym tests to prove detection finds them on the
## level kits rather than only on hand-placed boxes. `origin_y` is the height of a probing runner's
## feet, so the grid samples every approach to lips between `ledge_min_height` and
## `ledge_max_height` above that floor.
static func survey(space: PhysicsDirectSpaceState3D, centre: Vector3, extent: float, origin_y: float,
		mask: int, exclude: Array[RID], tuning: MovementTuning) -> int:
	var count := 0
	var step := 0.5
	var x := -extent
	while x <= extent:
		var z := -extent
		while z <= extent:
			for k in 4:
				var angle := TAU * 0.25 * float(k)
				var dir := Vector3(cos(angle), 0.0, sin(angle))
				var at := Vector3(centre.x + x, origin_y, centre.z + z)
				var p := find(space, at, dir, tuning.capsule_radius, mask, exclude, tuning, 0.0)
				if p.found:
					count += 1
			z += step
		x += step
	return count
