## Mounts the active weapon in the character's hand: a BoneAttachment3D on the right-hand grip for
## rigged characters (Grip markers per the design brief), a chest-height socket on the graybox
## placeholder. Adds weapon sway, recoil kick and the muzzle marker the ballistics read.
class_name WeaponHolder
extends Node3D

@export var grip_bone: StringName = &"RightHand_Grip"
@export var fallback_grip_bone: StringName = &"RightHand"
## The weapon model's own grip marker: the frame the animation clips solved the hand onto.
const GRIP_MARKER := &"Grip"
## Bone-local rotation that turns the weapon's Grip marker into the hand's hold.
@export var hold_rotation_deg := Vector3.ZERO
@export var hold_offset := Vector3.ZERO
## Bone-local basis for a rig whose Grip is authored in a non-identity fist frame (the WARDEN cast:
## see WardenModel.GRIP_BASIS). Applied instead of hold_rotation_deg when it is not identity.
@export var hold_basis := Basis.IDENTITY

var model_root: Node3D
var socket: Node3D
var current_model: Node3D
var current_scale := 1.0

var _kick := 0.0
var _sway := Vector3.ZERO
var _sway_target := Vector3.ZERO


func bind(target_model_root: Node3D) -> void:
	model_root = target_model_root
	_build_socket()


func _build_socket() -> void:
	if model_root == null:
		return
	if socket and is_instance_valid(socket):
		socket.queue_free()
	var skeleton := model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		for child in model_root.find_children("*", "Skeleton3D", true, false):
			skeleton = child as Skeleton3D
			break
	# A rig can carry an authored grip socket: an empty parented to the hand bone (`RightHand_Grip`)
	# that the animation clips were solved against — the clips put *that* frame on the weapon's own
	# Grip marker, so the weapon has to hang off it, not off the hand bone, or the gun sits turned in
	# the fist by however much the socket is rotated. Rigs without one (the WARDEN cast) fall back to
	# a bone attachment and their own GRIP_BASIS.
	var authored := skeleton.find_child(String(grip_bone), true, false) as Node3D if skeleton else null
	if authored and authored != skeleton:
		socket = authored
	elif skeleton and (skeleton.find_bone(grip_bone) >= 0 or skeleton.find_bone(fallback_grip_bone) >= 0):
		var attachment := BoneAttachment3D.new()
		attachment.name = "WeaponSocket"
		attachment.bone_name = grip_bone if skeleton.find_bone(grip_bone) >= 0 else fallback_grip_bone
		skeleton.add_child(attachment)
		socket = attachment
	else:
		var anchor := Node3D.new()
		anchor.name = "WeaponSocket"
		anchor.position = Vector3(0.24, 1.36, -0.34)
		model_root.add_child(anchor)
		socket = anchor
	if current_model and is_instance_valid(current_model):
		_reparent_current()


func equip(scene: PackedScene, model_scale := 1.0) -> Node3D:
	clear()
	if scene == null or socket == null:
		return null
	current_model = scene.instantiate() as Node3D
	current_scale = model_scale
	if hold_basis.is_equal_approx(Basis.IDENTITY):
		## The clips solve the *hand* onto the weapon's `Grip` marker, so the hand socket carries the
		## marker's frame — and a hard-surface weapon's grip is rarely square to its own bore (the
		## rifle's is 28 degrees off). Pinning the weapon's root to the socket (identity) therefore
		## holds every gun at the marker's angle instead of the bore's, which is a muzzle-up carry and
		## a sight line that cannot meet the gaze. Seating the marker on the socket reproduces the
		## pose the clip was authored against.
		var mount := Transform3D(Basis.from_euler(Vector3(deg_to_rad(hold_rotation_deg.x),
				deg_to_rad(hold_rotation_deg.y), deg_to_rad(hold_rotation_deg.z))), hold_offset)
		current_model.transform = mount * grip_mount(current_model)
		current_model.scale = Vector3.ONE * model_scale
	else:
		current_model.basis = hold_basis.scaled(Vector3.ONE * model_scale)
	current_model.position = hold_offset
	for node in current_model.find_children("*", "Node3D", true, false):
		if node is MeshInstance3D:
			(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	socket.add_child(current_model)
	return current_model


## The weapon's `Grip` marker frame relative to its own root, inverted: applied as the weapon's local
## transform, it puts the marker — not the model root — in the hand socket. Identity for a model
## without a `Grip` marker, which keeps a plain prop hanging exactly where it always hung.
func grip_mount(weapon: Node3D) -> Transform3D:
	var grip := weapon.find_child(GRIP_MARKER, true, false) as Node3D
	if grip == null:
		return Transform3D.IDENTITY
	var frame := Transform3D.IDENTITY
	var node: Node3D = grip
	while node != null and node != weapon:
		frame = node.transform * frame
		node = node.get_parent() as Node3D
	return frame.affine_inverse()


func _reparent_current() -> void:
	if current_model.get_parent():
		current_model.get_parent().remove_child(current_model)
	socket.add_child(current_model)


func clear() -> void:
	if is_instance_valid(current_model):
		current_model.queue_free()
	current_model = null


## World-space muzzle marker: the weapon model's Muzzle node, or the front of the barrel socket.
func muzzle() -> Node3D:
	if current_model == null:
		return socket
	var marker := current_model.find_child("Muzzle", true, false) as Node3D
	if marker:
		return marker
	return current_model


func kick_back(amount: float) -> void:
	_kick = maxf(_kick, amount)


func set_sway(pitch: float, turn: float) -> void:
	_sway_target = Vector3(clampf(pitch, -0.6, 0.6), clampf(turn, -0.6, 0.6), 0.0)


func _process(delta: float) -> void:
	_kick = move_toward(_kick, 0.0, delta * 6.0)
	_sway = _sway.lerp(_sway_target, 1.0 - exp(-10.0 * delta))
	if is_instance_valid(current_model):
		current_model.position = hold_offset + Vector3(0.0, 0.0, _kick * 0.06) + _sway * 0.02
