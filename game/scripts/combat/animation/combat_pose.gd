## Placeholder bone posing for combat characters whose animation clips have not landed yet.
## Blends a small pose library (idle, aim, guard, reload, swings, stagger, death) plus a speed
## driven locomotion overlay onto any SkeletonProfileHumanoid rig. Clips replace it wholesale:
## CombatAnimation only drives this node when no combat AnimationTree parameters are present.
class_name CombatPose
extends Node

const BONES_OF_INTEREST: Array[StringName] = [
	&"Hips", &"Spine", &"Chest", &"UpperChest", &"Neck", &"Head",
	&"LeftShoulder", &"LeftUpperArm", &"LeftLowerArm", &"LeftHand",
	&"RightShoulder", &"RightUpperArm", &"RightLowerArm", &"RightHand",
	&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot",
	&"RightUpperLeg", &"RightLowerLeg", &"RightFoot",
]

## Euler offsets in bone-local degrees. Axes are the rig's local bone axes (Y along the bone),
## so X bends the limb forward/back, Z swings it out/in, Y twists it.
const POSES := {
	&"idle": {
		&"LeftUpperArm": Vector3(-72, 0, 6), &"LeftLowerArm": Vector3(0, 0, 10),
		&"RightUpperArm": Vector3(-72, 0, -6), &"RightLowerArm": Vector3(0, 0, -10),
		&"Spine": Vector3(-2, 0, 0),
	},
	&"gun_hip": {
		&"LeftUpperArm": Vector3(-58, 0, 24), &"LeftLowerArm": Vector3(0, 0, 62),
		&"RightUpperArm": Vector3(-60, 0, -18), &"RightLowerArm": Vector3(0, 0, -58),
		&"Chest": Vector3(-4, 0, 0), &"Head": Vector3(2, 0, 0),
	},
	&"gun_aim": {
		&"LeftUpperArm": Vector3(-56, 0, 30), &"LeftLowerArm": Vector3(0, 0, 74),
		&"RightUpperArm": Vector3(-58, 0, -26), &"RightLowerArm": Vector3(0, 0, -70),
		&"Chest": Vector3(-6, 0, 0), &"Neck": Vector3(-3, 0, 0),
	},
	&"gun_recoil": {
		&"UpperChest": Vector3(7, 0, 0), &"Chest": Vector3(4, 0, 0),
		&"RightUpperArm": Vector3(-64, 0, -26), &"Head": Vector3(4, 0, 0),
	},
	&"gun_reload": {
		&"LeftUpperArm": Vector3(-45, 0, 40), &"LeftLowerArm": Vector3(0, 0, 95),
		&"RightUpperArm": Vector3(-70, 0, -10), &"RightLowerArm": Vector3(0, 0, -40),
		&"Chest": Vector3(-8, 0, 0), &"Head": Vector3(-10, 0, 0),
	},
	&"sword_idle": {
		&"RightUpperArm": Vector3(-46, 0, -18), &"RightLowerArm": Vector3(0, 0, -70),
		&"LeftUpperArm": Vector3(-64, 0, 10), &"LeftLowerArm": Vector3(0, 0, 26),
		&"Chest": Vector3(-2, 0, 0),
	},
	&"sword_guard": {
		&"LeftUpperArm": Vector3(-50, 0, 46), &"LeftLowerArm": Vector3(0, 0, 92),
		&"RightUpperArm": Vector3(-52, 0, -30), &"RightLowerArm": Vector3(0, 0, -80),
		&"Chest": Vector3(-6, 0, 0), &"Head": Vector3(-4, 0, 0),
	},
	&"swing_windup_light": {
		&"RightUpperArm": Vector3(-40, 0, 50), &"RightLowerArm": Vector3(0, 0, -50),
		&"Chest": Vector3(2, -20, 0), &"Hips": Vector3(0, -10, 0),
	},
	&"swing_strike_light": {
		&"RightUpperArm": Vector3(-70, 0, -55), &"RightLowerArm": Vector3(0, 0, -10),
		&"Chest": Vector3(-4, 24, 0), &"Hips": Vector3(0, 12, 0), &"Head": Vector3(-6, 10, 0),
	},
	&"swing_windup_heavy": {
		&"RightUpperArm": Vector3(10, 0, 55), &"RightLowerArm": Vector3(0, 0, -60),
		&"LeftUpperArm": Vector3(-40, 0, 30), &"Chest": Vector3(4, -26, 0), &"Hips": Vector3(0, -14, 0),
	},
	&"swing_strike_heavy": {
		&"RightUpperArm": Vector3(-95, 0, -60), &"RightLowerArm": Vector3(0, 0, -6),
		&"LeftUpperArm": Vector3(-44, 0, 24), &"Chest": Vector3(-14, 30, 0),
		&"Hips": Vector3(0, 16, 0), &"Head": Vector3(-12, 10, 0),
	},
	&"stagger": {
		&"Chest": Vector3(14, 0, 0), &"UpperChest": Vector3(10, 0, 0), &"Head": Vector3(10, 0, 0),
		&"LeftUpperArm": Vector3(-40, 0, 30), &"RightUpperArm": Vector3(-40, 0, -30),
	},
	&"crouch": {
		&"Hips": Vector3(12, 0, 0), &"Spine": Vector3(-6, 0, 0),
		&"LeftUpperLeg": Vector3(-55, 0, 0), &"RightUpperLeg": Vector3(-55, 0, 0),
		&"LeftLowerLeg": Vector3(-70, 0, 0), &"RightLowerLeg": Vector3(-70, 0, 0),
		&"LeftFoot": Vector3(40, 0, 0), &"RightFoot": Vector3(40, 0, 0),
	},
	&"death": {
		&"Hips": Vector3(20, 0, 0), &"Spine": Vector3(16, 0, 0), &"Chest": Vector3(14, 0, 0),
		&"Head": Vector3(18, 0, 0),
		&"LeftUpperArm": Vector3(-18, 0, 54), &"RightUpperArm": Vector3(-22, 0, -48),
		&"LeftUpperLeg": Vector3(-20, 0, -6), &"RightUpperLeg": Vector3(-14, 0, 6),
		&"LeftLowerLeg": Vector3(-26, 0, 0), &"RightLowerLeg": Vector3(-20, 0, 0),
	},
}

