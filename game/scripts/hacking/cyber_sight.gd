## The Neuromancer's cyber sight, and the quickhack layer built on it.
##
## Held, it tints the view, cages every enemy and every hackable surface in wireframe, resolves a
## target analysis, and runs quickhacks out of one shared bandwidth pool: the pool drains while the
## sight is up and while a hack is casting, then refills after a beat. Quickhacks are data
## (game/resources/hacking/quickhacks/), each with a cost, a cast time, a trace weight and a
## cooldown, so the sight is a set of choices rather than one button.
##
##	var sight := CyberSight.new()
##	sight.bind_player(player)
##	sight.set_active(true)                       # hold
##	sight.select_index(0); sight.execute()       # short circuit
##
## Damage and stun go through QuickhackEffects into the combat contract; the trace goes into
## Hacknet, which the mission reads. Failures are first class: HackTypes.Failure every time.
class_name CyberSight
extends Node3D

signal mode_changed(active: bool)
signal target_changed(target: Node3D)
signal scan_changed(progress: float)
signal selection_changed(hack: QuickhackDefinition, index: int)
signal cast_changed(hack: QuickhackDefinition, progress: float)
signal quickhack_landed(hack: QuickhackDefinition, target: Node3D, result: Dictionary)
signal failed(reason: int)

## How far the sight will resolve an enemy, and a hackable node.
@export var enemy_range := 26.0
@export var node_range := 28.0
## The cone off the camera centre the reticle acquires a target in, in degrees.
@export var aim_cone_deg := 8.0
## Once locked, the target is held inside this wider cone, so a walking WARDEN does not break the
## scan: the sight is sticky, not blind.
@export var retain_cone_deg := 14.0
## Seconds of continuous aim before the target analysis resolves.
@export var lock_seconds := 0.42
## Bandwidth pool. Every quickhack and the sight itself draw from it.
@export var bandwidth_max := 100.0
@export var drain_per_second := 12.0
@export var cast_drain_per_second := 7.0
@export var recharge_per_second := 18.0
@export var recharge_delay := 0.9
## Bandwidth needed to switch the sight on at all.
@export var activation_floor := 6.0
## Trace needed in a sector to reach alert 1, 2 and 3. A landed traceable hack adds its weight.
@export var trace_marks: PackedFloat32Array = [0.4, 0.85, 1.3]

var active := false
var bandwidth := 100.0
var lock_target: Node3D
var lock_kind: StringName = &""
var lock_resolved := false
var scan := 0.0
var library: Array[QuickhackDefinition] = []
var selected := 0
var cast_hack: QuickhackDefinition
var cast_progress := 0.0
var last_failure := HackTypes.Failure.NONE
var player: Node3D
var camera: Camera3D
var visuals: CyberSightVisuals

var _cast_target: Node3D
var _cooldowns: Dictionary = {}
## Routed strength to the locked node, keyed by instance id and refreshed four times a second: the
## target panel reads this instead of rebuilding the whole reachability graph every frame.
var lock_route: Dictionary = {}
var _route_t := 0.0
var _tagged: Dictionary = {}
var _recharge_wait := 0.0
var _sector: StringName = &"A"
var _trace_flash := 0.0


func _ready() -> void:
	HackInput.ensure()
	library = QuickhackDefinition.load_all()
	bandwidth = bandwidth_max
	visuals = CyberSightVisuals.new()
	visuals.name = "SightVisuals"
	visuals.sight = self
	add_child(visuals)


func bind_player(target: Node3D) -> void:
	player = target
	if player and "camera_rig" in player:
		camera = player.get("camera_rig").camera if player.get("camera_rig") else null
	if camera == null and player:
		camera = player.get_node_or_null("CameraRig/Yaw/Pitch/ShoulderArm/BoomArm/Camera3D") as Camera3D


# --- mode ---------------------------------------------------------------------------------------

func set_active(value: bool) -> void:
	if value == active:
		return
	if value:
		if bandwidth < activation_floor:
			_fail(HackTypes.Failure.NO_BANDWIDTH)
			return
		active = true
		_recharge_wait = 0.0
	else:
		active = false
		_cancel_cast(HackTypes.Failure.INTERRUPTED)
		lock_target = null
		lock_kind = &""
		lock_resolved = false
		scan = 0.0
		mode_changed.emit(false)
		target_changed.emit(null)
		return
	mode_changed.emit(true)


