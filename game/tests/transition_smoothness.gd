## The smoothness gate: every seam in `AnimSeams` is stepped through and its worst frame compared
## with the numbers recorded in `tests/data/transition_baseline.json`.
##
##   godot --headless --path game res://tests/transition_smoothness.tscn
##   godot --headless --path game res://tests/transition_smoothness.tscn -- --record
##
## A seam fails when a joint's travel changes by more than 25 % (plus 20 mm) of what it did when the
## baseline was recorded, and the run *reports* every seam whose jerk is past `TransitionProbe`'s
## limits — the count is printed so a pass cannot be mistaken for "all seams are smooth". That is a *regression* gate rather than a promise that every seam is
## perfect: the published table in docs/animation-seams.md is where the remaining pops are named,
## and `--record` rewrites the baseline only when a graft deliberately changes a seam's timing.
##
## The metric is the second difference of joint travel (see `TransitionProbe`): a fast move is not a
## pop, a discontinuity is.
extends Node

const BASELINE := "res://tests/data/transition_baseline.json"
const TOLERANCE := 0.25
const FLOOR_MM := 20.0
const SCENES := {
	"sentinel": "res://scenes/characters/sentinel.tscn",
	"neuromancer": "res://scenes/characters/neuromancer.tscn",
	"killshot": "res://scenes/characters/killshot.tscn",
	"warden": "res://scenes/enemies/scout.tscn",
}


func _ready() -> void:
	var record := "--record" in OS.get_cmdline_user_args()
	var measured := {}
	var over_limit := {}
	var failures := 0
	var seams := 0
	for runner: String in AnimSeams.runners():
		var probe := TransitionProbe.new()
		probe.name = "Probe_" + runner
		add_child(probe)
		if not await probe.attach(SCENES[runner]):
			printerr("smoothness: could not attach %s" % runner)
			failures += 1
			continue
		for spec: Dictionary in AnimSeams.for_runner(runner):
			# the catalogue's own lead and frames: the gate has to measure the seams the published
			# table measures, or its numbers are a different experiment
			var result: Dictionary = await probe.measure(spec)
			var key := "%s|%s" % [runner, spec["label"]]
			measured[key] = snappedf(float(result["worst_jerk"]) * 1000.0, 0.1)
			seams += 1
			if over_limit.has(key) == false and bool(result["over_limit"]):
				over_limit[key] = String(result["worst_jerk_joint"])
		probe.shut()
	if record:
		_write_baseline(measured)
		print("smoothness: recorded %d seams to %s" % [measured.size(), BASELINE])
		get_tree().quit(0)
		return
	var baseline := _read_baseline()
	for key: String in measured:
		if not baseline.has(key):
			print("  new seam %s: %.0f mm/frame² (no baseline yet)" % [key, measured[key]])
			continue
		var was := float(baseline[key])
		var allowed := was * (1.0 + TOLERANCE) + FLOOR_MM
		if float(measured[key]) > allowed:
			printerr("  FAIL %s: %.0f mm/frame² (baseline %.0f)" % [key, measured[key], was])
			failures += 1
	print("smoothness: %d seams measured, %d pop a joint, %d over baseline" % [
		seams, over_limit.size(), failures])
	get_tree().quit(1 if failures > 0 else 0)


func _read_baseline() -> Dictionary:
	if not FileAccess.file_exists(BASELINE):
		printerr("smoothness: no baseline at %s; run with --record" % BASELINE)
		return {}
	var file := FileAccess.open(BASELINE, FileAccess.READ)
	if file == null:
		return {}
	var data: Variant = JSON.parse_string(file.get_as_text())
	return data if data is Dictionary else {}


func _write_baseline(values: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(BASELINE.get_base_dir())
	var file := FileAccess.open(BASELINE, FileAccess.WRITE)
	if file == null:
		printerr("smoothness: cannot write %s" % BASELINE)
		return
	file.store_string(JSON.stringify(values, "  "))
	file.close()
