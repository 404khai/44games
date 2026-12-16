## Shadow budget smoke suite: the guard on the frame's shadow multiplier.
##
## A shadow-casting light costs a whole extra pass over the world, so the number of casting lights a
## view pays for is the thing that has to stay bounded. This suite instantiates the scenes the player
## actually renders -- the campaign, the opening cinematic, the bay showcase, the island and the
## facility -- runs the census over the report's named views, and fails if the shadow budget would let
## a view pay for more than `ShadowBudget.MAX_CASTING_IN_VIEW` practical shadow maps, or if a scene's
## authored casting count grows past the cap stated in the style guide (docs/style-guide.md §3.2).
##
## Run: godot --headless --path game res://tests/shadow_budget_test.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")

## Authored casting lights a scene may carry, per scene. These are the counts the audit landed on,
## with headroom for a lamp or two in each scene; the runtime budget cuts what a *view* pays for, this
## cap stops the scenes themselves from creeping back to a caster per fixture.
const CAMPAIGN := "res://scenes/levels/campaign.tscn"
## The views whose shadows the look depends on: the other named views are used for numbers only.
const KEPT_VIEWS := ["interior", "combat", "chamber"]

## The scenes the player renders. Every one of them builds the same works (the island and the
## compound), which is why they carry the same order of casters.
const SCENES := [
	"res://scenes/levels/campaign.tscn",
	"res://scenes/cinematic/intro_cinematic.tscn",
	"res://scenes/cinematic/intro_showcase_killshot.tscn",
	"res://scenes/cinematic/intro_showcase_sentinel.tscn",
	"res://levels/island/island_exterior.tscn",
	"res://levels/facility/facility_interior.tscn",
]

## Authored casting lights any one of those scenes may carry. The audit that landed the budget found
## 50 in the campaign and 53 in the opening (the same works plus the drop bay); the ceiling is a
## regression stop, not a design target -- the per-view budget above is what the frame is held to.
const SCENE_CAP := 58

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	_check_atlas()
	# The census reads the flag each light was authored with, so the live runner has to be off: it
	# turns shadows off at runtime and would make this a census of its own last tick.
	var live: Node = get_node_or_null(^"/root/LightBudget")
	if live and live.has_method(&"restore"):
		live.call(&"restore")
	for scene in SCENES:
		await _check_scene(scene, SCENE_CAP)


## The positional shadow atlas has to be big enough for the budget and no bigger: the budget is what
## decides how many maps are in flight, so the atlas is sized off the budget, not off the scene.
func _check_atlas() -> void:
	var size := int(ProjectSettings.get_setting(
			"rendering/lights_and_shadows/positional_shadow/atlas_size"))
	_check(size == ShadowBudget.ATLAS_SIZE,
			"positional shadow atlas is %d, the size the %d-light budget needs (is %d)" % [
				ShadowBudget.ATLAS_SIZE, ShadowBudget.MAX_CASTING_IN_VIEW, size])
	_check(size <= 2048, "positional shadow atlas is no larger than 2048 (%d)" % size)
	_check(ShadowBudget.MAX_CASTING_IN_VIEW >= 2,
			"the budget keeps at least a key and a fill per view (%d)" % ShadowBudget.MAX_CASTING_IN_VIEW)


func _check_scene(path: String, cap: int) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		_check(false, "%s loads" % path)
		return
	var scene := packed.instantiate()
	add_child(scene)
	for i in 6:
		await get_tree().process_frame
	var rows := LightCensus.scan(scene)
	var totals := LightCensus.totals(rows)
	_check(totals["casting"] <= cap, "%s carries %d casting lights (cap %d)" % [
			path.get_file(), totals["casting"], cap])
	var hooks: Dictionary = scene.get("hooks") if scene.get("hooks") != null else {}
	var views := 0
	for view in LightCensus.VIEWS:
		var place := LightCensus.place(view, hooks)
		if place.is_empty():
			continue
		views += 1
		var eye: Vector3 = place["eye"]
		var chosen := ShadowBudget.select(rows, eye, [] as Array[Light3D])
		var planes := LightCensus.frustum_planes(eye, place["look"], LightCensus.FOV,
				LightCensus.ASPECT)
		var paying := 0
		for light in chosen:
			if LightCensus.sphere_in_frustum(planes, light.global_position,
					_range_of(light)):
				paying += 1
		var authored := LightCensus.in_view(rows, eye, place["look"])
		_check(paying <= ShadowBudget.MAX_CASTING_IN_VIEW,
				"%s %s pays for %d shadow maps (budget %d, authored %d)" % [
					path.get_file(), view["name"], paying, ShadowBudget.MAX_CASTING_IN_VIEW,
					authored["casting"]])
		# A view of a lit room keeps at least one casting practical: a budget that bought its numbers
		# by turning every shadow off would pass the count above and lose the look.
		if path == CAMPAIGN and authored["casting"] > 0 and view["name"] in KEPT_VIEWS:
			_check(paying >= 1, "%s %s keeps a casting practical" % [
					path.get_file(), view["name"]])
	_check(views == 0 or views == LightCensus.VIEWS.size(),
			"%s answers every named view (%d of %d)" % [
				path.get_file(), views, LightCensus.VIEWS.size()])
	scene.queue_free()
	await get_tree().process_frame


func _range_of(light: Light3D) -> float:
	if light is SpotLight3D:
		return (light as SpotLight3D).spot_range
	if light is OmniLight3D:
		return (light as OmniLight3D).omni_range
	return 600.0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("  pass  %s" % label)
	else:
		failures.append(label)
		print("  FAIL  %s" % label)


func _report() -> void:
	print("checks: %d, failed: %d" % [checks, failures.size()])
	if failures.is_empty():
		print("SHADOW BUDGET: ALL GREEN")
		get_tree().quit(0)
	else:
		for failure in failures:
			print("  FAIL  %s" % failure)
		print("SHADOW BUDGET: FAILED")
		get_tree().quit(1)