func is_active() -> bool:
	return active


func bandwidth_fraction() -> float:
	return clampf(bandwidth / maxf(bandwidth_max, 1.0), 0.0, 1.0)


## Spend from the shared pool and hold the recharge off. Everything that draws bandwidth (the sight
## itself, quickhacks, the cloak, the deck) goes through here, so nothing can hand back what it
## spends in the same frame the sight is idle.
func draw_pool(amount: float) -> void:
	bandwidth = maxf(bandwidth - maxf(amount, 0.0), 0.0)
	_recharge_wait = maxf(_recharge_wait, recharge_delay)


## Is there enough pool for a cost right now?
func has_pool(amount: float) -> bool:
	return bandwidth >= amount


## Current trace in the sector the runner is standing in, for the HUD's read-beside-the-bar.
func sector_trace() -> float:
	return Hacknet.trace(_sector_now())


func sector_alert() -> int:
	return Hacknet.alert_level(_sector_now())


# --- selection ----------------------------------------------------------------------------------

func select_index(index: int) -> void:
	if library.is_empty():
		return
	selected = posmod(index, library.size())
	selection_changed.emit(library[selected], selected)


func cycle(step: int) -> void:
	select_index(selected + step)


func current_hack() -> QuickhackDefinition:
	if library.is_empty():
		return null
	return library[clampi(selected, 0, library.size() - 1)]


## READY / TRACED / TAGGED / COOLING / LOW BW for the list's state chip. "Traced" means the sector
## is tracking the runner; a hack that is merely on cooldown or too expensive is not the same thing.
func status_of(hack: QuickhackDefinition) -> String:
	if hack == null:
		return "READY"
	if is_tagged(hack):
		return "TAGGED"
	if cooldown_left(hack) > 0.0:
		return "COOLING"
	if bandwidth < hack.bandwidth:
		return "LOW BW"
	return "READY"


func cooldown_left(hack: QuickhackDefinition) -> float:
	if hack == null:
		return 0.0
	var ready := int(_cooldowns.get(hack.id, 0))
	return maxf((ready - Time.get_ticks_msec()) / 1000.0, 0.0)


func is_tagged(hack: QuickhackDefinition) -> bool:
	if hack == null or lock_target == null:
		return false
	var key := "%s@%d" % [hack.id, lock_target.get_instance_id()]
	return int(_tagged.get(key, 0)) > Time.get_ticks_msec()


# --- execution ----------------------------------------------------------------------------------

## Fire the selected quickhack at the locked target. Returns true when the cast started.
func execute() -> bool:
	if not active:
		_fail(HackTypes.Failure.NO_TARGET)
		return false
	if cast_hack != null:
		return false
	if lock_target == null or not lock_resolved:
		_fail(HackTypes.Failure.NO_TARGET)
		return false
	if lock_kind != &"enemy":
		# Nodes are the deck's business; the quickhack layer refuses them readably.
		_fail(HackTypes.Failure.NO_TARGET)
		return false
	var hack := current_hack()
	if hack == null:
		_fail(HackTypes.Failure.NO_TARGET)
		return false
	if cooldown_left(hack) > 0.0:
		_fail(HackTypes.Failure.COOLING)
		return false
	if not QuickhackEffects.is_alive(lock_target):
		_fail(HackTypes.Failure.NO_TARGET)
		return false
	if _distance_to(lock_target) > hack.reach:
		_fail(HackTypes.Failure.OUT_OF_RANGE)
		return false
	if FaradayZone.blocks(self, _eye(), QuickhackEffects.centre(lock_target)):
		_fail(HackTypes.Failure.FARADAY)
		return false
	if bandwidth < hack.bandwidth:
		_fail(HackTypes.Failure.NO_BANDWIDTH)
		return false
	bandwidth -= hack.bandwidth
	cast_hack = hack
	_cast_target = lock_target
	cast_progress = 0.0
	cast_changed.emit(cast_hack, 0.0)
	return true


