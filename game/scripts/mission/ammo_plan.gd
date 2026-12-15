## Every magazine the campaign places on its route, in one resource: the level builds one pickup per
## entry at the anchor it names, so re-balancing the gunner's resupply never touches level code.
class_name AmmoPlan
extends Resource

@export var entries: Array[Resource] = []


func placements() -> Array[AmmoPlacement]:
	var out: Array[AmmoPlacement] = []
	for entry in entries:
		if entry is AmmoPlacement:
			out.append(entry as AmmoPlacement)
	return out


func total_rounds(ammo_type: StringName) -> int:
	var total := 0
	for placement in placements():
		if placement.ammo_type() == ammo_type:
			total += placement.rounds
	return total
