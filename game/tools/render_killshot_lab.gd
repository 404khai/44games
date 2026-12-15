## Records every Killshot animation state from a lab scene into renders/CAPY-4/lab/.
## Body-camera pass for every clip; a hand close-up pass for the weapon-handling clips,
## so finger grips and the magazine following the reload are provable.
## Run: godot --path game --script res://tools/render_killshot_lab.gd --resolution 960x600
extends SceneTree

const CHAR := "res://characters/killshot/killshot.tscn"
const PISTOL := "res://assets/weapons/pistol/pistol.glb"
const RIFLE := "res://assets/weapons/rifle/rifle.glb"
const OUT := "/Users/admin/.capy/artifacts/captain-andre/renders/CAPY-4/lab"
const FRAMES := 18
const SIZE := Vector2i(960, 600)

var ch: Node3D
var model: Node3D
var player: AnimationPlayer
var tree: AnimationTree
var cam: Camera3D
var lab: Label
var pistol: Node3D
var rifle: Node3D
var mag: Node3D
var mag_rest := Transform3D.IDENTITY
var mag_out := Vector3.DOWN
var reload_clip := ""
var weapon_kind := ""

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_size(SIZE)
	root.size = SIZE
	_world()
	ch = (load(CHAR) as PackedScene).instantiate()
	root.add_child(ch)
	model = ch.get_node("Model")
	player = model.get_node("AnimationPlayer")
	tree = model.get_node("AnimationTree")
	tree.active = false
	await process_frame
	var only := OS.get_cmdline_user_args()
	var states := _states()
	if only.size() > 0:
		states = states.filter(func(st): return only.has(st.group))
	print("states: ", states.size())
	for st in states:
		await _record(st)
	var done := FileAccess.open(OUT + "/.done", FileAccess.WRITE)
	done.store_string("ok")
	done.close()
	print("DONE")
	quit()

func _world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.10, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.60, 0.70)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	for l in [[Vector3(2.2, 3.2, 2.6), 2.2, Color(1, 0.97, 0.92)], [Vector3(-2.6, 2.0, -1.6), 1.3, Color(0.62, 0.72, 1.0)]]:
		var dl := DirectionalLight3D.new()
		dl.transform = Transform3D(Basis.looking_at(-l[0].normalized(), Vector3.UP), Vector3.ZERO)
		dl.light_energy = l[1]
		dl.light_color = l[2]
		dl.shadow_enabled = true
		root.add_child(dl)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	ground.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.16, 0.18)
	ground.material_override = mat
	root.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 38.0
	root.add_child(cam)
	cam.current = true
	var cl := CanvasLayer.new()
	root.add_child(cl)
	lab = Label.new()
	lab.position = Vector2(20, 14)
	lab.add_theme_font_size_override("font_size", 22)
	lab.add_theme_color_override("font_outline_color", Color.BLACK)
	lab.add_theme_constant_override("outline_size", 6)
	cl.add_child(lab)

func _equip(kind: String) -> void:
	for n in [pistol, rifle]:
		if n: n.queue_free()
		await process_frame
	pistol = null
	rifle = null
	mag = null
	weapon_kind = kind
	if kind == "":
		return
	var path := PISTOL if kind.begins_with("pistol") else RIFLE
	var src := (load(path) as PackedScene).instantiate()
	var socket := model.get_node("Killshot_Rig/Skeleton3D/RightHand/RightHand_Grip")
	var grip := src.find_child("Grip", true, false) as Node3D
	socket.add_child(src)
	src.transform = grip.transform.affine_inverse()
	if kind.begins_with("pistol"):
		pistol = src
		mag = src.find_child("Pistol_Magazine", true, false)
		reload_clip = "KS_Pistol_Reload"
	else:
		rifle = src
		mag = src.find_child("Rifle_Magazine", true, false)
		reload_clip = "KS_Rifle_Reload"
	if mag:
		mag_rest = mag.transform
		var well := src.find_child("Magazine_Socket", true, false) as Node3D
		if well:
			var out := mag_rest.origin - well.transform.origin
			if out.length() > 0.001:
				mag_out = out.normalized()
	await process_frame

## Magazine follows the reload: it leaves the magazine socket while the support hand
## pulls it down and comes back in as the hand seats it. Phase is the reload clip's own
## normalised time, so this tracks whatever length the clip gets.
func _mag_follow(clip: String, t: float) -> void:
	if mag == null:
		return
	var len := player.get_animation(clip).length
	var p := t / maxf(len, 0.001)
	var out := 0.0
	if clip == reload_clip:
		out = _window(p, 0.08, 0.30, 0.62, 0.80)
	var drop := mag_out * 0.19 * out
	mag.transform = Transform3D(mag_rest.basis.rotated(Vector3.RIGHT, 0.35 * out), mag_rest.origin + drop)

func _window(p: float, a: float, b: float, c: float, d: float) -> float:
	if p <= a or p >= d: return 0.0
	if p < b: return smoothstep(a, b, p)
	if p <= c: return 1.0
	return 1.0 - smoothstep(c, d, p)

func _states() -> Array:
	var out := []
	var clips := player.get_animation_list()
	for c in clips:
		var kind := ""
		if "Pistol" in c or "Swap_Rifle_to_Pistol" in c: kind = "pistol"
		if "Rifle" in c or "Swap_Pistol_to_Rifle" in c: kind = "rifle"
		if c.begins_with("KS_Swap_Pistol_to_Rifle"): kind = "swap_p2r"
		var group := "locomotion"
		if c.contains("Trav_"): group = "traversal"
		elif c.contains("Pistol_") or c.contains("Rifle_") or c.contains("Swap_"): group = "weapons"
		elif c.contains("React_"): group = "reactions"
		elif c.contains("Takedown_") or c.contains("Execution"): group = "takedowns"
		out.append({"clip": c, "group": group, "weapon": kind, "close": group == "weapons"})
	return out

func _record(st: Dictionary) -> void:
	var dir := "%s/%s" % [OUT, st.group]
	DirAccess.make_dir_recursive_absolute(dir)
	await _equip(st.weapon)
	player.play(st.clip)
	player.pause()
	var len := player.get_animation(st.clip).length
	var steps := FRAMES
	for i in steps:
		var t: float = len * float(i) / float(steps - 1)
		player.seek(t, true)
		_mag_follow(st.clip, t)
		await process_frame
		await process_frame
		_frame_cam(st, t)
		lab.text = "%s   t=%.2f/%.2fs" % [st.clip, t, len]
		var path := "%s/%s_%02d.png" % [dir, st.clip, i]
		if FileAccess.file_exists(path):
			continue
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(path)
	print("recorded ", st.clip)

func _frame_cam(st: Dictionary, t: float) -> void:
	if st.close:
		var l := (model.get_node("Killshot_Rig/Skeleton3D/LeftHand") as Node3D).global_position
		var r := (model.get_node("Killshot_Rig/Skeleton3D/RightHand") as Node3D).global_position
		var mid := (l + r) * 0.5 + Vector3(0.0, 0.06, 0.0)
		var side := Vector3(0.78, 0.36, 0.70).normalized() * 1.7
		cam.fov = 44.0
		cam.look_at_from_position(mid + side, mid, Vector3.UP)
	else:
		cam.fov = 38.0
		cam.look_at_from_position(Vector3(2.05, 1.5, 2.45), Vector3(0.0, 1.0, 0.0), Vector3.UP)
