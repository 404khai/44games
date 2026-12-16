## The seams that matter, per runner: every transition between states where a player can see the rig
## change its mind.
##
## One list, read by the probe (`tools/probe_transitions.gd`), the smoke gate
## (`tests/transition_smoothness.gd`) and the capture tool, so "the ten worst transitions" means the
## same ten everywhere.
##
## A spec is:
##   label       how the seam reads in the table
##   kind        "state" (a state-machine travel), "blend" (a parameter ramped) or "condition"
##               (a `parameters/conditions/*` flag, for the runners whose tree answers those)
##   from / to   the two states (kind "state")
##   base        tree parameters that put the rig in `from`'s corner of the graph
##   param, from_value, to_value   (kind "blend")
##   condition, condition_value    (kind "condition")
##   lead        frames advanced inside `from` before the seam, i.e. *where in the stride* it fires
##   frames      frames the handover takes; omit to use the plan's fade
##   seam        the two clips and the times to compare for the static gap
class_name AnimSeams
extends RefCounted

const SPEED := &"parameters/locomotion/speed/blend_position"
const DIRS := [
	&"parameters/locomotion/walk/blend_position",
	&"parameters/locomotion/jog/blend_position",
	&"parameters/locomotion/run/blend_position",
	&"parameters/locomotion/sprint/blend_position",
]
const CROUCH := &"parameters/crouch/move/blend_position"
const AIR := &"parameters/air/blend_position"
const FREEFALL := &"parameters/freefall/blend_position"
const FWD := Vector2(0.0, 1.0)
const LEFT := Vector2(1.0, 0.0)
const BACK := Vector2(0.0, -1.0)


static func for_runner(runner: String) -> Array:
	match runner:
		"sentinel":
			return sentinel()
		"neuromancer":
			return neuromancer()
		"killshot":
			return killshot()
		"warden":
			return warden()
	return []


## The runners the brief names, in the order the table lists them.
static func runners() -> Array:
	return ["sentinel", "neuromancer", "killshot", "warden"]


static func _dirs(vec: Vector2) -> Dictionary:
	var out := {}
	for p: StringName in DIRS:
		out[p] = vec
	return out


static func _moving(speed: float, dir := FWD) -> Dictionary:
	var out := _dirs(dir)
	out[SPEED] = speed
	return out


static func sentinel() -> Array:
	var walk := _moving(0.27)
	var run := _moving(0.62)
	var sprint := _moving(1.0)
	return [
		_gait("idle to walk", SPEED, 0.0, 0.27, &"Sentinel_Idle", &"Sentinel_Walk_F", 0.0),
		_gait("walk to run", SPEED, 0.27, 0.62, &"Sentinel_Walk_F", &"Sentinel_Run_F", 0.0, walk),
		_gait("run to sprint", SPEED, 0.62, 1.0, &"Sentinel_Run_F", &"Sentinel_Sprint_F", 0.0, run),
		_blend("walk to strafe left", DIRS[0], FWD, LEFT, &"Sentinel_Walk_F", &"Sentinel_Walk_L", walk),
		_blend("strafe to backpedal", DIRS[0], LEFT, BACK, &"Sentinel_Walk_L", &"Sentinel_Walk_B", walk),
		_state("walk to air entry", "locomotion", "air_entry", walk, 0,
				&"Sentinel_Walk_F", &"Sentinel_Airborne"),
		_state("run to air entry", "locomotion", "air_entry", run, 5,
				&"Sentinel_Run_F", &"Sentinel_Airborne"),
		_state("sprint to air entry", "locomotion", "air_entry", sprint, 8,
				&"Sentinel_Sprint_F", &"Sentinel_Airborne"),
		_state("jump to air", "jump", "air", {}, 6, &"Sentinel_Jump_Start", &"Sentinel_Airborne"),
		_state("air to land soft", "air", "land_soft", {AIR: 0.0}, 20,
				&"Sentinel_Airborne", &"Sentinel_Land_Soft"),
		_state("air to land hard", "air", "land_hard", {AIR: 0.0}, 20,
				&"Sentinel_Airborne", &"Sentinel_Land_Hard"),
		_state("locomotion to crouch", "locomotion", "crouch", walk, 8,
				&"Sentinel_Walk_F", &"Sentinel_Crouch_Idle"),
		_state("crouch to locomotion", "crouch", "locomotion", {CROUCH: Vector2.ZERO}, 10,
				&"Sentinel_Crouch_Idle", &"Sentinel_Walk_F"),
		_state("crouch to slide", "crouch", "slide_entry", {CROUCH: FWD}, 6,
				&"Sentinel_Crouch_F", &"Sentinel_Sprint_Slide"),
		_state("locomotion to combat", "locomotion", "combat_move", walk, 8,
				&"Sentinel_Walk_F", &"Sentinel_Combat_Walk_F"),
		_state("combat to attack", "combat_move", "attack_l1", {}, 8,
				&"Sentinel_Combat_Idle", &"Sentinel_Attack_L1"),
		_state("attack to attack", "attack_l1", "attack_l2", {}, 14,
				&"Sentinel_Attack_L1", &"Sentinel_Attack_L2"),
		_state("locomotion to jump", "locomotion", "jump", run, 5,
				&"Sentinel_Run_F", &"Sentinel_Jump_Start"),
		_state("locomotion to hit", "locomotion", "stagger", walk, 8,
				&"Sentinel_Walk_F", &"Sentinel_Stagger"),
		_state("knockdown to get up", "knockdown", "get_up", {}, 40,
				&"Sentinel_Knockdown", &"Sentinel_Get_Up"),
		_state("freefall to air", "freefall", "air", {FREEFALL: 1.0}, 20,
				&"Sentinel_Freefall_Dive", &"Sentinel_Airborne"),
	]


