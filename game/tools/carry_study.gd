## Instrument: how a carry frame actually solves on a runner.
##
## The intro's poses are numbers in the runner's own frame (+Z forward, +Y up, +X his left, the space
## the clips are posed in), and whether a rifle can be held where a pose says is a reach question,
## not a taste question. This searches a grid of candidate frames and prints the ones that solve with
## both hands on the weapon, ranked by how close the stock is to the shoulder pocket, how close the
## modelled eye is to the sight line, and how little the body has to blade for the sights to point
## where the runner looks.
##
##   godot --headless --path game --script res://tools/carry_study.gd -- grid=bay top=12
##
## It renders nothing, so it is the fast loop for authoring the intro's carry targets.
extends SceneTree

const RUNNERS := {
	"killshot": "res://scenes/cinematic/runner_killshot.tscn",
	"sentinel": "res://scenes/cinematic/runner_sentinel.tscn",
	"neuromancer": "res://scenes/cinematic/runner_neuromancer.tscn",
}
const WEAPONS := {
	"killshot": "res://assets/weapons/rifle/rifle.glb",
	"sentinel": "res://assets/weapons/sword/sword.glb",
}

var model: Node3D
var skeleton: Skeleton3D
var pose: ProceduralPose
var carry: CarryPose
var rifle: Node3D
var rear_local := Transform3D.IDENTITY
var front_local := Transform3D.IDENTITY
var stock_local := Transform3D.IDENTITY


func _init() -> void:
	var opts := {}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var which := String(opts.get("runner", "killshot"))
	model = (load(RUNNERS[which]) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	await process_frame
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	pose = ProceduralPose.new(skeleton)
	var scene: PackedScene = null
	if WEAPONS.has(which):
		scene = load(WEAPONS[which]) as PackedScene
	carry = CarryPose.attach(model, scene)
	if carry.weapon:
		carry.two_handed = which == "killshot"
		rifle = carry.weapon
		for marker in [["Sight_Rear", "rear"], ["Sight_Front", "front"], ["Stock_Shoulder", "stock"]]:
			var node := rifle.find_child(marker[0], true, false) as Node3D
			if node == null:
				continue
			var local := Transform3D.IDENTITY
			var walker: Node = node
			while walker and walker != rifle:
				local = (walker as Node3D).transform * local
				walker = walker.get_parent()
			match marker[1]:
				"rear": rear_local = local
				"front": front_local = local
				"stock": stock_local = local
	print("== %s, carry grid=%s, two_handed=%s" % [which, opts.get("grid", "bay"), carry.two_handed])
	if opts.has("frames"):
		_probe()
	else:
		_search(String(opts.get("grid", "bay")), int(opts.get("top", "12")))
	quit(0)


## The frames the intro actually uses, in order, solved on the *state's own body pose* — the reach a
## frame has depends on where the torso has put the shoulders, so a frame checked against a neutral
## torso can still fail in the bay.
func _probe() -> void:
	var states := []
	for z in [0.16, 0.20, 0.24]:
		for yaw in [60.0, 70.0, 80.0]:
			states.append(["dive z%.2f y%02.0f" % [z, yaw], "dive", Vector3(0.0, 1.22, z), yaw, 6.0])
	states.append(["bay z0.26 y63", "braced", Vector3(-0.04, 1.28, 0.26), 63.0, -14.0])
	states.append(["bay z0.26 y70", "braced", Vector3(-0.04, 1.28, 0.26), 70.0, -14.0])
	states.append(["land z0.24 y65", "land_absorb", Vector3(0.0, 1.24, 0.24), 65.0, -12.0])
	states.append(["jump z0.24 y55", "leap", Vector3(0.0, 1.26, 0.24), 55.0, -4.0])
	print("%-8s %8s %8s %6s %6s %8s %8s %14s" % ["state", "gripErr", "suppErr", "elbR", "elbL", "stock", "eye", "muzzleWorld"])
	for st in states:
		var frame := _frame(st[2], st[3], st[4])
		pose.apply(_pose_for(StringName(st[1])), 1.0)
		carry.hold(frame, 1.0)
		carry.measure()
		var wp := (frame * _node_local(rifle.find_child("Muzzle", true, false) as Node3D)).origin
		print("%-8s %7.1fmm %7.1fmm %6.0f %6.0f %7.3f %8.3f   %s" % [st[0], carry.grip_error * 1000.0,
			carry.support_error * 1000.0, _elbow("Right"), _elbow("Left"),
			(frame * stock_local.origin).distance_to(_pocket()), _eye_line(frame),
			str((wp - frame.origin).normalized().snapped(Vector3.ONE * 0.01))])


func _pose_for(state: StringName) -> Array:
	match state:
		&"leap":
			return RunnerPoses.leap()
		&"dive":
			return RunnerPoses.dive(0.0, 0.0)
		&"land_absorb":
			return RunnerPoses.land_absorb()
		&"kneel":
			return RunnerPoses.kneel()
		_:
			return RunnerPoses.braced()


func _torso() -> void:
	pose.apply([
		["Hips", Vector3.RIGHT, 2.0], ["Spine", Vector3.RIGHT, 4.0], ["Chest", Vector3.RIGHT, 4.0],
		["Neck", Vector3.RIGHT, -8.0], ["Head", Vector3.RIGHT, -6.0],
		["LeftShoulder", Vector3.BACK, -4.0], ["RightShoulder", Vector3.BACK, 4.0],
	], 1.0)


func _frame(pos: Vector3, yaw: float, pitch: float) -> Transform3D:
	var y := deg_to_rad(yaw)
	var p := deg_to_rad(pitch)
	var z := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)).normalized()
	var up := (Vector3.UP - z * z.y).normalized()
	return Transform3D(Basis(up.cross(z), up, z), pos)


