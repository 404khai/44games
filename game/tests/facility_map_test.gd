## Facility map suite: the sheet has to be true to the level, not a drawing of what the level was
## meant to be.
##
##   * every named room and sector the level builds is on the plan, and every board that names a
##     space is claimed by exactly one plan area (the plan quotes the layouts' own rects, so a room
##     that moves moves on the sheet too);
##   * every plan area lands on the sheet inside the map's own drawing area;
##   * the player marker tracks the runner's real transform, deck and facing;
##   * a gated door states the clearance the door itself enforces;
##   * what has been explored survives a checkpoint.
##
## Run: godot --headless --path game res://tests/facility_map_test.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const CAMPAIGN := "res://scenes/levels/campaign.tscn"
const HUD_SCENE := "res://scenes/ui/hud.tscn"

## Signboards that name no room: depth stencils, hazard signs, landing plates and the compound's
## own marks. Anything a level adds that is not one of these and not a plan area fails the suite,
## which is what keeps the plan honest as the level grows.
const DECOR := [
	"-32 m", "-40 m", "DO NOT SEAL", "T2 CLEARANCE", "FENCE LIVE // 11 kV",
	"NO ENTRY // LIVE RANGE", "TO WORKS", "UP // CORE", "L3  -24", "L3 -24", "DN L3", "DN -32",
	"DN -40", "SECURE DECK", "SERVICE DECK", "U1 // SERVICE", "U2 // SECURE", "L96",
	"ORDNANCE STORE // 07", "DROP 01 // manta", "FACILITY EDGE // 04", "SERVICE",
	# The insertion apron's wayfinding: the gate lamp's board, hung by the landing rig so the route
	# off the slab has a name in the world (docs/style-guide.md §3.7).
	"GATE // ENTRY",
]

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	_check_plan_against_boards()
	await _check_sheet()
	await _check_running_player()
	_check_clearance_gates()
	_check_checkpoint_reveal()


# --- the plan and the level's own signage -------------------------------------------------------

func _check_plan_against_boards() -> void:
	var host := Node3D.new()
	add_child(host)
	var hooks := LevelParts.make_facility(host)
	_check(hooks.has("origin"), "the facility publishes its origin hook")
	var boards: Array[String] = []
	for node in host.find_children("*", "Label3D", true, false):
		var label := node as Label3D
		if label:
			boards.append(label.text.strip_edges())
	_check(boards.size() > 20, "the level hangs its room signage (%d boards)" % boards.size())

	# Forward: every area that names a board has that board in the level.
	var claimed: Dictionary = {}
	var codes: Dictionary = {}
	var missing: PackedStringArray = []
	for area in FacilityPlan.AREAS:
		codes[String(area.code)] = true
		var sign := String(area.sign)
		if sign == "":
			continue
		if not boards.has(sign):
			missing.append("%s -> '%s'" % [area.id, sign])
			continue
		if claimed.has(sign):
			missing.append("%s and %s both claim '%s'" % [claimed[sign], area.id, sign])
			continue
		claimed[sign] = String(area.id)
	_check(missing.is_empty(), "every named plan area matches the level's own board (%s)"
			% ", ".join(missing))

	# Reverse: every board the level hangs is a plan area, a bare room number, or a documented
	# stencil. A new room in the level therefore cannot quietly miss the map.
	var unplanned: PackedStringArray = []
	for board in boards:
		if claimed.has(board) or DECOR.has(board):
			continue
		if board.is_valid_int():
			if not codes.has("%02d" % int(board)):
				unplanned.append("room number %s has no plan area" % board)
			continue
		unplanned.append(board)
	_check(unplanned.is_empty(), "no room board is missing from the plan (%s)"
			% ", ".join(unplanned))

	# The four sectors the mission gates on, by name.
	for sector in ["SECTOR B", "SECTOR C", "VAULT 02", "ORDNANCE // CORE 02"]:
		var found := false
		for area in FacilityPlan.AREAS:
			if String(area.sign).contains(sector):
				found = true
				break
		_check(found, "sector %s is a named space on the plan" % sector)
	host.queue_free()
	await get_tree().process_frame


# --- the sheet ---------------------------------------------------------------------------------

