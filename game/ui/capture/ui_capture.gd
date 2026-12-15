## Captures every shell screen and HUD state to PNG at 1920x1080, and records the character-select
## switch as a frame sequence for the 1080p clip.
##
##   godot --path game --resolution 1920x1080 res://ui/capture/ui_capture.tscn -- \
##       out=/abs/dir [only=name,other] [record=switch] [length=40]
##
## One process, one capture at a time: software Vulkan is ~1 s per 1080p frame here.
extends Node

const SCREENS := {
	"boot": "res://scenes/ui/boot_screen.tscn",
	"first_boot": "res://scenes/ui/first_boot.tscn",
	"main_menu": "res://scenes/ui/main_menu.tscn",
	"character_select": "res://scenes/ui/character_select.tscn",
	"briefing": "res://scenes/ui/mission_briefing.tscn",
	"settings": "res://scenes/ui/settings_screen.tscn",
	"controls": "res://scenes/ui/controls_help.tscn",
	"credits": "res://scenes/ui/credits.tscn",
	"loadout": "res://scenes/ui/loadout_screen.tscn",
	"results": "res://scenes/ui/mission_results.tscn",
}

## name -> [screen, runner, setup]
const SHOTS := [
	["01_boot", "boot", &"killshot", ""],
	["02_first_boot_display", "first_boot", &"killshot", "step:0"],
	["03_first_boot_audio", "first_boot", &"killshot", "step:1"],
	["04_first_boot_confirm", "first_boot", &"killshot", "step:2"],
	["05_main_menu", "main_menu", &"killshot", ""],
	["06_character_select_killshot", "character_select", &"killshot", ""],
	["07_character_select_sentinel", "character_select", &"sentinel", ""],
	["08_character_select_neuromancer", "character_select", &"neuromancer", ""],
	["09_briefing_killshot", "briefing", &"killshot", ""],
	["10_briefing_sentinel", "briefing", &"sentinel", ""],
	["11_loadout_killshot", "loadout", &"killshot", ""],
	["12_loadout_neuromancer", "loadout", &"neuromancer", ""],
	["13_settings_graphics", "settings", &"killshot", "tab:0"],
	["14_settings_audio", "settings", &"killshot", "tab:1"],
	["15_settings_controls", "settings", &"killshot", "tab:2"],
	["16_settings_accessibility", "settings", &"killshot", "tab:3"],
	["17_controls_help", "controls", &"killshot", ""],
	["18_credits", "credits", &"killshot", ""],
	["19_results", "results", &"killshot", ""],
]

const HUD_SHOTS := [
	["hud_contained_killshot", &"killshot", &"contained"],
	["hud_combat_sentinel", &"sentinel", &"unleashed"],
	["hud_low_health_killshot", &"killshot", &"unleashed_low"],
	["hud_bandwidth_neuromancer", &"neuromancer", &"contained"],
	["hud_cloak_neuromancer", &"neuromancer", &"cloaked"],
	["hud_trance_sentinel", &"sentinel", &"trance"],
]

const PAUSE_SHOTS := ["pause", "pause_loadout", "pause_settings"]

## The three runners as the level actually renders them: the real player scene, its own model, the
## sidearm the level equips, on the same exterior ground as the HUD shots.
const RUNNER_SHOTS := [&"killshot", &"sentinel", &"neuromancer"]

var _dir := "/tmp/ui-shots"


