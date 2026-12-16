## Measures every seam in the animation graphs and publishes the table.
##
##   godot --headless --path game res://tools/probe_transitions.tscn -- --out=/tmp/seams.md \
##       [--json=/tmp/seams.json] [--runner=sentinel] [--top=10]
##
## Per seam it records the blend the graph applies, the static gap between the two clips' boundary
## poses (hip, feet, hands), and the largest single-frame travel of any joint while the handover
## runs. A pop is a spike in that last series, and the probe names the joint and the frame it happens
## on so a capture can be aimed at it.
##
## The probe steps the graph on the physics clock, so two runs of the same graph produce the same
## table; that is what makes a before/after comparison mean anything.
extends Node

const SCENES := {
	"sentinel": "res://scenes/characters/sentinel.tscn",
	"neuromancer": "res://scenes/characters/neuromancer.tscn",
	"killshot": "res://scenes/characters/killshot.tscn",
	"warden": "res://scenes/enemies/scout.tscn",
}


var _verbose := false


func _ready() -> void:
	var args := _args()
	_verbose = args.has("verbose")
	var only := String(args.get("runner", ""))
	var rows: Array = []
	var runners: Array = [only] if only != "" else AnimSeams.runners()
	for runner: String in runners:
		if not SCENES.has(runner):
			continue
		var probe := TransitionProbe.new()
		probe.name = "Probe_" + runner
		add_child(probe)
		if not await probe.attach(SCENES[runner]):
			continue
		print("== %s (%s)" % [runner, SCENES[runner]])
		for spec: Dictionary in AnimSeams.for_runner(runner):
			# sample the static clip gap *after* stepping the seam: `seam_gap` deactivates and
			# reactivates the tree, and doing that before the measurement perturbs the series it is
			# meant to describe (the gate never does it, so the two disagreed by 1.6-5x)
			var copy := spec.duplicate()
			var result: Dictionary = await probe.measure(copy)
			var seam: Dictionary = spec.get("seam", {})
			if not seam.is_empty():
				result["seam_gap"] = probe.seam_gap(seam["from_clip"], seam["to_clip"],
						float(seam.get("from_at", 0.0)), float(seam.get("to_at", 0.0)))
			else:
				result["seam_gap"] = {}
			rows.append(result)
			if _verbose:
				var series: Array = result["deltas"][result["worst_joint"]]
				var line := "      series(mm): "
				for v: float in series:
					line += "%.0f " % (v * 1000.0)
				print(line)
			print("  %-34s worst %-9s %6.1f mm/frame @f%-3d  seam x%4.1f  %s" % [
				spec["label"], String(result["worst_joint"]), float(result["worst_delta"]) * 1000.0,
				int(result["worst_frame"]), float(result["worst_ratio"]),
				"POP" if result["over_limit"] else "ok"])
		probe.shut()
	var md := _markdown(rows, int(args.get("top", 10)))
	print("\n" + md)
	if args.has("out"):
		var f := FileAccess.open(String(args["out"]), FileAccess.WRITE)
		if f:
			f.store_string(md)
			f.close()
			print("wrote %s" % args["out"])
	if args.has("json"):
		var j := FileAccess.open(String(args["json"]), FileAccess.WRITE)
		if j:
			j.store_string(JSON.stringify(_json_rows(rows), "  "))
			j.close()
			print("wrote %s" % args["json"])
	get_tree().quit(0)


func _args() -> Dictionary:
	var out := {}
	for arg in OS.get_cmdline_user_args():
		var text := String(arg)
		var bare := text.trim_prefix("--")
		if "=" in bare:
			out[bare.substr(0, bare.find("="))] = bare.substr(bare.find("=") + 1)
		else:
			out[bare] = "true"
	return out


func _json_rows(rows: Array) -> Array:
	var out: Array = []
	for r: Dictionary in rows:
		var deltas := {}
		for joint: StringName in r["deltas"]:
			deltas[String(joint)] = Array(r["deltas"][joint])
		out.append({
			"runner": r["runner"], "label": r["label"], "kind": r["kind"],
			"from_state": r["from"], "to_state": r["to"],
			"frames": r["frames"], "worst_joint": String(r["worst_joint"]),
			"worst_delta_mm": snappedf(float(r["worst_delta"]) * 1000.0, 0.1),
			"worst_frame": r["worst_frame"], "seam_ratio": snappedf(float(r["worst_ratio"]), 0.01),
			"worst_jerk_mm": snappedf(float(r["worst_jerk"]) * 1000.0, 0.1),
			"jerk_joint": String(r["worst_jerk_joint"]), "jerk_frame": r["worst_jerk_frame"],
			"over_limit": r["over_limit"],
			"seam_gap_mm": _gap_mm(r["seam_gap"]),
			"deltas_mm": _mm_series(deltas),
		})
	return out


func _gap_mm(gap: Dictionary) -> Dictionary:
	var out := {}
	for joint: StringName in gap:
		out[String(joint)] = snappedf(float(gap[joint]) * 1000.0, 0.1)
	return out


func _mm_series(deltas: Dictionary) -> Dictionary:
	var out := {}
	for joint: String in deltas:
		var series: Array = []
		for v: float in deltas[joint]:
			series.append(snappedf(v * 1000.0, 0.1))
		out[joint] = series
	return out


func _markdown(rows: Array, top: int) -> String:
	var lines: Array[String] = []
	lines.append("| # | runner | transition | graph blend | worst joint | worst Δ | frame | jerk | seam / own | hip gap | foot gap | hand gap | verdict |")
	lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	var ranked := rows.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["worst_jerk"]) > float(b["worst_jerk"]))
	for i in ranked.size():
		var r: Dictionary = ranked[i]
		var graph := "ramp"
		if r["from"] != "" and r["to"] != "":
			graph = "%d ms" % int(round(AnimTransitionPlan.fade(StringName(r["from"]),
					StringName(r["to"])) * 1000.0))
		var gap: Dictionary = r["seam_gap"]
		var total := 0.0
		for joint: StringName in gap:
			total += float(gap[joint])
		if gap.is_empty() or total < 0.0005:
			gap = r["settle_gap"]
		lines.append("| %d | %s | %s | %s | %s | %.1f mm | %d | %.0f | x%.1f | %.0f | %.0f | %.0f | %s |" % [
			i + 1, r["runner"], r["label"], graph,
			String(r["worst_joint"]), float(r["worst_delta"]) * 1000.0, int(r["worst_frame"]),
			float(r["worst_jerk"]) * 1000.0, float(r["worst_ratio"]),
			float(gap.get(&"Hips", 0.0)) * 1000.0,
			maxf(float(gap.get(&"LeftFoot", 0.0)), float(gap.get(&"RightFoot", 0.0))) * 1000.0,
			maxf(float(gap.get(&"LeftHand", 0.0)), float(gap.get(&"RightHand", 0.0))) * 1000.0,
			"**POP**" if r["over_limit"] else "ok",
		])
	var pops := ranked.filter(func(r: Dictionary) -> bool: return r["over_limit"])
	lines.append("")
	lines.append("%d of %d seams pop a joint (jerk over hip %.0f, head %.0f, foot %.0f, hand %.0f mm/frame²)." % [
		pops.size(), rows.size(), TransitionProbe.JERK_LIMIT[&"hip"],
		TransitionProbe.JERK_LIMIT[&"head"], TransitionProbe.JERK_LIMIT[&"foot"],
		TransitionProbe.JERK_LIMIT[&"hand"]])
	return "\n".join(lines)
