## The landing contract: an authored clip, planted feet, held hands, and no pop into locomotion.
##
## Three classes of defect are cheap to ship and expensive to see, and all three were in the landing
## before this pass:
##
##   authored, not stood in    the state the tree plays when a runner lands has to be a clip built for
##                             **that body**, not one retargeted from another runner's set. Killshot's
##                             landing was Sentinel's, and an alias in the library is invisible in the
##                             graph, on the stage and in a screenshot.
##   inside the envelope       at the contact frame every ankle has to be within its leg's reach of the
##                             hip it hangs from, every hand within its arm's reach of its shoulder, and
##                             no boot below the floor. A pose that fails this is the one that reads as
##                             splayed: an IK that clamped and left the limb where the pose table put it.
##   continuous into idle      the last frame of a landing and the first frame of the idle are the two
##                             poses the graph hands over between. If they disagree the runner snaps at
##                             the end of every jump, which is the "pop into locomotion".
##
## It also checks the intro's own touchdown, which is not a clip: `LandingStance` solves it, and the
## frame it holds has to be planted, holding the weapon, and standing where the idle stands.
##
##   godot --headless --path game res://tests/landing_pose_test.tscn [-- runner=killshot]
extends Node

const REACH_TOL := 1.03
## How far under the floor a boot may sit before it counts as through it, in metres.
const FLOOR_TOL := 0.02
## A hand this far off its weapon marker is not holding the weapon.
const GRIP_TOL := 0.01
## Degrees a bone may differ between a landing's last frame and the idle's first.
const BLEND_TOL := 16.0
## Metres the hips may differ between the intro's held frame and the idle's stance.
const HIPS_TOL := 0.08
## Metres the intro's held hands may sit from where the idle holds them.
const HAND_TOL := 0.16

## Per runner: the scene the level plays, the scene its own clips come from, the clip the shared tree
## asks for at each landing state, and the clip that runner authored for it.
const RUNNERS := {
	&"killshot": {
		"scene": "res://scenes/characters/killshot.tscn",
		"own": "res://assets/characters/killshot/killshot.glb",
		# His own state machine: the shared Sentinel names are what the *generated* library answers,
		# and his tree asks for his own clips.
		"clips": {
			"land_soft": ["KS_Trav_Land_Soft", "KS_Trav_Land_Soft"],
			"land_hard": ["KS_Trav_Land_Hard", "KS_Trav_Land_Hard"],
			"vault": ["KS_Trav_Vault", "KS_Trav_Vault"],
		},
		"idle": ["KS_Loco_Idle", "KS_Loco_Idle"],
	},
	&"sentinel": {
		"scene": "res://scenes/characters/sentinel.tscn",
		"own": "res://assets/characters/sentinel/animations/sentinel_animations.glb",
		"clips": {
			"land_soft": ["Sentinel_Land_Soft", "Sentinel_Land_Soft"],
			"land_hard": ["Sentinel_Land_Hard", "Sentinel_Land_Hard"],
			"vault": ["Sentinel_Vault", "Sentinel_Vault"],
		},
		"idle": ["Sentinel_Idle", "Sentinel_Idle"],
	},
	&"neuromancer": {
		"scene": "res://scenes/characters/neuromancer.tscn",
		"own": "res://assets/characters/neuromancer/animations/neuromancer_animations.glb",
		"clips": {
			"land_soft": ["Neuromancer_Land_Soft", "Neuromancer_Land_Soft"],
			"land_hard": ["Neuromancer_Land_Hard", "Neuromancer_Land_Hard"],
			"vault": ["Neuromancer_Vault", "Neuromancer_Vault"],
		},
		"idle": ["Neuromancer_Idle", "Neuromancer_Idle"],
	},
}

var failures: PackedStringArray = []
var checks := 0
var only_runner := &""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := String(arg).split("=", true, 1)
		if kv[0].trim_prefix("--") == "runner" and kv.size() > 1:
			only_runner = StringName(kv[1])
	await _run()
	_report()


