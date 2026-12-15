## WARDEN animation-set checks for the smoke suite: every archetype's library loads, every clip in
## its manifest exists with tracks on the right skeleton, every AnimationTree state is reachable,
## the gun rides the right hand, and the magazine follows the reload into the left hand.
extends RefCounted

const ARCHES := ["scout", "gunner", "marksman", "id_officer"]
const SCENE := "res://scenes/enemies/%s.tscn"
const LIBRARY := "res://assets/characters/enemies/%s/animations/%s_animation_library.tres"
const MANIFEST := "res://assets/characters/enemies/%s/animations/%s_animations.json"
## Minimum clips per archetype: 32 locomotion + 8 combat + 8 reactions + the role's behaviour set.
const MIN_CLIPS := 48

var checks := 0
var failures: PackedStringArray = []
var tree: SceneTree


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree


func run(check: Callable) -> void:
	for arch: String in ARCHES:
		await _arch(arch, check)


func _arch(arch: String, check: Callable) -> void:
	var lib: AnimationLibrary = load(LIBRARY % [arch, arch])
	if not check.call(lib != null and lib.get_animation_list().size() >= MIN_CLIPS,
			"%s: animation library loads (%d clips)" % [arch,
				lib.get_animation_list().size() if lib else 0]):
		return
	var manifest := _manifest(arch)
	check.call(manifest.size() == lib.get_animation_list().size(),
			"%s: manifest lists every clip (%d)" % [arch, manifest.size()])
	for entry: Dictionary in manifest:
		var clip := StringName(entry.get("name", ""))
		var anim: Animation = lib.get_animation(clip)
		if not check.call(anim != null, "%s: clip %s exists" % [arch, clip]):
			continue
		var bones := 0
		for i in anim.get_track_count():
			if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				bones += 1
		check.call(bones >= 20, "%s: clip %s animates %d bones" % [arch, clip, bones])
		var events: Array = entry.get("events", [])
		var methods := 0
		for i in anim.get_track_count():
			if anim.track_get_type(i) == Animation.TYPE_METHOD:
				methods += 1
		check.call(methods == events.size(), "%s: clip %s carries %d event(s)" % [arch, clip, methods])
		check.call(absf(anim.length - float(entry.get("duration", 0.0))) < 0.08,
				"%s: clip %s length %.2fs" % [arch, clip, anim.length])

	var packed: PackedScene = load(SCENE % arch)
	if not check.call(packed != null, "%s: character scene loads" % arch):
		return
	var model := packed.instantiate() as WardenModel
	tree.root.add_child(model)
	var tree_node := model.get_node(^"AnimationTree") as AnimationTree
	var player := model.get_node(^"AnimationPlayer") as AnimationPlayer
	if not check.call(tree_node != null and tree_node.active, "%s: AnimationTree is built and active" % arch):
		model.queue_free()
		return
	check.call(player.get_animation_list().size() >= MIN_CLIPS,
			"%s: AnimationPlayer carries the clip library" % arch)

	# every track must point into the character scene's own skeleton
	var sample: Animation = lib.get_animation(StringName(manifest[0]["name"]))
	var path := ""
	for i in sample.get_track_count():
		if sample.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			path = String(sample.track_get_path(i))
			break
	check.call(path.contains("Skeleton3D:"), "%s: tracks target the model skeleton (%s)" % [arch, path])

	# the blend spaces the AI drives
	var machine := tree_node.tree_root as AnimationNodeStateMachine
	check.call(machine != null, "%s: tree root is a state machine" % arch)
	if machine != null:
		var loco := machine.get_node(&"locomotion") as AnimationNodeBlendTree
		check.call(loco != null, "%s: locomotion blend tree exists" % arch)
		if loco != null:
			var walk := loco.get_node(&"walk") as AnimationNodeBlendSpace2D
			var run := loco.get_node(&"run") as AnimationNodeBlendSpace2D
			check.call(walk != null and walk.get_blend_point_count() == 8,
					"%s: walk space carries all eight directions" % arch)
			check.call(run != null and run.get_blend_point_count() == 8,
					"%s: run space carries all eight directions" % arch)
		var crouch := machine.get_node(&"crouch") as AnimationNodeBlendTree
		if crouch != null:
			var move := crouch.get_node(&"move") as AnimationNodeBlendSpace2D
			check.call(move != null and move.get_blend_point_count() == 5,
					"%s: crouch space carries idle plus four directions" % arch)

	# the gun and the magazine
	var holder := WeaponHolder.new()
	model.add_child(holder)
	holder.bind(model)
	model.configure_weapon_holder(holder)
	check.call(holder.socket is BoneAttachment3D and (holder.socket as BoneAttachment3D).bone_name ==
			&"RightHand", "%s: weapon socket rides RightHand" % arch)
	check.call(holder.hold_basis.is_equal_approx(WardenModel.GRIP_BASIS),
			"%s: weapon grip basis applied" % arch)
	if check.call(lib.has_animation(StringName(_clip_name(arch, "Reload"))),
			"%s: reload clip present" % arch):
		var mag := _equip_weapon(holder)
		check.call(mag != null, "%s: weapon carries a magazine node" % arch)
		if mag != null:
			var home := mag.get_transform()
			model._anim_event(&"mag_out")
			await tree.physics_frame
			await tree.process_frame
			var hand := _left_hand_position(model)
			var gap := mag.global_position.distance_to(hand)
			check.call(gap < 0.25, "%s: magazine leaves the well into the left hand (%.2f m)" % [arch, gap])
			# and it must sit down the fingers, not edge-on in the fist: the magazine's long axis is
			# the weapon's -Y, which the hand's +Y runs along when the grip basis is right
			var align := absf(mag.global_transform.basis.y.normalized().dot(
					_finger_axis(model)))
			check.call(align > 0.85, "%s: magazine rides the fingers (alignment %.2f)" % [arch, align])
			model._anim_event(&"mag_in")
			await tree.process_frame
			check.call(mag.get_transform().is_equal_approx(home),
					"%s: magazine returns to the weapon on mag_in" % arch)

	# a one-shot must hand control back (the tree reports clip names, not state names)
	if check.call(model.play(&"fire"), "%s: a one-shot can be played" % arch):
		await tree.process_frame
		check.call(model.is_busy(), "%s: one-shot takes control" % arch)
		var animation := ""
		if model.animation_player() != null and model.animation_player().current_animation != "":
			animation = model.animation_player().current_animation
		var wait_frames := 0
		while model.is_busy() and wait_frames < 240:
			await tree.process_frame
			wait_frames += 1
		check.call(not model.is_busy(), "%s: one-shot releases after %s (%d frames)" % [arch, animation, wait_frames])

	# every state is reached
	var states := model.all_states()
	check.call(states.size() >= 18, "%s: state machine exposes %d states" % [arch, states.size()])
	var missed: PackedStringArray = []
	for state: StringName in states:
		model.review(state)
		await tree.process_frame
		await tree.physics_frame
		await tree.process_frame
		if model.current_state() != state:
			missed.append(String(state))
	check.call(missed.is_empty(), "%s: tree reaches all %d states%s" % [arch, states.size(),
			"" if missed.is_empty() else " (missed %s)" % ", ".join(missed)])

	model.queue_free()
	await tree.process_frame


