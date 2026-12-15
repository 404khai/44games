## Skeleton-level posing for runners that have no animation clips yet.
##
## Poses are authored as world-space axis/angle pairs per bone: "rotate the left thigh 40 degrees
## about the world X axis", independent of each rig's bone roll. That maps straight onto
## SkeletonProfileHumanoid names, so one pose table drives both Killshot and Sentinel, and the
## same call sites keep working once real animation clips land (see IntroCinematic).
##
## Usage: pose.apply(ProceduralPose.FALL) then pose.tick(delta) for the cloth layer.
class_name ProceduralPose
extends RefCounted

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

## Runners export facing +Z in Godot (Blender -Y forward maps to +Z), left is +X.
## Arm rest pose is a T-pose: left arm along +X, right arm along -X.

const CAPE_SIDES := ["Cape_L", "Cape_R", "Cape_OuterL", "Cape_OuterR"]

var skeleton: Skeleton3D
## Global basis of each bone as imported (the visible T-pose); world-axis deltas are expressed
## against it so a "down" rotation really moves the arm down on every rig.
var _rest: Dictionary = {}
## The glTF importer stores a bone pose that turns its normalized bone rest into the file's
## orientation. Every pose we write is composed onto that, never in place of it.
var _base: Dictionary = {}
var _index: Dictionary = {}
var _cape_chains: Array = []
var _clock := 0.0

## Imported pose per skeleton, captured before anything poses it, so a second ProceduralPose on
## the same rig cannot mistake a posed skeleton for its rest.
static var _imported_pose: Dictionary = {}


func _init(target: Skeleton3D) -> void:
	skeleton = target
	var key := target.get_instance_id()
	if not _imported_pose.has(key):
		var captured: Array = []
		for i in target.get_bone_count():
			captured.append(target.get_bone_pose_rotation(i))
		_imported_pose[key] = [target.get_instance_id(), captured]
	var cached: Array = _imported_pose[key][1]
	for i in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(i)
		_index[bone_name] = i
		_base[bone_name] = cached[i]
		_rest[bone_name] = skeleton.get_bone_global_pose(i).basis.orthonormalized()
	for side in CAPE_SIDES:
		var chain: Array[String] = []
		for n in range(1, 5):
			var bone_name := "%s_%02d" % [side, n]
			if _index.has(bone_name):
				chain.append(bone_name)
		if not chain.is_empty():
			_cape_chains.append(chain)


func has_bone(bone_name: String) -> bool:
	return _index.has(bone_name)


## Rotation about `axis` (world space at rest) by `degrees`, expressed in the bone's own space.
func bone_rotation(bone_name: String, axis: Vector3, degrees: float) -> Quaternion:
	var rest: Basis = _rest[bone_name]
	return Quaternion(rest.inverse() * Basis(axis.normalized(), deg_to_rad(degrees)) * rest)


## Apply a pose. Each entry is [bone_name, axis, degrees] or [bone_name, axis, degrees, weight,
## axis, degrees, ...] so one bone can take several rotations.
func apply(entries: Array, weight := 1.0) -> void:
	var target: Dictionary = {}
	for entry in entries:
		var bone_name: String = entry[0]
		if not _index.has(bone_name):
			continue
		var q: Quaternion = target.get(bone_name, Quaternion.IDENTITY)
		var i := 1
		while i + 1 < entry.size():
			q = q * bone_rotation(bone_name, entry[i], entry[i + 1])
			i += 2
		target[bone_name] = q
	for bone_name: String in target:
		var q: Quaternion = (_base[bone_name] as Quaternion) * (target[bone_name] as Quaternion)
		if weight < 1.0:
			q = (_base[bone_name] as Quaternion).slerp(q, weight)
		skeleton.set_bone_pose_rotation(_index[bone_name], q)


## Apply two poses blended by `t` (0 = a, 1 = b). Missing bones in one pose count as rest.
func apply_blend(a: Array, b: Array, t: float, weight := 1.0) -> void:
	var qa := _collect(a)
	var qb := _collect(b)
	var names := qa.keys()
	for bone_name in qb:
		if not names.has(bone_name):
			names.append(bone_name)
	for bone_name: String in names:
		var base: Quaternion = _base[bone_name]
		var from: Quaternion = base * (qa.get(bone_name, Quaternion.IDENTITY) as Quaternion)
		var to: Quaternion = base * (qb.get(bone_name, Quaternion.IDENTITY) as Quaternion)
		var q: Quaternion = from.slerp(to, clampf(t, 0.0, 1.0))
		if weight < 1.0:
			q = base.slerp(q, weight)
		skeleton.set_bone_pose_rotation(_index[bone_name], q)


## Restores every bone in `entries` (or the whole skeleton) to its rest rotation.
func clear(entries: Array = []) -> void:
	if entries.is_empty():
		for i in skeleton.get_bone_count():
			skeleton.set_bone_pose_rotation(i, _base[skeleton.get_bone_name(i)])
		return
	for entry in entries:
		var bone_name: String = entry[0]
		if _index.has(bone_name):
			skeleton.set_bone_pose_rotation(_index[bone_name], _base[bone_name])


## Cloth layer: a travelling wave up each cape chain. `flow` is the air speed in m/s, `flutter`
## adds the low-frequency snap that wind over an open door gives it.
func tick(delta: float, flow: float, flutter := 0.0, sway := 0.0) -> void:
	_clock += delta
	if _cape_chains.is_empty():
		return
	var lift: float = clampf(flow / 55.0, 0.0, 1.0)
	for chain: Array in _cape_chains:
		var side: float = 1.0 if String(chain[0]).contains("_L") or String(chain[0]).ends_with("L") else -1.0
		for k in chain.size():
			var bone_name: String = chain[k]
			var phase := _clock * (2.6 + lift * 7.0) - float(k) * 0.85
			var amp := (2.2 + lift * 17.0) * (1.0 + 0.35 * float(k))
			var flap := sin(phase) * amp + sin(phase * 2.31 + 0.7) * amp * 0.28
			var drift := sin(_clock * 1.37 + float(k) * 0.6) * (sway + lift * 6.0)
			var q := bone_rotation(bone_name, X, -lift * 26.0 - flap * 0.55)
			q = q * bone_rotation(bone_name, Z, (drift + flutter * sin(phase * 0.5)) * side)
			var bone_base: Quaternion = _base[bone_name]
			skeleton.set_bone_pose_rotation(_index[bone_name],
					bone_base.slerp(bone_base * q, 1.0 / (1.0 + float(k) * 0.15)))


func _collect(entries: Array) -> Dictionary:
	var out: Dictionary = {}
	for entry in entries:
		var bone_name: String = entry[0]
		if not _index.has(bone_name):
			continue
		var q: Quaternion = out.get(bone_name, Quaternion.IDENTITY)
		var i := 1
		while i + 1 < entry.size():
			q = q * bone_rotation(bone_name, entry[i], entry[i + 1])
			i += 2
		out[bone_name] = q
	return out
