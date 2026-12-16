## Which lights are allowed to cast a shadow map, and what that costs.
##
## Every shadow-casting light re-renders the world's shadow casters into its own map, so the triangle
## submission of one frame is the scene's geometry multiplied by the number of casting lights the view
## can see. The works were built with 50 casting spots across the campaign, and a compound frame
## submitted 20.4M triangles from a 2.1M triangle tree because of it: ten world passes, of which four
## were the sun's cascades and the rest were lamps the player could not see.
##
## The budget keeps three rules, and only these three, because each one is something the player can
## check with their own eyes:
##
##   1. The sun always casts. It is the key the whole exterior is modelled against.
##   2. A practical casts only while the camera is close enough for its shadow to land on screen
##      (`KEY_RADIUS`). A lamp's shadow map is a few millimetres of penumbra at 40 m; at 4 m it is what
##      gives a room its terminator, so the line sits where the second stops being true.
##   3. No view pays for more than `MAX_CASTING_IN_VIEW` practical shadows, the nearest winning. The
##      rest keep their light and lose only their shadow, so a room still reads lit.
##
## The window between `KEY_RADIUS` and `KEY_RADIUS + HYSTERESIS` is for the lights that already cast:
## a runner walking past a lamp does not make its shadows pop on and off on every step.
class_name ShadowBudget
extends RefCounted

## Metres from the camera at which a practical's shadow map stops being worth a world pass.
const KEY_RADIUS := 45.0
## How much further out a light that is already casting keeps its shadow.
const HYSTERESIS := 5.0
## The most practical shadow maps one view may pay for. The sun is not counted: it is one light with
## four cascades and it is the look's key.
const MAX_CASTING_IN_VIEW := 6
## Seconds between selections. The selection only changes when the camera moves a few metres, so a
## slow tick is enough and keeps sorting off the render thread's critical path.
const UPDATE_INTERVAL := 0.2

## The positional shadow atlas the budget needs: 2048 holds every casting light the budget allows at
## the top two quadrant sizes, where the old 80-caster configuration could not even fit in 4096.
const ATLAS_SIZE := 2048


## The lights that may cast this frame, the ones that paint the most first, at most `limit` of them.
##
## `rows` is a list of `{light, position, range, casting}` as `LightCensus` builds it. `was_casting`
## carries the lights that held a shadow last tick, which keep theirs out to `KEY_RADIUS + HYSTERESIS`.
static func select(rows: Array[Dictionary], at: Vector3, was_casting: Array[Light3D],
		limit := MAX_CASTING_IN_VIEW) -> Array[Light3D]:
	var near: Array[Dictionary] = []
	for row in rows:
		var light: Light3D = row["light"]
		if not row["casting"] or not light.is_visible_in_tree():
			continue
		var reach := KEY_RADIUS + (HYSTERESIS if was_casting.has(light) else 0.0)
		var distance: float = (row["position"] as Vector3).distance_to(at)
		if distance > reach:
			continue
		# Nearest is not the same as most visible. A mast that floods half the yard is worth its pass
		# from 35 m out; a 10 m wall lamp two metres from the camera is not worth it at all, because it
		# paints a puddle. The score is the light's cost per painted area -- distance over what it
		# actually throws (energy times reach) -- so the compound's sodium masts hold their slots over
		# the fill lamps, and a room's own fittings hold theirs over the corridor's.
		var reach_paint := maxf(float(row["energy"]) * maxf(float(row["range"]), 1.0), 1.0)
		near.append({"light": light, "score": distance / reach_paint})
	near.sort_custom(func(a, b): return a["score"] < b["score"])
	var chosen: Array[Light3D] = []
	for i in mini(limit, near.size()):
		chosen.append(near[i]["light"] as Light3D)
	return chosen


## Whether a light was authored as a shadow caster. The runner records this the first time it sees a
## light, because it then turns shadows off at runtime and the original flag would be lost.
const AUTHORED_META := &"shadow_budget_authored"
