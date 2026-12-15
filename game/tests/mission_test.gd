## Headless mission suite: the objective graph on its own, then the whole chain in the test bed -
## gate, clearance gate, takedown, chip, descent, charge carry, med kit, checkpoint round trip and
## the extraction hold. Fails (exit 1) on any error, warning or failed check.
## Run: godot --headless --path game res://tests/mission_test.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const MISSION := "res://resources/mission/mission_drop_01.tres"
const LEVEL := "res://scenes/mission/mission_test_level.tscn"

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	MissionSave.clear_checkpoint()
	MissionSave.clear_progress()
	_logic_suite()
	await _scene_suite()


# --- The graph on its own -----------------------------------------------------

func _logic_suite() -> void:
	var mission: MissionDefinition = load(MISSION)
	if not _check(mission != null, "mission definition loads"):
		return
	var problems := mission.validate()
	_check(problems.is_empty(), "objective graph is sound (%s)" % [problems])
	_check(mission.objectives.size() == 10, "ten objectives authored")
	_check(mission.final_objective == &"extraction", "the final objective is the extraction")

	var state := MissionState.new()
	state.setup(mission)
	_check(state.is_active(&"reach_facility"), "the apron gate is the entry objective")
	_check(state.state_of(&"takedown_officer") == MissionState.State.LOCKED, "the officer starts locked")
	_check(state.is_active(&"data_shards"), "optional objectives are live from the first frame")
	_check(state.report(&"reach_facility"), "the gate reports")
	_check(state.is_active(&"takedown_officer"), "the takedown unlocks behind the gate")
	_check(not state.report(&"sector_clearance"), "a locked objective cannot be reported")
	_check(state.report(&"takedown_officer"), "the takedown reports")
	_check(state.is_active(&"retrieve_chip"), "the chip unlocks after the takedown")
	_check(state.report(&"retrieve_chip"), "the chip reports")
	_check(state.is_active(&"sector_clearance"), "clearance unlocks after the chip")
	_check(not state.report(&"sector_clearance", {"items": []}), "clearance refuses without the chip")
	_check(state.report(&"sector_clearance", {"items": [&"chip"]}), "clearance takes the chip")
	_check(state.progress(&"descend_levels", 1), "deck one counts")
	_check(state.count_of(&"descend_levels") == 1 and not state.is_complete(&"descend_levels"),
			"one deck is not three")
	state.progress(&"descend_levels", 2)
	_check(state.is_complete(&"descend_levels"), "three decks complete the descent")
	_check(state.report(&"bomb_chamber"), "the chamber reports")
	_check(state.report(&"retrieve_bomb"), "lifting the charge reports")
	_check(state.is_active(&"extraction"), "extraction unlocks with the charge")
	_check(not state.report(&"extraction", {"items": []}), "extraction refuses without the charge")
	_check(not state.finished, "the mission is still open")
	_check(state.report(&"extraction", {"items": [&"bomb"]}), "extraction takes the charge")
	_check(state.finished, "the mission completes on extraction")

	var retry := MissionState.new()
	retry.setup(mission)
	retry.report(&"reach_facility")
	retry.report(&"takedown_officer")
	_check(retry.is_active(&"retrieve_chip"), "chip live in the retry graph")
	_check(retry.fail(&"retrieve_chip", "CHIP LEFT BEHIND"), "a volatile objective fails")
	_check(retry.is_failed(&"retrieve_chip"), "the objective reads as failed")
	_check(retry.retry(&"retrieve_chip") and retry.is_active(&"retrieve_chip"),
			"a failed objective goes back on the log")
	_check(retry.report(&"retrieve_chip"), "the retried chip reports")

	var restored := MissionState.new()
	restored.setup(mission)
	_check(restored.from_dict(state.to_dict()), "state restores from its save dict")
	_check(restored.is_complete(&"descend_levels") and restored.finished, "restored state matches")

	var belt := BeltInventory.new()
	belt.add_medkit(5)
	_check(belt.medkits == BeltInventory.MEDKIT_CAP, "the belt caps at three med kits")
	belt.add_item(&"chip")
	belt.add_shard(&"shard_01")
	var belt_copy := BeltInventory.new()
	belt_copy.from_dict(belt.to_dict())
	_check(belt_copy.medkits == 3 and belt_copy.has_item(&"chip") and belt_copy.has_shard(&"shard_01"),
			"belt round trips")
	var profile: CarryProfile = load("res://resources/mission/carry_bomb.tres")
	var killshot: CharacterDefinition = load("res://characters/killshot.tres")
	var sentinel: CharacterDefinition = load("res://characters/sentinel.tres")
	_check(profile.allows_sidearm(killshot), "Killshot keeps a hand free for the sidearm")
	_check(not profile.allows_sidearm(sentinel), "Sentinel carries the charge in both hands")


