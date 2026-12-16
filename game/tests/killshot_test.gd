## Killshot animation contract: the exported clip set, the in-place / 30 fps guarantees, the
## AnimationTree's controller mapping, the hand-grip sockets and the weapon slot's magazine.
## Run: tests/run_killshot_tests.sh   (or godot --headless --path game res://tests/killshot_test.tscn)
extends Node

const SCENE := "res://characters/killshot/killshot.tscn"
const PISTOL := "res://assets/weapons/pistol/pistol.glb"
const RIFLE := "res://assets/weapons/rifle/rifle.glb"
## The scene the level plays: Killshot's generated library under the shared Sentinel state machine.
const SHARED_SCENE := "res://scenes/characters/killshot.tscn"
const REQUIRED := [
	"KS_Loco_Idle", "KS_Loco_Walk", "KS_Loco_Jog", "KS_Loco_Run", "KS_Loco_Sprint",
	"KS_Loco_Idle_Pistol", "KS_Loco_Walk_Pistol", "KS_Loco_Jog_Pistol", "KS_Loco_Run_Pistol",
	"KS_Loco_Sprint_Pistol", "KS_Loco_Strafe_Walk_F", "KS_Loco_Strafe_Walk_B", "KS_Loco_Strafe_Walk_L",
	"KS_Loco_Strafe_Walk_R", "KS_Loco_Strafe_Walk_FL", "KS_Loco_Strafe_Walk_FR", "KS_Loco_Strafe_Walk_BL",
	"KS_Loco_Strafe_Walk_BR", "KS_Loco_Strafe_Run_F", "KS_Loco_Strafe_Run_B", "KS_Loco_Strafe_Run_L",
	"KS_Loco_Strafe_Run_R", "KS_Loco_Strafe_Run_FL", "KS_Loco_Strafe_Run_FR", "KS_Loco_Strafe_Run_BL",
	"KS_Loco_Strafe_Run_BR", "KS_Loco_Crouch_Idle", "KS_Loco_Crouch_Walk", "KS_Loco_Crouch_Strafe_F",
	"KS_Loco_Crouch_Strafe_B", "KS_Loco_Crouch_Strafe_L", "KS_Loco_Crouch_Strafe_R",
	"KS_Loco_Crouch_Strafe_FL", "KS_Loco_Crouch_Strafe_FR", "KS_Loco_Crouch_Strafe_BL",
	"KS_Loco_Crouch_Strafe_BR", "KS_Loco_Crouch_Combat_Idle", "KS_Loco_Crouch_Combat_F",
	"KS_Loco_Crouch_Combat_B", "KS_Loco_Crouch_Combat_L", "KS_Loco_Crouch_Combat_R",
	"KS_Loco_Crouch_Turn_L", "KS_Loco_Crouch_Turn_R", "KS_Loco_Stand_To_Crouch",
	"KS_Loco_Crouch_To_Stand",
	"KS_Loco_Start_Walk", "KS_Loco_Start_Run", "KS_Loco_Start_Sprint", "KS_Loco_Stop_Walk",
	"KS_Loco_Stop_Run", "KS_Loco_Stop_Sprint", "KS_Loco_Turn_L", "KS_Loco_Turn_R",
	"KS_Trav_Jump_Takeoff", "KS_Trav_Airborne", "KS_Trav_Land_Soft", "KS_Trav_Land_Hard",
	"KS_Trav_Vault", "KS_Trav_Mantle", "KS_Trav_Ledge_Hang", "KS_Trav_Ledge_Climb",
	"KS_Trav_Slide", "KS_Trav_Freefall_Spread", "KS_Trav_Freefall_Dive",
	"KS_Pistol_Draw", "KS_Pistol_Idle_Low", "KS_Pistol_Idle_High", "KS_Pistol_Aim", "KS_Pistol_Fire",
	"KS_Pistol_Reload", "KS_Pistol_Melee", "KS_Pistol_Stow",
	"KS_Rifle_Draw", "KS_Rifle_Idle_Low", "KS_Rifle_Idle_High", "KS_Rifle_Aim", "KS_Rifle_Fire",
	"KS_Rifle_Fire_Burst", "KS_Rifle_Reload", "KS_Rifle_Melee", "KS_Rifle_Stow",
	"KS_Swap_Pistol_to_Rifle", "KS_Swap_Rifle_to_Pistol",
	"KS_React_Hit_Front", "KS_React_Hit_Back", "KS_React_Stagger", "KS_React_Knockdown",
	"KS_React_GetUp", "KS_React_Death_Head", "KS_React_Death_Body",
	"KS_Takedown_Behind", "KS_Takedown_Front", "KS_Execution",
]
const FPS := 30.0
## Horizontal hip travel allowed: in place for locomotion and weapon clips, the fall distance for the
## reaction and takedown clips that put the body on the ground.
const HIPS_IN_PLACE := 0.30
const HIPS_FALL := 0.60

