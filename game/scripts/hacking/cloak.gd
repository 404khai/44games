## The Neuromancer's cloak: near-invisibility, never true invisibility.
##
## The shell over the model is a fresnel overlay that is almost nothing at range and a readable bent
## outline up close, at speed, when attacking, or when an enemy is looking right at the spot. It runs
## on the same bandwidth pool as the cyber sight, so the two abilities compete for one resource, and
## any attack drops it (with a cooldown that stops it being a free disengage).
##
## Enemies do not go blind: they read visibility_for() and use it to shorten their sight range and
## slow their suspicion. AI threads use the same call.
class_name Cloak
extends Node3D

signal cloak_changed(active: bool)
signal cloak_broken(reason: StringName)

const SHADER := "res://resources/hacking/hack_cloak.gdshader"

## The live cloak, for AI's visibility_for() when it has no direct reference.
static var instance: Cloak

## Bandwidth per second while cloaked. The sight costs 12/s; together they empty the pool fast.
@export var drain_per_second := 16.0
## Seconds before the cloak can be raised again after it breaks.
@export var cooldown_seconds := 2.5
## Bandwidth needed to raise it.
@export var activation_floor := 12.0
## How visible the runner is to an enemy standing `distance` metres away, before conditions.
@export var base_visibility := 0.10
## Distance under which the shimmer starts to resolve, in metres.
@export var close_range := 7.0
## Speed (m/s) at which movement makes the shimmer obvious.
@export var speed_reveal := 4.5

var active := false
var player: Node3D
var sight: CyberSight
var cooldown_left := 0.0
var last_reason := &""

var _shells: Array[GeometryInstance3D] = []
var _originals: Dictionary = {}
var _cue: AudioStreamPlayer3D


func _ready() -> void:
	instance = self


## Visibility of `subject` to `observer`, 0 (unnoticeable) to 1 (plainly there). An inactive cloak
## reads 1.0, so AI can call this unconditionally.
static func visibility_for(observer: Node3D, subject: Node3D) -> float:
	if instance == null or not is_instance_valid(instance):
		return 1.0
	return instance.visibility_of(observer, subject)


func visibility_of(observer: Node3D, subject: Node3D) -> float:
	if not active or subject == null or observer == null:
		return 1.0
	var visibility := base_visibility
	var distance := observer.global_position.distance_to(subject.global_position)
	visibility += clampf(1.0 - distance / close_range, 0.0, 1.0) * 0.55
	var speed := 0.0
	if "velocity" in subject and subject.get("velocity") is Vector3:
		var velocity: Vector3 = subject.get("velocity")
		speed = Vector2(velocity.x, velocity.z).length()
	visibility += clampf(speed / speed_reveal, 0.0, 1.0) * 0.5
	# An enemy looking straight at the spot resolves more than one facing away.
	var to_subject := (subject.global_position - observer.global_position).normalized()
	var facing := -observer.global_transform.basis.z
	visibility += clampf(facing.dot(to_subject), 0.0, 1.0) * 0.22
	# Attacking always gives the runner away.
	if _attacking:
		visibility += 0.75
	return clampf(visibility, 0.02, 1.0)


var _attacking := false
var _attack_hold := 0.0

var _t := 0.0


func bind(target: Node3D, pool: CyberSight) -> void:
	player = target
	sight = pool
	instance = self


# --- state --------------------------------------------------------------------------------------

## Bandwidth the cloak and the sight share. The sight owns the pool.
func _pool() -> CyberSight:
	return sight


func can_raise() -> bool:
	if cooldown_left > 0.0 or player == null:
		return false
	var pool := _pool()
	if pool == null:
		return true
	return pool.bandwidth >= activation_floor and not pool.active


func raise() -> bool:
	if active or not can_raise():
		return false
	active = true
	_apply_shader(true)
	_play_cue(660.0, 0.16, 0.4)
	cloak_changed.emit(true)
	return true


func lower(reason := &"stowed") -> void:
	if not active:
		return
	active = false
	_apply_shader(false)
	_play_cue(320.0, 0.2, 0.3)
	last_reason = reason
	cloak_changed.emit(false)


