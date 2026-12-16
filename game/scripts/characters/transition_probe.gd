## Steps a runner's animation graph through a seam and records, per frame, how far the hip, each foot
## and each hand moved. A pop is a spike in that series: the blend hands over two poses that disagree
## and the joint jumps between them in one frame.
##
## Used by three callers — `tools/probe_transitions.gd` (the published table), `tests/
## transition_smoothness.gd` (the smoke gate) and the capture tool that renders the worst frames —
## so the number in the docs, the number in the suite and the picture in the strip come from the same
## code path.
##
## Sampling is deterministic: the probe sets the physics tick to 30 fps, puts the tree in manual
## physics callback mode and advances it one physics frame at a time, so a run does not depend on how
## fast the machine happens to render.
##
## Two measurements, because a seam can be wrong in two different ways:
##
## - **seam gap** (static): the pose the outgoing clip is in on its last usable frame against the pose
##   the incoming clip starts in. This is what a blend has to hide. Large on feet means the blend has
##   to move a boot through the floor or through the air; large on the hips means the rig changes
##   height at the seam.
## - **per-frame delta** (dynamic): how far each joint travels between consecutive frames while the
##   graph is executing the transition. This is what the eye sees as a pop.
class_name TransitionProbe
extends Node

const JOINTS: Array[StringName] = [
	&"Hips", &"Head", &"LeftFoot", &"RightFoot", &"LeftToes", &"RightToes",
	&"LeftHand", &"RightHand",
]

## Joint families, so a table can say "a foot popped" without eight columns.
const FAMILY := {
	&"Hips": &"hip", &"Head": &"head",
	&"LeftFoot": &"foot", &"RightFoot": &"foot",
	&"LeftToes": &"foot", &"RightToes": &"foot",
	&"LeftHand": &"hand", &"RightHand": &"hand",
}

## Absolute floor per joint family (metres per frame at 30 fps) under which nothing counts as a pop,
## whatever the ratio: a slow idle drifting 3 mm a frame has nothing to pop.
const FLOOR := {
	&"hip": 0.025,
	&"head": 0.035,
	&"foot": 0.060,
	&"hand": 0.070,
}

## What a pop actually is: a *discontinuity*. A joint travelling 200 mm in one frame because the body
## is being flung into the air is a fast move, and it is authored; a joint travelling 200 mm in one
## frame while its neighbours move 5 mm is a teleport. The measurement that tells them apart is the
## second difference — the change in per-frame travel between consecutive frames. A smooth ramp has
## small second differences however fast it goes; a handover that snaps has one enormous one.
##
## Limits are mm per frame per frame, and are what the smoke gate enforces.
const JERK_LIMIT := {
	&"hip": 55.0,
	&"head": 60.0,
	&"foot": 75.0,
	&"hand": 90.0,
}

## A seam is also reported (not failed) when a joint outruns this multiple of the fastest it moves
## once the seam is over: that is "fast", which is information, not a defect.
const SEAM_RATIO := 1.5

## Frames sampled after the seam to learn how fast that joint moves when it is not crossing a seam.
const BASELINE_FRAMES := 12

## Two frames of slack after a fade is over, so a transition that ends in a pose change still gets its
## last blend frame measured.
const TAIL_FRAMES := 8

var runner := ""
## When set, every sampled frame of a seam is written here as a PNG, so the strip that proves a pop
## and the number that flags it come from the same step.
var capture_dir := ""
var shot := 0
var skeleton: Skeleton3D
var tree: AnimationTree
var player: AnimationPlayer
var playback: AnimationNodeStateMachinePlayback
var model: Node3D
var _bones := {}
var _library: AnimationLibrary
var _static_player: AnimationPlayer
var _clip_slot := {}
var _ready_done := false


func attach(scene_path: String) -> bool:
	var scene := load(scene_path) as PackedScene
	if scene == null:
		push_error("transition probe: cannot load %s" % scene_path)
		return false
	model = scene.instantiate() as Node3D
	add_child(model)
	runner = scene_path.get_file().get_basename()
	tree = model.find_child("AnimationTree", true, false) as AnimationTree
	player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if tree == null or player == null or skeleton == null:
		push_error("transition probe: %s has no tree/player/skeleton" % scene_path)
		return false
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	tree.active = true
	for joint: StringName in JOINTS:
		_bones[joint] = skeleton.find_bone(joint)
	_library = player.get_animation_library(&"")
	_static_player = AnimationPlayer.new()
	_static_player.name = "StaticSample"
	# a runner can carry more than one library (Killshot keeps his stance clips in a second one), so
	# the static sampler is given all of them and the seam gap finds whichever holds the clip
	var slot := 0
	for lib_name: StringName in player.get_animation_library_list():
		var lib := player.get_animation_library(lib_name)
		_static_player.add_animation_library(StringName("lib%d" % slot), lib)
		for clip: StringName in lib.get_animation_list():
			_clip_slot[clip] = StringName("lib%d" % slot)
		slot += 1
	model.add_child(_static_player)
	playback = _find_playback(tree.tree_root)
	# idle and physics on the same clock, or a layer that ramps on one and poses on the other reads
	# as a step in the measurement no player would see
	Engine.max_fps = 30
	print("  probe %s: %d clips across %s" % [runner, _clip_slot.size(), player.get_animation_library_list()])
	Engine.physics_ticks_per_second = 30
	_ready_done = true
	await get_tree().physics_frame
	return true


