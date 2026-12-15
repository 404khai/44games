## Vegetation interaction suite: the proof that grass reacts to movers and that walking through it
## sounds and behaves like walking through vegetation.
##
## Run: tests/run_smoke_tests.sh   (or godot --headless --path game res://tests/vegetation_test.tscn)
##
## It drives the real `grass_lab.tscn` stand with the real controller and checks, in order:
##   * the stand builds and registers with the shared displacement buffer;
##   * the runner, a WARDEN and the dropship's wash all register as movers, and the count stays in
##     budget;
##   * the buffer that reaches the shader updates as the runner moves, tracks their position, and
##     produces a parting push at their feet and nothing far from them;
##   * the wash's reach falls off with altitude;
##   * the surface resolver answers per stand (grass, leaf litter) and, on the island, water, mud and
##     gravel where the old resolver only ever said "soil";
##   * the right footstep event fires per surface, and contact ambience and the landing event join it;
##   * concealment is real: a crouched runner in grass is harder to see and quieter than one on open
##     ground, and the perception hooks read it.
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const LAB := "res://scenes/test/grass_lab.tscn"

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0
var lab: Node3D
var runner: ThirdPersonCharacter
var played: Array[Dictionary] = []


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	Audio.event_played.connect(_on_played)
	await _build_suite()
	await _mover_suite()
	await _buffer_suite()
	await _wash_suite()
	await _surface_suite()
	await _footstep_suite()
	await _contact_suite()
	await _stealth_suite()
	await _island_ground_suite()
	await _budget_suite()
	if lab != null:
		lab.queue_free()
		await get_tree().process_frame


func _on_played(event: StringName, at: Vector3) -> void:
	played.append({"event": String(event), "at": at})


func _saw_event(pattern: String) -> bool:
	for entry in played:
		if String(entry["event"]).begins_with(pattern):
			return true
	return false


# --- the stand ---------------------------------------------------------------------------------

func _build_suite() -> void:
	lab = (load(LAB) as PackedScene).instantiate()
	add_child(lab)
	for i in 20:
		await get_tree().physics_frame
	runner = lab.get(&"player") as ThirdPersonCharacter
	_check(runner != null, "the lab spawns the runner")
	_check(int(lab.get(&"clump_count")) > 300, "the lab plants the island's own grass (%d clumps)" % int(lab.get(&"clump_count")))
	_check(Vegetation.registered_materials >= 3,
		"foliage materials joined the interaction buffer (%d)" % Vegetation.registered_materials)
	_check(Vegetation.covered_cells > 100,
		"the stand registered a coverage map (%d cells)" % Vegetation.covered_cells)
	var material: ShaderMaterial = Vegetation._materials[0]
	_check(int(material.get_shader_parameter("mover_count")) == Vegetation.mover_count,
		"the shader material carries this frame's mover count")
	var positions: PackedVector4Array = material.get_shader_parameter("mover_pos")
	_check(positions.size() == Vegetation.MAX_SAMPLES,
		"the shader receives the full budget of samples (%d)" % positions.size())


func _mover_suite() -> void:
	lab.place_runner(Vector3(0.0, 0.2, 2.0), 0.0)
	for i in 8:
		await get_tree().physics_frame
	var count := Vegetation.mover_count
	_check(count >= 2, "the runner and the WARDEN both register as movers (%d samples)" % count)
	_check(count <= Vegetation.MAX_SAMPLES, "samples stay inside the 12-sample budget (%d)" % count)
	var heads: PackedVector4Array = Vegetation.mover_positions
	var found_runner := false
	for i in count:
		if Vector2(heads[i].x, heads[i].y).distance_to(Vector2(runner.global_position.x,
				runner.global_position.z)) < 0.6:
			found_runner = true
	_check(found_runner, "one of the samples sits on the runner")
	lab.place_runner(Vector3(-3.0, 0.2, 4.0), 0.0)
	var seen := {}
	Input.action_press(&"move_forward")
	for i in 20:
		await get_tree().physics_frame
		var nearest := _runner_sample()
		if nearest != Vector4.ZERO:
			seen[nearest] = true
	Input.action_release(&"move_forward")
	_check(seen.size() > 3, "the buffer changes as the runner moves (%d distinct head samples)"
		% seen.size())


