## Builds the WARDEN cast's AnimationLibrary and AnimationTree state machine from each archetype's
## exported animation .glb, so the graphs are reproducible and the clip names stay a single source
## of truth. Same shape as `build_sentinel_anim_graph.gd`: one library per archetype, one state
## machine per archetype, and the same blend-parameter contract.
##
## Run: tools/run_tool.sh build_warden_anim_graph [scout]
##
## Outputs, per archetype
##   assets/characters/enemies/<arch>/animations/<arch>_animation_library.tres
##   scenes/enemies/<arch>_animation_tree.tres
extends RefCounted

const ARCHES := ["scout", "gunner", "marksman", "id_officer"]
const PREFIX := {
	"scout": "Scout", "gunner": "Gunner", "marksman": "Marksman", "id_officer": "Officer",
}
const ANIM_DIR := "res://assets/characters/enemies/%s/animations"
## Blend-space speed = horizontal speed / archetype run speed. The points come from each archetype
## resource, so the walk point is exactly the speed the brain walks at (walk_speed / run_speed) and a
## walking WARDEN plays the walk cycle instead of drifting up into the jog.
var speed_walk := 0.28
var speed_jog := 0.42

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
const CROUCH_DIRS := {
	&"F": Vector2(0, 1), &"B": Vector2(0, -1), &"L": Vector2(1, 0), &"R": Vector2(-1, 0),
}

var arch := "scout"
var prefix := "Scout"
var manifest: Array = []
var animations: Dictionary = {}
var skeleton_path := ""


func run(target_arch := "") -> int:
	var arches: Array = [target_arch] if target_arch != "" else ARCHES
	for name: String in arches:
		if not _build(name):
			return 1
	return 0


func _build(name: String) -> bool:
	arch = name
	prefix = PREFIX[name]
	var archetype: EnemyArchetype = load("res://combat/archetypes/%s.tres" % arch)
	if archetype != null and archetype.run_speed > 0.0:
		speed_walk = archetype.walk_speed / archetype.run_speed
		speed_jog = ((archetype.walk_speed + archetype.run_speed) * 0.5) / archetype.run_speed
	animations.clear()
	if not _load_animations():
		return false
	var library := _build_library()
	if library == null:
		return false
	var lib_path: String = (ANIM_DIR % arch) + "/%s_animation_library.tres" % arch
	# A stale import makes the rebuild read no clips and the save then truncates the shipped library
	# to a stub — which is exactly how one run of this tool wiped a real one. Refuse instead.
	if ResourceLoader.exists(lib_path):
		var shipped := ResourceLoader.load(lib_path) as AnimationLibrary
		if shipped != null and shipped.get_animation_list().size() > library.get_animation_list().size():
			printerr("%s holds %d clips and this rebuild found %d; refusing to overwrite it (reimport the glb first)"
					% [lib_path, shipped.get_animation_list().size(), library.get_animation_list().size()])
			return false
	var err := ResourceSaver.save(library, lib_path)
	if err != OK:
		printerr("could not save %s: %s" % [lib_path, error_string(err)])
		return false
	print("wrote %s (%d animations)" % [lib_path, library.get_animation_list().size()])
	var tree := _build_tree()
	var tree_path := "res://scenes/enemies/%s_animation_tree.tres" % arch
	err = ResourceSaver.save(tree, tree_path)
	if err != OK:
		printerr("could not save %s: %s" % [tree_path, error_string(err)])
		return false
	print("wrote %s" % tree_path)
	_dump_tree(tree, arch + "  ")
	return true


