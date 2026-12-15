## The cyberdeck: the two-handed, slow, high-value half of the hacking loop. Holding it out lifts a
## network graph of everything reachable — by line of sight, or by hopping through nodes we already
## own — and running a hack is a real action with a time cost, a signal read-out and a risk that the
## sector's counter-intrusion catches it.
##
## The runner is exposed the whole time: movement drops to a walk, weapons are down, and taking a
## hit drops the session. Success applies the node's consequence through HackableNode; tripping the
## trace raises the sector alarm instead.
class_name CyberDeck
extends Node3D

signal deployed_changed(deployed: bool)
signal candidates_changed(entries: Array)
signal selection_changed(entry: Dictionary, index: int)
signal session_started(node: HackableNode, seconds: float, risk: float, strength: float)
signal session_progress(progress: float)
signal session_landed(node: HackableNode, tripped: bool)
signal session_cancelled(reason: int)
signal feed_requested(camera: SecurityCamera)
signal failed(reason: int)

## How long the deck takes to come up and go away, in seconds.
@export var deploy_seconds := 0.35
## Movement is clamped to this while the deck is out.
@export var decked_speed := 1.1
## Signal multiplies the time cost: a link at half strength takes this much longer.
@export var weak_signal_time_penalty := 1.15
## Each alert step multiplies the risk.
@export var alert_risk_step := 0.28
## Linked cameras switch the deck into a feed instead of just closing.
@export var auto_feed := true

var deployed := false
var deploying := false
var entries: Array[Dictionary] = []
var selected := 0
var session: Dictionary = {}
var player: Node3D
var network: HackNetwork

var _refresh_t := 0.0
var _deploy_t := 0.0
var _last_session: Dictionary = {}


func _ready() -> void:
	HackInput.ensure()
	network = _find_network()


func bind_player(target: Node3D) -> void:
	player = target
	network = _find_network()


func _find_network() -> HackNetwork:
	if not is_inside_tree():
		return null
	var nodes := get_tree().get_nodes_in_group(&"hack_network")
	return nodes[0] as HackNetwork if not nodes.is_empty() else null


# --- deploy -------------------------------------------------------------------------------------

func deploy() -> void:
	if deployed or deploying:
		return
	deploying = true
	_deploy_t = 0.0
	var tween := create_tween()
	tween.tween_method(_deploy_step, 0.0, 1.0, deploy_seconds)
	tween.tween_callback(_mark_deployed)


func _deploy_step(value: float) -> void:
	_deploy_t = value


func _mark_deployed() -> void:
	deploying = false
	deployed = true
	deployed_changed.emit(true)
	refresh_candidates()


func holster() -> void:
	if not deployed and not deploying:
		return
	if session.has("node"):
		cancel_session(HackTypes.Failure.INTERRUPTED)
	deployed = false
	deploying = false
	entries.clear()
	selected = 0
	deployed_changed.emit(false)
	candidates_changed.emit([])


func is_deployed() -> bool:
	return deployed


## 0..1 blend of the deck's raise, for the device model and the HUD slide.
func deploy_blend() -> float:
	if deployed:
		return 1.0
	if deploying:
		return _deploy_t
	return 0.0


# --- candidate graph ----------------------------------------------------------------------------

func refresh_candidates() -> void:
	if not deployed:
		return
	network = _find_network()
	if network == null:
		entries.clear()
		candidates_changed.emit([])
		return
	entries = network.reachable_from(_eye(), _exclude())
	if selected >= entries.size():
		selected = maxi(entries.size() - 1, 0)
	candidates_changed.emit(entries)
	if not entries.is_empty():
		selection_changed.emit(entries[selected], selected)


func cycle(step: int) -> void:
	if entries.is_empty():
		return
	selected = posmod(selected + step, entries.size())
	selection_changed.emit(entries[selected], selected)


## Aim picks the node: the candidate closest to the camera centre inside a generous cone.
func select_by_aim(cone_deg := 9.0) -> void:
	if entries.is_empty():
		return
	var camera := _camera()
	if camera == null:
		return
	var forward := -camera.global_basis.z
	var best := -1
	var best_score := -INF
	for i in entries.size():
		var node: HackableNode = entries[i].node
		if node == null or not is_instance_valid(node):
			continue
		var to := node.anchor_position() - camera.global_position
		var distance := to.length()
		if distance < 0.1:
			continue
		var dot := forward.dot(to / distance)
		if dot < cos(deg_to_rad(cone_deg)):
			continue
		var score := dot * 2.0 + float(entries[i].strength) - distance * 0.01
		if score > best_score:
			best_score = score
			best = i
	if best >= 0 and best != selected:
		selected = best
		selection_changed.emit(entries[selected], selected)


func selected_entry() -> Dictionary:
	if entries.is_empty():
		return {}
	return entries[clampi(selected, 0, entries.size() - 1)]


func selected_node() -> HackableNode:
	var entry := selected_entry()
	return entry.get("node") if not entry.is_empty() else null


func is_hacking() -> bool:
	return session.has("node")


# --- the hack -----------------------------------------------------------------------------------

