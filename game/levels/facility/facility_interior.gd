## Standalone facility interior: all four levels, the stair core and the shaft, without terrain.
## Used for art review, frame measurements and the smoke suite.
extends Node3D

var hooks: Dictionary = {}


func _ready() -> void:
	LevelParts.tune_environment(self, true)
	hooks = LevelParts.make_facility(self)
