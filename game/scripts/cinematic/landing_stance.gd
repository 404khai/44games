## A controlled drop landing, solved on the rig instead of posed by eye.
##
## The intro's touchdown used to be a table of arm angles: both arms swung out and up, one knee
## driven high, and the legs bent with the pelvis left at standing height, so the boots went through
## the plate and the silhouette read as a stumble caught mid-fall. Nothing in it was a fact about the
## body, and nothing checked it.
##
## This solves the pose the way the stance work does, from the rig's own numbers:
##
##   * the pelvis **drops** by a distance that scales with the impact speed, and the legs are solved
##     from an ankle target, so both boots are planted on the floor and the knees absorb;
##   * the torso pitches forward over the knees while the neck and head pitch back so the sight line
##     stays on the ground the runner is running onto;
##   * the weapon is **seated against the chest** — its frame follows the chest down and in — and both
##     hands are solved onto it, with the seat searched for the nearest reachable placement rather
##     than assumed. A hard landing may put the off hand on the floor instead, and only when the arm
##     can actually reach it;
##   * the recovery blends from the absorb into the ready stance over `RECOVER_SECONDS`, and the ready
##     stance is the pose the runner's own idle stands in, so locomotion continues from it without a
##     pop.
##
## `absorb` is the one number the intro drives: 1 at the impact, 0 in the ready stance. Everything
## else follows from it and from `heavy`, the impact speed normalised over the speed band the fall
## can arrive at.
class_name LandingStance
extends RefCounted

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

## Pelvis drop at the deepest absorb, in metres, for a light landing and a burst-free one.
const DROP_LIGHT := 0.17
const DROP_HARD := 0.44
## The same for the ready stance: the pelvis height and foot spacing the runner's own idle stands at
## (measured off the exported clips: 20 mm below rest, boots 0.127 m either side).
const DROP_READY := 0.020
## Half the distance between the boots at the deepest absorb, and how far the lead toe reaches
## forward / the trail foot back.
const WIDTH_READY := 0.127
const WIDTH_ABSORB := 0.225
const LEAD_ABSORB := 0.19
const TRAIL_ABSORB := 0.14
## How long the absorb is held, and how long the rise out of it takes.
const ABSORB_SECONDS := 0.14
const RECOVER_SECONDS := 0.62
## A weapon seat that misses its markers by more than this is moved in and re-solved.
const SEAT_TOLERANCE := 0.003
## The off hand goes to the floor only if it can come within this of it.
const BRACE_TOLERANCE := 0.09

var pose: ProceduralPose
var carry: CarryPose
var skeleton: Skeleton3D
## 0 for a flared landing, 1 for a fall that never opened the air brake.
var heavy := 0.0
var clock := 0.0
## &"weapon" (both hands, gun tight to the chest) or &"ground" (off hand bracing the plate).
var brace: StringName = &"weapon"
## The absorb the last frame was solved at, so a capture can say which pose it is looking at.
var absorb := 1.0
## Diagnostics, all in metres, from the last solve.
var grip_error := 0.0
var support_error := 0.0
var seat_nudges := 0
var left_ankle_error := 0.0
var right_ankle_error := 0.0
var brace_miss := 0.0
var drop := 0.0
## The hold the runner's own idle clip stands in, read off that clip. The recovery ends on it, so the
## frame the sequence holds is the frame the mission's locomotion starts from.
var ready_frame := Transform3D.IDENTITY
var has_ready_frame := false
## The idle's own arm rotations, per bone: the recovery hands the arms over to them so the frame it
## ends on is the frame the locomotion starts from.
var ready_pose := {}


func _init(target_pose: ProceduralPose, target_carry: CarryPose) -> void:
	pose = target_pose
	carry = target_carry
	skeleton = target_pose.skeleton
	if carry != null and carry.weapon != null:
		carry.two_handed = carry.weapon.find_child("Grip_Support", true, false) != null


## Take the impact. `speed` is the fall's speed along its own line at contact (`FallSim.fall_speed()`),
## which is the only thing that decides how deep the runner goes: a flared fall arrives at a fraction
## of the speed of one that never opened. The band saturates at 60 m/s on purpose - a dive out of the
## bay arrives at 57, and past that the absorb has nowhere further to go before the boots leave the
## floor.
func begin(speed: float) -> void:
	heavy = clampf((speed - 12.0) / 48.0, 0.0, 1.0)
	clock = 0.0
	absorb = 1.0
	brace = &"weapon"


## Step the landing on its own clock and re-solve the pose. Returns the absorb it applied.
func step(delta: float) -> float:
	clock += delta
	if clock <= ABSORB_SECONDS:
		absorb = 1.0
	else:
		var t := clampf((clock - ABSORB_SECONDS) / RECOVER_SECONDS, 0.0, 1.0)
		absorb = 1.0 - smoothstep(0.0, 1.0, t)
	apply(absorb)
	return absorb


## Solve and write the whole pose at `a` (1 = deepest absorb, 0 = ready stance).
func apply(a: float) -> void:
	absorb = clampf(a, 0.0, 1.0)
	# The brace is chosen again every frame: a recovery has to put the off hand back on the weapon.
	brace = &"weapon"
	drop = lerpf(DROP_READY, lerpf(DROP_LIGHT, DROP_HARD, heavy), absorb)
	var lean := lerpf(4.0, lerpf(13.0, 22.0, heavy), absorb)
	var setback := lerpf(0.0, lerpf(0.03, 0.075, heavy), absorb)
	# The torso goes over the knees, the neck and head come back up: the runner looks at the ground
	# they are about to run onto, which is what reads as control rather than as a stumble.
	var entries := [
		["Hips", X, lerpf(1.0, lerpf(4.0, 9.0, heavy), absorb)],
		["Spine", X, lean],
		["Chest", X, lean * 0.4],
		["Neck", X, -lean * 0.8],
		["Head", X, -lean * 0.5],
		["LeftShoulder", Z, -3.0], ["RightShoulder", Z, 3.0],
	]
	pose.apply(entries, 1.0)
	pose.offset_hips(Vector3(0.0, -drop, -setback))
	_plant_feet(absorb)
	_seat_weapon(absorb)
	_solve_brace(absorb)
	_hand_arms_to_idle(absorb)


