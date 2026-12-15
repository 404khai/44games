## Renders a scene to PNG (needs a real window, not --headless). Used for screenshots and
## short scripted gameplay recordings.
## godot --path game --resolution 1920x1080 res://tools/capture.tscn -- scene=res://... out=/abs/shot.png
##   [frames=90] [preset=0] [at=x,y,z] [yaw=deg] [pitch=deg] [runner=sentinel] [focus=NodeName]
##   [actions="10:press:move_forward;40:tap:jump"] (keyed on physics ticks) [record=/abs/dir] [every=2] [length=180] [until_tick=480] [trace=1] [pause=1]
extends Node

var opts := {}
## Held actions are re-asserted every frame: an unfocused window releases input on focus loss.
var held: Dictionary = {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if opts.has("runner"):
		Game.select_character(StringName(opts.runner))
	var scene: Node = (load(opts.scene) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame
	var player: ThirdPersonCharacter = scene.get(&"player") if &"player" in scene else null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if opts.has("preset") and scene.has_method(&"apply_preset"):
		scene.call(&"apply_preset", int(opts.preset))
	if player and opts.has("at"):
		var p: PackedFloat64Array = opts.at.split_floats(",")
		player.global_position = Vector3(p[0], p[1], p[2])
		var yaw := deg_to_rad(float(opts.get("yaw", "0")))
		player.model_root.rotation.y = yaw
		player.camera_rig.snap_to(yaw, deg_to_rad(float(opts.get("pitch", "-7"))))
		player.reset_physics_interpolation()
	if opts.has("focus"):
		var target := scene.find_child(opts.focus, true, false) as Control
		if target:
			target.grab_focus()
	var actions := _parse_actions(opts.get("actions", ""))
	var length := int(opts.get("length", opts.get("frames", "90")))
	var every := int(opts.get("every", "2"))
	var shot := 0
	var start_tick := Engine.get_physics_frames()
	var fired := 0
	for frame in length:
		var tick := Engine.get_physics_frames() - start_tick
		if opts.has("until_tick") and tick >= int(opts.until_tick):
			break
		while fired < actions.size() and actions[fired][0] <= tick:
			_action(actions[fired][2], actions[fired][1])
			fired += 1
		for action: StringName in held:
			Input.action_press(action)
		if opts.has("trace") and player and frame % 10 == 0:
			print("tick %d  pos %s  state %s" % [tick, player.global_position, player.state])
		await get_tree().process_frame
		if opts.has("record") and frame % every == 0:
			await RenderingServer.frame_post_draw
			_save("%s/f%04d.png" % [opts.record, shot])
			shot += 1
	if opts.has("pause"):
		var pause := scene.get_node_or_null(^"PauseMenu")
		if pause:
			pause.call(&"open")
		for i in 10:
			await get_tree().process_frame
	if opts.has("out"):
		await RenderingServer.frame_post_draw
		_save(opts.out)
	get_tree().quit()


## Real mouse/keyboard input on the host machine must not steer a capture: only the scripted
## InputEventActions get through.
func _input(event: InputEvent) -> void:
	if not event is InputEventAction:
		get_viewport().set_input_as_handled()


func _save(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img.get_width() > 1920:
		img.resize(1920, int(1920.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
	img.save_png(path)


func _parse_actions(spec: String) -> Array:
	var out := []
	for item in spec.split(";", false):
		var parts := item.split(":")
		out.append([int(parts[0]), parts[1], StringName(parts[2])])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


func _action(action: StringName, mode: String) -> void:
	if mode == "press":
		held[action] = true
	elif mode == "release":
		held.erase(action)
	if mode == "press" or mode == "tap":
		var e := InputEventAction.new()
		e.action = action
		e.pressed = true
		e.strength = 1.0
		Input.parse_input_event(e)
	if mode == "release" or mode == "tap":
		var r := InputEventAction.new()
		r.action = action
		r.pressed = false
		Input.parse_input_event(r)