# --- The chain in the level ---------------------------------------------------

func _scene_suite() -> void:
	var level := (load(LEVEL) as PackedScene).instantiate()
	add_child(level)
	await _frames(20)
	var director: MissionDirector = level.director
	var player: ThirdPersonCharacter = level.player
	if not _check(director != null and player != null, "the test bed wires a director to the runner"):
		level.queue_free()
		return
	var belt := director.belt
	_check(director.sensor != null, "the interaction sensor rides the camera")
	_check(player.is_in_group(&"player"), "the runner joins the player group")

	# 01 the apron gate.
	await _enter(player, Vector3(0.0, 0.1, 17.0))
	_check(director.state.is_complete(&"reach_facility"), "walking the gate completes objective 01")

	# 04 the clearance gate refuses a runner without the chip.
	var door: SectorDoor = level.get_node(^"SectorDoor")
	_check(not door.try_unlock(), "SEC-02 refuses a runner without the chip")
	_check(not door.is_open and door.denied_count == 1, "the refusal holds the door shut")

	# Med belt: pick up, heal, empty.
	var medkit: PickupItem = level.get_node(^"Apron/Medkit_Apron")
	_stand(player, medkit.global_position + Vector3(0.0, 0.0, 1.1), medkit.global_position)
	await _frames(6)
	_check(director.sensor.current() != null, "the sensor finds the med kit in front of the runner")
	_check(director.interact_with(medkit) and belt.medkits == 1, "the med kit stows on the belt")
	director.damage_player(60.0)
	var wounded := director.bridge.health
	_check(director.heal_runner() and director.bridge.health > wounded, "the med kit heals")
	_check(belt.medkits == 0, "healing spends one med kit")
	_check(not director.heal_runner(), "an empty belt refuses to heal")

	# 02 takedown, then death before looting: the chip objective fails and retries.
	var officer: TakedownTarget = level.get_node(^"Facility/Officer")
	_check(director.interact_with(officer), "WD-00 can be taken down")
	_check(director.state.is_complete(&"takedown_officer"), "objective 02 completes")
	var chip: PickupItem = level.get_node(^"Facility/Officer/Chip")
	_check(chip.visible, "the chip drops with the body")
	director.damage_player(500.0)
	_check(director.state.is_failed(&"retrieve_chip"), "dying before the loot fails the chip objective")
	_check(director.state.fail_reason(&"retrieve_chip") != "", "the failure carries a readable reason")

	# 03 chip, clearance, the gate opens.
	_check(director.interact_with(chip), "the chip can be looted off the body")
	_check(director.state.is_complete(&"retrieve_chip"), "looting retries and completes objective 03")
	_check(belt.has_item(&"chip") and belt.clearance_level >= 2, "the chip grants T2 clearance")
	_check(door.try_unlock() and door.is_open, "SEC-02 opens for a runner with the chip")
	_check(director.state.is_complete(&"sector_clearance"), "objective 04 completes at the reader")

	# 05 three decks and the chamber.
	await _enter(player, Vector3(0.0, 0.1, -11.0))
	await _enter(player, Vector3(0.0, -3.9, -31.0))
	await _enter(player, Vector3(0.0, -7.9, -55.0))
	_check(director.state.is_complete(&"descend_levels"), "objective 05 completes after three decks")
	await _enter(player, Vector3(0.0, -7.9, -61.0))
	_check(director.state.is_complete(&"bomb_chamber"), "objective 06 completes in the chamber")

	# Checkpoint round trip.
	var checkpoint: CheckpointZone = level.get_node(^"Checkpoints/CP_L01")
	director.save_checkpoint(checkpoint.tag, checkpoint.respawn_transform(), "")
	_check(MissionSave.has_checkpoint(director.mission.id), "the checkpoint lands on disk")
	director.state.fail(&"retrieve_bomb", "SIMULATED")
	belt.add_medkit(1)
	_check(director.load_checkpoint(), "continue restores the checkpoint")
	_check(not director.state.is_failed(&"retrieve_bomb"), "objective state is restored")
	_check(belt.medkits == 0, "the belt is restored, not merged")
	_check(player.global_position.distance_to(checkpoint.respawn_transform().origin) < 3.5,
			"the runner respawns at the checkpoint")

	# 07 the charge: carry penalties, drop, and the weapon rule.
	var bomb: CarryableBomb = level.get_node(^"Bomb")
	var base_run := player.run_speed
	_check(director.interact_with(bomb), "the charge lifts off the cradle")
	_check(director.is_carrying() and belt.has_item(&"bomb"), "the charge sits in the belt model")
	_check(player.run_speed < base_run - 0.4, "carrying costs run speed (%.2f)" % player.run_speed)
	_check(director.state.is_complete(&"retrieve_bomb"), "objective 07 completes on the lift")
	_check(director.carry.one_handed, "Killshot keeps a hand free for the sidearm")
	_check(not director.blocks_weapon_use(), "the sidearm still answers while carrying")
	director.damage_player(40.0)
	_check(not director.is_carrying() and bomb.state == CarryableBomb.State.DROPPED,
			"a heavy hit shakes the charge loose")
	_check(absf(player.run_speed - base_run) < 0.01, "dropping the charge restores the legs")

	# 08 extraction refuses an empty-handed runner, then takes the charge.
	var zone: ExtractionZone = level.get_node(^"Extraction/Zone")
	zone.hold_seconds = 0.6
	await _enter(player, Vector3(-16.0, 0.1, 40.0))
	await _physics(20)
	_check(zone.progress == 0.0 and not director.finished, "the pad refuses a runner without the charge")
	_check(director.interact_with(bomb), "the dropped charge lifts again")
	await _physics(90)
	_check(director.finished, "the extraction completes the mission")
	_check(MissionSave.read_progress().has("completed"), "the completion persists to progress")
	var stats := director.mission_stats()
	_check(int(stats.get("takedowns", 0)) >= 1, "takedowns are counted")
	_check(float(stats.get("time", 0.0)) > 0.0, "mission time is counted")
	_check(int(stats.get("shards", 0)) == 0, "no shards were collected on this run")

	level.queue_free()
	await get_tree().process_frame


# --- Helpers -------------------------------------------------------------------

func _enter(player: ThirdPersonCharacter, at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	player.reset_physics_interpolation()
	await _physics(6)


func _stand(player: ThirdPersonCharacter, at: Vector3, look_at_target: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	var to := look_at_target - at
	player.camera_rig.snap_to(atan2(-to.x, -to.z))
	player.reset_physics_interpolation()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _physics(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		print("  FAIL  " + label)
	else:
		print("  pass  " + label)
	return ok


func _report() -> void:
	print("")
	print("checks: %d  failures: %d  errors: %d  warnings: %d" % [checks, failures.size(),
			capture.errors.size(), capture.warnings.size()])
	for e in capture.errors:
		print("  ERROR   " + e)
	for w in capture.warnings:
		print("  WARNING " + w)
	var ok := failures.is_empty() and capture.errors.is_empty() and capture.warnings.is_empty()
	print("MISSION TESTS %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)
