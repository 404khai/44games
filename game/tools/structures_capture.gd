## Art-directed stills of a structure showcase: named camera views, rendered with the level's own
## lighting preset on whatever renderer the machine has (software Vulkan here).
##
##   Godot --path game --resolution 1600x900 res://tools/structures_capture.tscn -- \
##       scene=res://levels/structures/oil_platform.tscn out=/tmp/views views=all
##   ... views=hero,deck,interior
extends Node3D

## Per-level viewpoints: name -> [eye: Vector3, target: Vector3, fov].
const VIEWS := {
	"oil_platform": {
		"hero": [Vector3(-8.0, 11.0, -16.0), Vector3(14.0, 4.0, 12.0), 52.0],
		"deck": [Vector3(6.0, 2.6, -7.0), Vector3(14.0, 2.0, 10.0), 74.0],
		"interior": [Vector3(7.0, 1.7, 11.2), Vector3(10.0, 1.6, 6.0), 80.0],
		"topside": [Vector3(22.5, 6.2, 6.0), Vector3(16.0, 4.0, 16.0), 70.0],
	},
	"derelict_tower": {
		"hero": [Vector3(-11.0, 7.0, -11.0), Vector3(10.0, 6.0, 10.0), 60.0],
		"deck": [Vector3(15.0, 2.4, 16.0), Vector3(6.0, 2.0, 4.0), 76.0],
		"interior": [Vector3(14.0, 4.0, 10.0), Vector3(6.0, 3.8, 8.0), 78.0],
		"roof": [Vector3(2.0, 13.4, 2.0), Vector3(12.0, 11.0, 12.0), 68.0],
	},
	"facility_tower": {
		"hero": [Vector3(-10.0, 9.0, -10.0), Vector3(12.0, 5.0, 10.0), 60.0],
		"deck": [Vector3(12.0, 2.0, 16.0), Vector3(8.0, 1.8, 4.0), 76.0],
		"interior": [Vector3(5.0, 2.4, 13.6), Vector3(14.0, 2.6, 5.0), 80.0],
		"upper": [Vector3(3.0, 7.0, 3.0), Vector3(14.0, 6.0, 12.0), 72.0],
		"spark": [Vector3(12.0, 1.9, 12.2), Vector3(16.9, 1.3, 8.4), 72.0],
		"spark_wide": [Vector3(4.0, 2.4, 16.0), Vector3(16.9, 1.6, 8.4), 68.0],
	},
	"future_structures": {
		"hero": [Vector3(-16.0, 15.0, 40.0), Vector3(16.0, 6.0, 8.0), 52.0],
		"deck": [Vector3(12.0, 2.2, 21.0), Vector3(12.0, 2.0, 6.0), 76.0],
		"interior": [Vector3(13.0, 2.0, 14.0), Vector3(9.0, 1.8, 5.0), 80.0],
		"sky": [Vector3(4.0, 7.0, 12.0), Vector3(28.0, 5.0, 4.0), 66.0],
	},
}

var opts := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var path := String(opts.get("scene", "res://levels/structures/oil_platform.tscn"))
	var out := String(opts.get("out", "/tmp/views"))
	var wanted := String(opts.get("views", "all"))
	var settle := int(opts.get("settle", "10"))
	var level := path.get_file().get_basename()
	var scene := (load(path) as PackedScene).instantiate()
	add_child(scene)
	# After the level's own _ready: the showcase applies its start preset there, so forcing one
	# before the node enters the tree is silently overridden.
	if scene.has_method(&"apply_preset") and opts.has("preset"):
		scene.call(&"apply_preset", int(opts["preset"]))
	for node in scene.find_children("*", "RunnerHud", true, false):
		(node as CanvasItem).visible = false
	for node in scene.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false
	var camera := Camera3D.new()
	camera.name = "CaptureCamera"
	camera.near = 0.05
	camera.far = 900.0
	add_child(camera)
	camera.make_current()
	DirAccess.make_dir_recursive_absolute(out)
	var table: Dictionary = VIEWS.get(level, {})
	var names: Array = []
	if wanted == "all":
		names = table.keys()
	else:
		for name in wanted.split(","):
			names.append(name.strip_edges())
	for name in names:
		var spec: Array = table.get(name, [])
		if spec.is_empty():
			push_warning("no view %s for %s" % [name, level])
			continue
		camera.global_position = spec[0]
		camera.look_at(spec[1], Vector3.UP)
		camera.fov = spec[2]
		var spark := opts.has("spark")
		for i in settle:
			if spark and scene.get(&"sparks") != null:
				(scene.sparks as SparkSpawner).fire_all()
			await RenderingServer.frame_post_draw
		# Software rendering draws about two frames a second and an arc decays on frame delta, so a
		# burst is gone before its own frame is drawn. Fire, then freeze the emitters, so the still
		# shows the burst a player sees at 60 Hz.
		if spark and scene.get(&"sparks") != null:
			(scene.sparks as SparkSpawner).fire_all()
			var live := 0
			for prop in (scene.sparks as SparkSpawner).props:
				for emitter in (prop as SparkProp).emitters:
					(emitter as SparkEmitter).set_process(false)
					live += (emitter as SparkEmitter).live_arcs()
			print("live arcs: %d" % live)
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var file := "%s/%s_%s.png" % [out, level, name]
		image.save_png(file)
		print("captured " + file)
	get_tree().quit()