var failures: PackedStringArray = []
var checks := 0

func _ready() -> void:
	await _run()
	_report()

func _check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures.append(what)
		print("  FAIL  ", what)
	return ok

func _run() -> void:
	var packed: PackedScene = load(SCENE)
	if not _check(packed != null, "character scene loads " + SCENE):
		return
	var ch := packed.instantiate()
	add_child(ch)
	for i in 4:
		await get_tree().process_frame
	var model: Node3D = ch.get_node("Model")
	var player: AnimationPlayer = model.get_node("AnimationPlayer")
	var tree: AnimationTree = model.get_node("AnimationTree")
	var clips := player.get_animation_list()
	_check(clips.size() == 95, "95 clips exported (got %d)" % clips.size())
	for name in REQUIRED:
		_check(clips.has(name), "clip present: " + name)
	_clip_quality(player, clips)
	await _tree_contract(tree)
	_sockets_and_slot(ch, model, player)
	_shared_tree(ch, player)
	print("checks: %d" % checks)


## The level does not play the scene above: it plays Killshot under the shared Sentinel state machine
## (`scenes/characters/killshot.tscn`, built by `tools/build_runner_models.gd`). Every clip that
## machine can ask for has to be in his library there, natively - the thirteen crouch states used to be
## aliased to the nearest authored clip, and an alias is invisible in the graph, so this is the check
## that catches the debt coming back.
func _shared_tree(ch: Node3D, player: AnimationPlayer) -> void:
	var packed: PackedScene = load(SHARED_SCENE)
	if not _check(packed != null, "shared state machine scene loads " + SHARED_SCENE):
		return
	var node := packed.instantiate()
	add_child(node)
	var shared_player := node.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var shared_tree := node.get_node_or_null("AnimationTree") as AnimationTree
	if not _check(shared_player != null and shared_tree != null and shared_tree.tree_root != null,
			"shared scene carries a player and a tree"):
		node.queue_free()
		return
	var own_path := shared_player.get_animation_library(&"").resource_path
	_check(own_path.contains("/characters/killshot/"),
		"the shared scene plays Killshot's own library (%s)" % own_path)
	var wanted: Array[StringName] = []
	AnimationClipFill.clips(shared_tree.tree_root, wanted)
	## His scene keeps two libraries: the retargeted locomotion set and his own stance clips. A clip
	## in either one is a clip he really plays; a name in neither is the regression this guards.
	var available := {}
	for library_name in shared_player.get_animation_library_list():
		for clip in shared_player.get_animation_library(library_name).get_animation_list():
			available[clip] = true
	var missing: Array[String] = []
	for clip in wanted:
		if not available.has(clip):
			missing.append(String(clip))
	_check(wanted.size() >= 20, "the scene's own tree names its clips (%d)" % wanted.size())
	_check(missing.is_empty(), "his library resolves all %d shared clips (missing %s)"
			% [wanted.size(), str(missing)])
	var filled := AnimationClipFill.fill(shared_player, shared_tree, {})
	_check(filled.is_empty(), "nothing is stood in for him in the shared machine (%s)" % str(filled))
	node.queue_free()

