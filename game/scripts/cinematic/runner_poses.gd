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
static func braced() -> Array:
	return _stance(6.0, 8.0, 26.0, 40.0) + [
		["Spine", X, 5.0], ["Chest", X, 4.0], ["Neck", X, -7.0], ["Head", X, -6.0],
		["LeftUpperArm", Z, 6.0, X, 12.0],
		["RightUpperArm", Z, -4.0, X, 16.0],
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


## First contact: deep knee bend absorbing the landing, one hand down to the island floor.
static func land_absorb() -> Array:
	return [
		["Hips", X, 4.0],
		["Spine", X, 22.0], ["Chest", X, 10.0], ["Neck", X, -22.0], ["Head", X, -14.0],
		["LeftUpperArm", Z, -40.0, X, 42.0], ["RightUpperArm", Z, 44.0, X, -30.0],
		["LeftLowerArm", Y, -72.0], ["RightLowerArm", Y, 34.0],
		["LeftUpperLeg", Z, 14.0, X, -52.0], ["RightUpperLeg", Z, -22.0, X, -34.0],
		["LeftLowerLeg", X, 74.0], ["RightLowerLeg", X, 62.0],
		["LeftFoot", X, 6.0], ["RightFoot", X, 4.0],
		["LeftToes", X, -10.0], ["RightToes", X, -8.0],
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


## The run-out after touchdown: still bent, rising, arms opening.
static func stand_up() -> Array:
	return _stance(4.0, 3.0, 30.0, 46.0)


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
