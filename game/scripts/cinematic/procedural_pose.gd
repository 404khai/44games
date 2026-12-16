## Skeleton-level posing for runners that have no animation clips yet.
##
## Poses are authored as world-space axis/angle pairs per bone: "rotate the left thigh 40 degrees
## about the world X axis", independent of each rig's bone roll. That maps straight onto
## SkeletonProfileHumanoid names, so one pose table drives both Killshot and Sentinel, and the
## same call sites keep working once real animation clips land (see IntroCinematic).
##
## Usage: pose.apply(ProceduralPose.FALL) then pose.tick(delta) for the cloth layer.
class_name ProceduralPose
extends RefCounted

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

## Runners export facing +Z in Godot (Blender -Y forward maps to +Z), left is +X.
## Arm rest pose is a T-pose: left arm along +X, right arm along -X.

const CAPE_SIDES := ["Cape_L", "Cape_R", "Cape_OuterL", "Cape_OuterR"]

var skeleton: Skeleton3D
## Global basis of each bone as imported (the visible T-pose); world-axis deltas are expressed
## against it so a "down" rotation really moves the arm down on every rig.
var _rest: Dictionary = {}
## The glTF importer stores a bone pose that turns its normalized bone rest into the file's
## orientation. Every pose we write is composed onto that, never in place of it.
var _base: Dictionary = {}
var _base_position: Dictionary = {}
var _length: Dictionary = {}
var _index: Dictionary = {}
var _cape_chains: Array = []
var _clock := 0.0

## Imported pose per skeleton, captured before anything poses it, so a second ProceduralPose on
## the same rig cannot mistake a posed skeleton for its rest.
static var _imported_pose: Dictionary = {}


func _init(target: Skeleton3D) -> void:
	skeleton = target
	var key := target.get_instance_id()
	if not _imported_pose.has(key):
		var captured: Array = []
		var captured_position: Array = []
		for i in target.get_bone_count():
			captured.append(target.get_bone_pose_rotation(i))
			captured_position.append(target.get_bone_pose_position(i))
		_imported_pose[key] = [target.get_instance_id(), captured, captured_position]
	var cached: Array = _imported_pose[key][1]
	var cached_position: Array = _imported_pose[key][2]
	for i in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(i)
		_index[bone_name] = i
		_base[bone_name] = cached[i]
		_base_position[bone_name] = cached_position[i]
		_rest[bone_name] = skeleton.get_bone_global_pose(i).basis.orthonormalized()
	_measure_limbs()
	for side in CAPE_SIDES:
		var chain: Array[String] = []
		for n in range(1, 5):
			var bone_name := "%s_%02d" % [side, n]
			if _index.has(bone_name):
				chain.append(bone_name)
		if not chain.is_empty():
			_cape_chains.append(chain)


func has_bone(bone_name: String) -> bool:
	return _index.has(bone_name)


func index_of(bone_name: String) -> int:
	return _index.get(bone_name, -1)


## Global pose of one bone on the posed skeleton, after forcing this frame's transforms.
func bone_global(bone_name: String) -> Transform3D:
	var idx := index_of(bone_name)
	if idx < 0:
		return Transform3D.IDENTITY
	skeleton.force_update_all_bone_transforms()
	return skeleton.get_bone_global_pose(idx)


## Rest length of a bone chain (upper + lower) measured off the rig, so a solve asks the body what
## it can reach instead of being told a number that belongs to a different character.
func limb_length(side: String, part: String) -> float:
	return float(_length.get("%s_%s" % [side, part], 0.0))


## How far the ankle sits above the sole in the rest pose: the boot this runner actually stands on.
func sole_depth() -> float:
	return float(_length.get("sole", 0.23))