func _ready() -> void:
	var opts := {}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_dir = String(opts.get("out", _dir))
	DirAccess.make_dir_recursive_absolute(_dir)
	# `scale=N` captures the sheet at one of the UI scale steps (index into DropSettings.HUD_SCALES),
	# so the accessibility range can be proved from stills and not only from the layout suite.
	if opts.has("scale"):
		DropSettings.hud_scale_index = clampi(int(opts.get("scale")), 0,
				DropSettings.HUD_SCALES.size() - 1)
	var only := String(opts.get("only", ""))
	var wanted: PackedStringArray = only.split(",", false)

	if opts.has("record"):
		await _record(String(opts.record), opts)
	elif opts.has("level"):
		for id in RUNNER_SHOTS:
			if wanted.is_empty() or wanted.has(String(id)):
				await _capture_in_level(id)
	elif opts.has("runners"):
		for id in RUNNER_SHOTS:
			if wanted.is_empty() or wanted.has(String(id)):
				await _capture_runner(id)
	elif opts.has("maps"):
		await _capture_maps(opts)
	elif opts.has("hud_only"):
		for shot in HUD_SHOTS:
			if wanted.is_empty() or wanted.has(String(shot[0])):
				await _capture_hud(shot)
	else:
		for shot in SHOTS:
			if wanted.is_empty() or wanted.has(String(shot[0])):
				await _capture_screen(shot)
		for shot in HUD_SHOTS:
			if wanted.is_empty() or wanted.has(String(shot[0])):
				await _capture_hud(shot)
		for name in PAUSE_SHOTS:
			if wanted.is_empty() or wanted.has(name):
				await _capture_pause(name)
	get_tree().quit()


# --- Screens ---------------------------------------------------------------------

func _capture_screen(shot: Array) -> void:
	var name := String(shot[0])
	var scene_path: String = SCREENS[shot[1]]
	Game.select_character(shot[2])
	get_tree().paused = false
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var screen := (load(scene_path) as PackedScene).instantiate()
	root.add_child(screen)
	await _settle(12)
	var setup := String(shot[3])
	if setup.begins_with("tab:"):
		var panel: SettingsPanel = screen.call(&"panel")
		panel.call(&"_show_tab", int(setup.substr(4)))
		await _settle(6)
	elif setup.begins_with("step:"):
		screen.call(&"_show_step", int(setup.substr(5)))
		await _settle(6)
	if name.ends_with("sentinel") and screen.has_method(&"_preview"):
		screen.call(&"_preview", Game.characters[1], false)
		await _settle(8)
	await _save("%s/%s.png" % [_dir, name])
	print("  shot %s" % name)
	root.queue_free()
	await get_tree().process_frame


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


# --- HUD -------------------------------------------------------------------------

## The HUD is checked over the brightest place in the game (exterior haze fog) so the contrast pass
## and marker legibility are captured under the worst conditions.
func _capture_hud(shot: Array) -> void:
	Game.select_character(shot[1])
	var world := Node3D.new()
	add_child(world)
	var preset := (load("res://environments/preset_exterior_haze.tscn") as PackedScene).instantiate()
	world.add_child(preset)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.75, 3.6)
	cam.fov = 68.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.75, 3.6), Vector3(0, 1.2, -12), Vector3.UP)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color("#6b7177")
	ground_mat.roughness = 0.7
	plane.material = ground_mat
	ground.mesh = plane
	world.add_child(ground)

	for i in 6:
		var crate := (load("res://assets/props/crate_std/crate_std.glb") as PackedScene).instantiate()
		crate.position = Vector3(-4.2 + i * 1.7, 0, -5.0 - (i % 3) * 2.6)
		crate.rotation_degrees.y = i * 31.0
		world.add_child(crate)
	for i in 3:
		var tower := (load("res://assets/props/crate_tall/crate_tall.glb") as PackedScene).instantiate()
		tower.position = Vector3(6.0 + i * 1.4, 0, -9.0 - i * 3.0)
		world.add_child(tower)

	var hud: RunnerHud = (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	hud.set_runner(Game.selected)
	hud.camera_owner = cam
	_populate_hud(hud, shot[2])
	await _settle(10)
	await _save("%s/%s.png" % [_dir, shot[0]])
	print("  shot %s" % shot[0])
	world.queue_free()
	hud.queue_free()
	await get_tree().process_frame


## The runner in the campaign level itself: the real level builds, the real player spawns as the chosen
## runner, and the camera sits behind his shoulder. This is the strongest per-runner proof the shell
## can produce -- the same scene the player plays.
func _capture_in_level(id: StringName) -> void:
	Game.select_character(id)
	var level := (load("res://scenes/levels/campaign.tscn") as PackedScene).instantiate()
	add_child(level)
	for i in 90:
		await get_tree().process_frame
	var player: ThirdPersonCharacter = null
	for node in level.find_children("*", "ThirdPersonCharacter", true, false):
		player = node as ThirdPersonCharacter
		break
	if player == null:
		print("  no player in the level")
		level.queue_free()
		return
	var cam := Camera3D.new()
	cam.fov = 52.0
	level.add_child(cam)
	var head := player.global_position + Vector3(0.0, 1.45, 0.0)
	var behind := head + Vector3(1.5, 0.35, 2.9)
	cam.look_at_from_position(behind, head, Vector3.UP)
	cam.current = true
	await _settle(12)
	await _save("%s/level_%s.png" % [_dir, id])
	print("  shot level_%s" % id)
	level.queue_free()
	await get_tree().process_frame


## The runner in the field, seen from behind at a three-quarter angle the way gameplay shows it: the
## model, its palette and the sidearm the level equips. Aiming is left off, so this is the idle pose.
func _capture_runner(id: StringName) -> void:
	Game.select_character(id)
	var world := Node3D.new()
	add_child(world)
	var preset := (load("res://environments/preset_exterior_haze.tscn") as PackedScene).instantiate()
	world.add_child(preset)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	world.add_child(ground)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	world.add_child(floor_body)

	var player: ThirdPersonCharacter = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	# player.tscn ships with a definition baked in, so the level and this capture both have to hand
	# the runner they want to the body before it enters the tree.
	player.definition = Game.selected
	world.add_child(player)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.model_root.rotation.y = 0.0
	for i in 45:
		await get_tree().process_frame

	var cam := Camera3D.new()
	cam.fov = 46.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(2.35, 1.62, 2.9), Vector3(0.0, 1.02, 0.0), Vector3.UP)
	await _settle(8)
	await _save("%s/runner_%s.png" % [_dir, id])
	print("  shot runner_%s" % id)
	world.queue_free()
	await get_tree().process_frame


