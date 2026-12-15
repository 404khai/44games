## Records the loop as frames: the shell, the select, the drop, the level, the mission beats and the
## results screen, each stage driven through its real scene and captured from the real renderer.
##
##   godot --path game --resolution 1280x720 res://tools/flow_capture.tscn -- \
##       out=/abs/dir [runner=neuromancer] [frames=18] [only=menu,select,intro,level,results]
##
## Frames land as <out>/<stage>-####.png; ffmpeg turns them into a clip. Software Vulkan renders
## roughly one frame a second at 720p, which is why the shot list is short and hand-picked.
extends Node3D

const MENU := "res://scenes/ui/main_menu.tscn"
const SELECT := "res://scenes/ui/character_select.tscn"
const INTRO := "res://scenes/cinematic/intro_cinematic.tscn"
const CAMPAIGN := "res://scenes/levels/campaign.tscn"
const RESULTS := "res://scenes/ui/mission_results.tscn"

var out_dir := "user://flow_capture"
var runner := &"neuromancer"
var frames := 18
var only: PackedStringArray = []
var shot := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := String(arg).split("=", true, 1)
		var key := kv[0].trim_prefix("--")
		var value := kv[1] if kv.size() > 1 else "1"
		match key:
			"out":
				out_dir = value
			"runner":
				runner = StringName(value)
			"frames":
				frames = int(value)
			"only":
				only = value.split(",", false)
	DirAccess.make_dir_recursive_absolute(out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	run.call_deferred()


func run() -> void:
	Game.select_character(runner)
	ScreenNav.last_result = _sample_result()
	if _wanted("menu"):
		await _stage(MENU, "menu", frames)
	if _wanted("select"):
		await _stage(SELECT, "select", frames, func(stage: Node) -> void:
			stage.call(&"_preview", Game.selected, false))
	if _wanted("intro"):
		await _intro()
	if _wanted("level"):
		await _level()
	if _wanted("results"):
		await _stage(RESULTS, "results", frames)
	print("flow capture: %d frames in %s" % [shot, out_dir])
	get_tree().quit()


func _wanted(stage: String) -> bool:
	return only.is_empty() or only.has(stage)


func _stage(path: String, name: String, count: int, setup := Callable()) -> void:
	var scene := (load(path) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	if setup.is_valid():
		setup.call(scene)
	for i in count:
		await get_tree().process_frame
		await _save(name)
	# Each stage gets the frame to itself: a lingering Control would cover the next stage's render.
	remove_child(scene)
	scene.queue_free()
	await get_tree().process_frame


func _intro() -> void:
	var intro := (load(INTRO) as PackedScene).instantiate() as IntroCinematic
	# The reel stays in the cinematic: it must not hand the run to the level mid-capture.
	intro.hold_after_landing = true
	intro.replay = true
	add_child(intro)
	await get_tree().process_frame
	# Land the film on the fall itself: the bay walk-in is not the point of the reel.
	intro.bay_intro_seconds = 0.4
	intro.set_physics_process(false)
	intro.replay = true
	for i in 8:
		intro.advance(0.05)
		await get_tree().process_frame
	intro.trigger_jump()
	for i in 10:
		intro.advance(0.35)
		await get_tree().process_frame
	for i in frames:
		intro.advance(0.8)
		await get_tree().process_frame
		await _save("intro")
	intro.trigger_flare()
	for i in frames:
		intro.advance(0.4)
		await get_tree().process_frame
		await _save("intro-flare")
	intro.set_process(false)
	remove_child(intro)
	intro.queue_free()


func _level() -> void:
	var level := (load(CAMPAIGN) as PackedScene).instantiate() as CampaignLevel
	add_child(level)
	await get_tree().process_frame
	var direct := level.mission()
	for i in frames:
		await get_tree().process_frame
		await _save("level-drop")
	# The atrium fight: stand the runner in it with the wardens on their posts.
	level.player.global_position = level.spawn_point("facility_l0")
	level.player.camera_rig.snap_to(0.4, deg_to_rad(-6.0))
	level.player.reset_physics_interpolation()
	for i in frames:
		await get_tree().process_frame
		await _save("level-fight")
	# The deck: the netrunner reads the network from the corridor.
	var rig := level.player.get_node_or_null(^"HackingRig") as HackerRig
	if rig:
		rig.deck.deploy()
		for i in 12:
			await get_tree().process_frame
			await _save("level-deck")
		rig.deck.holster()
	# The charge: lift it in the boiler deck and hold the pad.
	if direct:
		direct.debug_force_objective(&"retrieve_bomb", MissionState.State.ACTIVE)
	director_move(level, "bomb")
	var bomb := level.charge()
	if bomb:
		# Stand back from the cradle so the frame shows the lift, not the inside of the charge.
		_stand_off(level, bomb.global_position, 2.6)
	await get_tree().physics_frame
	if bomb:
		direct.interact_with(bomb)
		for i in frames:
			await get_tree().process_frame
			await _save("level-carry")
	var zone := level.extraction_zone()
	if zone and direct:
		zone.hold_seconds = 0.5
		level.player.global_position = zone.global_position + Vector3(0.0, 1.2, 0.0)
		level.player.reset_physics_interpolation()
		# On the pad, camera high: the hold ring, the runner and the deck read in one frame.
		level.player.camera_rig.snap_to(level.player.rotation.y, deg_to_rad(-38.0))
		for i in 10:
			await get_tree().process_frame
			await _save("level-extract")
	if direct:
		ScreenNav.last_result = level.result_payload(direct.mission_stats())
	remove_child(level)
	level.queue_free()


## Puts the runner a few metres from a beat, looking at it, and settles the shoulder camera there.
func _stand_off(level: CampaignLevel, point: Vector3, metres: float) -> void:
	var player := level.player
	var yaw := atan2(player.global_position.x - point.x, player.global_position.z - point.z)
	player.rotation.y = yaw
	player.global_position = point + Vector3(sin(yaw), 0.0, cos(yaw)) * metres + Vector3(0.0, 1.1, 0.0)
	player.reset_physics_interpolation()
	player.camera_rig.snap_to(player.rotation.y, deg_to_rad(-8.0))


func director_move(level: CampaignLevel, key: String) -> void:
	level.player.global_position = level.spawn_point(key)
	level.player.reset_physics_interpolation()


func _sample_result() -> Dictionary:
	return {
		"mission": "DROP 01",
		"outcome": "extraction complete",
		"time": 742.0,
		"objectives": [8, 8],
		"hostiles": 9,
		"accuracy": 0.41,
		"headshots": 2,
		"collectibles": [3, 4],
		"medkits": [2, 2],
		"damage": 118,
		"rank": "A",
	}


func _save(stage: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null:
		return
	image.save_png("%s/%s-%04d.png" % [out_dir, stage, shot])
	shot += 1
