## Records the intro's carry poses as a review sheet: every state the runner is seen in, from the
## front, the side and over the shoulder, plus a hands close-up where the hold has to read.
##
##   godot --path game --resolution 1100x800 res://tools/carry_sheet.tscn -- out=/abs/dir [runner=killshot]
##
## The stage is the runner model on its own — no bay, no lighting preset — so a defect in the hold
## cannot hide behind a frame of the intro. Poses come from the same tables the cinematic uses.
extends Node3D

const RUNNERS := {
	"killshot": "res://scenes/cinematic/runner_killshot.tscn",
	"sentinel": "res://scenes/cinematic/runner_sentinel.tscn",
	"neuromancer": "res://scenes/cinematic/runner_neuromancer.tscn",
}
const WEAPONS := {
	"killshot": &"rifle",
	"sentinel": &"sword",
	"neuromancer": &"",
}
## state -> the pose table entry point and the carry state the cinematic uses
const STATES := [&"bay", &"leap", &"dive", &"land"]

var model: Node3D
var skeleton: Skeleton3D
var pose: ProceduralPose
var carry: CarryPose
var cam: Camera3D
var label: Label
var out := ""


func _ready() -> void:
	var opts := {}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = String(opts.get("out", "/tmp/carry_sheet"))
	var which := String(opts.get("runner", "killshot"))
	DirAccess.make_dir_recursive_absolute(out)
	_stage()
	model = (load(RUNNERS[which]) as PackedScene).instantiate() as Node3D
	add_child(model)
	await get_tree().process_frame
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	pose = ProceduralPose.new(skeleton)
	var weapon_id: StringName = WEAPONS.get(which, &"")
	var scene: PackedScene = null
	if weapon_id != &"":
		scene = load("res://assets/weapons/%s/%s.glb" % [weapon_id, weapon_id]) as PackedScene
	carry = CarryPose.attach(model, scene)
	carry.debug = OS.has_feature("editor") and false
	carry.debug = true
	print("carry: weapon=", carry.weapon, " ready=", carry.ready(), " bones=", carry._bones.size(),
			" sockets=", carry._socket_rel.keys())
	for state: StringName in STATES:
		await _shoot(which, state)
	var done := FileAccess.open(out + "/.done", FileAccess.WRITE)
	done.store_string("ok")
	done.close()
	print("SHEET DONE")
	get_tree().quit(0)


func _stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.08, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.60, 0.68)
	env.ambient_light_energy = 1.1
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	for l in [[Vector3(2.4, 3.4, 2.6), 2.4, Color(1.0, 0.97, 0.92)],
			[Vector3(-2.6, 2.0, -2.2), 1.2, Color(0.62, 0.72, 1.0)]]:
		var dl := DirectionalLight3D.new()
		dl.transform = Transform3D(Basis.looking_at(-(l[0] as Vector3).normalized(), Vector3.UP), Vector3.ZERO)
		dl.light_energy = l[1]
		dl.light_color = l[2]
		dl.shadow_enabled = true
		add_child(dl)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(14, 14)
	ground.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.14, 0.16)
	ground.material_override = mat
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 34.0
	add_child(cam)
	cam.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	label = Label.new()
	label.position = Vector2(18, 12)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(0.85, 0.92, 0.85))
	layer.add_child(label)


func _shoot(which: String, state: StringName) -> void:
	var entries: Array = _pose_for(state)
	pose.apply(entries, 1.0)
	if carry != null:
		if carry.ready():
			carry.hold(RunnerPoses.carry_frame(state) if which == "killshot" else RunnerPoses.blade_frame(), 1.0)
		else:
			carry.hang()
	await get_tree().process_frame
	await get_tree().process_frame
	carry.measure()
	print("state ", state, " grip=", carry.grip_error, " support=", carry.support_error,
			" weapon@", carry.weapon.global_position if carry.weapon else Vector3.ZERO,
			" scale=", carry.weapon.global_basis.get_scale() if carry.weapon else Vector3.ZERO,
			" visible=", carry.weapon.is_visible_in_tree() if carry.weapon else false)
	var dir := "%s/%s" % [out, state]
	DirAccess.make_dir_recursive_absolute(dir)
	# bone poses are in skeleton space; the runner scene turns its rig around, so the stage has to
	# place its cameras in world space or it films the wrong side of the runner
	var chest := skeleton.global_transform * skeleton.get_bone_global_pose(
			skeleton.find_bone("UpperChest")).origin
	var views := {
		"front": [Vector3(0.0, 0.15, -3.2), 0.0],
		"side": [Vector3(-3.2, 0.15, 0.25), 0.0],
		"three-quarter": [Vector3(-2.2, 0.45, -2.3), 0.0],
	}
	for name in views:
		var at: Vector3 = views[name][0]
		cam.fov = 34.0
		var focus := chest + Vector3(0.0, 0.05, 0.0)
		cam.look_at_from_position(focus + at, focus, Vector3.UP)
		await _save("%s/%s.png" % [dir, name])
	# hands close-up: what the hold has to prove
	var right := skeleton.global_transform * skeleton.get_bone_global_pose(
			skeleton.find_bone("RightHand")).origin
	var left := skeleton.global_transform * skeleton.get_bone_global_pose(
			skeleton.find_bone("LeftHand")).origin
	var mid := (right + left) * 0.5
	cam.fov = 40.0
	cam.look_at_from_position(mid + Vector3(1.1, 0.35, 1.0), mid, Vector3.UP)
	await _save("%s/hands.png" % dir)


func _pose_for(state: StringName) -> Array:
	match state:
		&"leap":
			return RunnerPoses.leap()
		&"dive":
			return RunnerPoses.dive(0.0, 0.0)
		&"land":
			return RunnerPoses.land_absorb()
		_:
			return RunnerPoses.braced()


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(path)
	print("wrote ", path)
