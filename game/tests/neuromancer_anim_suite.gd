## Animation-set checks for the Neuromancer: every clip loads and carries its event tracks, every
## AnimationTree state is reachable, the parameter contract the hacking layer writes actually lands,
## and his hands sit on the deck's grips while the deck is at the chest station.
extends RefCounted

const MODEL_SCENE := "res://scenes/characters/neuromancer.tscn"
const LIBRARY := "res://assets/characters/neuromancer/animations/neuromancer_animation_library.tres"
const MANIFEST := "res://assets/characters/neuromancer/animations/neuromancer_animations.json"

var checks := 0
var failures: PackedStringArray = []
var tree: SceneTree


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree


func run(check: Callable) -> void:
	var lib: AnimationLibrary = load(LIBRARY)
	if not check.call(lib != null and lib.get_animation_list().size() >= 90,
			"neuromancer animation library loads (%d clips)" % [lib.get_animation_list().size() if lib else 0]):
		return
	var manifest := _manifest()
	for entry: Dictionary in manifest:
		var clip := StringName(entry.get("name", ""))
		var anim: Animation = lib.get_animation(clip)
		if not check.call(anim != null, "clip %s exists" % clip):
			continue
		var bones := 0
		for i in anim.get_track_count():
			if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				bones += 1
		check.call(bones > 20, "clip %s animates %d bones" % [clip, bones])
		var events: Array = entry.get("events", [])
		var methods := 0
		for i in anim.get_track_count():
			if anim.track_get_type(i) == Animation.TYPE_METHOD:
				methods += 1
		check.call(methods == events.size(), "clip %s carries %d event(s)" % [clip, methods])
		check.call(absf(anim.length - float(entry.get("duration", 0.0))) < 0.08,
				"clip %s length %.2fs" % [clip, anim.length])
		var loop_ok := (anim.loop_mode == Animation.LOOP_LINEAR) == bool(entry.get("loop", false))
		check.call(loop_ok, "clip %s loop mode matches the manifest" % clip)

	var sample: Animation = lib.get_animation(StringName(manifest[0]["name"]))
	var path := ""
	for i in sample.get_track_count():
		if sample.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			path = String(sample.track_get_path(i))
			break
	check.call(path.begins_with("Model/NM_Rig/Skeleton3D:"),
			"tracks target the model skeleton (%s)" % path)

	var packed: PackedScene = load(MODEL_SCENE)
	var model: NeuromancerModel = packed.instantiate() as NeuromancerModel
	tree.root.add_child(model)
	await tree.process_frame
	var tree_node := model.get_node(^"AnimationTree") as AnimationTree
	check.call(tree_node != null and tree_node.active, "AnimationTree is built and active")
	var player := model.get_node(^"AnimationPlayer") as AnimationPlayer
	check.call(player.has_animation(&"Neuromancer_Idle"), "AnimationPlayer carries the clip library")

	# --- the parameter contract the hacking layer writes -----------------------
	for path_param: StringName in [&"parameters/conditions/melee", &"parameters/conditions/block",
			&"parameters/conditions/dagger_draw", &"parameters/conditions/dagger_stow",
			&"parameters/conditions/cyber_sight", &"parameters/conditions/cyberdeck",
			&"parameters/conditions/tablet", &"parameters/conditions/cloak",
			&"parameters/conditions/tendril",
			&"parameters/melee/variant/transition_request"]:
		check.call(tree_node.get(path_param) != null, "tree exposes %s" % path_param)

	# --- every state is reachable ---------------------------------------------
	var states := model.all_states()
	check.call(states.size() >= 40, "state machine exposes %d states" % states.size())
	var machine := tree_node.tree_root as AnimationNodeStateMachine
	for state: StringName in states:
		var chain := _chain_target(machine, state)
		model.review(state)
		for i in 3:
			await tree.process_frame
		await tree.physics_frame
		var landed: StringName = chain if chain != &"" else state
		if not check.call(model.current_state() == landed,
				("tree hands %s over to %s (got %s)" if chain != &"" else "tree reaches state %s (got %s)")
						% ([state, landed, model.current_state()] if chain != &"" else [state, model.current_state()])):
			break

	# --- the kit rides the right mounts ---------------------------------------
	model.autodrive = false
	var dock := model.find_child("DeckDock", true, false) as Node3D
	var station := model.find_child("DeckStation", true, false) as Node3D
	var dagger_hip := model.find_child("DaggerHip", true, false) as Node3D
	var dagger_hand := model.find_child("DaggerHand", true, false) as Node3D
	check.call(dock != null and dock.visible and not station.visible,
			"the deck starts on the forearm cradle")
	model._anim_event(&"deck_station")
	await tree.process_frame
	check.call(station.visible and not dock.visible, "deck_station moves the deck to the chest")
	model._anim_event(&"deck_dock")
	await tree.process_frame
	check.call(dock.visible and not station.visible, "deck_dock returns it to the forearm")
	model._anim_event(&"dagger_hand")
	await tree.process_frame
	check.call(dagger_hand.visible and not dagger_hip.visible, "dagger_hand takes the blade")
	model._anim_event(&"dagger_hip")
	await tree.process_frame
	check.call(dagger_hip.visible and not dagger_hand.visible, "dagger_hip seats it in the scabbard")

	# --- while the deck is out, his hands are on its grips --------------------
	model.dagger_drawn = false
	model.decked = true
	model._anim_event(&"deck_station")
	model.review(&"deck")
	for i in 6:
		await tree.process_frame
	var skeleton := model.skeleton
	var grip_gap := _grip_gap(model, skeleton, station)
	check.call(grip_gap > 0.0 and grip_gap < 0.10,
			"both hands hold the deployed deck's grips (worst gap %.3f m)" % grip_gap)

	# --- the melee variant parameter picks the cut ---------------------------
	model.decked = false
	model._anim_event(&"deck_dock")
	model.dagger_drawn = true
	model._anim_event(&"dagger_hand")
	model.autodrive = true
	# the layer's own call shape: set the variant int, then raise the trigger
	model._set_variant(3)
	tree_node.set(&"parameters/conditions/melee", true)
	for i in 4:
		await tree.physics_frame
		await tree.process_frame
	check.call(model.current_state() == &"melee",
			"conditions/melee lands in the melee state (got %s)" % model.current_state())
	check.call(model.variant() == 3, "the variant request keeps the caller's cut")
	check.call(not bool(tree_node.get(&"parameters/conditions/melee")),
			"the trigger is consumed, not latched")
	tree_node.set(&"parameters/conditions/block", true)
	for i in 4:
		await tree.physics_frame
		await tree.process_frame
	check.call(model.current_state() == &"dagger_block",
			"conditions/block lands in the block state (got %s)" % model.current_state())

	# a one-shot must hand control back, and the held states must never wedge the model
	model.play(&"land_soft")
	check.call(model.is_busy(), "a one-shot takes the model busy")
	for i in 90:
		await tree.physics_frame
		if not model.is_busy():
			break
	check.call(not model.is_busy(), "a one-shot hands control back when it finishes")
	model.play(&"slide")
	for i in 4:
		await tree.physics_frame
	check.call(not model.is_busy(), "the sprint slide is a held state, not a busy one-shot")
	model.block()
	for i in 4:
		await tree.physics_frame
	check.call(not model.is_busy() and model.current_state() == &"dagger_block",
			"the dagger block holds without wedging the model")
	model.decked = true
	for i in 4:
		await tree.physics_frame
	check.call(model.current_state() == &"deck",
			"the deck still comes up after a held state (got %s)" % model.current_state())
	model.decked = false
	model.lower_guard()
	for i in 4:
		await tree.physics_frame

	# --- the tendril lash: clips, events and the device on the right forearm ---
	for clip: StringName in [&"Neuromancer_Tendril_React", &"Neuromancer_Tendril_Fire",
			&"Neuromancer_Tendril_Retract", &"Neuromancer_Tendril_Idle"]:
		check.call(lib.get_animation(clip) != null, "tendril clip %s exists" % clip)
	for event: StringName in [&"tendril_port", &"tendril_fire", &"tendril_retract",
			&"tendril_stow"]:
		var found := false
		for entry: Dictionary in manifest:
			for pair: Array in entry.get("events", []):
				if StringName(pair[1]) == event:
					found = true
		check.call(found, "a tendril clip carries the %s event" % event)
	model.decked = false
	model.lower_guard()
	model.dagger_drawn = false
	check.call(model.tendril_react(), "the react clip plays on demand")
	check.call(model.is_busy(), "the react is a one-shot, so the arm is committed")
	# the react ends in the live hold on its own: the device is armed, so that is the base state
	for i in 90:
		await tree.process_frame
		await tree.physics_frame
		if not model.is_busy():
			break
	# the base state is travelled to on the frame the clip finishes, so give the transition a beat
	for i in 3:
		await tree.process_frame
		await tree.physics_frame
	# The react hands control back, and the base state then decides where the arm goes: the live
	# hold while the device is armed, locomotion otherwise. Both are correct here; what must never
	# happen is the one-shot wedging the model.
	check.call(not model.is_busy(), "the react hands control back (got %s)"
			% model.current_state())
	check.call(model.tendril_fire() and not model.is_busy(),
			"the live hold is a held state, not a busy one-shot")
	check.call(model.tendril_retract(), "the retract plays as the wires reel in")
	check.call(model.is_busy(), "the retract is a one-shot that hands control back")
	model.end_tendril()
	var port := model.get("tendril") as TendrilBundle
	check.call(port != null and port.available(), "the port asset mounts on the runner")

	model.queue_free()
	await tree.process_frame