## The ankle height that keeps the lowest sole corner on the floor for a foot pitched by `pitch`.
## The corners are the catalogue's own, scaled to this rig's boot depth.
func ankle_height(pitch: float) -> float:
	var depth := sole_depth()
	var p := deg_to_rad(pitch)
	var best := 0.0
	for corner: Vector2 in [Vector2(0.33, -1.0), Vector2(-0.33, -1.0), Vector2(-0.83, -1.0),
			Vector2(0.26, -0.87)]:
		var y := corner.x * depth
		var z := corner.y * depth
		best = maxf(best, -(y * sin(p) + z * cos(p)))
	return best


## Drop (or lift) the pelvis by a world-space `offset`, in the skeleton's own space. The legs are
## solved afterwards, so the feet stay where they were planted while the hips go down.
func offset_hips(offset: Vector3) -> void:
	var idx := index_of("Hips")
	if idx < 0:
		return
	var parent := skeleton.get_bone_parent(idx)
	var basis := Basis.IDENTITY
	if parent >= 0:
		basis = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	skeleton.set_bone_pose_position(idx, (_base_position["Hips"] as Vector3)
			+ basis.inverse() * offset)


## Two-bone IK onto an ankle target, keeping the knee outboard. Returns how far the ankle ended up
## from the target, so a pose can prove it planted rather than stretch.
func solve_leg(side: String, ankle: Vector3, pitch: float, yaw: float) -> float:
	var hi := index_of(side + "UpperLeg")
	var ki := index_of(side + "LowerLeg")
	var fi := index_of(side + "Foot")
	if hi < 0 or ki < 0 or fi < 0:
		return 1e3
	var l1 := limb_length(side, "thigh")
	var l2 := limb_length(side, "shin")
	var hip := skeleton.get_bone_global_pose(hi).origin
	var to_ankle := ankle - hip
	var dist := to_ankle.length()
	if dist < 0.05:
		return 1e3
	dist = clampf(dist, 0.05, (l1 + l2) * 0.995)
	var dir := to_ankle.normalized()
	# knee pole: forward and a little outboard, so the thigh clears the hip plate
	var sign_x := 1.0 if side == "Left" else -1.0
	var pole := (Vector3(0.0, 0.0, -1.0) + Vector3(sign_x * 0.35, 0.0, 0.0)).normalized()
	var cos_hip := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_hip := sqrt(maxf(1.0 - cos_hip * cos_hip, 0.0))
	var side_pole := (pole - dir * pole.dot(dir))
	if side_pole.length() < 0.01:
		side_pole = Vector3.FORWARD - dir * dir.z
	side_pole = side_pole.normalized()
	var knee := hip + (dir * cos_hip + side_pole * sin_hip) * l1
	var foot_at := hip + dir * dist
	_aim(hi, knee - hip)
	_aim(ki, foot_at - knee)
	skeleton.force_update_all_bone_transforms()
	var target_basis := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(pitch))
	_set_global_rot(fi, (target_basis * (_rest[side + "Foot"] as Basis)).orthonormalized())
	skeleton.force_update_all_bone_transforms()
	return skeleton.get_bone_global_pose(fi).origin.distance_to(ankle)


## Two-bone IK onto a wrist target with an explicit pole, for a hand doing something other than
## holding the weapon (bracing the floor). Returns the wrist's miss in metres.
func solve_hand(side: String, wrist: Vector3, pole: Vector3) -> float:
	var ui := index_of(side + "UpperArm")
	var li := index_of(side + "LowerArm")
	var hi := index_of(side + "Hand")
	if ui < 0 or li < 0 or hi < 0:
		return 1e3
	var l1 := limb_length(side, "upper")
	var l2 := limb_length(side, "lower")
	var shoulder := skeleton.get_bone_global_pose(ui).origin
	var to_wrist := wrist - shoulder
	var dist := to_wrist.length()
	if dist < 0.02:
		return 1e3
	dist = clampf(dist, 0.05, (l1 + l2) * 0.995)
	var dir := to_wrist.normalized()
	var cos_hip := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_hip := sqrt(maxf(1.0 - cos_hip * cos_hip, 0.0))
	var side_pole := (pole - dir * pole.dot(dir))
	if side_pole.length() < 0.01:
		side_pole = Vector3.DOWN - dir * dir.y
	side_pole = side_pole.normalized()
	var elbow := shoulder + (dir * cos_hip + side_pole * sin_hip) * l1
	var hand_at := shoulder + dir * dist
	_aim(ui, elbow - shoulder)
	_aim(li, hand_at - elbow)
	skeleton.force_update_all_bone_transforms()
	return skeleton.get_bone_global_pose(hi).origin.distance_to(wrist)