func _find_playback(node: AnimationNode, prefix := "") -> AnimationNodeStateMachinePlayback:
	if node is AnimationNodeStateMachine:
		return tree.get(StringName("parameters/%splayback" % prefix)) as AnimationNodeStateMachinePlayback
	return null


## True when the runner's graph is a state machine (Sentinel, Neuromancer, the WARDENs) rather than a
## set of blend amounts (Killshot).
func has_state_machine() -> bool:
	return playback != null


func pose() -> Dictionary:
	var out := {}
	for joint: StringName in JOINTS:
		var idx: int = _bones[joint]
		out[joint] = skeleton.get_bone_global_pose(idx).origin if idx >= 0 else Vector3.ZERO
	return out


# --- static seam measurement ------------------------------------------------------------------


## The pose a clip holds at `t` (seconds, clamped into the clip), sampled by playing it alone.
func clip_pose(clip: StringName, t: float) -> Dictionary:
	if not _clip_slot.has(clip):
		return {}
	var anim := _static_player.get_animation(StringName("%s/%s" % [_clip_slot[clip], clip]))
	if anim == null:
		return {}
	tree.active = false
	# a runner's clips are keyed either from the character root ("Model/...") or from the instanced
	# rig itself; point the sampler's root at whichever this clip was authored against
	_static_player.root_node = NodePath("..") if String(anim.track_get_path(0)).begins_with("Model/") \
			else NodePath("../Model")
	_static_player.play(StringName("%s/%s" % [_clip_slot[clip], clip]))
	_static_player.seek(clampf(t, 0.0, anim.length), true)
	var out := pose()
	_static_player.stop()
	tree.active = true
	return out


## How far apart the outgoing clip's exit pose and the incoming clip's entry pose are, per joint.
func seam_gap(from_clip: StringName, to_clip: StringName, from_at := -1.0, to_at := 0.0) -> Dictionary:
	if not (_clip_slot.has(from_clip) and _clip_slot.has(to_clip)):
		return {}
	var from_len := _static_player.get_animation(
			StringName("%s/%s" % [_clip_slot[from_clip], from_clip])).length
	var a := clip_pose(from_clip, from_len if from_at < 0.0 else from_at)
	var b := clip_pose(to_clip, to_at)
	var out := {}
	for joint: StringName in JOINTS:
		out[joint] = (a[joint] as Vector3).distance_to(b[joint] as Vector3)
	return out


# --- dynamic measurement ----------------------------------------------------------------------


## Execute a seam and record the per-frame travel.
##
## `spec` keys:
##   label      String  — how the seam reads in the table
##   kind       "state" | "blend" | "condition"
##   from / to  StringName — the states travelled between (kind "state")
##   base       Dictionary — tree parameters written before settling (kind "state"/"blend")
##   param      StringName — the tree parameter moved (kind "blend")
##   from_value / to_value Variant — its two ends (kind "blend")
##   condition  StringName — a `parameters/conditions/*` name (kind "condition")
##   condition_value bool
##   lead       int — frames advanced inside `from` before the seam starts
##   frames     int — frames the seam itself takes (defaults to the plan's fade for state seams)
func measure(spec: Dictionary) -> Dictionary:
	if not _ready_done:
		return {}
	# every measurement starts from a known stance: conditions a previous seam switched on would
	# otherwise still be on, and a seam measured from the wrong corner of the graph reads as smooth.
	# The blend positions are reset for the same reason — a seam that inherits the previous seam's
	# gait measures a different seam.
	for prop in tree.get_property_list():
		var name := String(prop.get("name", ""))
		if name.begins_with("parameters/conditions/"):
			tree.set(StringName(name), false)
		elif name.ends_with("/blend_position"):
			var current: Variant = tree.get(StringName(name))
			tree.set(StringName(name), Vector2.ZERO if current is Vector2 else 0.0)
	if playback != null:
		playback.start(String(spec.get("from", &"locomotion")), true)
	for key: StringName in spec.get("base", {}):
		_write(key, spec["base"][key])
	var lead: int = int(spec.get("lead", 18))
	for i in lead:
		await get_tree().physics_frame
		if capture_dir != "" and i >= lead - 5:
			await _grab()
	var kind := String(spec.get("kind", "state"))
	var frames: int = int(spec.get("frames", 10))
	match kind:
		"state":
			playback.travel(String(spec["to"]))
		"blend", "condition":
			pass
	# the fade length the graph will actually use, so the tail is long enough to cover it
	if kind == "state":
		frames = maxi(frames, ceili(AnimTransitionPlan.fade(spec["from"], spec["to"]) * 30.0))
	var total := frames + TAIL_FRAMES + BASELINE_FRAMES
	var samples: Array[Dictionary] = [pose()]
	for i in total:
		if kind == "blend":
			var t := clampf(float(i + 1) / float(frames), 0.0, 1.0)
			_write(spec["param"], _mix(spec["from_value"], spec["to_value"], t))
		elif kind == "condition":
			if i == 0:
				_write(StringName("parameters/conditions/%s" % spec["condition"]), spec["condition_value"])
		await get_tree().physics_frame
		samples.append(pose())
		if capture_dir != "" and i < frames + 6:
			await _grab()
	return _series(spec, samples, frames)