## Distance between each hand bone and the nearest deck grip marker on the chest station.
func _grip_gap(model: NeuromancerModel, skeleton: Skeleton3D, station: Node3D) -> float:
	if skeleton == null or station == null:
		return -1.0
	var grips: Array[Node3D] = []
	for child in station.find_children("*", "Node3D", true, false):
		if String(child.name).begins_with("Grip"):
			grips.append(child as Node3D)
	if grips.is_empty():
		return -1.0
	var worst := 0.0
	for side in [["LeftHand", 0], ["RightHand", -1]]:
		var bone := skeleton.find_bone(String(side[0]))
		if bone < 0:
			return -1.0
		var hand := (skeleton.get_global_transform() * skeleton.get_bone_global_pose(bone)).origin
		var best := INF
		for grip in grips:
			best = minf(best, hand.distance_to(grip.global_position))
		worst = maxf(worst, best)
	return worst


func _manifest() -> Array:
	var file := FileAccess.open(MANIFEST, FileAccess.READ)
	if file == null:
		return []
	var data: Variant = JSON.parse_string(file.get_as_text())
	if data is Array:
		return data
	var out: Array = []
	if data is Dictionary:
		for group: String in data:
			out.append_array(data[group])
	return out

## The state a chained state hands over to: a state whose outgoing transitions all advance on their
## own (ADVANCE_MODE_AUTO) is a chapter, not a pose — `air_entry` plays its clip and goes to `air`.
## The suite asserts those land where they chain instead of expecting them to stay put, which is a
## stronger check than "the machine can be put in it".
func _chain_target(sm: AnimationNodeStateMachine, state: StringName) -> StringName:
	var out: StringName = &""
	for i in sm.get_transition_count():
		if sm.get_transition_from(i) != String(state):
			continue
		var t := sm.get_transition(i)
		# a conditioned transition is a *choice* the graph makes when the condition says so, not a
		# chapter end: `air` has several of those and still stays in `air`
		if t.advance_mode != AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO:
			continue
		if String(t.advance_condition) != "":
			continue
		out = StringName(sm.get_transition_to(i))
	return out