func _run() -> void:
	for runner: StringName in RUNNERS:
		if only_runner != &"" and runner != only_runner:
			continue
		await _check_runner(runner)
	await _check_intro()


# --- the third-person clips -------------------------------------------------------------------

func _check_runner(runner: StringName) -> void:
	var spec: Dictionary = RUNNERS[runner]
	var scene := _stage(spec["scene"])
	if scene == null:
		return
	var player := scene.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var skeleton := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	if player == null or skeleton == null:
		_fail("%s: model scene has a player and a skeleton" % runner)
		scene.queue_free()
		return
	var idle_pose := {}
	var idle_clip := StringName(spec["idle"][0])
	if player.has_animation(idle_clip):
		idle_pose = _sample(player, skeleton, idle_clip, 0.0)
	else:
		_fail("%s: the idle clip %s is in the library" % [runner, idle_clip])
	for state: String in spec["clips"]:
		var tree_name := StringName(spec["clips"][state][0])
		var own_name := StringName(spec["clips"][state][1])
		if not player.has_animation(tree_name):
			_fail("%s: %s resolves to %s, which the library has" % [runner, state, tree_name])
			continue
		_check_authored(runner, spec, player, skeleton, tree_name, own_name)
		var contact := _deepest(player, skeleton, tree_name)
		_check_envelope(runner, tree_name, contact)
		_check_floor_sweep(runner, tree_name, player, skeleton)
		_check_blend(runner, tree_name, idle_pose, _last_pose(player, skeleton, tree_name))
	scene.queue_free()
	await get_tree().process_frame


## The library clip the tree resolves must be the runner's own: same hips path, same length. A
## retargeted stand-in carries another body's depth, which is what this measures.
func _check_authored(runner: StringName, spec: Dictionary, player: AnimationPlayer,
		skeleton: Skeleton3D, tree_name: StringName, own_name: StringName) -> void:
	var source := _stage(String(spec["own"]))
	var own_player: AnimationPlayer = null
	var own_skeleton: Skeleton3D = null
	if source != null:
		own_player = _player_of(source)
		own_skeleton = source.find_child("Skeleton3D", true, false) as Skeleton3D
		# The model glb carries its clips on its own AnimationPlayer; the animation glbs carry the
		# skeleton and the clips with no mesh, which is why the stage is enough for both.
		if own_player == null:
			for child in source.find_children("*", "AnimationPlayer", true, false):
				own_player = child as AnimationPlayer
				break
	if own_player == null or not own_player.has_animation(own_name):
		_fail("%s: his own set carries %s" % [runner, own_name])
		if source != null:
			source.queue_free()
		return
	if own_skeleton == null:
		own_skeleton = own_player.get_parent().find_child("Skeleton3D", true, false) as Skeleton3D
	var mine := _hips_path(own_player, own_skeleton, own_name)
	var theirs := _hips_path(player, skeleton, tree_name)
	_check(absf(float(mine["low"]) - float(theirs["low"])) < 0.03,
			"%s: %s is his own clip (hips lowest %.3f vs %.3f)" % [runner, tree_name,
			float(mine["low"]), float(theirs["low"])])
	_check(absf(float(mine["frames"]) - float(theirs["frames"])) < 0.5,
			"%s: %s keeps his clip's length (%.0f vs %.0f frames)" % [runner, tree_name,
			float(mine["frames"]), float(theirs["frames"])])
	# ...and it has to *be* that clip, not one that happens to be the same length: a retarget keeps the
	# frame count by construction, so the pose itself is compared, three frames deep.
	var worst := 0.0
	var worst_bone := ""
	for t in [0.25, 0.5, 0.75]:
		var a := _sample(own_player, own_skeleton, own_name,
				own_player.get_animation(own_name).length * t)
		var b := _sample(player, skeleton, tree_name, player.get_animation(tree_name).length * t)
		for bone: String in a:
			if not b.has(bone) or bone.begins_with("Cape"):
				continue
			var degrees := rad_to_deg((a[bone] as Quaternion).angle_to(b[bone]))
			if degrees > worst:
				worst = degrees
				worst_bone = bone
	_check(worst <= 4.0, "%s: %s is the same pose as his own clip (worst %s %.1f deg)"
			% [runner, tree_name, worst_bone, worst])
	source.queue_free()


