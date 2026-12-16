## Prints the landing solve: pelvis height, where each ankle ended up against its target, the hand
## errors on the weapon and the brace. The capture tool renders the pose; this says what the numbers
## under it are, which is how a pose that reads wrong gets diagnosed instead of argued about.
##
##   godot --headless --path game res://tools/landing_diag.tscn -- runner=killshot [speed=heavy]
extends Node

const INTRO := preload("res://scenes/cinematic/intro_cinematic.tscn")


func _ready() -> void:
	var opts := {}
	for arg in OS.get_cmdline_user_args():
		var kv := String(arg).split("=", true, 1)
		opts[kv[0].trim_prefix("--")] = kv[1] if kv.size() > 1 else "1"
	var intro := INTRO.instantiate() as IntroCinematic
	intro.forced_runner = StringName(String(opts.get("runner", "killshot")))
	intro.hold_after_landing = true
	intro.replay = true
	add_child(intro)
	await get_tree().process_frame
	intro.bay_intro_seconds = 0.4
	intro.set_physics_process(false)
	var guard := 0
	while intro.beat == IntroCinematic.Beat.BAY and guard < 400:
		intro.advance(0.05)
		guard += 1
	intro.trigger_jump()
	while intro.beat != IntroCinematic.Beat.LANDED and guard < 4000:
		intro.advance(0.05)
		guard += 1
	var landing: LandingStance = intro.landing
	print("runner %s  impact %.1f m/s  heavy %.2f" % [intro.forced_runner, intro.impact_speed,
			landing.heavy])
	for step in 9:
		if step > 0:
			intro.advance(0.1)
		_report(intro, landing, float(step) * 0.1)
	var chest := intro.pose.bone_global("Chest").origin
	print("chest now %s  chest rest %s" % [chest,
			intro.pose.skeleton.get_bone_global_rest(intro.pose.index_of("Chest")).origin])
	if intro.carry != null and intro.carry.weapon != null:
		var w: Node3D = intro.carry.weapon
		print("weapon origin %s (chest-relative %s)  basis z %s" % [w.global_position - intro.player.global_position,
				w.global_position - intro.player.global_position - chest, w.global_basis.z])
	print("model root y %.3f" % intro.player.global_position.y)
	await get_tree().process_frame
	get_tree().quit(0)


func _report(intro: IntroCinematic, landing: LandingStance, t: float) -> void:
	var pose: ProceduralPose = intro.pose
	var hips := pose.bone_global("Hips").origin
	var lf := pose.bone_global("LeftFoot").origin
	var rf := pose.bone_global("RightFoot").origin
	var lh := pose.bone_global("LeftHand").origin
	var rh := pose.bone_global("RightHand").origin
	var head := pose.bone_global("Head").origin
	print("t %.1f abs %.2f drop %.3f  hips y %.3f  ankles %.3f/%.3f err %.4f/%.4f  hands y %.3f/%.3f  head y %.3f  grip %.1fmm supp %.1fmm brace %s miss %.3f nudges %d"
			% [t, landing.absorb, landing.drop, hips.y, lf.y, rf.y, landing.left_ankle_error,
			landing.right_ankle_error, lh.y, rh.y, head.y, landing.grip_error * 1000.0,
			landing.support_error * 1000.0, landing.brace, landing.brace_miss,
			landing.seat_nudges])
