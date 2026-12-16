## Builds head / torso / limb hitboxes onto any SkeletonProfileHumanoid rig by pinning an Area3D to
## each bone, and hides the matching armour plates when they break. Character-agnostic: the player
## and every WARDEN archetype share it.
class_name HitboxRig
extends Node3D

const ZONE_TABLE: Array[Dictionary] = [
	{"bone": &"Head", "zone": DamageInfo.Zone.HEAD, "size": Vector3(0.22, 0.26, 0.24), "offset": Vector3(0.0, 0.10, 0.0)},
	{"bone": &"UpperChest", "zone": DamageInfo.Zone.TORSO, "size": Vector3(0.50, 0.34, 0.32), "offset": Vector3(0.0, 0.10, 0.0)},
	{"bone": &"Spine", "zone": DamageInfo.Zone.TORSO, "size": Vector3(0.40, 0.30, 0.30), "offset": Vector3(0.0, 0.06, 0.0)},
	{"bone": &"Hips", "zone": DamageInfo.Zone.TORSO, "size": Vector3(0.38, 0.34, 0.30), "offset": Vector3(0.0, 0.04, 0.0)},
	{"bone": &"LeftUpperArm", "zone": DamageInfo.Zone.LIMB, "size": Vector3(0.16, 0.28, 0.17), "offset": Vector3(0.0, -0.13, 0.0)},
	{"bone": &"RightUpperArm", "zone": DamageInfo.Zone.LIMB, "size": Vector3(0.16, 0.28, 0.17), "offset": Vector3(0.0, -0.13, 0.0)},
	{"bone": &"LeftLowerArm", "zone": DamageInfo.Zone.LIMB, "size": Vector3(0.12, 0.26, 0.13), "offset": Vector3(0.0, -0.12, 0.0)},
	{"bone": &"RightLowerArm", "zone": DamageInfo.Zone.LIMB, "size": Vector3(0.12, 0.26, 0.13), "offset": Vector3(0.0, -0.12, 0.0)},
	{"bone": &"LeftUpperLeg", "zone": DamageInfo.Zone.LIMB, "size": Vector3(0.18, 0.38, 0.20), "offset": Vector3(0.0, -0.19, 0.0)},
	{"bone": &"RightUpperLeg", "zone": DamageInfo.Zone.LIMB, "size": Vector3(0.18, 0.38, 0.20), "offset": Vector3(0.0, -0.19, 0.0)},
	{"bone": &"LeftLowerLeg", "zone": DamageInfo.Zone.LIMB, "size": Vector3(0.15, 0.36, 0.16), "offset": Vector3(0.0, -0.18, 0.0)},
	{"bone": &"RightLowerLeg", "zone": DamageInfo.Zone.LIMB, "size": Vector3(0.15, 0.36, 0.16), "offset": Vector3(0.0, -0.18, 0.0)},
]

## Plate id -> mesh-name fragment of the plates that visually break with it.
const PLATE_MESH_HINTS := {
	&"head": "Head",
	&"chest": "UpperChest",
	&"pauldron_l": "LeftPauldron",
	&"pauldron_r": "RightPauldron",
}

var health: HealthComponent
## Hard-shell runner (a WARDEN): rounds spark off its plate. Unarmoured bodies bleed instead.
@export var armoured := true
var skeleton: Skeleton3D
var hitboxes: Array[Hitbox] = []
var model: Node3D
var _attachments: Array[BoneAttachment3D] = []


