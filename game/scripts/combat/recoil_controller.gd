## Camera recoil that actually moves the aim: each shot kicks the shoulder camera's yaw/pitch, then
## the rig unwinds the kick over its recovery rate, so sustained fire climbs and settling aims
## returns to where the player pointed. The weapon model also punches back through the holder.
class_name RecoilController
extends Node

var rig: ShoulderCamera
var camera: Camera3D
var rng := RandomNumberGenerator.new()

var _pending_yaw := 0.0
var _pending_pitch := 0.0
var _recovery := 7.0
var _punch := 0.0
var _punch_decay := 9.0
var _kick_accumulator := 0.0


func bind(target_rig: ShoulderCamera, seed := 0) -> void:
	rig = target_rig
	if rig:
		camera = rig.camera
	rng.seed = seed


## pitch_deg / yaw_deg are degrees for this shot; recovery is degrees per second of unwind.
func kick(pitch_deg: float, yaw_deg: float, recovery := 7.0, punch := 0.02) -> void:
	if rig == null:
		return
	_kick_accumulator = minf(_kick_accumulator + 1.0, 6.0)
	var climb := 1.0 + _kick_accumulator * 0.12
	var pitch := deg_to_rad(pitch_deg * climb)
	var yaw := deg_to_rad(rng.randf_range(-yaw_deg, yaw_deg) * climb)
	rig.add_look(yaw, pitch)
	_pending_yaw += yaw
	_pending_pitch += pitch
	_recovery = maxf(recovery, 0.5)
	_punch = maxf(_punch, punch)


## Push the aim somewhere else without unwinding it (a takedown, a hit), e.g. a flinch.
func nudge(yaw_deg: float, pitch_deg: float) -> void:
	if rig == null:
		return
	rig.add_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))


func _process(delta: float) -> void:
	if rig == null:
		return
	if absf(_pending_pitch) > 0.0001 or absf(_pending_yaw) > 0.0001:
		var step := deg_to_rad(_recovery) * delta
		var pitch_step := clampf(_pending_pitch, -step, step)
		var yaw_step := clampf(_pending_yaw, -step, step)
		rig.add_look(-yaw_step, -pitch_step)
		_pending_pitch -= pitch_step
		_pending_yaw -= yaw_step
	if _kick_accumulator > 0.0:
		_kick_accumulator = move_toward(_kick_accumulator, 0.0, delta * 2.0)
	if camera:
		_punch = move_toward(_punch, 0.0, delta * _punch_decay * _punch + delta * 0.02)
		camera.v_offset = _punch * 0.35
		camera.h_offset = _punch * 0.12
