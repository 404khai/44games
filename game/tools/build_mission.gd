## Authors the mission resources: the DROP 01 objective graph and the bomb carry profile.
## Run: tools/run_tool.sh build_mission
extends RefCounted

const MISSION_PATH := "res://resources/mission/mission_drop_01.tres"
const CARRY_PATH := "res://resources/mission/carry_bomb.tres"


func run() -> int:
	var mission := MissionDefinition.new()
	mission.id = &"drop_01"
	mission.codename = "DROP 01"
	mission.title = "SALT VAULT"
	mission.briefing = "the hatch opens over the north apron. salt vault sits under the marsh, "
	mission.briefing += "three decks down. the charge is in the boiler deck and the sky is closing."
	mission.final_objective = &"extraction"
	mission.clearance_labels = {1: "T1 // APRON", 2: "T2 // SEC-02", 3: "T3 // BOILER DECK"}

	mission.objectives = _objectives()
	var problems := mission.validate()
	if not problems.is_empty():
		for problem in problems:
			printerr("mission: " + problem)
		return 1
	if ResourceSaver.save(mission, MISSION_PATH) != OK:
		printerr("mission: cannot write " + MISSION_PATH)
		return 1
	if ResourceSaver.save(_carry_profile(), CARRY_PATH) != OK:
		printerr("mission: cannot write " + CARRY_PATH)
		return 1
	print("mission written: %d objectives -> %s" % [mission.objectives.size(), MISSION_PATH])
	return 0


func _objectives() -> Array[ObjectiveDefinition]:
	var out: Array[ObjectiveDefinition] = []
	out.append(_objective(&"reach_facility", "REACH THE FACILITY", "the apron gate reads every frame that crosses it.",
			ObjectiveDefinition.Kind.REACH, [], [], 1, false, 0, &"facility_airlock", "", ""))
	out.append(_objective(&"takedown_officer", "TAKE DOWN WD-00", "the duty officer walks the atrium with the sector two key on his belt.",
			ObjectiveDefinition.Kind.TAKEDOWN, [&"reach_facility"], [], 1, false, 1, &"officer", "", ""))
	var chip := _objective(&"retrieve_chip", "RECOVER THE ID CHIP", "pry the chip off the officer's rig. it is the only key to sector two.",
			ObjectiveDefinition.Kind.RETRIEVE, [&"takedown_officer"], [], 1, false, 2, &"chip",
			"THE BODY STILL HAS THE CHIP. GO BACK FOR IT.", "CHIP LEFT BEHIND - RETURN TO WD-00")
	chip.volatile = true
	out.append(chip)
	var clearance := _objective(&"sector_clearance", "CLEAR SECTOR TWO", "hold the chip to the door reader. the reader drops the lock.",
			ObjectiveDefinition.Kind.CLEARANCE, [&"retrieve_chip"], [&"chip"], 1, false, 2, &"sector_door",
			"THE READER WANTS A T2 CHIP. WD-00 WAS CARRYING IT.", "CLEARANCE NOT PRESENTED - CHIP LEFT BEHIND")
	clearance.volatile = true
	out.append(clearance)
	out.append(_objective(&"descend_levels", "DESCEND THREE DECKS", "stair wells three, two, one. the charge sits under the boiler deck.",
			ObjectiveDefinition.Kind.DESCEND, [&"sector_clearance"], [], 3, false, 3, &"deck_three", "", ""))
	out.append(_objective(&"bomb_chamber", "LOCATE THE CHARGE", "a caged breacher in the boiler deck cradle. leave the cage closed.",
			ObjectiveDefinition.Kind.REACH, [&"descend_levels"], [], 1, false, 0, &"bomb_chamber", "", ""))
	out.append(_objective(&"retrieve_bomb", "LIFT THE CHARGE", "both hands, off the cradle. the harness will take the weight.",
			ObjectiveDefinition.Kind.RETRIEVE, [&"bomb_chamber"], [], 1, false, 0, &"bomb", "", ""))
	var extraction := _objective(&"extraction", "CARRY IT TO EXTRACTION", "the pad on the apron takes the charge and calls the manta in.",
			ObjectiveDefinition.Kind.EXTRACT, [&"retrieve_bomb"], [&"bomb"], 1, false, 0, &"extraction", "", "")
	out.append(extraction)
	out.append(_objective(&"data_shards", "COLLECT DATA SHARDS", "four logs are scattered through the vault. they persist between drops.",
			ObjectiveDefinition.Kind.COLLECT, [], [], 4, true, 0, &"", "", ""))
	out.append(_objective(&"duty_log", "SLICE THE DUTY LOG", "the atrium terminal still has WD-00's shift record on it.",
			ObjectiveDefinition.Kind.SIDE, [&"takedown_officer"], [], 1, true, 0, &"duty_terminal", "", ""))
	return out


func _objective(id: StringName, title: String, detail: String, kind: int, deps: Array,
		items: Array, count: int, optional: bool, clearance: int, marker: StringName,
		retry: String, fail: String) -> ObjectiveDefinition:
	var one := ObjectiveDefinition.new()
	one.id = id
	one.title = title
	one.detail = detail
	one.kind = kind as ObjectiveDefinition.Kind
	one.depends_on = _names(deps)
	one.required_items = _names(items)
	one.required_count = count
	one.optional = optional
	one.clearance_level = clearance
	one.marker = marker
	one.retry_hint = retry
	one.fail_message = fail
	return one


func _names(source: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for item in source:
		out.append(StringName(item))
	return out


func _carry_profile() -> CarryProfile:
	var profile := CarryProfile.new()
	profile.item_id = &"bomb"
	profile.display_name = "BREACH CHARGE"
	profile.struggle_drop_chance = 1.0
	return profile
