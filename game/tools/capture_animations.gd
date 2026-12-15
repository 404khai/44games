## Records the animation set in-engine: locomotion, traversal, combat and reaction reels.
## Needs a real window (not --headless):
##   godot --path game --resolution 1280x720 res://tools/capture_animations.tscn -- out=/tmp/anim [reel=locomotion] [stride=2] [png=0]
## png=0 skips the tool's own PNG writes, for when the Movie Maker is capturing instead:
##   godot --path game --resolution 1280x720 --write-movie out.avi --fixed-fps 30 \
##         res://tools/capture_animations.tscn -- out=/tmp/anim reel=locomotion png=0 hud=0
## hud=0 hides the lab's state list and status line, so a reel reads as animation, not as a bench.
## stride 2 keeps real-time motion and halves the frames: mux it at 15 fps instead of 30
## Writes PNG frames to <out>/<reel>/ then:
##   ffmpeg -framerate 30 -i f%04d.png -c:v libx264 -pix_fmt yuv420p reel.mp4   (15 for stride 2)
extends Node

const LAB := preload("res://scenes/test/anim_lab.tscn")

## reel -> [ [state, frames, camera yaw, camera pitch, label] ]
const REELS := {
	"locomotion": [
		[&"locomotion", 90, 34.0, -14.0, "IDLE blend"],
		[&"locomotion", 78, 46.0, -12.0, "WALK forward"],
		[&"locomotion", 66, 46.0, -12.0, "JOG forward"],
		[&"locomotion", 60, 60.0, -10.0, "RUN forward"],
		[&"locomotion", 54, 66.0, -10.0, "SPRINT forward"],
		[&"locomotion", 96, 90.0, -8.0, "RUN 8-way strafe ring"],
		[&"crouch", 84, 40.0, -16.0, "CROUCH idle + walk"],
	],
	"traversal": [
		[&"jump", 60, 88.0, -10.0, "JUMP takeoff"],
		[&"air", 54, 88.0, -10.0, "AIRBORNE"],
		[&"land_hard", 66, 80.0, -8.0, "LAND hard"],
		[&"vault", 72, 92.0, -6.0, "VAULT 0.9 m"],
		[&"mantle", 120, 92.0, -6.0, "MANTLE 1.6 m"],
		[&"slide", 90, 92.0, -8.0, "SPRINT SLIDE"],
		[&"hang", 60, 84.0, -4.0, "LEDGE HANG"],
		[&"freefall", 90, 70.0, -18.0, "FREEFALL spread -> dive"],
	],
	"combat": [
		[&"draw", 66, 30.0, -12.0, "DRAW"],
		[&"combat_move", 72, 40.0, -12.0, "COMBAT idle + stride"],
		[&"attack_l1", 62, 24.0, -10.0, "LIGHT 1"],
		[&"attack_l2", 62, 24.0, -10.0, "LIGHT 2"],
		[&"attack_l3", 70, 24.0, -10.0, "LIGHT 3"],
		[&"heavy_overhead", 84, 30.0, -10.0, "HEAVY overhead"],
		[&"heavy_thrust", 76, 62.0, -10.0, "HEAVY thrust"],
		[&"block", 60, 26.0, -10.0, "BLOCK"],
		[&"parry", 60, 26.0, -10.0, "PARRY -> RIPOSTE"],
		[&"dodge_roll", 70, 50.0, -10.0, "DODGE ROLL"],
		[&"backstep", 54, 60.0, -10.0, "BACKSTEP"],
		[&"takedown_front", 96, 34.0, -10.0, "TAKEDOWN front"],
		[&"takedown_back", 96, 40.0, -10.0, "TAKEDOWN back"],
	],
	"reactions": [
		[&"hit_front", 54, 30.0, -10.0, "HIT front"],
		[&"hit_back", 54, 30.0, -10.0, "HIT back"],
		[&"stagger", 60, 30.0, -10.0, "STAGGER"],
		[&"knockdown", 80, 40.0, -8.0, "KNOCKDOWN -> GET UP"],
	],
}

