@tool
class_name SecondaryMotion
extends SkeletonModifier3D

## The motion the clips cannot carry: what the cloth, the weapon and the rig do *after* the pose.
##
## Every clip is authored in place and baked, so three things never happen in the animation itself:
##
## 1. **Trailing.** A cape, a coat tail or a cable lags the body. Sentinel's cape is simulated per
##    clip, but each clip's simulation ends where its loop ends, so at a seam the cloth is wherever
##    that clip left it, and a stop has no settling tail at all because the clip simply ends. A light
##    spring per chain bone, driven by the body's own velocity, gives the cloth continuity across the
##    seam and the settle after it.
## 2. **Weight.** A carried weapon bobs and lags the hands. It reads as mass because it is late.
## 3. **Landing.** The whole rig absorbs an impact: a dip through the hips that decays over about a
##    third of a second, scaled by how fast the runner arrived.
##
## All of it is **delta-correct**: the modifier reads the pose the animation produced this frame and
## adds an offset to it, so it never fights a clip, never overwrites an authored key, and contributes
## exactly zero when the body is still and the springs are at rest.
##
## Cost: one pass over the chain bones plus two hands per frame, no allocation in the hot path.
@export var enabled := true:
	set(value):
		enabled = value
		set_physics_process(value)

## Prefixes of the bone chains that trail, in root-first order within each chain.
@export var chain_prefixes: Array[StringName] = [&"Cape_L_", &"Cape_R_", &"Cape_OuterL_",
		&"Cape_OuterR_", &"Coat_L_", &"Coat_R_", &"Cloak_"]
## How far the cloth swings per metre per second of body speed, and how fast it gets there
## (1/s). `trail_gain` is the angle in radians at 1 m/s; `trail_response` is the spring rate.
@export var trail_gain := 0.075
@export var trail_response := 9.0
## Largest angle a chain bone can be pushed away from its animated pose, radians (22°).
@export var trail_limit := 0.38
## Hand bones whose held object should lag. Empty disables the weapon pass.
@export var weapon_hands: Array[StringName] = [&"RightHand", &"LeftHand"]
## Weapon sway: radians per m/s² of body acceleration, its response (1/s) and its cap.
@export var weapon_gain := 0.0035
@export var weapon_response := 7.0
@export var weapon_limit := 0.13
## Landing dip: metres of hip compression per m/s of impact, the cap, and the spring.
@export var landing_dip := 0.0065
@export var landing_max_dip := 0.07
@export var landing_stiffness := 38.0
@export var landing_damping := 7.5
@export var hips_bone := &"Hips"
## Which axes the cloth swings on: 0 swings with fore/aft motion, 1 with lateral motion.
@export_flags("Fore-aft:1", "Lateral:2") var trail_axes := 3

var _chains: Array = []
var _idx := {}
var _ready_done := false
var _velocity := Vector3.ZERO
var _accel := Vector3.ZERO
var _prev := Vector3.ZERO
var _armed := false
var _dip := 0.0
var _dip_velocity := 0.0
var _weapon := {}


func _ready() -> void:
	set_physics_process(true)


## Tell the rig it has just landed, with the speed it arrived at. The dip is proportional to that
## speed, so a hop reads soft and a fall reads heavy.
func land(impact_speed: float) -> void:
	var depth := minf(landing_dip * maxf(impact_speed, 0.0), landing_max_dip)
	# a second impact while the first is still absorbing adds to it, capped
	_dip = maxf(_dip - depth, -landing_max_dip)


func _physics_process(delta: float) -> void:
	if not enabled or not _ensure():
		return
	var sk := get_skeleton()
	var hips: int = _idx.get(hips_bone, -1)
	if hips < 0:
		return
	# world space, not skeleton space: the cycles are authored in place, so the *skeleton* barely
	# moves while the runner does. The cloth lags the body's travel, which lives on the node above.
	var now := sk.global_transform * sk.get_bone_global_pose(hips).origin
	if not _armed:
		_prev = now
		_armed = true
		return
	var velocity := (now - _prev) / maxf(delta, 0.0001)
	_accel = (velocity - _velocity) / maxf(delta, 0.0001)
	_velocity = velocity
	_prev = now
	# the landing spring, a critically damped pull back to zero
	_dip_velocity += (-_dip * landing_stiffness - _dip_velocity * landing_damping) * delta
	_dip += _dip_velocity * delta
	if absf(_dip) < 0.00001 and _dip_velocity == 0.0:
		_dip = 0.0
	if not is_zero_approx(_dip):
		var pose := sk.get_bone_pose(hips)
		pose.origin.y += _dip
		sk.set_bone_pose(hips, pose)
	for chain: Dictionary in _chains:
		_integrate_chain(chain, delta)
	if not weapon_hands.is_empty():
		_integrate_weapon(delta)