func _check_sheet() -> void:
	var hud := (load(HUD_SCENE) as PackedScene).instantiate() as RunnerHud
	add_child(hud)
	hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud.size = Vector2(1920, 1080)
	hud.apply_scale()
	hud.skip_intro()
	await get_tree().process_frame
	var map := hud.map_node()
	_check(map != null, "the HUD carries a map")
	if map == null:
		return
	_check(not map.open, "the map starts closed")
	hud.set_map_open(true)
	await get_tree().process_frame
	_check(map.open, "the map opens on its key")
	_check(map.plan_viewport().size.x > 400.0, "the sheet has a drawing area")
	var off_sheet: PackedStringArray = []
	for area in FacilityPlan.AREAS:
		map.deck_id = area.deck
		var rect := map.area_screen_rect(area.id)
		if rect.size.x <= 0.0 or not map.plan_viewport().encloses(rect.grow(-0.5)):
			off_sheet.append("%s %s" % [area.id, str(rect)])
	_check(off_sheet.is_empty(), "every plan area lands inside the sheet (%d areas, %s)"
			% [FacilityPlan.AREAS.size(), ", ".join(off_sheet)])
	# Every deck the level has is selectable, and the plan names them.
	_check(FacilityPlan.DECKS.size() == 6, "the plan carries the works' six decks")
	for entry in FacilityPlan.DECKS:
		_check(FacilityPlan.areas(entry.id).size() > 0, "deck %s has areas" % entry.id)
	# Fog of war: nothing is known before the runner has been anywhere.
	MapReveal.reset()
	_check(MapReveal.count_visited() == 0, "an unvisited works is fully fogged")
	_check(not MapReveal.is_visited(&"u2_chamber"), "the bomb chamber is unknown before the descent")
	hud.queue_free()
	await get_tree().process_frame


# --- the marker against the runner ---------------------------------------------------------------

func _check_running_player() -> void:
	var packed: PackedScene = load(CAMPAIGN)
	_check(packed != null, "the campaign level loads")
	if packed == null:
		return
	var level := packed.instantiate()
	level.set("spawn_enemies", false)
	level.set("start_area", "gate")
	add_child(level)
	await _physics(60)
	var player: ThirdPersonCharacter = level.player
	var hud: RunnerHud = level.get_node_or_null(^"UI/HUD")
	_check(player != null and hud != null, "the campaign spawns a runner with a HUD")
	if player == null or hud == null:
		return
	var map := hud.map_node()
	var origin: Vector3 = level.hooks["origin"]
	_check(map.origin.is_equal_approx(origin), "the map is bound to the level's own origin")

	# Three real places, one per deck the mission uses.
	var runs := [
		{"area": "entrance", "deck": &"ground"},
		{"area": "industrial", "deck": &"l2"},
		{"area": "bomb", "deck": &"u2"},
	]
	var previous := Vector2.ZERO
	for i in runs.size():
		var at: Vector3 = level.hooks[runs[i].area]
		player.global_position = at + Vector3(0.0, 0.9, 0.0)
		player.rotation.y = 0.6
		await _physics(6)
		var deck: StringName = map.deck_of(player.global_position).id
		_check(deck == runs[i].deck, "%s puts the marker on the %s deck (%s)"
				% [runs[i].area, runs[i].deck, deck])
		_check(map.player_world.distance_to(player.global_position) < 0.05,
				"the marker reads the runner's real transform at %s" % runs[i].area)
		var expected := map.project(map.plan_of(player.global_position))
		_check(map.marker_centre().distance_to(expected) < 0.01,
				"the marker projects through the plan's own transform at %s" % runs[i].area)
		_check(absf(rad_to_deg(player.rotation.y) - map.player_yaw) < 3.0,
				"the marker faces where the runner faces at %s (%0.1f vs %0.1f deg)"
				% [runs[i].area, rad_to_deg(player.rotation.y), map.player_yaw])
		# The pixel delta between two places is the world delta at the sheet's scale: the marker
		# cannot drift or be hand-placed.
		var here := map.plan_of(player.global_position)
		if i > 0:
			var world_delta := here - previous
			var pixel_delta := map.marker_centre() - map.project(previous)
			_check(pixel_delta.distance_to(world_delta * map.pixel_scale()) < 0.75,
					"the marker moves by the world delta at the sheet's scale (%s)" % runs[i].area)
		previous = here

	# Walking reveals: the deck the runner stands on is explored, and the room he is in is known.
	MapReveal.reset()
	player.global_position = level.hooks["entrance"] + Vector3(0.0, 0.9, 0.0)
	await _physics(4)
	_check(MapReveal.count_visited() > 0, "walking the works maps it")
	_check(MapReveal.is_visited(&"l0_hall"), "the entry hall is mapped from the doorway")
	_check(not MapReveal.is_visited(&"u2_chamber"), "the bomb chamber stays unknown")

	# The mission's waypoints reach the sheet on their own decks.
	hud.set_map_open(true)
	await get_tree().process_frame
	var decks: Dictionary = {}
	for entry in map.waypoints:
		decks[map.deck_of(entry.position).id] = true
	_check(map.waypoints.size() > 0, "the mission's live objectives are waypoints (%d)"
			% map.waypoints.size())
	_check(map.extraction != Vector3(INF, INF, INF), "the extraction pad is on the sheet")
	_check(map.amenities.size() > 0, "the map knows the level's amenities (%d)" % map.amenities.size())
	hud.set_map_open(false)
	await get_tree().process_frame
	_check(not map.open, "the map closes again")
	MapReveal.reset()
	level.queue_free()
	await get_tree().process_frame