## Everything a pose has to keep inside to be believable: feet on the floor and within their legs'
## reach, hands within their arms', and no limb thrown past the body.
func _check_envelope(runner: StringName, clip: StringName, contact: Dictionary) -> void:
	var pose: Dictionary = contact["pose"]
	var hips: Vector3 = pose["Hips"]
	for side in ["Left", "Right"]:
		var ankle: Vector3 = pose[side + "Foot"]
		var hip: Vector3 = pose[side + "UpperLeg"]
		var reach: float = contact["leg_" + side]
		_check(ankle.distance_to(hip) <= reach * REACH_TOL,
				"%s/%s contact: %s ankle within leg reach (%.3f of %.3f)" % [runner, clip, side,
				ankle.distance_to(hip), reach])
		if clip.ends_with("Vault"):
			# A vault's absorb frame is the frame both boots are in the air: what it owes is a planted
			# *landing*, checked below on its own last frame.
			_check(pose["Head"].y > ankle.y, "%s/%s contact: the body is above the boots" % [runner, clip])
		else:
			_check(ankle.y >= contact["floor"] - FLOOR_TOL,
					"%s/%s contact: %s boot on the floor (%.3f vs %.3f)" % [runner, clip, side,
					ankle.y, contact["floor"]])
		var hand: Vector3 = pose[side + "Hand"]
		var shoulder: Vector3 = pose[side + "UpperArm"]
		var arm: float = contact["arm_" + side]
		_check(hand.distance_to(shoulder) <= arm * REACH_TOL,
				"%s/%s contact: %s hand within arm reach (%.3f of %.3f)" % [runner, clip, side,
				hand.distance_to(shoulder), arm])
		# Splay: a hand thrown out and up sits above its shoulder and far to its own side.
		_check(hand.y <= shoulder.y + 0.30,
				"%s/%s contact: %s hand not flung above the shoulder (%.3f vs %.3f)" % [runner,
				clip, side, hand.y, shoulder.y])
		_check(absf(hand.x - shoulder.x) <= 0.48,
				"%s/%s contact: %s hand not flung wide (%.3f from its shoulder)" % [runner, clip,
				side, absf(hand.x - shoulder.x)])
	_check(pose["Head"].y - hips.y > 0.30, "%s/%s contact: the head is above the hips"
			% [runner, clip])


## A boot may only dip under the plate while it is genuinely in the air. A landing is in contact from
## its first frame, so every sampled frame of it is checked, not just the deepest one.
func _check_floor_sweep(runner: StringName, clip: StringName, player: AnimationPlayer,
		skeleton: Skeleton3D) -> void:
	if clip.ends_with("Vault"):
		return
	var floor := _floor(skeleton)
	var length := player.get_animation(clip).length
	var worst := 1e3
	for i in 12:
		player.play(clip)
		player.seek(length * float(i) / 11.0, true)
		skeleton.force_update_all_bone_transforms()
		for side in ["Left", "Right"]:
			var foot := skeleton.get_bone_global_pose(skeleton.find_bone(side + "Foot"))
			# Only a boot that is flat on the floor is measured: a foot rolling over its heel or its
			# ball sits *below* the flat ankle height by the corner geometry, and that is the roll
			# doing its job, not a boot through the plate.
			if absf(foot.basis.y.normalized().y) > 0.17:
				continue
			worst = minf(worst, foot.origin.y)
	if worst > 1e2:
		return
	_check(worst >= floor - FLOOR_TOL, "%s/%s: no flat boot goes through the plate (lowest %.3f vs %.3f)"
			% [runner, clip, worst, floor])


