## Sentinel's animation brain.
##
## Owns the AnimationTree state machine, drives it from the ThirdPersonCharacter above it (the
## controller's `anim_param_speed` hook feeds the locomotion speed blend), swaps the sword between
## the hand's Grip and the hip, and re-emits the animation's footfall / blade frames as signals.
##
## Bone and attachment conventions live in docs/animation-pipeline.md.
class_name SentinelModel
extends Node3D

## Emitted on the contact frame of a blade attack, parry or takedown. `phase` is the animation's
## label ("hit", "parry", "block"), so gameplay can spawn hits, trails and sparks here.
signal sword_hit(phase: StringName)
## Emitted for every animation event track (hit, footstep, sword_hand, sword_hip, ...).
signal sword_event(event: StringName)
signal state_changed(state: StringName)
signal combat_changed(enabled: bool)

const SPEED_BLEND_PATH := &"parameters/locomotion/speed/blend_position"
const DIRECTION_LAYERS := {
	&"walk": &"parameters/locomotion/walk/blend_position",
	&"jog": &"parameters/locomotion/jog/blend_position",
	&"run": &"parameters/locomotion/run/blend_position",
	&"sprint": &"parameters/locomotion/sprint/blend_position",
}
const CROUCH_BLEND_PATH := &"parameters/crouch/move/blend_position"
const CROUCH_COMBAT_BLEND_PATH := &"parameters/crouch_combat/move/blend_position"
const COMBAT_SPEED_PATH := &"parameters/combat_move/speed/blend_position"
const COMBAT_DIRECTION_LAYERS := {
	&"walk": &"parameters/combat_move/walk/blend_position",
	&"jog": &"parameters/combat_move/jog/blend_position",
	&"run": &"parameters/combat_move/run/blend_position",
}
const AIR_BLEND_PATH := &"parameters/air/blend_position"
const FREEFALL_BLEND_PATH := &"parameters/freefall/blend_position"

## States that play once and hand control back to the state they interrupted.
const ONE_SHOTS: Array[StringName] = [
	&"jump", &"land_soft", &"land_hard", &"vault", &"mantle", &"slide", &"climb",
	&"attack_l1", &"attack_l2", &"attack_l3", &"heavy_overhead", &"heavy_thrust",
	&"block_impact", &"parry", &"riposte", &"dodge_roll", &"backstep",
	&"takedown_front", &"takedown_back", &"hit_front", &"hit_back", &"stagger",
	&"knockdown", &"get_up", &"draw", &"sheathe",
]
## Reactions authored around a drawn sword: playing them unarmed snaps both hands into a grip
## around nothing, so they are refused until the sword is in hand.
const ARMED_ONLY: Array[StringName] = [&"hit_front", &"hit_back", &"stagger", &"knockdown"]
## Attack chain: pressing melee again inside the window advances the combo.
const COMBO_NEXT := {
	&"attack_l1": &"attack_l2",
	&"attack_l2": &"attack_l3",
	&"attack_l3": &"attack_l1",
}

@export var combat := false
@export var freefall := false
@export var ledge_hanging := false
@export var autodrive := true

var controller: ThirdPersonCharacter
var skeleton: Skeleton3D
var left_sign := 1.0

var _tree: AnimationTree
var _player: AnimationPlayer
var _playback: AnimationNodeStateMachinePlayback
var _busy: StringName = &""
var _queued: StringName = &""
var _last_state: StringName = &"locomotion"
var _sword_in_hand := false
## Downward speed at which the freefall blend reaches the full dive pose.
const FREEFALL_DIVE_SPEED := 42.0
## Current fall speed, written by whatever drives the freefall state.
var freefall_speed := 0.0
var _tree_named: Dictionary = {}

@onready var model_root: Node3D = $Model
# the attachments hang off the skeleton inside the instanced model
@onready var hand_attachment: BoneAttachment3D = find_child("SwordHand", true, false) as BoneAttachment3D
var _crouch_combat_ready := false
@onready var hip_attachment: BoneAttachment3D = find_child("SwordHip", true, false) as BoneAttachment3D
@onready var sword_hand: Node3D = hand_attachment.get_node_or_null("Sword") if hand_attachment else null
@onready var sword_hip: Node3D = hip_attachment.get_node_or_null("Sword") if hip_attachment else null


