## Pose table for the intro sequence, authored in the runner's own space.
##
## The exported runner models face +Z (Blender -Y forward becomes +Z in Godot), the character's
## left is +X, and the rig's rest pose is a T-pose, so the arm entries lift the arms down from
## horizontal. Every number here is a world-axis rotation in degrees (see ProceduralPose), which
## keeps the same table valid across rigs with different bone rolls.
class_name RunnerPoses
extends RefCounted

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK


## Neutral standing stance: arms hanging with a little clearance, knees unlocked.
static func idle() -> Array:
	return _stance(0.0, 0.0, 12.0, 14.0)


## Weight forward on the front foot at the open bay door, shoulders hunched into the slipstream.
## The arms are held straight and close to the flanks: an elbow bend here reads as a raised
## forearm, because every entry is composed in the rest frame, not in the rotated arm's frame.
static func braced() -> Array:
	return _stance(7.0, 8.0, 30.0, 0.0) + [
		["Spine", X, 5.0], ["Chest", X, 4.0], ["Neck", X, -8.0], ["Head", X, -6.0],
		["LeftUpperArm", Z, 8.0, X, 18.0],
		["RightUpperArm", Z, -6.0, X, 22.0],
		["LeftHand", X, -8.0], ["RightHand", X, -8.0],
	]


## Freefall: back arched, arms swept out and back, knees trailing.
static func fall_spread() -> Array:
	return [
		["Hips", X, 12.0],
		["Spine", X, -4.0], ["Chest", X, -6.0], ["Neck", X, -14.0], ["Head", X, -10.0],
		["LeftShoulder", Z, -6.0], ["RightShoulder", Z, 6.0],
		["LeftUpperArm", Z, -34.0, X, -28.0], ["RightUpperArm", Z, 34.0, X, -28.0],
		["LeftLowerArm", Y, -58.0], ["RightLowerArm", Y, 58.0],
		["LeftHand", Y, -10.0], ["RightHand", Y, 10.0],
		["LeftUpperLeg", Z, 9.0, X, 16.0], ["RightUpperLeg", Z, -9.0, X, 10.0],
		["LeftLowerLeg", X, 34.0], ["RightLowerLeg", X, 22.0],
		["LeftFoot", X, 26.0], ["RightFoot", X, 20.0],
	]


## Air-brake before landing: knees up, torso curled over them, arms out for balance.
static func tuck() -> Array:
	return [
		["Hips", X, -6.0],
		["Spine", X, 16.0], ["Chest", X, 12.0], ["Neck", X, -16.0], ["Head", X, -12.0],
		["LeftUpperArm", Z, -62.0, X, -34.0], ["RightUpperArm", Z, 62.0, X, -34.0],
		["LeftLowerArm", Y, -46.0], ["RightLowerArm", Y, 46.0],
		["LeftUpperLeg", Z, 7.0, X, -78.0], ["RightUpperLeg", Z, -7.0, X, -74.0],
		["LeftLowerLeg", X, 92.0], ["RightLowerLeg", X, 88.0],
		["LeftFoot", X, 18.0], ["RightFoot", X, 16.0],
	]


## First contact, as a rotation table: the torso pitched over absorbing knees, head up, both arms
## tucked in around the carry rather than thrown out for balance.
##
## The touchdown the sequence actually plays is solved by `LandingStance` — pelvis drop, planted
## ankles, and the hands measured onto the weapon — because a table of angles cannot plant a boot or
## prove that a hand reached its grip. This remains the readable authoring pose the reach tools
## (`tools/carry_study.gd`, `tools/carry_sheet.gd`) probe the land carry frame against, and it is
## authored to match the solved stance so those measurements mean something.
static func land_absorb() -> Array:
	return [
		["Hips", X, 10.0],
		["Spine", X, 22.0], ["Chest", X, 9.0], ["Neck", X, -19.0], ["Head", X, -12.0],
		["LeftShoulder", Z, -6.0], ["RightShoulder", Z, 6.0],
		["LeftUpperArm", Z, -58.0, X, 30.0], ["RightUpperArm", Z, 58.0, X, 26.0],
		["LeftLowerArm", Y, -74.0], ["RightLowerArm", Y, 74.0],
		["LeftUpperLeg", Z, 12.0, X, -40.0], ["RightUpperLeg", Z, -14.0, X, -30.0],
		["LeftLowerLeg", X, 62.0], ["RightLowerLeg", X, 50.0],
		["LeftFoot", X, -10.0], ["RightFoot", X, -6.0],
	]


