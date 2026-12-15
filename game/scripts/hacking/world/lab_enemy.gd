## A stand-in WARDEN actor for the hacking lab, written to the contract combat/AI will own, so the
## lab exercises the real interfaces before that thread lands: shock damage that stuns and can
## destroy, a sensor blind, hack_intel() for the target panel, and a reinforcement call that the
## jammed satellite genuinely blocks.
##
## Treat this as the reference implementation of docs/hacking-contracts.md "Enemies": replace it
## with the combat thread's actor and the hacking layer needs no change.
class_name LabEnemy
extends Node3D

signal died
signal reinforcement_called(success: bool)

const DEFAULT_MODEL := "res://assets/characters/enemies/gunner/gunner.glb"

@export var model_path := ""
@export var display_name := "WARDEN // HUNTER"
@export var archetype := "HUNTER"
@export var affiliation := "FACTION // WARDEN"
@export var abilities := PackedStringArray(["BURST FIRE", "CLOSE QUARTERS"])
@export var threat := 2
@export var max_health := 120.0
@export var patrol_axis := Vector3(1, 0, 0)
@export var patrol_length := 3.0
@export var patrol_period := 12.0
@export var sight_range := 18.0
@export var call_delay := 3.0
@export var calls_reinforcements := true
## Seconds of clear sight needed to go from unaware to certain, at full visibility.
@export var detect_seconds := 1.6

var health := 120.0
var is_alive := true
var stunned := false
var blinded := false
## Counters the smoke suite reads: did this actor try, and did the call get through?
var reinforcement_attempts := 0
var reinforcements_called := 0
## 0 unaware, 1 certain. The cloak slows the climb rather than hiding the runner outright, which is
## what the dagger's takedown and the cloak's degraded perception both hang on.
var suspicion := 0.0
var alerted := false

var _model: Node3D
var _body: StaticBody3D
var _centre: Node3D
var _label: Label3D
var _status: Label3D
var _sparks: GPUParticles3D
var _stun_t := 0.0
var _blind_t := 0.0
var _call_t := 0.0
var _t := 0.0
var _home := Vector3.ZERO
var _dead_t := 0.0


func _ready() -> void:
	add_to_group(&"enemies")
	health = max_health
	_home = position
	_build()
	_load_model()