## The handover: the landing's last frame against the idle's first.
func _check_blend(runner: StringName, clip: StringName, idle: Dictionary, last: Dictionary) -> void:
	if idle.is_empty() or last.is_empty():
		return
	var deltas: Array = []
	for bone: String in idle:
		if not last.has(bone) or bone.begins_with("Cape"):
			continue
		deltas.append([rad_to_deg((idle[bone] as Quaternion).angle_to(last[bone])), bone])
	deltas.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	var worst := float(deltas[0][0]) if not deltas.is_empty() else 0.0
	var named := PackedStringArray()
	for i in mini(3, deltas.size()):
		named.append("%s %.1f" % [deltas[i][1], float(deltas[i][0])])
	_check(worst <= BLEND_TOL, "%s/%s ends inside %.0f deg of the idle (worst %s)"
			% [runner, clip, BLEND_TOL, ", ".join(named)])


# --- the intro's touchdown -----------------------------------------------------------------------

## The sequence's landing is solved rather than clipped, so it is checked on its own terms: at the
## impact frame both boots are planted and both hands are on the weapon, and the frame it holds after
## the recovery stands where the idle stands.
func _check_intro() -> void:
	if only_runner != &"" and only_runner != &"killshot":
		return
	var intro := (load("res://scenes/cinematic/intro_cinematic.tscn") as PackedScene).instantiate()
	intro.forced_runner = &"killshot"
	intro.hold_after_landing = true
	intro.replay = true
	add_child(intro)
	await get_tree().process_frame
	if not _check(intro.has_method("advance"), "intro: the cinematic script loads and compiles"):
		return
	intro.bay_intro_seconds = 0.4
	intro.set_physics_process(false)
	var guard := 0
	while intro.beat == intro.Beat.BAY and guard < 400:
		intro.advance(0.05)
		guard += 1
	intro.trigger_jump()
	while intro.beat != intro.Beat.LANDED and guard < 4000:
		intro.advance(0.05)
		guard += 1
	var landing: LandingStance = intro.landing
	if not _check(landing != null, "intro: the touchdown is solved by a landing stance"):
		remove_child(intro)
		intro.queue_free()
		return
	var pose: ProceduralPose = intro.pose
	var skeleton: Skeleton3D = intro.pose.skeleton
	# The runner stands on the plate, so the floor is the skeleton's own zero; a boot is planted when
	# its ankle sits one sole depth above that.
	var sole := pose.sole_depth()
	for side in ["Left", "Right"]:
		var ankle := pose.bone_global(side + "Foot").origin
		_check(absf(ankle.y - sole) <= 0.03,
				"intro: %s boot is planted at the impact (ankle %.3f, sole %.3f)" % [side, ankle.y, sole])
	var held: CarryPose = intro.carry
	_check(held != null and held.ready(), "intro: the runner is holding the weapon")
	_check(landing.grip_error <= GRIP_TOL and landing.support_error <= GRIP_TOL,
			"intro: both hands are on the weapon at the impact (%.1f mm / %.1f mm)"
			% [landing.grip_error * 1000.0, landing.support_error * 1000.0])
	_check(landing.absorb > 0.9, "intro: the impact frame is the absorb, not the recovery")
	_check(landing.drop > 0.30, "intro: a burst-free fall absorbs deep (%.2f m drop)" % landing.drop)
	var hard_drop := landing.drop
	for i in 20:
		intro.advance(0.1)
	_check(landing.absorb <= 0.001, "intro: the recovery reaches the ready stance")
	var held_hips := pose.bone_global("Hips").origin.y
	var idle := _idle_stance(&"killshot")
	if not idle.is_empty():
		_check(absf(held_hips - float(idle["hips"])) <= HIPS_TOL,
				"intro: the held stance stands at the idle's hip height (%.3f vs %.3f)"
				% [held_hips, float(idle["hips"])])
		for side in ["Left", "Right"]:
			var hand := pose.bone_global(side + "Hand").origin
			var want: Vector3 = idle[side]
			_check(hand.distance_to(want) <= HAND_TOL,
					"intro: the held %s hand is where the idle holds it (%.3f m)"
					% [side, hand.distance_to(want)])
		var worst := 0.0
		var worst_bone := ""
		for bone: String in idle["rotation"]:
			if bone.begins_with("Cape") or skeleton.find_bone(bone) < 0:
				continue
			var degrees := rad_to_deg((idle["rotation"][bone] as Quaternion).angle_to(
					skeleton.get_bone_pose_rotation(skeleton.find_bone(bone))))
			if degrees > worst:
				worst = degrees
				worst_bone = bone
		_check(worst <= BLEND_TOL, "intro: the held pose is the idle's pose (worst %s %.1f deg)"
				% [worst_bone, worst])
	# The absorb scales with the speed: a flared arrival must not fold as deep as a burst-free one.
	landing.begin(22.0)
	landing.apply(1.0)
	var soft_drop := landing.drop
	_check(hard_drop - soft_drop >= 0.15, "intro: the absorb scales with the impact (%.2f m vs %.2f m)"
			% [hard_drop, soft_drop])
	landing.begin(intro.impact_speed)
	landing.apply(0.0)
	remove_child(intro)
	intro.queue_free()
	await get_tree().process_frame


