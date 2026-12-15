## The Neuromancer's dagger: a light close-quarters blade with a quick slash, a short stab and a
## backstab takedown that pairs with the cloak. Draws and stows cleanly, and lands damage through the
## same enemy contract as every other weapon (type "blade"), so the combat thread owns the reaction.
##
## The model lands from CAPY-18 at game/assets/weapons/dagger/dagger.glb with a "Grip" marker; until
## then a palette placeholder is built here. Animation runs through the shared interface used by the
## other weapons: player.action_triggered(&"melee") plus the AnimationTree parameters listed in
## docs/hacking-contracts.md.
class_name Dagger
extends Node3D

signal drawn_changed(drawn: bool)
signal hit(target: Node, damage: float, kind: StringName)
signal takedown(target: Node)

const MODEL_PATHS := [
	"res://assets/weapons/dagger/dagger.glb",
	"res://assets/weapons/dagger/dagger.tscn",
]
const SLASH_DAMAGE := 24.0
const STAB_DAMAGE := 36.0
const BACKSTAB_DAMAGE := 140.0
const SLASH_COOLDOWN := 0.38
const STAB_COOLDOWN := 0.55
const REACH := 1.9
const BACKSTAB_REACH := 1.75

var drawn := false
var player: Node3D
var cooldown := 0.0
var last_kind: StringName = &""

var _model: Node3D
var _mount: Node3D
var _swing := 0.0


func _ready() -> void:
	_build()


func bind(target: Node3D) -> void:
	player = target
	rebind_hand()


func _build() -> void:
	_model = _load_model()
	if _model == null:
		_model = _build_placeholder()
	_model.visible = false
	add_child(_model)


func _load_model() -> Node3D:
	for path in MODEL_PATHS:
		if not ResourceLoader.exists(path):
			continue
		var packed := load(path)
		if packed is PackedScene:
			var instance := (packed as PackedScene).instantiate() as Node3D
			_attach_grip(instance)
			return instance
	return null


## The authored Grip marker is the attach point: reverse its transform into the blade's root, the
## same convention the other weapons use.
func _attach_grip(instance: Node3D) -> void:
	var grip := instance.find_child("Grip", true, false) as Node3D
	if grip:
		instance.transform = instance.transform * grip.transform.affine_inverse()


## Until CAPY-18 lands: a slim blade in the palette, so the swing and the hit read in the lab.
func _build_placeholder() -> Node3D:
	var root := Node3D.new()
	root.name = "DaggerPlaceholder"
	root.position = Vector3(0.0, 0.0, -0.12)
	var steel := HackKit.metal(Color("#B5BABD"), 0.18)
	var grip := HackKit.paint(HackKit.GRAPHITE, 0.8)
	HackKit.box(root, Vector3(0.035, 0.012, 0.26), Vector3(0, 0, -0.19), steel, "Blade")
	HackKit.box(root, Vector3(0.012, 0.02, 0.05), Vector3(0, 0, -0.32), steel, "Point")
	HackKit.box(root, Vector3(0.07, 0.02, 0.03), Vector3(0, 0, -0.06), grip, "Guard")
	HackKit.box(root, Vector3(0.028, 0.03, 0.12), Vector3(0, 0, 0.0), grip, "Handle")
	HackKit.label(root, "NK-7", Vector3(0.02, 0.008, -0.02), 0, 22, HackKit.ACID)
	return root


func _hands_root() -> Node3D:
	if player == null:
		return null
	var skeleton := player.find_child("*Skeleton*", true, false) as Skeleton3D
	if skeleton:
		for index in skeleton.get_bone_count():
			var bone := String(skeleton.get_bone_name(index))
			if bone in ["RightHand", "Hand.R", "mixamorig:RightHand"]:
				var attachment := BoneAttachment3D.new()
				attachment.name = "DaggerHand"
				attachment.bone_idx = index
				skeleton.add_child(attachment)
				return attachment
	return player.get("model_root") as Node3D if "model_root" in player else null


func rebind_hand() -> void:
	var root := _hands_root()
	if root == null or _model == null:
		return
	if _mount and is_instance_valid(_mount):
		_mount.queue_free()
	_mount = Node3D.new()
	_mount.name = "DaggerMount"
	_mount.position = Vector3(0.06, 0.06, -0.04)
	_mount.rotation = Vector3(deg_to_rad(82.0), 0.0, deg_to_rad(-18.0))
	root.add_child(_mount)
	if _model.get_parent() != null:
		_model.get_parent().remove_child(_model)
	_mount.add_child(_model)
	_model.visible = drawn


# --- state --------------------------------------------------------------------------------------

func draw() -> void:
	if drawn:
		return
	drawn = true
	if _model:
		_model.visible = true
	drawn_changed.emit(true)


func stow() -> void:
	if not drawn:
		return
	drawn = false
	if _model:
		_model.visible = false
	drawn_changed.emit(false)


func is_drawn() -> bool:
	return drawn


# --- attacks ------------------------------------------------------------------------------------

