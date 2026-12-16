## Killshot's AnimationTree. It owns the character's animation graph and translates the shared
## controller's condition parameters onto the graph's own blend weights, so the character-agnostic
## controller never has to know how a runner's tree is wired.
##
## The controller writes parameters/locomotion/blend_position (real tree parameter) and
## parameters/conditions/{grounded,airborne,crouching,aiming,vaulting}. Those condition paths are not
## properties of AnimationTree, so they arrive in _set(); _get() answers them so the controller keeps
## sending them, and each one drives a blend weight or a state change here.
##
## The weight itself is timed. Writing `stance` from 0 to 1 in the frame the aim button goes down
## teleports both arms half a metre — measured at 520 mm of hand travel in one frame — and the same
## is true of standing up, landing and vaulting. So each layer carries a duration and a curve from
## `AnimTransitionPlan`, the same table the state machines read, and is ramped at the plan's curve.
extends AnimationTree

const _OFFSET_X := 0.75

## Layer -> [tree parameter, condition, state pair the plan is asked about].
## The pair is only used to look the timing up: `locomotion -> aim` is the seam a player sees when
## the sights come up, `locomotion -> crouch` when he folds, and so on.
const LAYERS := {
	"stance": ["parameters/blend/stance/blend_amount", "aiming", [&"locomotion", &"aim"]],
	"crouch": ["parameters/blend/crouch/blend_amount", "crouching", [&"locomotion", &"crouch"]],
	"air": ["parameters/blend/air/blend_amount", "airborne", [&"locomotion", &"air"]],
	"vault": ["parameters/blend/vault/blend_amount", "vaulting", [&"locomotion", &"vault"]],
}
## The aim space inside the stance layer: 0 is the hip carry, 1 the sight picture.
const AIM_LAYERS := [
	"parameters/blend/aim_rifle/blend_position", "parameters/blend/aim_pistol/blend_position",
]

var _speed := 0.0
var _conditions := {
	"grounded": true, "airborne": false, "crouching": false, "aiming": false, "vaulting": false,
	# layer -> current weight, progress and the plan timing it is running on
}
var _weights := {"stance": 0.0, "crouch": 0.0, "air": 0.0, "vault": 0.0}
var _aim := 0.0
var _motion := {}


func _ready() -> void:
	# start settled on whatever the conditions already say, so a spawned character is not mid-ramp
	_recompute_targets(true)


## On the physics clock, so the blend a player sees is the blend a probe measures: an idle-clock ramp
## finishes between two animation ticks at high frame rates and lands as a step.
func _physics_process(delta: float) -> void:
	for layer: String in LAYERS:
		var target := 1.0 if _conditions[String(LAYERS[layer][1])] else 0.0
		var state: Dictionary = _motion.get(layer, {})
		if state.is_empty() or is_equal_approx(float(state["from"]), target):
			_weights[layer] = target
			continue
		state["progress"] = minf(float(state["progress"]) + delta / float(state["duration"]), 1.0)
		var eased := AnimTransitionPlan.curve(state["curve"]).sample(float(state["progress"]))
		_weights[layer] = lerpf(float(state["from"]), target, eased)
		_motion[layer] = state
		if float(state["progress"]) >= 1.0:
			_weights[layer] = target
			_motion.erase(layer)
	# the sights ride the very same timed weight as the stance they are part of, in both directions:
	# 0 is the hip carry and 1 the sight picture, so the aim space is the stance weight, not its
	# mirror image (mirroring walked the arms the wrong way while lowering)
	if not is_equal_approx(_aim, _weights["stance"]):
		_aim = _weights["stance"]
	for layer: String in LAYERS:
		_set_param(String(LAYERS[layer][0]), _weights[layer])
	for path: String in AIM_LAYERS:
		_set_param(path, _aim)


func _get(property: StringName) -> Variant:
	var p := String(property)
	if p.begins_with("parameters/conditions/"):
		return _conditions.get(p.get_slice("/", 2), false)
	if p == "parameters/locomotion/blend_position":
		return _speed
	return null


func _set(property: StringName, value: Variant) -> bool:
	var p := String(property)
	if p.begins_with("parameters/conditions/"):
		var key := p.get_slice("/", 2)
		var was: bool = _conditions.get(key, false)
		_conditions[key] = bool(value)
		if was != bool(value):
			_recompute_targets(false)
		return true
	if p == "parameters/locomotion/blend_position":
		_speed = float(value)
		_set_param("parameters/blend/loco_rifle/blend_position", _speed)
		_set_param("parameters/blend/loco_pistol/blend_position", _speed)
		_set_param("parameters/blend/crouch_loco/blend_position", _speed)
		return true
	return false


## Start the ramps the new conditions ask for. A layer whose target already matches its weight needs
## no ramp at all, which is why a spawn or a re-stated condition does not restart one.
func _recompute_targets(snap: bool) -> void:
	for layer: String in LAYERS:
		var target := 1.0 if _conditions[String(LAYERS[layer][1])] else 0.0
		if snap or is_equal_approx(float(_weights[layer]), target):
			_weights[layer] = target
			_motion.erase(layer)
			continue
		var pair: Array = LAYERS[layer][2]
		var fade := AnimTransitionPlan.fade(pair[0], pair[1])
		if target < 0.5:
			# coming back out of a state is the same seam run backwards, with its own timing
			fade = AnimTransitionPlan.fade(pair[1], pair[0])
		_motion[layer] = {
			"from": float(_weights[layer]),
			"duration": maxf(fade, 0.001),
			"progress": 0.0,
			"curve": AnimTransitionPlan.curve_name(pair[0], pair[1]) if target > 0.5
					else AnimTransitionPlan.curve_name(pair[1], pair[0]),
		}
	_aim = _weights["stance"]
	for layer: String in LAYERS:
		_set_param(String(LAYERS[layer][0]), _weights[layer])
	for path: String in AIM_LAYERS:
		_set_param(path, _aim)


func _set_param(path: String, value: Variant) -> void:
	if get(path) != null:
		set(path, value)


## 0 = rifle, 1 = pistol. Driven by the character scene (weapon swap).
func set_weapon(is_pistol: bool) -> void:
	var wanted := 1.0 if is_pistol else 0.0
	if is_equal_approx(float(_weights.get("weapon", 0.0)), wanted):
		return
	_weights["weapon"] = wanted
	_set_param("parameters/blend/weapon/blend_amount", wanted)
	_set_param("parameters/blend/weapon_aim/blend_amount", wanted)
