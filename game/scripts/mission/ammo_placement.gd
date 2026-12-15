## One magazine the level places: which reserve it feeds, how many rounds it carries and where it
## sits on the facility's own anchors. Level threads move a pickup by editing the plan, not the code.
class_name AmmoPlacement
extends Resource

enum Loadout { RIFLE, PISTOL }

@export var loadout := Loadout.RIFLE
@export var rounds := 30
## Anchor key published by the level kit (see docs/facility-complex.md).
@export var anchor: StringName = &"drop"
@export var offset := Vector3(0.0, 0.4, 0.0)


func ammo_type() -> StringName:
	return &"heavy" if loadout == Loadout.RIFLE else &"light"


func label() -> String:
	return "RIFLE" if loadout == Loadout.RIFLE else "SIDEARM"
