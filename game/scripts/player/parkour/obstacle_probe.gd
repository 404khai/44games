## What is in front of the runner, measured properly.
##
## The one-button traversal system never guesses from a single ray. `probe()` casts a fan across
## the runner's height to find the face, measures how deep the top is, checks the head clearance
## over it and the standing space on the far side, and only then says which move fits. A move whose
## landing would clip is refused outright rather than played and corrected.
##
## Everything is in world space; heights are measured from the runner's feet (`origin.y`).
class_name ObstacleProbe
extends RefCounted

enum Kind {
	NONE,        ## nothing traversable in reach
	HURDLE,      ## low thin rail: feet-first hop, keeps speed
	SPEED_VAULT, ## one hand, waist-high and thin: carries sprint momentum
	CRATE_VAULT, ## both hands, waist-high and deep: a small momentum cost
	DIVE_WINDOW, ## an opening with a sill: a running dive through it
	MANTLE,      ## chest-to-head height with a standable top: pull up on it
	LEDGE,       ## too tall to mount from here, but the edge is in hand
}

## Height fan used by the opening-finding pass, as metres above the feet.
const FAN := [0.35, 0.75, 1.15, 1.55, 1.95, 2.3]
## The face pass sweeps small spheres up the body instead of shooting rays, so thin geometry (a
## railing, a rail top, a pipe) cannot slip between two rays and go unseen.
const SWEEP_HEIGHTS := [0.3, 0.6, 0.9, 1.2, 1.5, 1.8, 2.1, 2.4]
const SWEEP_RADIUS := 0.16
## Down-rays is granular; the top can be found between rows.
const EDGE_STEP := 0.12
const EDGE_STEPS := 14

var kind: Kind = Kind.NONE
## Top of the obstacle above the feet. 0 when no top was found.
var height := 0.0
## How far the top surface runs away from the approach, before its far edge.
var depth := 0.0
## Free space between the top and whatever hangs over it.
var clearance := 0.0
## Where the body ends up after the move (feet position on the landing surface).
var landing := Vector3.ZERO
## Free standing room past the far edge, measured from that edge.
var landing_depth := 0.0
var normal := Vector3.BACK
var top := Vector3.ZERO
var face := Vector3.ZERO
## Low band of a window: sill height and head of the opening.
var sill := 0.0
var opening := 0.0
## True when the top is flat and wide enough to stand on.
var standable := false
## True when the body only fits on the landing crouched (a low tunnel beyond the obstacle).
var crouched_exit := false
## A standing point on the obstacle's own top, used by mantles and climb top-outs.
var stand_point := Vector3.ZERO
## True when the top has room to stand on (`stand_point` is valid).
var top_standable := false
## Short reason the probe is what it is; tests assert on these.
var reason := "none"

static var _shape: CapsuleShape3D
static var _query: PhysicsShapeQueryParameters3D


func is_move() -> bool:
	return kind != Kind.NONE and kind != Kind.LEDGE


func describe() -> String:
	return "%s h=%.2f d=%.2f c=%.2f land=%.2f (%s)" % [
		Kind.keys()[kind], height, depth, clearance, landing_depth, reason]