const ACTION_POSES := {
	&"fire": [&"gun_recoil", 1.0],
	&"reload": [&"gun_reload", 1.0],
	&"reload_empty": [&"gun_reload", 1.0],
	&"swap": [&"gun_reload", 0.35],
	&"hit_react": [&"stagger", 0.7],
	&"guard_hit": [&"stagger", 0.35],
	&"parry": [&"swing_strike_light", 1.0],
}

var skeleton: Skeleton3D
var _bone_index: Dictionary = {}
var _rest: Dictionary = {}
var _current: Dictionary = {}

var _aim := 0.0
var _speed := 0.0
var _crouch := false
var _guard := false
var _stagger := false
var _dead := false
var _kind := WeaponDefinition.Kind.GUN
var _action: StringName = &""
var _action_time := 0.0
var _action_length := 1.0
var _action_hit := -1.0
var _phase := 0.0
var _time := 0.0


func bind(target: Skeleton3D) -> void:
	skeleton = target
	_bone_index.clear()
	_rest.clear()
	_current.clear()
	for bone in BONES_OF_INTEREST:
		var idx := skeleton.find_bone(bone)
		if idx < 0:
			continue
		_bone_index[bone] = idx
		_rest[bone] = Vector3.ZERO
		_current[bone] = Vector3.ZERO


func start_action(action: StringName, length: float) -> void:
	_action = action
	_action_time = 0.0
	_action_length = maxf(length, 0.01)
	_action_hit = -1.0


func set_action_time(time: float, length: float, hit: float) -> void:
	_action_time = time
	_action_length = maxf(length, 0.01)
	_action_hit = hit


func end_action() -> void:
	_action = &""


func set_context(
	aim: float, speed: float, crouch: bool, guard: bool, stagger: bool, dead: bool,
	kind: WeaponDefinition.Kind
) -> void:
	_aim = aim
	_speed = speed
	_crouch = crouch
	_guard = guard
	_stagger = stagger
	_dead = dead
	_kind = kind