## The melee press: draws the blade if it is stowed, otherwise swings. Returns what happened, so the
## HUD and the smoke suite can read it without guessing.
func melee(aiming := false) -> StringName:
	if not drawn:
		draw()
		return &"draw"
	if cooldown > 0.0:
		return &"cooldown"
	var target := _target_in_front()
	if target and _can_backstab(target):
		return backstab(target)
	if target:
		return _strike(target, STAB_DAMAGE if aiming else SLASH_DAMAGE, &"stab" if aiming else &"slash",
				STAB_COOLDOWN if aiming else SLASH_COOLDOWN)
	_swing_now()
	_anim(&"slash")
	return &"miss"


func _strike(target: Node, damage: float, kind: StringName, wait: float) -> StringName:
	cooldown = wait
	last_kind = kind
	_swing_now()
	_swing_vfx(kind)
	_anim(kind)
	QuickhackEffects.apply_damage(target, damage, &"blade", player, QuickhackEffects.centre(target as Node3D))
	if target.has_method(&"hack_effect"):
		target.call(&"hack_effect", kind, 0.3, HackKit.STEEL)
	hit.emit(target, damage, kind)
	return kind


## The takedown: from behind, on an enemy that has not seen the runner. Pairs with the cloak, and
## the blade's stealth payoff is the point of carrying it at all.
func backstab(target: Node) -> StringName:
	cooldown = 1.0
	last_kind = &"takedown"
	_swing_now()
	_swing_vfx(&"takedown")
	_anim(&"takedown")
	QuickhackEffects.apply_damage(target, BACKSTAB_DAMAGE, &"blade", player,
			QuickhackEffects.centre(target as Node3D))
	if target.has_method(&"stun"):
		target.call(&"stun", 6.0)
	hit.emit(target, BACKSTAB_DAMAGE, &"takedown")
	takedown.emit(target)
	return &"takedown"


func _target_in_front() -> Node:
	if player == null or not is_inside_tree():
		return null
	var eye := player.global_position + Vector3.UP * 1.2
	var forward := -player.global_transform.basis.z
	var model: Node = player.get("model_root") if "model_root" in player else null
	if model is Node3D:
		forward = -(model as Node3D).global_basis.z
	var best: Node = null
	var best_dot := 0.5
	for node in QuickhackEffects.enemies_near(eye, REACH, []):
		if not node is Node3D:
			continue
		var to := (node as Node3D).global_position - eye
		to.y = 0.0
		if to.length() < 0.05:
			continue
		var dot := forward.dot(to.normalized())
		if dot > best_dot:
			best_dot = dot
			best = node
	return best


func _can_backstab(target: Node) -> bool:
	if target == null or not target is Node3D:
		return false
	var enemy := target as Node3D
	if enemy.global_position.distance_to(player.global_position) > BACKSTAB_REACH:
		return false
	var enemy_forward := -enemy.global_transform.basis.z
	var to_player := player.global_position - enemy.global_position
	to_player.y = 0.0
	if enemy_forward.dot(to_player.normalized()) > -0.35:
		return false
	if "alerted" in target and bool(target.get("alerted")):
		return false
	if "suspicion" in target and float(target.get("suspicion")) > 0.6:
		return false
	return true


# --- presentation -------------------------------------------------------------------------------

func _process(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if _swing > 0.0:
		_swing = maxf(_swing - delta * 3.2, 0.0)
		if _model:
			_model.rotation.z = sin(_swing * PI) * 0.9


func _swing_now() -> void:
	_swing = 1.0


func _swing_vfx(kind: StringName) -> void:
	if player == null:
		return
	var spawner := VFXSpawner.instance
	if spawner and find_child("Blade", true, false) is Node3D:
		spawner.call(&"spawn_sword_trail", find_child("Blade", true, false)) if spawner.has_method(
				&"spawn_sword_trail") else null
	if kind == &"takedown":
		HackVFX.node_pulse(player, player.global_position + Vector3.UP * 1.2, HackKit.ACID, 1.0)


## The animation interface: the signal and parameter names the other weapons use. Parameters a rig
## has not authored are skipped rather than warned about.
func _anim(kind: StringName) -> void:
	if player == null or not "animation_tree" in player:
		return
	var tree: AnimationTree = player.get("animation_tree") if player.get("animation_tree") else null
	if tree == null or not is_instance_valid(tree):
		return
	for param in ["parameters/conditions/melee", "parameters/conditions/attacking"]:
		if tree.get(param) != null:
			tree.set(param, true)
	if tree.get("parameters/melee/variant") != null:
		tree.set("parameters/melee/variant", {&"slash": 0, &"stab": 1, &"takedown": 2}.get(kind, 0))
	# rigs whose melee chain is one state with four cuts take the cut by name instead
	if tree.get("parameters/melee/variant/transition_request") != null:
		tree.set("parameters/melee/variant/transition_request",
				{&"slash": &"slash", &"stab": &"stab", &"takedown": &"backstab"}.get(kind, &"slash"))