func _check_clearance_gates() -> void:
	var level := (load(CAMPAIGN) as PackedScene).instantiate()
	level.set("spawn_enemies", false)
	level.set("start_area", "gate")
	add_child(level)
	await _physics(40)
	var door: SectorDoor = level.vault_door()
	_check(door != null, "the secure deck's door exists")
	if door == null:
		level.queue_free()
		return
	var hud: RunnerHud = level.get_node_or_null(^"UI/HUD")
	var map := hud.map_node() if hud else null
	_check(map != null, "the map is up in the level")
	if map == null:
		level.queue_free()
		return
	var found := false
	for entry in map.gates:
		if entry.id != &"Vault" and entry.id != &"vault_gate" and String(entry.id).to_lower() != "vault":
			continue
		found = true
		_check(int(entry.clearance) == door.required_clearance,
				"the vault gate states the door's own clearance (T%d == T%d)"
				% [int(entry.clearance), door.required_clearance])
		_check(String(entry.get("title", "")) == door.clearance_label,
				"the vault gate carries the door's own label (%s)" % entry.get("title", ""))
	_check(found, "the secure deck's gate is on the map (%d gates)" % map.gates.size())
	_check(int(door.required_clearance) > 0, "a clearance gate has a level")
	level.queue_free()
	await get_tree().process_frame


func _check_checkpoint_reveal() -> void:
	MissionSave.clear_checkpoint()
	MapReveal.reset()
	MapReveal.visit(Vector2(40.0, 20.0), &"u1")
	MapReveal.find_amenity(&"Medkit_test")
	var visited_before := MapReveal.count_visited()
	_check(visited_before > 0, "the works can be explored before a checkpoint")

	var level := (load(CAMPAIGN) as PackedScene).instantiate()
	level.set("spawn_enemies", false)
	level.set("start_area", "gate")
	add_child(level)
	await _physics(40)
	var director: MissionDirector = level.mission()
	_check(director != null, "the level has a mission director")
	if director == null:
		level.queue_free()
		return
	var at := Transform3D(Basis.IDENTITY, level.hooks["deep_service"])
	director.save_checkpoint(&"map_test", at)
	var saved := MapReveal.to_dict()
	MapReveal.reset()
	_check(MapReveal.count_visited() == 0, "the fog clears when the run ends")
	_check(director.load_checkpoint(), "the checkpoint loads")
	_check(MapReveal.count_visited() == visited_before,
			"the map's explored areas survive the checkpoint (%d/%d)"
			% [MapReveal.count_visited(), visited_before])
	_check(MapReveal.amenity_found(&"Medkit_test"), "found amenities survive the checkpoint")
	_check(MapReveal.to_dict() == saved, "the restored sheet is the saved sheet")
	MissionSave.clear_checkpoint()
	MapReveal.reset()
	level.queue_free()
	await get_tree().process_frame


# --- harness ------------------------------------------------------------------------------------

func _physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		print("  FAIL  " + label)
	else:
		print("  pass  " + label)


func _report() -> void:
	print("")
	print("checks: %d  failures: %d  errors: %d  warnings: %d" % [checks, failures.size(),
			capture.errors.size(), capture.warnings.size()])
	for e in capture.errors:
		print("  ERROR   " + e)
	for w in capture.warnings:
		print("  WARNING " + w)
	var ok := failures.is_empty() and capture.errors.is_empty() and capture.warnings.is_empty()
	print("FACILITY MAP %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)
