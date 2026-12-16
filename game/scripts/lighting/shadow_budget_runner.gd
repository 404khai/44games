## Applies the shadow budget every few frames: the lights whose shadow the player can see cast, the
## rest keep their light and lose only the shadow map.
##
## It runs as an autoload because the budget belongs to the frame, not to a level: the campaign, the
## opening cinematic and the capture rigs all render the same works, and none of them should have to
## remember to ask for it. `enabled = false` (or `--no-light-budget` on the command line) puts every
## light back to the shadow flag it was authored with, which is how an A/B frame is measured.
extends Node

var enabled := true

## Lights the budget has seen, and whether they were authored to cast. The runner turns shadows off
## at runtime, so the authored flag has to be remembered the first time each light is seen.
var _authored: Dictionary = {}
## The lights holding a shadow from the last selection, for the hysteresis window.
var _casting: Array[Light3D] = []
var _dirty := true
var _timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = not Game.cli_flag("no-light-budget")
	get_tree().node_added.connect(_on_node_added)
	get_tree().node_removed.connect(_on_node_added)
	if not enabled:
		set_process(false)


func _on_node_added(_node: Node) -> void:
	_dirty = true


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = ShadowBudget.UPDATE_INTERVAL
	if _dirty:
		_collect()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var at := camera.global_position if camera else Vector3.ZERO
	var chosen: Array[Light3D] = []
	var rows: Array[Dictionary] = []
	if camera:
		for light in _authored:
			if not is_instance_valid(light) or not light.is_inside_tree():
				continue
			rows.append(LightCensus.row(light))
		chosen = ShadowBudget.select(rows, at, _casting)
	_apply(chosen)


## The authored intent, captured before this runner ever touched the light.
func _collect() -> void:
	_dirty = false
	_authored.clear()
	for node in get_tree().root.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light.is_queued_for_deletion():
			continue
		if light is DirectionalLight3D:
			continue
		if not light.has_meta(ShadowBudget.AUTHORED_META):
			light.set_meta(ShadowBudget.AUTHORED_META, light.shadow_enabled)
		if not bool(light.get_meta(ShadowBudget.AUTHORED_META)):
			continue
		_authored[light] = true


func _apply(chosen: Array[Light3D]) -> void:
	for light in _authored:
		if not is_instance_valid(light):
			continue
		var wants: bool = chosen.has(light)
		if light.shadow_enabled != wants:
			light.shadow_enabled = wants
	# Lights that were not candidates this tick never reach `chosen`, so the loop above has already
	# taken their shadow away; `_casting` is only the hysteresis set for the next selection.
	_casting = chosen


## Puts every light back the way it was authored. The capture rigs use it to render the unbudgeted
## frame for an A/B pair; the smoke test uses it to read the authored census.
func restore() -> void:
	enabled = false
	set_process(false)
	for light in _authored:
		if is_instance_valid(light):
			light.shadow_enabled = bool(light.get_meta(ShadowBudget.AUTHORED_META))
	_casting.clear()