## Cast the fan and classify. `speed` widens the reach so a running approach triggers a stride
## earlier than a standing one.
static func probe(space: PhysicsDirectSpaceState3D, origin: Vector3, forward: Vector3,
		radius: float, mask: int, exclude: Array[RID], tuning: MovementTuning,
		speed := 0.0, crouch_height := -1.0) -> ObstacleProbe:
	var out := ObstacleProbe.new()
	var dir := Vector3(forward.x, 0.0, forward.z)
	if dir.length() < 0.01:
		out.reason = "no-direction"
		return out
	dir = dir.normalized()
	var reach := radius + tuning.vault_reach + speed * tuning.vault_reach_per_speed

	# 1. The face: the nearest vertical surface the body would meet on the way forward.
	var sweep := _face_sweep(space, origin, dir, reach, mask, exclude)
	if sweep.is_empty():
		out.reason = "no-face"
		return out
	var hit_face: Vector3 = sweep.point
	var hit_normal: Vector3 = sweep.normal
	out.face = hit_face
	out.normal = hit_normal
	var flat_normal := Vector3(hit_normal.x, 0.0, hit_normal.z)
	if flat_normal.length() < 0.3:
		out.reason = "odd-normal"
		return out
	flat_normal = flat_normal.normalized()
	# The hit normal points back at the runner; everything past the face is in -normal.
	var inward := -flat_normal
	# A face we are already too far past (a jamb beside us) is not an obstacle ahead.
	if (hit_face - origin).dot(dir) < -radius * 0.5:
		out.reason = "behind"
		return out

	# 2. A window: a free band between a solid sill and a solid head, with open air beyond.
	if _probe_window(space, origin, dir, radius, mask, exclude, tuning, out):
		out.landing = _ground_beyond(space, origin, dir, hit_face, reach + 0.9, mask, exclude, out)
		var crouch := crouch_height if crouch_height > 0.0 else tuning.crouch_height
		if not _body_fits(space, out.landing, crouch, radius, mask, exclude):
			out.kind = Kind.NONE
			out.reason = "clips-landing"
		return out

	# 3. The top: how high, how deep, and is there room over it.
	var top_hit := _top_at(space, origin, dir, hit_face, inward, 0.0, radius, mask, exclude)
	if top_hit.is_empty():
		out.reason = "no-top"
		out.height = _wall_height(space, origin, dir, hit_face, mask, exclude, tuning)
		if out.height >= tuning.ledge_min_height and out.height <= tuning.ledge_max_height:
			out.kind = Kind.LEDGE
			out.reason = "wall-in-hand"
		return out
	out.top = top_hit.position
	out.height = top_hit.position.y - origin.y
	if out.height < tuning.traverse_min_height:
		out.reason = "step"
		return out

	var far := _far_edge(space, origin, dir, inward, hit_face, top_hit.position.y, mask, exclude)
	out.depth = maxf(0.05, far)
	out.clearance = _clearance_over(space, origin, dir, hit_face, inward, out.depth,
			top_hit.position.y, mask, exclude)

	# 4. The landing: standing room past the far edge, and can the body stand there.
	var land_from := hit_face + inward * (out.depth + 0.01)
	var land_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(land_from.x, top_hit.position.y + 0.35, land_from.z),
			Vector3(land_from.x, top_hit.position.y - 3.2, land_from.z), mask, exclude))
	if land_hit.is_empty() or land_hit.normal.y < 0.7:
		out.reason = "no-landing"
		return out
	out.landing = land_hit.position + inward * (radius + 0.06)
	var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			out.landing + Vector3.UP * 0.4, out.landing + inward * 4.0 + Vector3.UP * 0.4,
			mask, exclude))
	out.landing_depth = 4.0 if back.is_empty() else (back.position - out.landing).length()
	if out.landing_depth < tuning.vault_landing_depth:
		out.reason = "no-room-beyond"
		return out
	var crouch := crouch_height if crouch_height > 0.0 else tuning.crouch_height
	if not _body_fits(space, out.landing, crouch, radius, mask, exclude):
		out.reason = "clips-landing"
		return out
	out.crouched_exit = not _body_fits(space, out.landing, tuning.stand_height, radius, mask,
			exclude)
	out.standable = out.landing_depth >= tuning.vault_landing_depth
	# Standing on the obstacle itself: far enough in from both edges for the capsule.
	var inset: float = clampf(out.depth - radius - 0.08, 0.0, out.depth * 0.6)
	if inset >= radius * 0.5:
		var on_top := hit_face + inward * inset
		var spot := Vector3(on_top.x, out.top.y + 0.02, on_top.z)
		if _body_fits(space, spot, tuning.stand_height, radius, mask, exclude):
			out.stand_point = spot
			out.top_standable = true

	out.kind = classify(out, tuning, speed)
	out.reason = Kind.keys()[out.kind].to_lower()
	return out


