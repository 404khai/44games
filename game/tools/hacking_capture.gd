## Frame capture for the hacking review: loads the lab, drives the devices into each state and saves
## 1920x1080 stills. Needs a real window (Xvfb + software Vulkan), not --headless.
##
##	godot --path game --resolution 1920x1080 res://tools/hacking_capture.tscn -- out=/abs/dir
##
## It measures its own per-frame cost and prints it, so the report can state the capture budget
## rather than a guess.
extends Node

var out_dir := "/tmp/hacking"
var started := 0
var frames := 0
var shots := 0
var timings: Dictionary = {}

var lab: Node3D
var player: ThirdPersonCharacter
var rig: HackerRig
var sight: CyberSight
var deck: CyberDeck


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2 and kv[0] == "out":
			out_dir = kv[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	started = Time.get_ticks_msec()
	lab = (load("res://scenes/hacking/hacking_lab.tscn") as PackedScene).instantiate() as Node3D
	lab.set("capture_mouse", false)
	add_child(lab)
	await _frames(4)
	player = lab.get("player")
	rig = lab.get("rig")
	sight = rig.sight
	deck = rig.deck
	# Stills, not an AI test: keep the WARDENs from calling the alarm, so each shot shows the thing
	# it is meant to show rather than a room washed red by a strobe.
	for enemy in lab.get("enemies"):
		enemy.calls_reinforcements = false
		enemy.suspicion = 0.0
		enemy.alerted = false
	await _run()
	print("CAPTURE shots=%d frames=%d avg_ms=%.1f" % [shots, frames, float(Time.get_ticks_msec() - started) / maxf(frames, 1)])
	get_tree().quit()


func _run() -> void:
	# 01 — the hall as the runner enters.
	_stand(Vector3(11.0, 0.2, 3.0), PI)
	await _frames(3)
	await _shot("01_lab_hall")

	# 02 — cyber sight up on a WARDEN: cages, lock-on wireframe, quickhack list, bandwidth bar.
	var enemy: LabEnemy = lab.get("enemies")[0]
	_aim_at(enemy.get_hack_target_position(), 4.2)
	sight.bandwidth = sight.bandwidth_max
	sight.set_active(true)
	await _frames(2)
	await _shot("02_cyber_sight_lock")

	# 03 — a short circuit landing: the arc burst and the stagger read.
	sight.select_index(0)
	sight.execute()
	await _frames(2)
	await _shot("03_short_circuit")
	sight.set_active(false)
	await _frames(4)

	# 04 — the deck's network view on the HUD.
	_stand(Vector3(12.0, 0.2, 6.0), PI)
	deck.deploy()
	await _frames(5)
	await _shot("04_deck_network")

	# 05 — deck panel detail: a node selected with route and risk.
	deck.cycle(0)
	await _frames(3)
	await _shot("05_deck_selection")

	# 06 — the CCTV feed from a camera we took.
	var cam1: SecurityCamera = lab.get("cameras")[0]
	cam1.hack_node.compromise()
	await _frames(4)
	rig.hud.open_feed(cam1)
	cam1.pan(-28.0, -6.0)
	await _frames(4)
	await _shot("06_cctv_feed")
	rig.hud.close_feed()
	deck.holster()
	await _frames(3)

	# 07 — the tablet, open on the map while the runner walks.
	_stand(Vector3(10.2, 0.2, 4.0), PI)
	rig.hud.open_tablet(player)
	rig.hud.tablet.add_waypoint_here()
	rig.hud.tablet.set_page(TabletUI.PAGE_MAP)
	await _frames(3)
	await _shot("07_tablet_map")
	rig.hud.tablet.set_page(TabletUI.PAGE_NET)
	await _frames(2)
	await _shot("08_tablet_network")
	rig.hud.close_tablet()
	await _frames(2)

	# 09 — the cloak: the shimmer at range and up close.
	rig.cloak.cooldown_left = 0.0
	sight.bandwidth = sight.bandwidth_max
	rig.cloak.raise()
	_stand(Vector3(9.6, 0.2, 8.2), PI)
	await _frames(2)
	await _shot("09_cloak_far")
	_stand(Vector3(9.6, 0.2, 10.4), PI)
	await _frames(3)
	await _shot("10_cloak_near")
	rig.cloak.lower(&"capture")

	# 11 — the satellite jam and the grid cut: the world consequences.
	var uplink: SatelliteUplink = lab.get("uplinks")[0]
	uplink.jam(60.0)
	await _frames(4)
	_aim_at(uplink.global_position + Vector3.UP * 2.2, 4.0)
	await _frames(3)
	await _shot("11_satellite_jammed")
	var blast: SecurityDoor = lab.get("doors")[1]
	blast.open(true)
	var grid: PowerGrid = lab.get("grids")[0]
	lab.get("cameras")[1].hack_node.compromise()
	grid.hack_node.compromise()
	await _frames(4)
	_stand(Vector3(15.0, 0.2, 9.0), PI * 0.75)
	await _frames(3)
	await _shot("12_grid_dark")

	# 13 — the debug draw of the whole network.
	rig.debug_overlay.toggle()
	await _frames(3)
	await _shot("13_network_debug")
	rig.debug_overlay.toggle()

	# 14 — the dagger drawn, and the backstab range on an unaware WARDEN.
	rig.dagger.draw()
	var third: LabEnemy = lab.get("enemies")[2]
	if third:
		_aim_at(third.global_position + Vector3.UP * 1.2, 2.6)
	await _frames(3)
	await _shot("14_dagger")


# --- helpers ------------------------------------------------------------------------------------

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
		frames += 1


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [out_dir, name]
	image.save_png(path)
	shots += 1
	print("SHOT %s %dx%d" % [path, image.get_width(), image.get_height()])


func _stand(at: Vector3, yaw: float) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(yaw, -0.12)
	player.model_root.rotation.y = yaw


func _aim_at(point: Vector3, back := 5.0) -> void:
	var flat := Vector3(0.0, 0.0, -1.0)
	player.global_position = Vector3(point.x, 0.2, point.z - back)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(PI, -0.1)
	for i in 4:
		await get_tree().physics_frame
		var camera := player.camera_rig.camera
		var to := point - camera.global_position
		var yaw := atan2(-to.x, -to.z)
		var pitch := -atan2(to.y, Vector2(to.x, to.z).length())
		player.camera_rig.snap_to(yaw, clampf(pitch, -0.9, 0.6))
		player.model_root.rotation.y = yaw
	await get_tree().physics_frame
