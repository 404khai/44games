## Builds Sentinel's AnimationLibrary and AnimationTree state machine from the exported
## animation .glb, so the graph is reproducible and the clip names stay a single source of truth.
##
## Run: tools/run_tool.sh build_sentinel_anim_graph
##
## Outputs
##   assets/characters/sentinel/animations/sentinel_animation_library.tres
##   scenes/characters/sentinel_animation_tree.tres
##
## Track paths in the exported .glb are relative to the animation scene's own root; here they are
## rewritten to sit under the character scene's instanced model ("Model/...").
extends RefCounted

const ANIM_DIR := "res://assets/characters/sentinel/animations"
const GLB := "sentinel_animations.glb"
const SKELETON_PATH := "Model/Sentinel_Armature/Skeleton3D"
const MANIFEST := ANIM_DIR + "/sentinel_animations.json"
const LIBRARY := ANIM_DIR + "/sentinel_animation_library.tres"
const TREE := "res://scenes/characters/sentinel_animation_tree.tres"
const MODEL_PREFIX := "Model/"

## blend-space speed = speed / sprint_speed (sentinel.tres: walk 2.0, jog 3.1, run 4.6, sprint 7.4)
const SPEED_WALK := 0.27
const SPEED_JOG := 0.42
const SPEED_RUN := 0.62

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

var manifest: Array = []
var animations: Dictionary = {}


func run() -> int:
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
		var sm := container as AnimationNodeStateMachine
		out = sm.get_node_list()
	elif container is AnimationNodeBlendTree:
		var bt := container as AnimationNodeBlendTree
		out = bt.get_node_list()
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
	for file: String in [GLB]:
		var path := ANIM_DIR + "/" + file
		var scene: PackedScene = load(path)
		if scene == null:
			printerr("missing %s" % path)
			continue
		var root := scene.instantiate()
		var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if player == null:
			printerr("no AnimationPlayer in %s" % path)
			root.free()
			continue
		for anim_name: StringName in player.get_animation_list():
			var anim := player.get_animation(anim_name).duplicate(true) as Animation
			for i in anim.get_track_count():
				var type := anim.track_get_type(i)
				if type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_POSITION_3D:
					continue
				var text := String(anim.track_get_path(i))
				if not text.contains(":"):
					continue
				var bone := text.get_slice(":", 1)
				anim.track_set_path(i, NodePath("%s:%s" % [SKELETON_PATH, bone]))
			anim.step = 1.0 / 30.0
			anim.loop_mode = Animation.LOOP_LINEAR if _loops(String(anim_name)) else Animation.LOOP_NONE
			for event: Array in events.get(String(anim_name), []):
				var frame := int(event[0])
				var label := StringName(event[1])
				var track := anim.add_track(Animation.TYPE_METHOD)
				anim.track_set_path(track, NodePath("."))
				anim.track_insert_key(track, frame / 30.0, {"method": &"_anim_event", "args": [label]})
			library.add_animation(anim_name, anim)
			animations[anim_name] = anim
		var count := library.get_animation_list().size()
		root.free()
		print("  %s: %d clips" % [file, count])
	print("library: %d clips" % library.get_animation_list().size())
	return library


func _directory_space(prefix: String) -> AnimationNodeBlendSpace2D:
	var space := AnimationNodeBlendSpace2D.new()
	space.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	# the eight directions of one gait are the same cycle turned: keep them on one clock
	space.sync = true
	space.x_label = "left / right"
	space.y_label = "forward / back"
	var style := String(prefix)
	for dir: StringName in EIGHT_WAY:
		var name := StringName("Sentinel_%s_%s" % [style, dir])
		if not animations.has(name):
			continue
		space.add_blend_point(_clip(name), EIGHT_WAY[dir] * 1.0, -1, String(dir))
	return space


func _locomotion_tree(style_prefixes: Array, idle_clip: StringName) -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	# the blend tree already owns its "output" node: connect into it instead of adding one
	var speed := AnimationNodeBlendSpace1D.new()
	# walk, jog, run and sprint are one stride at four cadences. Sync makes the blend hand the cycle
	# over at the phase it is at instead of restarting each neighbour at frame 0, which is what a
	# walk-to-run blend looks like when a foot skips.
	speed.sync = true
	tree.add_node("speed", speed, Vector2(380, 0))
	tree.connect_node("output", 0, "speed")
	speed.add_blend_point(_clip(idle_clip), 0.0, -1, "idle")
	var layers := ["walk", "jog", "run", "sprint"]
	var heights := [SPEED_WALK, SPEED_JOG, SPEED_RUN, 1.0]
	for i in mini(style_prefixes.size(), layers.size()):
		var space := _directory_space(style_prefixes[i])
		if space.get_blend_point_count() == 0:
			continue
		var node_name := String(layers[i])
		if tree.has_node(node_name):
			printerr("duplicate blend tree node %s in %s" % [node_name, idle_clip])
			node_name = "%s_%d" % [node_name, i]
		tree.add_node(node_name, space, Vector2(120, -300 + i * 200))
		speed.add_blend_point(tree.get_node(node_name), heights[i], -1, node_name)
	return tree


