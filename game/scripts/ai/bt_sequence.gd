## Runs children in order; fails on the first failure, runs while a child runs.
class_name BtSequence
extends BtNode

var children: Array[BtNode] = []


func _init(nodes: Array = []) -> void:
	for node in nodes:
		children.append(node)


func tick(ctx: Dictionary) -> int:
	for child in children:
		var status := child.tick(ctx)
		if status != BehaviourTree.Status.SUCCESS:
			return status
	return BehaviourTree.Status.SUCCESS


func reset() -> void:
	for child in children:
		child.reset()
