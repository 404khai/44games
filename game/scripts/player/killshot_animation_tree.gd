## Killshot's AnimationTree. It owns the character's animation graph and translates the shared
## controller's condition parameters onto the graph's own blend weights, so the character-agnostic
## controller never has to know how a runner's tree is wired.
##
## The controller writes parameters/locomotion/blend_position (real tree parameter) and
## parameters/conditions/{grounded,airborne,crouching,aiming,vaulting}. Those condition paths are not
## properties of AnimationTree, so they arrive in _set(); _get() answers them so the controller keeps
## sending them, and each one drives a blend weight or a state change here.
extends AnimationTree

const _OFFSET_X := 0.75

var _speed := 0.0
var _conditions := {
	"grounded": true, "airborne": false, "crouching": false, "aiming": false, "vaulting": false,
}

func _ready() -> void:
	_apply_all()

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
		_conditions[key] = bool(value)
		_apply_all()
		return true
	if p == "parameters/locomotion/blend_position":
		_speed = float(value)
		_set_param("parameters/blend/loco_rifle/blend_position", _speed)
		_set_param("parameters/blend/loco_pistol/blend_position", _speed)
		_set_param("parameters/blend/crouch_loco/blend_position", _speed)
		return true
	return false

func _apply_all() -> void:
	_set_blend("stance", 1.0 if _conditions["aiming"] else 0.0)
	_set_blend("crouch", 1.0 if _conditions["crouching"] else 0.0)
	_set_blend("air", 1.0 if _conditions["airborne"] else 0.0)
	_set_blend("vault", 1.0 if _conditions["vaulting"] else 0.0)
	## The aim space runs from the hip carry (0) through the high ready to the aim clip (1): aiming
	## takes the far end, otherwise the layer never leaves its first pose and the sights never line up.
	var aim := 1.0 if _conditions["aiming"] else 0.0
	_set_param("parameters/blend/aim_rifle/blend_position", aim)
	_set_param("parameters/blend/aim_pistol/blend_position", aim)

func _set_param(path: String, value: Variant) -> void:
	if get(path) != null:
		set(path, value)

## 0 = rifle, 1 = pistol. Driven by the character scene (weapon swap).
func set_weapon(is_pistol: bool) -> void:
	_set_param("parameters/blend/weapon/blend_amount", 1.0 if is_pistol else 0.0)
	_set_param("parameters/blend/weapon_aim/blend_amount", 1.0 if is_pistol else 0.0)

func _set_blend(param: String, value: float) -> void:
	var path := "parameters/blend/" + param + "/blend_amount"
	if get(path) != null:
		set(path, value)