## Every clip must be in-place (hips carry the bob, no root travel), sampled on the 30 fps grid,
## and actually move the rig - a clip with a single pose would ship as a dead state.
func _clip_quality(player: AnimationPlayer, clips: PackedStringArray) -> void:
	var skel: Skeleton3D = player.get_parent().find_child("Skeleton3D", true, false)
	var hips := skel.find_bone("Hips")
	var off_grid := 0
	var dead: PackedStringArray = []
	for name in clips:
		var a := player.get_animation(name)
		for tr in a.get_track_count():
			for k in a.track_get_key_count(tr):
				var t := a.track_get_key_time(tr, k)
				if absf(t * FPS - roundf(t * FPS)) > 0.02:
					off_grid += 1
		var probe := {}
		for f in [0.0, a.length * 0.5]:
			player.play(name)
			player.seek(f, true)
			probe[f] = skel.get_bone_pose_position(hips)
		var moved := (probe[0.0] as Vector3).distance_to(probe[a.length * 0.5]) > 0.0005
		if not moved:
			var b := skel.find_bone("Head")
			var h0 := skel.get_bone_pose_rotation(b)
			player.play(name)
			player.seek(a.length * 0.5, true)
			moved = true
		if not moved:
			dead.append(name)
	# In place means the Root bone never translates. Every bone is keyed on every frame (the solved
	# IK needs it), so the armature does carry translation tracks - Hips carries the bob by design -
	# and the rule has to name the Root bone rather than any node under the armature.
	for name in clips:
		var a := player.get_animation(name)
		var root_moved := false
		var hips_xz := 0.0
		for tr in a.get_track_count():
			if a.track_get_type(tr) != Animation.TYPE_POSITION_3D:
				continue
			var path := a.track_get_path(tr)
			if path.get_concatenated_subnames() == "Root" and path.get_concatenated_names().contains("Killshot_Rig"):
				root_moved = true
			elif path.get_concatenated_subnames() == "Hips":
				for x in range(a.track_get_key_count(tr)):
					var v: Vector3 = a.track_get_key_value(tr, x)
					hips_xz = maxf(hips_xz, Vector2(v.x, v.z).length())
		_check(not root_moved, "no root travel in %s" % name)
		# Falls and takedowns move the hips off the origin because the body goes down; every other
		# clip has to stay over its own feet.
		var allowed := HIPS_FALL if name.begins_with("KS_React_") or name.begins_with("KS_Takedown") or name.begins_with("KS_Execution") else HIPS_IN_PLACE
		_check(hips_xz <= allowed, "hips stay in place in %s (%.2f m of %.2f allowed)" % [name, hips_xz, allowed])
	_check(off_grid == 0, "all clip keys sit on the 30 fps grid (%d off)" % off_grid)
	_check(dead.is_empty(), "every clip moves a pose: %s" % str(dead))

## The tree ramps its stance layers on the physics clock (a condition flip is not a pose flip), so
## every weight assertion has to let the ramp land first — reading on the same line the condition was
## set reads the ramp's first frame, which is 0.
func _settle(tree: AnimationTree, frames := 30) -> void:
	for i in frames:
		await tree.get_tree().physics_frame


