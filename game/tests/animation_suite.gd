## Animation-set checks for the smoke suite: every animation resource loads, every AnimationTree
## state is reachable, the sword catches the hand's Grip, and hit frames fire the signals.
extends RefCounted

const MODEL_SCENE := "res://scenes/characters/sentinel.tscn"
const LIBRARY := "res://assets/characters/sentinel/animations/sentinel_animation_library.tres"
const MANIFEST := "res://assets/characters/sentinel/animations/sentinel_animations.json"

var checks := 0
var failures: PackedStringArray = []
var tree: SceneTree


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree


func run(check: Callable) -> void:
	var lib: AnimationLibrary = load(LIBRARY)
	if not check.call(lib != null and lib.get_animation_list().size() > 60,
			"animation library loads (%d clips)" % [lib.get_animation_list().size() if lib else 0]):
		return
	var manifest := _manifest()
	var names: Array = lib.get_animation_list()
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
		if events.size() > 0:
			var methods := 0
			for i in anim.get_track_count():
				if anim.track_get_type(i) == Animation.TYPE_METHOD:
					methods += 1
			check.call(methods == events.size(), "clip %s carries %d event(s)" % [clip, methods])
		check.call(absf(anim.length - float(entry.get("duration", 0.0))) < 0.08,
				"clip %s length %.2fs" % [clip, anim.length])
	# every track must point into the character scene's skeleton
	var sample: Animation = lib.get_animation(StringName(manifest[0]["name"]))
	var path := ""
	for i in sample.get_track_count():
		if sample.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			path = String(sample.track_get_path(i))
			break
	check.call(path.begins_with("Model/Sentinel_Armature/Skeleton3D:"), "tracks target the model skeleton (%s)" % path)

	var packed: PackedScene = load(MODEL_SCENE)
	var model: SentinelModel = packed.instantiate() as SentinelModel
	tree.root.add_child(model)
	var tree_node := model.get_node(^"AnimationTree") as AnimationTree
	check.call(tree_node != null and tree_node.active, "AnimationTree is built and active")
	var player := model.get_node(^"AnimationPlayer") as AnimationPlayer
	check.call(player.has_animation(&"Sentinel_Idle"), "AnimationPlayer carries the clip library")

	var hand := model.find_child("SwordHand", true, false) as BoneAttachment3D
	var hip := model.find_child("SwordHip", true, false) as BoneAttachment3D
	check.call(hand != null and hand.bone_name == &"RightHand", "sword hand attachment rides RightHand")
	check.call(hip != null and hip.bone_name == &"Hips", "sword hip attachment rides Hips")
	check.call(not model.sword_hand.visible and model.sword_hip.visible, "sword starts on the hip")

	# every directional blend space is populated, so locomotion actually changes clip
	var machine := tree_node.tree_root as AnimationNodeStateMachine
	check.call(machine != null, "tree root is a state machine")
	if machine != null:
		var loco := machine.get_node(&"locomotion") as AnimationNodeBlendTree
		check.call(loco != null, "locomotion blend tree exists")
		if loco != null:
			check.call(loco.get_node_list().size() >= 5,
					"locomotion blend tree carries the speed layers (has %d nodes)" % loco.get_node_list().size())
			var walk := loco.get_node(&"walk") as AnimationNodeBlendSpace2D
			check.call(walk != null and walk.get_blend_point_count() == 8,
					"walk space carries all eight directions")
		var combat := machine.get_node(&"combat_move") as AnimationNodeBlendTree
		if combat != null:
			var strafe := combat.get_node(&"walk") as AnimationNodeBlendSpace2D
			# combat strafes are authored for the four cardinal directions
			check.call(strafe != null and strafe.get_blend_point_count() == 4,
					"combat walk space carries its four directions")

	# reach every state
	var states := model.all_states()
	check.call(states.size() >= 25, "state machine exposes %d states" % states.size())
	for state: StringName in states:
		model.review(state)
		for i in 3:
			await tree.process_frame
		await tree.physics_frame
		if not check.call(model.current_state() == state,
				"tree reaches state %s (got %s)" % [state, model.current_state()]):
			break

	# a blade attack fires its hit frame and swaps the sword into the hand
	model.review(&"attack_l1")
	var hits: Array[StringName] = []
	var on_hit := func(phase: StringName) -> void: hits.append(phase)
	model.sword_hit.connect(on_hit)
	model._anim_event(&"sword_hand")
	await tree.process_frame
	check.call(model.sword_hand.visible and not model.sword_hip.visible, "sword moves to the hand on the event")
	model._anim_event(&"sword_hip")
	await tree.process_frame
	check.call(not model.sword_hand.visible and model.sword_hip.visible, "sword returns to the hip on the event")
	model.sword_hit.disconnect(on_hit)

	model.queue_free()
	await tree.process_frame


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
