## Data that makes one WARDEN archetype fight differently: role, weapon, plating, senses, reaction,
## accuracy and the range band it wants to hold. Difficulty comes from mixing archetypes, not from
## inflating health.
class_name EnemyArchetype
extends Resource

enum Role { SKIRMISHER, ANCHOR, MARKSMAN, OFFICER }

@export var id: StringName = &"scout"
@export var display_name := "SCOUT"
@export var callsign := "WN-01"
@export var role := Role.SKIRMISHER
@export var model_scene: PackedScene
@export var weapon: WeaponDefinition
@export_group("Survivability")
@export var max_health := 100.0
@export var plate_health := 55.0
@export var plate_bones: PackedStringArray = ["head", "chest", "pauldron_l", "pauldron_r"]
@export_group("Movement")
@export var stand_height := 1.88
@export var walk_speed := 2.3
@export var run_speed := 4.8
@export_group("Weapon behaviour")
@export var preferred_range := 13.0
@export var min_range := 5.0
@export var max_range := 30.0
@export var reaction_time := 0.35
@export var accuracy_degrees := 3.2
@export_group("Senses")
@export var view_distance := 38.0
@export var view_angle_degrees := 82.0
@export var hearing_radius := 26.0
@export var awareness_gain := 1.25
@export_group("Behaviour")
## Seconds a tactic may run before the brain reassesses; the stuck watchdog for tests and play.
@export var state_timeout := 7.0
@export_group("Identity")
@export var has_id_chip := false
@export var chip_id: StringName = &"captain"
@export var accent_color := Color("#ff2a3d")
@export_group("Ammunition")
## What a gunshot kill can shake loose: the reserve the magazine feeds, the rounds it carries and
## how often it drops at all. Empty ammo_drop_type means this WARDEN never drops ammunition.
@export var ammo_drop_type: StringName = &""
@export var ammo_drop_rounds := 0
@export var ammo_drop_chance := 0.0
@export var bark_lines: PackedStringArray = PackedStringArray([
	"CONTACT",
	"MOVING",
	"SUPPRESSING",
])
