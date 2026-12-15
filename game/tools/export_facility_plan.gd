## Exports the works' plan for anything outside the game: the HUD map reads `FacilityPlan` in
## process, and this tool writes the same plan as JSON so a viewer, a wiki, a level-checking script
## or another engine can read the level without opening the scene.
##
## Run: tools/run_tool.sh export_facility_plan      (writes resources/mission/facility_plan.json)
##
## The output is the level thread's own plan format — decks, cell rects, sector codes, connectors and
## gates — documented in docs/facility-map.md. The rects are quoted from the layouts, so the file
## cannot disagree with the geometry.
extends RefCounted

const OUT := "res://resources/mission/facility_plan.json"


func run() -> int:
	var plan := FacilityPlan.to_dict()
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	if file == null:
		push_error("export_facility_plan: cannot write %s" % OUT)
		return 1
	file.store_string(JSON.stringify(plan, "\t"))
	file.close()
	var areas := 0
	for deck in plan.decks:
		areas += (deck.areas as Array).size()
	print("wrote %s: %d decks, %d areas, %d links, %d gates" % [OUT, plan.decks.size(), areas,
			plan.links.size(), plan.gates.size()])
	return 0