func _build_library() -> AnimationLibrary:
	var glb: String = (ANIM_DIR % arch) + "/%s_animations.glb" % arch
	var scene: PackedScene = load(glb)
	if scene == null:
		printerr("missing %s" % glb)
		return null
	var root := scene.instantiate()
	var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeleton := root.find_child("Skeleton3D", true, false) as Skeleton3D
	if player == null or skeleton == null:
		printerr("%s is missing an AnimationPlayer or Skeleton3D" % glb)
		root.free()
		return null
	# the character scene instances this glb under a node called "Model"
	skeleton_path = "Model/" + String(root.get_path_to(skeleton))
	var library := AnimationLibrary.new()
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
			anim.track_set_path(i, NodePath("%s:%s" % [skeleton_path, bone]))
		anim.step = 1.0 / 30.0
		anim.loop_mode = Animation.LOOP_LINEAR if _loops(String(anim_name)) else Animation.LOOP_NONE
		for event: Array in _events(String(anim_name)):
			var frame := int(event[0])
			var label := StringName(event[1])
			var track := anim.add_track(Animation.TYPE_METHOD)
			anim.track_set_path(track, NodePath("."))
			anim.track_insert_key(track, frame / 30.0, {"method": &"_anim_event", "args": [label]})
		library.add_animation(anim_name, anim)
		animations[anim_name] = anim
	root.free()
	print("  %s: %d clips under %s" % [arch, library.get_animation_list().size(), skeleton_path])
	return library


func _load_animations() -> bool:
	var path: String = (ANIM_DIR % arch) + "/%s_animations.json" % arch
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		printerr("missing manifest %s (run the Blender build first)" % path)
		return false
	var data: Variant = JSON.parse_string(file.get_as_text())
	if data is Array:
		manifest = data
	elif data is Dictionary:
		manifest = []
		for group: String in data:
			manifest.append_array(data[group])
	return manifest.size() > 0


