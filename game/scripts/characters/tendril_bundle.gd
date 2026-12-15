## The Neuromancer's tendril rig, driven.
##
## This is the *device*: it owns the exported `tendrils.glb` (the forearm port, its two shutters and
## four wire strands on ten-bone chains), opens the port, solves every strand along whatever path the
## ability's cable actually took, draws the electricity that runs along those wires, and lets the
## cable collapse back into the drum. It makes no gameplay decisions — `TendrilLash` owns the rules
## and pushes the tip into this node every frame.
##
## Geometry and build: `art/scripts/neuromancer/nm_tendrils.py` (docs/neuromancer-tendrils.md).
## Docs/neuromancer-animation.md has the clips and the parameter contract that pose the arm.
class_name TendrilBundle
extends Node3D

signal port_opened
signal port_closed

const GLB := "res://assets/characters/neuromancer/tendrils/tendrils.glb"
const BUILD := "res://assets/characters/neuromancer/tendrils/tendrils_build.json"
const AUDIO := {
	&"whine": &"tech.tendril.whine",
	&"fire": &"tech.tendril.fire",
	&"retract": &"tech.tendril.retract",
}

enum State { STOWED, WINDUP, OUT, RETRACT }

## How far the shutters swing, degrees.
@export var open_degrees := 104.0
## Seconds the shutters take to open or close.
@export var open_seconds := 0.16
## Trail kept behind the tip; this is what makes the wire whip instead of snapping straight.
@export var trail_seconds := 0.28
## Lateral wander of a strand while it is out, metres.
@export var whip := 0.13
## Sag of slack wire, metres per metre beyond the straight line.
@export var sag := 0.10
## Half-spread of the four strands off the muzzle, metres.
@export var spread := 0.014
## Charge glow peak on the port ring (emission multiplier).
@export var charge_glow := 7.0

var state: State = State.STOWED
var open_amount := 0.0

var skeleton: Skeleton3D
var muzzle: Node3D
var strands := 0
var segments := 0
var rest_length := 1.0

var _bone_index := {}          # "S1_01" -> bone index
var _chain: Array = []         # [strand] -> Array[int] bone indices, root first
var _rest: Array = []          # [strand] -> Array[Transform3D] rest poses
var _rest_len: Array = []      # [strand] -> Array[float] bone rest lengths
var _tips: Array = []          # [strand] -> Vector3 world tip, refreshed every solve
var _tip := Vector3.ZERO
var _history: Array = []       # [{t: float, p: Vector3}]
var _open_target := 0.0
var _glow_material: StandardMaterial3D
var _crackle: Array[ElecStrand] = []
var _ghost: ElecStrand
var _ghost_left := 0.0
var _glow := 0.0
var _muzzle_cache := Vector3.ZERO
var _time := 0.0
var _ready_failed := false


func _ready() -> void:
	_load()
	set_process(true)


func _load() -> void:
	var packed: Resource = load(GLB) if ResourceLoader.exists(GLB) else null
	if packed is PackedScene:
		var model := (packed as PackedScene).instantiate()
		model.name = "Model"
		add_child(model)
		skeleton = _find_skeleton(model)
		muzzle = model.find_child("Port_Muzzle", true, false) as Node3D
	if skeleton == null:
		_ready_failed = true
		return
	_read_contract()
	for s in strands:
		for k in segments:
			var name := "S%d_%02d" % [s + 1, k + 1]
			var index := skeleton.find_bone(name)
			if index < 0:
				continue
			_chain[s].append(index)
			var rest := skeleton.get_bone_global_rest(index)
			_rest[s].append(rest)
			var next_name := "S%d_%02d" % [s + 1, k + 2]
			var next_index := skeleton.find_bone(next_name)
			var rest_len := 0.062
			if next_index >= 0:
				rest_len = rest.origin.distance_to(skeleton.get_bone_global_rest(next_index).origin)
			_rest_len[s].append(maxf(rest_len, 0.001))
		_tips.append(Vector3.ZERO)
	_bind_glow()
	_build_crackle()
	set_port(0.0)


func _find_skeleton(node: Node) -> Skeleton3D:
	for child in node.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null