## Start a hack on the selected node. Returns the planned seconds, or 0 when it refused.
func execute() -> float:
	if not deployed:
		_fail(HackTypes.Failure.NO_TARGET)
		return 0.0
	if is_hacking():
		return 0.0
	var entry := selected_entry()
	if entry.is_empty():
		_fail(HackTypes.Failure.NO_TARGET)
		return 0.0
	var node: HackableNode = entry.node
	if node == null or not is_instance_valid(node):
		_fail(HackTypes.Failure.NO_TARGET)
		return 0.0
	if node.state == HackTypes.NodeState.COMPROMISED:
		_fail(HackTypes.Failure.ALREADY_DONE)
		return 0.0
	if node.busy:
		_fail(HackTypes.Failure.BLOCKED)
		return 0.0
	var strength: float = entry.strength
	var seconds := hack_seconds(node, strength)
	var risk := hack_risk(node, strength)
	_last_session = {"node": node, "seconds": seconds, "risk": risk, "strength": strength,
			"elapsed": 0.0, "tripped": false, "suppress": 0.0}
	session = _last_session
	node.busy = true
	Hacknet.ensure().hack_started.emit(node, seconds)
	session_started.emit(node, seconds, risk, strength)
	return seconds


## Time the deck needs: the definition's cost, stretched by weak signal and a hot sector.
func hack_seconds(node: HackableNode, strength: float) -> float:
	var base := node.def().seconds
	var weak := 1.0 + (1.0 - clampf(strength, 0.0, 1.0)) * weak_signal_time_penalty
	var alert := 1.0 + Hacknet.alert_level(node.sector) * 0.22
	return base * weak * alert


## Chance the attempt trips counter-intrusion: base risk, worse at low signal and high alert.
func hack_risk(node: HackableNode, strength: float) -> float:
	var base := node.def().risk
	var weak := 1.0 + (1.0 - clampf(strength, 0.0, 1.0)) * 0.9
	var alert := 1.0 + Hacknet.alert_level(node.sector) * alert_risk_step
	return clampf(base * weak * alert, 0.0, 0.95)


func cancel_session(reason: int) -> void:
	if not is_hacking():
		return
	var node: HackableNode = session.node
	if node and is_instance_valid(node):
		node.busy = false
	session = {}
	session_progress.emit(0.0)
	session_cancelled.emit(reason)
	_fail(reason)


## Called by the combat side when the runner takes a hit mid-hack.
func interrupt() -> void:
	if is_hacking():
		cancel_session(HackTypes.Failure.INTERRUPTED)


func _process(delta: float) -> void:
	if not deployed:
		return
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = 0.25
		refresh_candidates()
		select_by_aim()
	if not is_hacking():
		return
	var node: HackableNode = session.get("node")
	if node == null or not is_instance_valid(node):
		cancel_session(HackTypes.Failure.NO_TARGET)
		return
	# The link has to hold: walking out of range, or losing the relay chain, drops the session.
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	var strength := node.signal_from(_eye(), space, 1, _exclude())
	if strength <= SignalModel.FLOOR:
		var route := {}
		if network:
			route = network.route_to(node, _eye(), _exclude())
		if route.is_empty() or not bool(route.get("reachable", false)):
			cancel_session(HackTypes.Failure.BLOCKED)
			return
		strength = float(route.get("strength", 0.0))
	session.elapsed = float(session.elapsed) + delta
	var progress := clampf(float(session.elapsed) / maxf(float(session.seconds), 0.01), 0.0, 1.0)
	session_progress.emit(progress)
	if progress >= 1.0:
		_finish(node)


func _finish(node: HackableNode) -> void:
	var tripped := randf() < float(session.risk)
	node.busy = false
	var seconds := float(session.get("elapsed", 0.0))
	session = {}
	session_progress.emit(0.0)
	if tripped:
		Hacknet.ensure().raise_alert(node.sector, 1)
		Hacknet.ensure().add_trace(node.sector, float(_last_session.get("risk", 0.0)) * 0.5)
		session_landed.emit(node, true)
		return
	node.compromise()
	Hacknet.ensure().hack_completed.emit(node, seconds)
	session_landed.emit(node, false)
	if node.kind == HackTypes.Kind.CCTV and auto_feed:
		var camera := node.receiver as SecurityCamera
		if camera == null:
			camera = node.get_parent() as SecurityCamera
		if camera:
			feed_requested.emit(camera)


# --- helpers ------------------------------------------------------------------------------------

func _fail(reason: int) -> void:
	Hacknet.ensure().fail(reason, selected_node())
	failed.emit(reason)


## The deck links from the runner's chest, not the camera: the deck is in his hands, and a camera
## still settling into place must not change who can hear him.
func _eye() -> Vector3:
	if player:
		return player.global_position + Vector3.UP * 1.5
	return global_position + Vector3.UP * 1.6


func _camera() -> Camera3D:
	if player == null:
		return null
	var rig: Node = player.get("camera_rig") if "camera_rig" in player else null
	if rig == null:
		return null
	return rig.get("camera")


func _exclude() -> Array:
	if player is CollisionObject3D:
		return [(player as CollisionObject3D).get_rid()]
	return []