## The sample that belongs to the runner (the wash outranks it in the buffer, so index 0 is not it).
func _runner_sample() -> Vector4:
	var best := Vector4.ZERO
	var best_distance := 1.0
	for i in Vegetation.mover_count:
		var head: Vector4 = Vegetation.mover_positions[i]
		var distance := Vector2(head.x, head.y).distance_to(
			Vector2(runner.global_position.x, runner.global_position.z))
		if distance < best_distance:
			best_distance = distance
			best = head
	return best


# --- displacement ------------------------------------------------------------------------------

func _buffer_suite() -> void:
	lab.place_runner(Vector3(0.0, 0.2, 1.0), 0.0)
	for i in 10:
		await get_tree().physics_frame
	var feet := runner.global_position
	# the wash is a legitimate mover but it is not the one under test here
	var wash_node: Node3D = lab.get(&"wash") as Node3D
	var wash_home := wash_node.global_position
	wash_node.global_position = Vector3(0.0, 60.0, 0.0)
	for i in 10:
		await get_tree().physics_frame
	var push := Vegetation.sample_push_at(Vector3(feet.x + 0.55, 0.0, feet.z))
	_check(push.length() > 0.02, "grass beside the runner is being pushed (%.3f m)" % push.length())
	var far := Vegetation.sample_push_at(Vector3(feet.x, 0.0, feet.z - 40.0))
	_check(far.length() < 0.001, "grass 40 m away is untouched by the runner")
	_check(push.x > 0.01 and absf(push.y) < push.x,
		"blades beside the runner are pushed away from him, not towards him (%.3f, %.3f)"
		% [push.x, push.y])
	wash_node.global_position = wash_home
	# The push has to survive the trip into instance space: every clump carries its own random yaw,
	# so a rotation applied twice would bend each one a different way.
	var worst := 0.0
	for yaw in [0.0, 0.4, 1.57, 2.4, 4.1]:
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * 1.3)
		var back := Vegetation.displaced_world(Vector3(1.0, 0.0, 0.0), basis)
		worst = maxf(worst, rad_to_deg(back.angle_to(Vector3(1.0, 0.0, 0.0))))
	_check(worst < 1.0, "a clump's yaw does not rotate the push (worst %.2f deg)" % worst)
	# Walking must bend more than crouching: the same lane, different gait, measured the same way.
	var walk_push := await _push_while(&"walk")
	var sprint_push := await _push_while(&"sprint")
	var crouch_push := await _push_while(&"crouch")
	_check(sprint_push > walk_push, "sprint bends grass harder than a walk (%.3f > %.3f m)"
		% [sprint_push, walk_push])
	_check(walk_push > crouch_push, "a walk bends grass harder than a crouch (%.3f > %.3f m)"
		% [walk_push, crouch_push])
	_check(!is_equal_approx(await _settle_after_walk(), 0.0),
		"the stand keeps a wake that decays after the runner passes")


## Cross the same 3 m of stand at a given gait and report the peak push beside the runner.
func _push_while(gait: StringName) -> float:
	lab.place_runner(Vector3(0.0, 0.2, 4.0), 0.0)
	for i in 6:
		await get_tree().physics_frame
	if gait == &"crouch":
		runner.is_crouching = true
	elif gait == &"sprint":
		Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	var peak := 0.0
	for i in 45:
		await get_tree().physics_frame
		var feet: Vector3 = runner.global_position
		peak = maxf(peak, Vegetation.sample_push_at(Vector3(feet.x, 0.0, feet.z + 0.7)).length())
	Input.action_release(&"move_forward")
	if gait == &"crouch":
		runner.is_crouching = false
	elif gait == &"sprint":
		Input.action_release(&"sprint")
	for i in 6:
		await get_tree().physics_frame
	return peak


