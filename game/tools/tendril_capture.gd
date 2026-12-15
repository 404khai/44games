## Capture harness for the tendril lash: fires the attack on a known tick from a side camera and
## writes a frame sequence, printing the ability's state each frame so a reviewer can line the frames
## up with the beat.
##
##	godot --path game --resolution 1280x720 res://tools/tendril_capture.tscn -- \
##	    out=/tmp/tnd every=1 frames=90 at=6 target=near view=side
##
## `target` is a station from `tendril_lab.gd` (near, pair, mid, far, covered, shielded).
## `view` is side, behind or wide.
extends Node

var opts := {}
var lab: Node3D
var player: ThirdPersonCharacter
var lash: TendrilLash
var camera: Camera3D
var shot := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	lab = (load("res://scenes/test/tendril_lab.tscn") as PackedScene).instantiate() as Node3D
	lab.set("capture_mouse", false)
	add_child(lab)
	await get_tree().process_frame
	player = lab.get("player")
	lash = lab.get("tendril")
	_build_camera()
	await _physics(30)
	await _run()


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "CaptureCamera"
	camera.fov = 58.0
	add_child(camera)
	var view := String(opts.get("view", "side"))
	match view:
		"behind":
			camera.position = Vector3(0.7, 2.2, 2.4)
			camera.look_at(Vector3(0.2, 1.05, -2.6))
		"wide":
			camera.position = Vector3(-3.6, 2.15, 1.6)
			camera.look_at(Vector3(0.15, 1.05, -2.4))
		_:
			camera.position = Vector3(-2.9, 1.75, -1.4)
			camera.look_at(Vector3(0.25, 1.05, -2.2))
	camera.make_current()


func _run() -> void:
	# Software rendering is slow enough that one rendered frame can swallow eight physics ticks, and
	# the cable only exists for a few of them. Capping the engine to one physics step per frame makes
	# every captured frame a step of the attack, at the cost of wall-clock time.
	Engine.max_physics_steps_per_frame = 1
	var frames := int(opts.get("frames", "90"))
	var every := int(opts.get("every", "1"))
	var fire_at := int(opts.get("at", "6"))
	var out := String(opts.get("out", "/tmp/tendril-capture"))
	DirAccess.make_dir_recursive_absolute(out)
	var started := Engine.get_physics_frames()
	var phase := -1
	var fired_once := false
	for frame in frames:
		var tick := Engine.get_physics_frames() - started
		if tick >= fire_at and not fired_once:
			fired_once = true
			var target := StringName(opts.get("target", "near"))
			var fired: bool = bool(lab.call("attack", target))
			print("fire at tick %d -> %s" % [tick, fired])
		await get_tree().process_frame
		if lash.phase != phase:
			phase = lash.phase
			print("  t%d phase %d  cooldown %.1f  bandwidth %.0f"
					% [tick, phase, lash.cooldown_left(), lab.get("rig").sight.bandwidth])
		if frame % every == 0:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/f%04d.png" % [out, shot])
			shot += 1
	print("wrote %d frames to %s" % [shot, out])
	get_tree().quit()


func _physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
