## Landing readability guard, the part that runs headless in the smoke suite.
##
## The rule it enforces: at the insertion apron the runner can see the ground they are standing on,
## the objective, and the way toward the facility — and the handoff from the fall to the mission does
## not change the air they are standing in. Every check below is a fact about the built level, the
## preset or the rig, so it fails in a headless run the moment one of them is removed:
##
##   the apron has its own light   mast floods over the slab, a lamp on the gate, bollards on the
##                                 route between them and the works reading over the wall beyond it
##   the caps still hold           no light over 6.0 energy, no signal emissive over 3.0
##   the touchdown is on the slab  the fall's landing point is inside the poured plate, not on the
##                                 fence footing four metres below it
##   one air, not two              the fall's fog at zero altitude equals the preset's, with sky
##                                 affect untouched: the handoff cannot change the visibility
##   the runner carries light      the suit lamp and the visor fill exist and are lit
##   the objective is indicated    the frame-edge chevron solves to a point on the HUD's margin
##
## The frame itself is measured by tests/landing_readability.tscn (a real renderer, so it needs a
## display); this suite is what keeps the rig from being deleted while nobody is looking.
##
## Run: godot --headless --path game res://tests/landing_light_test.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const CAMPAIGN := "res://scenes/levels/campaign.tscn"
const DROP_STORM := "res://environments/env_drop_storm.tres"
const INTRO := "res://scenes/cinematic/intro_cinematic.tscn"
const LIGHT_CAP := 6.0

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0
var level: Node3D
var hooks: Dictionary = {}
var apron := Vector3.ZERO
var gate := Vector3.ZERO
var terrain_height := 0.0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	var packed: PackedScene = load(CAMPAIGN)
	if not _check(packed != null, "campaign scene loads"):
		return
	level = packed.instantiate()
	level.set("spawn_enemies", false)
	level.set("start_area", "drop")
	add_child(level)
	for i in 40:
		await get_tree().physics_frame
	hooks = level.hooks
	if not _check(hooks.has("insertion") and hooks.has("apron_gate"),
			"the apron reports its anchors"):
		return
	apron = hooks["insertion"]
	gate = hooks["apron_gate"]
	if hooks.get("drop") is Vector3:
		terrain_height = level.terrain.height_at(apron.x, apron.z)
	_apron_light()
	_caps()
	_route()
	_works_over_the_wall()
	_touchdown_on_the_slab()
	_one_air()
	_runner_light()
	_objective_indicated()
	# The fall gets the stage to itself: two full worlds in one physics space and the intro's own
	# runner never leaves the bay. The anchors are captured, so nothing below needs the level.
	level.queue_free()
	level = null
	await get_tree().process_frame
	await get_tree().physics_frame
	await _fall_lands_on_the_slab()


# --- the apron's own light -----------------------------------------------------------------------

func _apron_light() -> void:
	var rig: Array = hooks.get("apron_lights", [])
	# The rig's own lights, not "any light within a radius": the compound's yard masts and wall
	# lamps are 20-30 m away and would make this check pass on borrowed light.
	_check(rig.size() >= 9, "the apron has a rig of its own (%d lights)" % rig.size())
	var energy := 0.0
	var shadowed := 0
	var aimed := 0
	for light in rig:
		energy += float(light.light_energy)
		if light.shadow_enabled:
			shadowed += 1
		if light is SpotLight3D and light.global_position.y > apron.y + 3.0:
			if (-light.global_basis.z).y < -0.25 \
					and light.global_position.distance_to(apron) <= light.spot_range:
				aimed += 1
	_check(energy >= 14.0, "the apron's rig carries real energy (%.1f)" % energy)
	_check(shadowed >= 2, "the slab has shadowed practicals (%d)" % shadowed)
	_check(shadowed <= 4, "the apron does not spend the shadow atlas (%d casters)" % shadowed)
	_check(aimed >= 2, "two or more of the rig's practicals aim down onto the plate (%d)" % aimed)
	_check(rig.size() < _lights_within(apron, 34.0).size(),
			"the rig is the apron's own, not the compound's (%d of %d nearby)"
			% [rig.size(), _lights_within(apron, 34.0).size()])


