## Standalone island exterior: terrain, planting, the exterior set dressing and the facility shell,
## without the player. Used for art review, frame measurements and the smoke suite. The facility is
## here because it is the landmark the last stretch of the approach reads against: a review frame
## of that vista without the building cannot show whether it reads through the haze.
extends Node3D

@export var with_facility := true

var terrain: IslandTerrain
var hooks: Dictionary = {}


func _ready() -> void:
	terrain = LevelParts.make_terrain(self)
	hooks = LevelParts.make_exterior(self, terrain)
	if with_facility:
		var facility := LevelParts.make_facility(self)
		for key in facility:
			if not hooks.has(key):
				hooks[key] = facility[key]
	LevelParts.make_vegetation(self, terrain)
	LevelParts.tune_environment(self)
