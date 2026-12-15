## Compares two frame sets shot from the same deterministic camera path and reports per-frame noise:
##   Godot --headless --script game/tools/diff_frames.gd -- --a=/tmp/a --b=/tmp/b --out=/tmp/heat
## Any difference between frame k of set A and frame k of set B is renderer noise, because the
## camera pose is a function of the frame index only.
extends SceneTree

var _a := ""
var _b := ""
var _out := ""


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--a="):
			_a = arg.trim_prefix("--a=")
		elif arg.begins_with("--b="):
			_b = arg.trim_prefix("--b=")
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	var files := DirAccess.get_files_at(_a)
	files.sort()
	# Within one directory the "_0" and "_1" stills of a pose are the pair; across two directories
	# the same file name is the pair.
	var within := _b == ""
	var total := 0
	var moving := 0
	var mag := 0.0
	var worst := 0.0
	var worst_at := ""
	for name in files:
		if not name.ends_with(".png"):
			continue
		var other := name
		if within:
			if not name.ends_with("_0.png"):
				continue
			other = name.replace("_0.png", "_1.png")
		var ia := Image.load_from_file(_a.path_join(name))
		var ib := Image.load_from_file((_a if within else _b).path_join(other))
		if ia == null or ib == null:
			continue
		if ia.get_size() != ib.get_size():
			print("[diff] %s size mismatch" % name)
			continue
		var w := ia.get_width()
		var h := ia.get_height()
		var frame_moving := 0
		var frame_mag := 0.0
		for y in h:
			for x in w:
				var ca := ia.get_pixel(x, y)
				var cb := ib.get_pixel(x, y)
				var d := absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
				frame_mag += d
				total += 1
				if d > 0.02:
					frame_moving += 1
					moving += 1
		mag += frame_mag
		var fm := frame_mag / float(w * h)
		if fm > worst:
			worst = fm
			worst_at = name
		print("[diff] %s  %.3f%% differ  mean|d| %.5f" % [name, 100.0 * float(frame_moving) / float(w * h), fm])
	print("[diff] total %.3f%% differ  mean|d| %.5f  worst frame %s %.5f" % [
		100.0 * float(moving) / maxf(float(total), 1.0), mag / maxf(float(total), 1.0), worst_at, worst])
	quit(0)
