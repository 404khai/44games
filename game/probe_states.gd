extends SceneTree
func _initialize() -> void:
	var res: Resource = load("res://scenes/characters/neuromancer_animation_tree.tres")
	var root := res.get("tree_root") as AnimationNodeStateMachine
	var names := root.get_node_list()
	print("STATES ", names.size())
	var t := []
	for n in names:
		if String(n).begins_with("tendril"):
			t.append(n)
	print("tendril: ", t)
	quit()
