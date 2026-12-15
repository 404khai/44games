## The traversal state machine: scripted moves that take the body over, around and up obstacles.
##
## Owned by `ThirdPersonCharacter`, which delegates a frame to it whenever `busy()`. Every move is
## built from a probe (`ObstacleProbe` / `LedgeProbe`) that already proved the landing is free, so
## moves never push the body into geometry and never need correcting mid-move. Each one has a
## watchdog: if a move outlives `tuning.traversal_timeout` it aborts to a clean fall, so the
## controller can never be left wedged in a traversal state.
##
## Positions written here are feet positions (the body origin sits at the feet).
class_name ParkourTraversal
extends RefCounted

## A scripted move began. `detail` carries the probe numbers for audio/VFX and tests.
signal move_started(move: StringName, detail: Dictionary)
## A move ended. `exit_speed` is the forward speed the controller should hand back to locomotion.
signal move_finished(move: StringName, exit_speed: float, detail: Dictionary)
## The move wants a different capsule height for its duration (dives, mantles).
signal capsule_requested(height: float)
## A button press that a probe refused, with the reason. Tests assert on this.
signal refused_move(move: StringName, reason: StringName)
## A hang or a climb needs a drip of stamina; the controller owns the meter.
signal stamina_spent(amount: float)
## Share of the meter the controller has left (0..1), mirrored here so a move can be refused.
var stamina_share := 1.0

enum State { IDLE, TRANSIT, HANG, CLIMB, LADDER }

const MOVE_HURDLE := &"hurdle"
const MOVE_SPEED_VAULT := &"speed_vault"
const MOVE_CRATE_VAULT := &"crate_vault"
const MOVE_DIVE := &"dive"
const MOVE_MANTLE := &"mantle"
const MOVE_PULL_UP := &"pull_up"
const MOVE_LEDGE_VAULT := &"ledge_vault"
const MOVE_CLIMB := &"climb"
const MOVE_LADDER := &"ladder"
const MOVE_DROP := &"drop"

var body: CharacterBody3D
var tuning: MovementTuning
var mask := 1
var radius := 0.35

var state: State = State.IDLE
## Which scripted move is running, or the last one that ran.
var move: StringName = &""
var elapsed := 0.0
var last_probe: ObstacleProbe
var last_ledge: LedgeProbe
var last_refusal: StringName = &""
var hang_time := 0.0
var climb_area: ClimbSurface

var _forward := Vector3.FORWARD
var _path: PackedVector3Array = PackedVector3Array()
var _path_index := 0
var _move_speed := 5.0
var _climb_speed := 2.0
var _exit_retain := 0.7
var _enter_speed := 0.0
var _hang: LedgeProbe
var _climb_normal := Vector3.ZERO
var _climb_top := 0.0
var _climb_start_y := 0.0
## Why the last climb let go. Read by the gym and the tests.
var last_detach: StringName = &""
var _dive_burn := 0.0
var _crouch_exit := false
var _capsule_h := -1.0
var _shimmy_axis := 0.0
var _ladder_top := 0.0
var _blocked := 0


func _init(host: CharacterBody3D, tune: MovementTuning) -> void:
	body = host
	tuning = tune
	mask = host.collision_mask
	radius = tune.capsule_radius


func busy() -> bool:
	return state != State.IDLE


## The locomotion state name for the current move, so the HUD and anim hooks read it directly.
func state_name() -> StringName:
	match state:
		State.HANG:
			return &"hang"
		State.CLIMB:
			return &"climb"
		State.LADDER:
			return &"ladder"
		State.TRANSIT:
			match move:
				MOVE_MANTLE:
					return &"mantle"
				MOVE_DIVE:
					return &"dive"
				MOVE_PULL_UP, MOVE_LEDGE_VAULT:
					return &"mantle"
				_:
					return &"vault"
	return &"idle"


## Direction the current move is travelling.
func forward() -> Vector3:
	return _forward


func hanging() -> bool:
	return state == State.HANG


func climbing() -> bool:
	return state == State.CLIMB or state == State.LADDER


func _space() -> PhysicsDirectSpaceState3D:
	return body.get_world_3d().direct_space_state


func _exclude() -> Array[RID]:
	return [body.get_rid()]


# --- Entry points ----------------------------------------------------------------------------