## Push-off out of the bay: trailing leg extended, front leg driving, arms swinging.
static func leap() -> Array:
	return [
		["Hips", X, -4.0],
		["Spine", X, 12.0], ["Chest", X, 6.0], ["Neck", X, -16.0], ["Head", X, -10.0],
		["LeftUpperArm", Z, -54.0, X, 46.0], ["RightUpperArm", Z, 58.0, X, -40.0],
		["LeftLowerArm", Y, -60.0], ["RightLowerArm", Y, 40.0],
		["LeftUpperLeg", Z, 6.0, X, -46.0], ["RightUpperLeg", Z, -6.0, X, 22.0],
		["LeftLowerLeg", X, 62.0], ["RightLowerLeg", X, 14.0],
		["LeftFoot", X, 30.0], ["RightFoot", X, 38.0],
	]


## Head-down freefall. The body is authored upright — the sequence turns the whole model over — so
## this table is the dive pose in the runner's own frame: back arched, arms swept back along the
## flanks, legs together and trailing, head up to look down the fall line. `buffet` is the
## airspeed rumble in degrees, and `phase` drives it.
static func dive(phase := 0.0, buffet := 0.0) -> Array:
	var snap := sin(phase * 7.4) * buffet
	var roll := sin(phase * 5.1 + 1.3) * buffet * 0.6
	return [
		["Hips", X, 9.0],
		["Spine", X, -13.0], ["Chest", X, -9.0], ["Neck", X, -19.0], ["Head", X, 9.0],
		["LeftShoulder", Z, -9.0], ["RightShoulder", Z, 9.0],
		["LeftUpperArm", Z, -56.0 + roll, X, -44.0 + snap],
		["RightUpperArm", Z, 56.0 - roll, X, -44.0 - snap],
		["LeftLowerArm", Y, -36.0 - snap * 1.4], ["RightLowerArm", Y, 36.0 + snap * 1.4],
		["LeftHand", Y, -12.0], ["RightHand", Y, 12.0],
		["LeftUpperLeg", Z, 5.0 + roll * 0.5, X, -7.0], ["RightUpperLeg", Z, -5.0 + roll * 0.5, X, -5.0],
		["LeftLowerLeg", X, 15.0 + snap * 0.5], ["RightLowerLeg", X, 11.0 - snap * 0.5],
		["LeftFoot", X, 28.0], ["RightFoot", X, 26.0],
		["LeftToes", X, -6.0], ["RightToes", X, -6.0],
	]


## The air-brake flare: the suit opens into the airflow — knees up and apart, chest driven up, the
## shoulders opened out. The brake reads from the legs and the chest, not from the arms: the hands keep
## the weapon (the carry solve owns them), and the little the arms do is open the elbows away from the
## ribcage rather than throw the hands wide, which is what reads as a fall with no one in it.
static func flare_brake() -> Array:
	return [
		["Hips", X, -4.0],
		["Spine", X, -14.0], ["Chest", X, -8.0], ["Neck", X, -6.0], ["Head", X, 2.0],
		["LeftShoulder", Z, -8.0], ["RightShoulder", Z, 8.0],
		["LeftUpperArm", Z, -34.0, X, -16.0], ["RightUpperArm", Z, 34.0, X, -16.0],
		["LeftLowerArm", Y, -62.0], ["RightLowerArm", Y, 62.0],
		["LeftHand", Y, -8.0], ["RightHand", Y, 8.0],
		["LeftUpperLeg", Z, 20.0, X, -24.0], ["RightUpperLeg", Z, -20.0, X, -24.0],
		["LeftLowerLeg", X, 56.0], ["RightLowerLeg", X, 52.0],
		["LeftFoot", X, 18.0], ["RightFoot", X, 16.0],
	]


## A hard landing, as the rotation table above it: torso folded over the knees, head up, the carry
## held in. `LandingStance` solves the version the sequence plays.
static func kneel() -> Array:
	return [
		["Hips", X, 14.0],
		["Spine", X, 28.0], ["Chest", X, 12.0], ["Neck", X, -24.0], ["Head", X, -15.0],
		["LeftShoulder", Z, -7.0], ["RightShoulder", Z, 7.0],
		["LeftUpperArm", Z, -62.0, X, 40.0], ["RightUpperArm", Z, 62.0, X, 34.0],
		["LeftLowerArm", Y, -80.0], ["RightLowerArm", Y, 80.0],
		["LeftUpperLeg", Z, 12.0, X, -56.0], ["RightUpperLeg", Z, -16.0, X, -44.0],
		["LeftLowerLeg", X, 86.0], ["RightLowerLeg", X, 74.0],
		["LeftFoot", X, -14.0], ["RightFoot", X, -10.0],
	]


