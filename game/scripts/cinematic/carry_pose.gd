## A weapon actually held by a runner, posed by IK instead of by rotating arm bones by eye.
##
## The intro has no animation clips: it poses a skeleton procedurally (`ProceduralPose`) and rides the
## weapon on the hand's grip socket (`WeaponHolder`). Those two halves never met, so the arms were
## authored as angles while the weapon hung wherever the fist happened to point — which is why
## Killshot fell out of the bay with his arms out and nothing in his hands. This closes the loop: a
## state says where the *weapon* is (a frame in the runner's own space), and the arms are solved onto
## it, both hands, every frame.
##
## Skeleton space is the runner's +Z forward, +Y up; the weapon's own frame has its muzzle along +Z
## and its rail up +Y, which is what the exported weapon models use.
class_name CarryPose
extends RefCounted

## How far a wrist may sit outside its reach before the pose is refused rather than stretched.
const REACH_TOLERANCE := 1.02

var model: Node3D
var skeleton: Skeleton3D
var weapon: Node3D
var weapon_root: StringName = &""
## Print what the solve is doing, for the authoring loop (`tools/carry_study.gd`).
var debug := false
var two_handed := true
## Metres between a hand's grip socket and the marker it should be holding, from the last solve.
var grip_error := 0.0
var support_error := 0.0

var _bones: Dictionary = {}
var _rides: Transform3D = Transform3D.IDENTITY
var _grip_local: Transform3D = Transform3D.IDENTITY
var _support_local: Transform3D = Transform3D.IDENTITY
var _socket_rel: Dictionary = {}
var _length: Dictionary = {}
var _saved: Dictionary = {}
var _last_root := Transform3D.IDENTITY
var _last_support := Transform3D.IDENTITY


## Mount `weapon_scene` on the runner's right hand and prepare the solve. The weapon is seated the
## same way the engine seats it (`weapon.transform` puts its own Grip marker in the socket), so the
## intro and gameplay show the same hold.
## Take over a weapon somebody else already mounted on the runner's hand (the combat kit does this
## for the runner the player controls). The arms are still solved here; the weapon is not re-parented.
static func adopt(runner_model: Node3D, weapon: Node3D) -> CarryPose:
	var out := CarryPose.new()
	if out._prepare(runner_model) and weapon != null and is_instance_valid(weapon):
		out._read_weapon(weapon)
	return out


static func attach(runner_model: Node3D, weapon_scene: PackedScene) -> CarryPose:
	var out := CarryPose.new()
	if not out._prepare(runner_model):
		return out
	if weapon_scene == null:
		return out
	out.weapon = weapon_scene.instantiate() as Node3D
	if out.weapon == null:
		return out
	var grip := out.weapon.find_child("Grip", true, false) as Node3D
	if grip == null:
		out.weapon.queue_free()
		out.weapon = null
		return out
	var socket_node := out.skeleton.find_child("RightHand_Grip", true, false) as Node3D
	if socket_node == null:
		var bone := out.skeleton.find_bone("RightHand")
		if bone >= 0:
			var attachment := BoneAttachment3D.new()
			attachment.name = "WeaponSocket"
			attachment.bone_name = &"RightHand"
			out.skeleton.add_child(attachment)
			socket_node = attachment
	if socket_node == null:
		out.weapon.queue_free()
		out.weapon = null
		return out
	socket_node.add_child(out.weapon)
	out.weapon.transform = grip.transform.affine_inverse()
	out._read_weapon(out.weapon)
	return out


func _prepare(runner_model: Node3D) -> bool:
	var out := self
	if runner_model == null:
		return false
	model = runner_model
	skeleton = runner_model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return false
	for bone in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
			"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
			"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]:
		var idx := skeleton.find_bone(bone)
		if idx >= 0:
			_bones[bone] = idx
	if not _bones.has("RightHand") or not _bones.has("LeftHand"):
		return false
	for side in ["Right", "Left"]:
		var socket := skeleton.find_child("%sHand_Grip" % side, true, false) as Node3D
		if socket != null:
			_socket_rel[side] = socket.transform
	if _socket_rel.has("Right"):
		_rides = _socket_rel["Right"]
	_measure_lengths()
	return true