func _populate_hud(hud: RunnerHud, state: StringName) -> void:
	hud.set_zone("// 02  //  MARSH APPROACH  -  SECTOR 07", "RECOVER THE CYCLOPS DEVICE")
	hud.set_objectives([
		{"id": "01", "text": "reach the facility gate", "state": &"complete", "meta": ""},
		{"id": "02", "text": "take down the id carrier", "state": &"active", "meta": "24M"},
		{"id": "03", "text": "recover the cyclops device", "state": &"active", "meta": ""},
		{"id": "04", "text": "extract to pad 02", "state": &"optional", "meta": ""},
	])
	hud.set_vitals(0.72, 3, 4)
	var kit := "" if RosterMeta.is_netrunner(Game.selected) else RosterMeta.kit_title(Game.selected)
	hud.set_ammo(24, 30, 3, kit)
	if RosterMeta.is_netrunner(Game.selected):
		hud.set_bandwidth(5, 12)
		hud.set_tool_ready(0, true)
		hud.set_tool_ready(1, false)
		hud.set_tool_ready(2, true)
		hud.set_quickhacks([
			{"id": "sight", "name": "Cyber Sight", "cost": 2, "state": &"ready", "icon": &"sight"},
			{"id": "cctv", "name": "CCTV Loop", "cost": 3, "state": &"ready", "icon": &"camera"},
			{"id": "jam", "name": "Satellite Jam", "cost": 4, "state": &"cooling", "icon": &"grid"},
			{"id": "grid", "name": "Grid Down", "cost": 5, "state": &"traced", "icon": &"deck"},
		])
		hud.set_trace(0.38, &"tracing")
		hud.set_target({
			"name": "Warden Kilo", "archetype": "WARDEN CLASS  //  MARKSMAN", "affiliation": "FACILITY SECURITY",
			"range": "18 M", "abilities": ["shielded optics", "sat uplink", "packed rifle"],
			"logged": true, "resist": "LOW",
		})
		hud.set_prompts([{"key": "E", "label": "Execute"}, {"key": "Q", "label": "Tag"}, {"key": "F", "label": "Help"}])
		hud.set_network({"network": "UESC-07", "cameras": 4, "cameras_max": 6, "recording": true, "uplink": 0.88})
		hud.set_cloak(0.18, false, false)
	var marker := Node3D.new()
	marker.position = Vector3(12, 2, -18)
	add_child(marker)
	hud.track_marker(marker, &"objective", "GATE")
	var threat := Node3D.new()
	threat.position = Vector3(-14, 1, -26)
	add_child(threat)
	hud.track_marker(threat, &"enemy", "WARDEN")
	var lock_dummy := Node3D.new()
	lock_dummy.position = Vector3(-2.2, 0.0, -9.0)
	add_child(lock_dummy)
	hud.lock_target(lock_dummy, 0.95)
	var pickup := Node3D.new()
	pickup.position = Vector3(6, 0.4, -9)
	add_child(pickup)
	hud.track_marker(pickup, &"interact", "MED")
	hud.flash_hit(&"hit")
	hud.set_belt([
		{"kind": "medkit", "count": 2},
		{"kind": "id_chip", "count": 1},
		{"kind": "collectible", "count": 1},
		{"kind": "misc", "count": 0},
	])
	hud.set_carry("CYCLOPS DEVICE", true)
	hud.set_extraction(0.42, true)
	hud.push_callout("sector gate is sealed - find the officer", "UESC CONTROL", &"objective")
	hud.push_callout("warden, twelve o'clock", "KR-01", &"danger")
	match state:
		&"unleashed":
			hud.set_state(&"unleashed")
			hud.set_vitals(0.28, 1, 4)
			hud.set_ammo(4, 30, 1)
		&"unleashed_low":
			hud.set_state(&"unleashed")
			hud.set_vitals(0.14, 0, 4)
			hud.set_ammo(2, 12, 0, "BLANK SLATE V11  //  SIDEARM")
		&"cloaked":
			hud.set_state(&"contained")
			hud.set_cloak(0.12, true, false)
			hud.set_vitals(0.86, 1, 3)
			hud.set_bandwidth(8, 12)
			hud.set_trace(0.0, &"clear")
			hud.push_callout("cloak holding - move slow", "NM-03", &"system")
		&"marked":
			hud.set_cloak(0.92, false, true)
		&"trance":
			hud.set_state(&"trance")
			hud.set_vitals(0.55, 2, 3)
			hud.set_ammo(-1, 0, 0, "SENTINEL LONGSWORD")
		_:
			hud.set_state(&"contained")


