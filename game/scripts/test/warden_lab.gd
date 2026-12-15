## WARDEN animation lab: all four archetypes on one stage, a key for every tree state.
##
## Keyboard:
##   1..4            pick the archetype under the camera (SCOUT / GUNNER / MARKSMAN / OFFICER)
##   , .             page through that archetype's states;  ENTER plays the selected one
##   TAB             toggle autodrive (the model drives itself again)
##   ARROWS          8-way blend direction (review mode)
##   Shift+1..3      blend speed: walk / jog / run (review mode)
##   C               crouch blend on/off for the review
##   U               hide/show the help panel
##   Mouse drag / Q E R F Z X   orbit, pitch, zoom
##
## Command line (used by the capture tool):
##   -- arch=gunner state=reload at=0.35 view=side shot=/tmp/out.png
##   -- lineup=1 shot=/tmp/lineup.png        (all four side by side)
## `at` pins the still to a fraction of the clip, so captures do not depend on the frame rate;
## `view` frames the camera (front, side, back, three-quarter, close, head).
extends Node3D

const PRESET := preload("res://environments/preset_exterior_haze.tscn")
const MODELS := {
	&"scout": preload("res://scenes/enemies/scout.tscn"),
	&"gunner": preload("res://scenes/enemies/gunner.tscn"),
	&"marksman": preload("res://scenes/enemies/marksman.tscn"),
	&"id_officer": preload("res://scenes/enemies/id_officer.tscn"),
}
const ARCHETYPES := {
	&"scout": preload("res://combat/archetypes/scout.tres"),
	&"gunner": preload("res://combat/archetypes/gunner.tres"),
	&"marksman": preload("res://combat/archetypes/marksman.tres"),
	&"id_officer": preload("res://combat/archetypes/id_officer.tres"),
}
const ORDER: Array[StringName] = [&"scout", &"gunner", &"marksman", &"id_officer"]
const SPACING := 1.15
const LABELS := {
	&"locomotion": "locomotion blend (idle -> run, 8-way)",
	&"crouch": "crouch blend (idle + 4-way)",
	&"aim": "aim idle (cheek weld)",
	&"fire": "fire (recoil)",
	&"fire_burst": "fire burst",
	&"reload": "reload (mag out / in)",
	&"reload_empty": "reload + bolt",
	&"raise": "weapon raise",
	&"lower": "weapon lower",
	&"melee_butt": "melee butt-stroke",
	&"hit_front": "hit front",
	&"hit_back": "hit back",
	&"stagger": "stagger",
	&"flinch_aim": "flinch while aiming",
	&"knockdown": "knockdown",
	&"get_up": "get up",
	&"death_collapse": "death (collapse)",
	&"death_blown_back": "death (blown back)",
	&"sprint_flank": "sprint and flank",
	&"vault": "vault",
	&"suppress": "suppression braced",
	&"brace_advance": "brace and advance",
	&"crouch_settle": "crouch and settle",
	&"alert_call": "alert call (raised fist)",
	&"chip_handover": "ID chip handover",
	&"chip_pull": "ID chip pulled loose",
}

var opts := {}
var models := {}
var selected_arch: StringName = &"scout"
var selected := 0
var review := true
var blend_speed := 0.0
var blend_dir := Vector2.ZERO
var crouched := false
var _help: Label
var _status: Label
var _frame := 0
var _shot := ""
var _settle := 0
var _lineup := false

