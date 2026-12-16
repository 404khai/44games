## Builds the Neuromancer's AnimationLibrary and AnimationTree state machine from the exported
## animation .glb, exactly like `build_sentinel_anim_graph.gd` does for Sentinel, so all three
## runners share one clip pipeline and one parameter contract.
##
## Run: tools/run_tool.sh build_neuromancer_anim_graph
##
## Outputs
##   assets/characters/neuromancer/animations/neuromancer_animation_library.tres
##   scenes/characters/neuromancer_animation_tree.tres
##
## Track paths in the exported .glb are relative to the animation scene's own root; here they are
## rewritten to sit under the character scene's instanced model ("Model/...").
extends RefCounted

const ANIM_DIR := "res://assets/characters/neuromancer/animations"
const GLB := "neuromancer_animations.glb"
const MODEL_GLB := "res://assets/characters/neuromancer/neuromancer.glb"
const MANIFEST := ANIM_DIR + "/neuromancer_animations.json"
const LIBRARY := ANIM_DIR + "/neuromancer_animation_library.tres"
const TREE := "res://scenes/characters/neuromancer_animation_tree.tres"
const MODEL_PREFIX := "Model/"

## blend-space speed = gameplay speed / sprint_speed, from `characters/neuromancer.tres`
## (walk 2.0, sprint 7.2) and the pace his jog clip is authored at (3.0)
const SPEED_WALK := 0.278
const SPEED_JOG := 0.417
const SPEED_RUN := 0.625

const EIGHT_WAY := {
	&"F": Vector2(0.0, 1.0),
	&"FL": Vector2(1.0, 1.0),
	&"FR": Vector2(-1.0, 1.0),
	&"L": Vector2(1.0, 0.0),
	&"R": Vector2(-1.0, 0.0),
	&"BL": Vector2(1.0, -1.0),
	&"BR": Vector2(-1.0, -1.0),
	&"B": Vector2(0.0, -1.0),
}
const FOUR_WAY := {
	&"F": Vector2(0.0, 1.0), &"B": Vector2(0.0, -1.0),
	&"L": Vector2(1.0, 0.0), &"R": Vector2(-1.0, 0.0),
}

var manifest: Array = []
var animations: Dictionary = {}
var skeleton_path := ""


func run() -> int:
	skeleton_path = _skeleton_path()
	if skeleton_path == "":
		printerr("could not find the skeleton in %s" % MODEL_GLB)
		return 1
	print("skeleton path: %s" % skeleton_path)
	manifest = _load_manifest()
	var library := _build_library()
	if library == null:
		return 1
	_add_entry_clips(library)
	# A stale import makes the rebuild read no clips and the save then truncates the shipped library
	# to a stub — which is exactly how one run of this tool wiped a real one. Refuse instead.
	if ResourceLoader.exists(LIBRARY):
		var shipped := ResourceLoader.load(LIBRARY) as AnimationLibrary
		if shipped != null and shipped.get_animation_list().size() > library.get_animation_list().size():
			printerr("%s holds %d clips and this rebuild found %d; refusing to overwrite it (reimport the glb first)"
					% [LIBRARY, shipped.get_animation_list().size(), library.get_animation_list().size()])
			return 1
	var err := ResourceSaver.save(library, LIBRARY)
	if err != OK:
		printerr("could not save library: %s" % error_string(err))
		return 1
	print("wrote %s (%d animations)" % [LIBRARY, library.get_animation_list().size()])
	var tree := _build_tree()
	err = ResourceSaver.save(tree, TREE)
	if err != OK:
		printerr("could not save tree: %s" % error_string(err))
		return 1
	print("wrote %s" % TREE)
	_dump_tree(tree, "")
	return 0


## The bone track prefix every clip is rewritten to: the instanced model's own skeleton.
func _skeleton_path() -> String:
	var packed: PackedScene = load(MODEL_GLB)
	if packed == null:
		return ""
	var root := packed.instantiate()
	var path := ""
	for node in root.find_children("*", "Skeleton3D", true, false):
		path = MODEL_PREFIX + String(root.get_path_to(node))
		break
	root.free()
	return path