func _process(delta: float) -> void:
	if skeleton == null:
		return
	_time += delta
	var target := _compose_target()
	for bone: StringName in target:
		var desired: Vector3 = target[bone]
		var current: Vector3 = _current[bone]
		var blended := current.lerp(desired, 1.0 - exp(-14.0 * delta))
		_current[bone] = blended
		var idx: int = _bone_index[bone]
		skeleton.set_bone_pose_rotation(idx, Quaternion.from_euler(
			Vector3(deg_to_rad(blended.x), deg_to_rad(blended.y), deg_to_rad(blended.z))))


func _compose_target() -> Dictionary:
	var target: Dictionary = {}
	if _dead:
		return _add_pose(target, POSES[&"death"], 1.0)
	var base: StringName
	if _kind == WeaponDefinition.Kind.BLADE:
		base = &"sword_guard" if _guard else &"sword_idle"
	else:
		base = &"gun_aim" if _aim > 0.5 else &"gun_hip"
	_add_pose(target, POSES[base], 1.0)
	if _crouch:
		_add_pose(target, POSES[&"crouch"], 0.85)
	if _stagger:
		_add_pose(target, POSES[&"stagger"], 0.9)
	_add_locomotion(target)
	_add_action(target)
	return target


func _add_locomotion(target: Dictionary) -> void:
	if _speed <= 0.02:
		return
	var swing: float = sin(_time * lerpf(5.0, 9.0, _speed)) * (6.0 + 22.0 * _speed)
	var arm := swing * 0.6
	_add_bone(target, &"LeftUpperLeg", Vector3(-swing, 0, 0))
	_add_bone(target, &"RightUpperLeg", Vector3(swing, 0, 0))
	_add_bone(target, &"LeftLowerLeg", Vector3(-maxf(swing, 0.0) * 1.4, 0, 0))
	_add_bone(target, &"RightLowerLeg", Vector3(-maxf(-swing, 0.0) * 1.4, 0, 0))
	if _kind == WeaponDefinition.Kind.GUN and _aim > 0.5:
		return
	_add_bone(target, &"LeftUpperArm", Vector3(0, 0, arm))
	_add_bone(target, &"RightUpperArm", Vector3(0, 0, -arm))


func _add_action(target: Dictionary) -> void:
	if _action == &"":
		return
	var t := clampf(_action_time / _action_length, 0.0, 1.0)
	match _action:
		&"swing_light":
			_swing(target, &"swing_windup_light", &"swing_strike_light", t)
		&"swing_heavy", &"finisher":
			_swing(target, &"swing_windup_heavy", &"swing_strike_heavy", t)
		&"takedown_behind", &"takedown_front":
			_add_pose(target, POSES[&"swing_windup_light"], 1.0 - t)
			_add_pose(target, POSES[&"swing_strike_light"], t)
		&"death":
			_add_pose(target, POSES[&"death"], minf(t * 2.0, 1.0))
		_:
			if ACTION_POSES.has(_action):
				var entry: Array = ACTION_POSES[_action]
				var weight: float = float(entry[1]) * (1.0 - pow(absf(t - 0.35) * 2.0, 2.0))
				_add_pose(target, POSES[entry[0]], clampf(weight, 0.0, 1.0))


func _swing(target: Dictionary, windup: StringName, strike: StringName, t: float) -> void:
	if t < 0.42:
		_add_pose(target, POSES[windup], smoothstep(0.0, 0.42, t))
	else:
		_add_pose(target, POSES[strike], smoothstep(0.42, 0.62, t) * (1.0 - smoothstep(0.8, 1.0, t)))


func _add_pose(target: Dictionary, pose: Dictionary, weight: float) -> Dictionary:
	if weight <= 0.0:
		return target
	for bone: StringName in pose:
		if not _bone_index.has(bone):
			continue
		var euler: Vector3 = pose[bone]
		_add_bone(target, bone, euler * weight)
	return target


func _add_bone(target: Dictionary, bone: StringName, euler: Vector3) -> void:
	if not _bone_index.has(bone):
		return
	target[bone] = (target.get(bone, Vector3.ZERO) as Vector3) + euler
