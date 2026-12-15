## Momentary global freeze on a connecting blow — the "hitstop" that sells a sword hit.
## Uses an unscaled timer so the freeze duration is real time, not simulation time.
class_name Hitstop
extends RefCounted

static var _active := 0


static func freeze(duration := 0.055, scale := 0.05) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	_active += 1
	Engine.time_scale = scale
	var timer := tree.create_timer(duration, true, false, true)
	timer.timeout.connect(func() -> void:
		_active = maxi(_active - 1, 0)
		if _active == 0:
			Engine.time_scale = 1.0)


static func is_frozen() -> bool:
	return _active > 0
