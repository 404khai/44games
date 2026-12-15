## Takedowns for both runners: a context prompt when the runner is behind an unaware WARDEN or in
## front of a staggered one, the two-actor takedown clip on its hit frame, the camera tightening,
## and the ID chip that comes off the target (during the clip or afterwards by pressing interact).
class_name TakedownSystem
extends Node

signal prompt_changed(visible: bool, text: String, target: Node)
signal takedown_started(target: Node)
signal takedown_resolved(target: Node)
signal takedown_finished(target: Node)
signal chip_dropped(chip: Node3D)
signal chip_retrieved(chip_id: StringName)

@export var reach := 2.3
@export var auto_retrieve_chip := false
@export var behind_dot := -0.15
@export var stagger_reach := 2.6

var player: ThirdPersonCharacter
var animator: CombatAnimation
var camera_rig: ShoulderCamera
var active := false
var target: Node3D
var current_chip: Node3D
var _resolved := false
var _behind := true
var _saved_camera := {}


func configure(
		new_player: ThirdPersonCharacter,
		new_animator: CombatAnimation,
		new_camera: ShoulderCamera
) -> void:
	player = new_player
	animator = new_animator
	camera_rig = new_camera
	animator.hit_frame.connect(_on_hit_frame)
	animator.finished.connect(_on_animation_finished)


func candidate() -> Node3D:
	if player == null or active:
		return null
	var best: Node3D = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Node3D
		if enemy == null or not is_instance_valid(enemy) or not enemy.has_method(&"takedown_state"):
			continue
		var state: StringName = enemy.call(&"takedown_state")
		if state == &"none":
			continue
		var distance := player.global_position.distance_to(enemy.global_position)
		var limit := stagger_reach if state == &"staggered" else reach
		if distance > limit:
			continue
		if state == &"unaware":
			var to_player := (player.global_position - enemy.global_position)
			to_player.y = 0.0
			var enemy_facing: Vector3 = enemy.call(&"get_facing")
			enemy_facing.y = 0.0
			if enemy_facing.length() < 0.01 or enemy_facing.normalized().dot(to_player.normalized()) > behind_dot:
				continue
		if distance < best_distance:
			best_distance = distance
			best = enemy
	if best:
		_behind = best.call(&"takedown_state") == &"unaware"
	return best


func can_take_down() -> bool:
	return candidate() != null


func try_takedown() -> bool:
	if active:
		return false
	var found := candidate()
	if found == null:
		return false
	target = found
	active = true
	_resolved = false
	var previous_position: Vector3 = player.global_position if player else Vector3.ZERO
	var enemy_facing: Vector3 = target.call(&"get_facing")
	enemy_facing.y = 0.0
	if enemy_facing.length() < 0.01:
		enemy_facing = Vector3.FORWARD
	enemy_facing = enemy_facing.normalized()
	var snap := target.global_position
	if not _behind:
		snap += enemy_facing * 1.15
	else:
		snap -= enemy_facing * 1.05
	snap.y = target.global_position.y
	if player:
		player.velocity = Vector3.ZERO
		player.global_position = snap
		player.model_root.rotation.y = atan2(-enemy_facing.x, -enemy_facing.z)
		player.camera_rig.snap_to(player.model_root.rotation.y)
		player.input_enabled = false
	if animator and not animator.play(&"takedown_behind" if _behind else &"takedown_front"):
		active = false
		target = null
		if player:
			player.input_enabled = true
			player.global_position = previous_position
		return false
	if target.has_method(&"begin_takedown"):
		target.call(&"begin_takedown", player)
	_tighten_camera()
	takedown_started.emit(target)
	prompt_changed.emit(false, "", null)
	return true


func _on_hit_frame(action: StringName) -> void:
	if not active or _resolved:
		return
	if action != &"takedown_behind" and action != &"takedown_front":
		return
	_resolved = true
	if target == null or not is_instance_valid(target):
		return
	if target.has_method(&"receive_takedown"):
		target.call(&"receive_takedown", player)
	var has_chip: bool = target.call(&"has_id_chip") if target.has_method(&"has_id_chip") else false
	if has_chip:
		if auto_retrieve_chip:
			chip_retrieved.emit(target.call(&"chip_id"))
		else:
			var chip := _spawn_chip(target)
			chip_dropped.emit(chip)
	takedown_resolved.emit(target)


func _on_animation_finished(action: StringName) -> void:
	if not active:
		return
	if action != &"takedown_behind" and action != &"takedown_front":
		return
	_end()


func _end() -> void:
	active = false
	_restore_camera()
	if player and is_instance_valid(player):
		player.input_enabled = true
		if not _resolved and target and is_instance_valid(target) and target.has_method(&"end_takedown"):
			target.call(&"end_takedown")
	takedown_finished.emit(target)
	target = null


## Pull the camera in for the clip: closer shoulder and a shorter boom, restored afterwards.
func _tighten_camera() -> void:
	if camera_rig == null:
		return
	_saved_camera = {
		&"shoulder": camera_rig.shoulder_offset,
		&"distance": camera_rig.distance,
		&"aim_distance": camera_rig.aim_distance,
	}
	camera_rig.shoulder_offset = 0.38
	camera_rig.distance = 1.55
	camera_rig.aim_distance = 1.2


func _restore_camera() -> void:
	if camera_rig == null or _saved_camera.is_empty():
		return
	camera_rig.shoulder_offset = _saved_camera[&"shoulder"]
	camera_rig.distance = _saved_camera[&"distance"]
	camera_rig.aim_distance = _saved_camera[&"aim_distance"]
	_saved_camera.clear()


func _spawn_chip(from: Node3D) -> Node3D:
	var chip := IdChip.new()
	var host: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	host.add_child(chip)
	chip.global_position = from.global_position + Vector3.UP * 1.15
	chip.setup(StringName(from.call(&"chip_id")) if from.has_method(&"chip_id") else &"captain")
	current_chip = chip
	return chip


## Press interact near a dropped chip to take it. Returns the chip id, or an empty StringName.
func try_collect_chip() -> StringName:
	if current_chip == null or not is_instance_valid(current_chip):
		current_chip = null
		for node in get_tree().get_nodes_in_group("id_chip"):
			current_chip = node as Node3D
			break
		if current_chip == null:
			return &""
	if player == null:
		return &""
	if player.global_position.distance_to(current_chip.global_position) > 2.4:
		return &""
	var id: StringName = current_chip.call(&"collect")
	chip_retrieved.emit(id)
	current_chip = null
	return id