## Read the markers off a weapon that is already in the hand.
func _read_weapon(weapon_node: Node3D) -> void:
	weapon = weapon_node
	var grip := weapon.find_child("Grip", true, false) as Node3D
	if grip == null:
		weapon = null
		return
	_grip_local = grip.transform
	## The optic's reticle is a lit aiming mark, so it belongs to the sight picture and not to a carry:
	## the intro shows the runner from outside, where a lit cross floating on the glass reads as a bug.
	var reticle := weapon.find_child("Optic_Reticle", true, false) as Node3D
	if reticle:
		reticle.visible = false
	var support := weapon.find_child("Grip_Support", true, false) as Node3D
	_support_local = support.transform if support else Transform3D.IDENTITY
	weapon_root = StringName(weapon.name)


func ready() -> bool:
	return skeleton != null and weapon != null and _bones.has("RightUpperArm")


func _measure_lengths() -> void:
	var rest_upper := skeleton.get_bone_global_rest(_bones["RightUpperArm"])
	var rest_lower := skeleton.get_bone_global_rest(_bones["RightLowerArm"])
	var rest_hand := skeleton.get_bone_global_rest(_bones["RightHand"])
	_length["upper"] = (rest_lower.origin - rest_upper.origin).length()
	_length["lower"] = (rest_hand.origin - rest_lower.origin).length()


## Hold the weapon with its root frame at `frame` (runner/model space) and both hands on it.
## `weight` fades the solve in from whatever the procedural pose left the arms doing.
func hold(frame: Transform3D, weight := 1.0) -> void:
	if not ready() or weight <= 0.0:
		return
	# bone global poses are only refreshed on the skeleton's own deferred update, so a solve that
	# reads them (and every aim below reads its parent's) has to force them first
	skeleton.force_update_all_bone_transforms()
	# `frame` is in the runner's own space — +Z forward, +Y up, +X his left, the space the clips are
	# posed in — which is exactly the space bone poses live in, so no transform is involved here.
	var socket_target := frame * _grip_local
	var hand_right := socket_target * (_rides.affine_inverse() as Transform3D)
	grip_error = 0.0
	if _socket_rel.has("Right"):
		var hand_pose := skeleton.get_bone_global_pose(_bones["RightHand"])
		var socket_now: Transform3D = hand_pose * (_socket_rel["Right"] as Transform3D)
		grip_error = (socket_now.origin - socket_target.origin).length()
	_last_root = socket_target
	_solve_arm("Right", hand_right, Vector3(0.7, -0.4, -0.6), weight)
	if not two_handed or not _socket_rel.has("Left") or _support_local == Transform3D.IDENTITY:
		support_error = 0.0
		return
	var support_target := frame * _support_local
	var hand_left := support_target * ((_socket_rel["Left"] as Transform3D).affine_inverse())
	support_error = 0.0
	if _socket_rel.has("Left"):
		var left_pose := skeleton.get_bone_global_pose(_bones["LeftHand"])
		var left_now: Transform3D = left_pose * (_socket_rel["Left"] as Transform3D)
		support_error = (left_now.origin - support_target.origin).length()
	_last_support = support_target
	_solve_arm("Left", hand_left, Vector3(-0.9, -0.3, -0.4), weight)


## Arms with nothing in them: hands open at the runner's sides, solved rather than posed. The intro's
## runners without a weapon in hand (the netrunner) stand like this instead of keeping whatever the
## pose table guessed.
func hang(drop := 0.0, weight := 1.0) -> void:
	if skeleton == null or not _bones.has("Hips"):
		return
	var hips := skeleton.get_bone_global_pose(_bones["Hips"]).origin
	for side in ["Right", "Left"]:
		if not _bones.has(side + "Hand"):
			continue
		var sign_x := 1.0 if side == "Left" else -1.0
		var hand := skeleton.get_bone_global_pose(_bones[side + "Hand"])
		var target := Transform3D(hand.basis.orthonormalized(),
				hips + Vector3(sign_x * 0.31, -0.16 - drop, 0.01))
		_solve_arm(side, target, Vector3(sign_x * 0.4, -0.6, -0.7), weight, false)


