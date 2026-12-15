## Killshot's weapon slot. It hangs off a hand grip socket, seats an equipped weapon so the
## weapon's own Grip node sits exactly in the socket frame, and drives that weapon's detachable
## magazine through the reload clip's mag-out / mag-in window so the magazine follows the hand.
class_name KillshotWeaponRig
extends Node3D

const RELOAD_CLIPS := {"pistol": "KS_Pistol_Reload", "rifle": "KS_Rifle_Reload"}
const DROP := {"pistol": 0.19, "rifle": 0.16}
const TILT := {"pistol": 0.35, "rifle": 0.28}

var kind := ""
var weapon: Node3D
var magazine: Node3D
var _mag_rest := Transform3D.IDENTITY
var _mag_out := Vector3.DOWN
var _player: AnimationPlayer
var _socket: Node3D

func _ready() -> void:
	_bind_socket()

func _bind_socket() -> void:
	var model := get_parent()
	if model == null:
		return
	var found := model.find_child("*Hand_Grip", true, false) as Node3D
	if found:
		_socket = found
		reparent(_socket, false)

## How far the magazine has left its socket, 0 seated .. 1 fully out, keyed to the reload clip's
## normalised time: the support hand releases it early, pulls it clear, then seats it again.
static func magazine_drop(phase: float) -> float:
	if phase <= 0.08 or phase >= 0.80:
		return 0.0
	if phase < 0.30:
		return smoothstep(0.08, 0.30, phase)
	if phase <= 0.62:
		return 1.0
	return 1.0 - smoothstep(0.62, 0.80, phase)

func equip(weapon_scene: PackedScene, weapon_kind: String, player: AnimationPlayer) -> void:
	stow()
	if weapon_scene == null or _socket == null:
		return
	kind = weapon_kind
	_player = player
	weapon = weapon_scene.instantiate()
	_socket.add_child(weapon)
	var grip := weapon.find_child("Grip", true, false) as Node3D
	if grip:
		weapon.transform = grip.transform.affine_inverse()
	magazine = weapon.find_child("*Magazine", true, false) as Node3D
	while magazine and magazine.get_child_count() > 0 and (magazine as Node3D).get_child(0) is Node3D:
		break
	if magazine:
		_mag_rest = magazine.transform
		# the magazine leaves along its own well: socket -> magazine at rest
		var well := weapon.find_child("Magazine_Socket", true, false) as Node3D
		if well:
			var out := _mag_rest.origin - well.transform.origin
			if out.length() > 0.001:
				_mag_out = out.normalized()

func stow() -> void:
	if weapon:
		weapon.queue_free()
	weapon = null
	magazine = null
	kind = ""
	_player = null

func reload_phase() -> float:
	if _player == null or kind == "":
		return 0.0
	if _player.current_animation != RELOAD_CLIPS.get(kind, ""):
		return 0.0
	var clip := _player.get_animation(_player.current_animation)
	if clip == null:
		return 0.0
	return _player.current_animation_position / maxf(clip.length, 0.001)

func _process(_delta: float) -> void:
	if magazine == null:
		return
	var out := magazine_drop(reload_phase())
	var tilt: float = float(TILT.get(kind, 0.3)) * out
	magazine.transform = Transform3D(
		_mag_rest.basis.rotated(Vector3.RIGHT, tilt),
		_mag_rest.origin + _mag_out * float(DROP.get(kind, 0.16)) * out)