## The runner's exported library can lag the shared state machine (Killshot's is built from Sentinel's
## set). A clip the machine names but the library lacks leaves that blend point with nothing to play, so
## the nearest authored clip stands in until the export carries the real one: delete a line when it does.
const CLIP_ALIASES := {
	&"Sentinel_Crouch_FL": &"Sentinel_Crouch_F",
	&"Sentinel_Crouch_FR": &"Sentinel_Crouch_F",
	&"Sentinel_Crouch_BL": &"Sentinel_Crouch_B",
	&"Sentinel_Crouch_BR": &"Sentinel_Crouch_B",
	&"Sentinel_Crouch_Turn_L": &"Sentinel_Crouch_L",
	&"Sentinel_Crouch_Turn_R": &"Sentinel_Crouch_R",
	&"Sentinel_Stand_To_Crouch": &"Sentinel_Crouch_Idle",
	&"Sentinel_Crouch_To_Stand": &"Sentinel_Crouch_Idle",
	&"Sentinel_Crouch_Combat_Idle": &"Sentinel_Crouch_Idle",
	&"Sentinel_Crouch_Combat_F": &"Sentinel_Crouch_F",
	&"Sentinel_Crouch_Combat_B": &"Sentinel_Crouch_B",
	&"Sentinel_Crouch_Combat_L": &"Sentinel_Crouch_L",
	&"Sentinel_Crouch_Combat_R": &"Sentinel_Crouch_R",
}


func _ready() -> void:
	_tree = $AnimationTree as AnimationTree
	_player = $AnimationPlayer as AnimationPlayer
	_fill_missing_clips()
	_playback = _tree.get(&"parameters/playback") as AnimationNodeStateMachinePlayback
	skeleton = model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		for child in model_root.find_children("*", "Skeleton3D", true, false):
			skeleton = child as Skeleton3D
			break
	_measure_left_axis()
	_crouch_combat_ready = _tree.get(&"parameters/crouch_combat/move/blend_position") != null
	_tree.active = true
	_tree.animation_finished.connect(_on_animation_finished)
	controller = _find_controller()
	if controller:
		# the controller writes its speed straight into the locomotion blend
		controller.anim_param_speed = SPEED_BLEND_PATH
		controller.locomotion_state_changed.connect(_on_locomotion_state)
		controller.action_triggered.connect(_on_action)
		controller.landed.connect(_on_landed)
		controller.vaulted.connect(_on_vaulted)
	if not _sword_in_hand:
		_apply_sword_visibility()
	_travel(&"locomotion")


func _fill_missing_clips() -> void:
	if _player == null or _tree == null or _tree.tree_root == null:
		return
	var library := _player.get_animation_library(&"")
	if library == null:
		return
	var wanted: Array[StringName] = []
	_collect_clips(_tree.tree_root, wanted)
	for clip in wanted:
		if library.has_animation(clip):
			continue
		var stand_in: StringName = CLIP_ALIASES.get(clip, &"")
		if stand_in == &"" or not library.has_animation(stand_in):
			continue
		library.add_animation(clip, library.get_animation(stand_in).duplicate())


## Every clip the state machine can ask for, through blend spaces and nested trees.
func _collect_clips(node: AnimationNode, out: Array[StringName]) -> void:
	if node == null:
		return
	if node is AnimationNodeAnimation:
		out.append((node as AnimationNodeAnimation).animation)
	elif node is AnimationNodeStateMachine:
		var machine := node as AnimationNodeStateMachine
		for name in machine.get_node_list():
			_collect_clips(machine.get_node(name), out)
	elif node is AnimationNodeBlendSpace1D:
		var space := node as AnimationNodeBlendSpace1D
		for i in space.get_blend_point_count():
			_collect_clips(space.get_blend_point_node(i), out)
	elif node is AnimationNodeBlendSpace2D:
		var space := node as AnimationNodeBlendSpace2D
		for i in space.get_blend_point_count():
			_collect_clips(space.get_blend_point_node(i), out)
	elif node is AnimationNodeBlendTree:
		var tree := node as AnimationNodeBlendTree
		for name in tree.get_node_list():
			if name != &"output":
				_collect_clips(tree.get_node(name), out)


