## Runs children in order until one succeeds or runs: the "try these in order" node.
class_name BtSelector
extends BtNode

var children: Array[BtNode] = []


func _init(nodes: Array = []) -> void:
	for node in nodes:
		children.append(node)


func tick(ctx: Dictionary) -> int:
	for child in children:
		var status := child.tick(ctx)
		if status != BehaviourTree.Status.FAILURE:
			return status
	return BehaviourTree.Status.FAILURE


func reset() -> void:
	for child in children:
		child.reset()