func _dump_tree(node: AnimationNode, prefix: String) -> void:
	if node is AnimationNodeStateMachine:
		var sm := node as AnimationNodeStateMachine
		print("%sstates (%d): %s" % [prefix, _names(sm).size(), ", ".join(_names(sm))])
		for state: String in _names(sm):
			_dump_tree(sm.get_node(state), prefix + "  ")
	elif node is AnimationNodeBlendTree:
		var bt := node as AnimationNodeBlendTree
		print("%sblend tree: %s" % [prefix, ", ".join(_names(bt))])
		for child: String in _names(bt):
			_dump_tree(bt.get_node(child), prefix + "  ")


func _names(container: AnimationNode) -> PackedStringArray:
	var out: PackedStringArray = []
	if container is AnimationNodeStateMachine:
		out = (container as AnimationNodeStateMachine).get_node_list()
	elif container is AnimationNodeBlendTree:
		out = (container as AnimationNodeBlendTree).get_node_list()
	return out


func _load_manifest() -> Array:
	var file := FileAccess.open(MANIFEST, FileAccess.READ)
	if file == null:
		printerr("missing manifest %s (run the Blender build first)" % MANIFEST)
		return []
	var data: Variant = JSON.parse_string(file.get_as_text())
	if data is Array:
		return data
	if data is Dictionary:
		var out: Array = []
		for group: String in data:
			out.append_array(data[group])
		return out
	return []