## Two-bone IK onto `hand_world` (skeleton space). The bones' roll is kept from whatever pose is
## already on the skeleton and only their aim is changed, so armour plates do not spin; the hand takes
## the target's basis exactly, because that is what seats the grip.
func _solve_arm(side: String, hand_world: Transform3D, pole: Vector3, weight: float,
		orient_hand := true) -> void:
	var ui: int = _bones.get(side + "UpperArm", -1)
	var li: int = _bones.get(side + "LowerArm", -1)
	var hi: int = _bones.get(side + "Hand", -1)
	if ui < 0 or li < 0 or hi < 0:
		return
	var l1: float = _length.get("upper", 0.28)
	var l2: float = _length.get("lower", 0.22)
	var shoulder := skeleton.get_bone_global_pose(ui).origin
	var wrist := hand_world.origin
	var to_wrist := wrist - shoulder
	var dist := to_wrist.length()
	if debug:
		print("  solve ", side, " shoulder=", shoulder, " wrist=", wrist, " dist=", dist, " reach=", l1 + l2)
	if dist < 0.02:
		return
	if dist > (l1 + l2) * REACH_TOLERANCE:
		return
	dist = clampf(dist, 0.05, (l1 + l2) * 0.995)
	var dir := to_wrist.normalized()
	var cos_hip := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_hip := sqrt(maxf(1.0 - cos_hip * cos_hip, 0.0))
	var side_pole := pole - dir * pole.dot(dir)
	if side_pole.length() < 0.01:
		side_pole = Vector3.UP - dir * dir.y
	side_pole = side_pole.normalized()
	var elbow := shoulder + (dir * cos_hip + side_pole * sin_hip) * l1
	var hand_at := shoulder + dir * dist
	_aim_bone(ui, side, elbow - shoulder, weight, false)
	skeleton.force_update_all_bone_transforms()
	if debug:
		print("    elbow want=", elbow, " got=", skeleton.get_bone_global_pose(li).origin)
	_aim_bone(li, side, hand_at - elbow, weight, false)
	skeleton.force_update_all_bone_transforms()
	if debug:
		print("    hand_at want=", hand_at, " got=", skeleton.get_bone_global_pose(hi).origin)
	if debug:
		print("    after ", side, " hand=", skeleton.get_bone_global_pose(hi).origin,
				" want=", hand_world.origin)
	if not orient_hand:
		return
	var hand_basis := hand_world.basis.orthonormalized()
	var current := skeleton.get_bone_global_pose(hi).basis.orthonormalized()
	var blended := current.slerp(hand_basis, clampf(weight, 0.0, 1.0)) if weight < 1.0 else hand_basis
	_set_global_rot(hi, blended)
	skeleton.force_update_all_bone_transforms()


## Swing a bone's existing basis so its length axis points along `direction`, keeping its roll.
func _aim_bone(idx: int, _side: String, direction: Vector3, weight: float, exact: bool) -> void:
	if direction.length() < 1e-5:
		return
	var basis := skeleton.get_bone_global_pose(idx).basis.orthonormalized()
	var swung := (Basis(Quaternion(basis.y.normalized(), direction.normalized())) * basis).orthonormalized()
	if exact or weight >= 1.0:
		_set_global_rot(idx, swung)
	else:
		_set_global_rot(idx, basis.slerp(swung, weight))


## Put a bone's world basis where the solve wants it.
##
## Godot composes a bone as `global = parent_global * pose * rest`, and writing that inverse exactly
## is easy to get subtly wrong (a rest roll of 19 degrees turns into a 12 degree error and the hands
## miss the weapon). So the pose is corrected towards the target instead: a world-space swing S on the
## left is `P⁻¹ · S · P · pose` in the bone's own frame, which is exact whatever the rest basis is,
## and three passes converge to a hundredth of a degree.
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


## The frame the weapon would have to sit at for its grip marker to land in `hand` — which is how a
## hold is read back off a clip: pose the skeleton on the clip's frame, take the hand's global
## transform, and ask what weapon placement that implies.
func frame_from_hand(hand: Transform3D) -> Transform3D:
	return hand * (_rides as Transform3D) * _grip_local.affine_inverse()


## Where the weapon's own sights point in the runner's frame, for the intro's checks.
func sight_axis() -> Vector3:
	if weapon == null:
		return Vector3.ZERO
	var sights := WeaponSights.find(weapon)
	if not sights.valid():
		return Vector3.ZERO
	return sights.axis().normalized()


## Re-measure the hand errors from the posed skeleton (call after the solve has settled).
func measure() -> void:
	grip_error = 0.0
	support_error = 0.0
	if not ready():
		return
	if _socket_rel.has("Right"):
		var socket_now: Transform3D = skeleton.get_bone_global_pose(_bones["RightHand"]) \
				* (_socket_rel["Right"] as Transform3D)
		grip_error = socket_now.origin.distance_to(_last_root.origin)
	if two_handed and _socket_rel.has("Left"):
		var left_now: Transform3D = skeleton.get_bone_global_pose(_bones["LeftHand"]) \
				* (_socket_rel["Left"] as Transform3D)
		support_error = left_now.origin.distance_to(_last_support.origin)


func release() -> void:
	if weapon and is_instance_valid(weapon):
		weapon.queue_free()
	weapon = null
