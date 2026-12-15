## Standalone island exterior: terrain, planting and the exterior set dressing, without the facility
## or the player. Used for art review, frame measurements and the smoke suite.
extends Node3D

var terrain: IslandTerrain
var hooks: Dictionary = {}


func _ready() -> void:
	terrain = LevelParts.make_terrain(self)
	hooks = LevelParts.make_exterior(self, terrain)
	LevelParts.make_vegetation(self, terrain)
	LevelParts.tune_environment(self)
