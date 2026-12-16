@tool
class_name AimOffset
extends SkeletonModifier3D

## Pitches the chest — and with it the shoulders, the arms and whatever they are holding — by the
## difference between the aim the player asked for and the pitch the aim clip was authored at.
##
## Without it a third-person aim is only true on the horizon: the clip holds the rifle level, the
## camera pitches up, and the sights walk out of the middle of the screen. With it the chest leads the
## camera, which is what an aim offset does in every shooter that has one, and the sights stay on the
## line of fire up to `max_degrees` of elevation.
##
## Additive on top of the animation, so it composes with any clip; `weight` is the aim blend, so it
## fades in and out with the rest of the stance instead of snapping.

@export var enabled := true
## The chest, not the spine: the shoulders hang off the upper chest, so this is the joint that
## carries the weapon.
@export var bone := &"UpperChest"
## Reflection this will apply, so looking almost straight up does not fold the character in half.
@export var max_degrees := 45.0
## Radians the chest still needs to pitch to match the camera. Written by the character controller.
var pitch := 0.0
## 0..1, the aim blend the camera is running.
var weight := 0.0

var _index := -1
var _rest := Basis()
var _checked := false


func _ensure() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_index = sk.find_bone(bone)
	_checked = true
	if _index >= 0:
		_rest = sk.get_bone_global_pose(_index).basis.orthonormalized()


func _process_modification() -> void:
	if not enabled or weight <= 0.001:
		return
	if not _checked:
		_ensure()
	if _index < 0:
		return
	var sk := get_skeleton()
	var degrees := clampf(rad_to_deg(pitch) * weight, -max_degrees, max_degrees)
	if absf(degrees) < 0.01:
		return
	# A world-axis rotation carried into the bone's own space. Bone poses are relative to the parent
	# bone, so the delta is conjugated by the parent's pose, not by this bone's: rotating about the
	# bone's own frame only turns part of the requested angle into chest pitch (it moved 10 degrees
	# of aim by 5 before), and the parent is the frame the pose is written in.
	#
	# The axis crosses the skeleton's own yaw first: poses live in skeleton space and every shipped
	# rig is yawed 180 degrees to face the controller's forward, so a world RIGHT taken straight to
	# the bones points the other way along the rig and the chest pitches away from the aim.
	var to_skeleton := sk.global_transform.basis.orthonormalized().inverse()
	var axis := (to_skeleton * Vector3.RIGHT).normalized()
	var parent := sk.get_bone_parent(_index)
	var frame := Basis()
	if parent >= 0:
		frame = sk.get_bone_global_pose(parent).basis.orthonormalized()
	var delta := Quaternion(frame.inverse() * Basis(axis, deg_to_rad(degrees)) * frame)
	sk.set_bone_pose_rotation(_index, delta * sk.get_bone_pose_rotation(_index))
