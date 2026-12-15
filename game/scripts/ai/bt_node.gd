## Small behaviour-tree primitives. Conditions and actions are Callables returning one of
## BehaviourTree.Status, so each archetype can compose its own readable tree in enemy_brain.gd.
class_name BtNode
extends RefCounted

func tick(_ctx: Dictionary) -> int:
	return BehaviourTree.Status.FAILURE

func reset() -> void:
	pass