func _build() -> void:
	_body = StaticBody3D.new()
	_body.name = "HitBody"
	_body.collision_layer = 4
	_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.85
	shape.shape = capsule
	shape.position = Vector3(0, 0.95, 0)
	_body.add_child(shape)
	add_child(_body)

	_centre = Node3D.new()
	_centre.name = "Centre"
	_centre.position = Vector3(0, 1.25, 0)
	add_child(_centre)

	_label = HackKit.label(self, display_name, Vector3(0, 2.28, 0), 0, 34, HackKit.BONE, true, true)
	_status = HackKit.label(self, "", Vector3(0, 2.12, 0), 0, 22, HackKit.SIGNAL_RED, true, true)

	_sparks = GPUParticles3D.new()
	_sparks.name = "Overload"
	_sparks.emitting = false
	_sparks.amount = 22
	_sparks.lifetime = 0.5
	_sparks.one_shot = true
	_sparks.explosiveness = 0.9
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0, 1, 0)
	process.spread = 120.0
	process.initial_velocity_min = 1.2
	process.initial_velocity_max = 4.0
	process.gravity = Vector3(0, -9.8, 0)
	process.scale_min = 0.02
	process.scale_max = 0.05
	_sparks.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var mat := HackKit.glow(Color("#FF1E9E"), 7.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	_sparks.draw_pass_1 = quad
	_sparks.position = Vector3(0, 1.2, 0)
	add_child(_sparks)


func _load_model() -> void:
	var path := model_path if not model_path.is_empty() else DEFAULT_MODEL
	var packed: PackedScene = load(path) if ResourceLoader.exists(path) else null
	_model = Node3D.new()
	_model.name = "Model"
	add_child(_model)
	if packed == null:
		# Placeholder silhouette in the faction's dark palette, so the lab reads without art.
		var shell := HackKit.paint(HackKit.GUNMETAL, 0.45)
		HackKit.box(_model, Vector3(0.62, 0.9, 0.36), Vector3(0, 1.15, 0), shell, "Torso")
		HackKit.box(_model, Vector3(0.36, 0.34, 0.34), Vector3(0, 1.78, 0), shell, "Head")
		HackKit.box(_model, Vector3(0.2, 0.85, 0.24), Vector3(-0.2, 0.42, 0), shell, "LegL")
		HackKit.box(_model, Vector3(0.2, 0.85, 0.24), Vector3(0.2, 0.42, 0), shell, "LegR")
		return
	var instance := packed.instantiate()
	_model.add_child(instance)


func _process(delta: float) -> void:
	_t += delta
	_stun_t = maxf(_stun_t - delta, 0.0)
	_blind_t = maxf(_blind_t - delta, 0.0)
	stunned = _stun_t > 0.0
	blinded = _blind_t > 0.0
	if not is_alive:
		_dead_t += delta
		if _model:
			_model.rotation.x = lerp_angle(_model.rotation.x, deg_to_rad(-78.0), 1.0 - exp(-6.0 * delta))
			_model.position.y = lerpf(_model.position.y, 0.28, 1.0 - exp(-6.0 * delta))
		if _label:
			_label.modulate = _label.modulate.lerp(Color(HackKit.SIGNAL_RED, 0.0), 1.0 - exp(-0.8 * delta))
		_status.text = ""
		return
	if stunned:
		# A hard jolt on the spot: the stagger has to read from a still frame.
		if _model:
			_model.rotation.z = sin(_t * 42.0) * 0.05
			_model.position = HackKit.jitter(0.03)
		return
	if _model:
		_model.rotation.z = lerp_angle(_model.rotation.z, 0.0, 1.0 - exp(-8.0 * delta))
		var offset := patrol_axis.normalized() * sin(_t / patrol_period * TAU) * patrol_length * 0.5
		position = _home + Vector3(offset.x, 0, offset.z)
	var player := _player()
	if player and not blinded:
		var flat := player.global_position - global_position
		flat.y = 0.0
		if flat.length() > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z), 1.0 - exp(-3.0 * delta))
	_update_perception(delta, player)
	_tick_reinforcements(delta, player)


## Perception with the cloak in the loop: effective sight range and suspicion rate both scale with
## how visible the runner actually is to this actor right now.
func _update_perception(delta: float, player: Node3D) -> void:
	if player == null or blinded:
		suspicion = maxf(suspicion - delta * 0.5, 0.0)
		alerted = suspicion >= 1.0
		return
	var visibility := Cloak.visibility_for(self, player)
	var effective_range := sight_range * lerpf(0.22, 1.0, visibility)
	var distance := global_position.distance_to(player.global_position)
	if distance > effective_range:
		suspicion = maxf(suspicion - delta * 0.35, 0.0)
	else:
		var to_player := (player.global_position - global_position)
		var facing := -global_basis.z
		var seen := facing.dot(Vector3(to_player.x, 0.0, to_player.z).normalized()) > 0.1
		# Suspect slowly until enough of the runner resolves: a shimmer at range is a maybe, not a
		# target. The curve keeps a cloaked runner at a sliver of suspicion and an open one fast.
		var clarity := pow(clampf((visibility - 0.2) / 0.8, 0.0, 1.0), 1.6)
		var rate := clarity * (1.6 if seen else 0.7)
		suspicion = clampf(suspicion + delta * rate / maxf(detect_seconds, 0.05), 0.0, 1.0)
	alerted = suspicion >= 1.0
	_update_suspicion_read(visibility)


func _update_suspicion_read(visibility: float) -> void:
	if _status == null or _status.text == "SENSORS BLIND" or _status.text.contains("REINFORCEMENTS"):
		return
	if suspicion >= 1.0:
		_status.modulate = HackKit.SIGNAL_RED
		_status.text = "ALERT"
	elif suspicion > 0.15:
		_status.modulate = HackKit.HAZARD_YELLOW
		_status.text = "%s  %02d%%" % ["SUSPICIOUS" if visibility > 0.45 else "SOMETHING THERE",
				roundi(suspicion * 100.0)]
	else:
		_status.text = ""