func _clip(name: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = name
	return node


func _loops(clip_name: String) -> bool:
	for entry: Dictionary in manifest:
		if String(entry.get("name", "")) == clip_name:
			return bool(entry.get("loop", false))
	return false


func _build_library() -> AnimationLibrary:
	var events := {}
	for entry: Dictionary in manifest:
		events[String(entry.get("name", ""))] = entry.get("events", [])
	var library := AnimationLibrary.new()
	var scene: PackedScene = load(ANIM_DIR + "/" + GLB)
	if scene == null:
		printerr("missing %s" % (ANIM_DIR + "/" + GLB))
		return null
	var root := scene.instantiate()
	var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		printerr("no AnimationPlayer in %s" % GLB)
		root.free()
		return null
	for anim_name: StringName in player.get_animation_list():
		var anim := player.get_animation(anim_name).duplicate(true) as Animation
		for i in anim.get_track_count():
			var type := anim.track_get_type(i)
			if type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_POSITION_3D:
				continue
			var text := String(anim.track_get_path(i))
			if not text.contains(":"):
				continue
			anim.track_set_path(i, NodePath("%s:%s" % [skeleton_path, text.get_slice(":", 1)]))
		anim.step = 1.0 / 30.0
		anim.loop_mode = Animation.LOOP_LINEAR if _loops(String(anim_name)) else Animation.LOOP_NONE
		for event: Array in events.get(String(anim_name), []):
			var track := anim.add_track(Animation.TYPE_METHOD)
			anim.track_set_path(track, NodePath("."))
			anim.track_insert_key(track, int(event[0]) / 30.0,
					{"method": &"_anim_event", "args": [StringName(event[1])]})
		library.add_animation(anim_name, anim)
		animations[anim_name] = anim
	root.free()
	print("library: %d clips" % library.get_animation_list().size())
	return library


func _direction_space(style: String, dirs: Dictionary) -> AnimationNodeBlendSpace2D:
	var space := AnimationNodeBlendSpace2D.new()
	space.sync = true
	space.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	space.x_label = "left / right"
	space.y_label = "forward / back"
	for dir: StringName in dirs:
		var name := StringName("Neuromancer_%s_%s" % [style, dir])
		if not animations.has(name):
			continue
		space.add_blend_point(_clip(name), dirs[dir], -1, String(dir))
	return space


func _eight_way(style: String) -> AnimationNodeBlendSpace2D:
	return _direction_space(style, EIGHT_WAY)


func _locomotion_tree(idle_clip: StringName) -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var speed := AnimationNodeBlendSpace1D.new()
	# walk, jog, run and sprint are one stride at four cadences: the blend hands the cycle over at
	# the phase it is at instead of restarting each neighbour at frame 0
	speed.sync = true
	tree.add_node("speed", speed, Vector2(380, 0))
	tree.connect_node("output", 0, "speed")
	speed.add_blend_point(_clip(idle_clip), 0.0, -1, "idle")
	var layers := ["Walk", "Jog", "Run", "Sprint"]
	var heights := [SPEED_WALK, SPEED_JOG, SPEED_RUN, 1.0]
	for i in layers.size():
		var space := _eight_way(layers[i])
		if space.get_blend_point_count() == 0:
			continue
		var node_name := String(layers[i]).to_lower()
		tree.add_node(node_name, space, Vector2(120, -300 + i * 200))
		speed.add_blend_point(tree.get_node(node_name), heights[i], -1, node_name)
	return tree


func _crouch_tree() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var space := _direction_space("Crouch", EIGHT_WAY)
	tree.add_node("move", space, Vector2(150, 0))
	tree.connect_node("output", 0, "move")
	space.add_blend_point(_clip(&"Neuromancer_Crouch_Idle"), Vector2.ZERO, -1, "idle")
	return tree


func _crouch_dagger_tree() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var space := AnimationNodeBlendSpace2D.new()
	space.sync = true
	space.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	tree.add_node("move", space, Vector2(150, 0))
	tree.connect_node("output", 0, "move")
	if animations.has(&"Neuromancer_Crouch_Dagger_Idle"):
		space.add_blend_point(_clip(&"Neuromancer_Crouch_Dagger_Idle"), Vector2.ZERO, -1, "idle")
	for dir: StringName in FOUR_WAY:
		var name := StringName("Neuromancer_Crouch_Dagger_%s" % dir)
		if animations.has(name):
			space.add_blend_point(_clip(name), FOUR_WAY[dir] * 1.0, -1, String(dir))
	return tree


func _dagger_tree() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var speed := AnimationNodeBlendSpace1D.new()
	tree.add_node("speed", speed, Vector2(380, 0))
	tree.connect_node("output", 0, "speed")
	speed.add_blend_point(_clip(&"Neuromancer_Dagger_Idle"), 0.0, -1, "idle")
	var layers := ["Dagger_Walk", "Dagger_Jog"]
	var heights := [SPEED_WALK, SPEED_JOG]
	for i in layers.size():
		var space := _direction_space(layers[i], FOUR_WAY)
		if space.get_blend_point_count() == 0:
			continue
		var node_name := String(layers[i]).to_lower()
		tree.add_node(node_name, space, Vector2(120, -240 + i * 240))
		speed.add_blend_point(tree.get_node(node_name), heights[i], -1, node_name)
	return tree


func _tablet_tree() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var speed := AnimationNodeBlendSpace1D.new()
	tree.add_node("speed", speed, Vector2(380, 0))
	tree.connect_node("output", 0, "speed")
	speed.add_blend_point(_clip(&"Neuromancer_Tablet_Idle"), 0.0, -1, "idle")
	if animations.has(&"Neuromancer_Tablet_Walk"):
		speed.add_blend_point(_clip(&"Neuromancer_Tablet_Walk"), SPEED_WALK, -1, "walk")
	if animations.has(&"Neuromancer_Tablet_Run"):
		speed.add_blend_point(_clip(&"Neuromancer_Tablet_Run"), SPEED_RUN, -1, "run")
	return tree


## The melee chain: one state, four cuts, picked by `parameters/melee/variant/transition_request`.
## The input names the tree takes for the melee cut, in variant order.
const MELEE_INPUTS: Array[String] = ["slash", "stab", "backstab", "backhand"]


func _melee_tree() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var variant := AnimationNodeTransition.new()
	variant.set_input_count(MELEE_INPUTS.size())
	for i in MELEE_INPUTS.size():
		variant.set_input_name(i, MELEE_INPUTS[i])
	tree.add_node("variant", variant, Vector2(0, 0))
	tree.connect_node("output", 0, "variant")
	var cuts: Array[StringName] = [&"Neuromancer_Dagger_Slash", &"Neuromancer_Dagger_Stab",
			&"Neuromancer_Dagger_Backstab", &"Neuromancer_Dagger_Backhand"]
	for i in cuts.size():
		if not animations.has(cuts[i]):
			printerr("missing melee clip %s" % cuts[i])
			continue
		var node_name := MELEE_INPUTS[i]
		tree.add_node(node_name, _clip(cuts[i]), Vector2(-220, -240 + i * 160))
		tree.connect_node("variant", i, node_name)
	return tree


func _air_space() -> AnimationNodeBlendSpace1D:
	var space := AnimationNodeBlendSpace1D.new()
	space.add_blend_point(_clip(&"Neuromancer_Airborne"), 0.0, -1, "airborne")
	space.add_blend_point(_clip(&"Neuromancer_Jump_Start"), 1.0, -1, "takeoff")
	return space


func _freefall_tree() -> AnimationNodeBlendSpace1D:
	var space := AnimationNodeBlendSpace1D.new()
	space.add_blend_point(_clip(&"Neuromancer_Freefall_Spread"), 0.0, -1, "spread")
	if animations.has(&"Neuromancer_Freefall_Dive"):
		space.add_blend_point(_clip(&"Neuromancer_Freefall_Dive"), 1.0, -1, "dive")
	return space


## Every one-shot state, in the order the lab lists them.
const SINGLES := {
	&"jump": &"Neuromancer_Jump_Start",
	&"land_soft": &"Neuromancer_Land_Soft",
	&"land_hard": &"Neuromancer_Land_Hard",
	&"vault": &"Neuromancer_Vault",
	&"mantle": &"Neuromancer_Mantle",
	&"slide": &"Neuromancer_Sprint_Slide",
	&"air_entry": &"Neuromancer_Air_Entry",
	&"slide_entry": &"Neuromancer_Slide_Entry",
	&"hang": &"Neuromancer_Ledge_Hang_Idle",
	&"climb": &"Neuromancer_Climb_Up",
	&"thruster": &"Neuromancer_Thruster_Burst",
	&"deck_deploy": &"Neuromancer_Deck_Deploy",
	&"deck_flinch": &"Neuromancer_Deck_Flinch",
	&"deck_stow": &"Neuromancer_Deck_Stow",
	&"tablet_open": &"Neuromancer_Tablet_Open",
	&"tablet_close": &"Neuromancer_Tablet_Close",
	&"sight_activate": &"Neuromancer_Sight_Activate",
	&"sight_cast": &"Neuromancer_Sight_Cast",
	&"sight_release": &"Neuromancer_Sight_Release",
	&"sight_lower": &"Neuromancer_Sight_Lower",
	&"cloak_activate": &"Neuromancer_Cloak_Activate",
	&"cloak_break": &"Neuromancer_Cloak_Break",
	&"cloak_stun": &"Neuromancer_Cloak_Stun",
	&"dagger_draw": &"Neuromancer_Dagger_Draw",
	&"dagger_slash": &"Neuromancer_Dagger_Slash",
	&"dagger_block_impact": &"Neuromancer_Dagger_Block_Impact",
	&"dagger_stow_hip": &"Neuromancer_Dagger_Stow_Hip",
	&"dagger_stow_forearm": &"Neuromancer_Dagger_Stow_Forearm",
	&"tendril_react": &"Neuromancer_Tendril_React",
	&"tendril_retract": &"Neuromancer_Tendril_Retract",
	&"hit_front": &"Neuromancer_Hit_Front",
	&"hit_back": &"Neuromancer_Hit_Back",
	&"stagger": &"Neuromancer_Stagger",
	&"knockdown": &"Neuromancer_Knockdown",
	&"get_up": &"Neuromancer_Get_Up",
	&"death_front": &"Neuromancer_Death_Front",
	&"death_back": &"Neuromancer_Death_Back",
}


## The handovers a crossfade cannot hide (tools/anim_transition_clips.gd): the air entry from the
## run's own push-off, and the slide entry from the crouch he slides out of.
func _add_entry_clips(library: AnimationLibrary) -> void:
	var made := {
		&"Neuromancer_Air_Entry": AnimTransitionClips.build(library, &"Neuromancer_Run_F",
				&"Neuromancer_Airborne", 7, 4.0 / 30.0, 0.0, AnimTransitionClips.AIR_ENTRY_ARC,
				&"ease_out"),
		&"Neuromancer_Slide_Entry": AnimTransitionClips.build(library, &"Neuromancer_Crouch_F",
				&"Neuromancer_Sprint_Slide", 8, 0.0, 0.15, AnimTransitionClips.SLIDE_ENTRY_ARC,
				&"ease_in_out"),
	}
	for clip: StringName in made:
		var anim: Animation = made[clip]
		if anim == null:
			printerr("could not author %s" % clip)
			continue
		library.add_animation(clip, anim)
		animations[clip] = anim
		print("  authored %s (%d tracks, %.2f s)" % [clip, anim.get_track_count(), anim.length])


func _build_tree() -> AnimationNodeStateMachine:
	var sm := AnimationNodeStateMachine.new()
	sm.add_node("locomotion", _locomotion_tree(&"Neuromancer_Idle"), Vector2(0, 0))
	sm.add_node("crouch", _crouch_tree(), Vector2(0, 180))
	if animations.has(&"Neuromancer_Crouch_Dagger_Idle"):
		sm.add_node("crouch_dagger", _crouch_dagger_tree(), Vector2(0, 300))
	sm.add_node("air", _air_space(), Vector2(0, 360))
	sm.add_node("freefall", _freefall_tree(), Vector2(0, 540))
	sm.add_node("deck", _clip(&"Neuromancer_Deck_Work"), Vector2(320, 0))
	sm.add_node("tablet", _tablet_tree(), Vector2(320, 180))
	sm.add_node("dagger_move", _dagger_tree(), Vector2(320, 360))
	sm.add_node("dagger_block", _clip(&"Neuromancer_Dagger_Block"), Vector2(320, 540))
	sm.add_node("sight", _clip(&"Neuromancer_Sight_Scan"), Vector2(320, 720))
	sm.add_node("cloak", _clip(&"Neuromancer_Cloak_Move"), Vector2(320, 900))
	sm.add_node("melee", _melee_tree(), Vector2(320, 1080))
	# The tendril lash's two held states: the live hold while the wires are out, and the stowed idle
	# the arm settles into. Both loop, so they are travelled to like a base state, never `play()`d.
	sm.add_node("tendril_fire", _clip(&"Neuromancer_Tendril_Fire"), Vector2(320, 1260))
	sm.add_node("tendril_idle", _clip(&"Neuromancer_Tendril_Idle"), Vector2(320, 1440))

	var y := 0.0
	for state: StringName in SINGLES:
		var clip_name: StringName = SINGLES[state]
		if not animations.has(clip_name):
			printerr("missing clip %s for state %s" % [clip_name, state])
			continue
		sm.add_node(state, _clip(clip_name), Vector2(700, y))
		y += 90.0

	var core: Array[StringName] = [&"locomotion", &"crouch", &"air", &"deck", &"tablet",
			&"dagger_move", &"dagger_block", &"sight", &"cloak", &"melee", &"tendril_fire",
			&"tendril_idle"]
	for a in core:
		for b in core:
			if a != b:
				_add_transition(sm, a, b)
	for state: StringName in SINGLES:
		for base in core:
			_add_transition(sm, base, state)
			_add_transition(sm, state, base)
	# the chains that read as one move; their lengths come from `AnimTransitionPlan`
	var chains: Array = [
		[&"air_entry", &"air"], [&"slide_entry", &"slide"],
		[&"jump", &"air"], [&"air", &"land_soft"], [&"air", &"land_hard"],
		[&"air", &"thruster"], [&"thruster", &"air"],
		[&"hang", &"climb"], [&"climb", &"locomotion"],
		[&"deck_deploy", &"deck"], [&"deck", &"deck_stow"],
		[&"deck", &"deck_flinch"], [&"deck_flinch", &"deck"],
		[&"tablet_open", &"tablet"], [&"tablet", &"tablet_close"],
		[&"sight_activate", &"sight"], [&"sight", &"sight_cast"],
		[&"sight_cast", &"sight_release"], [&"sight_release", &"sight"], [&"sight", &"sight_lower"],
		[&"cloak_activate", &"cloak"], [&"cloak", &"cloak_break"],
		[&"cloak_break", &"cloak_stun"], [&"cloak_stun", &"locomotion"],
		[&"dagger_draw", &"dagger_move"], [&"melee", &"dagger_move"],
		[&"dagger_move", &"dagger_block"], [&"dagger_block", &"dagger_block_impact"],
		[&"dagger_block_impact", &"dagger_block"],
		[&"dagger_move", &"dagger_stow_hip"], [&"dagger_move", &"dagger_stow_forearm"],
		[&"knockdown", &"get_up"], [&"get_up", &"locomotion"],
		[&"freefall", &"air"],
		[&"tendril_react", &"tendril_fire"], [&"tendril_fire", &"tendril_retract"],
		[&"tendril_retract", &"tendril_idle"], [&"tendril_idle", &"locomotion"],
		[&"tendril_fire", &"tendril_idle"],
	]
	for link: Array in chains:
		_add_transition(sm, link[0], link[1])

	# an entry clip hands over on its own last frame, but only onto its own destination: marking every
	# outgoing transition AUTO left five equal-priority candidates for Godot to pick a winner from
	for entry: StringName in [&"air_entry", &"slide_entry"]:
		var onto: String = "air" if entry == &"air_entry" else "slide"
		if not sm.has_node(String(entry)):
			continue
		for i in sm.get_transition_count():
			if sm.get_transition_from(i) != String(entry):
				continue
			var t := sm.get_transition(i)
			if sm.get_transition_to(i) == onto:
				t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
				t.priority = 2
			elif t.advance_mode == AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO:
				t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	_add_triggers(sm, core)
	return sm


## Trigger parameters the other systems write straight into the tree
## (`docs/hacking-contracts.md` §5): `parameters/conditions/<name>` (bool). The melee cut is chosen
## by `parameters/melee/variant/transition_request` (String: slash, stab, backstab, backhand).
## Godot nests advance conditions under `parameters/conditions/`, so naming a condition `melee`
## produces exactly the path the hacking layer writes.
const TRIGGERS := {
	&"melee": [&"melee", 0.06],
	&"block": [&"dagger_block", 0.10],
	&"dagger_draw": [&"dagger_draw", 0.08],
	&"dagger_stow": [&"dagger_stow_hip", 0.08],
	&"cyber_sight": [&"sight_activate", 0.08],
	&"cyberdeck": [&"deck_deploy", 0.08],
	&"tablet": [&"tablet_open", 0.08],
	&"cloak": [&"cloak_activate", 0.08],
	&"tendril": [&"tendril_react", 0.08],
}


func _add_triggers(sm: AnimationNodeStateMachine, core: Array[StringName]) -> void:
	for condition: StringName in TRIGGERS:
		var target: StringName = TRIGGERS[condition][0]
		var fade: float = TRIGGERS[condition][1]
		for base in core:
			if base == target:
				continue
			# Godot refuses two transitions between one pair of states, so the trigger's condition
			# goes on the pair's existing crossfade. `travel()` ignores advance conditions, so the
			# model can still drive the same state directly; the condition only adds the automatic
			# entry path the other systems use by writing the parameter.
			var t: AnimationNodeStateMachineTransition = _find_transition(sm, base, target)
			if t == null:
				# the trigger table's third column is no longer read: the plan decides the length of
				# this seam, the same way it decides every other one
				t = _add_transition(sm, base, target)
			if String(t.advance_condition) == "":
				t.advance_condition = String(condition)
				t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO


func _has_condition(sm: AnimationNodeStateMachine, from: StringName, to: StringName,
		condition: StringName) -> bool:
	for i in sm.get_transition_count():
		if sm.get_transition_from(i) == String(from) and sm.get_transition_to(i) == String(to) \
				and String(sm.get_transition(i).advance_condition) == String(condition):
			return true
	return false


func _find_transition(sm: AnimationNodeStateMachine, from: StringName, to: StringName) -> AnimationNodeStateMachineTransition:
	for i in sm.get_transition_count():
		if sm.get_transition_from(i) == String(from) and sm.get_transition_to(i) == String(to):
			return sm.get_transition(i)
	return null


## A chapter that ends in a held base state hands over on its own last frame. Without this the graph
## only settles if the model happens to travel on the very next frame, which is why
## `tendril_retract` could sit there after a retract instead of reaching `tendril_idle`.
func _add_transition(sm: AnimationNodeStateMachine, from: StringName, to: StringName) -> AnimationNodeStateMachineTransition:
	if not sm.has_node(String(from)) or not sm.has_node(String(to)) or from == to:
		return null
	var existing: AnimationNodeStateMachineTransition = _find_transition(sm, from, to)
	if existing != null:
		return existing
	var t := AnimationNodeStateMachineTransition.new()
	AnimTransitionPlan.apply(t, from, to)
	sm.add_transition(String(from), String(to), t)
	return t
