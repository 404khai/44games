## Neuromancer animation lab: the runner alone on a lit stage with an orbit camera and a key for
## every state, with his kit live — the deck, the tablet and the dagger swap mounts on the clips'
## own event frames, so this is where the hand-offs get checked by eye.
##
## Keyboard:
##   WASD / arrows   drive the character (autodrive) or set the blend direction (review mode)
##   TAB             toggle autodrive (review mode freezes the controller and lets you scrub states)
##   1..5            review speeds: idle / walk / jog / run / sprint
##   , .             page through the state list;  Enter plays the selected state
##   Space  jump     C crouch     Shift sprint    K freefall     L ledge hang     R thruster
##   V  deck on/off  T tablet on/off   X cyber sight on/off   Z cloak on/off
##   F  dagger draw / slash          G backhand    B block    J backstab    H stow to forearm
##   Y  stow to the hip              O knockdown   P stagger
##   U  hide/show the help panel
##   Mouse drag / Q E R F Z X  orbit, pitch, zoom
##
## Command line (used by tools/capture.tscn):
##   -- state=deck_work deck=1 cloak=0 variant=1 settle=20
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const PRESET := preload("res://environments/preset_exterior_haze.tscn")
const DEFINITION := preload("res://characters/neuromancer.tres")

## Every AnimationTree state, with a human label. Order is the review order.
const STATES: Array[Array] = [
	[&"locomotion", "LOCOMOTION blend (idle -> sprint, 8-way)"],
	[&"crouch", "CROUCH blend (idle + 4-way)"],
	[&"air", "AIR blend (takeoff -> airborne)"],
	[&"freefall", "FREEFALL blend (spread -> dive)"],
	[&"deck", "DECK working pose (hacking)"],
	[&"tablet", "TABLET blend (idle -> run)"],
	[&"sight", "CYBER SIGHT scanning"],
	[&"cloak", "CLOAK moving gait"],
	[&"dagger_move", "DAGGER locomotion blend"],
	[&"dagger_block", "DAGGER block idle"],
	[&"melee", "MELEE cuts (slash / backhand / stab / backstab)"],
	[&"jump", "JUMP takeoff"],
	[&"land_soft", "LAND soft"],
	[&"land_hard", "LAND hard"],
	[&"vault", "VAULT waist-high"],
	[&"mantle", "MANTLE 1.6 m ledge"],
	[&"slide", "SPRINT SLIDE"],
	[&"hang", "LEDGE HANG idle"],
	[&"climb", "CLIMB up"],
	[&"thruster", "THRUSTER burst"],
	[&"deck_deploy", "DECK deploy from the forearm"],
	[&"deck_flinch", "DECK flinch (hack traced)"],
	[&"deck_stow", "DECK stow to the forearm"],
	[&"tablet_open", "TABLET open"],
	[&"tablet_close", "TABLET close"],
	[&"sight_activate", "SIGHT activate"],
	[&"sight_cast", "SIGHT cast (charge)"],
	[&"sight_release", "SIGHT release (discharge)"],
	[&"sight_lower", "SIGHT lower"],
	[&"cloak_activate", "CLOAK activate"],
	[&"cloak_break", "CLOAK break-out"],
	[&"cloak_stun", "CLOAK stun (caught)"],
	[&"dagger_draw", "DAGGER draw"],
	[&"dagger_slash", "DAGGER slash"],
	[&"dagger_block_impact", "DAGGER block impact"],
	[&"dagger_stow_hip", "DAGGER stow to hip"],
	[&"dagger_stow_forearm", "DAGGER stow to forearm"],
	[&"hit_front", "HIT front"],
	[&"hit_back", "HIT back"],
	[&"stagger", "STAGGER"],
	[&"knockdown", "KNOCKDOWN"],
	[&"get_up", "GET UP"],
	[&"death_front", "DEATH front"],
	[&"death_back", "DEATH back"],
]

var player: ThirdPersonCharacter
var model: NeuromancerModel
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
	model = player.model as NeuromancerModel
	camera.target = player
	_setup_ui()
	_apply_opts()
	_changed()


## Documentary options, used by the capture tool and the review renders.
func _apply_opts() -> void:
	if opts.has("deck"):
		model.decked = opts["deck"] == "1"
	if opts.has("tablet"):
		model.tablet_out = opts["tablet"] == "1"
	if opts.has("sight"):
		model.sight_on = opts["sight"] == "1"
	if opts.has("cloak"):
		model.cloaked = opts["cloak"] == "1"
	if opts.has("dagger"):
		model.dagger_drawn = opts["dagger"] == "1"
	if opts.has("variant"):
		var tree := model.get_node(^"AnimationTree") as AnimationTree
		model._set_variant(int(opts["variant"]))
	model.call(&"_apply_devices")
	if opts.has("state"):
		review = true
		player.input_enabled = false
		model.autodrive = false
		model.review(StringName(opts["state"]))
		_fix_kit_for(opts["state"])