## The bone contract the build report publishes: strand count and segments per chain.
func _read_contract() -> void:
	strands = 4
	segments = 10
	if ResourceLoader.exists(BUILD):
		var file := FileAccess.open(BUILD, FileAccess.READ)
		if file:
			var data: Variant = JSON.parse_string(file.get_as_text())
			if data is Dictionary:
				strands = int(data.get("strands", strands))
				segments = int(data.get("segments", segments))
	for s in strands:
		_chain.append([])
		_rest.append([])
		_rest_len.append([])


## The port's charge ring, so the wind-up reads on the device itself.
func _bind_glow() -> void:
	var ring := find_child("Tnd_Port_Root_Glow", true, false) as MeshInstance3D
	if ring == null:
		return
	var material := ring.get_active_material(0) as StandardMaterial3D
	if material == null:
		return
	_glow_material = material.duplicate() as StandardMaterial3D
	_glow_material.emission_enabled = true
	_glow_material.emission = VFX.ACID
	_glow_material.emission_energy_multiplier = 1.2
	ring.material_override = _glow_material


func _build_crackle() -> void:
	for i in strands:
		var strand := ElecStrand.new()
		strand.name = "Crackle%d" % (i + 1)
		strand.crackle_hz = 16.0 + i * 3.0
		strand.jitter = 0.034
		strand.kinks = 4
		add_child(strand)
		# Thin and hot, not a white slab: the arcs carry the attack at gameplay distance, and a
		# 1 cm ribbon at 3x HDR blooms into a crisp line instead of a band.
		strand.configure(VFX.ACID, 0.010, 3.0, 1 if i % 2 == 0 else 0)
		strand.set_fade(0.0)
		_crackle.append(strand)
	_ghost = ElecStrand.new()
	_ghost.name = "Afterimage"
	_ghost.crackle_hz = 0.0
	_ghost.kinks = 2
	_ghost.jitter = 0.02
	add_child(_ghost)
	_ghost.configure(VFX.ACID.lerp(Color.WHITE, 0.2), 0.028, 1.5, 0)
	_ghost.set_fade(0.0)


# --- contract with the ability ----------------------------------------------------------------

## STOWED, WINDUP (port opening, nothing out yet), OUT (wires live) or RETRACT.
func set_state(value: State) -> void:
	if value == state:
		return
	state = value
	match state:
		State.WINDUP:
			set_port(1.0)
			_play(&"whine")
		State.OUT:
			set_port(1.0)
			_play(&"fire")
		State.RETRACT:
			_release_afterimage()
			_play(&"retract")
			set_port(0.0)
		State.STOWED:
			set_port(0.0)
			_history.clear()


## Where the port's shutters should sit: 1 open (wires out), 0 sealed.
func set_port(amount: float) -> void:
	var before := _open_target
	_open_target = clampf(amount, 0.0, 1.0)
	if before <= 0.0 and _open_target > 0.5:
		port_opened.emit()
	elif before > 0.5 and _open_target <= 0.0:
		port_closed.emit()


## Push the cable's tip for this frame. The bundle keeps a short trail so the wire lags and whips
## instead of tracking the tip like a rod.
func push_tip(world_tip: Vector3) -> void:
	_tip = world_tip
	_history.append({"t": _time, "p": world_tip})
	while _history.size() > 1 and _time - float(_history[0].get("t", 0.0)) > trail_seconds:
		_history.pop_front()


## Charge glow while the device is winding up: 0 idle, 1 fully charged.
func set_charge(amount: float) -> void:
	_glow = clampf(amount, 0.0, 1.0)


## The muzzle's world position: the source every cable leaves from.
func muzzle_position() -> Vector3:
	if muzzle:
		return muzzle.global_position
	if skeleton:
		var root := skeleton.find_bone("Port_Root")
		if root >= 0:
			return skeleton.global_transform * skeleton.get_bone_global_pose(root).origin
	return global_position


## World position of a strand's last bone, which is where the wire actually ends. The tests assert
## the wires reach what they hit by reading these, not by trusting the cable's own bookkeeping.
func tip_of(strand := 0) -> Vector3:
	if strand < 0 or strand >= _tips.size():
		return Vector3.ZERO
	return _tips[strand]