func _grab() -> void:
	# No extra await: waiting on the draw would let a second physics tick slip between two saved
	# frames, and the strip would then skip the very frame the probe flags. The image is the one the
	# previous tick drew, so the strip is one frame behind the numbers and never misses a tick.
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return
	img.save_png("%s/f%03d.png" % [capture_dir, shot])
	shot += 1


func _mix(a: Variant, b: Variant, t: float) -> Variant:
	if a is Vector2 and b is Vector2:
		return (a as Vector2).lerp(b as Vector2, t)
	return lerpf(float(a), float(b), t)


func _series(spec: Dictionary, samples: Array[Dictionary], frames: int) -> Dictionary:
	var deltas := {}
	for joint: StringName in JOINTS:
		var series: Array[float] = []
		for i in range(1, samples.size()):
			series.append((samples[i][joint] as Vector3).distance_to(samples[i - 1][joint] as Vector3))
		deltas[joint] = series
	# the baseline window: the same joints moving in the destination state, after the seam is over
	var baseline_from := mini(frames + TAIL_FRAMES, samples.size() - 2)
	var pop_end := mini(frames + 2, samples.size() - 1)
	var own := {}
	var overflow := {}
	var jerks := {}
	var flags: Array = []
	var worst_joint: StringName = &""
	var worst_value := 0.0
	var worst_frame := -1
	var worst_ratio := 0.0
	var worst_jerk := 0.0
	var worst_jerk_joint: StringName = &""
	var worst_jerk_frame := -1
	for joint: StringName in JOINTS:
		var series: Array[float] = deltas[joint]
		own[joint] = _percentile(series.slice(baseline_from), 0.9)
		var fam: StringName = FAMILY[joint]
		# the second difference, in metres per frame per frame
		var jerk: Array[float] = []
		for i in range(1, series.size()):
			jerk.append(absf(series[i] - series[i - 1]))
		jerks[joint] = jerk
		# JERK_LIMIT is millimetres per frame per frame; the series is in metres
		var limit: float = JERK_LIMIT[fam] / 1000.0
		var joint_worst := 0.0
		var joint_frame := -1
		for i in range(0, pop_end):
			var d: float = series[i]
			if d > joint_worst:
				joint_worst = d
				joint_frame = i
		overflow[joint] = joint_worst / maxf(own[joint], 0.0001)
		for i in range(0, mini(pop_end, jerk.size())):
			if jerk[i] > limit and series[i] > FLOOR[fam]:
				flags.append({"joint": joint, "frame": i, "jerk": jerk[i], "limit": limit,
						"delta": series[i]})
				break
		for i in range(0, mini(pop_end, jerk.size())):
			if jerk[i] > worst_jerk:
				worst_jerk = jerk[i]
				worst_jerk_joint = joint
				worst_jerk_frame = i
		if joint_worst > worst_value:
			worst_value = joint_worst
			worst_frame = joint_frame
			worst_joint = joint
			worst_ratio = overflow[joint]
	# the settled distance between the two ends of the seam: what the handover has to cover when the
	# runner has no clip pair to compare (Killshot's seams are blend amounts over one clip ladder)
	var settle := {}
	if samples.size() > 1:
		var first: Dictionary = samples[0]
		var last: Dictionary = samples[samples.size() - 1]
		for joint: StringName in JOINTS:
			settle[joint] = (last[joint] as Vector3).distance_to(first[joint] as Vector3)
	return {
		"settle_gap": settle,
		"label": String(spec.get("label", "")),
		"runner": runner,
		"from": String(spec.get("from", "")),
		"to": String(spec.get("to", "")),
		"kind": String(spec.get("kind", "state")),
		"frames": frames,
		"worst_joint": worst_joint,
		"worst_delta": worst_value,
		"worst_frame": worst_frame,
		"worst_ratio": worst_ratio,
		"worst_jerk": worst_jerk,
		"worst_jerk_joint": worst_jerk_joint,
		"worst_jerk_frame": worst_jerk_frame,
		"baseline": own,
		"jerks": jerks,
		"deltas": deltas,
		"over_limit": flags.size() > 0,
		"flags": flags,
		"seam_gap": spec.get("seam_gap", {}),
	}


func _percentile(values: Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var idx := clampi(int(round(p * float(sorted.size() - 1))), 0, sorted.size() - 1)
	return sorted[idx]


func _write(path: StringName, value: Variant) -> void:
	if tree.get(path) == null:
		return
	tree.set(path, value)


## Teardown between runners so the physics tick and the mixer do not carry over.
func shut() -> void:
	queue_free()
