## Keeps a runner animating when its exported library lags the shared state machine.
##
## A state machine names clips; a library that has been rebuilt can drop a few. A blend point whose
## clip is missing has nothing to play, which reads as a limb freezing mid-step. Rather than let that
## through, each missing clip is filled with a copy of the nearest clip the library does carry, so the
## pose stays plausible until the export catches up. The alias tables live with each runner's model;
## delete a line when its export carries the real clip.
class_name AnimationClipFill
extends RefCounted


## Fills every clip the tree names that the player's default library lacks, using `aliases`
## (missing -> stand-in). Returns the clip names that were filled, so a caller can log or test them.
static func fill(player: AnimationPlayer, tree: AnimationTree, aliases: Dictionary) -> Array[StringName]:
	var filled: Array[StringName] = []
	if player == null or tree == null or tree.tree_root == null:
		return filled
	var library := player.get_animation_library(&"")
	if library == null:
		return filled
	var wanted: Array[StringName] = []
	clips(tree.tree_root, wanted)
	for clip in wanted:
		if library.has_animation(clip):
			continue
		var stand_in: StringName = aliases.get(clip, &"")
		if stand_in == &"" or not library.has_animation(stand_in):
			continue
		library.add_animation(clip, library.get_animation(stand_in).duplicate())
		filled.append(clip)
	return filled


## Every clip name the state machine can ask for, through blend spaces and nested trees.
static func clips(node: AnimationNode, out: Array[StringName]) -> void:
	if node == null:
		return
	if node is AnimationNodeAnimation:
		out.append((node as AnimationNodeAnimation).animation)
	elif node is AnimationNodeStateMachine:
		var machine := node as AnimationNodeStateMachine
		for name in machine.get_node_list():
			clips(machine.get_node(name), out)
	elif node is AnimationNodeBlendSpace1D:
		var space := node as AnimationNodeBlendSpace1D
		for i in space.get_blend_point_count():
			clips(space.get_blend_point_node(i), out)
	elif node is AnimationNodeBlendSpace2D:
		var space := node as AnimationNodeBlendSpace2D
		for i in space.get_blend_point_count():
			clips(space.get_blend_point_node(i), out)
	elif node is AnimationNodeBlendTree:
		var tree := node as AnimationNodeBlendTree
		for name in tree.get_node_list():
			if name != &"output":
				clips(tree.get_node(name), out)
