extends SceneTree
func _init() -> void:
	DisplayServer.window_set_size(Vector2i(1200, 800))
	root.size = Vector2i(1200, 800)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.10, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.75)
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var dl := DirectionalLight3D.new()
	dl.transform = Transform3D(Basis.looking_at(Vector3(-1, -1.4, -1).normalized(), Vector3.UP), Vector3.ZERO)
	dl.light_energy = 2.2; dl.shadow_enabled = true; root.add_child(dl)
	var cl := CanvasLayer.new(); root.add_child(cl)
	var lab := Label.new(); lab.position = Vector2(16, 12)
	lab.add_theme_font_size_override("font_size", 22); cl.add_child(lab)
	var ch: Node3D = (load("res://characters/killshot/killshot.tscn") as PackedScene).instantiate()
	root.add_child(ch)
	var model := ch.get_node("Model")
	(model.get_node("AnimationTree") as AnimationTree).active = false
	var p: AnimationPlayer = model.get_node("AnimationPlayer")
	var cam := Camera3D.new(); cam.fov = 40; root.add_child(cam); cam.current = true
	var socket := model.get_node("Killshot_Rig/Skeleton3D/RightHand/RightHand_Grip")
	for kind in ["res://assets/weapons/pistol/pistol.glb", "res://assets/weapons/rifle/rifle.glb"]:
		var w: Node3D = (load(kind) as PackedScene).instantiate()
		socket.add_child(w)
		w.transform = (w.find_child("Grip", true, false) as Node3D).transform.affine_inverse()
		if kind.contains("pistol"):
			await shot(p, "KS_Pistol_Aim", 0.6, "pistol_aim", cam, 1.55, Vector3(0.9, 1.35, 1.25))
			await shot(p, "KS_Pistol_Reload", 0.5, "pistol_reload", cam, 1.25, Vector3(0.7, 1.3, 1.0))
		else:
			await shot(p, "KS_Rifle_Aim", 0.6, "rifle_aim", cam, 1.55, Vector3(0.9, 1.35, 1.25))
			await shot(p, "KS_Loco_Run", 0.4, "loco_run_rifle", cam, 2.9, Vector3(0.4, 1.15, 1.0))
		w.queue_free()
		await process_frame
	quit()

func shot(p: AnimationPlayer, clip: String, frac: float, tag: String, cam: Camera3D, dist: float, target: Vector3) -> void:
	p.play(clip)
	p.seek(p.get_animation(clip).length * frac, true)
	cam.look_at_from_position(target + Vector3(0.55, 0.25, 0.9).normalized() * dist, target, Vector3.UP)
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/Users/admin/.capy/work/ks/diag_%s.png" % tag)
	print("shot ", tag)
