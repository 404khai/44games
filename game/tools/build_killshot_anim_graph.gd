## Builds Killshot's own animation graph: his clip library and the blend tree his driver script drives.
##
##   godot --headless --path game --script res://tools/build_killshot_anim_graph.gd
##
## Killshot used to borrow Sentinel's shared state machine, which has no weapon-stance state at all,
## so an equipped rifle played the arms-down locomotion idle and the gun hung from the fist. His tree
## is built here from his own clips: the locomotion spine plus a stance layer that blends the rifle
## and pistol hold/aim clips on the condition parameters the controller already writes.
##
## The clips are extracted from his exported rig into their own library so a rebuild of the shared
## runner library cannot take the stances away from him: every clip the tree names is his.
extends SceneTree

const GLB := "res://assets/characters/killshot/killshot.glb"
const CLIP_LIBRARY := "res://characters/killshot/killshot_clips.tres"
const TREE := "res://scenes/characters/killshot_animation_tree.tres"

## Blend space x positions for the five-gait locomotion spine.
const GAITS := [0.0, 0.25, 0.5, 0.75, 1.0]

var _clips := {}
var _missing: Array[String] = []


func _initialize() -> void:
	var rig := (load(GLB) as PackedScene).instantiate()
	var player := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for name in player.get_animation_list():
		_clips[String(name)] = true
	var library := AnimationLibrary.new()
	var kept := 0
	for name in player.get_animation_list():
		if String(name).begins_with("KS_"):
			library.add_animation(name, _rebased(player.get_animation(name)))
			kept += 1
	# A stale import makes the rebuild read no clips and the save then truncates the shipped library
	# to a stub — which is exactly how one run of this tool wiped a real one. Refuse instead.
	if ResourceLoader.exists(CLIP_LIBRARY):
		var shipped := ResourceLoader.load(CLIP_LIBRARY) as AnimationLibrary
		if shipped != null and shipped.get_animation_list().size() > library.get_animation_list().size():
			printerr("%s holds %d clips and this rebuild found %d; refusing to overwrite it (reimport the glb first)"
					% [CLIP_LIBRARY, shipped.get_animation_list().size(), library.get_animation_list().size()])
			return
	var err := ResourceSaver.save(library, CLIP_LIBRARY)
	print("clips: %d of %d saved to %s (err %d)" % [kept, player.get_animation_list().size(), CLIP_LIBRARY, err])
	var tree := _build_tree()
	err = ResourceSaver.save(tree, TREE)
	print("tree: saved to %s (err %d)" % [TREE, err])
	if _missing.is_empty():
		print("tree: every clip resolves against Killshot's own rig")
	else:
		print("tree: MISSING CLIPS ", _missing)
	quit(0 if _missing.is_empty() else 1)


## The rig is instanced under `Model` in every runner scene, so a clip lifted straight out of the
## imported GLB has to have that segment added or its tracks resolve to nothing and the pose silently
## never applies.
func _rebased(source: Animation) -> Animation:
	var anim := source.duplicate() as Animation
	for i in anim.get_track_count():
		var path := anim.track_get_path(i)
		if not String(path).begins_with("Model/"):
			anim.track_set_path(i, NodePath("Model/" + String(path)))
	return anim


func _build_tree() -> AnimationNodeBlendTree:
	var root := AnimationNodeBlendTree.new()
	var blend := AnimationNodeBlendTree.new()

	## LOCATION: the two five-gait locomotion spines (rifle and pistol), blended by the weapon
	## amount, then crossed with the stance layer, the crouch, the air pose and the vault.
	var loco_rifle := _space(["KS_Loco_Idle", "KS_Loco_Walk", "KS_Loco_Jog", "KS_Loco_Run", "KS_Loco_Sprint"])
	var loco_pistol := _space(["KS_Loco_Idle", "KS_Loco_Walk_Pistol", "KS_Loco_Jog_Pistol",
			"KS_Loco_Run_Pistol", "KS_Loco_Sprint_Pistol"])
	## The stance layer: the low/high carry clips against the aim clips. `blend/stance/blend_amount`
	## is 0 at the hip and 1 aiming, so the aim clip takes over exactly as the sight picture comes in.
	var aim_rifle := _space(["KS_Rifle_Idle_Low", "KS_Rifle_Idle_High", "KS_Rifle_Aim"], 3)
	var aim_pistol := _space(["KS_Pistol_Idle_Low", "KS_Pistol_Idle_High", "KS_Pistol_Aim"], 3)
	var crouch_loco := _space(["KS_Loco_Crouch_Idle", "KS_Loco_Crouch_Walk"], 2)

	var sources := [
		["loco_rifle", loco_rifle], ["loco_pistol", loco_pistol],
		["aim_rifle", aim_rifle], ["aim_pistol", aim_pistol],
		["crouch_loco", crouch_loco],
		["airborne", _clip("KS_Trav_Airborne")], ["vault", _clip("KS_Trav_Vault")],
	]
	for pair in sources:
		blend.add_node(pair[0], pair[1], Vector2.ZERO)

	## Every crossing is a Blend2 whose two inputs come from the layer below it.
	var mix := [
		["weapon", "loco_rifle", "loco_pistol"],
		["weapon_aim", "aim_rifle", "aim_pistol"],
		["stance", "weapon", "weapon_aim"],
		["crouch", "stance", "crouch_loco"],
		["air", "crouch", "airborne"],
		["vault_end", "air", "vault"],
	]
	for entry in mix:
		blend.add_node(entry[0], AnimationNodeBlend2.new(), Vector2.ZERO)
	for entry in mix:
		blend.connect_node(entry[0], 0, entry[1])
		blend.connect_node(entry[0], 1, entry[2])

	root.add_node("blend", blend, Vector2.ZERO)
	root.connect_node("output", 0, "blend")
	blend.connect_node("output", 0, "vault_end")
	return root


## Gaits sit on the speed span at the fractions the controller reports (idle 0, walk 0.25, jog 0.5,
## run 0.75, sprint 1); any other set of poses is spread evenly across the same span, so the last pose
## in the list is the one a full blend amount reaches.
func _space(names: Array, count := -1) -> AnimationNodeBlendSpace1D:
	var space := AnimationNodeBlendSpace1D.new()
	var total := names.size() if count < 0 else count
	space.min_space = 0.0
	space.max_space = 1.0
	for i in names.size():
		var at: float = GAITS[i] if count < 0 and names.size() <= GAITS.size() \
				else float(i) / maxf(1.0, float(total - 1))
		space.add_blend_point(_clip(names[i]), at)
	return space


func _clip(name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = name if _clips.has(name) else _substitute(name)
	return node


## Nearest clip the rig does carry, so one renamed export cannot take the whole graph down. Anything
## substituted is reported and fails the build, because a stance that silently plays idle is the
## defect this tree exists to fix.
func _substitute(name: String) -> StringName:
	var fallback := name
	if "Pistol" in name:
		fallback = "KS_Loco_Idle_Pistol"
	elif "Rifle" in name or "Crouch" in name:
		fallback = "KS_Loco_Idle"
	elif _clips.has("KS_Loco_Idle"):
		fallback = "KS_Loco_Idle"
	if not _clips.has(fallback):
		fallback = String(_clips.keys()[0])
	_missing.append("%s -> %s" % [name, fallback])
	return StringName(fallback)
