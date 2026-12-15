## The WARDEN cast's animation brain: one script for all four archetypes.
##
## Owns the archetype's AnimationTree state machine, drives it from the AI above it (the brain's
## state, the agent's speed and its CombatAnimation one-shot requests), and keeps the gun in both
## hands: the weapon rides the right hand's `RightHand` bone at the grip transform authored in
## art/scripts/warden_anim_rig.py, and during a reload the magazine is handed to the left hand so it
## follows the animation's mag path instead of staying welded in the well.
##
## Parameter contract, the same one Sentinel uses (docs/animation-pipeline.md §6):
##   parameters/locomotion/speed/blend_position   0.0 idle .. 1.0 run (speed / archetype run_speed)
##   parameters/locomotion/walk|jog|run/blend_position   direction, +Y forward, +X the model's left
##   parameters/crouch/move/blend_position        direction while crouched
## One-shots are played by state name through the state-machine playback (`travel`), never by clip.
class_name WardenModel
extends Node3D

## Emitted for every animation event track (footstep, fire, mag_out, impact, ...).
signal animation_event(event: StringName)
signal state_changed(state: StringName)
## Muzzle/flare frames: the gun actually went off.
signal fired(burst_index: int)
## Foot plant frames, for audio and dust.
signal footstep

const SPEED_BLEND_PATH := &"parameters/locomotion/speed/blend_position"
const DIRECTION_LAYERS := {
	&"walk": &"parameters/locomotion/walk/blend_position",
	&"jog": &"parameters/locomotion/jog/blend_position",
	&"run": &"parameters/locomotion/run/blend_position",
}
const CROUCH_BLEND_PATH := &"parameters/crouch/move/blend_position"

## Weapon Grip in the right hand's bone space, from the Blender rig maths in
## art/scripts/warden_anim_rig.py (GRIP_R). The .glb's weapon node carries the exporter's Y-up
## turn, so the node axes are re-expressed here rather than reusing GRIP_R verbatim:
## columns are the node's +X (weapon left), +Y (up) and +Z (bore) in the hand's bone space, which
## runs +Y down the fingers and +Z out of the back of the hand.
const GRIP_BASIS := Basis(Vector3(0.0, 0.0, -1.0), Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0))
const GRIP_OFFSET := Vector3(0.0, 0.05, 0.0)
## The magazine's node frame in the left hand's bone space (MAG_L, same re-expression): fingers
## down the magazine, palm to the rear.
const MAG_BASIS := Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, -1.0, 0.0), Vector3(0.0, 0.0, 1.0))
const MAG_OFFSET := Vector3(0.0, 0.022, -0.055)

## States that play once and hand control back to the base state.
const ONE_SHOTS: Array[StringName] = [
	&"fire", &"fire_burst", &"reload", &"reload_empty", &"raise", &"lower", &"melee_butt",
	&"hit_front", &"hit_back", &"stagger", &"flinch_aim", &"knockdown", &"get_up",
	&"death_collapse", &"death_blown_back", &"vault", &"alert_call", &"chip_handover",
	&"chip_pull",
]
## States the AI holds: aiming, suppressing, crouched, settled and the flank sprint.
const HOLD_STATES: Array[StringName] = [&"locomotion", &"crouch", &"aim", &"suppress",
	&"brace_advance", &"crouch_settle", &"sprint_flank"]

## Brain state -> graph state. The brain's vocabulary is in scripts/ai/enemy_brain.gd.
const BRAIN_STATES := {
	&"guard": &"locomotion",
	&"investigate": &"locomotion",
	&"advance": &"locomotion",
	&"flank": &"locomotion",
	&"reposition": &"locomotion",
	&"retreat": &"locomotion",
	&"seek_cover": &"locomotion",
	&"hold_cover": &"crouch",
	&"peek_and_fire": &"aim",
	&"anchor": &"aim",
	&"gunfight": &"aim",
	&"hold_sector": &"aim",
	&"snipe": &"aim",
	&"recover": &"aim",
	&"reassessing": &"aim",
	&"call_reinforcements": &"alert_call",
	&"dead": &"death_collapse",
}
## Archetype flavour: what the role does instead of a plain aim when its tree branch runs.
const ROLE_HOLDS := {
	&"gunner": {&"anchor": &"suppress", &"advance": &"brace_advance"},
	&"marksman": {&"snipe": &"crouch_settle"},
	&"scout": {&"flank": &"sprint_flank"},
}

