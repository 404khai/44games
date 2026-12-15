## A leaf that does something and reports SUCCESS / FAILURE / RUNNING.
class_name BtAction
extends BtNode

var run: Callable


func _init(fn: Callable) -> void:
	run = fn


func tick(ctx: Dictionary) -> int:
	if run.is_valid():
		return int(run.call(ctx))
	return BehaviourTree.Status.FAILURE
