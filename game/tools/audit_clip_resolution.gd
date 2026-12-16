## Every clip a runner's graph can ask for, resolved against the library that runner actually plays.
##
## The suites check that states are *reachable*; this checks that reaching them produces a clip. A
## missing clip is filled by `AnimationClipFill` with a stand-in, which looks like a limb freezing
## mid-step rather than like an error, so it has to be swept rather than sampled.
##
## Run: godot --headless --path game --script res://tools/audit_clip_resolution.gd
extends SceneTree

const RUNNERS := {
	&"sentinel": ["res://scenes/characters/sentinel_animation_tree.tres",
			"res://assets/characters/sentinel/animations/sentinel_animation_library.tres"],
	&"neuromancer": ["res://scenes/characters/neuromancer_animation_tree.tres",
			"res://assets/characters/neuromancer/animations/neuromancer_animation_library.tres"],
	&"killshot": ["res://scenes/characters/killshot_animation_tree.tres",
			"res://characters/killshot/killshot_clips.tres"],
}


func _initialize() -> void:
	var failures := 0
	for runner: StringName in RUNNERS:
		var tree_path: String = RUNNERS[runner][0]
		var lib_path: String = RUNNERS[runner][1]
		failures += _sweep(String(runner), tree_path, lib_path)
	for arch: String in ["scout", "gunner", "marksman", "id_officer"]:
		failures += _sweep(arch,
				"res://scenes/enemies/%s_animation_tree.tres" % arch,
				"res://assets/characters/enemies/%s/animations/%s_animation_library.tres" % [arch, arch])
	if failures == 0:
		print("clip resolution: every clip in every graph resolves")
	else:
		printerr("clip resolution: %d unresolved" % failures)
	quit(1 if failures > 0 else 0)


func _sweep(runner: String, tree_path: String, lib_path: String) -> int:
	var tree: AnimationNode = load(tree_path)
	var library: AnimationLibrary = load(lib_path)
	if tree == null or library == null:
		printerr("  %s: could not load %s or %s" % [runner, tree_path, lib_path])
		return 1
	var wanted: Array[StringName] = []
	AnimationClipFill.clips(tree, wanted)
	var missing: Array[String] = []
	for clip: StringName in wanted:
		if not library.has_animation(clip):
			missing.append(String(clip))
	print("  %-12s %3d clips asked for, %d missing" % [runner, wanted.size(), missing.size()])
	for clip: String in missing:
		printerr("      missing: %s" % clip)
	return missing.size()