const CHIP_SCENE := "res://assets/props/chip/chip.glb"
## Chip in the left hand, in that hand's bone space: held at the palm, flat side up.
const CHIP_OFFSET := Vector3(0.0, 0.055, 0.004)

@export var autodrive := true
@export var arch := &"scout"

var skeleton: Skeleton3D
var model_root: Node3D
var agent: Node3D
var left_sign := 1.0

var _tree: AnimationTree
var _player: AnimationPlayer
var _playback: AnimationNodeStateMachinePlayback
var _busy: StringName = &""
var _base: StringName = &"locomotion"
var _last_state: StringName = &"locomotion"
var _magazine: Node3D
var _mag_home: Node
var _mag_home_transform: Transform3D
var _mag_handed := false
var _chip: Node3D
var _fired := 0


func _ready() -> void:
	model_root = get_node_or_null(^"Model") as Node3D
	_tree = get_node_or_null(^"AnimationTree") as AnimationTree
	_player = get_node_or_null(^"AnimationPlayer") as AnimationPlayer
	if _tree == null:
		return
	_playback = _tree.get(&"parameters/playback") as AnimationNodeStateMachinePlayback
	skeleton = _find_skeleton()
	_measure_left_axis()
	_tree.active = true
	_tree.animation_finished.connect(_on_animation_finished)
	agent = _find_agent()
	_travel(&"locomotion")


func _find_skeleton() -> Skeleton3D:
	if model_root == null:
		return null
	var found := model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	if found:
		return found
	for child in model_root.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null


func _find_agent() -> Node3D:
	var node := get_parent()
	while node:
		if node.has_method("get_animator") and "brain" in node:
			return node
		node = node.get_parent()
	return null


func _measure_left_axis() -> void:
	if skeleton == null:
		return
	var left := skeleton.find_bone("LeftHand")
	var right := skeleton.find_bone("RightHand")
	if left < 0 or right < 0:
		return
	left_sign = 1.0 if skeleton.get_bone_global_rest(left).origin.x > \
			skeleton.get_bone_global_rest(right).origin.x else -1.0


## Called by EnemyAgent right after the WeaponHolder is bound, so the gun sits in the fist the way
## the clips assume (bone `RightHand`, grip at the palm, bore down the hand's forward axis).
func configure_weapon_holder(holder: Node) -> void:
	if holder == null:
		return
	holder.set("grip_bone", &"RightHand")
	holder.set("fallback_grip_bone", &"RightHand")
	holder.set("hold_basis", GRIP_BASIS)
	holder.set("hold_offset", GRIP_OFFSET)
	# the socket is built on bind, so rebuild it now that the bone and the basis are the right ones
	if model_root != null and holder.has_method("bind"):
		holder.call("bind", model_root)


# --- driving ------------------------------------------------------------------


func _process(_delta: float) -> void:
	# the skeleton is posed after the tree processes, so the magazine is placed here: following it
	# from the physics tick alone leaves it a frame behind the hand it is supposed to be in
	if _mag_handed:
		_follow_left_hand()


func _physics_process(_delta: float) -> void:
	if _mag_handed:
		_follow_left_hand()
	if _tree == null or _playback == null:
		return
	if agent != null and autodrive:
		_drive_from_agent()
	elif autodrive and _busy == &"":
		_travel(_base)


func _drive_from_agent() -> void:
	var dead: bool = agent.get("dead") == true or not agent.call("is_alive")
	if dead:
		_travel_one_shot(&"death_collapse")
		return
	_update_blend_from_agent()
	var requested := _requested_action()
	if requested != &"" and (requested == &"fire" or requested == &"fire_burst"):
		# sustained fire: restart the recoil on every shot instead of once per clip
		if requested == &"fire" and _busy == &"fire":
			_playback.start("fire")
			return
		if _busy == &"":
			_travel_one_shot(requested)
			return
	if requested != &"" and _busy == &"":
		_travel_one_shot(requested)
		return
	if _busy != &"":
		return
	if agent.call("is_staggered"):
		_travel_one_shot(&"stagger")
		return
	_travel(_state_for_brain())


