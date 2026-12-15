## Data that plugs a playable runner (Killshot, Sentinel, ...) into the shared controller.
## The controller is character-agnostic: everything character-specific lives here.
class_name CharacterDefinition
extends Resource

@export var id: StringName = &""
@export var display_name := ""
@export var designation := ""
@export_multiline var tagline := ""
@export var role := ""
@export var weapons: PackedStringArray = []
@export_group("Palette")
@export var primary_color := Color("#b3121f")
@export var secondary_color := Color("#222428")
@export var accent_color := Color("#c8ff1e")
@export_group("Model")
## Visual scene: root Node3D, origin at the feet, facing -Z. May contain an AnimationTree named
## "AnimationTree" and a Skeleton3D using SkeletonProfileHumanoid bone names.
## Leave empty to use the graybox placeholder tinted with the palette above.
@export var model_scene: PackedScene
@export var model_scale := 1.0
@export_group("Movement")
## Optional movement tuning override. Empty means the shared `movement/default_tuning.tres`.
@export var tuning: MovementTuning
## Thruster tier: HEAVY for Killshot (heavier, shorter), LIGHT for the Neuromancer (higher).
@export var thruster_tier := MovementTuning.ThrusterTier.STANDARD
@export_group("Locomotion")
@export var walk_speed := 1.9
@export var run_speed := 4.4
@export var sprint_speed := 7.0
@export var crouch_speed := 1.8
@export var aim_speed := 2.6
@export var jump_velocity := 5.0
@export var capsule_radius := 0.35
@export var stand_height := 1.85
@export var crouch_height := 1.15
@export_group("Stats (menu display, 0-1)")
@export_range(0.0, 1.0) var stat_mobility := 0.5
@export_range(0.0, 1.0) var stat_armor := 0.5
@export_range(0.0, 1.0) var stat_range := 0.5
