## The aim servo, measured. Drives the live player into the aim state at a chosen gaze and prints,
## per frame, where the player is looking, where the camera looks, where the weapon's optical axis
## points, what the yaw blade is doing and what the chest offset is doing, so a stance that cannot
## converge is a number rather than an opinion.
##
##   godot --headless --path game res://tools/aim_servo_probe.tscn -- \
##       mode=trace weapon=rifle pitch=-45 yaw=0 frames=60
##   godot --headless --path game res://tools/aim_servo_probe.tscn -- mode=grid
##
## mode=trace prints one row per frame for one case; mode=grid sweeps pitch and yaw for both weapons
## and prints one row per case (frames to 5 deg and to 1.5 deg, and the settled components).
extends Node3D

const PLAYER := "res://scenes/player/player.tscn"
const PITCHES := [-70.0, -45.0, -25.0, -10.0, 0.0, 15.0, 30.0, 55.0]
const YAWS := [0.0, 90.0, 180.0, -90.0]
const CONVERGE_DEG := 1.5

var opts := {}
var player: ThirdPersonCharacter
var sights: WeaponSights
var muzzle: Node3D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await _stage()
	var mode := String(opts.get("mode", "grid"))
	if mode == "shot":
		await _shot(String(opts.get("weapon", "rifle")), float(opts.get("pitch", "0")),
				float(opts.get("yaw", "0")), String(opts.get("out", "/tmp/aim_shot")))
	elif mode == "trace":
		await _trace(String(opts.get("weapon", "rifle")), float(opts.get("pitch", "0")),
				float(opts.get("yaw", "0")), int(opts.get("frames", "60")))
	else:
		await _grid()
	print("AIM PROBE DONE")
	get_tree().quit()


func _stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.36, 0.42, 0.5)
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 32.0, 0.0)
	add_child(sun)
	# Ground the runner: an unfloored probe falls, and a falling runner plays the airborne pose
	# instead of the aim stance, which measures a different character.
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 0.4, 40.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.2, 0.0)
	add_child(floor_body)
	player = (load(PLAYER) as PackedScene).instantiate() as ThirdPersonCharacter
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, 0.0)
	for i in 8:
		await get_tree().process_frame


func _equip(weapon: String) -> void:
	var combat := player.get_node_or_null("Combat") as PlayerCombat
	combat.equip_named(StringName(weapon))
	for i in 8:
		await get_tree().process_frame
	sights = WeaponSights.find(combat.holder.current_model)
	muzzle = combat.holder.muzzle()
	print("RIG weapon=%s sights_valid=%s radius=%.3f muzzle_ok=%s skeleton_shoulder=%s" % [
			weapon, sights.valid(), sights.radius(), muzzle != null,
			player.find_child("Skeleton3D", true, false) != null])


## One row of state, formatted.
func _sample(frame: int) -> String:
	var rig := player.camera_rig
	var cam_axis := -rig.camera.global_basis.z
	var look_yaw := rad_to_deg(atan2(-cam_axis.x, -cam_axis.z))
	var look_pitch := rad_to_deg(asin(clampf(cam_axis.y, -1.0, 1.0)))
	var bore := sights.axis()
	var bore_yaw := rad_to_deg(sights.yaw())
	var bore_pitch := rad_to_deg(sights.pitch())
	var err_yaw := wrapf(look_yaw - bore_yaw, -180.0, 180.0)
	var err_pitch := look_pitch - bore_pitch
	var blade := rad_to_deg(player._aim_blade)
	var limit := player.aim_blade_max
	var sat := "SAT" if absf(blade) >= limit - 0.01 else "ok"
	var offset_deg := 0.0
	var weight := 0.0
	if player._aim_offset:
		offset_deg = rad_to_deg(player._aim_offset.pitch)
		weight = player._aim_offset.weight
	var model_yaw := rad_to_deg(player.model_root.rotation.y)
	var stance_yaw := wrapf(bore_yaw - model_yaw, -180.0, 180.0)
	var total := rig.sight_error_degrees()
	var eye := sights.eye_point(rig.sight_relief)
	var eye_gap := eye.distance_to(rig.camera.global_position)
	var rear_ahead := (sights.rear_point() - eye).dot(bore)
	var view: Camera3D = rig.active_camera()
	var vfwd := -view.global_basis.z
	var gaze_err := rad_to_deg(vfwd.angle_to(bore))
	var aim := rig.get_aim_point(60.0)
	return "f%03d look=%7.2f/%7.2f bore=%7.2f/%7.2f err=%7.2f/%7.2f tot=%6.2f blade=%6.2f %-3s off=%6.2f w=%.2f model=%7.2f stance=%7.2f eye_gap=%.3f rear_ahead=%.3f pic=%.2f" % [
			frame, look_yaw, look_pitch, bore_yaw, bore_pitch, err_yaw, err_pitch, total,
			blade, sat, offset_deg, weight, model_yaw, stance_yaw, eye_gap, rear_ahead,
			rig.sight_picture] + " view=%s gaze_err=%.2f aim=%s" % [view.name, gaze_err,
			Vector3(aim.x, aim.y, aim.z).snapped(Vector3(0.01, 0.01, 0.01))]