func _requested_action() -> StringName:
	var animator: Node = agent.call("get_animator") if agent.has_method("get_animator") else null
	if animator == null:
		return &""
	var action: StringName = animator.call("current_action")
	match action:
		&"fire":
			return &"fire_burst" if _burst_hint() else &"fire"
		&"reload":
			return &"reload"
		&"reload_empty":
			return &"reload_empty"
		&"hit_react":
			return &"flinch_aim" if _base == &"aim" else &"hit_front"
		&"death":
			return &"death_collapse"
	return &""


## The gunner's gun is chained: a burst every third shot reads as suppression.
func _burst_hint() -> bool:
	return arch == &"gunner" and (_fired % 3) == 1


func _state_for_brain() -> StringName:
	var brain_state: StringName = &"idle"
	if "brain" in agent and agent.brain != null:
		brain_state = agent.brain.state
	if agent.call("is_crouching"):
		return &"crouch"
	var role: Dictionary = ROLE_HOLDS.get(arch, {})
	if role.has(brain_state):
		var hold: StringName = role[brain_state]
		if _state_exists(hold):
			return hold
	var mapped: StringName = BRAIN_STATES.get(brain_state, &"locomotion")
	if not _state_exists(mapped):
		mapped = &"locomotion"
	if mapped == &"aim" and not _can_see():
		mapped = &"locomotion"
	return mapped


func _can_see() -> bool:
	return agent.has_method("can_see_target") and agent.call("can_see_target")


func _update_blend_from_agent() -> void:
	var velocity := Vector3.ZERO
	if "velocity" in agent:
		velocity = agent.get("velocity")
	var speed := Vector2(velocity.x, velocity.z).length()
	var run_speed := 4.5
	if "archetype" in agent and agent.archetype != null:
		run_speed = agent.archetype.run_speed
	_set_param(SPEED_BLEND_PATH, clampf(speed / maxf(run_speed, 0.1), 0.0, 1.0))
	var local := Vector3.ZERO
	if model_root != null:
		local = model_root.global_transform.basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	var dir := Vector2(local.x * left_sign, -local.z)
	dir = dir.normalized() if dir.length() > 0.15 else Vector2.ZERO
	if agent.call("is_crouching"):
		_set_param(CROUCH_BLEND_PATH, dir)
	else:
		for layer: StringName in DIRECTION_LAYERS:
			_set_param(DIRECTION_LAYERS[layer], dir)


func set_blend(speed: float, direction: Vector2, crouch := false) -> void:
	if crouch:
		_set_param(CROUCH_BLEND_PATH, direction)
		return
	_set_param(SPEED_BLEND_PATH, speed)
	for layer: StringName in DIRECTION_LAYERS:
		_set_param(DIRECTION_LAYERS[layer], direction)


func _set_param(path: StringName, value: Variant) -> void:
	if _tree == null:
		return
	var current: Variant = _tree.get(path)
	if current == null:
		return
	_tree.set(path, value)


# --- state control --------------------------------------------------------------


func _travel(state: StringName) -> void:
	if _playback == null or state == &"":
		return
	_base = state
	if _playback.get_current_node() == String(state):
		_last_state = state
		return
	_playback.travel(String(state))
	if state != _last_state:
		_last_state = state
		state_changed.emit(state)


func _travel_one_shot(state: StringName) -> void:
	if not _state_exists(state):
		return
	_busy = state
	_playback.travel(String(state))
	state_changed.emit(state)


## Public one-shot request (gameplay, lab): returns false if the state does not exist.
func play(state: StringName) -> bool:
	if not _state_exists(state):
		return false
	_travel_one_shot(state)
	return true


## Inspection helper (animation lab): jump straight to a state, no one-shot bookkeeping.
func review(state: StringName) -> void:
	if _playback == null:
		return
	_busy = &""
	autodrive = false
	_playback.start(String(state), true)
	_last_state = state
	state_changed.emit(state)


func current_state() -> StringName:
	if _playback == null:
		return &""
	return StringName(_playback.get_current_node())


