## An area a level can drop in: the first time the runner walks in, its director starts the fight.
class_name EncounterArea
extends Area3D

signal entered(area: EncounterArea)

@export var director: SpawnDirector
@export var trigger_radius := 12.0
@export var one_shot := true

var _fired := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = CombatTeam.LAYER_PLAYER
	monitoring = true
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _fired and one_shot:
		return
	if not body.is_in_group(&"player"):
		return
	_fired = true
	entered.emit(self)
	if director:
		director.start_encounter()
