## The contract between combat code and the animation layer (full spec: docs/combat-animation.md).
##
## Combat code never touches clips. It writes AnimationTree parameters under `parameters/combat/*`
## and asks for one-shots by name; this node answers with `hit_frame(action)` when the strike reaches
## its hit frame, whichever is driving it:
##   - real clips (two animation threads): an ActionPlayer calls `clip_hit_frame()` from a
##     method track on the hit frame, and the tree exposes `parameters/combat/aim_blend` etc.
##   - placeholder mode (today): an authored timeline with the same durations and hit frames, plus
##     procedural bone poses so the rig reads as aiming, swinging, reloading and dying.
class_name CombatAnimation
extends Node

signal hit_frame(action: StringName)
signal finished(action: StringName)
signal animation_event(name: StringName)

const PARAM_ROOT := "parameters/combat/"
const P_WEAPON_STATE := "weapon_state"
const P_AIM := "aim_blend"
const P_SPEED := "speed_blend"
const P_CROUCH := "crouch"
const P_GUARD := "guard"
const P_STAGGER := "stagger"
const P_DEAD := "dead"
const P_WEAPON_KIND := "weapon_kind"

## One-shots combat code may request, with the placeholder timing that stands in for the clips.
const CLIPS := {
	&"fire": {"length": 0.14, "hit": 0.0, "locks": false},
	&"reload": {"length": 1.25, "hit": 0.72, "locks": false},
	&"reload_empty": {"length": 1.75, "hit": 1.1, "locks": false},
	&"swap": {"length": 0.42, "hit": 0.2, "locks": false},
	&"swing_light": {"length": 0.52, "hit": 0.22, "locks": true},
	&"swing_heavy": {"length": 0.88, "hit": 0.46, "locks": true},
	&"guard_hit": {"length": 0.3, "hit": 0.05, "locks": false},
	&"parry": {"length": 0.45, "hit": 0.1, "locks": true},
	&"takedown_front": {"length": 1.65, "hit": 0.98, "locks": true},
	&"takedown_behind": {"length": 1.65, "hit": 0.92, "locks": true},
	&"finisher": {"length": 1.1, "hit": 0.5, "locks": true},
	&"melee_butt": {"length": 0.83, "hit": 0.34, "locks": true},
	&"hit_react": {"length": 0.32, "hit": 0.05, "locks": false},
	&"peek": {"length": 0.6, "hit": -1.0, "locks": false},
	&"death": {"length": 0.9, "hit": 0.25, "locks": true},
}

var skeleton: Skeleton3D
var animation_tree: AnimationTree
var pose: CombatPose
## Optional authored clip per action, played on the model's own AnimationPlayer while the tree is
## held. Killshot's butt-strokes live there: the shared state machine does not name them.
var visual_clips: Dictionary = {}
var uses_real_clips := false
var aim_blend := 0.0
var speed_blend := 0.0
var crouching := false
var guarding := false
var staggered := false
var dead := false
var weapon_kind: WeaponDefinition.Kind = WeaponDefinition.Kind.GUN
var weapon_state := 0

var _action: StringName = &""
var _action_time := 0.0
var _action_length := 0.0
var _action_hit := -1.0
var _action_locks := false
var _hit_done := false
var _params := {}
var _clip_player: AnimationPlayer
var _visual: StringName = &""


func attach(model: Node3D) -> void:
	if model == null:
		return
	skeleton = _find_skeleton(model)
	animation_tree = model.find_child("AnimationTree", true, false) as AnimationTree
	_clip_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	uses_real_clips = animation_tree != null and _tree_has_combat_params(animation_tree)
	# A character with a real animation graph (the WARDEN cast) is driven by its own model script:
	# the placeholder pose would fight every clip on the skeleton.
	var graph_driven := animation_tree != null and animation_tree.active
	if skeleton and not graph_driven:
		pose = CombatPose.new()
		pose.name = "CombatPose"
		add_child(pose)
		pose.bind(skeleton)


func _find_skeleton(model: Node3D) -> Skeleton3D:
	var found := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if found:
		return found
	for child in model.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null


