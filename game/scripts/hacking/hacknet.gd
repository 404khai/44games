## The hacking layer's world state and event bus, and the one place the rest of the game reads from.
##
## Combat, AI, mission systems and the HUD do not talk to the deck or the cyber sight directly: they
## read the statics here (satellite_jammed(), sector_powered(), alert_level()) and connect to these
## signals. Scripts/hacking/hacking_rig.gd creates the instance for a level; every query works with
## no instance at all, so a level without hacking still runs.
##
##	var hacked := Hacknet.compromised_nodes()
##	Hacknet.instance.alert_changed.connect(_on_alert)
##	if Hacknet.satellite_jammed(): return  # a jammed uplink refuses reinforcement calls
##
## The contracts every thread relies on are in docs/hacking-contracts.md.
class_name Hacknet
extends Node

## A node crossed from SECURE to COMPROMISED (or back). `node` is a HackableNode.
signal node_compromised(node: Node)
signal node_restored(node: Node)
## A hack ran to completion. `seconds` is the wall time it took, for pacing telemetry and the HUD.
signal hack_completed(node: Node, seconds: float)
signal hack_started(node: Node, seconds: float)
## An attempt failed before or during the hack. `reason` is a HackTypes.Failure.
signal hack_failed(reason: int, node: Node)
## A sector's counter-intrusion level rose (or fell on a reset): 0 quiet, 1 probing, 2 tracing,
## 3 lockdown. Mission systems escalate the alarm chain off this.
signal alert_changed(sector: StringName, level: int)
## The satellite uplink came up or went down. While jammed, reinforcements cannot be called and the
## alarm cannot escalate: AI asks satellite_jammed() before any call for backup.
signal satellite_jam_changed(jammed: bool, seconds_left: float)
## A sector lost or regained power. Turrets, readers, maglocks and lights follow this.
signal sector_power_changed(sector: StringName, powered: bool)
## An enemy was short-circuited by the cyber sight and took shock damage.
signal enemy_overloaded(enemy: Node)
## An enemy was identified (cyber sight analysis or a CCTV tag) and is now in the tablet's intel.
signal intel_added(intel: Dictionary)

## The live instance for the level. Created on demand by ensure().
static var instance: Hacknet

var _compromised: Dictionary = {}
var _alert: Dictionary = {}
var _trace: Dictionary = {}
var _pending_alert: Dictionary = {}
var _power: Dictionary = {}
var _overload_ready: Dictionary = {}
var _intel: Dictionary = {}
var _waypoints: Array[Dictionary] = []

var satellite_jammed_until_msec := 0
var satellite_jam_seconds := 0.0
var global_overload_ready_msec := 0
var last_failure := 0
var last_failure_node: Node


## The level's bus, or a fresh detached one. A detached bus still stores state and fires signals,
## which keeps headless tests and single-scene captures working without level plumbing.
static func ensure() -> Hacknet:
	if instance == null or not is_instance_valid(instance):
		instance = Hacknet.new()
		instance.name = "Hacknet"
	return instance


## Called by a level root in _ready(): the bus joins the tree so it can expire timed state.
static func attach(host: Node) -> Hacknet:
	var bus := ensure()
	if not bus.is_inside_tree():
		host.add_child(bus)
	return bus


## Wipe all world state. Levels call this on a fresh run; tests call it between suites.
static func reset() -> void:
	if instance == null or not is_instance_valid(instance):
		return
	instance._compromised.clear()
	instance._alert.clear()
	instance._trace.clear()
	instance._pending_alert.clear()
	instance._power.clear()
	instance._overload_ready.clear()
	instance._intel.clear()
	instance._waypoints.clear()
	instance.satellite_jammed_until_msec = 0
	instance.satellite_jam_seconds = 0.0
	instance.global_overload_ready_msec = 0
	instance.last_failure = HackTypes.Failure.NONE
	instance.last_failure_node = null


# --- queries other threads read --------------------------------------------------------------

## True while the satellite uplink is jammed: no reinforcements, no alarm escalation.
static func satellite_jammed() -> bool:
	if instance == null or not is_instance_valid(instance):
		return false
	return Time.get_ticks_msec() < instance.satellite_jammed_until_msec


static func satellite_seconds_left() -> float:
	if not satellite_jammed():
		return 0.0
	return maxf((instance.satellite_jammed_until_msec - Time.get_ticks_msec()) / 1000.0, 0.0)


## True when a sector still has mains power. Unknown sectors read as powered.
static func sector_powered(sector: StringName) -> bool:
	if instance == null or not is_instance_valid(instance):
		return true
	return bool(instance._power.get(sector, true))


static func dark_sectors() -> Array:
	if instance == null or not is_instance_valid(instance):
		return []
	var out := []
	for sector in instance._power:
		if not bool(instance._power[sector]):
			out.append(sector)
	return out


## 0 quiet, 1 probing, 2 tracing, 3 lockdown.
static func alert_level(sector: StringName) -> int:
	if instance == null or not is_instance_valid(instance):
		return 0
	return int(instance._alert.get(sector, 0))


## Counter-intrusion trace in a sector, 0.. up. Every traced quickhack and every trip adds weight.
static func trace(sector: StringName) -> float:
	if instance == null or not is_instance_valid(instance):
		return 0.0
	return float(instance._trace.get(sector, 0.0))