func _settle_after_walk() -> float:
	lab.place_runner(Vector3(0.0, 0.2, 5.0), 0.0)
	for i in 4:
		await get_tree().physics_frame
	var probe := Vector3(0.0, 0.0, 2.6)
	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	for i in 90:
		await get_tree().physics_frame
		if runner.global_position.z < probe.z - 0.9:
			break
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	var first := Vegetation.sample_push_at(probe).length()
	for i in 45:
		await get_tree().physics_frame
	var later := Vegetation.sample_push_at(probe).length()
	_check(first > 0.01 and later < first * 0.8,
		"the wake left behind a sprint settles once the body has gone (%.3f -> %.3f m)"
		% [first, later])
	return later


# --- the wash ----------------------------------------------------------------------------------

func _wash_suite() -> void:
	var wash: Node3D = lab.get(&"wash") as Node3D
	lab.place_runner(Vector3(12.0, 0.2, 12.0), 0.0)
	wash.global_position = Vector3(0.0, 1.2, 0.0)
	for i in 14:
		await get_tree().physics_frame
	var low := Vegetation.sample_push_at(Vector3(0.6, 0.0, 0.0)).length()
	wash.global_position = Vector3(0.0, 34.0, 0.0)
	for i in 20:
		await get_tree().physics_frame
	var high := Vegetation.sample_push_at(Vector3(0.6, 0.0, 0.0)).length()
	_check(low > 0.02, "the dropship's wash bends the canopy when it is low (%.3f m)" % low)
	_check(high < low * 0.35, "and lets it go once it climbs (%.3f -> %.3f m)" % [low, high])
	wash.global_position = Vector3(6.0, 5.5, 1.0)


# --- surfaces ----------------------------------------------------------------------------------

func _surface_suite() -> void:
	var in_grass := Vegetation.surface_hint(Vector3(0.0, 0.0, 0.0))
	_check(in_grass == &"grass", "the middle of the stand resolves as grass (%s)" % in_grass)
	var litter := Vegetation.surface_hint(Vector3(-19.0, 0.0, -12.0))
	_check(litter == &"leaf", "under an umbrella pine resolves as leaf litter (%s)" % litter)
	var off_stand := Vegetation.surface_hint(Vector3(0.0, 0.0, 30.0))
	_check(off_stand == &"", "open ground makes no vegetation claim (%s)" % off_stand)
	_check(Audio.has_event(&"contact.grass_brush"), "the catalogue carries the contact events")


func _footstep_suite() -> void:
	played.clear()
	for surface in ["grass", "leaf", "gravel", "water", "mud"]:
		for actor in ["killshot", "sentinel"]:
			var event := StringName("footstep.%s.%s" % [actor, surface])
			_check(Audio.has_event(event), "catalogue has %s" % event)
	for surface in ["grass", "leaf", "mud"]:
		for actor in ["scout", "gunner", "marksman", "officer"]:
			var event := StringName("footstep.%s.%s" % [actor, surface])
			_check(Audio.has_event(event), "catalogue has %s" % event)
	lab.place_runner(Vector3(0.0, 0.2, 0.0), 0.0)
	await get_tree().physics_frame
	var feet: Vector3 = runner.global_position
	Audio.play_footstep(&"killshot", Vegetation.surface_hint(feet), feet)
	_check(_saw_event("footstep.killshot.grass"), "a step in the stand plays the grass footstep")
	played.clear()
	Audio.play_footstep(&"killshot", &"leaf", feet)
	_check(_saw_event("footstep.killshot.leaf"), "leaf litter plays its own footstep")
	# Walking the stand for a couple of seconds must produce real footfalls on the vegetation
	# surface, not on soil: this is the wiring the brief asks for.
	played.clear()
	lab.place_runner(Vector3(0.0, 0.2, 5.5), 0.0)
	Input.action_press(&"move_forward")
	for i in 120:
		await get_tree().physics_frame
	Input.action_release(&"move_forward")
	_check(_saw_event("footstep.killshot.grass"),
		"walking through the stand fires grass footsteps (%d events)" % played.size())
	_check(not _saw_event("footstep.killshot.soil"),
		"and not the soil fallback while inside the stand")


