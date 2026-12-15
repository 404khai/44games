extends SceneTree
func _init() -> void:
	var ch: Node3D = (load("res://characters/killshot/killshot.tscn") as PackedScene).instantiate()
	root.add_child(ch)
	await process_frame
	var model := ch.get_node("Model")
	(model.get_node("AnimationTree") as AnimationTree).active = false
	var p: AnimationPlayer = model.get_node("AnimationPlayer")
	var skel: Skeleton3D = model.find_child("Skeleton3D", true, false)
	print("bones: ", skel.get_bone_count())
	var names := []
	for i in skel.get_bone_count():
		names.append(skel.get_bone_name(i))
	print(names)
	var a := p.get_animation("KS_Pistol_Aim")
	print("tracks: ", a.get_track_count(), " len: ", a.length)
	for tr in a.get_track_count():
		var path := a.track_get_path(tr)
		if String(path).contains("Arm") or String(path).contains("Hand"):
			print("  track ", tr, " ", path, " keys=", a.track_get_key_count(tr), " type=", a.track_get_type(tr))
	for clip in ["KS_Pistol_Aim", "KS_Loco_Run"]:
		p.play(clip)
		p.seek(0.0, true)
		var q0 := {}
		for b in ["UpperArm_L", "UpperArm_R", "LowerArm_L", "Hand_L"]:
			var i := skel.find_bone(b)
			if i >= 0: q0[b] = skel.get_bone_pose_rotation(i)
		p.seek(p.get_animation(clip).length * 0.5, true)
		for b in q0:
			var i := skel.find_bone(b)
			var q1 := skel.get_bone_pose_rotation(i)
			print(clip, " ", b, " angle delta deg=", rad_to_deg(q0[b].angle_to(q1)))
	quit()
