## The hackable-node component: drop it on any scene's root (or beside the thing it controls),
## point `receiver_path` at the world object, pick a kind and a sector, and the object joins the
## level's network. The node carries the identity the deck lists, the signal it answers on, and
## the consequence it applies when it is compromised.
##
## Level threads place these in the editor (see docs/hacking-contracts.md). Everything here works
## with no deck in the level: a node is just data plus a receiver call.
class_name HackableNode
extends Node3D

## SECURE -> COMPROMISED (or OFFLINE when its sector loses power). HackTypes.NodeState.
signal state_changed(state: int)
signal compromised(node: HackableNode)
signal restored(node)
## The node is leaving the tree (a level unloading, or combat destroying the device it controls).
signal removed(node)

## Stable id used for persistence and for the network graph. Defaults to the node path.
@export var node_id := ""
## What this node is. Sets the default definition (time, risk, reach, colour).
@export var kind: int = HackTypes.Kind.DOOR
## Sector key: alerts, power cuts and the network view group by it.
@export var sector: StringName = &"A"
## Display name override, e.g. "LOAD BAY CAM 02". Empty uses the kind's name.
@export var label := ""
## Optional tuning. Empty uses HackDefinition.for_kind(kind).
@export var definition: HackDefinition
## The object the consequence lands on. Empty uses this node's parent.
@export var receiver_path: NodePath
## Where the deck draws the link from, in local space (roughly the tap point on the device).
@export var anchor_offset := Vector3(0.0, 1.4, 0.0)
## Multiplies the definition's reach. A weak node gets 0.5, a dish on a roof gets 2.
@export var reach_scale := 1.0
## Goes OFFLINE when its sector loses mains power (turrets, readers, cameras: all of them do).
@export var power_required := true

var state: int = HackTypes.NodeState.SECURE
## True while the deck is mid-hack on this node, so two sessions cannot share a node.
var busy := false
var receiver: Node
var compromise_count := 0
## Until when this node refuses the deck after a tripped attempt (0 = never locked out).
var lockout_until_msec := 0




func _ready() -> void:
	if node_id.is_empty():
		node_id = str(get_path()).trim_prefix("/root/")
	add_to_group(&"hackable")
	receiver = _resolve_receiver()
	# A node the runner already owns comes back owned, with its consequence applied again: a
	# re-instantiated door is open and a re-instantiated camera is still feeding us.
	if Hacknet.is_compromised(node_id):
		compromise(true)
	_apply_visual_state()
	var bus := Hacknet.ensure()
	if not bus.sector_power_changed.is_connected(_on_sector_power):
		bus.sector_power_changed.connect(_on_sector_power)
	_sync_power()
	set_process(false)


func _exit_tree() -> void:
	removed.emit(self)
	var bus := Hacknet.instance
	if is_instance_valid(bus) and bus.sector_power_changed.is_connected(_on_sector_power):
		bus.sector_power_changed.disconnect(_on_sector_power)


func _resolve_receiver() -> Node:
	if not receiver_path.is_empty():
		var found := get_node_or_null(receiver_path)
		if found:
			return found
		# A receiver path written relative to the node's parent still resolves, which is what
		# happens when the component is dropped beside the object it controls.
		found = get_parent().get_node_or_null(receiver_path) if get_parent() else null
		if found:
			return found
	return get_parent()


# --- identity -----------------------------------------------------------------------------------

func def() -> HackDefinition:
	if definition:
		return definition
	return HackDefinition.for_kind(kind)


func display_name() -> String:
	if not label.is_empty():
		return label
	return def().label


func code() -> String:
	return def().code


func category() -> StringName:
	return def().category


func accent() -> Color:
	return def().colour


func reach() -> float:
	return def().reach * maxf(reach_scale, 0.01)


func anchor_position() -> Vector3:
	return global_transform * anchor_offset


func is_actionable() -> bool:
	return state == HackTypes.NodeState.SECURE and not busy


func is_online() -> bool:
	return state != HackTypes.NodeState.OFFLINE


# --- signal -------------------------------------------------------------------------------------

## 0..1 link strength from a deck at `from`, including occlusion and Faraday shielding.
func signal_from(from: Vector3, space: PhysicsDirectSpaceState3D = null,
		collision_mask := 1, exclude: Array = []) -> float:
	if state == HackTypes.NodeState.OFFLINE:
		return 0.0
	var to := anchor_position()
	if FaradayZone.blocks(get_tree().current_scene if is_inside_tree() else null, from, to):
		return 0.0
	return SignalModel.strength(from, to, reach(), space, collision_mask, exclude)


func faraday_blocked(from: Vector3) -> bool:
	if not is_inside_tree():
		return false
	return FaradayZone.blocks(get_tree().current_scene, from, anchor_position())


# --- compromise ---------------------------------------------------------------------------------

## Apply the hack. Returns true when the state changed.
func compromise(_silent := false) -> bool:
	if state == HackTypes.NodeState.COMPROMISED:
		return false
	state = HackTypes.NodeState.COMPROMISED
	compromise_count += 1
	_receiver_call([&"hack_compromise", &"on_hacked"])
	_apply_visual_state()
	state_changed.emit(state)
	compromised.emit(self)
	Hacknet.ensure().mark_compromised(node_id, self)
	return true


