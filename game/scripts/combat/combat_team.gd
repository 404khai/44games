## Factions and the friendly-fire contract shared by weapons, hits, health and AI.
class_name CombatTeam
extends RefCounted

enum Team { NEUTRAL, RUNNER, WARDEN }

## Friendly hits still resolve: they give feedback and alert the shooter's squad, but deal nothing.
const FRIENDLY_FIRE_SCALE := 0.0

## Physics layers (project.godot layer_names): 1 world, 2 player, 3 enemies, 4 interactables,
## 5 hitboxes, 6 cover/debug. Bullet traces read world + hitboxes and skip the character capsules.
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ENEMIES := 4
const LAYER_INTERACTABLES := 8
const LAYER_HITBOXES := 16
const LAYER_COVER := 32

const BULLET_MASK := LAYER_WORLD | LAYER_HITBOXES
const SIGHT_MASK := LAYER_WORLD


static func is_hostile(a: int, b: int) -> bool:
	if a == Team.NEUTRAL or b == Team.NEUTRAL:
		return false
	return a != b


static func damage_scale(attacker: int, victim: int) -> float:
	return 1.0 if is_hostile(attacker, victim) else FRIENDLY_FIRE_SCALE


static func label(team: int) -> String:
	match team:
		Team.RUNNER:
			return "RUNNER"
		Team.WARDEN:
			return "WARDEN"
	return "NEUTRAL"