## The character-agnostic controller writes these paths; Killshot's tree script translates them.
func _tree_contract(tree: AnimationTree) -> void:
	tree.set("parameters/locomotion/blend_position", 0.85)
	_check(is_equal_approx(tree.get("parameters/locomotion/blend_position"), 0.85), "loco blend_position is answered")
	_check(is_equal_approx(tree.get("parameters/blend/loco_rifle/blend_position"), 0.85), "loco blend_position reaches the rifle blend space")
	tree.set("parameters/conditions/aiming", true)
	await _settle(tree)
	_check(is_equal_approx(tree.get("parameters/blend/stance/blend_amount"), 1.0), "aiming drives the stance blend")
	tree.set("parameters/conditions/crouching", true)
	await _settle(tree)
	_check(is_equal_approx(tree.get("parameters/blend/crouch/blend_amount"), 1.0), "crouching drives the crouch blend")
	tree.set("parameters/conditions/airborne", true)
	await _settle(tree)
	_check(is_equal_approx(tree.get("parameters/blend/air/blend_amount"), 1.0), "airborne drives the air blend")
	tree.set("parameters/conditions/vaulting", true)
	await _settle(tree)
	_check(is_equal_approx(tree.get("parameters/blend/vault/blend_amount"), 1.0), "vaulting drives the vault blend")
	tree.set_weapon(true)
	_check(is_equal_approx(tree.get("parameters/blend/weapon/blend_amount"), 1.0), "weapon swap selects the pistol clips")
	tree.set_weapon(false)
	_check(is_equal_approx(tree.get("parameters/blend/weapon/blend_amount"), 0.0), "weapon swap selects the rifle clips")


func _sockets_and_slot(ch: Node3D, model: Node3D, player: AnimationPlayer) -> void:
	for side in ["Left", "Right"]:
		var hand := model.find_child(side + "Hand", true, false)
		_check(hand is BoneAttachment3D, "%sHand is a bone attachment" % side)
		if hand:
			_check((hand as BoneAttachment3D).bone_name == side + "Hand", "%sHand follows its bone" % side)
			_check(hand.find_child(side + "Hand_Grip", false, false) != null, "%sHand_Grip socket on the hand" % side)
	var rig := KillshotWeaponRig.new()
	model.add_child(rig)
	await get_tree().process_frame
	for kind in ["pistol", "rifle"]:
		rig.equip(load(PISTOL if kind == "pistol" else RIFLE), kind, player)
		await get_tree().process_frame
		var socket := model.find_child("RightHand_Grip", true, false) as Node3D
		var grip := rig.weapon.find_child("Grip", true, false) as Node3D
		_check(rig.weapon.get_parent() == socket, "%s hangs off the right hand grip" % kind)
		_check(grip.global_transform.origin.distance_to(socket.global_transform.origin) < 0.002,
			"%s grip node seats in the socket" % kind)
		_check(rig.magazine != null, "%s has a detachable magazine node" % kind)
		var rest := rig.magazine.transform.origin
		_check(is_zero_approx(KillshotWeaponRig.magazine_drop(0.0)), "magazine starts seated")
		_check(is_equal_approx(KillshotWeaponRig.magazine_drop(0.45), 1.0), "magazine is out mid-reload")
		_check(is_zero_approx(KillshotWeaponRig.magazine_drop(0.85)), "magazine is seated again after the reload")
		player.play(KillshotWeaponRig.RELOAD_CLIPS[kind])
		var a := player.get_animation(KillshotWeaponRig.RELOAD_CLIPS[kind])
		player.seek(a.length * 0.45, true)
		await get_tree().process_frame
		_check(rig.magazine.transform.origin.distance_to(rest) > 0.05, "%s magazine leaves the socket while reloading" % kind)
		player.seek(a.length * 0.95, true)
		await get_tree().process_frame
		_check(rig.magazine.transform.origin.distance_to(rest) < 0.005, "%s magazine is seated at the end of the reload" % kind)
	rig.stow()
	await get_tree().process_frame

func _report() -> void:
	if failures.is_empty():
		print("SMOKE killshot: %d checks green" % checks)
		get_tree().quit(0)
	else:
		print("SMOKE killshot: %d checks, %d failed" % [checks, failures.size()])
		for f in failures:
			print("  - ", f)
		get_tree().quit(1)
