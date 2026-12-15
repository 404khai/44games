## Boot-sequence motion for the shell (§6.3): panels and rows come up in a staggered 140-200 ms
## slide with a short type-on for captions, and a screen can be skipped instantly by input.
class_name BootSequence
extends Node

var _stages: Array[Dictionary] = []
var _typing: Array[Dictionary] = []
var _tweens: Array[Tween] = []
var _playing := false


func stage(control: Control, delay := 0.0, from := 20.0) -> BootSequence:
	if control == null:
		return self
	_stages.append({"control": control, "delay": delay, "from": from})
	return self


func type_on(label: Label, delay := 0.0, characters_per_second := 120.0) -> BootSequence:
	if label == null:
		return self
	_typing.append({"label": label, "delay": delay, "cps": characters_per_second, "text": label.text})
	return self


func play() -> void:
	_playing = true
	for entry in _stages:
		var control: Control = entry.control
		var from: float = entry.from
		control.modulate.a = 0.0
		# A container owns its children's positions; sliding them there fights layout and stacks
		# every row in one spot, so container children only fade. Centre/right/bottom anchored
		# controls are positioned by their anchors too: sliding those moved the crosshair off screen.
		var slidable := control.get_parent() is not Container and _is_top_left_anchored(control)
		control.set_meta(&"boot_offset", from if slidable else 0.0)
		# Where the control belongs, so a skip can put it back instead of leaving the slide undone.
		control.set_meta(&"boot_home", control.position.y)
		if slidable:
			control.position.y += from
		var tween := create_tween()
		tween.tween_interval(float(entry.delay))
		tween.set_parallel(true)
		tween.tween_property(control, ^"modulate:a", 1.0, 0.18)
		if slidable:
			var start := control.position.y - from
			tween.tween_property(control, ^"position:y", start, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tweens.append(tween)
	for entry in _typing:
		var label: Label = entry.label
		var full: String = entry.text
		label.text = ""
		var tween := create_tween()
		tween.tween_interval(float(entry.delay))
		for i in full.length():
			tween.tween_callback(func() -> void: label.text = full.substr(0, i + 1))
			tween.tween_interval(1.0 / float(entry.cps))
		_tweens.append(tween)


func _is_top_left_anchored(control: Control) -> bool:
	var preset := control.anchors_preset
	return preset == Control.PRESET_TOP_LEFT or preset == Control.PRESET_TOP_WIDE


func playing() -> bool:
	return _playing and not _tweens.is_empty()


func skip() -> void:
	for tween in _tweens:
		if tween.is_valid():
			tween.kill()
	_tweens.clear()
	for entry in _stages:
		var control: Control = entry.control
		control.modulate.a = 1.0
		if control.has_meta(&"boot_home"):
			control.position.y = float(control.get_meta(&"boot_home"))
	for entry in _typing:
		var label: Label = entry.label
		label.text = entry.text
	_playing = false
