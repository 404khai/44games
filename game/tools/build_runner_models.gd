## Builds the model scene for the runner whose own animation set is still landing.
##
## Killshot is rigged on the shared SkeletonProfileHumanoid skeleton, so he runs on Sentinel's
## existing animation set: this tool copies that library, drops the tracks for bones
## the rig does not have (Sentinel's cape chains, which follow the cape and nothing else) and points
## the track paths at each runner's own skeleton. The state machine is shared as-is, so the
## animation interface (states, parameter paths, events) is the one the level, the controller and
## the combat layer already speak. When a runner's own set lands, point its CharacterDefinition at
## that scene and delete its generated one.
##
## States the runner authors himself are not retargeted: `NATIVE` folds his own clip in under the
## name the shared tree asks for, which is how his crouch set (the rifle stays in his hands through a
## crouch, and Sentinel's sword does not) reaches the tree without an alias table papering over it.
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

## Clips the runner authored for **his own** body and kit, keyed by the name the shared state machine
## asks for. Sentinel's set cannot stand in for these: his crouch holds a sword, and these are the
## states where the hands matter most, so Killshot's rifle-carrying crouch is folded into the
## generated library under the tree's own names instead of being retargeted from Sentinel's. Adding a
## line here is how a runner's real clip replaces a retarget for one state.
const NATIVE := {
	&"killshot": {
		&"Sentinel_Crouch_Idle": &"KS_Loco_Crouch_Idle",
		&"Sentinel_Crouch_F": &"KS_Loco_Crouch_Walk",
		&"Sentinel_Crouch_B": &"KS_Loco_Crouch_Strafe_B",
		&"Sentinel_Crouch_L": &"KS_Loco_Crouch_Strafe_L",
		&"Sentinel_Crouch_R": &"KS_Loco_Crouch_Strafe_R",
		&"Sentinel_Crouch_FL": &"KS_Loco_Crouch_Strafe_FL",
		&"Sentinel_Crouch_FR": &"KS_Loco_Crouch_Strafe_FR",
		&"Sentinel_Crouch_BL": &"KS_Loco_Crouch_Strafe_BL",
		&"Sentinel_Crouch_BR": &"KS_Loco_Crouch_Strafe_BR",
		&"Sentinel_Crouch_Combat_Idle": &"KS_Loco_Crouch_Combat_Idle",
		&"Sentinel_Crouch_Combat_F": &"KS_Loco_Crouch_Combat_F",
		&"Sentinel_Crouch_Combat_B": &"KS_Loco_Crouch_Combat_B",
		&"Sentinel_Crouch_Combat_L": &"KS_Loco_Crouch_Combat_L",
		&"Sentinel_Crouch_Combat_R": &"KS_Loco_Crouch_Combat_R",
		&"Sentinel_Crouch_Turn_L": &"KS_Loco_Crouch_Turn_L",
		&"Sentinel_Crouch_Turn_R": &"KS_Loco_Crouch_Turn_R",
		&"Sentinel_Stand_To_Crouch": &"KS_Loco_Stand_To_Crouch",
		&"Sentinel_Crouch_To_Stand": &"KS_Loco_Crouch_To_Stand",
	},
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
	var native_err := _add_native(library, runner, model, bone_names, skeleton_path)
	if native_err != 0:
		model.queue_free()
		return native_err
	var library_path := "res://assets/characters/%s/%s_animation_library.tres" % [runner, runner]
	var err := ResourceSaver.save(library, library_path)
	if err != OK:
		printerr("runner models: cannot save %s (%d)" % [library_path, err])
		model.queue_free()
		return 1
	model.queue_free()
	var scene_path := "res://scenes/characters/%s.tscn" % runner
	if FileAccess.file_exists(scene_path):
		# The scene is authored ground once a runner has his own tree: rebuilding the library here
		# must not put the shared machine back over it, which is how his own tree got lost twice.
		print("runner models: %s -> %s (skeleton %s, %d bones; kept the scene it already had)"
				% [runner, library_path, skeleton_path, bone_names.size()])
		return 0
	var scene_err := ResourceSaver.save(_scene(runner, packed_model, library_path), scene_path)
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
		out.add_animation(name, _retargeted(source.get_animation(name), bones, skeleton_path))
	return out


## The runner's own clips for the states he authors himself, added under the names the shared state
## machine asks for. A clip named in `NATIVE` but missing from his `.glb` is a build failure: a silent
## fallback is what the alias table used to be, and it is what hid this gap for a whole pass.
func _add_native(library: AnimationLibrary, runner: StringName, model: Node, bones: Dictionary,
		skeleton_path: String) -> int:
	var mapping: Dictionary = NATIVE.get(runner, {})
	if mapping.is_empty():
		return 0
	var player: AnimationPlayer = null
	for child in model.find_children("*", "AnimationPlayer", true, false):
		player = child as AnimationPlayer
		break
	if player == null:
		printerr("runner models: %s has no AnimationPlayer to read its own clips from" % runner)
		return 1
	for tree_name: StringName in mapping:
		var own: StringName = mapping[tree_name]
		if not player.has_animation(own):
			printerr("runner models: %s has no clip %s for %s" % [runner, own, tree_name])
			return 1
		library.add_animation(tree_name, _retargeted(player.get_animation(own), bones, skeleton_path))
	print("runner models: %s keeps %d of his own clips (%s)" % [runner, mapping.size(),
			", ".join(PackedStringArray(mapping.values().map(func(v): return String(v))))])
	return 0


## One clip, rewritten for this rig. Method tracks (footstep, blade events) address the model root,
## not a bone, so they do not survive a retarget onto another skeleton.
func _retargeted(animation: Animation, bones: Dictionary, skeleton_path: String) -> Animation:
	var clip: Animation = animation.duplicate()
	for i in range(clip.get_track_count() - 1, -1, -1):
		var path: NodePath = clip.track_get_path(i)
		var bone := String(path.get_concatenated_subnames())
		if not bones.has(bone):
			clip.remove_track(i)
			continue
		clip.track_set_path(i, NodePath("%s:%s" % [skeleton_path, bone]))
	return clip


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