## Start the move a probe found. False (with `last_refusal` set) if the probe has no move in it.
func start_from_probe(probe: ObstacleProbe, forward: Vector3, momentum := 0.0) -> bool:
	last_probe = probe
	if probe == null or not probe.is_move():
		_refuse(&"traverse", &"no-move")
		return false
	_forward = Vector3(forward.x, 0.0, forward.z)
	if _forward.length() < 0.01:
		_forward = Vector3.FORWARD
	_forward = _forward.normalized()
	_enter_speed = maxf(Vector2(body.velocity.x, body.velocity.z).length(), momentum)
	_crouch_exit = probe.crouched_exit
	_blocked = 0
	elapsed = 0.0
	var feet := body.global_position
	match probe.kind:
		ObstacleProbe.Kind.HURDLE:
			move = MOVE_HURDLE
			_move_speed = tuning.hurdle_speed
			_climb_speed = tuning.mantle_climb_speed
			_exit_retain = tuning.hurdle_exit_retain
		ObstacleProbe.Kind.SPEED_VAULT:
			move = MOVE_SPEED_VAULT
			_move_speed = tuning.speed_vault_speed
			_climb_speed = tuning.mantle_climb_speed
			_exit_retain = tuning.speed_vault_exit_retain
		ObstacleProbe.Kind.CRATE_VAULT:
			move = MOVE_CRATE_VAULT
			_move_speed = tuning.crate_vault_speed
			_climb_speed = tuning.mantle_climb_speed
			_exit_retain = tuning.crate_vault_exit_retain
		ObstacleProbe.Kind.MANTLE:
			move = MOVE_MANTLE
			_move_speed = tuning.vault_travel_speed
			_climb_speed = tuning.mantle_climb_speed
			_exit_retain = tuning.mantle_exit_retain
		ObstacleProbe.Kind.DIVE_WINDOW:
			return _start_dive(probe)
		_:
			_refuse(&"traverse", &"kind:" + String(probe.reason))
			return false

	if move != MOVE_MANTLE:
		_state(State.TRANSIT)
		_build_vault_path(feet, probe)
		body.velocity = Vector3.ZERO
		move_started.emit(move, _detail(probe))
		return true
	_state(State.TRANSIT)
	_build_mantle_path(feet, probe)
	body.velocity = Vector3.ZERO
	move_started.emit(move, _detail(probe))
	return true


func try_grab(ledge: LedgeProbe) -> bool:
	if ledge == null or not ledge.found:
		_refuse(&"grab", &"no-ledge")
		return false
	if state != State.IDLE:
		return false
	if stamina_share <= 0.001:
		_refuse(&"grab", &"exhausted")
		return false
	last_ledge = ledge
	_hang = ledge
	hang_time = 0.0
	elapsed = 0.0
	move = &"ledge_grab"
	_forward = -ledge.normal
	body.velocity = Vector3.ZERO
	body.global_position = ledge.hang
	_state(State.HANG)
	stamina_spent.emit(tuning.ledge_grab_cost)
	move_started.emit(&"ledge_grab", _detail(null))
	return true


func try_climb(area: ClimbSurface, normal: Vector3, face := Vector3.ZERO) -> bool:
	if area == null or state != State.IDLE:
		return false
	climb_area = area
	_climb_normal = Vector3(normal.x, 0.0, normal.z).normalized()
	_forward = -_climb_normal
	# Attach at the wall, not where the body happened to be standing: that is what makes the climb
	# read as a climb and keeps the surface check inside its reach.
	if face != Vector3.ZERO and area.kind != ClimbSurface.Kind.LADDER:
		body.global_position = Vector3(face.x, body.global_position.y, face.z) \
				+ _climb_normal * (radius + 0.06)
	_climb_top = area.resolve_top(_space(), mask, _exclude())
	if area.kind != ClimbSurface.Kind.LADDER \
			and _climb_top - body.global_position.y < tuning.climb_start_min:
		climb_area = null
		_refuse(&"climb", &"too-low")
		return false
	_ladder_top = _climb_top
	_enter_speed = 0.0
	elapsed = 0.0
	hang_time = 0.0
	_climb_start_y = body.global_position.y
	if area.kind == ClimbSurface.Kind.LADDER:
		move = MOVE_LADDER
		body.global_position = _ladder_attach_point(area)
		body.velocity = Vector3.ZERO
		_state(State.LADDER)
	else:
		move = MOVE_CLIMB
		_state(State.CLIMB)
	move_started.emit(move, _detail(null))
	return true