# --- The facility map -------------------------------------------------------------------

## The map stills: one plan, every deck, the fog part-way through, in both presentations.
##
## The sheet is the subject, so this shoots it over the same cheap exterior the HUD stills use
## instead of building the campaign level (which needs 3.5 GB of software-Vulkan memory on this
## machine). The plan data, the gates, the waypoint names and the amenities are the level's own —
## `FacilityPlan` and the clearance levels the doors enforce — and the marker is placed with the same
## `plan_of` / `deck_of` transform the suite asserts against a running runner.
func _capture_maps(opts: Dictionary) -> void:
	var wanted: PackedStringArray = String(opts.get("only", "")).split(",", false)
	Game.select_character(&"killshot")
	var world := Node3D.new()
	add_child(world)
	var preset := (load("res://environments/preset_exterior_haze.tscn") as PackedScene).instantiate()
	world.add_child(preset)
	var cam := Camera3D.new()
	cam.fov = 68.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.75, 3.6), Vector3(0, 1.2, -12), Vector3.UP)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color("#6b7177")
	ground_mat.roughness = 0.7
	plane.material = ground_mat
	ground.mesh = plane
	world.add_child(ground)
	for i in 5:
		var crate := (load("res://assets/props/crate_std/crate_std.glb") as PackedScene).instantiate()
		crate.position = Vector3(-3.6 + i * 1.8, 0, -6.0 - (i % 3) * 2.2)
		world.add_child(crate)

	var hud: RunnerHud = (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud.size = Vector2(1920, 1080)
	hud.set_runner(Game.selected)
	hud.camera_owner = cam
	hud.apply_scale()
	hud.skip_intro()
	var map := hud.map_node()
	var centre := func(area_id: StringName) -> Vector2:
		for area in FacilityPlan.AREAS:
			if area.id == area_id:
				return area.cells.position * FacilityPlan.M + area.cells.size * FacilityPlan.M * 0.5
		return Vector2.ZERO
	map.set_world({
		"origin": Vector3.ZERO,
		"gates": [
			{"id": &"sector_gate", "position": Vector3(28.0, -8.0, 14.0), "clearance": 2,
					"title": "T2 // SEC-02"},
			{"id": &"vault_gate", "position": Vector3(44.0, -40.0, 26.0), "clearance": 2,
					"title": "T2 // VAULT 02"},
		],
		"amenities": [
			{"id": &"Medkit_apron", "position": Vector3(14.0, 0.0, 6.0), "kind": &"medkit"},
			{"id": &"Medkit_service", "position": Vector3(42.0, -32.0, 20.0), "kind": &"medkit"},
			{"id": &"Shard_l1", "position": Vector3(20.0, -8.0, 10.0), "kind": &"shard"},
			{"id": &"Shard_u2", "position": Vector3(40.0, -40.0, 20.0), "kind": &"shard"},
			{"id": &"Ammo_u1", "position": Vector3(52.0, -32.0, 26.0), "kind": &"magazine"},
		],
		"extraction": Vector3(26.0, 0.0, -26.0),
		"waypoints": [
			{"position": Vector3(8.0, -8.0, 4.0), "kind": &"objective", "label": "ID CARRIER"},
			{"position": Vector3(62.0, -40.0, 26.0), "kind": &"objective", "label": "CHARGE"},
		],
	})
	# Start the fog closed, and let each deck reveal only its own rooms.
	MapReveal.reset()

	for deck in FacilityPlan.DECKS:
		var text := "map_%s_suit" % String(deck.id)
		if not _wanted(wanted, text):
			continue
		for area in FacilityPlan.areas(deck.id):
			MapReveal.visit(area.cells.position * FacilityPlan.M
					+ area.cells.size * FacilityPlan.M * 0.5, deck.id)
		# Seat the runner in a room, not on the deck's first rect (the apron holds the extraction
		# pad on the ground sheet, and a marker under the exit label reads as one object).
		var seat_id: StringName = &"l0_hall" if deck.id == &"ground" else FacilityPlan.areas(deck.id)[0].id
		var seat: Vector2 = _plan_centre(seat_id)
		map.player_world = Vector3(seat.x, float(deck.y) + 1.0, seat.y)
		map.player_yaw = 24.0
		map.select_deck(deck.id)
		hud.set_map_open(true)
		await _settle(4)
		await _save("%s/%s.png" % [_dir, text])
		print("  shot %s" % text)
		hud.set_map_open(false)

	# Partially explored: the apron, the gate, the entry hall and one L1 room; the vault and both
	# sub-levels stay hatched. This is what fog of war has to look like at the mid-point of a run.
	var partial := [&"apron", &"gate", &"l0_hall", &"l0_storage", &"works", &"compound", &"l1_admin"]
	MapReveal.reset()
	for id in partial:
		for area in FacilityPlan.AREAS:
			if area.id == id:
				MapReveal.visit(area.cells.position * FacilityPlan.M
						+ area.cells.size * FacilityPlan.M * 0.5, area.deck)
	map.player_world = Vector3(14.0, 1.0, 8.0)
	map.player_yaw = 148.0
	map.select_deck(&"ground")
	hud.set_map_open(true)
	await _settle(4)
	if _wanted(wanted, "map_partial_suit"):
		await _save("%s/map_partial_suit.png" % _dir)
		print("  shot map_partial_suit")

	# Neuromancer's tablet: the same sheet, the other presentation.
	Game.select_character(&"neuromancer")
	hud.set_runner(Game.selected)
	await _settle(4)
	if _wanted(wanted, "map_partial_tablet"):
		await _save("%s/map_partial_tablet.png" % _dir)
		print("  shot map_partial_tablet")
	for area in FacilityPlan.areas(&"u2"):
		MapReveal.visit(area.cells.position * FacilityPlan.M
				+ area.cells.size * FacilityPlan.M * 0.5, &"u2")
	map.player_world = Vector3(62.0, -39.0, 26.0)
	map.player_yaw = 300.0
	map.select_deck(&"u2")
	await _settle(4)
	if _wanted(wanted, "map_u2_tablet"):
		await _save("%s/map_u2_tablet.png" % _dir)
		print("  shot map_u2_tablet")
	hud.set_map_open(false)

	# The objective log, open, on the same run.
	hud.set_objectives([
		{"id": "01", "text": "reach the facility gate", "state": &"complete", "meta": ""},
		{"id": "02", "text": "take down the id carrier", "state": &"active", "meta": "24M"},
		{"id": "03", "text": "recover the cyclops device", "state": &"active", "meta": ""},
		{"id": "04", "text": "extract to pad 02", "state": &"optional", "meta": ""},
		{"id": "05", "text": "log the duty terminal", "state": &"active", "meta": ""},
	])
	await _settle(4)
	hud.toggle_objectives()
	await _settle(4)
	if _wanted(wanted, "hud_objectives_open"):
		await _save("%s/hud_objectives_open.png" % _dir)
		print("  shot hud_objectives_open")
	hud.toggle_objectives()

	# Opening and closing it in play.
	if not _wanted(wanted, "map_open"):
		world.queue_free()
		hud.queue_free()
		await get_tree().process_frame
		return
	var frame_dir := "%s/map_frames" % _dir
	DirAccess.make_dir_recursive_absolute(frame_dir)
	var frames := int(opts.get("length", "24"))
	for i in frames:
		hud.set_map_open(i >= 4 and i < frames - 4)
		if i == 4:
			map.select_deck(&"ground")
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_write_png("%s/f%04d.png" % [frame_dir, i])
		if i % 4 == 0:
			print("  map frame %d" % i)
	world.queue_free()
	hud.queue_free()
	await get_tree().process_frame


func _wanted(wanted: PackedStringArray, name: String) -> bool:
	return wanted.is_empty() or wanted.has(name)


func _plan_centre(area_id: StringName) -> Vector2:
	for area in FacilityPlan.AREAS:
		if area.id == area_id:
			return area.cells.position * FacilityPlan.M + area.cells.size * FacilityPlan.M * 0.5
	return Vector2.ZERO


func _centre_of(area_id: StringName, origin: Vector3) -> Vector2:
	for area in FacilityPlan.AREAS:
		if area.id == area_id:
			var rect := FacilityPlan.area_rect(area, origin)
			return Vector2(rect.get_center().x - origin.x, rect.get_center().y - origin.z)
	return Vector2.ZERO


func _capture_pause(name: String) -> void:
	Game.select_character(&"killshot")
	get_tree().paused = false
	var level := (load("res://scenes/levels/graybox.tscn") as PackedScene).instantiate()
	add_child(level)
	for i in 24:
		await get_tree().process_frame
	var pause := level.get_node_or_null(^"PauseMenu")
	if pause == null:
		push_warning("pause overlay missing from the level")
		level.queue_free()
		return
	pause.call(&"open")
	await _settle(4)
	if name == "pause_loadout":
		pause.call(&"_open_loadout")
		await _settle(4)
	elif name == "pause_settings":
		pause.call(&"_open_settings")
		await _settle(6)
	await _save("%s/%s.png" % [_dir, name])
	print("  shot %s" % name)
	get_tree().paused = false
	level.queue_free()
	await get_tree().process_frame


# --- Recording -------------------------------------------------------------------

## Records the character select switch: frames go to <out>/frames, then ffmpeg encodes them.
func _record(kind: String, opts: Dictionary) -> void:
	Game.select_character(&"killshot")
	var screen := (load("res://scenes/ui/character_select.tscn") as PackedScene).instantiate()
	add_child(screen)
	await _settle(10)
	var frames := int(opts.get("length", "48"))
	var frame_dir := "%s/frames" % _dir
	DirAccess.make_dir_recursive_absolute(frame_dir)
	for i in 8:
		await get_tree().process_frame
	if kind == "switch":
		screen.call(&"_select", Game.characters[1])
	for i in frames:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_write_png("%s/f%04d.png" % [frame_dir, i])
		if i % 8 == 0:
			print("  frame %d" % i)
	print("  recorded %d frames to %s" % [frames, frame_dir])


# --- Save ------------------------------------------------------------------------

func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	_write_png(path)


func _write_png(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
