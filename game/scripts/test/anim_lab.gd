## Animation lab: Sentinel alone on a lit stage with an orbit camera and a key for every state.
##
## Keyboard (Khai's Mac):
##   WASD / arrows   drive the character (autodrive) or set the blend direction (review mode)
##   Tab             toggle autodrive (review mode freezes the controller and lets you scrub states)
##   1..5            review speeds: idle / walk / jog / run / sprint
##   , .             page through the state list;  Enter plays the selected state
##   Space           jump;  C crouch;  Shift sprint;  V combat toggle;  F melee;  G heavy;
##                   B block;  P parry;  O knockdown;  K freefall toggle;  H hang toggle
##   U               hide/show the help panel
##   Mouse drag / Q E R F Z X   orbit, pitch, zoom
##
## Command line (used by tools/capture_animations.tscn):
##   -- state=attack_l1 combat=1 freeze=1 settle=20
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const PRESET := preload("res://environments/preset_exterior_haze.tscn")
const DEFINITION := preload("res://characters/sentinel.tres")

## Every AnimationTree state, with a human label. Order is the review order.
const STATES: Array[Array] = [
	[&"locomotion", "LOCOMOTION blend (idle -> sprint, 8-way)"],
	[&"crouch", "CROUCH blend (idle + 4-way)"],
	[&"air", "AIR blend (takeoff -> airborne)"],
	[&"freefall", "FREEFALL blend (spread -> dive)"],
	[&"jump", "JUMP takeoff"],
	[&"land_soft", "LAND soft"],
	[&"land_hard", "LAND hard"],
	[&"vault", "VAULT waist-high"],
	[&"mantle", "MANTLE 1.6 m ledge"],
	[&"slide", "SPRINT SLIDE"],
	[&"hang", "LEDGE HANG idle"],
	[&"climb", "CLIMB up"],
	[&"combat_move", "COMBAT locomotion blend"],
	[&"draw", "DRAW sword"],
	[&"sheathe", "SHEATHE sword"],
	[&"attack_l1", "LIGHT 1 (horizontal)"],
	[&"attack_l2", "LIGHT 2 (backhand diagonal)"],
	[&"attack_l3", "LIGHT 3 (rising cut)"],
	[&"heavy_overhead", "HEAVY overhead"],
	[&"heavy_thrust", "HEAVY thrust"],
	[&"block", "BLOCK idle"],
	[&"block_impact", "BLOCK impact"],
	[&"parry", "PARRY"],
	[&"riposte", "RIPOSTE"],
	[&"dodge_roll", "DODGE roll"],
	[&"backstep", "BACKSTEP"],
	[&"takedown_front", "TAKEDOWN front"],
	[&"takedown_back", "TAKEDOWN back"],
	[&"hit_front", "HIT front"],
	[&"hit_back", "HIT back"],
	[&"stagger", "STAGGER"],
	[&"knockdown", "KNOCKDOWN"],
	[&"get_up", "GET UP"],
]

var player: ThirdPersonCharacter
var model: SentinelModel
var opts := {}
var selected := 0
var review := false
var _help: Label
var _status: Label

@onready var camera: OrbitCamera = $OrbitCamera
@onready var ui: CanvasLayer = $UI


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	add_child(PRESET.instantiate())
	player = PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.definition = DEFINITION
	add_child(player)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	model = player.model as SentinelModel
	camera.target = player
	_setup_ui()
	if opts.has("combat"):
		model.combat = opts["combat"] != "0"
	if opts.has("state"):
		review = true
		model.autodrive = false
		model.review(StringName(opts["state"]))
		if model.combat and String(opts["state"]).begins_with("attack"):
			model._sword_in_hand = true
			model.call(&"_apply_sword_visibility")


func _setup_ui() -> void:
	_help = get_node_or_null(^"UI/Help") as Label
	_status = get_node_or_null(^"UI/Status") as Label
	if _help:
		var lines: PackedStringArray = ["SENTINEL // ANIMATION LAB", ""]
		for i in STATES.size():
			lines.append("%s %-16s %s" % ["*" if i == selected else " ", STATES[i][0], STATES[i][1]])
		lines.append("")
		lines.append("TAB autodrive   . , select   ENTER play   SPACE jump")
		lines.append("1-5 speed   arrows direction   C crouch   V combat   F melee")
		_help.text = "\n".join(lines)


func _update_status() -> void:
	if _status == null or model == null:
		return
	_status.text = "STATE %s   |   speed %.2f   |   %s" % [
		model.current_state(), player.get_horizontal_speed(),
		"autodrive" if not review else "review"]


func _physics_process(_delta: float) -> void:
	_update_status()
	if not review or model == null:
		return
	# in review mode the arrows steer the blend direction and 1-5 the speed layer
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
		dir = dir.normalized()
	for path: StringName in [&"parameters/locomotion/walk/blend_position",
			&"parameters/locomotion/jog/blend_position",
			&"parameters/locomotion/run/blend_position",
			&"parameters/locomotion/sprint/blend_position",
			&"parameters/crouch/move/blend_position",
			&"parameters/combat_move/walk/blend_position",
			&"parameters/combat_move/jog/blend_position",
			&"parameters/combat_move/run/blend_position"]:
		if model.get_node(^"AnimationTree").get(path) != null:
			model.get_node(^"AnimationTree").set(path, dir)
	for key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]:
		if Input.is_key_pressed(key):
			var speed: float = [0.0, 0.27, 0.42, 0.62, 1.0][key - KEY_1]
			model.get_node(^"AnimationTree").set(&"parameters/locomotion/speed/blend_position", speed)
			model.get_node(^"AnimationTree").set(&"parameters/combat_move/speed/blend_position", speed)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_TAB:
			review = not review
			model.autodrive = not review
			player.input_enabled = not review
			_changed()
		KEY_PERIOD:
			selected = (selected + 1) % STATES.size()
			_changed()
		KEY_COMMA:
			selected = (selected - 1 + STATES.size()) % STATES.size()
			_changed()
		KEY_ENTER, KEY_KP_ENTER, KEY_P:
			model.review(StringName(STATES[selected][0]))
			review = true
			model.autodrive = false
			player.input_enabled = false
			_changed()
		KEY_V:
			model.combat = not model.combat
			model.call(&"_apply_sword_visibility")
			model.review(&"combat_move" if model.combat else &"locomotion")
			review = true
			model.autodrive = false
			player.input_enabled = false
			_changed()
		KEY_F:
			model.review(&"attack_l1")
		KEY_G:
			model.review(&"heavy_overhead")
		KEY_B:
			model.review(&"block")
		KEY_O:
			model.review(&"knockdown")
		KEY_K:
			model.freefall = not model.freefall
			_changed()
		KEY_H:
			model.ledge_hanging = not model.ledge_hanging
			_changed()
		KEY_U:
			if _help:
				_help.visible = not _help.visible


func _changed() -> void:
	if _help:
		var lines: PackedStringArray = ["SENTINEL // ANIMATION LAB", ""]
		for i in STATES.size():
			lines.append("%s %-16s %s" % ["*" if i == selected else " ", STATES[i][0], STATES[i][1]])
		lines.append("")
		lines.append("TAB autodrive   . , select   ENTER play   SPACE jump")
		lines.append("1-5 speed   arrows direction   C crouch   V combat   F melee")
		_help.text = "\n".join(lines)
