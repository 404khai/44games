## Renders the aiming frames the sight picture is judged on: the hip pose, the sight picture at the
## aim FOV and at the hip FOV, and the same stance from the side, for each weapon, with the numbers
## that say whether the picture is honest printed beside them.
##
##   godot --path game --resolution 1280x720 res://tools/ads_capture.tscn -- \
##       out=/abs/dir [weapons=rifle,pistol] [pitches=-45,0,30] [body=1]
##
## The numbers per frame:
##   err     the angle between the weapon's optical axis and the camera's forward, in degrees
##   rear/front  how far each sight element projects from the middle of the frame, in pixels
##   ray     the angle between the fire ray (from the muzzle at the camera's aim point) and the
##           optical axis, in degrees: the two have to agree or the shot is not where the sights look
##   pic     the sight picture blend, 0 at the shoulder and 1 with the eye behind the sights
extends Node3D

const PLAYER := "res://scenes/player/player.tscn"
const AIM_FOV := 52.0
const HIP_FOV := 70.0
const RANGE := 30.0

var opts := {}
var out := "/tmp/ads"
var player: ThirdPersonCharacter
var combat: PlayerCombat


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = String(opts.get("out", out))
	DirAccess.make_dir_recursive_absolute(out)
	_stage()
	player = (load(PLAYER) as PackedScene).instantiate() as ThirdPersonCharacter
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, 0.0)
	await _settle(10)
	combat = player.get_node("Combat") as PlayerCombat
	for weapon in String(opts.get("weapons", "rifle,pistol")).split(","):
		await _shoot_weapon(weapon)
	print("ADS CAPTURE DONE ", out)
	get_tree().quit()


func _shoot_weapon(weapon: String) -> void:
	Input.action_release(&"aim")
	player.camera_rig.snap_to(0.0, 0.0)
	combat.equip_named(StringName(weapon))
	await _settle(20)
	var pitches: Array = []
	for text in String(opts.get("pitches", "-45,0,30")).split(","):
		pitches.append(float(text))
	await _shot(weapon, "hip", 0.0, HIP_FOV, false)
	var yaws: Array = []
	for text in String(opts.get("yaws", "0")).split(","):
		yaws.append(float(text))
	for pitch: float in pitches:
		await _shot(weapon, "aim_%d" % int(pitch), pitch, AIM_FOV, true)
		for yaw: float in yaws:
			if absf(yaw) > 0.01:
				await _shot(weapon, "aim_%d_y%d" % [int(pitch), int(yaw)], pitch, AIM_FOV,
						true, deg_to_rad(yaw))
	await _shot(weapon, "aim_pitch0_hipfov", 0.0, HIP_FOV, true)
	if opts.has("body"):
		## The character keeps its own body off the sight camera (render layer 2), so the game's picture
		## is never a view through its armour. Putting the body back is the honest version: it shows the
		## player what the eye is standing inside of.
		_set_body_in_sight(true)
		await _shot(weapon, "eye_body", 0.0, AIM_FOV, true)
		_set_body_in_sight(false)
	if opts.has("relief"):
		var held := player.camera_rig.sight_relief
		player.camera_rig.sight_relief = float(opts["relief"])
		await _shot(weapon, "aim_relief", 0.0, AIM_FOV, true)
		player.camera_rig.sight_relief = held
	await _side(weapon)