## Where the bore sits relative to the body, the weapon and the hand. A stance whose bore is 60 deg
## off the model's own forward is telling us the clip (or the grip socket) is what is out, not the
## servo.
func _dump(label: String) -> void:
	var model := player.model_root
	var bore := sights.axis()
	var local := model.global_basis.inverse() * bore
	var weapon: Node3D = player.get_node("Combat").holder.current_model
	var wlocal := weapon.global_basis.inverse() * bore
	var socket: Node3D = player.get_node("Combat").holder.socket
	var slocal := socket.global_basis.inverse() * bore
	var sk := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var chest := ""
	if sk:
		for bone in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"]:
			var i := sk.find_bone(bone)
			if i >= 0:
				var b := sk.get_bone_global_pose(i).basis.orthonormalized()
				var f := -b.z
				chest += "%s=%6.1f/%6.1f " % [bone, rad_to_deg(atan2(-f.x, -f.z)),
						rad_to_deg(asin(clampf(f.y, -1.0, 1.0)))]
	print("GEOM %s bore_world=%6.1f/%6.1f bore_model=%6.1f/%6.1f bore_weapon=%6.1f/%6.1f bore_socket=%6.1f/%6.1f" % [
			label,
			rad_to_deg(atan2(-bore.x, -bore.z)), rad_to_deg(asin(clampf(bore.y, -1.0, 1.0))),
			rad_to_deg(atan2(-local.x, -local.z)), rad_to_deg(asin(clampf(local.y, -1.0, 1.0))),
			rad_to_deg(atan2(-wlocal.x, -wlocal.z)), rad_to_deg(asin(clampf(wlocal.y, -1.0, 1.0))),
			rad_to_deg(atan2(-slocal.x, -slocal.z)), rad_to_deg(asin(clampf(slocal.y, -1.0, 1.0)))])
	print("GEOM bones ", chest, " socket_at=", socket.global_position)
	var rear_l := weapon.to_local(sights.rear_point())
	var front_l := weapon.to_local(sights.front_point())
	var muzzle_l := weapon.to_local(muzzle.global_position)
	print("GEOM markers rear=%s front=%s muzzle=%s muzzle_along_axis=%.3f" % [
			rear_l, front_l, muzzle_l, (muzzle.global_position - sights.rear_point()).dot(bore)])


## A side-on view of the stance while aiming: is the rifle on the gaze, or held high?
func _shot(weapon: String, pitch: float, yaw: float, out: String) -> void:
	await _equip(weapon)
	player.camera_rig.snap_to(deg_to_rad(yaw), deg_to_rad(pitch))
	await _settle(10)
	Input.action_press(&"aim")
	await _settle(90)
	print(_sample(90))
	_dump("shot")
	var cam := Camera3D.new()
	add_child(cam)
	var forward := -player.model_root.global_basis.z
	var side := player.global_position + forward.cross(Vector3.UP).normalized() * 2.6 \
			+ Vector3.UP * 1.35 - forward * 0.4
	cam.global_position = side
	cam.look_at(player.global_position + Vector3.UP * 1.35)
	cam.fov = 55.0
	cam.current = true
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "_side.png")
	player.camera_rig.active_camera().current = true
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "_aim.png")
	Input.action_release(&"aim")


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
		await get_tree().process_frame


func _trace(weapon: String, pitch: float, yaw: float, frames: int) -> void:
	await _equip(weapon)
	player.camera_rig.snap_to(deg_to_rad(yaw), deg_to_rad(pitch))
	await _settle(20)
	print("TRACE weapon=%s pitch=%.1f yaw=%.1f" % [weapon, pitch, yaw])
	var best := 180.0
	var at := -1
	var force := float(opts.get("force_weight", "0"))
	for f in frames:
		if f == 0:
			Input.action_press(&"aim")
		if force > 0.0 and player._aim_offset:
			player._aim_offset.weight = force
		await get_tree().physics_frame
		await get_tree().process_frame
		print(_sample(f))
		var err := player.camera_rig.sight_error_degrees()
		if err < best:
			best = err
			at = f
	Input.action_release(&"aim")
	_dump("settled")
	print("TRACE best=%.2f at frame %d" % [best, at])


func _grid() -> void:
	print("GRID cols: weapon look_pitch look_yaw settle_frames(<=5deg) settle_frames(<=1.5deg) "
			+ "final_total final_yaw final_pitch blade sat offset_weight")
	for weapon: String in ["rifle", "pistol"]:
		await _equip(weapon)
		for look_pitch: float in PITCHES:
			for look_yaw: float in YAWS:
				await _case(weapon, look_pitch, look_yaw)


func _case(weapon: String, look_pitch: float, look_yaw: float) -> void:
	Input.action_release(&"aim")
	player.camera_rig.snap_to(deg_to_rad(look_yaw), deg_to_rad(look_pitch))
	await _settle(24)
	var to5 := -1
	var to15 := -1
	for f in 120:
		Input.action_press(&"aim")
		await get_tree().physics_frame
		await get_tree().process_frame
		var err := player.camera_rig.sight_error_degrees()
		if to5 < 0 and err <= 5.0:
			to5 = f + 1
		if to15 < 0 and err <= CONVERGE_DEG:
			to15 = f + 1
	var rig := player.camera_rig
	var bore_yaw := rad_to_deg(sights.yaw())
	var bore_pitch := rad_to_deg(sights.pitch())
	var cam_axis := -rig.camera.global_basis.z
	var err_yaw := wrapf(rad_to_deg(atan2(-cam_axis.x, -cam_axis.z)) - bore_yaw, -180.0, 180.0)
	var err_pitch := rad_to_deg(asin(clampf(cam_axis.y, -1.0, 1.0))) - bore_pitch
	var blade := rad_to_deg(player._aim_blade)
	var weight := player._aim_offset.weight if player._aim_offset else 0.0
	print("ROW %-6s p=%6.1f y=%6.1f f5=%3d f1.5=%3d tot=%6.2f yaw=%7.2f pitch=%7.2f blade=%6.2f %-3s w=%.2f" % [
			weapon, look_pitch, look_yaw, to5, to15, rig.sight_error_degrees(),
			err_yaw, err_pitch, blade,
			"SAT" if absf(blade) >= player.aim_blade_max - 0.01 else "ok", weight])
