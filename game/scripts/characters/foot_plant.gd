@tool
class_name FootPlant
extends SkeletonModifier3D

## Keeps a character's feet on the ground the world actually has, not the one the clip was authored
## on.
##
## The cycles are authored in place on flat ground, and the validator proves the planted foot is
## motionless there (`art/scripts/validate_locomotion.py`). This modifier is the runtime half of the
## problem: on a slope, a stair or a catwalk the floor under each boot stops being the same height,
## and a baked cycle can only float over it or sink through it. So every frame, after the animation
## has posed the skeleton:
##
##   1. cast two rays under each boot (ball and heel) onto the world's collision,
##   2. drop or lift the pelvis so the lower foot can reach its floor inside the leg's reach,
##   3. solve each leg with two-bone IK to put the sole on the surface it found, keeping the foot's
##      pitch from the clip so heel strikes and toe-offs still read,
##
## and the planted foot stops sliding down the stair while the body keeps moving. Feet that are
## genuinely in the air (a run's flight phase, a jump) are left alone: a boot only gets planted while
## the clip says it is below `contact_band` over its own lowest point.

@export var enabled := true
## How far below its rest height a boot may be considered grounded, in metres.
@export var contact_band := 0.06
## Largest pelvis correction this will apply, so a bad ray cannot fold the character in half.
@export var max_pelvis_drop := 0.18
## Bone names, per the project's SkeletonProfileHumanoid rigs.
@export var hips_bone := &"Hips"
@export var leg_bones: Array[StringName] = [
	&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"LeftToes",
	&"RightUpperLeg", &"RightLowerLeg", &"RightFoot", &"RightToes",
]
## Rest length of the boot from the ankle to the ball, for the toe ray.
@export var foot_length := 0.19
## Physics layers the ground scan looks at.
@export_flags_3d_physics var ground_mask := 1

var _idx := {}
var _rest := {}
var _ready_done := false

func _ensure() -> void:
	if _ready_done:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	for n in [hips_bone] + leg_bones:
		var i := sk.find_bone(n)
		if i >= 0:
			_idx[n] = i
			_rest[n] = sk.get_bone_global_rest(i)
	_ready_done = _idx.has(hips_bone) and _idx.size() >= 9

func _ground_under(from: Vector3) -> Variant:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.6, from + Vector3.DOWN * 0.9,
		ground_mask, [get_skeleton().owner])
	var hit := space.intersect_ray(q)
	return null if hit.is_empty() else hit["position"]

func _process_modification() -> void:
	if not enabled:
		return
	_ensure()
	if not _ready_done:
		return
	var sk := get_skeleton()
	var skeleton_xform := sk.global_transform

	# 1. probe the floor under the ball and the heel of each boot
	var probe := {}
	for side in ["Left", "Right"]:
		var foot: StringName = StringName(side + "Foot")
		var toes: StringName = StringName(side + "Toes")
		if not _idx.has(foot):
			continue
		var fm := sk.get_bone_global_pose(_idx[foot])
		var ankle_ball := skeleton_xform * (fm.origin + fm.basis.y * foot_length)
		var ankle := skeleton_xform * fm.origin
		var g_ball = _ground_under(ankle_ball)
		var g_heel = _ground_under(ankle)
		var floor_y: float = -INF
		if g_ball != null:
			floor_y = max(floor_y, g_ball.y)
		if g_heel != null:
			floor_y = max(floor_y, g_heel.y)
		if floor_y == -INF:
			continue
		var sole: float = min(ankle.y, ankle_ball.y)
		probe[side] = {"floor": floor_y, "sole": sole, "pitch": _pitch_of(fm.basis)}

	# 2. only feet the clip has on the ground get planted; the pelvis follows the lowest of them
	var planted := []
	var floor := INF
	for side in probe:
		var p: Dictionary = probe[side]
		if p["sole"] - p["floor"] < contact_band:
			planted.append(side)
			floor = min(floor, p["floor"])
	if planted.is_empty():
		return

	# pelvis: enough drop or lift that the lowest planted boot can reach its floor
	var hips := sk.get_bone_global_pose(_idx[hips_bone])
	var want := 0.0
	for side in planted:
		var p: Dictionary = probe[side]
		want = min(want, p["floor"] - p["sole"])
	var drop := clampf(-want, -0.02, max_pelvis_drop)
	if absf(drop) > 0.001:
		hips.origin.y += drop
		_set_global(sk, _idx[hips_bone], hips)

	# 3. two-bone IK per planted leg
	for side in planted:
		var p: Dictionary = probe[side]
		_plant_leg(sk, skeleton_xform, side, p["floor"], p["pitch"])