## Pick the move the measured geometry deserves. Called by `probe()`; also used by the gym tests.
static func classify(p: ObstacleProbe, tuning: MovementTuning, speed: float) -> Kind:
	if p.sill > 0.0:
		return Kind.DIVE_WINDOW
	var over_head := p.clearance < tuning.vault_head_clearance
	if not p.standable or over_head:
		return Kind.NONE
	if p.height <= tuning.hurdle_max_height and p.depth <= 0.42:
		return Kind.HURDLE
	if p.height <= tuning.speed_vault_max_height:
		return Kind.SPEED_VAULT if p.depth <= 0.55 and speed >= tuning.run_speed * 0.6 \
			else Kind.CRATE_VAULT
	if p.height <= tuning.crate_vault_max_height:
		return Kind.CRATE_VAULT if p.depth <= tuning.vault_max_depth else Kind.NONE
	if p.height <= tuning.mantle_max_height:
		return Kind.MANTLE
	if p.height >= tuning.ledge_min_height and p.height <= tuning.ledge_max_height:
		return Kind.LEDGE
	return Kind.NONE


# --- pieces ---------------------------------------------------------------------------------

## Find the nearest vertical face: sweep a small sphere up the body's height to prove something is
## there (thin geometry cannot slip between spheres), then shoot a ray at that exact height for the
## precise contact point and normal.
static func _face_sweep(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3,
		reach: float, mask: int, exclude: Array[RID]) -> Dictionary:
	var shape := SphereShape3D.new()
	shape.radius = SWEEP_RADIUS
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = shape
	probe.collision_mask = mask
	probe.exclude = exclude
	probe.collide_with_areas = false
	var best := {}
	var best_travel := INF
	for h: float in SWEEP_HEIGHTS:
		var from := origin + Vector3.UP * h
		probe.transform = Transform3D(Basis.IDENTITY, from)
		probe.motion = dir * reach
		var fractions := space.cast_motion(probe)
		if fractions.is_empty() or fractions[0] >= 1.0:
			continue
		var travel: float = reach * fractions[0]
		if travel >= best_travel:
			continue
		var hit := {}
		for offset in [0.0, -0.07, 0.07, -0.14, 0.14]:
			var probe_from := from + Vector3.UP * float(offset)
			hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(
					probe_from, probe_from + dir * (reach + 0.25), mask, exclude))
			if not hit.is_empty() and absf(hit.normal.y) <= 0.6:
				break
			hit = {}
		best_travel = travel
		if hit.is_empty() or absf(hit.normal.y) > 0.6:
			# A corner or a thin edge: the sweep proved something is there, so face it head-on.
			best = {"point": from + dir * travel, "normal": -dir, "travel": travel, "height": h}
			continue
		best = {"point": hit.position, "normal": hit.normal, "travel": travel, "height": h}
	return best


## Step down the face to find where the top is, right at the approach side.
static func _top_at(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, face: Vector3,
		inward: Vector3, insert: float, radius: float, mask: int,
		exclude: Array[RID]) -> Dictionary:
	var at := face + inward * (insert + 0.06)
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(at.x, origin.y + 3.2, at.z), Vector3(at.x, origin.y - 0.4, at.z), mask, exclude))


## Walk forward from the top's leading edge until the down-ray stops landing at the same height.
static func _far_edge(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3,
		inward: Vector3, face: Vector3, top_y: float, mask: int, exclude: Array[RID]) -> float:
	var last := 0.0
	for i in EDGE_STEPS:
		var d := EDGE_STEP * (i + 1)
		var at := face + inward * d
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				Vector3(at.x, top_y + 0.3, at.z), Vector3(at.x, top_y - 0.35, at.z), mask, exclude))
		if hit.is_empty() or absf(hit.position.y - top_y) > 0.12:
			return last
		last = d
	return last