func _clip_name(arch: String, suffix: String) -> String:
	var prefixes := {"scout": "Scout", "gunner": "Gunner", "marksman": "Marksman",
		"id_officer": "Officer"}
	var prefix: String = prefixes[arch]
	return "%s_%s" % [prefix, suffix]


func _equip_weapon(holder: WeaponHolder) -> Node3D:
	var archetype: EnemyArchetype = load("res://combat/archetypes/%s.tres" % _arch_of(holder))
	if archetype == null or archetype.weapon == null:
		return null
	var weapon := holder.equip(archetype.weapon.model_scene, archetype.weapon.model_scale)
	if weapon == null:
		return null
	for node in weapon.find_children("*", "Node3D", true, false):
		if String(node.name).contains("Magazine"):
			return node as Node3D
	return null


func _arch_of(holder: WeaponHolder) -> String:
	var node := holder.get_parent()
	if node is WardenModel:
		return String((node as WardenModel).arch)
	return "scout"


func _finger_axis(model: WardenModel) -> Vector3:
	if model.skeleton == null:
		return Vector3.UP
	var bone := model.skeleton.find_bone("LeftHand")
	if bone < 0:
		return Vector3.UP
	return (model.skeleton.global_transform * model.skeleton.get_bone_global_pose(bone)).basis.y.normalized()


func _left_hand_position(model: WardenModel) -> Vector3:
	if model.skeleton == null:
		return Vector3.INF
	var bone := model.skeleton.find_bone("LeftHand")
	if bone < 0:
		return Vector3.INF
	return (model.skeleton.global_transform * model.skeleton.get_bone_global_pose(bone)).origin


func _manifest(arch: String) -> Array:
	var file := FileAccess.open(MANIFEST % [arch, arch], FileAccess.READ)
	if file == null:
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
