## The runner's visor: the two sensor modes, the scan pulse and the cell they all draw on.
##
## Drop it under the player (or set `player_path`) and every runner has thermal, night vision and the
## scan pulse with no level code and no project.godot edit — the same drop-in contract the hacking
## rig uses. It owns one `ThermalView` (a real second camera), one `NightView` (the intensifier post
## pass), one `ScanPulse`, and the `VisionPower` cell behind all three, and it publishes what it is
## doing to the game's HUD through the documented signal bus:
##
##   vision_changed(mode, active, charge, capacity)
##   scan_changed(contacts, radius, coherence)
##   scan_state_changed(ready, cooldown_left, cooldown_max, cost)
##
## The two modes are exclusive, as a visor would be: the thermal rig and the light tube are one
## device. Anything that hurts the runner drops both, so a hit is never a free look.
class_name VisionRig
extends Node3D

signal vision_changed(mode: StringName, active: bool, charge: float, capacity: float)
signal scan_changed(contacts: Array, radius: float, coherence: float)
signal scan_state_changed(ready: bool, cooldown_left: float, cooldown_max: float, cost: float)

@export var player_path: NodePath
## How often the cell and the pulse's cooldown are republished to the HUD.
@export var hud_hz := 10.0

var player: Node3D
var camera: Camera3D
var power: VisionPower
var thermal: ThermalView
var night: NightView
var pulse: ScanPulse
var mode := VisionTypes.Mode.NONE
var runner_hud: Node

var _publish_left := 0.0
## The tendril lash may not exist yet when the rig is built (the hacking rig is its own node), so
## the arc hookup is retried for a couple of seconds.
var _arcs_bound := false
var _arc_retry := 2.0
## The lash the arcs are already hooked to, so a retried bind cannot connect a signal twice.
var _arc_lash: Node


func _ready() -> void:
	VisionInput.ensure()
	player = _resolve_player()
	power = VisionPower.new()
	camera = _resolve_camera()

	thermal = ThermalView.new()
	thermal.name = "ThermalView"
	add_child(thermal)
	thermal.bind(camera)

	night = NightView.new()
	night.name = "NightView"
	add_child(night)

	pulse = ScanPulse.new()
	pulse.name = "ScanPulse"
	add_child(pulse)
	pulse.bind(player, power)
	pulse.scan_changed.connect(_on_scan_changed)
	pulse.refused.connect(_on_pulse_refused)

	_bind_game_hud()
	_bind_arcs()
	_publish()


func _resolve_player() -> Node3D:
	if not player_path.is_empty():
		return get_node_or_null(player_path) as Node3D
	var node := get_parent()
	while node:
		if node.is_in_group(&"player"):
			return node as Node3D
		node = node.get_parent()
	if is_inside_tree():
		var found := get_tree().get_first_node_in_group(&"player")
		if found:
			return found as Node3D
	return null


func _resolve_camera() -> Camera3D:
	if player == null:
		return get_viewport().get_camera_3d()
	var rig: Object = player.get(&"camera_rig")
	if rig != null and rig.get(&"camera") is Camera3D:
		return rig.get(&"camera") as Camera3D
	return get_viewport().get_camera_3d()


# --- the modes ---------------------------------------------------------------------

func set_mode(next: int) -> void:
	if next == mode:
		return
	if mode == VisionTypes.Mode.THERMAL:
		thermal.disable()
	elif mode == VisionTypes.Mode.NIGHT:
		night.disable()
	mode = next
	if mode == VisionTypes.Mode.THERMAL:
		thermal.enable()
	elif mode == VisionTypes.Mode.NIGHT:
		night.enable()
	_publish()


func toggle(id: StringName) -> void:
	var target := VisionTypes.mode_from_id(id)
	set_mode(VisionTypes.Mode.NONE if mode == target else target)


func thermal_on() -> bool:
	return mode == VisionTypes.Mode.THERMAL


func night_on() -> bool:
	return mode == VisionTypes.Mode.NIGHT


## The scan pulse. Returns the pulse's own result dictionary so a test can read the contacts.
func scan() -> Dictionary:
	var result := pulse.try_pulse()
	_publish()
	return result


func is_active() -> bool:
	return mode != VisionTypes.Mode.NONE