## Free air from the top up to 2.4 m, sampled mid-surface.
static func _clearance_over(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3,
		face: Vector3, inward: Vector3, depth: float, top_y: float, mask: int,
		exclude: Array[RID]) -> float:
	var at := face + inward * maxf(depth * 0.5, 0.15)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(at.x, top_y + 0.08, at.z), Vector3(at.x, top_y + 2.4, at.z), mask, exclude))
	if hit.is_empty():
		return 2.4
	return hit.position.y - top_y


## A window is a free band with solid below and solid above, and open space at dive height beyond.
static func _probe_window(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3,
		radius: float, mask: int, exclude: Array[RID], tuning: MovementTuning,
		out: ObstacleProbe) -> bool:
	var reach := radius + tuning.vault_reach + 0.25
	var blocked: Array[bool] = []
	var h := 0.15
	while h <= tuning.window_head_max:
		var from := origin + Vector3.UP * h
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				from, from + dir * reach, mask, exclude))
		var solid := not hit.is_empty() and absf(hit.normal.y) < 0.6
		blocked.append(solid)
		h += 0.1
	# Find the lowest free band with solid below it.
	var first_free := -1
	for i in blocked.size():
		if not blocked[i]:
			first_free = i
			break
	if first_free <= 1:
		return false  # nothing solid below the opening: it is not a window, it is open floor
	var sill := 0.15 + 0.1 * float(first_free)
	var end := first_free
	while end < blocked.size() and not blocked[end]:
		end += 1
	var opening := 0.15 + 0.1 * float(end)
	if sill < tuning.window_sill_min or sill > tuning.window_sill_max:
		return false
	if opening - sill < tuning.dive_capsule_height:
		return false
	if end >= blocked.size():
		return false  # no wall above: walk through, do not dive
	# Space beyond the opening at body height must be free.
	var through_from := origin + Vector3.UP * (sill + 0.35)
	var far := through_from + dir * (reach + tuning.ledge_reach + 0.5)
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(
			through_from, far, mask, exclude)).is_empty():
		return false
	out.sill = sill
	out.opening = opening
	out.height = opening
	out.top = origin + Vector3.UP * sill
	out.kind = Kind.DIVE_WINDOW
	out.reason = "window"
	return true


static func _ground_beyond(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3,
		face: Vector3, distance: float, mask: int, exclude: Array[RID],
		out: ObstacleProbe) -> Vector3:
	var at := face + dir * distance
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(at.x, origin.y + 3.0, at.z), Vector3(at.x, origin.y - 3.0, at.z), mask, exclude))
	if hit.is_empty():
		out.landing_depth = 0.0
		return at
	out.landing_depth = 3.0
	return hit.position + dir * 0.05


static func _wall_height(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3,
		face: Vector3, mask: int, exclude: Array[RID], tuning: MovementTuning) -> float:
	var at := face + dir * 0.04
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(at.x, origin.y + 3.4, at.z), Vector3(at.x, origin.y, at.z), mask, exclude))
	if hit.is_empty():
		return tuning.mantle_max_height + 1.0
	return hit.position.y - origin.y


## A capsule sweep at `at` (feet) must be free, or the move would push the body into geometry.
static func _body_fits(space: PhysicsDirectSpaceState3D, at: Vector3, height: float, radius: float,
		mask: int, exclude: Array[RID]) -> bool:
	if _shape == null:
		_shape = CapsuleShape3D.new()
		_query = PhysicsShapeQueryParameters3D.new()
	_shape.radius = radius * 0.92
	_shape.height = maxf(height, radius * 2.0)
	_query.shape = _shape
	_query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (_shape.height * 0.5 + 0.02))
	_query.collision_mask = mask
	_query.exclude = exclude
	_query.collide_with_areas = false
	return space.intersect_shape(_query, 1).is_empty()
