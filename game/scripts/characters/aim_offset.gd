@tool
class_name AimOffset
extends SkeletonModifier3D

## Pitches the torso — and with it the shoulders, the arms and whatever they are holding — by the
## difference between the aim the player asked for and the pitch the aim clip was authored at.
##
## Without it a third-person aim is only true on the horizon: the clip holds the rifle at its own
## bore angle, the camera pitches up or down, and the sights walk out of the middle of the screen.
## With it the torso leads the camera, which is what an aim offset does in every shooter that has
## one, and the sight line stays on the line of fire through the whole vertical range the player can
## look through.
##
## The demand is split down the spine rather than dumped on one joint: a small correction rides the
## upper chest, and a view of the player's own boots folds the chest and the spine as well, which is
## what a person does with a rifle held to their shoulder. The chain carries `max_degrees` per bone
## (`3 * max_degrees` in total), so every pitch the camera can reach is inside its range.
##
## The rotation is applied about the *character's* right axis — handed in by the controller, because
## the shipped rigs are authored facing the other way and a rig-local "right" pitches them the
## opposite way — and converted into each bone's own pose frame through that bone's parent chain
## (`F⁻¹ · R · F`, pre-multiplied onto the pose). Applying it with the wrong frame — conjugating by a
## stale global basis and post-multiplying — is what made an earlier version of this rotate the chest
## in yaw while it was asked to pitch, and then run away.

@export var enabled := true
## Lowest bone last: the demand fills the upper chest first, then the chest, then the spine.
@export var bones: Array[StringName] = [&"UpperChest", &"Chest", &"Spine"]
## Degrees one bone may take. The chain's range is this times the number of bones.
@export var max_degrees := 35.0
## Fraction of the remaining error taken per frame. This is an integrator, not a lookup: the elevation
## a given torso rotation buys depends on how far the aim clip has bladed the weapon across the body,
## so a controller that assumed one degree of rotation was one degree of bore could overshoot and
## oscillate. Half the error per frame is stable for every gain under 2 and settles in five.
@export var gain := 0.5
## Degrees of rotation the offset may change in one frame, so looking at the player's boots is a fast
## lead rather than a snap.
@export var max_slew_degrees := 12.0
## Radians the bore still has to move to meet the camera. Written by the character controller.
var pitch := 0.0
## The character's right axis, in world space: positive pitch rotates about it, which lifts the
## character's forward. Written by the character controller every frame it is aiming.
var axis := Vector3.RIGHT
## 0..1, the aim blend. Fades the whole offset out of the carry poses.
var weight := 0.0
## Radians currently applied, so the controller can close its own loop and the tests can read it.
var applied := 0.0

var _indices: Array[int] = []
var _checked := false


func _ensure() -> void:
	_checked = true
	_indices.clear()
	var sk := get_skeleton()
	if sk == null:
		return
	for bone in bones:
		_indices.append(sk.find_bone(bone))


## Degrees of pitch the whole chain can supply.
func capacity_degrees() -> float:
	return max_degrees * float(maxi(_indices.size(), bones.size()))


func _process_modification() -> void:
	if not enabled:
		applied = 0.0
		return
	if not _checked:
		_ensure()
	var sk := get_skeleton()
	if sk == null or _indices.is_empty():
		return
	var into_skeleton := sk.global_basis.inverse() * axis.normalized()
	if into_skeleton.length() < 0.001:
		return
	var pivot := into_skeleton.normalized()
	var cap := deg_to_rad(capacity_degrees())
	if weight <= 0.001:
		applied = 0.0
		return
	var slew := deg_to_rad(max_slew_degrees)
	applied = clampf(applied + clampf(pitch * weight * gain, -slew, slew), -cap, cap)
	if absf(applied) < 0.0002:
		applied = 0.0
		return
	# Greedy fill, upper chest first: each bone takes what is left up to its own limit.
	var parts: Array[float] = []
	var left := applied
	var limit := deg_to_rad(max_degrees)
	for i in _indices.size():
		var take := clampf(left, -limit, limit)
		parts.append(take)
		left -= take
	# Every rotation is about the same skeleton-space axis, so they commute: read every frame
	# first, then write, and the chain ends up rotated by the sum of the parts.
	var extras: Array[Quaternion] = []
	for i in _indices.size():
		var index := _indices[i]
		if index < 0:
			extras.append(Quaternion.IDENTITY)
			continue
		var pose := sk.get_bone_pose_rotation(index)
		var global := sk.get_bone_global_pose(index).basis.orthonormalized()
		var frame := global * Basis(pose).inverse()
		var rotation := Basis(pivot, parts[i])
		var inverse := frame.inverse()
		extras.append(Quaternion(inverse * rotation * frame) * pose)
	for i in _indices.size():
		if _indices[i] >= 0:
			sk.set_bone_pose_rotation(_indices[i], extras[i].normalized())
