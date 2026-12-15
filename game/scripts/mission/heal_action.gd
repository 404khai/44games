## The medkit use: a short commitment during which the runner cannot drive. Plays a "heal" clip
## from the model when the animation set has one, otherwise an injection pose on the model root.
class_name HealAction
extends Node

signal finished

@export var duration := 0.95
@export var health_restore := 45.0

var playing := false


func play(player: ThirdPersonCharacter) -> void:
	if playing or player == null:
		return
	playing = true
	if player.animation_tree and player.animation_tree.has_method(&"travel"):
		player.animation_tree.call(&"travel", &"parameters/heal")
	var locked := player.input_enabled
	player.input_enabled = false
	var model := player.model_root
	var start_y := model.position.y
	var start := Time.get_ticks_msec()
	var span := maxi(int(duration * 1000.0), 1)
	while is_instance_valid(model) and Time.get_ticks_msec() - start < span:
		await get_tree().process_frame
		var t := clampf(float(Time.get_ticks_msec() - start) / float(span), 0.0, 1.0)
		model.position.y = start_y - sin(t * PI) * 0.09
		model.rotation.z = sin(t * PI) * deg_to_rad(7.0)
	if is_instance_valid(model):
		model.position.y = start_y
		model.rotation.z = 0.0
	player.input_enabled = locked
	playing = false
	finished.emit()