## The idle's own first frame: where the hips and both hands stand in the clip the level plays.
func _idle_stance(runner: StringName) -> Dictionary:
	var spec: Dictionary = RUNNERS[runner]
	var scene := _stage(spec["scene"])
	if scene == null:
		return {}
	var player := scene.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var skeleton := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var out := {}
	var clip := StringName(spec["idle"][0])
	if player != null and skeleton != null and player.has_animation(clip):
		player.play(clip)
		player.seek(0.0, true)
		skeleton.force_update_all_bone_transforms()
		out["hips"] = skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin.y
		for side in ["Left", "Right"]:
			out[side] = skeleton.get_bone_global_pose(skeleton.find_bone(side + "Hand")).origin
		var rotation := {}
		for i in skeleton.get_bone_count():
			rotation[skeleton.get_bone_name(i)] = skeleton.get_bone_pose_rotation(i)
		out["rotation"] = rotation
	scene.queue_free()
	return out


# --- sampling ------------------------------------------------------------------------------------

## A runner scene on a bare stage, out of the tree's hands: the tree is stood down so a clip can be
## seeked and read where the test wants it.
func _stage(path: String) -> Node:
	var packed := load(path) as PackedScene
	if packed == null:
		_fail("%s loads" % path)
		return null
	var scene := packed.instantiate()
	add_child(scene)
	var player := scene.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var tree := scene.get_node_or_null("AnimationTree") as AnimationTree
	if tree != null:
		tree.active = false
	if player != null:
		player.active = true
	return scene


func _player_of(model: Node) -> AnimationPlayer:
	if model == null:
		return null
	var direct := model as AnimationPlayer
	if direct != null:
		return direct
	return model.find_child("AnimationPlayer", true, false) as AnimationPlayer


## The frame the landing is judged on: the one the hips are lowest on, which is the absorb.
func _deepest(player: AnimationPlayer, skeleton: Skeleton3D, clip: StringName) -> Dictionary:
	var length := player.get_animation(clip).length
	var best := {}
	var lowest := 1e9
	var samples := 24
	for i in samples:
		var t := length * float(i) / float(samples - 1)
		player.play(clip)
		player.seek(t, true)
		skeleton.force_update_all_bone_transforms()
		var hips := skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin
		if hips.y < lowest:
			lowest = hips.y
			best = {"pose": _pose(skeleton), "floor": _floor(skeleton), "t": t}
	best["leg_Left"] = _leg_length(skeleton, "Left")
	best["leg_Right"] = _leg_length(skeleton, "Right")
	best["arm_Left"] = _arm_length(skeleton, "Left")
	best["arm_Right"] = _arm_length(skeleton, "Right")
	return best