func is_live() -> bool:
	return state == State.OUT


func available() -> bool:
	return not _ready_failed and skeleton != null


# --- frame ------------------------------------------------------------------------------------


func _process(delta: float) -> void:
	if not available():
		return
	_time += delta
	_step_port(delta)
	_step_glow(delta)
	if state == State.OUT or (state == State.RETRACT and _history.size() > 1):
		_solve()
		_draw_crackle()
	else:
		_collapse()
		for strand in _crackle:
			strand.set_fade(0.0)
	_step_afterimage(delta)


func _step_port(delta: float) -> void:
	var speed := 1.0 / maxf(open_seconds, 0.01)
	open_amount = move_toward(open_amount, _open_target, speed * delta)
	var angle := deg_to_rad(open_degrees) * open_amount
	for name in [&"Port_ShutterA", &"Port_ShutterB"]:
		var index := skeleton.find_bone(name)
		if index < 0:
			continue
		var sign := -1.0 if String(name).ends_with("A") else 1.0
		skeleton.set_bone_pose_rotation(index, Quaternion(Vector3.UP, angle * sign))


func _step_glow(delta: float) -> void:
	if _glow_material == null:
		return
	var pulse := 1.0 + 0.35 * sin(_time * 34.0)
	var energy := lerpf(1.2, charge_glow * pulse, _glow)
	if state == State.OUT:
		energy = lerpf(energy, 4.0 * pulse, 0.5)
	_glow_material.emission_energy_multiplier = move_toward(
			_glow_material.emission_energy_multiplier, energy, delta * 40.0)


## Solves every strand along the trail from the muzzle to the tip.
func _solve() -> void:
	var base := muzzle_position()
	var spine := _spine(base)
	if spine.size() < 2:
		_collapse()
		return
	var frame := global_transform.basis.orthonormalized()
	for s in strands:
		var points := _strand_points(s, spine, frame)
		_pose_chain(s, points)


## Muzzle -> (delayed) trail -> tip, resampled to the strand's bone count.
func _spine(base: Vector3) -> PackedVector3Array:
	var raw := PackedVector3Array([base])
	for entry: Dictionary in _history:
		var p: Vector3 = entry.get("p", base)
		if p.distance_to(raw[raw.size() - 1]) > 0.05:
			raw.append(p)
	if raw.size() == 1 or raw[raw.size() - 1].distance_to(_tip) > 0.02:
		raw.append(_tip)
	var total := 0.0
	for i in raw.size() - 1:
		total += raw[i].distance_to(raw[i + 1])
	if total < 0.001:
		return PackedVector3Array([base, _tip])
	var wanted := segments + 1
	var out := PackedVector3Array()
	var step := total / (wanted - 1)
	var cursor := 0
	var walked := 0.0
	for i in wanted:
		var target := step * i
		while cursor < raw.size() - 2 and walked + raw[cursor].distance_to(raw[cursor + 1]) < target:
			walked += raw[cursor].distance_to(raw[cursor + 1])
			cursor += 1
		var segment := maxf(raw[cursor].distance_to(raw[cursor + 1]), 0.0001)
		var t := clampf((target - walked) / segment, 0.0, 1.0)
		out.append(raw[cursor].lerp(raw[cursor + 1], t))
	return out


## One strand's path: the spine plus its bore offset, a splay that grows mid-flight and a travelling
## wave, so the bundle reads as four separate wires crossing each other rather than one ribbon.
func _strand_points(s: int, spine: PackedVector3Array, frame: Basis) -> PackedVector3Array:
	var out := PackedVector3Array()
	var count := spine.size()
	var taut := 0.0
	if count >= 2:
		var straight := spine[0].distance_to(spine[count - 1])
		var length := 0.0
		for i in count - 1:
			length += spine[i].distance_to(spine[i + 1])
		taut = clampf(length / maxf(straight, 0.001) - 1.0, 0.0, 1.0)
	var phase := float(s) * 1.9
	var droop := lerpf(1.0, 0.45, taut)
	var outward := frame.x * (0.6 if s % 2 == 0 else -0.6) + frame.y * (0.5 if s < 2 else -0.5)
	outward = outward.normalized()
	var side := Vector3.UP.cross(spine[count - 1] - spine[0])
	if side.length_squared() < 0.0001:
		side = frame.z
	side = side.normalized()
	for i in count:
		var f := float(i) / maxf(count - 1, 1)
		var p := spine[i]
		var spread_at := spread * (0.35 + f * 1.6)
		var wave := sin(f * 5.2 - _time * 17.0 + phase) * whip * f * (1.0 - f) * 2.0
		p += outward * spread_at * 0.55 + side * wave
		p.y -= sag * (1.0 - f) * f * 2.0 * droop
		out.append(p)
	return out


