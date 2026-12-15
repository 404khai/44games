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


## The air-brake flare: everything opens at once — arms wide, legs spread, chest driven up into
## the airflow so the suit stops like a parachute halfway out.
static func flare_brake() -> Array:
	return [
		["Hips", X, -6.0],
		["Spine", X, -20.0], ["Chest", X, -10.0], ["Neck", X, -12.0], ["Head", X, 4.0],
		["LeftShoulder", Z, -14.0], ["RightShoulder", Z, 14.0],
		["LeftUpperArm", Z, -16.0, X, -10.0], ["RightUpperArm", Z, 16.0, X, -10.0],
		["LeftLowerArm", Y, -24.0], ["RightLowerArm", Y, 24.0],
		["LeftUpperLeg", Z, 22.0, X, -16.0], ["RightUpperLeg", Z, -22.0, X, -16.0],
		["LeftLowerLeg", X, 48.0], ["RightLowerLeg", X, 44.0],
		["LeftFoot", X, 20.0], ["RightFoot", X, 18.0],
	]


## A hard landing: down on one knee, one hand driven into the ground, head coming up.
static func kneel() -> Array:
	return [
		["Hips", X, 8.0],
		["Spine", X, 28.0], ["Chest", X, 12.0], ["Neck", X, -26.0], ["Head", X, -14.0],
		["LeftUpperArm", Z, -34.0, X, 64.0], ["RightUpperArm", Z, 44.0, X, 22.0],
		["LeftLowerArm", Y, -26.0], ["RightLowerArm", Y, 52.0],
		["LeftUpperLeg", Z, 10.0, X, -84.0], ["RightUpperLeg", Z, -14.0, X, 26.0],
		["LeftLowerLeg", X, 98.0], ["RightLowerLeg", X, 74.0],
		["LeftFoot", X, 14.0], ["RightFoot", X, 2.0],
		["LeftToes", X, -12.0], ["RightToes", X, -10.0],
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
