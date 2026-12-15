## A leaf that asks a yes/no question about the world (gate for a branch).
class_name BtCondition
extends BtNode

var check: Callable


func _init(fn: Callable) -> void:
	check = fn


func tick(_ctx: Dictionary) -> int:
	if check.is_valid() and bool(check.call()):
		return BehaviourTree.Status.SUCCESS
	return BehaviourTree.Status.FAILURE