func _find_controller() -> ThirdPersonCharacter:
	var node := get_parent()
	while node and not node is ThirdPersonCharacter:
		node = node.get_parent()
	return node as ThirdPersonCharacter


func _measure_left_axis() -> void:
	# Blender exports the character's left along -X or +X depending on the axis conversion; read it
	# off the rig instead of assuming.
	if skeleton == null:
		return
	var hips := skeleton.find_bone("Hips")
	var left := skeleton.find_bone("LeftHand")
	var right := skeleton.find_bone("RightHand")
	if hips < 0 or left < 0 or right < 0:
		return
	var lp := skeleton.get_bone_global_rest(left).origin
	var rp := skeleton.get_bone_global_rest(right).origin
	left_sign = 1.0 if lp.x > rp.x else -1.0


func _physics_process(_delta: float) -> void:
	if skeleton == null:
		return
	if not autodrive:
		return
	if freefall:
		# fall speed drives the spread -> dive blend (0 = spread, 1 = dive)
		if controller != null and "velocity" in controller:
			freefall_speed = -float(controller.get("velocity").y)
		_set_param(&"freefall", clampf(freefall_speed / FREEFALL_DIVE_SPEED, 0.0, 1.0))
		_travel(&"freefall")
		return
	if ledge_hanging:
		_travel(&"hang")
		return
	var c := controller
	if c == null:
		return
	if c.is_vaulting:
		_travel(_vault_state(c))
		return
	if _busy != &"":
		return
	if not c.is_on_floor():
		_set_param(&"air", clampf(c.velocity.y / maxf(c.jump_velocity, 0.1), 0.0, 1.0))
		_travel(&"air")
		return
	_update_direction(c)
	if c.is_crouching:
		# crouched with the sword up has its own blend space: the guard owns the hands, so it cannot
		# be the walk crouch with a sword pasted on top
		_travel(&"crouch_combat" if (combat and _crouch_combat_ready) else &"crouch")
		return
	_travel(&"combat_move" if combat else &"locomotion")


func _vault_state(c: ThirdPersonCharacter) -> StringName:
	return &"mantle" if c.state == &"mantle" else &"vault"


func _update_direction(c: ThirdPersonCharacter) -> void:
	var local := model_root.global_transform.basis.inverse() * Vector3(c.velocity.x, 0.0, c.velocity.z)
	var dir := Vector2(local.x * left_sign, -local.z)
	if dir.length() > 0.15:
		dir = dir.normalized()
	else:
		dir = Vector2.ZERO
	if c.is_crouching:
		_set_param(CROUCH_BLEND_PATH, dir)
		_set_param(CROUCH_COMBAT_BLEND_PATH, dir)
	elif combat:
		_set_param(COMBAT_SPEED_PATH, clampf(c.get_horizontal_speed() / maxf(c.sprint_speed, 0.1), 0.0, 1.0))
		for layer: StringName in COMBAT_DIRECTION_LAYERS:
			_set_param(COMBAT_DIRECTION_LAYERS[layer], dir)
	else:
		for layer: StringName in DIRECTION_LAYERS:
			_set_param(DIRECTION_LAYERS[layer], dir)


func _set_param(path, value: Variant) -> void:
	var key := StringName(path)
	if _tree == null or _tree.get(key) == null:
		return
	if _tree.get(key) is Vector2 and value is float:
		return
	_tree.set(key, value)


func _travel(state: StringName) -> void:
	if _playback == null:
		return
	if _playback.get_current_node() == String(state):
		_last_state = state
		return
	_playback.travel(String(state))
	if state != _last_state:
		_last_state = state
		state_changed.emit(state)


# --- one-shots ----------------------------------------------------------------