func _crouch_tree() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var space := AnimationNodeBlendSpace2D.new()
	space.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	tree.add_node("move", space, Vector2(150, 0))
	tree.connect_node("output", 0, "move")
	space.add_blend_point(_clip(&"Sentinel_Crouch_Idle"), Vector2.ZERO, -1, "idle")
	for dir: StringName in EIGHT_WAY:
		var name := StringName("Sentinel_Crouch_%s" % dir)
		if animations.has(name):
			space.add_blend_point(_clip(name), EIGHT_WAY[dir] * 1.0, -1, String(dir))
	return tree


func _crouch_combat_tree() -> AnimationNodeBlendTree:
	# the same fold with the sword up: the guard owns the hands, the step rides underneath
	var tree := AnimationNodeBlendTree.new()
	var space := AnimationNodeBlendSpace2D.new()
	space.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	tree.add_node("move", space, Vector2(150, 0))
	tree.connect_node("output", 0, "move")
	if animations.has(&"Sentinel_Crouch_Combat_Idle"):
		space.add_blend_point(_clip(&"Sentinel_Crouch_Combat_Idle"), Vector2.ZERO, -1, "idle")
	var armed := {
		&"F": Vector2(0, 1), &"B": Vector2(0, -1), &"L": Vector2(1, 0), &"R": Vector2(-1, 0),
	}
	for dir: StringName in armed:
		var name := StringName("Sentinel_Crouch_Combat_%s" % dir)
		if animations.has(name):
			space.add_blend_point(_clip(name), armed[dir], -1, String(dir))
	return tree


func _freefall_tree() -> AnimationNodeBlendSpace1D:
	var space := AnimationNodeBlendSpace1D.new()
	space.add_blend_point(_clip(&"Sentinel_Freefall_Spread"), 0.0, -1, "spread")
	if animations.has(&"Sentinel_Freefall_Dive"):
		space.add_blend_point(_clip(&"Sentinel_Freefall_Dive"), 1.0, -1, "dive")
	return space


func _air_space() -> AnimationNodeBlendSpace1D:
	var space := AnimationNodeBlendSpace1D.new()
	space.add_blend_point(_clip(&"Sentinel_Airborne"), 0.0, -1, "airborne")
	if animations.has(&"Sentinel_Jump_Start"):
		space.add_blend_point(_clip(&"Sentinel_Jump_Start"), 1.0, -1, "takeoff")
	return space