func animation_player() -> AnimationPlayer:
	return _player


func is_busy() -> bool:
	return _busy != &""


func _state_exists(state: StringName) -> bool:
	for s in all_states():
		if s == state:
			return true
	return false


func all_states() -> Array[StringName]:
	var out: Array[StringName] = []
	if _tree == null or _tree.tree_root == null:
		return out
	_collect_states(_tree.tree_root, out)
	return out


func _collect_states(node: AnimationNode, out: Array[StringName]) -> void:
	if node is AnimationNodeStateMachine:
		var sm := node as AnimationNodeStateMachine
		for state: String in sm.get_node_list():
			if state == "Start" or state == "End":
				continue
			out.append(StringName(state))
			_collect_states(sm.get_node(state), out)


func _on_animation_finished(name: StringName) -> void:
	# the tree reports the clip ("Gunner_Fire"), not the state: any state we started as a one-shot
	# hands control back here, and the guard is that we were in one at all
	if _busy == &"":
		return
	_busy = &""
	_hide_chip()
	_travel(_base if _base != &"" else &"locomotion")


# --- the officer's ID chip -------------------------------------------------------


## The chip the officer hands over (or has pulled loose) is a real prop in his left hand while the
## clip is running: the mission layer then either takes it from him or finds it on the body.
func _show_chip() -> void:
	if _chip and is_instance_valid(_chip):
		return
	if skeleton == null:
		return
	var hand := _ensure_hand_attachment("ChipHand", &"LeftHand")
	if hand == null:
		return
	_chip = (load(CHIP_SCENE) as PackedScene).instantiate() as Node3D
	_chip.name = "OfficerChip"
	_chip.transform = Transform3D(Basis.IDENTITY, CHIP_OFFSET)
	hand.add_child(_chip)


func _hide_chip() -> void:
	if _chip and is_instance_valid(_chip):
		_chip.queue_free()
	_chip = null


func _ensure_hand_attachment(node_name: String, bone: StringName) -> BoneAttachment3D:
	if skeleton == null or skeleton.find_bone(bone) < 0:
		return null
	for child in skeleton.get_children():
		if child is BoneAttachment3D and child.name == node_name:
			return child as BoneAttachment3D
	var attachment := BoneAttachment3D.new()
	attachment.name = node_name
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	return attachment


# --- animation events -----------------------------------------------------------


## Method tracks call this on the model root (graph builder: `_anim_event(label)`).
func _anim_event(label: StringName) -> void:
	match label:
		&"fire":
			_fired += 1
			fired.emit(_fired)
		&"footstep":
			footstep.emit()
		&"mag_out":
			_take_magazine()
		&"mag_in", &"mag_seat":
			_return_magazine()
		&"chip_pull", &"chip_out":
			_show_chip()
		&"chip_taken":
			_hide_chip()
		_:
			pass
	animation_event.emit(label)


## Hand the magazine to the left hand so it rides the reload instead of sitting in the well.
func _take_magazine() -> void:
	if _magazine == null:
		_magazine = _find_magazine()
	if _magazine == null or skeleton == null:
		return
	_mag_home = _magazine.get_parent()
	_mag_home_transform = _magazine.transform
	_mag_handed = true
	_follow_left_hand()


func _return_magazine() -> void:
	if _magazine == null or _mag_home == null:
		return
	_mag_handed = false
	_magazine.global_transform = _mag_home.global_transform * _mag_home_transform


## Keep the magazine in the fist while it is out. Its node frame is the weapon's, so the placement is
## the left hand's world pose times the magazine's grip in bone space; driving it from the bone every
## frame means the magazine follows the hand exactly, with no reparenting lag.
func _follow_left_hand() -> void:
	if not _mag_handed or _magazine == null or skeleton == null:
		return
	var bone := skeleton.find_bone("LeftHand")
	if bone < 0:
		return
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
	_magazine.global_transform = hand * Transform3D(MAG_BASIS, MAG_OFFSET)


func _find_magazine() -> Node3D:
	for node in find_children("*", "Node3D", true, false):
		if String(node.name).contains("Magazine"):
			return node as Node3D
	return null