## Put the node back under the sector's control.
func restore(_silent := false) -> bool:
	if state != HackTypes.NodeState.COMPROMISED:
		return false
	state = HackTypes.NodeState.SECURE
	_receiver_call([&"hack_restore", &"restore"])
	_apply_visual_state()
	state_changed.emit(state)
	restored.emit(self)
	Hacknet.ensure().mark_restored(node_id, self)
	return true


## The sector caught our attempt on this node: it refuses us until the lockout expires.
func set_locked_out(seconds: float) -> void:
	if state == HackTypes.NodeState.OFFLINE:
		return
	state = HackTypes.NodeState.LOCKED_OUT
	lockout_until_msec = Time.get_ticks_msec() + int(maxf(seconds, 0.0) * 1000.0)
	set_process(true)
	_apply_visual_state()
	state_changed.emit(state)


func _process(_delta: float) -> void:
	if state != HackTypes.NodeState.LOCKED_OUT or lockout_until_msec == 0:
		return
	if Time.get_ticks_msec() < lockout_until_msec:
		return
	lockout_until_msec = 0
	set_process(false)
	state = HackTypes.NodeState.COMPROMISED if Hacknet.is_compromised(node_id) \
			else HackTypes.NodeState.SECURE
	_apply_visual_state()
	state_changed.emit(state)


func set_offline(offline: bool) -> void:
	if offline and state != HackTypes.NodeState.OFFLINE:
		state = HackTypes.NodeState.OFFLINE
		_apply_visual_state()
		state_changed.emit(state)
	elif not offline and state == HackTypes.NodeState.OFFLINE:
		# Mains coming back restores what the node was: a device we already own stays ours (and its
		# consequence is re-applied, because the receiver rebooted into its default state).
		state = HackTypes.NodeState.COMPROMISED if Hacknet.is_compromised(node_id) \
				else HackTypes.NodeState.SECURE
		if state == HackTypes.NodeState.COMPROMISED:
			_receiver_call([&"hack_compromise", &"on_hacked"])
		_apply_visual_state()
		state_changed.emit(state)


## The receiver contract: my own actors implement hack_compromise/hack_restore; anything else
## falls back to the documented per-kind methods so level-thread doors and turrets work unchanged.
func _receiver_call(preferred: Array) -> void:
	if receiver == null:
		return
	for method in preferred:
		if receiver.has_method(method):
			receiver.callv(method, [self])
			return
	match kind:
		HackTypes.Kind.CCTV:
			_fallback([&"take_feed", &"set_powered"], [false])
		HackTypes.Kind.DOOR, HackTypes.Kind.BLAST_DOOR:
			if state == HackTypes.NodeState.COMPROMISED:
				_fallback([&"set_locked"], [false])
				_fallback([&"unlock"], [])
				_fallback([&"open"], [])
		HackTypes.Kind.TURRET, HackTypes.Kind.DRONE:
			if state == HackTypes.NodeState.COMPROMISED:
				_fallback([&"set_powered"], [false])
				_fallback([&"disarm"], [])
		HackTypes.Kind.SATELLITE:
			if state == HackTypes.NodeState.COMPROMISED:
				if not receiver.has_method(&"jam"):
					Hacknet.ensure().jam_satellite(45.0)
		HackTypes.Kind.GRID:
			if state == HackTypes.NodeState.COMPROMISED:
				if not receiver.has_method(&"cut_power"):
					_blackout_sector()


func _fallback(methods: Array, args: Array) -> bool:
	for method in methods:
		if receiver.has_method(method):
			receiver.callv(method, args)
			return true
	return false


## Last-resort blackout for a grid node whose receiver has no power cut of its own: every light in
## the sector group goes off and the sector reads as powered down.
func _blackout_sector() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"sector_lights_" + String(sector)):
		if node is Light3D:
			(node as Light3D).visible = false
		elif node is GeometryInstance3D:
			(node as GeometryInstance3D).transparency = 0.35
	Hacknet.ensure().set_sector_power(sector, false)


# --- power --------------------------------------------------------------------------------------

func _on_sector_power(powered_sector: StringName, powered: bool) -> void:
	if powered_sector != sector or not power_required:
		return
	set_offline(not powered)


func _sync_power() -> void:
	if power_required and not Hacknet.sector_powered(sector):
		set_offline(true)


# --- visuals ------------------------------------------------------------------------------------

## Any MeshInstance3D child called "StatusLamp" carries the node's state colour, so the world shows
## a red lamp on a live node and acid on a node we own without the HUD.
func _apply_visual_state() -> void:
	for child in find_children("StatusLamp", "MeshInstance3D", true, false):
		var lamp := child as MeshInstance3D
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = _lamp_colour()
		mat.emission_enabled = true
		mat.emission = _lamp_colour()
		mat.emission_energy_multiplier = 3.5
		lamp.material_override = mat


func _lamp_colour() -> Color:
	match state:
		HackTypes.NodeState.COMPROMISED:
			return Color("#C8FF1E")
		HackTypes.NodeState.OFFLINE:
			return Color("#34383D")
		HackTypes.NodeState.LOCKED_OUT:
			return Color("#FF2A3D")
	return Color("#FF6A1A")
