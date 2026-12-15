## One objective in the mission chain. Authored as a Resource so the level can be described in data
## and gameplay threads can drive it without touching the layout.
class_name LevelObjective
extends Resource

enum Kind { REACH, CLEARANCE, GATE, RETRIEVE, EXTRACT }

@export var id: StringName = &""
@export var title := ""
@export var kind: Kind = Kind.REACH
## World-space marker position.
@export var position := Vector3.ZERO
@export var radius := 5.0
## Objective ids that must be completed before this one activates.
@export var requires: Array[StringName] = []
## Clearance token this objective needs (a gate) or grants (a clearance pickup).
@export var clearance: StringName = &""
## Zone code shown in the HUD, e.g. "01 // DROP".
@export var zone := ""