## Both boots on the floor, toes out, the lead foot forward of the trail one by the absorb depth.
func _plant_feet(a: float) -> void:
	var width := lerpf(WIDTH_READY, WIDTH_ABSORB, a)
	var lead := lerpf(0.0, LEAD_ABSORB * (0.6 + 0.4 * heavy), a)
	var trail := lerpf(0.0, -TRAIL_ABSORB * (0.6 + 0.4 * heavy), a)
	var lead_pitch := lerpf(0.0, -4.0, a)
	var trail_pitch := lerpf(0.0, 5.0, a)
	left_ankle_error = pose.solve_leg("Left", Vector3(width, pose.ankle_height(lead_pitch), lead),
			lead_pitch, lerpf(4.0, 12.0, a))
	right_ankle_error = pose.solve_leg("Right", Vector3(-width, pose.ankle_height(trail_pitch), trail),
			trail_pitch, lerpf(-4.0, -14.0, a))


## The weapon, pulled in against the chest instead of flung wide: its frame rides the chest's own
## travel, and the seat is searched inwards until both hands reach their markers.
func _seat_weapon(a: float) -> void:
	grip_error = 0.0
	support_error = 0.0
	seat_nudges = 0
	if carry == null or not carry.ready():
		if carry != null:
			carry.hang()
		return
	var chest := pose.bone_global("Chest")
	var chest_rest := skeleton.get_bone_global_rest(pose.index_of("Chest"))
	var base: Transform3D = RunnerPoses.carry_frame(&"squad")
	var origin := base.origin + (chest.origin - chest_rest.origin)
	# Tight to the body: pull it towards the chest by the absorb, never away from it.
	origin += Vector3(0.0, 0.0, -lerpf(0.0, 0.05, a))
	var yaw := lerpf(66.0, 70.0, a)
	var pitch := lerpf(-14.0, -26.0, a * heavy)
	carry.two_handed = brace == &"weapon"
	for attempt in 6:
		var frame := RunnerPoses.frame_at(origin, yaw, pitch)
		if has_ready_frame:
			# At the ready stance the weapon is exactly where the idle holds it; the absorb carries it
			# in against the chest from there.
			frame = Transform3D(frame.basis.slerp(ready_frame.basis.orthonormalized(),
					1.0 - absorb).orthonormalized(),
					frame.origin.lerp(ready_frame.origin, 1.0 - absorb))
		carry.hold(frame, 1.0)
		carry.measure()
		grip_error = carry.grip_error
		support_error = carry.support_error if carry.two_handed else 0.0
		if grip_error + support_error <= SEAT_TOLERANCE or not carry.two_handed:
			break
		# A hand that cannot reach is a gun that is too far out: bring it in, and stay solving.
		origin += (chest.origin - origin) * 0.16
		yaw = lerpf(yaw, 58.0, 0.2)
		seat_nudges += 1


## The last thing the recovery does is give the body back to the idle, so the frame it ends on is the
## frame the locomotion starts from: the hands finish where the idle holds them instead of a few
## centimetres off on the landing's own seat.
func _hand_arms_to_idle(a: float) -> void:
	if ready_pose.is_empty():
		return
	var weight := smoothstep(0.0, 0.55, 1.0 - a)
	if weight <= 0.0:
		return
	for bone: String in ready_pose:
		var index := skeleton.find_bone(bone)
		if index < 0:
			continue
		skeleton.set_bone_pose_rotation(index,
				skeleton.get_bone_pose_rotation(index).slerp(ready_pose[bone], weight))
	skeleton.force_update_all_bone_transforms()


## The off hand: on the floor beside the lead boot on a hard landing, when the arm can reach it,
## otherwise left where the weapon has it.
func _solve_brace(a: float) -> void:
	brace_miss = 0.0
	brace = &"weapon"
	if carry == null or not carry.ready():
		return
	if heavy < 0.5 or a < 0.7:
		return
	var hips := pose.bone_global("Hips").origin
	var shoulder := pose.bone_global("LeftUpperArm").origin
	var reach: float = pose.limb_length("Left", "upper") + pose.limb_length("Left", "lower")
	var wanted := Vector3(hips.x + 0.34, _floor_y() + 0.06, hips.z + 0.26)
	# The floor is only braced if the hand can come to it: the wrist target is the floor point when it
	# is inside the arm, and otherwise the nearest point on the arm's own sphere, so the hand reaches
	# *towards* the ground instead of hanging in the air pointing at it.
	var target := wanted
	if shoulder.distance_to(wanted) > reach * 0.98:
		target = shoulder + (wanted - shoulder).normalized() * reach * 0.98
	brace = &"ground"
	carry.two_handed = false
	brace_miss = pose.solve_hand("Left", target, Vector3(-0.6, -0.4, 0.4))
	brace_miss = target.distance_to(wanted)


## Where the boots are standing, in the skeleton's own space: the floor the pose is solved against.
func _floor_y() -> float:
	var foot := pose.bone_global("LeftFoot").origin
	return foot.y - pose.sole_depth()
