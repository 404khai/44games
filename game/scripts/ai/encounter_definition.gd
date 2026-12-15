## An encounter: the budget, the wave table and the archetype mixes that stand in for difficulty.
## Difficulty is a mix (more marksmen, an officer with relief, a gunner anchor), never bonus health.
class_name EncounterDefinition
extends Resource

## Each wave: {"archetype": EnemyArchetype, "count": int, "cost": int, "delay": float}
@export var id: StringName = &"warden-room"
@export var display_name := "WARDEN SECTOR"
@export var budget := 8
@export var max_alive := 5
@export var reinforcement_budget := 3
@export var waves: Array[Dictionary] = []
## The same encounter pushed harder: more marksmen and a second gunner, still 100% health bars.
@export var hard_waves: Array[Dictionary] = []
@export var reinforcements: Array[Dictionary] = []


func wave_count(mix: int) -> int:
	return waves_for(mix).size()


## Wave table for a difficulty index: 0 = standard mix, 1 = hard mix (falls back to standard).
func waves_for(mix: int) -> Array[Dictionary]:
	if mix > 0 and not hard_waves.is_empty():
		return hard_waves
	return waves


func reinforcement_budget_for(mix: int) -> int:
	return reinforcement_budget + (1 if mix > 0 else 0)


func label_for(mix: int) -> String:
	return "%s // %s" % [display_name, "HARD MIX" if mix > 0 else "STANDARD MIX"]


func cost_total(mix: int) -> int:
	var total := 0
	for wave in waves_for(mix):
		total += int(wave.get("count", 0)) * int(wave.get("cost", 1))
	return total