## Play a one-shot state and return to the current base state when it finishes.
func play(state: StringName) -> bool:
	if _playback == null:
		return false
	if not _state_exists(state) and _tree.get(StringName(String(_state_path(state)) + "/current_length")) == null:
		push_warning("SentinelModel: no state %s" % state)
		return false
	if state in ARMED_ONLY and not _sword_in_hand:
		return false
	if _busy != &"" and COMBO_NEXT.has(_busy) and _state_exists(COMBO_NEXT[_busy]):
		_queued = state
		return true
	_busy = state
	_playback.travel(String(state))
	state_changed.emit(state)
	return true


## Inspection helper (animation lab): jump straight to a state, no one-shot bookkeeping.
func review(state: StringName) -> void:
	if _playback == null:
		return
	_busy = &""
	_queued = &""
	autodrive = false
	# start() snaps instead of blending, so a review scrub is instant and repeatable
	_playback.start(String(state), true)
	state_changed.emit(state)


func _state_exists(state: StringName) -> bool:
	for s in all_states():
		if s == state:
			return true
	return false


func _state_path(state: StringName) -> StringName:
	return StringName("parameters/%s" % state)


## Every state name reachable from the tree root, depth first (used by the smoke suite).
func all_states() -> Array[StringName]:
	var out: Array[StringName] = []
	if _tree == null:
		return out
	_collect_states(_tree.tree_root, "", out)
	return out


func _collect_states(node: AnimationNode, prefix: String, out: Array[StringName]) -> void:
	if node is AnimationNodeStateMachine:
		var sm := node as AnimationNodeStateMachine
		for state: String in sm.get_node_list():
			out.append(StringName(state))
			_collect_states(sm.get_node(state), state + "/", out)


func _on_animation_finished(name: StringName) -> void:
	if _queued != &"":
		var next := _queued
		_queued = &""
		_busy = next
		_playback.travel(String(next))
		state_changed.emit(next)
		return
	_busy = &""
	var base := _base_state()
	_travel(base)


func _base_state() -> StringName:
	if freefall:
		return &"freefall"
	if ledge_hanging:
		return &"hang"
	if controller and not controller.is_on_floor():
		return &"air"
	if controller and controller.is_crouching:
		return &"crouch"
	return &"combat_move" if combat else &"locomotion"


func _on_locomotion_state(state: StringName) -> void:
	if state == &"land":
		play(&"land_hard")
	if state == &"vault":
		play(&"vault")
	elif state == &"mantle":
		play(&"mantle")


func _on_landed(fall_speed: float) -> void:
	if _busy != &"":
		return
	if fall_speed > 12.0:
		play(&"land_hard")
	elif fall_speed > 4.0:
		play(&"land_soft")


func _on_vaulted(_height: float) -> void:
	if _busy == &"":
		play(&"vault")


func _on_action(action: StringName) -> void:
	match action:
		&"melee":
			_melee()
		&"weapon_swap":
			toggle_combat()
		&"fire":
			pass


func _melee() -> void:
	if not combat:
		toggle_combat()
		return
	if _busy != &"" and COMBO_NEXT.has(_busy):
		_queued = COMBO_NEXT[_busy]
		return
	play(&"attack_l1")


func toggle_combat() -> void:
	combat = not combat
	play(&"draw" if combat else &"sheathe")
	combat_changed.emit(combat)


# --- animation events ---------------------------------------------------------


## Called by the method tracks baked into every clip (see tools/build_sentinel_anim_graph.gd).
func _anim_event(event: StringName) -> void:
	match event:
		&"hit":
			sword_hit.emit(&"hit")
		&"parry":
			sword_hit.emit(&"parry")
		&"block":
			sword_hit.emit(&"block")
		&"sword_hand":
			_sword_in_hand = true
			_apply_sword_visibility()
		&"sword_hip":
			_sword_in_hand = false
			_apply_sword_visibility()
	sword_event.emit(event)


func _apply_sword_visibility() -> void:
	if sword_hand:
		sword_hand.visible = _sword_in_hand
	if sword_hip:
		sword_hip.visible = not _sword_in_hand


## The sword currently on screen (hand while fighting, hip otherwise).
func active_sword() -> Node3D:
	return sword_hand if _sword_in_hand else sword_hip


func is_busy() -> bool:
	return _busy != &""


func current_state() -> StringName:
	if _playback == null:
		return &""
	return StringName(_playback.get_current_node())
