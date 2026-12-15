## Tuning for carrying a heavy objective in both hands: attach pose, movement and camera cost,
## and the struggle rule that shakes it loose under fire.
class_name CarryProfile
extends Resource

@export var item_id: StringName = &"bomb"
@export var display_name := "BREACH CHARGE"
@export_group("Attach")
## Bone the charge rides when the runner holds it one-handed; empty uses the model root.
@export var hand_bone := "RightHand"
## Offset and rotation when held in both hands (model space).
@export var hold_offset := Vector3(0.0, 1.08, -0.5)
@export var hold_rotation := Vector3(-12.0, 0.0, 0.0)
## Offset and rotation when slung on the back for a one-handed grip.
@export var back_offset := Vector3(0.0, 1.2, 0.34)
@export var back_rotation := Vector3(0.0, 0.0, 88.0)
@export_group("Penalties")
@export var walk_multiplier := 0.9
@export var run_multiplier := 0.72
@export var sprint_multiplier := 0.55
@export var crouch_multiplier := 0.95
@export var aim_multiplier := 0.85
@export var camera_distance_bonus := 0.45
@export var camera_fov_offset := -5.0
@export var sway_strength := 1.8
@export_group("Hands")
@export var two_handed := true
## Weapon family that allows a one-handed grip; matched inside the runner's weapon names.
@export var sidearm_family := "SIDEARM"
@export_group("Struggle")
## A single hit at or above this damage can shake the charge loose.
@export var struggle_drop_damage := 30.0
@export_range(0.0, 1.0) var struggle_drop_chance := 0.15


## True when this runner keeps a hand free: the charge goes on the back and the sidearm works.
func allows_sidearm(definition: CharacterDefinition) -> bool:
	if definition == null or sidearm_family == "":
		return false
	for weapon in definition.weapons:
		if weapon.to_upper().contains(sidearm_family.to_upper()):
			return true
	return false
