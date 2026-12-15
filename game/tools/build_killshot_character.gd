## Builds Killshot's character scene and animation tree.
##  - characters/killshot/killshot_animation.tres : the AnimationNodeBlendTree graph
##  - characters/killshot/killshot.tscn           : GLB instance + AnimationTree + weapon sockets
## Run: godot --headless --path game --script res://tools/build_killshot_character.gd
extends SceneTree

const GLB := "res://assets/characters/killshot/killshot.glb"
const TREE_OUT := "res://characters/killshot/killshot_animation.tres"
const SCENE_OUT := "res://characters/killshot/killshot.tscn"
const TREE_SCRIPT := "res://scripts/player/killshot_animation_tree.gd"

func _init() -> void:
	var packed: PackedScene = load(GLB)
	if packed == null:
		printerr("missing GLB"); quit(1); return
	var inst := packed.instantiate()
	var player := _find_player(inst)
	if player == null:
		printerr("GLB has no AnimationPlayer"); quit(1); return
	var anims := player.get_animation_list()
	print("animation clips: ", anims.size())
	_loop_clips(player, anims)
	var tree := _build_tree()
	tree.resource_name = "killshot_animation"
	var err := ResourceSaver.save(tree, TREE_OUT, ResourceSaver.FLAG_CHANGE_PATH)
	print("tree saved: ", err)
	var uid := ResourceUID.id_to_text(ResourceLoader.get_resource_uid(TREE_OUT))
	var text := """[gd_scene load_steps=4 format=3]

[ext_resource type="PackedScene" path="%s" id="1_glb"]
[ext_resource type="Script" path="%s" id="2_tree"]
[ext_resource type="AnimationNodeBlendTree" uid="%s" path="%s" id="3_graph"]

[node name="Killshot" type="Node3D"]

[node name="Model" parent="." instance=ExtResource("1_glb")]

[node name="AnimationTree" type="AnimationTree" parent="Model"]
script = ExtResource("2_tree")
anim_player = NodePath("../AnimationPlayer")
tree_root = ExtResource("3_graph")
active = true
""" % [GLB, TREE_SCRIPT, uid, TREE_OUT]
	var f := FileAccess.open(SCENE_OUT, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("scene written: ", SCENE_OUT)
	quit()

func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer: return n
	for c in n.get_children():
		var p := _find_player(c)
		if p: return p
	return null

func _loop_clips(player: AnimationPlayer, anims: PackedStringArray) -> void:
	var loops := ["KS_Loco_Idle", "KS_Loco_Idle_Pistol", "KS_Loco_Idle_Aim_Rifle", "KS_Loco_Idle_Aim_Pistol",
		"KS_Loco_Walk", "KS_Loco_Jog", "KS_Loco_Run", "KS_Loco_Sprint", "KS_Loco_Walk_Pistol",
		"KS_Loco_Jog_Pistol", "KS_Loco_Run_Pistol", "KS_Loco_Sprint_Pistol", "KS_Loco_Crouch_Idle",
		"KS_Loco_Crouch_Walk", "KS_Pistol_Aim", "KS_Rifle_Aim", "KS_Pistol_Idle_Low", "KS_Pistol_Idle_High",
		"KS_Rifle_Idle_Low", "KS_Rifle_Idle_High", "KS_Trav_Airborne", "KS_Trav_Ledge_Hang",
		"KS_Trav_Freefall_Spread"]
	for name in anims:
		if loops.has(name):
			player.get_animation(name).loop_mode = Animation.LOOP_LINEAR

func _clip(clip: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = clip
	return n

func _blend1d(entries: Array) -> AnimationNodeBlendSpace1D:
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0
	bs.max_space = 1.0
	for e in entries:
		bs.add_blend_point(_clip(e[0]), e[1])
	return bs

func _build_tree() -> AnimationNodeBlendTree:
	# One nested BlendTree ("blend") so every mix weight has a stable parameter path:
	# parameters/blend/<mix>/blend_amount. "weapon" picks rifle (0) or pistol (1) clips.
	var root_bt := AnimationNodeBlendTree.new()
	var bt := AnimationNodeBlendTree.new()
	var bs_rifle := _blend1d([["KS_Loco_Idle", 0.0], ["KS_Loco_Walk", 0.3], ["KS_Loco_Jog", 0.55],
		["KS_Loco_Run", 0.8], ["KS_Loco_Sprint", 1.0]])
	var bs_pistol := _blend1d([["KS_Loco_Idle_Pistol", 0.0], ["KS_Loco_Walk_Pistol", 0.3],
		["KS_Loco_Jog_Pistol", 0.55], ["KS_Loco_Run_Pistol", 0.8], ["KS_Loco_Sprint_Pistol", 1.0]])
	var bs_crouch := _blend1d([["KS_Loco_Crouch_Idle", 0.0], ["KS_Loco_Crouch_Walk", 1.0]])
	var bs_aim_r := _blend1d([["KS_Loco_Idle_Aim_Rifle", 0.0], ["KS_Rifle_Aim", 0.35]])
	var bs_aim_p := _blend1d([["KS_Loco_Idle_Aim_Pistol", 0.0], ["KS_Pistol_Aim", 0.35]])
	bt.add_node("loco_rifle", bs_rifle, Vector2(-600, -200))
	bt.add_node("loco_pistol", bs_pistol, Vector2(-600, 0))
	bt.add_node("crouch_loco", bs_crouch, Vector2(-600, 200))
	bt.add_node("aim_rifle", bs_aim_r, Vector2(-600, 400))
	bt.add_node("aim_pistol", bs_aim_p, Vector2(-600, 600))
	bt.add_node("airborne", _clip("KS_Trav_Airborne"), Vector2(-600, 800))
	bt.add_node("vault_clip", _clip("KS_Trav_Vault"), Vector2(-600, 1000))
	var weapon := AnimationNodeBlend2.new()
	bt.add_node("weapon", weapon, Vector2(-300, -100))
	bt.connect_node("weapon", 0, "loco_rifle"); bt.connect_node("weapon", 1, "loco_pistol")
	var weapon_aim := AnimationNodeBlend2.new()
	bt.add_node("weapon_aim", weapon_aim, Vector2(-300, 500))
	bt.connect_node("weapon_aim", 0, "aim_rifle"); bt.connect_node("weapon_aim", 1, "aim_pistol")
	var stance := AnimationNodeBlend2.new()
	bt.add_node("stance", stance, Vector2(0, 100))
	bt.connect_node("stance", 0, "weapon"); bt.connect_node("stance", 1, "weapon_aim")
	var crouch := AnimationNodeBlend2.new()
	bt.add_node("crouch", crouch, Vector2(220, 100))
	bt.connect_node("crouch", 0, "stance"); bt.connect_node("crouch", 1, "crouch_loco")
	var air := AnimationNodeBlend2.new()
	bt.add_node("air", air, Vector2(420, 100))
	bt.connect_node("air", 0, "crouch"); bt.connect_node("air", 1, "airborne")
	var vault := AnimationNodeBlend2.new()
	bt.add_node("vault", vault, Vector2(620, 100))
	bt.connect_node("vault", 0, "air"); bt.connect_node("vault", 1, "vault_clip")
	bt.connect_node("output", 0, "vault")
	root_bt.add_node("blend", bt, Vector2(0, 0))
	root_bt.connect_node("output", 0, "blend")
	return root_bt