## The AI's backup call, which is exactly what the satellite jam has to block.
func _tick_reinforcements(delta: float, player: Node3D) -> void:
	if not calls_reinforcements or player == null or blinded or not alerted:
		_call_t = maxf(_call_t - delta * 0.5, 0.0)
		return
	if global_position.distance_to(player.global_position) > sight_range:
		_call_t = maxf(_call_t - delta, 0.0)
		return
	_call_t += delta
	if _call_t < call_delay:
		return
	_call_t = 0.0
	reinforcement_attempts += 1
	var blocked := Hacknet.satellite_jammed()
	if not blocked:
		reinforcements_called += 1
		Hacknet.ensure().raise_alert(_sector(), 1)
		_status.modulate = HackKit.SIGNAL_RED
		_status.text = "REINFORCEMENTS INBOUND"
	else:
		_status.modulate = HackKit.VIOLET
		_status.text = "CALL BLOCKED // NO UPLINK"
	reinforcement_called.emit(not blocked)
	var tween := create_tween()
	tween.tween_interval(2.4)
	tween.tween_callback(func(): if is_instance_valid(_status): _status.text = "")


func _sector() -> StringName:
	var level := get_tree().current_scene
	if level and level.has_method(&"sector_at"):
		return level.call(&"sector_at", global_position)
	return &"A"


func _player() -> Node3D:
	if not is_inside_tree():
		return null
	var nodes := get_tree().get_nodes_in_group(&"player")
	return nodes[0] as Node3D if not nodes.is_empty() else null


# --- the combat contract ------------------------------------------------------------------------

func apply_damage(amount: float, type: StringName, _source: Node, at: Vector3) -> void:
	if not is_alive:
		return
	health -= amount
	_damage_popup(at, amount, type)
	if type == &"shock":
		stun(0.9)
	if health <= 0.0:
		_die()


func take_damage(amount: float, type: StringName, source: Node, at: Vector3) -> void:
	apply_damage(amount, type, source, at)


func stun(seconds: float) -> void:
	if not is_alive:
		return
	_stun_t = maxf(_stun_t, seconds)


func blind(seconds: float) -> void:
	if not is_alive:
		return
	_blind_t = maxf(_blind_t, seconds)
	_status.modulate = HackKit.CYAN
	_status.text = "SENSORS BLIND"


## Lingering visual from a quickhack (the burst itself is spawned by the hacking layer).
func hack_effect(_id: StringName, duration: float, colour: Color) -> void:
	if _sparks:
		_sparks.restart()
		_sparks.emitting = true
	if _model:
		var tween := create_tween()
		tween.tween_property(_model, "scale", Vector3.ONE * 1.08, 0.08)
		tween.tween_property(_model, "scale", Vector3.ONE, 0.16)
	if duration > 0.0:
		_status.modulate = colour
		if _status.text.is_empty():
			_status.text = "LINKED"


func hack_intel() -> Dictionary:
	return {
		"id": name,
		"name": display_name,
		"archetype": archetype,
		"affiliation": affiliation,
		"abilities": abilities,
		"threat": threat,
		"hp": health,
		"max_hp": max_health,
		"state": "DOWN" if not is_alive else ("STUNNED" if stunned else ("BLIND" if blinded else "ACTIVE")),
		"position": global_position,
	}


func get_hack_target_position() -> Vector3:
	return _centre.global_position if _centre else global_position + Vector3.UP * 1.25


func health_fraction() -> float:
	return clampf(health / maxf(max_health, 1.0), 0.0, 1.0)


func _die() -> void:
	is_alive = false
	remove_from_group(&"enemies")
	_body.collision_layer = 0
	HackVFX.arc_burst(self, get_hack_target_position(), Color("#FF1E9E"), 1.4)
	died.emit()


## Floating damage text in the style guide's mono microtext.
func _damage_popup(at: Vector3, amount: float, type: StringName) -> void:
	if not is_inside_tree():
		return
	var label := HackKit.label(self, "%s %d" % [String(type).to_upper(), roundi(amount)], at, 0, 40,
			HackKit.MAGENTA if type == &"shock" else HackKit.BONE, true, true)
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "position", label.position + Vector3(0, 0.9, 0), 0.8)
	tween.tween_property(label, "modulate:a", 0.0, 0.8)
	tween.chain().tween_callback(label.queue_free)