## Swing a bone so its length axis (its +Y) points along `direction`, keeping its roll.
func _aim(bone: int, direction: Vector3) -> void:
	if direction.length() < 1e-5:
		return
	var basis := skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var swung := (Basis(Quaternion(basis.y.normalized(), direction.normalized())) * basis)
	_set_global_rot(bone, swung)


## Write a bone's world basis, corrected through the parent so it lands exactly whatever the bone's
## rest roll is (the same three-pass correction the weapon solve uses).
func _set_global_rot(bone: int, global_basis: Basis) -> void:
	var want := global_basis.orthonormalized()
	for _pass in 3:
		var current := skeleton.get_bone_global_pose(bone).basis.orthonormalized()
		var delta := (want * current.inverse()).get_rotation_quaternion()
		if absf(delta.get_angle()) < 0.0005:
			break
		var parent := skeleton.get_bone_parent(bone)
		var parent_basis := Basis.IDENTITY
		if parent >= 0:
			parent_basis = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
		var local_delta := parent_basis.inverse() * Basis(delta) * parent_basis
		var pose := Basis(skeleton.get_bone_pose_rotation(bone))
		skeleton.set_bone_pose_rotation(bone, (local_delta * pose).get_rotation_quaternion())
		skeleton.force_update_all_bone_transforms()


@warning_ignore("return_value_discarded")
func _measure_limbs() -> void:
	for side in ["Left", "Right"]:
		var thigh: Vector3 = _rest_origin(side + "UpperLeg")
		var shin: Vector3 = _rest_origin(side + "LowerLeg")
		var foot: Vector3 = _rest_origin(side + "Foot")
		if index_of(side + "UpperLeg") >= 0 and index_of(side + "Foot") >= 0:
			_length["%s_thigh" % side] = (shin - thigh).length()
			_length["%s_shin" % side] = (foot - shin).length()
		var upper: Vector3 = _rest_origin(side + "UpperArm")
		var lower: Vector3 = _rest_origin(side + "LowerArm")
		var hand: Vector3 = _rest_origin(side + "Hand")
		if index_of(side + "UpperArm") >= 0 and index_of(side + "Hand") >= 0:
			_length["%s_upper" % side] = (lower - upper).length()
			_length["%s_lower" % side] = (hand - lower).length()
	if index_of("LeftFoot") >= 0:
		_length["sole"] = _rest_origin("LeftFoot").y


## A bone's origin in the rest pose, or the origin if the rig does not name that bone.
func _rest_origin(bone_name: String) -> Vector3:
	var idx := index_of(bone_name)
	if idx < 0:
		return Vector3.ZERO
	return skeleton.get_bone_global_rest(idx).origin


## Rotation about `axis` (world space at rest) by `degrees`, expressed in the bone's own space.
func bone_rotation(bone_name: String, axis: Vector3, degrees: float) -> Quaternion:
	var rest: Basis = _rest[bone_name]
	return Quaternion(rest.inverse() * Basis(axis.normalized(), deg_to_rad(degrees)) * rest)


## Apply a pose. Each entry is [bone_name, axis, degrees] or [bone_name, axis, degrees, weight,
## axis, degrees, ...] so one bone can take several rotations.
func apply(entries: Array, weight := 1.0) -> void:
	reset_positions()
	var target: Dictionary = {}
	for entry in entries:
		var bone_name: String = entry[0]
		if not _index.has(bone_name):
			continue
		var q: Quaternion = target.get(bone_name, Quaternion.IDENTITY)
		var i := 1
		while i + 1 < entry.size():
			q = q * bone_rotation(bone_name, entry[i], entry[i + 1])
			i += 2
		target[bone_name] = q
	for bone_name: String in target:
		var q: Quaternion = (_base[bone_name] as Quaternion) * (target[bone_name] as Quaternion)
		if weight < 1.0:
			q = (_base[bone_name] as Quaternion).slerp(q, weight)
		skeleton.set_bone_pose_rotation(_index[bone_name], q)


