## Measures captured frames: the luminance table behind the lighting proof (style guide §3.5).
##
##   godot --headless --path game res://tools/measure_frames.tscn -- \
##       dir=<frames-dir> tag=before [merge=<stats.json>] [out=<file>]
##
## Reads every `<tag>_*.png` in the directory and prints, per frame: mean luminance, median,
## p1/p95/p99/peak, the fraction of pixels **clipped to white** (all three channels at or above 0.98),
## the fraction below the black floor (0.020) and the mean luminance of the darkest 2%.
##
## Luminance is Rec.709 luma on the display-encoded (sRGB) frame, which is what a reviewer sees.
## `clipped` deliberately means *white*: a saturated signal colour (acid #C8FF1E) has a channel at
## maximum by definition and is not a blown frame, while a practical that has burned to white has all
## three channels at maximum.
##
## Draw calls and light counts come from the capture's own stats file (`merge=`), because a PNG on its
## own cannot say how the frame was drawn.
extends Node

const BLACK_FLOOR := 0.020
const WHITE := 0.98

var opts := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var dir_path := String(opts.get("dir", "user://frames"))
	var tag := String(opts.get("tag", "frame"))
	var merged := {}
	if opts.has("merge"):
		var previous = JSON.parse_string(FileAccess.get_file_as_string(String(opts["merge"])))
		if previous is Array:
			for row in previous:
				merged[row["name"]] = row
	var rows: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_error("measure_frames: no directory " + dir_path)
		get_tree().quit(2)
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	var names: Array = []
	while name != "":
		if not dir.current_is_dir() and name.begins_with(tag + "_") and name.ends_with(".png"):
			names.append(name)
		name = dir.get_next()
	dir.list_dir_end()
	names.sort()
	for file_name in names:
		var path := dir_path.path_join(file_name)
		var image := Image.load_from_file(path)
		if image == null:
			push_warning("could not read " + path)
			continue
		var row := measure(image)
		var frame := String(file_name).trim_prefix(tag + "_").get_basename()
		row["name"] = frame
		row["file"] = file_name
		if merged.has(frame):
			row["draws"] = merged[frame].get("draws", 0)
			row["lights"] = merged[frame].get("lights", 0)
			row["preset"] = merged[frame].get("preset", -1)
		rows.append(row)
		print("%-30s mean %.4f  p50 %.4f  p99 %.4f  peak %.4f  white %.4f  floor %.4f  shadow %.4f"
				% [frame, row["mean"], row["p50"], row["p99"], row["peak"], row["clipped"],
				row["below_floor"], row["shadow_floor"]])
	var out := String(opts.get("out", dir_path.path_join("%s_stats.json" % tag)))
	var file := FileAccess.open(out, FileAccess.WRITE)
	file.store_string(JSON.stringify(rows, "  "))
	file.close()
	print("measured %d frames -> %s" % [rows.size(), out])
	get_tree().quit(0)


static func measure(image: Image) -> Dictionary:
	var data := image.get_data()
	var bpp := data.size() / maxi(image.get_width() * image.get_height(), 1)
	var total := 0
	var sum := 0.0
	var white := 0
	var below := 0
	var hist := PackedInt32Array()
	hist.resize(256)
	hist.fill(0)
	for i in range(0, data.size(), bpp):
		var r := data[i]
		var g := data[i + 1]
		var b := data[i + 2]
		var luma := int(round(0.2126 * float(r) + 0.7152 * float(g) + 0.0722 * float(b)))
		luma = clampi(luma, 0, 255)
		hist[luma] += 1
		sum += float(luma) / 255.0
		total += 1
		if mini(r, mini(g, b)) >= int(WHITE * 255.0):
			white += 1
		if float(luma) / 255.0 < BLACK_FLOOR:
			below += 1
	var result := {
		"width": image.get_width(), "height": image.get_height(),
		"mean": sum / float(maxi(total, 1)),
		"clipped": float(white) / float(maxi(total, 1)),
		"below_floor": float(below) / float(maxi(total, 1)),
	}
	for pair in [["p1", 0.01], ["p50", 0.5], ["p95", 0.95], ["p99", 0.99], ["peak", 0.9995]]:
		result[pair[0]] = _percentile(hist, total, float(pair[1]))
	result["shadow_floor"] = _shadow_mean(hist, total)
	return result


static func _percentile(hist: PackedInt32Array, total: int, q: float) -> float:
	var want := int(float(total) * q)
	var seen := 0
	for bin in 256:
		seen += hist[bin]
		if seen >= want:
			return float(bin) / 255.0
	return 1.0


## Mean luminance of the darkest 2% of the frame: the shadow the grade actually delivers, which is what
## "lifted blacks" looks like as a number.
static func _shadow_mean(hist: PackedInt32Array, total: int) -> float:
	var want := maxi(int(float(total) * 0.02), 1)
	var seen := 0
	var sum := 0.0
	for bin in 256:
		var take := mini(hist[bin], want - seen)
		sum += float(take) * float(bin) / 255.0
		seen += take
		if seen >= want:
			break
	return sum / float(want)