## The handovers a crossfade cannot hide, authored from the shipped clips (see
## tools/anim_transition_clips.gd). Each is added to the library under its own name and given a state.
func _add_entry_clips(library: AnimationLibrary) -> void:
	var made := {
		&"Sentinel_Air_Entry": AnimTransitionClips.build(library, &"Sentinel_Run_F",
				&"Sentinel_Airborne", 7, 5.0 / 30.0, 0.0, AnimTransitionClips.AIR_ENTRY_ARC, &"ease_out"),
		&"Sentinel_Slide_Entry": AnimTransitionClips.build(library, &"Sentinel_Crouch_F",
				&"Sentinel_Sprint_Slide", 8, 0.0, 0.15, AnimTransitionClips.SLIDE_ENTRY_ARC, &"ease_in_out"),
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
	sm.add_node("locomotion", _locomotion_tree(["Walk", "Jog", "Run", "Sprint"], &"Sentinel_Idle"), Vector2(0, 0))
	sm.add_node("crouch", _crouch_tree(), Vector2(0, 200))
	if animations.has(&"Sentinel_Crouch_Combat_Idle"):
		sm.add_node("crouch_combat", _crouch_combat_tree(), Vector2(0, 320))
	sm.add_node("air", _air_space(), Vector2(0, 400))
	sm.add_node("freefall", _freefall_tree(), Vector2(0, 600))
	sm.add_node("combat_move", _locomotion_tree(["Combat_Walk", "Combat_Jog", "Combat_Run"],
			&"Sentinel_Combat_Idle"), Vector2(320, 0))

	var singles := {
		&"jump": &"Sentinel_Jump_Start",
		&"land_soft": &"Sentinel_Land_Soft",
		&"land_hard": &"Sentinel_Land_Hard",
		&"vault": &"Sentinel_Vault",
		&"mantle": &"Sentinel_Mantle",
		&"slide": &"Sentinel_Sprint_Slide",
		&"hang": &"Sentinel_Ledge_Hang_Idle",
		&"climb": &"Sentinel_Climb_Up",
		&"draw": &"Sentinel_Draw",
		&"sheathe": &"Sentinel_Sheathe",
		&"attack_l1": &"Sentinel_Attack_L1",
		&"attack_l2": &"Sentinel_Attack_L2",
		&"attack_l3": &"Sentinel_Attack_L3",
		&"heavy_overhead": &"Sentinel_Attack_Heavy_Overhead",
		&"heavy_thrust": &"Sentinel_Attack_Heavy_Thrust",
		&"block": &"Sentinel_Block_Idle",
		&"block_impact": &"Sentinel_Block_Impact",
		&"parry": &"Sentinel_Parry",
		&"riposte": &"Sentinel_Riposte",
		&"dodge_roll": &"Sentinel_Dodge_Roll",
		&"backstep": &"Sentinel_Backstep",
		&"takedown_front": &"Sentinel_Takedown_Front",
		&"takedown_back": &"Sentinel_Takedown_Back",
		&"hit_front": &"Sentinel_Hit_Front",
		&"hit_back": &"Sentinel_Hit_Back",
		&"stagger": &"Sentinel_Stagger",
		&"knockdown": &"Sentinel_Knockdown",
		&"get_up": &"Sentinel_Get_Up",
		&"air_entry": &"Sentinel_Air_Entry",
		&"slide_entry": &"Sentinel_Slide_Entry",
		&"stand_to_crouch": &"Sentinel_Stand_To_Crouch",
		&"crouch_to_stand": &"Sentinel_Crouch_To_Stand",
		&"crouch_turn_l": &"Sentinel_Crouch_Turn_L",
		&"crouch_turn_r": &"Sentinel_Crouch_Turn_R",
	}
	var y := 0.0
	for state: StringName in singles:
		var clip_name: StringName = singles[state]
		if not animations.has(clip_name):
			printerr("missing clip %s for state %s" % [clip_name, state])
			continue
		sm.add_node(state, _clip(clip_name), Vector2(680, y))
		y += 90.0

	# crossfades: every pair's length and curve comes from `AnimTransitionPlan` (scripts/characters/
	# anim_transition_plan.gd), so a gait step, a stance change, a landing and a death are not all
	# given the same 160 ms. The graph no longer decides how long a seam is; the plan does.
	var core: Array[StringName] = [&"locomotion", &"crouch", &"air", &"combat_move"]
	if sm.has_node("crouch_combat"):
		core.append(&"crouch_combat")
	for a in core:
		for b in core:
			if a != b:
				_add_transition(sm, a, b)
	for state: StringName in singles:
		for base in core:
			_add_transition(sm, base, state)
			_add_transition(sm, state, base)
	for a: StringName in [&"attack_l1", &"attack_l2", &"attack_l3"]:
		for b: StringName in [&"attack_l1", &"attack_l2", &"attack_l3"]:
			if a != b:
				_add_transition(sm, a, b)
	for chain: Array in [
		[&"slide_entry", &"slide"], [&"air_entry", &"air"],
		[&"jump", &"air"], [&"air", &"land_soft"], [&"air", &"land_hard"],
		[&"hang", &"climb"], [&"climb", &"locomotion"], [&"knockdown", &"get_up"],
		[&"get_up", &"combat_move"], [&"draw", &"combat_move"], [&"sheathe", &"locomotion"],
		[&"freefall", &"air"],
	]:
		_add_transition(sm, chain[0], chain[1])
	# an entry clip is a one-shot chapter: it hands over on its own last frame, whatever the model is
	# doing, so a model that re-asserts its base state every frame cannot wedge it — but only onto its
	# own destination. Making every outgoing transition AUTO left five candidates with equal priority,
	# and Godot then picked whichever it saw first (crouch_combat, not air).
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
	return sm


## A chapter that ends in a held base state hands over on its own last frame. Without this the graph
## only settles if the model happens to travel on the very next frame, which is why
## `tendril_retract` could sit there after a retract instead of reaching `tendril_idle`.
func _add_transition(sm: AnimationNodeStateMachine, from: StringName, to: StringName) \
		-> AnimationNodeStateMachineTransition:
	if not sm.has_node(String(from)) or not sm.has_node(String(to)):
		return null
	if from == to:
		return null
	for i in sm.get_transition_count():
		if sm.get_transition_from(i) == String(from) and sm.get_transition_to(i) == String(to):
			return sm.get_transition(i)
	var t := AnimationNodeStateMachineTransition.new()
	AnimTransitionPlan.apply(t, from, to)
	sm.add_transition(String(from), String(to), t)
	return t
