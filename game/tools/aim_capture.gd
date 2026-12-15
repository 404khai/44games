## Renders the hip and the sight picture of the live player so the view can be judged and compared
## against references/ads-sight-reference.png.
##
##   godot --path game --resolution 1280x720 res://tools/aim_capture.tscn -- out=/abs/dir [weapon=rifle]
extends Node3D

var player: ThirdPersonCharacter
var out := ""
var weapon := "rifle"


func _ready() -> void:
	var opts := {}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = String(opts.get("out", "/tmp/aim_capture"))
	weapon = String(opts.get("weapon", "rifle"))
	DirAccess.make_dir_recursive_absolute(out)
	_stage()
	player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as ThirdPersonCharacter
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var combat := player.get_node_or_null("Combat") as PlayerCombat
	if combat:
		combat.equip_named(weapon)
	var sk := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var tree := player.animation_tree
	print("ANIM tree=", tree != null, " active=", tree.active if tree else false,
			" root=", tree.tree_root if tree else null)
	var ap := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		var libs := ap.get_animation_list()
		print("ANIM player=", ap.name, " clips=", libs.size(), " first=", libs.slice(0, 6))
	var hi := sk.find_bone("RightHand")
	print("ANIM hand_posed=", sk.get_bone_global_pose(hi).origin, " rest=", sk.get_bone_global_rest(hi).origin)
	await _settle(60)
	await _shoot("hip")
	Input.action_press(&"aim")
	await _settle(40)
	await _shoot("aim")
	print("AIM CAPTURE DONE ", out)
	get_tree().quit()


func _stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.36, 0.42, 0.5)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.75, 0.85)
	e.ambient_light_energy = 0.9
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 32.0, 0.0)
	sun.light_energy = 1.5
	add_child(sun)
	var floor_box := _block(Vector3(14.0, 0.4, 14.0), Vector3(0.0, -0.2, -6.0), Color(0.3, 0.32, 0.35))
	floor_box.name = "Floor"
	_block(Vector3(6.0, 2.6, 0.4), Vector3(0.0, 1.3, -9.0), Color(0.62, 0.6, 0.56)).name = "Wall"
	for i in 3:
		_block(Vector3(0.5, 1.2, 0.5), Vector3(-3.0 + i * 3.0, 0.6, -7.2), Color(0.7, 0.45, 0.3))


func _block(size: Vector3, at: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mesh.material_override = mat
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	body.add_child(mesh)
	body.position = at
	add_child(body)
	return mesh


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
		await get_tree().process_frame


func _shoot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, tag])
	print("shot ", tag, " sight_picture=", "%.2f" % player.camera_rig.sight_picture,
			" err_deg=", "%.1f" % player.camera_rig.sight_error_degrees(),
			" proj=", player.camera_rig.sight_projection())