## One frame: set the gaze, hold the aim long enough to settle, save the active camera's view.
func _shot(weapon: String, label: String, pitch_deg: float, fov: float, aiming: bool,
		yaw_rad := 0.0) -> void:
	player.camera_rig.snap_to(yaw_rad, deg_to_rad(pitch_deg))
	if aiming:
		Input.action_press(&"aim")
	else:
		Input.action_release(&"aim")
	await _settle(50)
	var rig := player.camera_rig
	## The rig pins the sight camera to `aim_fov` every frame while the sight picture is up — which is
	## right in the game, and means a frame asked for at another field of view is silently rendered at
	## the aim field. Freezing the rig lets the field be set for real: the seat is a transform, so the
	## picture has to hold at either field and the numbers here can be taken at both.
	rig.set_process(false)
	rig.active_camera().fov = fov
	rig.fov = fov
	await _settle(3)
	var view := rig.active_camera()
	if not is_equal_approx(view.fov, fov):
		push_warning("%s %s: the view is at %0.1f deg, asked for %0.1f" % [weapon, label, view.fov, fov])
	var centre := Vector2(get_viewport().get_visible_rect().size) * 0.5
	var sights: WeaponSights = rig.sights
	var rear := view.unproject_position(sights.rear_point())
	var front := view.unproject_position(sights.front_point())
	print("FRAME %-6s %-18s fov=%4.1f pitch=%6.1f pic=%.2f err=%6.2f rear=%6.1fpx front=%6.1fpx apart=%6.1fpx ray=%5.2f deg" % [
			weapon, label, fov, pitch_deg, rig.sight_picture, rig.sight_error_degrees(),
			rear.distance_to(centre), front.distance_to(centre), rear.distance_to(front),
			_ray_error()])
	if opts.has("save"):
		await _save("%s_%s" % [weapon, label])
	rig.set_process(true)


## Whether the sight camera draws the shooter's own body.
func _set_body_in_sight(draw: bool) -> void:
	var cam := player.camera_rig.find_child("SightCamera", true, false) as Camera3D
	if cam:
		cam.set_cull_mask_value(ThirdPersonCharacter.SIGHT_HIDDEN_LAYER, draw)


## Where the eye sits relative to the body it is looking through: an eye inside the shoulder reads as
## a sight picture made of the player's own armour.
## Diagnostic: hide the body parts bound to every bone whose name does not contain one of the given
## substrings, so the frame can be judged with only the parts a sight picture should show.
## The angle between the shot and the sight line at `RANGE`: the gun fires from the muzzle at the
## camera's aim point, and the sights point down the optical axis, so they meet in the same place.
func _ray_error() -> float:
	var muzzle: Node3D = combat.holder.muzzle()
	var view := player.camera_rig.active_camera()
	var aim := player.camera_rig.get_aim_point(RANGE)
	var shot := (aim - muzzle.global_position).normalized()
	return rad_to_deg(shot.angle_to(player.camera_rig.sights.axis()))


## A side view of the same stance: the pose has to hold up as a body, not only as a picture.
func _side(weapon: String) -> void:
	Input.action_press(&"aim")
	await _settle(40)
	## The camera rig re-asserts its own camera every frame, so freeze it before borrowing the view.
	player.camera_rig.set_process(false)
	var cam := Camera3D.new()
	add_child(cam)
	var at := player.global_position + Vector3(2.3, 1.55, 1.9)
	cam.global_position = at
	cam.look_at(player.global_position + Vector3.UP * 1.4)
	cam.fov = 55.0
	cam.make_current()
	await _settle(6)
	await RenderingServer.frame_post_draw
	print("SIDE camera=", get_viewport().get_camera_3d().name if get_viewport().get_camera_3d() else "none",
			" at=", cam.global_position, " player=", player.global_position)
	get_viewport().get_texture().get_image().save_png("%s/%s_side.png" % [out, weapon])
	player.camera_rig.set_process(true)
	player.camera_rig.active_camera().current = true
	Input.action_release(&"aim")


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png("%s/%s.png" % [out, tag])


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
		await get_tree().process_frame


## A studio stage: the reference frame for an ADS picture is the weapon against a neutral ground, and
## a board at range so the sight line has something to be true about.
func _stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.34, 0.37, 0.42)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.75, 0.82)
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 34.0, 0.0)
	sun.light_energy = 1.6
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18.0, -140.0, 0.0)
	fill.light_energy = 0.5
	add_child(fill)
	_body(Vector3(60.0, 0.4, 60.0), Vector3(0.0, -0.2, -10.0), Color(0.30, 0.32, 0.35))
	_body(Vector3(3.0, 3.0, 0.3), Vector3(0.0, 1.5, -RANGE), Color(0.66, 0.30, 0.24))
	for i in 5:
		_body(Vector3(0.36, 0.36, 0.12), Vector3(-0.8 + i * 0.4, 1.5, -RANGE + 0.2),
				Color(0.9, 0.9, 0.88))


func _body(size: Vector3, at: Vector3, tint: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.7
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