static func neuromancer() -> Array:
	var walk := _moving(0.278)
	var run := _moving(0.625)
	var sprint := _moving(1.0)
	return [
		_gait("idle to walk", SPEED, 0.0, 0.278, &"Neuromancer_Idle", &"Neuromancer_Walk_F", 0.0),
		_gait("walk to run", SPEED, 0.278, 0.625, &"Neuromancer_Walk_F", &"Neuromancer_Run_F", 0.0, walk),
		_gait("run to sprint", SPEED, 0.625, 1.0, &"Neuromancer_Run_F", &"Neuromancer_Sprint_F", 0.0, run),
		_blend("walk to strafe left", DIRS[0], FWD, LEFT, &"Neuromancer_Walk_F", &"Neuromancer_Walk_L", walk),
		_blend("strafe to backpedal", DIRS[0], LEFT, BACK, &"Neuromancer_Walk_L", &"Neuromancer_Walk_B", walk),
		_state("walk to air entry", "locomotion", "air_entry", walk, 0,
				&"Neuromancer_Walk_F", &"Neuromancer_Airborne"),
		_state("run to air entry", "locomotion", "air_entry", run, 4,
				&"Neuromancer_Run_F", &"Neuromancer_Airborne"),
		_state("air to land soft", "air", "land_soft", {AIR: 0.0}, 20,
				&"Neuromancer_Airborne", &"Neuromancer_Land_Soft"),
		_state("air to land hard", "air", "land_hard", {AIR: 0.0}, 20,
				&"Neuromancer_Airborne", &"Neuromancer_Land_Hard"),
		_state("locomotion to crouch", "locomotion", "crouch", walk, 8,
				&"Neuromancer_Walk_F", &"Neuromancer_Crouch_Idle"),
		_state("crouch to locomotion", "crouch", "locomotion", {CROUCH: Vector2.ZERO}, 10,
				&"Neuromancer_Crouch_Idle", &"Neuromancer_Walk_F"),
		_state("crouch to slide", "crouch", "slide_entry", {CROUCH: FWD}, 6,
				&"Neuromancer_Crouch_F", &"Neuromancer_Sprint_Slide"),
		_state("locomotion to dagger", "locomotion", "dagger_move", walk, 8,
				&"Neuromancer_Walk_F", &"Neuromancer_Dagger_Walk_F"),
		_state("locomotion to tablet", "locomotion", "tablet", walk, 8,
				&"Neuromancer_Walk_F", &"Neuromancer_Tablet_Walk"),
		_state("dagger to slash", "dagger_move", "dagger_slash", {}, 6,
				&"Neuromancer_Dagger_Idle", &"Neuromancer_Dagger_Slash"),
		_state("hit to death front", "hit_front", "death_front", {}, 12,
				&"Neuromancer_Hit_Front", &"Neuromancer_Death_Front"),
		_state("stagger to death back", "stagger", "death_back", {}, 12,
				&"Neuromancer_Stagger", &"Neuromancer_Death_Back"),
		_state("knockdown to get up", "knockdown", "get_up", {}, 40,
				&"Neuromancer_Knockdown", &"Neuromancer_Get_Up"),
		_state("run to slide", "locomotion", "slide_entry", run, 4,
				&"Neuromancer_Run_F", &"Neuromancer_Sprint_Slide"),
	]