## A cut or a stow only reads with its kit mounted the right way round.
func _fix_kit_for(state: String) -> void:
	if state.begins_with("dagger") or state == "melee":
		model.dagger_drawn = state != "dagger_draw" and not state.begins_with("dagger_stow")
	if state == "deck" or state == "deck_flinch":
		model.decked = true
	if state == "tablet":
		model.tablet_out = true
	if state == "cloak":
		model.cloaked = true
	if state == "sight":
		model.sight_on = true
	model.call(&"_apply_devices")


func _setup_ui() -> void:
	_help = get_node_or_null(^"UI/Help") as Label
	_status = get_node_or_null(^"UI/Status") as Label
	_changed()


func _update_status() -> void:
	if _status == null or model == null:
		return
	_status.text = "STATE %s   |   speed %.2f   |   deck %s tablet %s dagger %s cloak %s   |   %s" % [
		model.current_state(), player.get_horizontal_speed(),
		"OUT" if model.decked else "-", "OUT" if model.tablet_out else "-",
		"DRAWN" if model.dagger_drawn else "-", "ON" if model.cloaked else "-",
		"autodrive" if not review else "review"]


func _physics_process(_delta: float) -> void:
	_update_status()
	if not review or model == null:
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
		dir = dir.normalized()
	var tree := model.get_node(^"AnimationTree") as AnimationTree
	for path: StringName in [&"parameters/locomotion/walk/blend_position",
			&"parameters/locomotion/jog/blend_position",
			&"parameters/locomotion/run/blend_position",
			&"parameters/locomotion/sprint/blend_position",
			&"parameters/crouch/move/blend_position",
			&"parameters/dagger_move/dagger_walk/blend_position",
			&"parameters/dagger_move/dagger_jog/blend_position"]:
		if tree.get(path) != null:
			tree.set(path, dir)
	for key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]:
		if Input.is_key_pressed(key):
			var speed: float = [0.0, 0.271, 0.429, 0.629, 1.0][key - KEY_1]
			tree.set(&"parameters/locomotion/speed/blend_position", speed)
			tree.set(&"parameters/dagger_move/speed/blend_position", speed)
			tree.set(&"parameters/tablet/speed/blend_position", speed)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	# in review mode every key re-syncs the list; in autodrive the kit keys must leave the
	# controller driving, so nothing here may freeze autodrive by accident
	var was_review := review
	match key.keycode:
		KEY_TAB:
			review = not review
			model.autodrive = not review
			player.input_enabled = not review
		KEY_PERIOD:
			selected = (selected + 1) % STATES.size()
			_review_state(StringName(STATES[selected][0]))
		KEY_COMMA:
			selected = (selected - 1 + STATES.size()) % STATES.size()
			_review_state(StringName(STATES[selected][0]))
		KEY_ENTER, KEY_KP_ENTER, KEY_O:
			_review_state(StringName(STATES[selected][0]))
		KEY_V:
			model.set_decked(not model.decked)
			_review_state(model.current_state())
		KEY_T:
			model.set_tablet(not model.tablet_out)
			_review_state(model.current_state())
		KEY_X:
			model.set_sight(not model.sight_on)
			_review_state(model.current_state())
		KEY_Z:
			model.set_cloak(not model.cloaked)
			_review_state(model.current_state())
		KEY_F:
			model.melee()
			_review_state(model.current_state())
		KEY_G:
			model.play(&"melee")
			_set_variant(3)
			_review_state(&"melee")
		KEY_B:
			model.play(&"dagger_block")
			_review_state(&"dagger_block")
		KEY_J:
			model.play(&"melee")
			_set_variant(2)
			_review_state(&"melee")
		KEY_H:
			model.stow_dagger(true)
			_review_state(model.current_state())
		KEY_Y:
			model.stow_dagger(false)
			_review_state(model.current_state())
		KEY_K:
			model.play(&"knockdown")
			_review_state(&"knockdown")
		KEY_P:
			model.play(&"stagger")
			_review_state(&"stagger")
		KEY_N:
			model.play(&"hit_front")
			_review_state(&"hit_front")
		KEY_R:
			model.play(&"thruster")
			_review_state(&"thruster")
		KEY_APOSTROPHE:
			model.freefall = not model.freefall
		KEY_L:
			model.ledge_hanging = not model.ledge_hanging
		KEY_U:
			if _help:
				_help.visible = not _help.visible
	if was_review or review:
		model.autodrive = false
		player.input_enabled = false
		model.review(StringName(STATES[selected][0]))
	_changed()


func _set_variant(index: int) -> void:
	model._set_variant(index)


## Review needs the tree frozen so a scrub is instant and repeatable.
func _review_state(state: StringName) -> void:
	if state == &"":
		return
	for i in STATES.size():
		if StringName(STATES[i][0]) == state:
			selected = i
			break
	model.review(state)


func _changed() -> void:
	if _help:
		var lines: PackedStringArray = ["NEUROMANCER // ANIMATION LAB", ""]
		for i in STATES.size():
			lines.append("%s %-16s %s" % ["*" if i == selected else " ", STATES[i][0],
					STATES[i][1]])
		lines.append("")
		lines.append("TAB autodrive   . , select   ENTER play   SPACE jump   C crouch")
		lines.append("V deck   T tablet   X sight   Z cloak   F dagger   G backhand")
		lines.append("B block   J backstab   H stow forearm   Y stow hip   O knockdown")
		_help.text = "\n".join(lines)