@onready var camera: OrbitCamera = $OrbitCamera
@onready var ui: CanvasLayer = $UI


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_lineup = opts.get("lineup", "0") == "1"
	_shot = String(opts.get("shot", ""))
	_settle = int(opts.get("settle", "12"))
	add_child(PRESET.instantiate())
	_build_cast()
	if opts.has("arch"):
		selected_arch = StringName(opts["arch"])
	camera.target = models[selected_arch]
	_apply_lineup()
	_setup_ui()
	_apply_view(String(opts.get("view", "")))
	if opts.has("speed"):
		blend_speed = float(opts["speed"])
	if opts.has("dir"):
		var parts := String(opts["dir"]).split(",")
		if parts.size() == 2:
			blend_dir = Vector2(float(parts[0]), float(parts[1]))
	if opts.get("crouch", "0") == "1":
		crouched = true
	if opts.has("state"):
		if opts.has("at"):
			_still(StringName(opts["state"]), float(opts["at"]))
		else:
			_review(StringName(opts["state"]))
	elif not _lineup:
		_review(_states()[0])


func _build_cast() -> void:
	var count := ORDER.size() if _lineup else 1
	for i in ORDER.size():
		var arch: StringName = ORDER[i]
		var scene: PackedScene = MODELS[arch]
		var node := scene.instantiate()
		node.name = String(arch)
		add_child(node)
		node.position = Vector3((i - (ORDER.size() - 1) / 2.0) * SPACING, 0.0, 0.0)
		node.rotation.y = 0.0
		node.visible = _lineup or arch == selected_arch
		if not node.visible:
			node.process_mode = Node.PROCESS_MODE_DISABLED
		var holder := WeaponHolder.new()
		holder.name = "WeaponHolder"
		node.add_child(holder)
		holder.bind(node)
		node.configure_weapon_holder(holder)
		var archetype: EnemyArchetype = ARCHETYPES[arch]
		if archetype and archetype.weapon and archetype.weapon.model_scene:
			holder.equip(archetype.weapon.model_scene, archetype.weapon.model_scale)
		models[arch] = node


## Camera framings for scripted captures. The model faces -Z, so yaw 180 looks it in the face.
func _apply_view(view: String) -> void:
	if camera == null or view == "":
		return
	var framing := {
		"front": [8.0, -4.0, 3.1, 1.05],
		"side": [92.0, -4.0, 3.0, 1.05],
		"back": [172.0, -4.0, 3.0, 1.05],
		"three-quarter": [34.0, -12.0, 3.4, 1.05],
		"close": [26.0, -6.0, 1.75, 1.28],
		"left-close": [320.0, -6.0, 1.8, 1.24],
		"head": [10.0, -2.0, 1.25, 1.62],
	}
	if not framing.has(view):
		return
	var f: Array = framing[view]
	camera.pivot_height = f[3]
	camera.distance = f[2]
	camera.min_distance = 0.6
	camera.look_at_target(f[0], f[1])


## Pin one still: pause the graph, seek the clip, and replay the events that fired before `at`.
func _still(state: StringName, at: float) -> void:
	var model: WardenModel = models[selected_arch]
	if model == null:
		return
	review = true
	model.autodrive = false
	for arch: StringName in models:
		var other: WardenModel = models[arch]
		if other:
			other.autodrive = false
	var tree := model.get_node_or_null(^"AnimationTree") as AnimationTree
	var player := model.get_node_or_null(^"AnimationPlayer") as AnimationPlayer
	if tree == null or player == null:
		return
	var sm := tree.tree_root as AnimationNodeStateMachine
	if sm == null or not sm.has_node(String(state)):
		_review(state)
		return
	var node: AnimationNode = sm.get_node(String(state))
	if not (node is AnimationNodeAnimation):
		_review(state)
		return
	var clip := StringName((node as AnimationNodeAnimation).animation)
	tree.active = false
	var length := player.get_animation(clip).length
	var seconds := clampf(at, 0.0, 0.999) * length
	player.play(clip)
	player.seek(seconds, true)
	player.pause()
	for track in player.get_animation(clip).get_track_count():
		if player.get_animation(clip).track_get_type(track) != Animation.TYPE_METHOD:
			continue
		for key in player.get_animation(clip).track_get_key_count(track):
			var time := player.get_animation(clip).track_get_key_time(track, key)
			if time > seconds:
				continue
			var data: Dictionary = player.get_animation(clip).track_get_key_value(track, key)
			model.call(data["method"], data["args"][0])