func _ensure() -> bool:
	if _ready_done:
		return true
	var sk := get_skeleton()
	if sk == null:
		return false
	for i in sk.get_bone_count():
		_idx[sk.get_bone_name(i)] = i
	_chains.clear()
	for prefix: StringName in chain_prefixes:
		var chain := _chain_of(sk, prefix)
		if chain.size() >= 2:
			var angles: Array[float] = []
			for i in chain.size():
				angles.append(0.0)
			_chains.append({"bones": chain, "angles": angles})
	_ready_done = true
	return true


## Every bone under one prefix, ordered by the number in its name (`Cape_L_1` .. `Cape_L_4`).
func _chain_of(sk: Skeleton3D, prefix: StringName) -> Array[int]:
	var found: Array = []
	for i in sk.get_bone_count():
		var name := String(sk.get_bone_name(i))
		if not name.begins_with(String(prefix)):
			continue
		var tail := name.substr(String(prefix).length())
		if not tail.is_valid_int():
			continue
		found.append([int(tail), i])
	found.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var out: Array[int] = []
	for entry: Array in found:
		out.append(int(entry[1]))
	return out


## Each chain bone holds an *angle* it is deflected by, not a rate: the body's own speed says how far
## (0.075 rad per m/s, so a 7 m/s sprint swings the tip about 30° before the cap), and the spring
## rate says how quickly it gets there and how it comes back when the runner stops.
func _integrate_chain(chain: Dictionary, delta: float) -> void:
	var sk := get_skeleton()
	var bones: Array = chain["bones"]
	var rates: Array = chain["angles"]
	var swing_axis := Vector3.ZERO
	if trail_axes & 1:
		swing_axis.z -= _velocity.z
	if trail_axes & 2:
		swing_axis.x -= _velocity.x
	for i in bones.size():
		# the tip answers the body's motion most; the root only what the shoulders do
		var looseness := float(i + 1) / float(bones.size())
		var target := clampf(swing_axis.length() * trail_gain * looseness, 0.0, trail_limit)
		var angle: float = rates[i]
		angle += (target - angle) * clampf(trail_response * (0.6 + 0.8 * looseness) * delta, 0.0, 1.0)
		rates[i] = angle
		if angle < 0.0005 or swing_axis.length_squared() < 0.000001:
			continue
		var pose := sk.get_bone_pose(int(bones[i]))
		pose.basis = pose.basis * Basis(swing_axis.normalized(), angle)
		sk.set_bone_pose(int(bones[i]), pose)


## The carried object is late: the hand bone is pushed by the body's own acceleration, scaled by how
## much gun or blade that hand holds (all of it, here — the object is a child of the bone).
func _integrate_weapon(delta: float) -> void:
	var sk := get_skeleton()
	var want := Vector3(
		clampf(_accel.z * weapon_gain, -weapon_limit, weapon_limit),
		clampf(_accel.y * weapon_gain, -weapon_limit, weapon_limit),
		0.0)
	for hand: StringName in weapon_hands:
		var bone: int = _idx.get(hand, -1)
		if bone < 0:
			continue
		var state: Vector3 = _weapon.get(hand, Vector3.ZERO)
		state = state.lerp(want, clampf(weapon_response * delta, 0.0, 1.0))
		_weapon[hand] = state
		var angle := state.length()
		if angle < 0.0005:
			continue
		var pose := sk.get_bone_pose(bone)
		pose.basis = pose.basis * Basis(state.normalized(), angle)
		sk.set_bone_pose(bone, pose)


## Inspection helpers for the smoke suite.
func chain_count() -> int:
	_ensure()
	return _chains.size()


func current_dip() -> float:
	return _dip