func _contact_suite() -> void:
	played.clear()
	var at := Vector3(0.0, 0.0, 0.0)
	for i in 24:
		AudioBridge.contact_ambience(at, &"grass")
	var grass_contacts := 0
	for entry in played:
		if String(entry["event"]).begins_with("contact.grass_brush"):
			grass_contacts += 1
	_check(grass_contacts > 0, "a coat brushing tall grass is heard (%d)" % grass_contacts)
	played.clear()
	var shrub := Vector3(-16.0, 0.0, -14.5)
	for i in 24:
		AudioBridge.contact_ambience(shrub, &"leaf")
	_check(_saw_event("contact.twig_snap") or _saw_event("contact.bush_light"),
		"leaf litter and shrubs make contact noise (twig or bush)")
	played.clear()
	lab.place_runner(Vector3(0.0, 0.2, 0.5), 0.0)
	for i in 8:
		await get_tree().physics_frame
	AudioBridge.call(&"_on_landed", 6.0)
	_check(_saw_event("movement.land_vegetation"),
		"landing inside a stand plays the vegetation landing, not the ground one")


# --- stealth -----------------------------------------------------------------------------------

func _stealth_suite() -> void:
	var in_grass := Vegetation.concealment_at(Vector3(0.0, 0.0, 0.0), true, 0.0)
	var standing := Vegetation.concealment_at(Vector3(0.0, 0.0, 0.0), false, 0.0)
	var sprinting := Vegetation.concealment_at(Vector3(0.0, 0.0, 0.0), false, 6.0)
	var open := Vegetation.concealment_at(Vector3(0.0, 0.0, 30.0), true, 0.0)
	_check(in_grass > 0.4, "crouching in tall grass conceals (%.2f)" % in_grass)
	_check(standing < in_grass, "standing in it conceals less than crouching (%.2f)" % standing)
	_check(sprinting < standing, "sprinting through it conceals less again (%.2f)" % sprinting)
	_check(open == 0.0, "open ground conceals nothing")
	var quiet := Vegetation.noise_at(Vector3(0.0, 0.0, 0.0), true, 3.0)
	var loud := Vegetation.noise_at(Vector3(0.0, 0.0, 30.0), true, 3.0)
	_check(quiet < loud, "foliage muffles the body inside it (%.2f < %.2f)" % [quiet, loud])
	lab.place_runner(Vector3(0.0, 0.2, 0.0), 0.0)
	runner.is_crouching = true
	await get_tree().physics_frame
	_check(runner.stealth_concealment() > 0.3,
		"the runner reports concealment to the perception hook (%.2f)"
		% runner.stealth_concealment())
	# Perception: the same body, same place, is noticed slower inside the stand than outside it.
	var perception := EnemyPerception.new()
	var agent := Node3D.new()
	add_child(agent)
	agent.global_position = Vector3(0.0, 0.0, -6.0)
	agent.rotation.y = PI
	var seen_inside := _exposure(perception, agent, runner)
	lab.place_runner(Vector3(0.0, 0.2, 30.0), 0.0)
	await get_tree().physics_frame
	var seen_outside := _exposure(perception, agent, runner)
	_check(seen_inside < seen_outside, "tall grass cuts how fast the runner is seen (%.2f < %.2f)"
		% [seen_inside, seen_outside])
	agent.queue_free()
	perception.free()
	runner.is_crouching = false


func _exposure(perception: EnemyPerception, agent: Node3D, target: Node3D) -> float:
	perception.state = StealthState.State.UNAWARE
	perception.view_distance = 40.0
	perception.view_angle_degrees = 120.0
	return perception._visibility(agent, target)


# --- the island's own ground ------------------------------------------------------------------