## TAG: file the target's intel with the tablet. Costs a little bandwidth and no trace.
func tag() -> bool:
	if lock_target == null or not lock_resolved or lock_kind != &"enemy":
		_fail(HackTypes.Failure.NO_TARGET)
		return false
	if bandwidth < 3.0:
		_fail(HackTypes.Failure.NO_BANDWIDTH)
		return false
	bandwidth -= 3.0
	var intel := QuickhackEffects.intel(lock_target)
	intel["tagged_at"] = Time.get_ticks_msec()
	Hacknet.ensure().add_intel(intel)
	var hack := current_hack()
	if hack:
		_tagged["%s@%d" % [hack.id, lock_target.get_instance_id()]] = Time.get_ticks_msec() + 15000
	return true


func _cancel_cast(reason: int) -> void:
	if cast_hack == null:
		return
	cast_hack = null
	_cast_target = null
	cast_progress = 0.0
	cast_changed.emit(null, 0.0)
	_fail(reason)


func _fail(reason: int) -> void:
	last_failure = reason
	Hacknet.ensure().fail(reason, lock_target)
	failed.emit(reason)


# --- frame --------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	_refresh_refs()
	_sector = _sector_now()
	if active:
		bandwidth = maxf(bandwidth - (drain_per_second + (cast_drain_per_second if cast_hack else 0.0)) * delta, 0.0)
		if bandwidth <= 0.0:
			set_active(false)
			_fail(HackTypes.Failure.NO_BANDWIDTH)
			return
		_update_lock(delta)
		_update_cast(delta)
		_refresh_route(delta)
	else:
		_recharge_wait = maxf(_recharge_wait - delta, 0.0)
		if _recharge_wait <= 0.0:
			bandwidth = minf(bandwidth + recharge_per_second * delta, bandwidth_max)


## Cache the route to a locked node (and drop it the moment the lock changes).
func _refresh_route(delta: float) -> void:
	_route_t -= delta
	if _route_t > 0.0:
		return
	_route_t = 0.25
	lock_route.clear()
	if lock_target == null or lock_kind == &"enemy" or not is_inside_tree():
		return
	var network := get_tree().get_first_node_in_group(&"hack_network") as HackNetwork
	if network == null:
		return
	var route := network.route_to(lock_target, _eye(), exclude_rids())
	lock_route[lock_target.get_instance_id()] = float(route.get("strength", 0.0))


func _update_lock(delta: float) -> void:
	var candidate := _acquire()
	if candidate.is_empty():
		if lock_target != null:
			lock_target = null
			lock_kind = &""
			lock_resolved = false
			scan = 0.0
			target_changed.emit(null)
			scan_changed.emit(0.0)
		return
	var node: Node3D = candidate.node
	if node != lock_target:
		lock_target = node
		lock_kind = candidate.kind
		lock_resolved = false
		scan = 0.0
		target_changed.emit(node)
	scan = minf(scan + delta / maxf(lock_seconds, 0.01), 1.0)
	scan_changed.emit(scan)
	if scan >= 1.0 and not lock_resolved:
		lock_resolved = true
		if lock_kind == &"enemy":
			Hacknet.ensure().add_intel(QuickhackEffects.intel(lock_target))


func _update_cast(delta: float) -> void:
	if cast_hack == null:
		return
	if _cast_target == null or not is_instance_valid(_cast_target) or not QuickhackEffects.is_alive(_cast_target):
		_cancel_cast(HackTypes.Failure.NO_TARGET)
		return
	if lock_target != _cast_target:
		_cancel_cast(HackTypes.Failure.INTERRUPTED)
		return
	var distance := _distance_to(_cast_target)
	if distance > cast_hack.reach:
		_cancel_cast(HackTypes.Failure.OUT_OF_RANGE)
		return
	if FaradayZone.blocks(self, _eye(), QuickhackEffects.centre(_cast_target)):
		_cancel_cast(HackTypes.Failure.FARADAY)
		return
	cast_progress = minf(cast_progress + delta / maxf(cast_hack.cast_seconds, 0.01), 1.0)
	cast_changed.emit(cast_hack, cast_progress)
	if cast_progress >= 1.0:
		_land(cast_hack, _cast_target)