## Jump pressed while a move, hang or climb owns the body. Returns true if it was consumed.
func jump(wish := Vector3.ZERO) -> bool:
	match state:
		State.HANG:
			var vault_up := wish.length() > 0.25
			if _hang != null and _hang.standable:
				_state(State.TRANSIT)
				move = MOVE_LEDGE_VAULT if vault_up else MOVE_PULL_UP
				var feet := body.global_position
				_path = PackedVector3Array([feet,
						Vector3(feet.x, _hang.point.y + 0.08, feet.z), _hang.stand])
				_path_index = 0
				var rise: float = maxf(_hang.point.y + 0.08 - feet.y, 0.1)
				var duration := tuning.ledge_vault_up_time if vault_up else tuning.ledge_pull_up_time
				_climb_speed = rise / maxf(duration, 0.05)
				_move_speed = _climb_speed
				_exit_retain = tuning.mantle_exit_retain
				elapsed = 0.0
				body.velocity = Vector3.ZERO
				move_started.emit(move, _detail(null))
				return true
			drop()
			return true
		State.CLIMB, State.LADDER:
			_detach_climb()
			return true
		State.TRANSIT:
			# A press inside the first moments of a vault is the player taking the jump back.
			if elapsed < tuning.vault_cancel_time and move != MOVE_DIVE:
				abort(true)
				return false
	return false


## Crouch pressed while hanging drops the runner.
func drop() -> void:
	if state != State.HANG:
		return
	var from := body.global_position
	_finish(MOVE_DROP, 0.0)
	body.global_position = from
	body.velocity = Vector3.DOWN * 0.5 + _forward * 0.8


func shimmy(axis: float) -> void:
	if state != State.HANG:
		return
	_shimmy_axis = clampf(axis, -1.0, 1.0)


## Abort whatever is running. `to_jump` hands the body back under gravity so the controller's own
## jump can fire on the next frame.
func abort(to_jump := false) -> void:
	if state == State.IDLE:
		return
	if _capsule_h > 0.0:
		capsule_requested.emit(_capsule_h)
		_capsule_h = -1.0
	var ended := move
	_state(State.IDLE)
	move = &""
	_blocked = 0
	_path.clear()
	body.velocity = Vector3.ZERO if not to_jump else Vector3.UP * 0.01
	move_finished.emit(ended, 0.0, {"aborted": true})


# --- Frame -----------------------------------------------------------------------------------

## Advance a scripted move. Returns true when the traversal owns the body this frame.
func step(delta: float, wish: Vector3, toward := 0.0) -> bool:
	if state == State.IDLE:
		return false
	elapsed += delta
	# Only scripted moves are on the clock. A hang ends when the arms give out and a climb ends at
	# the top of its surface, so the timeout must not cut either short.
	if state == State.TRANSIT and elapsed > tuning.traversal_timeout:
		abort()
		return false
	match state:
		State.TRANSIT:
			return _step_transit(delta)
		State.HANG:
			_step_hang(delta)
			return true
		State.CLIMB:
			_step_climb(delta, wish)
			return true
		State.LADDER:
			_step_ladder(delta, wish, toward)
			return true
	return false


func _step_transit(delta: float) -> bool:
	if _path.is_empty():
		_finish(move, _enter_speed * _exit_retain)
		return false
	var goal := _path[_path_index]
	var to := goal - body.global_position
	var speed := _speed_for(to)
	var step_vec := to.normalized() * minf(speed * delta, to.length())
	var local_forward := Vector3(to.x, 0.0, to.z)
	if local_forward.length() > 0.05:
		_forward = local_forward.normalized()
	if step_vec.length() > 0.0001:
		if body.move_and_collide(step_vec) != null:
			_blocked += 1
			if _blocked > 4:
				abort()
				return false
		else:
			_blocked = 0
	if body.global_position.distance_to(goal) < 0.06:
		_path_index += 1
		if _path_index >= _path.size():
			_finish(move, _enter_speed * _exit_retain)
			return false
	return true


func _step_hang(delta: float) -> void:
	hang_time += delta
	stamina_spent.emit(tuning.hang_drain * delta)
	body.velocity = Vector3.ZERO
	if hang_time > tuning.hang_max_time:
		drop()
		return
	if absf(_shimmy_axis) < 0.05 or _hang == null:
		return
	var along := Vector3.UP.cross(_hang.normal).normalized() * _shimmy_axis
	var want := along * tuning.ledge_shimmy_speed * delta
	if body.move_and_collide(want) != null:
		_shimmy_axis = 0.0
		return
	# The lip has to keep going: step down onto it from above at the new spot, or step back.
	var plane := body.global_position - _hang.normal * (radius + tuning.ledge_hang_offset)
	var lip_y := body.global_position.y + tuning.ledge_hang_drop
	var lip := _space().intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(plane.x, lip_y + 0.45, plane.z) - _hang.normal * 0.12,
			Vector3(plane.x, lip_y - 0.35, plane.z) - _hang.normal * 0.12, mask, _exclude()))
	if lip.is_empty() or lip.normal.y < 0.7:
		body.global_position -= want
		_shimmy_axis = 0.0
		return
	_hang.point = lip.position