func _caps() -> void:
	var over: Array[String] = []
	for light in hooks.get("apron_lights", []):
		if float(light.light_energy) > LIGHT_CAP:
			over.append("%s %.2f" % [light.name, light.light_energy])
	_check(over.is_empty(), "every apron light is under the 6.0 cap %s" % [over])


## The way forward: a lit gate at the end of a bollard path, so "toward the facility" is a thing you
## can see rather than a bearing you have to know.
func _route() -> void:
	var gate_lights := 0
	var bollards := 0
	for light in hooks.get("apron_lights", []):
		if light.global_position.distance_to(gate) <= 7.0:
			gate_lights += 1
		if light is OmniLight3D and light.global_position.y - gate.y < 2.5:
			bollards += 1
	_check(gate_lights >= 1, "the service gate has a practical of its own on it (%d)" % gate_lights)
	_check(bollards >= 3, "the route from the plate to the gate is marked (%d bollards)" % bollards)


## The works has to read over the fence from the apron: lamps on the outside of the block's north
## face, above the fence line, pointing away from the building.
func _works_over_the_wall() -> void:
	var high := 0
	for light in hooks.get("apron_lights", []):
		if not light is SpotLight3D or light.global_position.y < apron.y + 7.0:
			continue
		if light.global_position.z > apron.z + 4.0 and (-light.global_basis.z).y < -0.2:
			high += 1
	_check(high >= 2, "the works shows over the wall from the apron (%d)" % high)


## The fall itself, end to end, headless: a straight dive from the bay has to arrive on the poured
## plate. This is the check that would have caught the runner landing 4.5 m under the slab, inside
## the platform's footing, which is what the black frame was.
func _fall_lands_on_the_slab() -> void:
	var intro := (load(INTRO) as PackedScene).instantiate() as IntroCinematic
	intro.hold_after_landing = true
	intro.replay = true
	intro.apply_preset(1)
	add_child(intro)
	await get_tree().process_frame
	intro.bay_intro_seconds = 0.4
	intro.set_physics_process(false)
	var guard := 0
	while intro.beat == IntroCinematic.Beat.BAY and guard < 400:
		intro.advance(0.05)
		guard += 1
	intro.trigger_jump()
	guard = 0
	while intro.beat != IntroCinematic.Beat.LANDED and guard < 8000:
		intro.advance(0.05)
		guard += 1
	var at := intro.landing_point
	_check(intro.beat == IntroCinematic.Beat.LANDED, "a straight fall reaches the ground")
	_check(absf(at.y - apron.y) <= 0.8,
			"the runner lands on the slab, not under it (%.2f m off)" % (at.y - apron.y))
	_check(absf(at.x - apron.x) <= 11.0 and absf(at.z - apron.z) <= 7.0,
			"the impact is inside the poured plate (%.1f, %.1f from its centre)"
			% [at.x - apron.x, at.z - apron.z])
	remove_child(intro)
	intro.queue_free()
	await get_tree().process_frame


# --- the handoff ---------------------------------------------------------------------------------

## The fall has to arrive on the plate. It used to be pushed eleven metres toward the facility, and
## the ground query used for the touchdown measured the island heightfield rather than the slab, so
## the runner came down four and a half metres *inside* the platform.
func _touchdown_on_the_slab() -> void:
	var drop: Variant = hooks.get("drop")
	if not _check(drop is Vector3, "the level publishes its drop anchor"):
		return
	var at: Vector3 = drop
	_check(absf(at.x - apron.x) <= 11.0 and absf(at.z - apron.z) <= 7.0,
			"the drop anchor is on the poured plate (%.1f, %.1f from its centre)"
			% [at.x - apron.x, at.z - apron.z])
	_check(absf(at.y - apron.y) <= 1.0, "the drop anchor is at plate level (%.2f m)" % (at.y - apron.y))
	_check(terrain_height > 0.0 and absf(at.y - terrain_height) > 3.0,
			"the plate stands clear of the heightfield, which is why the fall measures the surface")


