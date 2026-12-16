## Where the sight line sits and what the centre pixel is looking at, for the weapon in the hand.
##
## The sight picture's own numbers (`rear`/`front` pixels) prove the camera is seated on the markers;
## they say nothing about whether the markers are on the optic. This probe answers the second half:
##
##   eye     the point the sight camera seats on, and how high it is off the runner's feet
##   screen  the optic's lit element (`Optic_Reticle`) centre and how far the optical axis misses it
##   hits    what the centre ray meets, in order, with distances and node names
##
##   godot --headless --path game res://tools/sight_line_probe.tscn -- \
##       [weapons=rifle,pistol] [pitch=0] [relief=override]
extends Node3D

const PLAYER := "res://scenes/player/player.tscn"
const AIM_FOV := 52.0
const HIP_FOV := 70.0

var opts := {}
var player: ThirdPersonCharacter


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_stage()
	player = (load(PLAYER) as PackedScene).instantiate() as ThirdPersonCharacter
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, 0.0)
	await _settle(10)
	var combat := player.get_node("Combat") as PlayerCombat
	for weapon in String(opts.get("weapons", "rifle,pistol")).split(","):
		combat.equip_named(StringName(weapon))
		await _settle(20)
		if opts.has("relief"):
			player.camera_rig.sight_relief = float(opts["relief"])
		await _measure(weapon)
	print("SIGHT LINE PROBE DONE")
	get_tree().quit()


func _measure(weapon: String) -> void:
	var rig := player.camera_rig
	var sights := WeaponSights.find(player.get_node("Combat").holder.current_model)
	if not sights.valid():
		print("PROBE %s: no sights" % weapon)
		return
	player.camera_rig.snap_to(0.0, deg_to_rad(float(opts.get("pitch", "0"))))
	Input.action_press(&"aim")
	await _settle(70)
	## The player is physics-interpolated, so the transform that is drawn is a tick behind the one the
	## sight camera seats itself on: clearing the history puts the eye and the markers on one pose.
	player.reset_physics_interpolation()
	await _settle(4)
	var view := rig.active_camera()
	var feet := player.global_position.y
	var eye := sights.eye_point(rig.sight_relief)
	var reticle := _reticle()
	print("PROBE %-6s pic=%.2f err=%.2f relief=%.3f radius=%.3f" % [weapon,
			rig.sight_picture, rig.sight_error_degrees(), rig.sight_relief, sights.radius()])
	print("  eye      world=(%.3f %.3f %.3f) height=%.3f rear_ahead=%.3f" % [eye.x, eye.y, eye.z,
			eye.y - feet, (sights.rear_point() - eye).dot(sights.axis())])
	print("  rear     world=(%.3f %.3f %.3f)" % _v(sights.rear_point()))
	print("  front    world=(%.3f %.3f %.3f)" % _v(sights.front_point()))
	var sk := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk:
		for bone in ["Head", "Neck", "UpperChest", "Chest"]:
			var i := sk.find_bone(bone)
			if i >= 0:
				var at := sk.global_transform * sk.get_bone_global_pose(i).origin
				print("  %-10s world=(%.3f %.3f %.3f) height=%.3f eye_gap=%+.3f (%.3f m)" % [bone,
						at.x, at.y, at.z, at.y - feet, eye.y - at.y, eye.distance_to(at)])
	if reticle:
		## The reticle's own origin is the aiming point: the cross is drawn around it.
		var centre: Vector3 = reticle.global_position
		var miss := 0.0
		var to_eye := centre - eye
		if sights.valid():
			miss = rad_to_deg(to_eye.angle_to(sights.axis()))
		print("  screen   centre=(%.3f %.3f %.3f) off_axis=%.3f deg (%.1f mm) visible=%s" % [
				centre.x, centre.y, centre.z, miss, to_eye.length() * 1000.0 - rig.sight_relief * 1000.0,
				reticle.visible])
		for fov: float in [AIM_FOV, HIP_FOV]:
			var px := _project_at(view, centre, fov)
			print("  screen   %2.0f deg fov: %6.1f px from the centre pixel" % [fov, px])
	# Alignment plus the centre ray, at the aim field and then at the hip field.
	for fov: float in [AIM_FOV, HIP_FOV]:
		rig.set_process(false)
		rig.fov = fov
		view.fov = fov
		await _settle(3)
		var centre := Vector2(get_viewport().get_visible_rect().size) * 0.5
		var rear := view.unproject_position(sights.rear_point())
		var front := view.unproject_position(sights.front_point())
		print("  %2.0f deg fov: asked=%4.1f view=%4.1f rear=%5.1f px front=%5.1f px apart=%5.1f px" % [
				fov, fov, view.fov, rear.distance_to(centre), front.distance_to(centre),
				rear.distance_to(front)])
		rig.set_process(true)
	print("  hits     %s" % _hits(view))
	Input.action_release(&"aim")
	await _settle(20)


## The optic's lit element: the reticle plane on the glass of the rifle, nothing on the pistol.
func _reticle() -> MeshInstance3D:
	var model: Node3D = player.get_node("Combat").holder.current_model
	if model == null:
		return null
	return model.find_child("Optic_Reticle", true, false) as MeshInstance3D


func _project_at(view: Camera3D, at: Vector3, fov: float) -> float:
	var held := view.fov
	view.fov = fov
	var px := view.unproject_position(at).distance_to(
			Vector2(get_viewport().get_visible_rect().size) * 0.5)
	view.fov = held
	return px


## What the middle of the frame meets, nearest first, with everything in the way named.
func _hits(view: Camera3D) -> String:
	var space := get_world_3d().direct_space_state
	var from := view.global_position
	var to := from - view.global_basis.z * 3.0
	var skip: Array[RID] = []
	var out := PackedStringArray()
	for i in 8:
		var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, skip)
		query.collide_with_areas = true
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		skip.append(hit["rid"] as RID)
		var node := hit["collider"] as Node
		out.append("%s@%.3f" % [node.name if node else "?", from.distance_to(hit["position"])])
	if out.is_empty():
		return "nothing within 3 m"
	return ", ".join(out)


func _v(at: Vector3) -> Array:
	return [at.x, at.y, at.z]


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
		await get_tree().process_frame


func _stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.34, 0.37, 0.42)
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 34.0, 0.0)
	sun.light_energy = 1.6
	add_child(sun)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 0.4, 40.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0.0, -0.2, 0.0)
	add_child(floor_body)