func _land(hack: QuickhackDefinition, target: Node3D) -> void:
	var result := QuickhackEffects.apply(hack, target, player)
	HackVFX.arc_burst(target, QuickhackEffects.centre(target), hack.colour, 1.0 + hack.damage / 90.0)
	_cooldowns[hack.id] = Time.get_ticks_msec() + int(hack.cooldown * 1000.0)
	_tagged["%s@%d" % [hack.id, target.get_instance_id()]] = Time.get_ticks_msec() + int(hack.duration * 1000.0)
	if hack.is_traceable():
		Hacknet.ensure().add_trace(_sector, hack.trace, trace_marks)
		_trace_flash = 1.0
	cast_hack = null
	_cast_target = null
	cast_progress = 0.0
	cast_changed.emit(null, 0.0)
	quickhack_landed.emit(hack, target, result)


# --- target acquisition -------------------------------------------------------------------------

func _refresh_refs() -> void:
	if camera == null or not is_instance_valid(camera):
		var rig: Node = player.get("camera_rig") if player and "camera_rig" in player else null
		if rig:
			camera = rig.get("camera")


## Where the optics sit: the camera, so the reticle and the link agree.
func _eye() -> Vector3:
	if camera and is_instance_valid(camera):
		return camera.global_position
	if player:
		return player.global_position + Vector3.UP * 1.6
	return global_position + Vector3.UP * 1.6


## The best target inside the aim cone: nearest wins, enemies before nodes at equal angle.
func _acquire() -> Dictionary:
	if camera == null or not is_instance_valid(camera):
		return {}
	var eye := camera.global_position
	var forward := -camera.global_basis.z
	# Sticky: a live target inside the wider retain cone keeps the lock.
	if lock_target != null and is_instance_valid(lock_target):
		var held := _measure(lock_target, lock_kind, eye, forward)
		if not held.is_empty():
			return {"node": lock_target, "kind": lock_kind}
	var best := {}
	var best_score := -INF
	for entry in _candidates():
		var node: Node3D = entry.node
		if node == null or not is_instance_valid(node):
			continue
		var anchor: Vector3 = QuickhackEffects.centre(node) if entry.kind == &"enemy" else node.call(&"anchor_position")
		var to: Vector3 = anchor - eye
		var distance := to.length()
		if distance > entry.range or distance < 0.2:
			continue
		var dot := forward.dot(to / distance)
		if dot < cos(deg_to_rad(aim_cone_deg)):
			continue
		if not _line_clear(eye, anchor):
			continue
		var span: float = float(entry.range)
		var score: float = dot * 2.0 + (1.0 - distance / span)
		if score > best_score:
			best_score = score
			best = {"node": node, "kind": entry.kind}
	return best


## Angle/distance/LOS test for one target. Empty when it fails the retain cone.
func _measure(node: Node3D, kind: StringName, eye: Vector3, forward: Vector3) -> Dictionary:
	var anchor: Vector3 = QuickhackEffects.centre(node) if kind == &"enemy" else node.call(&"anchor_position")
	var to := anchor - eye
	var distance := to.length()
	if distance < 0.2:
		return {}
	var dot := forward.dot(to / distance)
	if dot < cos(deg_to_rad(retain_cone_deg)):
		return {}
	if not _line_clear(eye, anchor):
		return {}
	return {"node": node, "kind": kind, "distance": distance, "dot": dot}


func _candidates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tree := get_tree()
	if tree == null:
		return out
	for node in tree.get_nodes_in_group(&"enemies"):
		if QuickhackEffects.is_alive(node):
			out.append({"node": node as Node3D, "kind": &"enemy", "range": enemy_range})
	for node in tree.get_nodes_in_group(&"hackable"):
		var hackable := node as HackableNode
		if hackable and hackable.state != HackTypes.NodeState.OFFLINE:
			out.append({"node": hackable, "kind": &"node", "range": node_range})
	return out


## RIDs the sight's rays must ignore (the runner's own body).
func exclude_rids() -> Array:
	if player is CollisionObject3D:
		return [(player as CollisionObject3D).get_rid()]
	return []


func _line_clear(from: Vector3, to: Vector3) -> bool:
	var world := get_world_3d()
	if world == null:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.hit_from_inside = false
	query.exclude = exclude_rids()
	return world.direct_space_state.intersect_ray(query).is_empty()


func _distance_to(node: Node3D) -> float:
	return _eye().distance_to(QuickhackEffects.centre(node))


func _sector_now() -> StringName:
	if is_inside_tree() and get_tree().current_scene and get_tree().current_scene.has_method(&"sector_at"):
		return get_tree().current_scene.call(&"sector_at", _eye())
	return &"A"