## Apply two poses blended by `t` (0 = a, 1 = b). Missing bones in one pose count as rest.
func apply_blend(a: Array, b: Array, t: float, weight := 1.0) -> void:
	reset_positions()
	var qa := _collect(a)
	var qb := _collect(b)
	var names := qa.keys()
	for bone_name in qb:
		if not names.has(bone_name):
			names.append(bone_name)
	for bone_name: String in names:
		var base: Quaternion = _base[bone_name]
		var from: Quaternion = base * (qa.get(bone_name, Quaternion.IDENTITY) as Quaternion)
		var to: Quaternion = base * (qb.get(bone_name, Quaternion.IDENTITY) as Quaternion)
		var q: Quaternion = from.slerp(to, clampf(t, 0.0, 1.0))
		if weight < 1.0:
			q = base.slerp(q, weight)
		skeleton.set_bone_pose_rotation(_index[bone_name], q)


## Put every bone back where the importer left it, rotations and pelvis translation alike.
func reset_positions() -> void:
	for bone_name: String in _base_position:
		skeleton.set_bone_pose_position(_index[bone_name], _base_position[bone_name])


## Restores every bone in `entries` (or the whole skeleton) to its rest rotation.
func clear(entries: Array = []) -> void:
	if entries.is_empty():
		for i in skeleton.get_bone_count():
			skeleton.set_bone_pose_rotation(i, _base[skeleton.get_bone_name(i)])
		return
	for entry in entries:
		var bone_name: String = entry[0]
		if _index.has(bone_name):
			skeleton.set_bone_pose_rotation(_index[bone_name], _base[bone_name])


## Cloth layer: a travelling wave up each cape chain. `flow` is the air speed in m/s, `flutter`
## adds the low-frequency snap that wind over an open door gives it.
func tick(delta: float, flow: float, flutter := 0.0, sway := 0.0) -> void:
	_clock += delta
	if _cape_chains.is_empty():
		return
	var lift: float = clampf(flow / 55.0, 0.0, 1.0)
	for chain: Array in _cape_chains:
		var side: float = 1.0 if String(chain[0]).contains("_L") or String(chain[0]).ends_with("L") else -1.0
		for k in chain.size():
			var bone_name: String = chain[k]
			var phase := _clock * (2.6 + lift * 7.0) - float(k) * 0.85
			var amp := (2.2 + lift * 17.0) * (1.0 + 0.35 * float(k))
			var flap := sin(phase) * amp + sin(phase * 2.31 + 0.7) * amp * 0.28
			var drift := sin(_clock * 1.37 + float(k) * 0.6) * (sway + lift * 6.0)
			var q := bone_rotation(bone_name, X, -lift * 26.0 - flap * 0.55)
			q = q * bone_rotation(bone_name, Z, (drift + flutter * sin(phase * 0.5)) * side)
			var bone_base: Quaternion = _base[bone_name]
			skeleton.set_bone_pose_rotation(_index[bone_name],
					bone_base.slerp(bone_base * q, 1.0 / (1.0 + float(k) * 0.15)))


func _collect(entries: Array) -> Dictionary:
	var out: Dictionary = {}
	for entry in entries:
		var bone_name: String = entry[0]
		if not _index.has(bone_name):
			continue
		var q: Quaternion = out.get(bone_name, Quaternion.IDENTITY)
		var i := 1
		while i + 1 < entry.size():
			q = q * bone_rotation(bone_name, entry[i], entry[i + 1])
			i += 2
		out[bone_name] = q
	return out
