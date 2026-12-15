## Killshot's animation brain.
##
## SentinelModel's rig plumbing — palette, foot plant, footstep and event signals — over Killshot's
## own blend tree instead of the shared state machine. His tree has none of the shared machine's
## parameter paths, so every write aimed at one is a no-op in SentinelModel, and the stance layer is
## driven by the controller's conditions through `killshot_animation_tree.gd`.
class_name KillshotModel
extends SentinelModel