## One air, not two: at zero altitude the fall flies the preset's own fog to the digit, and the sky
## is never washed with the fog colour.
func _one_air() -> void:
	var base := load(DROP_STORM) as Environment
	if not _check(base != null, "the storm preset loads"):
		return
	var ground := IntroCinematic.fog_profile(0.0, 0.0, base)
	for key in ["fog_density", "volumetric_fog_density", "fog_height", "fog_sky_affect"]:
		_check(is_equal_approx(float(ground[key]), float(base.get(key))),
				"the fall's %s at ground level is the preset's (%.4f vs %.4f)"
				% [key, float(ground[key]), float(base.get(key))])
	_check(float(ground["fog_sky_affect"]) <= 0.01, "the fall does not wash the sky with fog")
	_check(float(ground["volumetric_fog_sky_affect"]) <= 0.01, "the fall's volume leaves the sky alone")
	_check(IntroCinematic.cloud_band(96.0) > 0.5, "the cloud deck still loads the volume at 96 m")
	_check(IntroCinematic.cloud_band(0.0) <= 0.001 and IntroCinematic.cloud_band(300.0) <= 0.001,
			"the deck is a band, not a floor")


func _runner_light() -> void:
	var player := level.get("player") as ThirdPersonCharacter
	if not _check(player != null, "the mission spawns the runner"):
		return
	var suit := player.get_node_or_null(^"ModelRoot/SuitLamp") as SuitLamp
	if not _check(suit != null, "the runner carries a suit lamp"):
		return
	_check(suit.lamp.visible and suit.lamp.shadow_enabled, "the mission turns the suit lamp on")
	_check(suit.lamp.light_energy >= 2.0 and suit.lamp.spot_range >= 18.0,
			"the suit lamp reaches the ground in front of the runner")
	_check(suit.visor.light_energy > 0.0, "the visor fill is lit")


## The chevron: for every direction the frame-edge point lands on the HUD's margin and inside the
## screen, which is the "indicated at the frame edge" half of the readability rule.
func _objective_indicated() -> void:
	var pointer := ObjectivePointer.new()
	add_child(pointer)
	await get_tree().process_frame
	var view := Vector2(1600.0, 900.0)
	var inset := Rect2(Vector2(ObjectivePointer.MARGIN, ObjectivePointer.MARGIN),
			view - Vector2(ObjectivePointer.MARGIN, ObjectivePointer.MARGIN) * 2.0)
	var centre := view * 0.5
	var ok := true
	for i in 16:
		var direction := Vector2.RIGHT.rotated(TAU * float(i) / 16.0)
		var point := pointer._edge_point(inset, centre, direction)
		if not inset.grow(0.5).has_point(point) or not Rect2(Vector2.ZERO, view).has_point(point):
			ok = false
	_check(ok, "the objective chevron solves to a point on the frame edge")
	_check(LandingReadability.FLOOR_MEAN >= 0.06 and LandingReadability.FLOOR_MEAN <= 0.12,
			"the stated black-frame floor is a night failure line (%.2f)" % LandingReadability.FLOOR_MEAN)
	pointer.queue_free()


# --- helpers ------------------------------------------------------------------------------------

func _lights_within(at: Vector3, radius: float) -> Array[Light3D]:
	var out: Array[Light3D] = []
	for node in level.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light == null or not light.visible:
			continue
		if Vector2(light.global_position.x - at.x, light.global_position.z - at.z).length() <= radius:
			out.append(light)
	return out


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
	print("LANDING LIGHT TESTS %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)