## Anything loud drops the cloak: firing, a melee swing, starting a hack. AI and the rig call this.
func break_cloak(reason := &"detected") -> void:
	if not active:
		return
	lower(reason)
	cooldown_left = cooldown_seconds
	cloak_broken.emit(reason)


func notify_attack() -> void:
	_attacking = true
	_attack_hold = 0.55
	break_cloak(&"attack")


# --- frame --------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	if _attack_hold > 0.0:
		_attack_hold -= delta
		if _attack_hold <= 0.0:
			_attacking = false
	if not active:
		return
	if _pool() and _pool().active:
		# The sight cannot be raised over a cloak: one optical mode at a time.
		break_cloak(&"sight")
		return
	if _pool() and _pool().bandwidth <= 0.0:
		break_cloak(&"spent")
		return
	if _pool():
		# Through the sight's own spend path: a raw write here is refilled by the sight's recharge
		# in the same frame, which made the cloak free.
		_pool().draw_pool(drain_per_second * delta)
	_update_shell()


# --- visuals ------------------------------------------------------------------------------------

## Which meshes the shell rides on: the runner's own model, never devices or VFX.
func _model_meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if player == null:
		return out
	var model: Node = player.get("model_root")
	if model == null:
		return out
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var instance_node := node as MeshInstance3D
		if instance_node.name.begins_with("Hack") or instance_node.name.contains("Device"):
			continue
		out.append(instance_node)
	return out


func _apply_shader(enabled: bool) -> void:
	if player == null:
		return
	for mesh in _model_meshes():
		if enabled:
			if _originals.has(mesh):
				continue
			var overlay := ShaderMaterial.new()
			overlay.shader = load(SHADER)
			_originals[mesh] = {"overlay": mesh.material_overlay, "transparency": mesh.transparency}
			mesh.material_overlay = overlay
			mesh.transparency = 0.62
		else:
			if not _originals.has(mesh):
				continue
			var saved: Dictionary = _originals[mesh]
			mesh.material_overlay = saved.overlay
			mesh.transparency = saved.transparency
			_originals.erase(mesh)


## Rim intensity follows the same visibility an enemy would get from the runner's own camera side:
## close and moving reads, far and still does not.
func _update_shell() -> void:
	if player == null or _originals.is_empty():
		return
	var camera := _camera()
	var visibility := 0.25
	if camera:
		visibility = clampf(1.0 - camera.global_position.distance_to(player.global_position) / 9.0, 0.05, 0.9)
	var speed := 0.0
	if "velocity" in player and player.get("velocity") is Vector3:
		var velocity: Vector3 = player.get("velocity")
		speed = Vector2(velocity.x, velocity.z).length()
	visibility += clampf(speed / speed_reveal, 0.0, 1.0) * 0.35
	visibility += 0.25 * absf(sin(_t * 0.8))
	for mesh in _originals.keys():
		if not is_instance_valid(mesh):
			continue
		var overlay: ShaderMaterial = (mesh as MeshInstance3D).material_overlay as ShaderMaterial
		if overlay:
			overlay.set_shader_parameter("visibility", clampf(visibility, 0.0, 1.0))


func _camera() -> Camera3D:
	if player == null:
		return null
	var rig: Node = player.get("camera_rig") if "camera_rig" in player else null
	return rig.get("camera") as Camera3D if rig else null


# --- the cue ------------------------------------------------------------------------------------

## A short synthesised chirp stands in for a cloak sound until the audio thread lands one. Rising
## on raise, falling on drop, so the state change is audible without looking at the HUD.
func _play_cue(frequency: float, seconds: float, gain: float) -> void:
	if not is_inside_tree():
		return
	if _cue == null or not is_instance_valid(_cue):
		_cue = AudioStreamPlayer3D.new()
		_cue.name = "CloakCue"
		_cue.unit_size = 4.0
		add_child(_cue)
	_cue.stream = _chirp(frequency, seconds, gain)
	_cue.play()


func _chirp(frequency: float, seconds: float, gain: float) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / rate
		var envelope := exp(-t * 9.0) * minf(t * 60.0, 1.0)
		var sweep := sin(TAU * (frequency + 180.0 * t) * t)
		var sample := sweep * envelope * gain
		var value := int(clampf(sample, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream
