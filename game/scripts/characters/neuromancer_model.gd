## The Neuromancer's animation brain.
##
## Owns the AnimationTree state machine, drives it from the ThirdPersonCharacter above it (the
## controller's `anim_param_speed` hook feeds the locomotion speed blend), and keeps his kit honest:
## the deck rides the forearm cradle or the chest station, the tablet rides the hip or the off hand,
## the dagger rides the hip scabbard, the forearm cradle or his fist. Device swaps happen on the
## clips' own event frames, so the hand-off is invisible.
##
## Bone and attachment conventions live in docs/neuromancer-animation.md.
class_name NeuromancerModel
extends Node3D

## Emitted on a blade contact frame: `phase` is "hit", "block", "takedown".
signal blade_hit(phase: StringName)
## Emitted for every animation event track (footstep, deck_station, shimmer, discharge, ...).
signal device_event(event: StringName)
signal state_changed(state: StringName)
signal device_changed(decked: bool, tablet: bool, dagger: bool)

const SPEED_BLEND_PATH := &"parameters/locomotion/speed/blend_position"
const DIRECTION_LAYERS := {
	&"walk": &"parameters/locomotion/walk/blend_position",
	&"jog": &"parameters/locomotion/jog/blend_position",
	&"run": &"parameters/locomotion/run/blend_position",
	&"sprint": &"parameters/locomotion/sprint/blend_position",
}
const CROUCH_BLEND_PATH := &"parameters/crouch/move/blend_position"
const CROUCH_DAGGER_BLEND_PATH := &"parameters/crouch_dagger/move/blend_position"
const TABLET_SPEED_PATH := &"parameters/tablet/speed/blend_position"
const DAGGER_SPEED_PATH := &"parameters/dagger_move/speed/blend_position"
const DAGGER_DIRECTION_LAYERS := {
	&"walk": &"parameters/dagger_move/dagger_walk/blend_position",
	&"jog": &"parameters/dagger_move/dagger_jog/blend_position",
}
const AIR_BLEND_PATH := &"parameters/air/blend_position"
const FREEFALL_BLEND_PATH := &"parameters/freefall/blend_position"

## States that play once and hand control back to the base state they interrupted.
const ONE_SHOTS: Array[StringName] = [
	&"jump", &"land_soft", &"land_hard", &"vault", &"mantle", &"slide", &"climb", &"thruster",
	&"deck_deploy", &"deck_stow", &"deck_flinch", &"tablet_open", &"tablet_close",
	&"sight_activate", &"sight_cast", &"sight_release", &"sight_lower",
	&"cloak_activate", &"cloak_break", &"cloak_stun",
	&"dagger_draw", &"dagger_block_impact", &"dagger_stow_hip", &"dagger_stow_forearm",
	&"tendril_react", &"tendril_retract",
	&"hit_front", &"hit_back", &"stagger", &"knockdown", &"get_up", &"death_front",
	&"death_back",
]
## States that hold rather than finish: a looping clip never emits `animation_finished`, so they are
## travelled to like a base state and left by whatever turns them off, never `_busy`.
const LOOPING_STATES: Array[StringName] = [&"slide", &"hang", &"dagger_block", &"tendril_fire",
		&"tendril_idle"]
## Blade reactions authored around a drawn dagger: playing them unarmed snaps the hand into a grip
## around nothing, so they are refused until the blade is out.
const ARMED_ONLY: Array[StringName] = [&"hit_front", &"hit_back", &"stagger", &"knockdown"]
## The melee chain lives in the tree's `melee` state: its cut is chosen by the int parameter the
## hacking layer already writes. 0 slash, 1 stab, 2 backstab takedown, 3 backhand.
const MELEE_VARIANT_PATH := &"parameters/melee/variant/transition_request"
const MELEE_INPUTS: Array[StringName] = [&"slash", &"stab", &"backstab", &"backhand"]
const VARIANT_SLASH := 0
const VARIANT_STAB := 1
const VARIANT_BACKSTAB := 2
const VARIANT_BACKHAND := 3
const COMBO_ORDER: Array[int] = [VARIANT_SLASH, VARIANT_BACKHAND, VARIANT_STAB]

## Trigger parameters the tree exposes as advance conditions, and what each one does. The hacking
## layer writes them straight into the AnimationTree (docs/hacking-contracts.md §5).
const TRIGGERS := {
	&"parameters/conditions/melee": &"melee",
	&"parameters/conditions/block": &"block",
	&"parameters/conditions/dagger_draw": &"draw",
	&"parameters/conditions/dagger_stow": &"stow",
	&"parameters/conditions/cyber_sight": &"sight",
	&"parameters/conditions/cyberdeck": &"deck",
	&"parameters/conditions/tablet": &"tablet",
	&"parameters/conditions/cloak": &"cloak",
}

## How long the stowed idle holds before the arm gives the device back on its own: one loop of
## `Tendril_Idle`, so a runner who never fires again still walks normally.
@export var tendril_idle_seconds := 3.2
@export var freefall := false
@export var ledge_hanging := false
@export var autodrive := true
## Downward speed at which the freefall blend reaches the full dive pose.
@export var freefall_dive_speed := 42.0

var controller: ThirdPersonCharacter
var skeleton: Skeleton3D
var left_sign := 1.0
## Kit state, driven by the model's own events or by the hacking layer when it is present.
var decked := false
var tablet_out := false
var sight_on := false
var cloaked := false
var dagger_drawn := false
var _airborne := false
## The procedural settle layer: cloth trailing, weapon lag and the landing dip.
var _settle: SecondaryMotion
var _crouch_dagger_ready := false
## Held guard: the blade is up and waiting, which is a state rather than a swing.
var blocking := false
## The wire launcher is live: the arm is out and the port is open.
var tendriled := false
## The settle after a shot: the arm is home and the port is sealing.
var tendril_stowed := false
var _tendril_idle_left := 0.0
var freefall_speed := 0.0
var _combo_step := 0
var _variant_index := 0

var _tree: AnimationTree
var _player: AnimationPlayer
var _playback: AnimationNodeStateMachinePlayback
var _busy: StringName = &""
var _queued: StringName = &""
var _last_state: StringName = &"locomotion"
var _tree_named := {}

@onready var model_root: Node3D = $Model
@onready var animation_tree: AnimationTree = $AnimationTree
@onready var deck_dock: Node3D = find_child("DeckDock", true, false) as Node3D
@onready var deck_station: Node3D = find_child("DeckStation", true, false) as Node3D
@onready var tablet_hip: Node3D = find_child("TabletHip", true, false) as Node3D
@onready var tablet_hand: Node3D = find_child("TabletHand", true, false) as Node3D
@onready var dagger_hand: Node3D = find_child("DaggerHand", true, false) as Node3D
@onready var dagger_hip: Node3D = find_child("DaggerHip", true, false) as Node3D
@onready var dagger_forearm: Node3D = find_child("DaggerForearm", true, false) as Node3D

## The tendril clips the rebuilt library no longer carries: the sight gesture is the same arm out
## with a device in hand, so it stands in until the export catches up.
const CLIP_ALIASES := {
	&"Neuromancer_Tendril_Idle": &"Neuromancer_Sight_Activate",
	&"Neuromancer_Tendril_Fire": &"Neuromancer_Sight_Release",
}

const TENDRIL_GLB := "res://assets/characters/neuromancer/tendrils/tendrils.glb"
const TENDRIL_BUILD := "res://assets/characters/neuromancer/tendrils/tendrils_build.json"
## The right-forearm wire launcher, built at runtime on its own bone attachment. It is part of his
## kit, not of the level, so every instance of the runner carries one.
var tendril: TendrilBundle


func _ready() -> void:
	_tree = $AnimationTree as AnimationTree
	_player = $AnimationPlayer as AnimationPlayer
	AnimationClipFill.fill(_player, _tree, CLIP_ALIASES)
	_playback = _tree.get(&"parameters/playback") as AnimationNodeStateMachinePlayback
	skeleton = model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		for child in model_root.find_children("*", "Skeleton3D", true, false):
			skeleton = child as Skeleton3D
			break
	_settle = SecondaryMotion.attach_to(self)
	_measure_left_axis()
	_crouch_dagger_ready = _tree.get(&"parameters/crouch_dagger/move/blend_position") != null
	_tree.active = true
	_tree.animation_finished.connect(_on_animation_finished)
	controller = _find_controller()
	if controller:
		controller.anim_param_speed = SPEED_BLEND_PATH
		controller.locomotion_state_changed.connect(_on_locomotion_state)
		controller.action_triggered.connect(_on_action)
		controller.landed.connect(_on_landed)
		controller.thruster_fired.connect(_on_thruster)
		controller.climbed.connect(func(_kind: StringName) -> void: play(&"climb"))
	_apply_devices()
	_build_tendril()
	if _playback != null:
		_playback.start("locomotion", true)


func _find_controller() -> ThirdPersonCharacter:
	var node := get_parent()
	while node and not node is ThirdPersonCharacter:
		node = node.get_parent()
	return node as ThirdPersonCharacter


func _measure_left_axis() -> void:
	if skeleton == null:
		return
	var left := skeleton.find_bone("LeftHand")
	var right := skeleton.find_bone("RightHand")
	if left < 0 or right < 0:
		return
	left_sign = 1.0 if skeleton.get_bone_global_rest(left).origin.x \
			> skeleton.get_bone_global_rest(right).origin.x else -1.0


func _physics_process(_delta: float) -> void:
	if skeleton == null or not autodrive:
		return
	_consume_triggers()
	_update_tendril_idle(_delta)
	# the stowed idle is the device's own state, not a chapter: holding it does not wait for `_busy` to
	# clear, which is what left the arm standing in `tendril_retract` after a retract
	if tendril_stowed and not tendriled and _is_still():
		_travel(&"tendril_idle")
		return
	if freefall:
		if controller != null and "velocity" in controller:
			freefall_speed = -float(controller.get("velocity").y)
		_set_param(FREEFALL_BLEND_PATH, clampf(freefall_speed / freefall_dive_speed, 0.0, 1.0))
		_travel(&"freefall")
		return
	if ledge_hanging:
		_travel(&"hang")
		return
	# the controller's own traversal wins over any kit stance
	var c := controller
	if c != null:
		if c.is_vaulting:
			_travel(&"mantle" if c.state == &"mantle" else &"vault")
			return
		if _busy != &"":
			return
		if not c.is_on_floor():
			_set_param(AIR_BLEND_PATH, clampf(c.velocity.y / maxf(c.jump_velocity, 0.1), 0.0, 1.0))
			# the authored handover, once per airtime (see the catalogue note on Air_Entry)
			if not _airborne and c.get_horizontal_speed() > 1.2 and _state_exists(&"air_entry"):
				# a state handover: the entry advances itself into `air` (ADVANCE_MODE_AUTO)
				_airborne = true
				_playback.travel(&"air_entry")
				return
			_airborne = true
			_travel(&"air")
			return
		_airborne = false
		_update_direction(c)
	elif _busy != &"":
		return
	# kit stances: held states that keep the model honest even with no controller attached
	if decked:
		_travel(&"deck")
		return
	if tablet_out:
		_travel(&"tablet")
		return
	if sight_on:
		_travel(&"sight")
		return
	if cloaked:
		_travel(&"cloak")
		return
	if blocking:
		_travel(&"dagger_block")
		return
	if dagger_drawn:
		_travel(&"dagger_move")
		return
	if tendriled:
		_travel(&"tendril_fire")
		return
	if c != null and c.is_crouching:
		# crouched with the dagger live has its own guard pose, so it gets its own blend space
		_travel(&"crouch_dagger" if (_crouch_dagger_ready and dagger_drawn) else &"crouch")
		return
	_travel(&"locomotion")


## Reads the tree's trigger parameters, acts on them and clears them: they are edges, not levels.
func _consume_triggers() -> void:
	for path: StringName in TRIGGERS:
		if _tree.get(path) == null or not bool(_tree.get(path)):
			continue
		_tree.set(path, false)
		match TRIGGERS[path]:
			&"melee":
				# the caller already chose the cut in the variant request; keep it
				melee(variant())
			&"block":
				block()
			&"draw":
				draw_dagger()
			&"stow":
				stow_dagger()
			&"sight":
				set_sight(true)
			&"deck":
				set_decked(true)
			&"tablet":
				set_tablet(true)
			&"cloak":
				set_cloak(true)
			&"tendril":
				tendril_react()


func _update_direction(c: ThirdPersonCharacter) -> void:
	var local := model_root.global_transform.basis.inverse() * Vector3(c.velocity.x, 0.0, c.velocity.z)
	var dir := Vector2(local.x * left_sign, -local.z)
	if dir.length() > 0.15:
		dir = dir.normalized()
	else:
		dir = Vector2.ZERO
	var speed := clampf(c.get_horizontal_speed() / maxf(c.sprint_speed, 0.1), 0.0, 1.0)
	if c.is_crouching:
		_set_param(CROUCH_BLEND_PATH, dir)
		_set_param(CROUCH_DAGGER_BLEND_PATH, dir)
	elif tablet_out:
		_set_param(TABLET_SPEED_PATH, speed)
	elif dagger_drawn:
		_set_param(DAGGER_SPEED_PATH, speed)
		for layer: StringName in DAGGER_DIRECTION_LAYERS:
			_set_param(DAGGER_DIRECTION_LAYERS[layer], dir)
	else:
		for layer: StringName in DIRECTION_LAYERS:
			_set_param(DIRECTION_LAYERS[layer], dir)


func _set_param(path, value: Variant) -> void:
	var key := StringName(path)
	if _tree == null or _tree.get(key) == null:
		return
	if _tree.get(key) is Vector2 and value is float:
		return
	_tree.set(key, value)


func _travel(state: StringName) -> void:
	if _playback == null:
		return
	if _playback.get_current_node() == String(state):
		_last_state = state
		return
	_playback.travel(String(state))
	if state != _last_state:
		_last_state = state
		state_changed.emit(state)


# --- one-shots ----------------------------------------------------------------


## Play a one-shot state and return to the current base state when it finishes.
func play(state: StringName) -> bool:
	if _playback == null:
		return false
	if not _state_exists(state):
		push_warning("NeuromancerModel: no state %s" % state)
		return false
	if state in ARMED_ONLY and not dagger_drawn:
		return false
	if state in LOOPING_STATES:
		_travel(state)
		state_changed.emit(state)
		return true
	_busy = state
	_playback.travel(String(state))
	state_changed.emit(state)
	return true


## Inspection helper (animation lab): jump straight to a state, no one-shot bookkeeping.
func review(state: StringName) -> void:
	if _playback == null:
		return
	_busy = &""
	_queued = &""
	autodrive = false
	_playback.start(String(state), true)
	state_changed.emit(state)


func _state_exists(state: StringName) -> bool:
	for s in all_states():
		if s == state:
			return true
	return false


## Every state name reachable from the tree root, depth first (used by the smoke suite).
func all_states() -> Array[StringName]:
	var out: Array[StringName] = []
	if _tree == null:
		return out
	_collect_states(_tree.tree_root, out)
	return out


func _collect_states(node: AnimationNode, out: Array[StringName]) -> void:
	if node is AnimationNodeStateMachine:
		var sm := node as AnimationNodeStateMachine
		for state: String in sm.get_node_list():
			out.append(StringName(state))
			_collect_states(sm.get_node(state), out)


func _on_animation_finished(name: StringName) -> void:
	if _queued != &"":
		var next := _queued
		_queued = &""
		_busy = next
		_playback.travel(String(next))
		state_changed.emit(next)
		return
	_busy = &""
	_travel(_base_state())


func _base_state() -> StringName:
	if freefall:
		return &"freefall"
	if ledge_hanging:
		return &"hang"
	if controller and not controller.is_on_floor():
		return &"air"
	if controller and controller.is_sliding:
		return &"slide"
	if decked:
		return &"deck"
	if tablet_out:
		return &"tablet"
	if sight_on:
		return &"sight"
	if cloaked:
		return &"cloak"
	if blocking:
		return &"dagger_block"
	if dagger_drawn:
		return &"dagger_move"
	if tendriled:
		return &"tendril_fire"
	if tendril_stowed and _is_still():
		return &"tendril_idle"
	if controller and controller.is_crouching:
		return &"crouch"
	return &"locomotion"


func _on_locomotion_state(state: StringName) -> void:
	match state:
		&"land":
			play(&"land_hard")
		&"vault":
			play(&"vault")
		&"mantle":
			play(&"mantle")
		&"slide":
			# the entry clip hands over to the slide loop on its own last frame
			_playback.travel(String(&"slide_entry" if _state_exists(&"slide_entry") else &"slide"))


func _on_landed(fall_speed: float) -> void:
	if _settle != null:
		_settle.land(fall_speed)
	if _busy != &"":
		return
	if fall_speed > 12.0:
		play(&"land_hard")
	elif fall_speed > 4.0:
		play(&"land_soft")


func _on_thruster(_tier: int, _charges: int) -> void:
	play(&"thruster")


func _on_action(action: StringName) -> void:
	match action:
		&"melee":
			melee()
		&"weapon_swap":
			if dagger_drawn:
				stow_dagger()


# --- kit ------------------------------------------------------------------------


## The dagger: draw on the first press, then a three-cut chain (slash, backhand, stab).
func melee(variant := -1) -> void:
	if not dagger_drawn:
		draw_dagger()
		return
	blocking = false
	var cut := variant if variant >= 0 else _next_cut()
	_set_variant(cut)
	# the melee state is a one-shot chapter: it reports back through animation_finished, and a
	# second press inside the window restarts the cut
	_busy = &"melee"
	if current_state() == &"melee":
		_playback.start("melee", true)
	else:
		_playback.travel("melee")
	state_changed.emit(&"melee")


## The backstab is the takedown the cloak pairs with: it needs no swing, just the state.
func backstab() -> void:
	if not dagger_drawn:
		draw_dagger()
		return
	_set_variant(VARIANT_BACKSTAB)
	_busy = &"melee"
	if current_state() == &"melee":
		_playback.start("melee", true)
	else:
		_playback.travel("melee")
	state_changed.emit(&"melee")


func block() -> void:
	if not dagger_drawn:
		dagger_drawn = true
		device_changed.emit(decked, tablet_out, dagger_drawn)
	blocking = true
	play(&"dagger_block")


## Drop the guard (a swing, a hack, or being hit does this).
func lower_guard() -> void:
	blocking = false


func _next_cut() -> int:
	_combo_step = (_combo_step + 1) % COMBO_ORDER.size()
	return COMBO_ORDER[_combo_step]


## The cut the tree is set to, as an index (0 slash, 1 stab, 2 backstab, 3 backhand).
func variant() -> int:
	if _tree.get(MELEE_VARIANT_PATH) == null:
		return _variant_index
	var current := MELEE_INPUTS.find(StringName(_tree.get(MELEE_VARIANT_PATH)))
	if current >= 0:
		_variant_index = current
	return _variant_index


func _set_variant(value: int) -> void:
	_variant_index = clampi(value, 0, MELEE_INPUTS.size() - 1)
	if _tree.get(MELEE_VARIANT_PATH) != null:
		_tree.set(MELEE_VARIANT_PATH, MELEE_INPUTS[_variant_index])


func draw_dagger() -> void:
	if dagger_drawn:
		return
	dagger_drawn = true
	device_changed.emit(decked, tablet_out, dagger_drawn)
	play(&"dagger_draw")


func stow_dagger(forearm := false) -> void:
	if not dagger_drawn:
		return
	dagger_drawn = false
	device_changed.emit(decked, tablet_out, dagger_drawn)
	play(&"dagger_stow_forearm" if forearm else &"dagger_stow_hip")


func set_decked(value: bool) -> void:
	if value == decked:
		return
	decked = value
	device_changed.emit(decked, tablet_out, dagger_drawn)
	play(&"deck_deploy" if value else &"deck_stow")


func set_tablet(value: bool) -> void:
	if value == tablet_out:
		return
	tablet_out = value
	device_changed.emit(decked, tablet_out, dagger_drawn)
	play(&"tablet_open" if value else &"tablet_close")


func set_sight(value: bool) -> void:
	if value == sight_on:
		return
	sight_on = value
	play(&"sight_activate" if value else &"sight_lower")


func set_cloak(value: bool) -> void:
	if value == cloaked:
		return
	cloaked = value
	play(&"cloak_activate" if value else &"cloak_break")


## A hack was traced or interrupted: the flinch that reads as "he knows he was seen".
func hack_traced() -> void:
	if decked:
		play(&"deck_flinch")


# --- the tendril lash ------------------------------------------------------------
# The right-forearm launcher's animation half: the wind-up outreach, the live hold while the wires
# are out, the recoil on the retract and the stowed idle. `TendrilLash` drives these; the rig may
# also write `parameters/conditions/tendril`, which lands in the same place.

## Builds the port on `RightLowerArm` from the numbers the Blender build reports.
func _build_tendril() -> void:
	if skeleton == null or not ResourceLoader.exists(TENDRIL_GLB):
		return
	var bone := skeleton.find_bone("RightLowerArm")
	if bone < 0:
		return
	var mount := BoneAttachment3D.new()
	mount.name = "TendrilPort"
	mount.bone_name = "RightLowerArm"
	mount.transform = _tendril_attach()
	skeleton.add_child(mount)
	# The device is its own component: it loads the exported rig itself, so the asset is a plain
	# glTF and the driver stays a script rather than a scene the exporter would have to know about.
	tendril = TendrilBundle.new()
	tendril.name = "TendrilBundle"
	mount.add_child(tendril)


func _tendril_attach() -> Transform3D:
	var identity := Transform3D.IDENTITY
	if not ResourceLoader.exists(TENDRIL_BUILD):
		return identity
	var file := FileAccess.open(TENDRIL_BUILD, FileAccess.READ)
	if file == null:
		return identity
	var data: Variant = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		return identity
	var numbers: Array = data.get("attach", {}).get("transform", [])
	if numbers.size() < 16:
		return identity
	# The build prints a row-major 4x4; Transform3D takes the basis by columns.
	return Transform3D(
			Basis(Vector3(numbers[0], numbers[4], numbers[8]),
					Vector3(numbers[1], numbers[5], numbers[9]),
					Vector3(numbers[2], numbers[6], numbers[10])),
			Vector3(numbers[3], numbers[7], numbers[11]))


## The wind-up: the arm comes out and the port opens.
func tendril_react() -> bool:
	tendriled = true
	tendril_stowed = false
	_tendril_idle_left = 0.0
	return play(&"tendril_react")


## The wires are out: hold the outreach on a loop rather than a one-shot, which would wedge the
## brain (a looping clip never emits `animation_finished`).
func tendril_fire() -> bool:
	if not tendriled:
		return false
	return play(&"tendril_fire")


## The recoil as the cables reel in. The device settles into the stowed idle when it finishes.
func tendril_retract() -> bool:
	tendriled = false
	tendril_stowed = true
	_tendril_idle_left = tendril_idle_seconds
	return play(&"tendril_retract")


## Stowed idle: the port sealed and the arm relaxed. A loop, so it is travelled to like a base
## state and held until `end_tendril()`.
func tendril_idle() -> void:
	tendriled = false
	tendril_stowed = true
	play(&"tendril_idle")


## The device is put away: the next frame's base state takes the arm back.
func end_tendril() -> void:
	tendriled = false
	tendril_stowed = false
	_tendril_idle_left = 0.0
	# putting the device away releases any claim the recoil still holds. Without this the arm settles
	# into the stowed idle and then never hands it back, because `_busy` from the retract one-shot
	# outlives the clip (its `animation_finished` never arrives) and blocks every base state.
	if _busy == &"tendril_retract":
		_busy = &""


## The stowed idle is a pose for a runner who is standing: the moment he moves, his legs are the
## locomotion state's business and the device simply stays stowed until the hold runs out.
func _is_still() -> bool:
	if controller == null or not "velocity" in controller:
		return true
	var velocity: Vector3 = controller.get("velocity")
	return Vector2(velocity.x, velocity.z).length() < 0.4


## The stowed idle is a hold, not a stance: it runs one loop and then puts the device away.
func _update_tendril_idle(delta: float) -> void:
	if _tendril_idle_left <= 0.0:
		return
	_tendril_idle_left -= delta
	if _tendril_idle_left <= 0.0:
		end_tendril()


## Hides the port entirely (the animation lab and the character stage can want a bare arm).
func show_tendril_visible(value: bool) -> void:
	if tendril:
		tendril.visible = value


# --- animation events -----------------------------------------------------------


## Called by the method tracks baked into every clip (see tools/build_neuromancer_anim_graph.gd).
func _anim_event(event: StringName) -> void:
	match event:
		&"hit", &"block", &"takedown":
			blade_hit.emit(event)
		&"deck_station":
			_show_device(deck_station)
		&"deck_dock", &"deck_release":
			_show_device(deck_dock)
		&"tablet_hand":
			_show_device(tablet_hand)
		&"tablet_hip":
			_show_device(tablet_hip)
		&"dagger_hand":
			_show_device(dagger_hand)
		&"dagger_hip":
			_show_device(dagger_hip)
		&"dagger_forearm":
			_show_device(dagger_forearm)
	device_event.emit(event)


## Hands the visible kits to the mount that owns them: only one of each kind is ever on screen.
func _show_device(mount: Node3D) -> void:
	if mount == null:
		return
	for group in [[deck_dock, deck_station], [tablet_hip, tablet_hand],
			[dagger_hand, dagger_hip, dagger_forearm]]:
		if not group.has(mount):
			continue
		for other: Node3D in group:
			if other:
				other.visible = other == mount


## Initial kit state: deck on the forearm, tablet on the hip, dagger in the scabbard.
func _apply_devices() -> void:
	_show_device(deck_dock)
	_show_device(tablet_hip)
	_show_device(dagger_hip)


## The deck's live mount, for the deck's own VFX or screens.
func active_deck() -> Node3D:
	return deck_station if decked else deck_dock


## The tablet's live mount.
func active_tablet() -> Node3D:
	return tablet_hand if tablet_out else tablet_hip


## The dagger's live mount.
func active_dagger() -> Node3D:
	if dagger_drawn:
		return dagger_hand
	if dagger_forearm and dagger_forearm.visible:
		return dagger_forearm
	return dagger_hip


## The live port, for the ability and for captures.
func tendril_bundle() -> TendrilBundle:
	return tendril


func is_busy() -> bool:
	return _busy != &""


func current_state() -> StringName:
	if _playback == null:
		return &""
	return StringName(_playback.get_current_node())