## Killshot's graph is a set of blend amounts, so his seams are a condition flipping and the layer
## ramping. They are the ones a player notices most: the sights coming up and the gun coming down.
static func killshot() -> Array:
	var out: Array = [
		_gait("idle to walk", &"parameters/blend/loco_rifle/blend_position", 0.0, 0.25,
				&"KS_Loco_Idle", &"KS_Loco_Walk", 0.0),
		_gait("walk to jog", &"parameters/blend/loco_rifle/blend_position", 0.25, 0.5,
				&"KS_Loco_Walk", &"KS_Loco_Jog", 0.0),
		_gait("jog to run", &"parameters/blend/loco_rifle/blend_position", 0.5, 0.75,
				&"KS_Loco_Jog", &"KS_Loco_Run", 0.0),
		_gait("run to sprint", &"parameters/blend/loco_rifle/blend_position", 0.75, 1.0,
				&"KS_Loco_Run", &"KS_Loco_Sprint", 0.0),
		_condition("lower to aim", "aiming", true, &"KS_Rifle_Idle_Low", &"KS_Rifle_Aim", 0.0),
		_condition("aim to lower", "aiming", false, &"KS_Rifle_Aim", &"KS_Rifle_Idle_Low", 0.0),
		_condition("stand to crouch", "crouching", true, &"KS_Loco_Idle", &"KS_Loco_Crouch_Idle", 0.0),
		_condition("crouch to stand", "crouching", false, &"KS_Loco_Crouch_Idle", &"KS_Loco_Idle", 0.0),
		_condition("ground to air", "airborne", true, &"KS_Loco_Idle", &"KS_Trav_Airborne", 0.0),
		_condition("air to ground", "airborne", false, &"KS_Trav_Airborne", &"KS_Loco_Idle", 0.0),
	]
	return out


## The WARDENs get the two seams their role is built on: the aim handover and the death.
static func warden() -> Array:
	var walk := _moving(0.5)
	return [
		_gait("idle to walk", SPEED, 0.0, 0.5, &"Scout_Idle", &"Scout_Walk_F", 0.0),
		_gait("walk to run", SPEED, 0.5, 1.0, &"Scout_Walk_F", &"Scout_Run_F", 0.0, walk),
		_state("locomotion to aim", "locomotion", "aim", walk, 8,
				&"Scout_Walk_F", &"Scout_Aim_Idle"),
		_state("aim to locomotion", "aim", "locomotion", {}, 14,
				&"Scout_Aim_Idle", &"Scout_Walk_F"),
		_state("aim to fire", "aim", "fire", {}, 10, &"Scout_Aim_Idle", &"Scout_Fire"),
		_state("fire to aim", "fire", "aim", {}, 10, &"Scout_Fire", &"Scout_Aim_Idle"),
		_state("hit to death", "hit_front", "death_collapse", {}, 12,
				&"Scout_Hit_Front", &"Scout_Death_Collapse"),
		_state("stagger to death", "stagger", "death_collapse", {}, 12,
				&"Scout_Stagger", &"Scout_Death_Collapse"),
	]


static func _gait(label: String, param: StringName, a: float, b: float, from_clip: StringName,
		to_clip: StringName, from_at: float, base := {}) -> Dictionary:
	return {
		"label": label, "kind": "blend", "param": param, "from_value": a, "to_value": b,
		"base": base, "lead": 12, "frames": 10, "seam": {
			"from_clip": from_clip, "to_clip": to_clip, "from_at": from_at, "to_at": 0.0,
		},
	}


static func _blend(label: String, param: StringName, a: Variant, b: Variant, from_clip: StringName,
		to_clip: StringName, base: Dictionary) -> Dictionary:
	return {
		"label": label, "kind": "blend", "param": param, "from_value": a, "to_value": b,
		"base": base, "lead": 12, "frames": 10, "seam": {
			"from_clip": from_clip, "to_clip": to_clip, "from_at": 0.0, "to_at": 0.0,
		},
	}


static func _state(label: String, from: StringName, to: StringName, base: Dictionary, lead: int,
		from_clip: StringName, to_clip: StringName) -> Dictionary:
	return {
		"label": label, "kind": "state", "from": from, "to": to, "base": base,
		"lead": lead, "seam": {
			"from_clip": from_clip, "to_clip": to_clip, "from_at": -1.0, "to_at": 0.0,
		},
	}


static func _condition(label: String, condition: StringName, value: bool, from_clip: StringName,
		to_clip: StringName, lead: int) -> Dictionary:
	return {
		"label": label, "kind": "condition", "condition": condition, "condition_value": value,
		"lead": lead, "frames": 10, "seam": {
			"from_clip": from_clip, "to_clip": to_clip, "from_at": 0.0, "to_at": 0.0,
		},
	}
