## Attaches the carried charge to the runner and pays for it: slower legs, a heavier camera and a
## gun lockout in both hands. A runner whose kit includes a sidearm keeps a hand free, so the
## charge rides the back and the pistol still works.
class_name CarryRig
extends Node3D

signal attached(node: Node3D)
signal released(node: Node3D)

var profile: CarryProfile
var player: ThirdPersonCharacter
var cargo: Node3D
var carrying := false
var one_handed := false

var _speed_backup: Dictionary = {}
var _camera_backup: Dictionary = {}
var _original_parent: Node
var _sway := 0.0


func setup(target: ThirdPersonCharacter, carry_profile: CarryProfile) -> void:
	player = target
	profile = carry_profile
	if profile == null:
		profile = load("res://resources/mission/carry_bomb.tres") as CarryProfile
	one_handed = profile.allows_sidearm(player.definition)
	name = "CarryRig"


func attach(node: Node3D) -> void:
	if node == null or player == null:
		return
	if carrying:
		release()
	var anchor := _anchor_for(one_handed)
	_original_parent = node.get_parent()
	_speed_backup = {
		"walk_speed": player.walk_speed,
		"run_speed": player.run_speed,
		"sprint_speed": player.sprint_speed,
		"crouch_speed": player.crouch_speed,
		"aim_speed": player.aim_speed,
	}
	player.walk_speed = _speed_backup.walk_speed * profile.walk_multiplier
	player.run_speed = _speed_backup.run_speed * profile.run_multiplier
	player.sprint_speed = _speed_backup.sprint_speed * profile.sprint_multiplier
	player.crouch_speed = _speed_backup.crouch_speed * profile.crouch_multiplier
	player.aim_speed = _speed_backup.aim_speed * profile.aim_multiplier
	if player.camera_rig:
		_camera_backup = {
			"distance": player.camera_rig.distance,
			"fov": player.camera_rig.fov,
			"pivot_height": player.camera_rig.pivot_height,
		}
		player.camera_rig.distance += profile.camera_distance_bonus
		player.camera_rig.fov += profile.camera_fov_offset
		player.camera_rig.pivot_height -= 0.06
	cargo = node
	node.get_parent().remove_child(node)
	anchor.add_child(node)
	node.transform = Transform3D(Basis.from_euler(_pose_rotation()), _pose_offset())
	node.visible = true
	carrying = true
	attached.emit(node)


## Hands the charge back to the world; the caller positions it.
func release() -> void:
	if cargo == null:
		return
	_restore_penalties()
	var node := cargo
	cargo = null
	carrying = false
	var parent := _original_parent if is_instance_valid(_original_parent) else get_parent()
	if parent:
		node.reparent(parent, false)
	released.emit(node)


func blocks_weapon_use() -> bool:
	return carrying and not one_handed


func pose_name() -> String:
	if not carrying:
		return "EMPTY"
	return "BACK SLUNG" if one_handed else "BOTH HANDS"


func _process(delta: float) -> void:
	if not carrying or cargo == null or player == null:
		return
	_sway += delta * (2.0 + player.get_horizontal_speed())
	var lateral := sin(_sway * 3.1) * profile.sway_strength * 0.004
	var bounce := absf(sin(_sway * 2.6)) * profile.sway_strength * 0.003
	cargo.position = _pose_offset() + Vector3(lateral, -bounce, 0.0)
	cargo.rotation = _pose_rotation()


func _anchor_for(on_back: bool) -> Node3D:
	var model := player.model_root if player else null
	if model == null:
		return self
	if on_back or profile.hand_bone == "":
		return model
	var skeleton := _skeleton(model)
	if skeleton and skeleton.find_bone(profile.hand_bone) >= 0:
		var bone := BoneAttachment3D.new()
		bone.name = "CarryBone"
		bone.bone_name = profile.hand_bone
		model.add_child(bone)
		return bone
	return model


func _skeleton(root: Node) -> Skeleton3D:
	for child in root.get_children():
		if child is Skeleton3D:
			return child
		var found := _skeleton(child)
		if found:
			return found
	return null


func _pose_offset() -> Vector3:
	return profile.back_offset if one_handed else profile.hold_offset


func _pose_rotation() -> Vector3:
	var degrees := profile.back_rotation if one_handed else profile.hold_rotation
	return Vector3(deg_to_rad(degrees.x), deg_to_rad(degrees.y), deg_to_rad(degrees.z))


func _restore_penalties() -> void:
	if player == null:
		return
	for key in _speed_backup:
		player.set(key, _speed_backup[key])
	_speed_backup.clear()
	if player.camera_rig and not _camera_backup.is_empty():
		player.camera_rig.distance = _camera_backup.distance
		player.camera_rig.fov = _camera_backup.fov
		player.camera_rig.pivot_height = _camera_backup.pivot_height
	_camera_backup.clear()