func _clip(clip_name: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node


func _loops(clip_name: String) -> bool:
	for entry: Dictionary in manifest:
		if String(entry.get("name", "")) == clip_name:
			return bool(entry.get("loop", false))
	return false


func _events(clip_name: String) -> Array:
	for entry: Dictionary in manifest:
		if String(entry.get("name", "")) == clip_name:
			return entry.get("events", [])
	return []


func _names(container: AnimationNode) -> PackedStringArray:
	if container is AnimationNodeStateMachine:
		return (container as AnimationNodeStateMachine).get_node_list()
	if container is AnimationNodeBlendTree:
		return (container as AnimationNodeBlendTree).get_node_list()
	return PackedStringArray()


func _dump_tree(node: AnimationNode, label: String) -> void:
	if node is AnimationNodeStateMachine:
		print("%sstates (%d): %s" % [label, _names(node).size(), ", ".join(_names(node))])


func _direction_space(style: String) -> AnimationNodeBlendSpace2D:
	var space := AnimationNodeBlendSpace2D.new()
	space.sync = true
	space.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	space.x_label = "left / right"
	space.y_label = "forward / back"
	for dir: StringName in EIGHT_WAY:
		var clip_name := StringName("%s_%s_%s" % [prefix, style.capitalize(), dir])
		if animations.has(clip_name):
			space.add_blend_point(_clip(clip_name), EIGHT_WAY[dir], -1, String(dir))
	return space


func _locomotion_tree(idle_clip: StringName) -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var speed := AnimationNodeBlendSpace1D.new()
	speed.sync = true
	speed.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED
	tree.add_node("speed", speed, Vector2(380, 0))
	tree.connect_node("output", 0, "speed")
	speed.add_blend_point(_clip(idle_clip), 0.0, -1, "idle")
	var layers := ["walk", "jog", "run"]
	var heights := [speed_walk, speed_jog, 1.0]
	for i in layers.size():
		var space := _direction_space(layers[i])
		if space.get_blend_point_count() == 0:
			continue
		tree.add_node(layers[i], space, Vector2(120, -300 + i * 220))
		speed.add_blend_point(tree.get_node(layers[i]), heights[i], -1, layers[i])
	return tree


func _crouch_tree() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var space := AnimationNodeBlendSpace2D.new()
	space.sync = true
	space.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	space.x_label = "left / right"
	space.y_label = "forward / back"
	tree.add_node("move", space, Vector2(150, 0))
	tree.connect_node("output", 0, "move")
	space.add_blend_point(_clip(StringName("%s_Crouch_Idle" % prefix)), Vector2.ZERO, -1, "idle")
	for dir: StringName in EIGHT_WAY:
		var clip_name := StringName("%s_Crouch_%s" % [prefix, dir])
		if animations.has(clip_name):
			space.add_blend_point(_clip(clip_name), EIGHT_WAY[dir] * 1.0, -1, String(dir))
	return tree


## The one-shot states every archetype has, in tree order: state name -> clip suffix.
const SHARED_STATES := [
	["fire", "Fire"],
	["fire_burst", "Fire_Burst"],
	["reload", "Reload"],
	["reload_empty", "Reload_Empty"],
	["raise", "Raise"],
	["lower", "Lower"],
	["melee_butt", "Melee_Butt"],
	["hit_front", "Hit_Front"],
	["hit_back", "Hit_Back"],
	["stagger", "Stagger"],
	["flinch_aim", "Flinch_Aim"],
	["knockdown", "Knockdown"],
	["get_up", "Get_Up"],
	["death_collapse", "Death_Collapse"],
	["death_blown_back", "Death_Blown_Back"],
]

## Archetype-only states: the behaviour clips each role owns.
const ROLE_STATES := {
	"scout": [["sprint_flank", "Sprint_Flank"], ["vault", "Vault"]],
	"gunner": [["suppress", "Suppress_Braced"], ["brace_advance", "Brace_Advance"]],
	"marksman": [["crouch_settle", "Crouch_Settle"]],
	"id_officer": [["alert_call", "Alert_Call"], ["chip_handover", "Chip_Handover"],
		["chip_pull", "Chip_Pull"]],
}


func _build_tree() -> AnimationNodeStateMachine:
	var sm := AnimationNodeStateMachine.new()
	sm.add_node("locomotion", _locomotion_tree(StringName("%s_Idle" % prefix)), Vector2(0, 0))
	sm.add_node("crouch", _crouch_tree(), Vector2(0, 200))
	sm.add_node("aim", _clip(StringName("%s_Aim_Idle" % prefix)), Vector2(0, 400))

	var states: Array = SHARED_STATES.duplicate()
	states.append_array(ROLE_STATES.get(arch, []))
	var y := 0.0
	for pair: Array in states:
		var state: String = pair[0]
		var clip_name := StringName("%s_%s" % [prefix, pair[1]])
		if not animations.has(clip_name):
			printerr("missing clip %s for state %s" % [clip_name, state])
			continue
		sm.add_node(state, _clip(clip_name), Vector2(680, y))
		y += 90.0

	var core: Array[StringName] = [&"locomotion", &"crouch", &"aim"]
	for a in core:
		for b in core:
			if a != b:
				_add_transition(sm, a, b)
	for pair: Array in states:
		var state: StringName = StringName(pair[0])
		for base in core:
			_add_transition(sm, base, state)
			_add_transition(sm, state, base)
	for a: StringName in [&"fire", &"fire_burst"]:
		if sm.has_node(String(a)):
			_add_transition(sm, a, &"aim")
			_add_transition(sm, &"aim", a)
	if sm.has_node("knockdown") and sm.has_node("get_up"):
		_add_transition(sm, &"knockdown", &"get_up")
		_add_transition(sm, &"get_up", &"aim")
		_add_transition(sm, &"stagger", &"get_up")
	for death: StringName in [&"death_collapse", &"death_blown_back"]:
		if sm.has_node(String(death)):
			_add_transition(sm, &"stagger", death)
			_add_transition(sm, &"hit_front", death)
	return sm


func _add_transition(sm: AnimationNodeStateMachine, from: StringName, to: StringName) -> void:
	if not sm.has_node(String(from)) or not sm.has_node(String(to)) or from == to:
		return
	for i in sm.get_transition_count():
		if sm.get_transition_from(i) == String(from) and sm.get_transition_to(i) == String(to):
			return
	var t := AnimationNodeStateMachineTransition.new()
	AnimTransitionPlan.apply(t, from, to)
	sm.add_transition(String(from), String(to), t)