## The ready stance the landing recovers into: standing, knees unlocked, the carry where the idle
## holds it. The legs, the pelvis height and the weapon are `LandingStance`'s at absorb 0; this is
## the torso half of it, and the frame the mission's own locomotion continues from.
static func ready() -> Array:
	return [
		["Hips", X, 1.0],
		["Spine", X, 4.0], ["Chest", X, 2.0], ["Neck", X, -4.0], ["Head", X, -2.0],
		["LeftShoulder", Z, -3.0], ["RightShoulder", Z, 3.0],
	]


## The run-out after touchdown: still bent, rising, arms opening.
static func stand_up() -> Array:
	return ready()


## Where the weapon sits in the runner's hands, per intro state: the weapon root's position (its pistol
## grip), the muzzle's yaw across the body in degrees (+ toward his left) and its pitch (+ up).
##
## A state says where the *weapon* is, not what the arms do — `CarryPose` solves both hands onto it, so
## the rifle cannot drift off the grip when a pose changes, and nobody ever plays an empty A-pose.
## Values are the reachable ones `tools/carry_study.gd` reports (both hands within 0.2 mm of their
## markers, firing elbow 78-85°, support elbow 35-45°).
const CARRY := {
	&"bay": [Vector3(-0.04, 1.28, 0.26), 63.0, -14.0],
	&"edge": [Vector3(-0.04, 1.28, 0.26), 63.0, -14.0],
	&"leap": [Vector3(0.0, 1.26, 0.20), 62.0, -6.0],
	&"dive": [Vector3(0.0, 1.22, 0.16), 70.0, 6.0],
	&"flare": [Vector3(0.0, 1.22, 0.16), 70.0, 6.0],
	&"land": [Vector3(0.0, 1.24, 0.24), 65.0, -12.0],
	&"squad": [Vector3(-0.04, 1.28, 0.26), 63.0, -14.0],
}
## The sword hangs in the sword hand with the blade down, so a dead ship mate is not fencing in a
## doorway either.
const CARRY_BLADE := [Vector3(-0.34, 1.02, 0.02), 8.0, -72.0]


static func carry_frame(state: StringName) -> Transform3D:
	var e: Array = CARRY.get(state, CARRY[&"bay"])
	return frame_at(e[0], e[1], e[2])


static func blade_frame() -> Transform3D:
	return frame_at(CARRY_BLADE[0], CARRY_BLADE[1], CARRY_BLADE[2])


## A weapon-root frame for a muzzle yaw (degrees toward the runner's left) and pitch (degrees up).
## The weapon models carry their muzzle along their own +Z and their rail along +Y, so the frame is
## built on those two axes directly: `Basis.looking_at` would be a camera basis (-Z forward) and would
## point the rifle back over the runner's shoulder.
static func frame_at(origin: Vector3, yaw_degrees: float, pitch_degrees: float) -> Transform3D:
	var y := deg_to_rad(yaw_degrees)
	var p := deg_to_rad(pitch_degrees)
	var z := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)).normalized()
	var up := (Y - z * z.y).normalized()
	return Transform3D(Basis(up.cross(z), up, z), origin)


static func _stance(spine_lean: float, hip_shift: float, knee: float, elbow: float) -> Array:
	return [
		["Hips", X, hip_shift * 0.4],
		["Spine", X, spine_lean], ["Chest", X, spine_lean * 0.4],
		["Neck", X, -spine_lean * 0.8], ["Head", X, -spine_lean * 0.4],
		["LeftShoulder", Z, -3.0], ["RightShoulder", Z, 3.0],
		["LeftUpperArm", Z, -70.0, X, 4.0], ["RightUpperArm", Z, 70.0, X, 4.0],
		["LeftLowerArm", Y, -elbow * 0.5], ["RightLowerArm", Y, elbow * 0.5],
		["LeftUpperLeg", Z, 4.0, X, -knee * 0.5], ["RightUpperLeg", Z, -4.0, X, -knee * 0.4],
		["LeftLowerLeg", X, knee], ["RightLowerLeg", X, knee * 0.85],
		["LeftFoot", X, -knee * 0.45], ["RightFoot", X, -knee * 0.4],
	]