func _apply_lineup() -> void:
	for arch: StringName in models:
		var node: Node3D = models[arch]
		node.visible = _lineup or arch == selected_arch
		node.process_mode = Node.PROCESS_MODE_INHERIT if node.visible else Node.PROCESS_MODE_DISABLED
	if _lineup and camera:
		var centre := Node3D.new()
		centre.name = "LineupCentre"
		centre.position = Vector3(0.0, 0.0, 0.0)
		add_child(centre)
		camera.target = centre
		camera.pivot_height = 0.98
		camera.distance = 6.6
		camera.min_distance = 2.0
		camera.look_at_target(172.0, -5.0)
	elif camera:
		camera.target = models[selected_arch]


func _states() -> Array[StringName]:
	var model: WardenModel = models[selected_arch]
	return model.all_states() if model else ([] as Array[StringName])


func _review(state: StringName) -> void:
	review = true
	for arch: StringName in models:
		var model: WardenModel = models[arch]
		if model == null:
			continue
		model.autodrive = false
		model.review(state)
	var states := _states()
	selected = maxi(0, states.find(state))


func _setup_ui() -> void:
	_help = get_node_or_null(^"UI/Help") as Label
	_status = get_node_or_null(^"UI/Status") as Label
	_refresh_help()


func _refresh_help() -> void:
	if _help == null:
		return
	var states := _states()
	var lines: PackedStringArray = ["WARDEN // ANIMATION LAB", ""]
	for i in states.size():
		lines.append("%s %-18s %s" % ["*" if i == selected else " ", states[i],
			LABELS.get(states[i], "")])
	lines.append("")
	lines.append("1-4 archetype   . , state   ENTER play   TAB autodrive")
	lines.append("arrows direction   SHIFT+1-3 walk/jog/run   C crouch   U help")
	_help.text = "\n".join(lines)


func _update_status() -> void:
	if _status == null:
		return
	var model: WardenModel = models.get(selected_arch)
	if model == null:
		return
	_status.text = "%s   |   STATE %s   |   speed %.2f  dir %s   |   %s" % [
		String(selected_arch).to_upper(), model.current_state(), blend_speed,
		str(blend_dir), "review" if review else "autodrive"]


func _process(_delta: float) -> void:
	_update_status()
	_frame += 1
	if _shot != "" and _frame >= _settle:
		var image := get_viewport().get_texture().get_image()
		image.save_png(_shot)
		print("shot %s (%dx%d)" % [_shot, image.get_width(), image.get_height()])
		_shot = ""
		get_tree().quit()
		return
	if review:
		for arch: StringName in models:
			var model: WardenModel = models[arch]
			if model and model.visible:
				model.set_blend(blend_speed, blend_dir, crouched)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var states := _states()
	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			var index := key.keycode - KEY_1
			if key.shift_pressed:
				blend_speed = [0.28, 0.42, 1.0][clampi(index, 0, 2)]
				return
			selected_arch = ORDER[index]
			_apply_lineup()
			selected = 0
			_review(states[0])
		KEY_TAB:
			review = not review
			for arch: StringName in models:
				var model: WardenModel = models[arch]
				if model:
					model.autodrive = not review
		KEY_PERIOD:
			selected = (selected + 1) % maxi(states.size(), 1)
			_refresh_help()
		KEY_COMMA:
			selected = (selected - 1 + states.size()) % maxi(states.size(), 1)
			_refresh_help()
		KEY_ENTER, KEY_KP_ENTER, KEY_P:
			_review(states[selected])
		KEY_C:
			crouched = not crouched
		KEY_U:
			if _help:
				_help.visible = not _help.visible


func _physics_process(_delta: float) -> void:
	if not review:
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_RIGHT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_UP):
		dir.y += 1.0
	if Input.is_key_pressed(KEY_DOWN):
		dir.y -= 1.0
	if dir != Vector2.ZERO:
		blend_dir = dir.normalized()