func _tree_has_combat_params(tree: AnimationTree) -> bool:
	for prop in tree.get_property_list():
		if String(prop.get("name", "")).begins_with(PARAM_ROOT):
			return true
	return false


## AnimationTree exposes its parameters as plain properties in Godot 4.7; there is no parameter list.
func _has_param(tree: AnimationTree, name: String) -> bool:
	for prop in tree.get_property_list():
		if String(prop.get("name", "")) == name:
			return true
	return false


## Request a one-shot. Returns false when another locking action (a swing, a takedown) is running.
func play(action: StringName) -> bool:
	if not CLIPS.has(action):
		push_warning("Unknown combat animation: %s" % action)
		return false
	if is_locked() and CLIPS[action]["locks"]:
		return false
	# A new one-shot always ends the previous authored clip: an interrupted strike must hand the
	# skeleton back to the tree, or the character is left frozen mid-swing with no locomotion.
	_release_visual()
	_action = action
	_action_time = 0.0
	_action_length = CLIPS[action]["length"]
	_action_hit = CLIPS[action]["hit"]
	_action_locks = CLIPS[action]["locks"]
	_hit_done = false
	if uses_real_clips:
		_set_trigger(action)
	if pose:
		pose.start_action(action, _action_length)
	_play_visual(action)
	return true


## Called by a method track on the real clip's hit frame.
func clip_hit_frame() -> void:
	_emit_hit()


func is_locked() -> bool:
	return _action_locks and _action_time < _action_length


func current_action() -> StringName:
	return _action


func action_progress() -> float:
	if _action_length <= 0.0:
		return 1.0
	return clampf(_action_time / _action_length, 0.0, 1.0)


func _process(delta: float) -> void:
	if _action != &"":
		_action_time += delta
		if _action_hit >= 0.0 and not _hit_done and _action_time >= _action_hit:
			_emit_hit()
		if _action_time >= _action_length:
			var done := _action
			_action = &""
			_action_locks = false
			if pose:
				pose.end_action()
			_release_visual()
			finished.emit(done)
		elif pose:
			pose.set_action_time(_action_time, _action_length, _action_hit)
	if pose:
		pose.set_context(aim_blend, speed_blend, crouching, guarding, staggered, dead, weapon_kind)
	_push_params()


## Authored clip support: when a character carries a clip the state machine does not name (Killshot's
## rifle and pistol butt-strokes), the clip plays on the model's own AnimationPlayer while the tree is
## held, then the tree resumes. Miss it and the action is still timed, just not drawn.
func _play_visual(action: StringName) -> void:
	_release_visual()
	if _clip_player == null or not visual_clips.has(action):
		return
	var clip: StringName = visual_clips[action]
	if clip == &"" or not _clip_player.has_animation(clip):
		return
	_visual = action
	if animation_tree:
		animation_tree.active = false
	_clip_player.play(clip, 0.08)


func _release_visual() -> void:
	if _visual == &"":
		return
	_visual = &""
	if _clip_player:
		_clip_player.stop()
	if animation_tree:
		animation_tree.active = true


func _emit_hit() -> void:
	if _hit_done:
		return
	_hit_done = true
	hit_frame.emit(_action)


func _set_trigger(action: StringName) -> void:
	if animation_tree == null:
		return
	var param := String(PARAM_ROOT + String(action))
	if _has_param(animation_tree, param):
		animation_tree.set(param, true)


func _push_params() -> void:
	if not uses_real_clips or animation_tree == null:
		return
	_write_param(P_AIM, clampf(aim_blend, 0.0, 1.0))
	_write_param(P_SPEED, clampf(speed_blend, 0.0, 1.0))
	_write_param(P_CROUCH, crouching)
	_write_param(P_GUARD, guarding)
	_write_param(P_STAGGER, staggered)
	_write_param(P_DEAD, dead)
	_write_param(P_WEAPON_STATE, weapon_state)
	_write_param(P_WEAPON_KIND, 1 if weapon_kind == WeaponDefinition.Kind.BLADE else 0)


func _write_param(name: String, value: Variant) -> void:
	var key := PARAM_ROOT + name
	if _has_param(animation_tree, key):
		animation_tree.set(key, value)
