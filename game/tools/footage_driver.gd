## Records the opening as one continuous take for review footage: main menu, character select, the
## intro sequence (airship HUD, pan out, freefall, landing) and a scripted first traversal with the
## real controller. Runs inside the project so the take is real rendering, not a camera flythrough.
##
##   /Applications/Godot.app/Contents/MacOS/Godot --path game --resolution 1920x1080 \
##       --write-movie /tmp/opening.avi --fixed-fps 60 res://tools/footage_driver.tscn \
##       -- runner=sentinel [menu_frames=300] [select_frames=420] [traverse_frames=1200]
extends Node

const MENU := "res://scenes/ui/main_menu.tscn"
const SELECT := "res://scenes/ui/character_select.tscn"
const INTRO := "res://scenes/cinematic/intro_cinematic.tscn"

var opts := {}
var held: Dictionary = {}
var _runner := &"sentinel"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if opts.has("runner"):
		_runner = StringName(opts["runner"])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# project.godot's window size overrides beat the --resolution flag, so the recorded frame size is
	# set here or the take lands at 1600x900 no matter what the command line asks for.
	var size := Vector2i(int(opts.get("width", "1920")), int(opts.get("height", "1080")))
	DisplayServer.window_set_size(size)
	get_window().size = size
	print("[footage] window %s" % str(DisplayServer.window_get_size()))
	Game.select_character(_runner)
	Game.reset_intro()
	_run()


## Real mouse and keyboard input on the host must not steer a recording: only scripted actions pass.
func _input(event: InputEvent) -> void:
	if not event is InputEventAction:
		get_viewport().set_input_as_handled()


func _frames(count: int) -> void:
	for i in count:
		for action: StringName in held:
			Input.action_press(action)
		await get_tree().process_frame


func _tap(action: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


func _stage(label: String) -> void:
	print("[footage] %s  (frame %d)" % [label, Engine.get_frames_drawn()])


func _run() -> void:
	_stage("menu runner=%s" % _runner)
	var menu: Control = (load(MENU) as PackedScene).instantiate()
	add_child(menu)
	await _frames(int(opts.get("menu_frames", "330")))
	menu.queue_free()
	await _frames(2)

	_stage("character select")
	var select: Control = (load(SELECT) as PackedScene).instantiate()
	add_child(select)
	var target: CharacterDefinition = Game.selected
	await _frames(150)
	for definition in Game.characters:
		if definition.id == target.id:
			continue
		select.call(&"_select", definition)
		await _frames(140)
	select.call(&"_select", target)
	await _frames(int(opts.get("select_frames", "200")))
	select.queue_free()
	await _frames(2)

	_stage("intro")
	Game.select_character(_runner)
	var intro: Node3D = (load(INTRO) as PackedScene).instantiate()
	add_child(intro)
	await intro.finished
	_stage("landed")
	await _frames(40)

	_stage("traversal")
	var player: Node3D = intro.get(&"player")
	await _traverse(player)
	_stage("end")
	print("[footage] done at frame %d" % Engine.get_frames_drawn())
	get_tree().quit(0)


## A first run out of the landing zone: look around, then move, sprint, jump, fire and swing.
func _traverse(player: Node3D) -> void:
	var total := int(opts.get("traverse_frames", "1320"))
	held[&"look_right"] = true
	await _frames(50)
	held.clear()
	held[&"look_left"] = true
	await _frames(40)
	held.clear()
	held[&"move_forward"] = true
	held[&"look_right"] = true
	await _frames(60)
	held.erase(&"look_right")
	await _frames(90)
	held[&"sprint"] = true
	await _frames(200)
	_tap(&"jump")
	await _frames(120)
	held[&"move_left"] = true
	await _frames(60)
	held.erase(&"move_left")
	await _frames(60)
	if opts.has("safe"):
		# A runner whose definition carries no ranged weapon must not be asked to fire: the action
		# quits the process mid-take instead of failing softly.
		await _frames(150)
		held[&"look_left"] = true
		await _frames(50)
		held.erase(&"look_left")
		held.clear()
		await _frames(maxi(total - Engine.get_frames_drawn(), 60))
		return
	_tap(&"fire")
	await _frames(6)
	_tap(&"fire")
	await _frames(6)
	_tap(&"fire")
	await _frames(120)
	_tap(&"jump")
	await _frames(60)
	held[&"look_left"] = true
	await _frames(50)
	held.erase(&"look_left")
	_tap(&"melee")
	await _frames(120)
	held.clear()
	var spent := Engine.get_frames_drawn()
	await _frames(maxi(total - spent, 60))
	if player:
		print("[footage] traversal ended at %s" % player.global_position)