## Water, mud and gravel exist on the island, not in the lab: this builds the real terrain and asks
## the same resolver the footsteps use. Runs last because it replaces the field's world.
func _island_ground_suite() -> void:
	var terrain := IslandTerrain.new()
	terrain.name = "ProbeTerrain"
	add_child(terrain)
	await get_tree().process_frame
	Vegetation.begin_world(terrain)
	var pad: Dictionary = terrain.layout.get("facility_pad", {})
	if not pad.is_empty():
		var centre: Array = pad["center"]
		var at := Vector3(float(centre[0]), terrain.height_at(float(centre[0]), float(centre[1])),
			float(centre[1]))
		_check(Vegetation.ground_at(at) == &"gravel", "the facility pad resolves as gravel")
	var water := Vector3.ZERO
	for x in range(-380, 380, 12):
		for z in range(-380, 380, 12):
			if not terrain.is_inside(float(x), float(z)):
				continue
			if terrain.height_at(float(x), float(z)) < IslandTerrain.SEA_LEVEL - 0.4:
				water = Vector3(float(x), terrain.height_at(float(x), float(z)), float(z))
				break
		if water != Vector3.ZERO:
			break
	var pad_height := 0.0
	if not pad.is_empty():
		var centre: Array = pad["center"]
		pad_height = terrain.height_at(float(centre[0]), float(centre[1]))
		_check(Vegetation.ground_at(Vector3(float(centre[0]), pad_height + 3.0,
				float(centre[1]))) == &"",
			"a facility floor above the pad is not the island's gravel")
	_check(water != Vector3.ZERO, "the island has open water to test against")
	if water != Vector3.ZERO:
		_check(Vegetation.ground_at(water) == &"water", "open water resolves as water")
		var mud := Vector3.ZERO
		for x in range(-380, 380, 4):
			for z in range(-380, 380, 4):
				var h := terrain.height_at(float(x), float(z))
				if h > IslandTerrain.SEA_LEVEL + 0.05 and h < IslandTerrain.SEA_LEVEL + 0.5:
					mud = Vector3(float(x), h, float(z))
					break
			if mud != Vector3.ZERO:
				break
		_check(mud != Vector3.ZERO, "the island has a waterline to test against")
		if mud != Vector3.ZERO:
			_check(Vegetation.ground_at(mud) == &"mud", "the waterline resolves as mud (%s)"
				% Vegetation.ground_at(mud))
	terrain.queue_free()
	await get_tree().process_frame


# --- cost --------------------------------------------------------------------------------------

func _budget_suite() -> void:
	_check(Vegetation.MAX_MOVERS * 2 == Vegetation.MAX_SAMPLES,
		"the budget is 6 movers as 12 samples (%d/%d)"
		% [Vegetation.MAX_MOVERS, Vegetation.MAX_SAMPLES])
	var worst := 0.0
	for i in 20:
		await get_tree().physics_frame
		worst = maxf(worst, Vegetation.last_upload_msec)
	_check(worst < 3.0, "one frame of mover sampling + upload costs %.2f ms" % worst)
	print("  buffer: %d samples, %.2f ms worst frame, %d covered cells, %d materials" % [
		Vegetation.mover_count, worst, Vegetation.covered_cells, Vegetation.registered_materials])


# --- reporting ---------------------------------------------------------------------------------

func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("  pass  %s" % label)
		return
	failures.append(label)
	print("  FAIL  %s" % label)


func _report() -> void:
	print("")
	for failure in failures:
		print("  FAIL  %s" % failure)
	for error in capture.errors:
		print("  ERROR   " + error)
	for warning in capture.warnings:
		print("  WARNING " + warning)
	var ok := failures.is_empty() and capture.errors.is_empty() and capture.warnings.is_empty()
	print("checks: %d  failures: %d  errors: %d  warnings: %d"
		% [checks, failures.size(), capture.errors.size(), capture.warnings.size()])
	print("VEGETATION TESTS %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)
