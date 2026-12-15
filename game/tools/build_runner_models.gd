## Builds the model scene for the runner whose own animation set is still landing.
##
## Killshot is rigged on the shared SkeletonProfileHumanoid skeleton, so it runs on Sentinel's
## existing animation set: this tool copies that library, drops the tracks for bones
## the rig does not have (Sentinel's cape chains, which follow the cape and nothing else) and points
## the track paths at each runner's own skeleton. The state machine is shared as-is, so the
## animation interface (states, parameter paths, events) is the one the level, the controller and
## the combat layer already speak. When a runner's own set lands, point its CharacterDefinition at
## that scene and delete its generated one.
##
## Run: tools/run_tool.sh build_runner_models
##
## Outputs
##   assets/characters/<runner>/<runner>_animation_library.tres
##   scenes/characters/<runner>.tscn
extends RefCounted

const SOURCE_LIBRARY := "res://assets/characters/sentinel/animations/sentinel_animation_library.tres"
const SOURCE_TREE := "res://scenes/characters/sentinel_animation_tree.tres"
const MODEL_SCRIPT := "res://scripts/characters/sentinel_model.gd"

## Neuromancer is not here: his own set landed in scenes/characters/neuromancer.tscn, so the level
## and the cinematic load that scene instead of a generated one.
const RUNNERS := {
	&"killshot": "res://assets/characters/killshot/killshot.glb",
}


func run() -> int:
	var source: AnimationLibrary = load(SOURCE_LIBRARY)
	if source == null:
		printerr("runner models: cannot load %s" % SOURCE_LIBRARY)
		return 1
	for runner: StringName in RUNNERS:
		var code := _build(runner, RUNNERS[runner], source)
		if code != 0:
			return code
	return 0


func _build(runner: StringName, glb_path: String, source: AnimationLibrary) -> int:
	var packed_model: PackedScene = load(glb_path)
	if packed_model == null:
		printerr("runner models: cannot load %s" % glb_path)
		return 1
	var model := packed_model.instantiate()
	var skeleton := _skeleton(model)
	if skeleton == null:
		printerr("runner models: %s has no Skeleton3D" % glb_path)
		model.queue_free()
		return 1
	var bone_names := {}
	for i in skeleton.get_bone_count():
		bone_names[skeleton.get_bone_name(i)] = true
	var model_prefix := "Model/%s" % String(model.get_path_to(skeleton)).replace("Skeleton3D", "")
	var skeleton_path := "Model/%s" % String(model.get_path_to(skeleton))
	var library := _filtered_library(source, bone_names, skeleton_path)
	var library_path := "res://assets/characters/%s/%s_animation_library.tres" % [runner, runner]
	var err := ResourceSaver.save(library, library_path)
	if err != OK:
		printerr("runner models: cannot save %s (%d)" % [library_path, err])
		model.queue_free()
		return 1
	var scene_path := "res://scenes/characters/%s.tscn" % runner
	var scene_err := ResourceSaver.save(_scene(runner, packed_model, library_path), scene_path)
	model.queue_free()
	if scene_err != OK:
		printerr("runner models: cannot save %s (%d)" % [scene_path, scene_err])
		return 1
	print("runner models: %s -> %s (skeleton %s, %d bones)" % [runner, scene_path, skeleton_path,
			bone_names.size()])
	return 0


func _skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null


## Copies every clip, keeps the tracks this rig can play, and rewrites the track paths so they land
## on this runner's skeleton inside its own model scene.
func _filtered_library(source: AnimationLibrary, bones: Dictionary,
		skeleton_path: String) -> AnimationLibrary:
	var out := AnimationLibrary.new()
	for name: StringName in source.get_animation_list():
		var clip: Animation = source.get_animation(name).duplicate()
		for i in range(clip.get_track_count() - 1, -1, -1):
			var path := clip.track_get_path(i)
			var bone := String(path.get_concatenated_subnames())
			if not bones.has(bone):
				clip.remove_track(i)
				continue
			clip.track_set_path(i, NodePath("%s:%s" % [skeleton_path, bone]))
		# Method tracks (footstep, blade events) address the model root, not a bone: keep them.
		out.add_animation(name, clip)
	return out


func _scene(runner: StringName, model: PackedScene, library_path: String) -> PackedScene:
	var root := Node3D.new()
	root.name = String(runner).capitalize()
	root.set_script(load(MODEL_SCRIPT))

	var model_node := model.instantiate() as Node3D
	model_node.name = "Model"
	root.add_child(model_node)
	model_node.owner = root

	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	root.add_child(player)
	player.owner = root
	player.add_animation_library(&"", load(library_path))

	var tree := AnimationTree.new()
	tree.name = "AnimationTree"
	root.add_child(tree)
	tree.owner = root
	tree.tree_root = load(SOURCE_TREE)
	tree.anim_player = NodePath("../AnimationPlayer")
	tree.active = true

	var packed := PackedScene.new()
	if packed.pack(root) != OK:
		root.queue_free()
		return null
	root.queue_free()
	return packed