## Bind hitboxes to a model's skeleton. Safe to call again after a model swap.
func build(target_model: Node3D, target_health: HealthComponent, height_scale := 1.0) -> void:
	clear()
	if target_model == null:
		return
	model = target_model
	health = target_health
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		for child in model.find_children("*", "Skeleton3D", true, false):
			skeleton = child as Skeleton3D
			break
	if skeleton == null:
		_build_fallback(height_scale)
		return
	for entry in ZONE_TABLE:
		var bone: StringName = entry[&"bone"]
		if skeleton.find_bone(bone) < 0:
			continue
		var attachment := BoneAttachment3D.new()
		attachment.name = "HB_%s" % bone
		attachment.bone_name = bone
		skeleton.add_child(attachment)
		var box := BoxShape3D.new()
		var size: Vector3 = entry[&"size"]
		box.size = size * height_scale
		var zone := Hitbox.new()
		zone.name = "Zone_%s" % bone
		# What a round or a blade struck: hard-shell runners spark off their plate, everything else
		# bleeds. VfxBridge.surface_for() reads this.
		zone.set_meta(&"vfx_surface", VFX.Surface.ARMOR if armoured else VFX.Surface.FLESH)
		zone.bone = bone
		zone.zone = entry[&"zone"]
		zone.health = health
		zone.body = model
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position = (entry[&"offset"] as Vector3) * height_scale
		zone.add_child(shape)
		attachment.add_child(zone)
		hitboxes.append(zone)
		_attachments.append(attachment)
	if health and not health.plate_broken.is_connected(_on_plate_broken):
		health.plate_broken.connect(_on_plate_broken)


## Graybox stand-in for models without a skeleton yet (the placeholder runner): three stacked
## zones where the rigged hitboxes would sit, so damage works today and swaps to the real rig.
func _build_fallback(height_scale: float) -> void:
	var fallback := [
		{"name": "Head", "zone": DamageInfo.Zone.HEAD, "y": 1.72, "size": Vector3(0.26, 0.28, 0.28)},
		{"name": "Torso", "zone": DamageInfo.Zone.TORSO, "y": 1.28, "size": Vector3(0.5, 0.62, 0.34)},
		{"name": "Legs", "zone": DamageInfo.Zone.LIMB, "y": 0.6, "size": Vector3(0.42, 0.9, 0.32)},
	]
	for entry in fallback:
		var zone := Hitbox.new()
		zone.name = "Zone_%s" % entry["name"]
		zone.bone = StringName(entry["name"])
		zone.zone = entry["zone"]
		zone.health = health
		zone.body = model
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = (entry["size"] as Vector3) * height_scale
		shape.shape = box
		shape.position = Vector3(0.0, float(entry["y"]) * height_scale, 0.0)
		zone.add_child(shape)
		add_child(zone)
		hitboxes.append(zone)
	if health and not health.plate_broken.is_connected(_on_plate_broken):
		health.plate_broken.connect(_on_plate_broken)


func clear() -> void:
	for attachment in _attachments:
		if is_instance_valid(attachment):
			attachment.queue_free()
	for box in hitboxes:
		if is_instance_valid(box) and box.get_parent() == self:
			box.queue_free()
	_attachments.clear()
	hitboxes.clear()


## Physics RIDs of every zone. A ray fired from inside the body it belongs to — a muzzle a hand's
## width from the chest, an aim ray seated on the sights — has to skip them, or it stops on its own
## owner and the round is spent as friendly fire that deals nothing.
func rids() -> Array[RID]:
	var out: Array[RID] = []
	for box in hitboxes:
		if is_instance_valid(box):
			out.append(box.get_rid())
	return out


func hitbox_for_bone(bone: StringName) -> Hitbox:
	for box in hitboxes:
		if box.bone == bone:
			return box
	return null


## Zone a world point falls into, for scripted damage (fall damage, explosives, blast radii).
func zone_at(point: Vector3) -> Hitbox:
	var best: Hitbox = null
	var best_distance := INF
	for box in hitboxes:
		var d := box.global_position.distance_squared_to(point)
		if d < best_distance:
			best_distance = d
			best = box
	return best


func _on_plate_broken(plate_id: StringName, _bone: StringName) -> void:
	var hint: String = PLATE_MESH_HINTS.get(plate_id, "")
	if hint == "" or model == null:
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.name.contains(hint) and mesh.name.contains("Plate"):
			mesh.visible = false