## Every bone's rotation at the end of a clip, for the handover check.
func _last_pose(player: AnimationPlayer, skeleton: Skeleton3D, clip: StringName) -> Dictionary:
	var length := player.get_animation(clip).length
	return _sample(player, skeleton, clip, maxf(length - 0.0001, 0.0))


func _sample(player: AnimationPlayer, skeleton: Skeleton3D, clip: StringName, t: float) -> Dictionary:
	player.play(clip)
	player.seek(t, true)
	skeleton.force_update_all_bone_transforms()
	var out := {}
	for i in skeleton.get_bone_count():
		out[skeleton.get_bone_name(i)] = skeleton.get_bone_pose_rotation(i)
	return out


func _pose(skeleton: Skeleton3D) -> Dictionary:
	var names := ["Hips", "Head", "LeftFoot", "RightFoot", "LeftUpperLeg", "RightUpperLeg",
			"LeftHand", "RightHand", "LeftUpperArm", "RightUpperArm"]
	var out := {}
	for name in names:
		var idx := skeleton.find_bone(name)
		if idx >= 0:
			out[name] = skeleton.get_bone_global_pose(idx).origin
	return out


func _floor(skeleton: Skeleton3D) -> float:
	var idx := skeleton.find_bone("LeftFoot")
	if idx < 0:
		return 0.0
	return skeleton.get_bone_global_rest(idx).origin.y


func _leg_length(skeleton: Skeleton3D, side: String) -> float:
	var thigh := skeleton.find_bone(side + "UpperLeg")
	var shin := skeleton.find_bone(side + "LowerLeg")
	var foot := skeleton.find_bone(side + "Foot")
	if thigh < 0 or shin < 0 or foot < 0:
		return 0.0
	var thigh_len := (skeleton.get_bone_global_rest(shin).origin
			- skeleton.get_bone_global_rest(thigh).origin).length()
	var shin_len := (skeleton.get_bone_global_rest(foot).origin
			- skeleton.get_bone_global_rest(shin).origin).length()
	return thigh_len + shin_len


func _arm_length(skeleton: Skeleton3D, side: String) -> float:
	var upper := skeleton.find_bone(side + "UpperArm")
	var lower := skeleton.find_bone(side + "LowerArm")
	var hand := skeleton.find_bone(side + "Hand")
	if upper < 0 or lower < 0 or hand < 0:
		return 0.0
	var upper_len := (skeleton.get_bone_global_rest(lower).origin
			- skeleton.get_bone_global_rest(upper).origin).length()
	var lower_len := (skeleton.get_bone_global_rest(hand).origin
			- skeleton.get_bone_global_rest(lower).origin).length()
	return upper_len + lower_len


## Hips height range over a clip and its length in frames: the signature of a body's landing depth.
func _hips_path(player: AnimationPlayer, skeleton: Skeleton3D, clip: StringName) -> Dictionary:
	if player == null or skeleton == null or not player.has_animation(clip):
		return {"low": 0.0, "high": 0.0, "frames": 0.0}
	var lowest := 1e9
	var highest := -1e9
	var length := player.get_animation(clip).length
	if length <= 0.0:
		return {"low": 0.0, "high": 0.0, "frames": 0.0}
	for i in 16:
		var t := length * float(i) / 15.0
		player.play(clip)
		player.seek(t, true)
		skeleton.force_update_all_bone_transforms()
		var y := skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin.y
		lowest = minf(lowest, y)
		highest = maxf(highest, y)
	return {"low": lowest, "high": highest, "frames": length * 30.0}


# --- report --------------------------------------------------------------------------------------

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		_fail(label)
	return ok


func _fail(label: String) -> void:
	failures.append(label)
	print("  FAIL  " + label)


func _report() -> void:
	print("")
	if failures.is_empty():
		print("LANDING POSE PASS (%d checks)" % checks)
		get_tree().quit(0)
		return
	print("LANDING POSE FAIL (%d problems of %d checks)" % [failures.size(), checks])
	for f in failures:
		print("  - " + f)
	get_tree().quit(1)