func _step_climb(delta: float, wish: Vector3) -> void:
	# Forward on the stick climbs; side input sidesteps; pulling back lets go.
	var up := -wish.z
	var side := wish.x
	if up < -0.4:
		last_detach = &"released"
		_detach_climb()
		return
	# The top comes first: a climb that reaches the end of its run mounts, it does not fall off.
	if body.global_position.y >= _climb_top - 0.35:
		_top_out()
		return
	if body.global_position.y - _climb_start_y > tuning.climb_max_height:
		_top_out()
		return
	# The surface must still be there, still be near-vertical, and the body must not have drifted
	# off the region it attached to.
	var chest := body.global_position + Vector3.UP * (tuning.stand_height * 0.5)
	var face := _space().intersect_ray(PhysicsRayQueryParameters3D.create(
			chest, chest + _climb_normal * -1.0 * (radius + 0.75), mask, _exclude()))
	if face.is_empty():
		last_detach = &"no-surface"
		_top_out()
		return
	if absf(face.normal.y) > sin(tuning.climb_max_surface_angle):
		last_detach = &"overhang"
		_detach_climb()
		return
	if climb_area != null \
			and absf((body.global_position - climb_area.global_position).dot(
					climb_area.global_basis.x)) > climb_area.lateral_tolerance:
		last_detach = &"drift"
		_detach_climb()
		return
	var motion := Vector3.UP * (maxf(up, 0.0) * tuning.climb_speed * delta) \
			+ _climb_normal.cross(Vector3.UP).normalized() * (side * tuning.climb_side_speed * delta)
	if motion.length() > 0.0001:
		body.move_and_collide(motion)
	stamina_spent.emit(tuning.climb_drain * delta)


func _step_ladder(delta: float, wish: Vector3, _toward: float) -> void:
	var up := -wish.z
	var vertical := up * (tuning.ladder_speed if up > 0.0 else tuning.ladder_descend_speed) * delta
	body.move_and_collide(Vector3.UP * vertical)
	if up < -0.5 and body.is_on_floor():
		_finish(MOVE_LADDER, 0.0)
		return
	if body.global_position.y >= _ladder_top - tuning.ladder_top_mantle * 0.5:
		_top_out()


# --- Building the moves ----------------------------------------------------------------------

func _build_vault_path(feet: Vector3, probe: ObstacleProbe) -> void:
	var plane_y: float = probe.top.y + _crest_clearance(probe)
	# Up beside the face, across the top and out past the far edge: an L-shaped path never cuts a
	# corner of the obstacle the way a straight diagonal would.
	var rise := Vector3(feet.x, plane_y, feet.z)
	var across := probe.top + _forward * (probe.depth + 0.4)
	across.y = plane_y
	_path = PackedVector3Array([feet, rise, across, probe.landing + Vector3.UP * 0.02])
	_path_index = 0


func _crest_clearance(probe: ObstacleProbe) -> float:
	if move == MOVE_HURDLE:
		return 0.16
	if move == MOVE_SPEED_VAULT:
		return 0.2
	return 0.12


func _build_mantle_path(feet: Vector3, probe: ObstacleProbe) -> void:
	# A mantle ends on the obstacle, not past it: rise beside the face, then step onto the top.
	var lift := Vector3(feet.x, probe.top.y + 0.08, feet.z)
	var onto := probe.stand_point if probe.top_standable else probe.landing + Vector3.UP * 0.02
	_path = PackedVector3Array([feet, lift, onto])
	_path_index = 0


## A dive is scripted, not ballistic: the body is pulled through the opening with a short capsule,
## so it cannot catch the sill or the header on the way. The session it leaves the runner with is a
## sprint, which is the point of diving a window rather than vaulting it.
func _start_dive(probe: ObstacleProbe) -> bool:
	move = MOVE_DIVE
	_move_speed = maxf(tuning.dive_speed, _enter_speed * 0.95)
	_climb_speed = tuning.dive_climb_speed
	_exit_retain = tuning.dive_exit_retain
	_capsule_h = tuning.dive_capsule_height
	capsule_requested.emit(_capsule_h)
	_state(State.TRANSIT)
	elapsed = 0.0
	var inward := -Vector3(probe.normal.x, 0.0, probe.normal.z).normalized()
	var feet := body.global_position
	var pass_y: float = probe.sill + maxf((probe.opening - probe.sill) - tuning.dive_capsule_height,
			0.0) * 0.5
	var enter := Vector3(probe.face.x - inward.x * (radius + 0.12), pass_y + 0.02,
			probe.face.z - inward.z * (radius + 0.12))
	var exit_at := Vector3(probe.face.x + inward.x * (radius + 0.18), pass_y + 0.02,
			probe.face.z + inward.z * (radius + 0.18))
	var land := probe.landing + Vector3.UP * 0.02
	_path = PackedVector3Array([feet, enter, exit_at, land])
	_path_index = 0
	body.velocity = Vector3.ZERO
	move_started.emit(move, _detail(probe))
	return true