func _pitch_of(basis: Basis) -> float:
	# positive when the boot is toe-down: the toe end sits lower than the heel
	return atan2(-basis.y.y, absf(basis.y.z) + 1e-5)


func _plant_leg(sk: Skeleton3D, skeleton_xform: Transform3D, side: String, floor_y: float,
		pitch: float) -> void:
	var upper_i: int = _idx.get(StringName(side + "UpperLeg"), -1)
	var lower_i: int = _idx.get(StringName(side + "LowerLeg"), -1)
	var foot_i: int = _idx.get(StringName(side + "Foot"), -1)
	if upper_i < 0 or lower_i < 0 or foot_i < 0:
		return
	var upper := sk.get_bone_global_pose(upper_i)
	var lower := sk.get_bone_global_pose(lower_i)
	var foot := sk.get_bone_global_pose(foot_i)
	var l1 := upper.basis.y.length()
	var l2 := lower.basis.y.length()
	var hip := upper.origin
	# target: keep the boot where the clip put it horizontally, but put its sole on the floor
	var target := foot.origin
	var sole_offset: float = foot.origin.y - _sole_of(sk, skeleton_xform, foot_i)
	target.y = floor_y - sole_offset + (sk.global_transform.origin.y - skeleton_xform.origin.y)
	var to_target := target - hip
	var dist := clampf(to_target.length(), 0.05, (l1 + l2) * 0.995)
	if to_target.length() < 1e-4:
		return
	var dirn := to_target.normalized()
	var cos_hip := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var a := acos(cos_hip)
	# the knee breaks forward and slightly out, matching the clips
	var s := 1.0 if side == "Left" else -1.0
	var fwd := Vector3(0.2 * s, 0.0, 1.0).normalized()
	var axis := dirn.cross(fwd)
	if axis.length() < 1e-4:
		axis = dirn.cross(Vector3.RIGHT)
	axis = axis.normalized()
	var knee := hip + (dirn * cos(a) + axis * sin(a)) * l1
	var ankle := hip + dirn * dist

	var thigh_basis := _aim(hip, knee, fwd)
	var shin_basis := _aim(knee, ankle, fwd)
	_set_global_rot(sk, upper_i, thigh_basis)
	_set_global_rot(sk, lower_i, shin_basis)
	# the boot keeps the clip's pitch but sits on its contact
	var foot_basis := foot.basis.orthonormalized()
	_set_global_rot(sk, foot_i, foot_basis)


func _sole_of(sk: Skeleton3D, skeleton_xform: Transform3D, foot_i: int) -> float:
	var fm := sk.get_bone_global_pose(foot_i)
	var p := skeleton_xform * fm.origin
	var b := skeleton_xform * (fm.origin + fm.basis.y * foot_length)
	return min(p.y, b.y) - 0.23


func _aim(from: Vector3, to: Vector3, ref: Vector3) -> Basis:
	var y := (to - from)
	if y.length() < 1e-5:
		return Basis()
	y = y.normalized()
	var z := ref - y * ref.dot(y)
	if z.length() < 1e-4:
		z = Vector3.UP - y * y.y
	z = z.normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, z)


func _set_global(sk: Skeleton3D, bone: int, global_pose: Transform3D) -> void:
	var parent := sk.get_bone_parent(bone)
	if parent < 0:
		sk.set_bone_pose_position(bone, global_pose.origin)
		return
	var pg := sk.get_bone_global_pose(parent)
	sk.set_bone_pose_position(bone, pg.affine_inverse() * global_pose.origin)


func _set_global_rot(sk: Skeleton3D, bone: int, global_basis: Basis) -> void:
	var parent := sk.get_bone_parent(bone)
	if parent < 0:
		sk.set_bone_pose_rotation(bone, global_basis.get_rotation_quaternion())
		return
	var pg := sk.get_bone_global_pose(parent)
	var local := pg.basis.orthonormalized().inverse() * global_basis.orthonormalized()
	sk.set_bone_pose_rotation(bone, local.get_rotation_quaternion())
