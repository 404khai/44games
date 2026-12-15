## Damage tables: hit-zone multipliers per weapon kind, range falloff and posture (stagger) build.
## Kept in one place so guns, the blade and takedowns all read the same contract.
class_name DamageRules
extends RefCounted

const GUN_MULTIPLIERS := {
	DamageInfo.Zone.HEAD: 2.4,
	DamageInfo.Zone.TORSO: 1.0,
	DamageInfo.Zone.LIMB: 0.55,
}
const BLADE_MULTIPLIERS := {
	DamageInfo.Zone.HEAD: 1.8,
	DamageInfo.Zone.TORSO: 1.15,
	DamageInfo.Zone.LIMB: 0.7,
}
## Electricity cares less about precision than a blade and less about plating than a round: it
## crawls over the shell, so a limb hit is barely worse and a head hit barely better.
const SHOCK_MULTIPLIERS := {
	DamageInfo.Zone.HEAD: 1.4,
	DamageInfo.Zone.TORSO: 1.0,
	DamageInfo.Zone.LIMB: 0.8,
}
## Share of a single shot that carries through a plate the same shot breaks.
const PLATE_OVERFLOW := 0.25
## A broken plate stops absorbing; this is the damage scale once its plate is gone.
const BARE_FRAME_SCALE := 1.0


static func multiplier(zone: int, kind: int) -> float:
	var table: Dictionary = GUN_MULTIPLIERS
	if kind == DamageInfo.Kind.BLADE:
		table = BLADE_MULTIPLIERS
	elif kind == DamageInfo.Kind.SHOCK:
		table = SHOCK_MULTIPLIERS
	return table.get(zone, 1.0)


static func falloff(distance: float, start: float, full_at: float, minimum: float) -> float:
	if distance <= start:
		return 1.0
	if full_at <= start:
		return minimum
	var t := clampf((distance - start) / (full_at - start), 0.0, 1.0)
	return lerpf(1.0, minimum, t)