var opts := {}
var lab: Node3D
var model: SentinelModel


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Engine.max_fps = 30
	lab = LAB.instantiate()
	add_child(lab)
	await get_tree().process_frame
	if String(opts.get("hud", "1")) == "0":
		var ui := lab.get_node_or_null(^"UI") as CanvasLayer
		if ui:
			ui.visible = false
	model = lab.model
	var only := String(opts.get("reel", ""))
	for reel: String in REELS:
		if only != "" and only != reel:
			continue
		await _record_reel(reel, REELS[reel])
	get_tree().quit()


func _record_reel(reel: String, shots: Array) -> void:
	var dir := "%s/%s" % [opts.get("out", "/tmp/drop-anim"), reel]
	DirAccess.make_dir_recursive_absolute(dir)
	var shot := 0
	var stride: int = maxi(int(opts.get("stride", "1")), 1)
	var save_png := String(opts.get("png", "1")) != "0"
	for entry: Array in shots:
		var state: StringName = entry[0]
		var frames: int = entry[1]
		var yaw: float = entry[2]
		var pitch: float = entry[3]
		var label: String = entry[4]
		print("%s/%d %s -> %s" % [reel, shot, label, state])
		_enter(state, label)
		lab.camera.look_at_target(yaw, pitch)
		lab.camera.auto_orbit_speed = 18.0 if reel == "locomotion" and state == &"locomotion" else 0.0
		for f in frames:
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			if save_png and f % stride == 0:
				_save("%s/s%02d_f%04d.png" % [dir, shot, f / stride])
		shot += 1


func _enter(state: StringName, label: String) -> void:
	if label.to_upper().begins_with("DRAW") or label.to_upper().begins_with("COMBAT") \
			or label.to_upper().begins_with("LIGHT") or label.to_upper().begins_with("HEAVY") \
			or label.to_upper().begins_with("BLOCK") or label.to_upper().begins_with("PARRY") \
			or label.to_upper().begins_with("DODGE") or label.to_upper().begins_with("BACKSTEP") \
			or label.to_upper().begins_with("TAKEDOWN"):
		model.combat = true
		model._sword_in_hand = true
		model.call(&"_apply_sword_visibility")
	model.review(state)
	if state == &"locomotion" or state == &"crouch" or state == &"combat_move":
		var tree := model.get_node(^"AnimationTree") as AnimationTree
		var speed := 0.0
		var dir := Vector2(0.0, 1.0)
		match label.to_upper():
			"IDLE BLEND":
				speed = 0.08
			"WALK FORWARD":
				speed = 0.27
			"JOG FORWARD":
				speed = 0.42
			"RUN FORWARD":
				speed = 0.62
			"SPRINT FORWARD":
				speed = 1.0
			"CROUCH IDLE + WALK":
				speed = 0.2
			"COMBAT IDLE + STRIDE":
				speed = 0.4
		tree.set(&"parameters/locomotion/speed/blend_position", speed)
		tree.set(&"parameters/combat_move/speed/blend_position", speed)
		for layer in ["walk", "jog", "run", "sprint"]:
			var path := StringName("parameters/locomotion/%s/blend_position" % layer)
			if tree.get(path) != null:
				tree.set(path, dir)
		for layer in ["walk", "jog", "run"]:
			var path := StringName("parameters/combat_move/%s/blend_position" % layer)
			if tree.get(path) != null:
				tree.set(path, dir)
	_sweeping = label.to_upper().begins_with("RUN 8-WAY")
	if state == &"crouch":
		var tree := model.get_node(^"AnimationTree") as AnimationTree
		tree.set(&"parameters/crouch/move/blend_position", Vector2(0.0, 1.0) if "WALK" in label.to_upper() else Vector2.ZERO)


func _process(_delta: float) -> void:
	# the eight-way reel sweeps the direction around the compass while running
	if model == null or not _sweeping:
		return
	if model.current_state() == &"locomotion":
		var tree := model.get_node(^"AnimationTree") as AnimationTree
		if tree.get(&"parameters/locomotion/speed/blend_position") != null:
			tree.set(&"parameters/locomotion/speed/blend_position", 0.62)
		var t := Time.get_ticks_msec() / 1000.0
		var dir := Vector2(cos(t * 1.1), sin(t * 1.1)).normalized()
		for layer in ["walk", "jog", "run", "sprint"]:
			tree.set(^"parameters/locomotion/%s/blend_position" % layer, dir)


var _sweeping := false


func _save(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