func _pose_chain(s: int, points: PackedVector3Array) -> void:
	var chain: Array = _chain[s]
	var rest: Array = _rest[s]
	var local := PackedVector3Array()
	var inverse := skeleton.global_transform.affine_inverse()
	for p in points:
		local.append(inverse * p)
	var last := Vector3.ZERO
	for k in chain.size():
		var index: int = chain[k]
		var a: Vector3 = local[k]
		var b: Vector3 = local[mini(k + 1, local.size() - 1)]
		if k == chain.size() - 1:
			b = a + (a - local[maxi(k - 1, 0)]).normalized() * 0.02
		var delta := b - a
		var length := delta.length()
		if length < 0.0005:
			length = 0.0005
		var rest_pose: Transform3D = rest[k]
		var rest_y := rest_pose.basis.y.normalized()
		var rotation := Quaternion(rest_y, delta.normalized())
		var basis := Basis(rotation) * rest_pose.basis.orthonormalized()
		var stretch: float = length / maxf(float(_rest_len[s][k]), 0.0001)
		basis.y = basis.y * stretch
		skeleton.set_bone_global_pose_override(index, Transform3D(basis, a), 1.0, true)
		last = a
	if not _tips.is_empty():
		# The bones are resampled at eleven points for ten bones, so the tip is the path's own end:
		# reporting the last bone's head would leave `tip_of` a tenth of a wire short.
		_tips[s] = skeleton.global_transform * local[local.size() - 1]


## Wires home: every strand's bones sit collapsed at the muzzle, inside the drum.
func _collapse() -> void:
	var base := skeleton.global_transform.affine_inverse() * muzzle_position()
	for s in _chain.size():
		for index: int in _chain[s]:
			skeleton.set_bone_global_pose_override(index, Transform3D(Basis().scaled(Vector3(
					0.001, 0.001, 0.001)), base), 1.0, true)
		if not _tips.is_empty():
			_tips[s] = muzzle_position()


func _draw_crackle() -> void:
	if _crackle.is_empty():
		return
	var inverse := global_transform.affine_inverse()
	for s in _crackle.size():
		if s >= _chain.size():
			continue
		var local := PackedVector3Array()
		for k in _chain[s].size():
			var index: int = _chain[s][k]
			local.append(inverse * (skeleton.global_transform * skeleton.get_bone_global_pose(index).origin))
		_crackle[s].set_path(local)
		_crackle[s].set_fade(1.0 if state == State.OUT else 0.35)


# --- retract afterimage --------------------------------------------------------------------------


func _release_afterimage() -> void:
	if _ghost == null or _chain.is_empty():
		return
	var inverse := global_transform.affine_inverse()
	var local := PackedVector3Array()
	for k in _chain[0].size():
		var index: int = _chain[0][k]
		local.append(inverse * (skeleton.global_transform * skeleton.get_bone_global_pose(index).origin))
	_ghost.set_path(local)
	_ghost.set_fade(0.85)
	_ghost_left = 0.34


func _step_afterimage(delta: float) -> void:
	if _ghost == null or _ghost_left <= 0.0:
		return
	_ghost_left = maxf(_ghost_left - delta, 0.0)
	_ghost.set_fade(0.85 * (_ghost_left / 0.34))


func _play(key: StringName) -> void:
	if not is_inside_tree():
		return
	var engine: Node = get_node_or_null(^"/root/Audio")
	if engine == null or not engine.has_method(&"has_event"):
		return
	var event: StringName = AUDIO.get(key, &"")
	if event == &"" or not bool(engine.call(&"has_event", event)):
		return
	engine.call(&"play", event, muzzle_position())