func _finish(ended: StringName, exit_speed: float) -> void:
	_blocked = 0
	if _capsule_h > 0.0:
		capsule_requested.emit(_capsule_h)
		_capsule_h = -1.0
	_state(State.IDLE)
	_path.clear()
	_path_index = 0
	var detail := _detail(last_probe)
	if ended == MOVE_DIVE:
		body.velocity = _forward * exit_speed
	else:
		body.velocity = _forward * exit_speed
	move_finished.emit(ended, exit_speed, detail)
	move = &""


## Climbing reached the top of the surface: step onto it if there is somewhere to stand, else hang
## from the lip, else let go.
func _top_out() -> void:
	var feet := body.global_position
	var ahead := feet + _forward * (radius + 0.55)
	var under := _space().intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(ahead.x, feet.y + 1.6, ahead.z),
			Vector3(ahead.x, feet.y - 1.0, ahead.z), mask, _exclude()))
	if not under.is_empty() and under.normal.y > 0.7:
		var top_y: float = under.position.y
		var stand := Vector3(ahead.x, top_y + 0.02, ahead.z) + _forward * (radius + 0.22)
		if top_y - feet.y >= -0.6 and top_y - feet.y <= tuning.mantle_max_height + 0.5 \
				and ObstacleProbe._body_fits(_space(), stand, tuning.stand_height, radius, mask,
						_exclude()):
			var ended := move
			_state(State.TRANSIT)
			move = MOVE_MANTLE
			_path = PackedVector3Array([feet, Vector3(feet.x, top_y + 0.06, feet.z), stand])
			_path_index = 0
			_move_speed = tuning.vault_travel_speed
			_climb_speed = tuning.mantle_climb_speed
			_exit_retain = tuning.mantle_exit_retain
			_enter_speed = 0.0
			elapsed = 0.0
			body.velocity = Vector3.ZERO
			move_started.emit(move, {"height": top_y - feet.y, "from": ended})
			return
	var probe := LedgeProbe.find(_space(), body.global_position - _climb_normal * 0.1,
			-_climb_normal, radius, mask, _exclude(), tuning, 0.0)
	if probe.found:
		if probe.standable:
			last_ledge = probe
			_hang = probe
			_state(State.TRANSIT)
			move = MOVE_LEDGE_VAULT
			var from := body.global_position
			_path = PackedVector3Array([from,
					Vector3(from.x, probe.point.y + 0.08, from.z), probe.stand])
			_path_index = 0
			_move_speed = 2.6
			_climb_speed = 2.3
			_exit_retain = tuning.mantle_exit_retain
			move_started.emit(move, _detail(null))
			return
		try_grab(probe)
		return
	_finish(move, 0.0)


func _detach_climb() -> void:
	var ended := move
	var push := _climb_normal * tuning.climb_detach_push + Vector3.UP * tuning.climb_detach_up
	_state(State.IDLE)
	move = &""
	body.velocity = push
	move_finished.emit(ended, 0.0, {"detached": true})


func _ladder_attach_point(area: ClimbSurface) -> Vector3:
	var out := area.face_normal()
	var at := area.global_position + out * (radius + area.stand_off)
	at.y = body.global_position.y
	_ladder_top = area.resolve_top(_space(), mask, _exclude())
	return at


func _speed_for(to: Vector3) -> float:
	if absf(to.y) > Vector3(to.x, 0.0, to.z).length():
		return _climb_speed
	return _move_speed


func _state(next: State) -> void:
	if next == State.IDLE and state != State.IDLE:
		_shimmy_axis = 0.0
	state = next


func _refuse(which: StringName, reason: StringName) -> void:
	last_refusal = reason
	refused_move.emit(which, reason)


func _detail(probe: ObstacleProbe) -> Dictionary:
	var detail := {
		"state": State.keys()[state],
		"height": probe.height if probe else (_hang.height if _hang else 0.0),
		"depth": probe.depth if probe else 0.0,
		"clearance": probe.clearance if probe else 0.0,
		"entry_speed": _enter_speed,
		"crouched": _crouch_exit,
	}
	return detail