static func traces() -> Dictionary:
	if instance == null or not is_instance_valid(instance):
		return {}
	return instance._trace.duplicate()


## Alert steps the jam is holding back, for the HUD's "ALARM HELD" read.
static func pending_alert(sector: StringName) -> int:
	if instance == null or not is_instance_valid(instance):
		return 0
	return int(instance._pending_alert.get(sector, 0))


static func alert_levels() -> Dictionary:
	if instance == null or not is_instance_valid(instance):
		return {}
	return instance._alert.duplicate()


static func highest_alert() -> int:
	var top := 0
	for sector in alert_levels():
		top = maxi(top, int(alert_levels()[sector]))
	return top


static func compromised_nodes() -> Dictionary:
	if instance == null or not is_instance_valid(instance):
		return {}
	return instance._compromised.duplicate()


static func is_compromised(id: String) -> bool:
	if instance == null or not is_instance_valid(instance):
		return false
	return bool(instance._compromised.get(id, false))


static func intel() -> Dictionary:
	if instance == null or not is_instance_valid(instance):
		return {}
	return instance._intel.duplicate()


static func waypoints() -> Array[Dictionary]:
	if instance == null or not is_instance_valid(instance):
		return []
	return instance._waypoints.duplicate()


## Earliest moment the cyber sight may arc again (per enemy, keyed by instance id).
static func overload_ready_at(enemy: Node) -> int:
	if instance == null or not is_instance_valid(instance) or enemy == null:
		return 0
	return int(instance._overload_ready.get(enemy.get_instance_id(), 0))


# --- mutations the hacking layer makes --------------------------------------------------------

func mark_compromised(id: String, node: Node = null) -> void:
	if _compromised.get(id, false):
		return
	_compromised[id] = true
	if node:
		node_compromised.emit(node)


func mark_restored(id: String, node: Node = null) -> void:
	if not _compromised.has(id):
		return
	_compromised.erase(id)
	if node:
		node_restored.emit(node)


func raise_alert(sector: StringName, steps := 1) -> int:
	var current := int(_alert.get(sector, 0))
	# A jammed uplink is a real gate: the sector cannot escalate its alarm while it is held, so the
	# steps queue up and land when the jam window closes.
	if satellite_jammed():
		_pending_alert[sector] = clampi(int(_pending_alert.get(sector, 0)) + steps, 0, HackTypes.ALERT_LEVELS)
		return current
	var level := clampi(current + steps, 0, HackTypes.ALERT_LEVELS)
	_alert[sector] = level
	alert_changed.emit(sector, level)
	return level


## Add counter-intrusion trace and step the alarm if it crosses a mark. `marks` are the cumulative
## trace values that correspond to alert 1, 2, 3.
func add_trace(sector: StringName, amount: float, marks: PackedFloat32Array = [0.4, 0.85, 1.3]) -> int:
	if amount <= 0.0:
		return int(_alert.get(sector, 0))
	_trace[sector] = float(_trace.get(sector, 0.0)) + amount
	var level := 0
	for i in marks.size():
		if float(_trace[sector]) >= marks[i]:
			level = i + 1
	var current := int(_alert.get(sector, 0))
	if level > current:
		return raise_alert(sector, level - current)
	return current


func clear_alert(sector: StringName) -> void:
	_alert[sector] = 0
	alert_changed.emit(sector, 0)


func set_sector_power(sector: StringName, powered: bool) -> void:
	if bool(_power.get(sector, true)) == powered:
		return
	_power[sector] = powered
	sector_power_changed.emit(sector, powered)


func jam_satellite(seconds: float) -> void:
	satellite_jam_seconds = seconds
	satellite_jammed_until_msec = Time.get_ticks_msec() + int(seconds * 1000.0)
	satellite_jam_changed.emit(true, seconds)


func clear_satellite_jam() -> void:
	if satellite_jammed_until_msec == 0:
		return
	satellite_jammed_until_msec = 0
	satellite_jam_changed.emit(false, 0.0)
	# The alarm steps the jam held back land the moment the uplink is back, however it went down.
	_release_pending_alerts()


func start_overload_cooldown(enemy: Node, seconds: float) -> void:
	_overload_ready[enemy.get_instance_id()] = Time.get_ticks_msec() + int(seconds * 1000.0)


func add_intel(entry: Dictionary) -> void:
	var key := String(entry.get("id", entry.get("name", "contact")))
	var known: Dictionary = _intel.get(key, {})
	known.merge(entry, true)
	known["last_position"] = entry.get("position", known.get("last_position", Vector3.ZERO))
	_intel[key] = known
	intel_added.emit(known)


func add_waypoint(at: Vector3, label := "") -> void:
	_waypoints.append({"position": at, "label": label, "created": Time.get_ticks_msec()})


func clear_waypoints() -> void:
	_waypoints.clear()


func fail(reason: int, node: Node = null) -> void:
	last_failure = reason
	last_failure_node = node
	hack_failed.emit(reason, node)


func _process(_delta: float) -> void:
	if satellite_jammed_until_msec != 0 and Time.get_ticks_msec() >= satellite_jammed_until_msec:
		clear_satellite_jam()


## The alarm steps the jam held back land as soon as the uplink is back.
func _release_pending_alerts() -> void:
	for sector in _pending_alert.keys():
		var steps := int(_pending_alert[sector])
		_pending_alert.erase(sector)
		if steps > 0:
			raise_alert(sector, steps)