func _search(grid: String, top: int) -> void:
	# per state: the band of muzzle angles that reads right, so the search only ranks within it
	var bands := {
		"bay": [range(25, 71, 5), range(-45, -9, 10)],
		"jump": [range(25, 46, 5), range(-25, 1, 10)],
		"dive": [range(15, 41, 5), range(-10, 21, 10)],
		"land": [range(30, 56, 5), range(-35, -9, 10)],
	}
	var band: Array = bands.get(grid, bands["bay"])
	var rows := []
	for yaw in band[0]:
		for pitch in band[1]:
			for x in [-0.20, -0.15, -0.10, -0.05, 0.0, 0.05]:
				for z in [0.0, 0.04, 0.08, 0.12, 0.16, 0.20]:
					for y in [1.04, 1.12, 1.20, 1.28, 1.36]:
						var frame := _frame(Vector3(x, y, z), yaw, pitch)
						_torso()
						carry.hold(frame, 1.0)
						carry.measure()
						if carry.grip_error > 0.004 or carry.support_error > 0.004:
							continue
						var elb_r := _elbow("Right")
						var elb_l := _elbow("Left")
						if elb_r < 18.0 or elb_r > 100.0 or elb_l < 22.0 or elb_l > 105.0:
							continue
						var stock := (frame * stock_local.origin).distance_to(_pocket())
						rows.append({
							"pos": Vector3(x, y, z), "yaw": yaw, "pitch": pitch,
							"eye": _eye_line(frame), "stock": stock,
							"elb_r": elb_r, "elb_l": elb_l,
							"score": stock + absf(elb_r - 55.0) * 0.002 + absf(elb_l - 55.0) * 0.002,
						})
	rows.sort_custom(func(a, b): return a["score"] < b["score"])
	print("solved %d frames" % rows.size())
	print("%-32s %8s %8s %6s %6s %6s" % ["frame", "stock", "eye", "elbR", "elbL", "score"])
	for i in mini(top, rows.size()):
		var r: Dictionary = rows[i]
		print("%-32s %7.3f %8.3f %6.0f %6.0f %6.3f" % [
			"pos=%s yaw=%d pitch=%d" % [r["pos"], r["yaw"], r["pitch"]],
			r["stock"], r["eye"], r["elb_r"], r["elb_l"], r["score"]])


## Metres from the modelled eye to the sight line (perpendicular), in the runner's own frame.
func _node_local(node: Node3D) -> Transform3D:
	var local := Transform3D.IDENTITY
	var walker: Node = node
	while walker and walker != rifle:
		local = (walker as Node3D).transform * local
		walker = walker.get_parent()
	return local


func _eye_line(frame: Transform3D) -> float:
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head"))
	var eye := head.origin + head.basis.z * 0.085 + head.basis.y * 0.035
	var rear := (frame * rear_local).origin
	var front := (frame * front_local).origin
	var d := (front - rear).normalized()
	if d.length() < 0.5:
		return 9.9
	var off := eye - rear
	return (off - d * off.dot(d)).length()


func _pocket() -> Vector3:
	var shoulder := skeleton.get_bone_global_pose(skeleton.find_bone("RightUpperArm"))
	return shoulder.origin + shoulder.basis.z * 0.02 + Vector3(0.0, -0.06, 0.08)


func _elbow(side: String) -> float:
	var ua := skeleton.find_bone(side + "UpperArm")
	var la := skeleton.find_bone(side + "LowerArm")
	var ha := skeleton.find_bone(side + "Hand")
	if ua < 0 or la < 0 or ha < 0:
		return 0.0
	var a := skeleton.get_bone_global_pose(ua).origin
	var b := skeleton.get_bone_global_pose(la).origin
	var c := skeleton.get_bone_global_pose(ha).origin
	return rad_to_deg((b - a).normalized().angle_to((c - b).normalized()))