# --- input and the cell ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action(&"vision_thermal") and event.is_action_pressed(&"vision_thermal"):
		toggle(&"thermal")
		get_viewport().set_input_as_handled()
	elif InputMap.has_action(&"vision_night") and event.is_action_pressed(&"vision_night"):
		toggle(&"night")
		get_viewport().set_input_as_handled()
	elif InputMap.has_action(&"scan_pulse") and event.is_action_pressed(&"scan_pulse"):
		scan()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	power.tick(delta)
	if mode == VisionTypes.Mode.THERMAL:
		power.drain(power.thermal_drain * delta)
	elif mode == VisionTypes.Mode.NIGHT:
		power.drain(power.night_drain * delta)
	# An empty cell shuts the visor down: the cost is real or it is decoration.
	if mode != VisionTypes.Mode.NONE and power.empty():
		set_mode(VisionTypes.Mode.NONE)
	if not _arcs_bound:
		_arc_retry -= delta
		if _arc_retry <= 0.0:
			_arc_retry = 1.0
			_bind_arcs()
	_publish_left -= delta
	if _publish_left <= 0.0:
		_publish_left = 1.0 / maxf(1.0, hud_hz)
		_publish()


func _on_scan_changed(contacts: Array, radius_m: float, coherence: float) -> void:
	scan_changed.emit(contacts, radius_m, coherence)


func _on_pulse_refused(reason: StringName) -> void:
	scan_state_changed.emit(false, pulse.cooldown_left, pulse.cooldown, pulse.cost)
	if runner_hud != null and runner_hud.has_method(&"push_callout"):
		var line := "PULSE COOLING  //  %0.1f S" % pulse.cooldown_left
		if reason == &"no_power":
			line = "CELL FLAT  //  SCAN REFUSED"
		runner_hud.call(&"push_callout", line, &"system")


func _publish() -> void:
	if pulse != null:
		scan_state_changed.emit(pulse.ready_now(), pulse.cooldown_left, pulse.cooldown, pulse.cost)
	vision_changed.emit(VisionTypes.mode_id(mode), mode != VisionTypes.Mode.NONE, power.charge,
			power.capacity)


## The Neuromancer's electricity is the hottest thing on the field for about a second. The tendril
## lash publishes where its arcs land, so the heat picture can flare there — the brief's "electric
## arcs glow hotter", without the vision layer needing to know how the lash works.
##
## The lash fires these signals during its own teardown as well as in play, so every arc goes through
## `_arc`: a flare for an imager that is not in the tree has nowhere to land, and asking for one used
## to log an engine error on every ground hit.
func _bind_arcs() -> void:
	if not is_inside_tree() or thermal == null or not is_instance_valid(thermal):
		return
	if player == null or not is_instance_valid(player):
		return
	var lash: Node = player.find_child("TendrilLash", true, false)
	if lash == null or lash == _arc_lash:
		return
	_arc_lash = lash
	if lash.has_signal(&"latched"):
		lash.connect(&"latched", func(_target: Node3D, point: Vector3, _result: Dictionary) -> void:
			_arc(point, 1.0))
	if lash.has_signal(&"chained"):
		lash.connect(&"chained", func(target: Node3D, _damage: float) -> void:
			if target != null and is_instance_valid(target):
				_arc(target.global_position + Vector3.UP * 1.1, 0.7))
	if lash.has_signal(&"grounded"):
		lash.connect(&"grounded", func(point: Vector3) -> void:
			_arc(point, 0.8))
	_arcs_bound = true


## The only path to the heat layer's arc flare: the imager has to be alive and in the tree for it.
func _arc(at: Vector3, intensity: float) -> void:
	if thermal == null or not is_instance_valid(thermal) or not thermal.is_inside_tree():
		return
	thermal.flash_arc(at, intensity)


# --- HUD wiring ----------------------------------------------------------------------

## Binds the game's own HUD by capability rather than by path, the same way the hacking rig does, so
## a level can place either or both without either needing to know about the other.
func _bind_game_hud() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().root.find_children("*", "", true, false):
		if node == self:
			continue
		if node.has_method(&"set_vision") and node.has_method(&"set_scan"):
			runner_hud = node
			break
	if runner_hud == null:
		return
	if runner_hud.has_method(&"bind"):
		runner_hud.call(&"bind", self)
