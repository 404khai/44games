## Structure kit smoke tests: every showcase loads and runs clean, the kits and their tables agree,
## every door has a pivot and swings, every luminaire is its own node with a light, the electricity
## feature actually arcs, and the runner can stand and walk on each level's geometry.
##
## Run: Godot --headless --path game res://levels/tests/structures_smoke.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")

const LEVELS := {
	"oil": "res://levels/structures/oil_platform.tscn",
	"derelict": "res://levels/structures/derelict_tower.tscn",
	"facility": "res://levels/structures/facility_tower.tscn",
	"future": "res://levels/structures/future_structures.tscn",
}
const KIT_PIECES := {
	"oil": 30,
	"derelict": 26,
	"facility": 30,
	"future": 22,
	"electric": 6,
}

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	_kit_tables()
	await _kit_meshes()
	for kit in LEVELS:
		await _level_checks(kit, LEVELS[kit])
	_spark_props()


# --- kit data ------------------------------------------------------------------------------------

func _kit_tables() -> void:
	for kit in StructureKit.KITS:
		var table: Dictionary = StructureKit.COLLIDERS.get(kit, {})
		_check(not table.is_empty(), "%s kit has a collider table" % kit)
		var info := StructureKit.info(kit)
		_check(float(info["module"]) >= 2.0 and float(info["level"]) >= 3.0,
				"%s grid is real scale (%s m module, %s m level)" % [kit, info["module"], info["level"]])
	for kit in ["oil", "derelict", "facility", "future"]:
		var counts := {"dynamic": 0, "static": 0}
		for name in StructureKit.piece_names(kit):
			if StructureKit.is_dynamic(name):
				counts["dynamic"] += 1
			else:
				counts["static"] += 1
		_check(counts["static"] > 15, "%s kit has %d static pieces" % [kit, counts["static"]])
		var doors := 0
		var lights := 0
		for name in StructureKit.piece_names(kit):
			if name.begins_with("door_leaf"):
				doors += 1
			elif name.begins_with("light_"):
				lights += 1
		_check(doors >= 1, "%s kit ships %d door leaves" % [kit, doors])
		_check(lights >= 2, "%s kit ships %d luminaire pieces" % [kit, lights])


func _kit_meshes() -> void:
	for kit in StructureKit.KITS:
		var meshes := StructureKit.meshes(kit)
		_check(meshes.size() >= int(KIT_PIECES.get(kit, 1)),
				"%s kit exported %d pieces (>= %d)" % [kit, meshes.size(), KIT_PIECES.get(kit, 1)])
		# Every table key must exist in the GLB, and every static piece must have colliders.
		var table: Dictionary = StructureKit.COLLIDERS.get(kit, {})
		var missing_in_glb: Array[String] = []
		for key in table:
			if not meshes.has(key):
				missing_in_glb.append(String(key))
		_check(missing_in_glb.is_empty(),
				"%s collider table names only real pieces %s" % [kit, missing_in_glb])
		var missing_colliders: Array[String] = []
		for name in meshes:
			if StructureKit.is_dynamic(name):
				if name.begins_with("door_leaf") and StructureKit.colliders(kit, name).is_empty():
					missing_colliders.append(String(name))
				continue
			if StructureKit.STEP_PIECES.has(String(name)):
				continue
			if StructureKit.colliders(kit, name).is_empty():
				missing_colliders.append(String(name))
		_check(missing_colliders.is_empty(),
				"%s every static piece has a collider %s" % [kit, missing_colliders])
		# The decals are imported and non-empty: the graphics are part of the kit, not a bonus.
		var decals := 0
		for file in DirAccess.get_files_at("res://assets/environment/structures/decals"):
			if file.ends_with(".png"):
				decals += 1
		_check(decals >= 12, "structure decals on disk: %d" % decals)


# --- levels --------------------------------------------------------------------------------------

func _level_checks(kit: String, path: String) -> void:
	var before := capture.snapshot()
	var packed: PackedScene = load(path)
	if not _check(packed != null, "load showcase " + path):
		return
	var scene := packed.instantiate() as StructureShowcase
	scene.spawn_player = false
	add_child(scene)
	for i in 20:
		await get_tree().process_frame
	var after := capture.snapshot()
	_check(after == before, "%s showcase runs clean" % kit)
	var builder := scene.builder
	_check(builder != null, "%s showcase built a structure" % kit)
	var static_surfaces := 0
	var triangles := 0
	if builder:
		var merged := builder.meshes_root.get_children()
		_check(merged.size() >= 1, "%s geometry merged into %d chunks" % [kit, merged.size()])
		for node in merged:
			var mi := node as MeshInstance3D
			if mi and mi.mesh:
				static_surfaces += mi.mesh.get_surface_count()
				for s in mi.mesh.get_surface_count():
					var arrays := mi.mesh.surface_get_arrays(s)
					if arrays.size() > 0 and arrays[Mesh.ARRAY_VERTEX] != null:
						triangles += int(arrays[Mesh.ARRAY_VERTEX].size() / 3.0)
		_check(static_surfaces <= 40, "%s merges to %d surfaces (draw calls)" % [kit, static_surfaces])
		_check(triangles < 400000, "%s geometry is %d triangles" % [kit, triangles])
		_check(builder.body.get_child_count() > 10,
				"%s collision has %d shapes" % [kit, builder.body.get_child_count()])
	# Doors: every pivot exists and swings without falling apart.
	var pivots := _find_prefixed(scene, "Door_Pivot")
	_check(pivots.size() >= 1, "%s has %d door pivots" % [kit, pivots.size()])
	for pivot in pivots:
		var leaf := pivot.get_child(0) as Node3D
		_check(leaf != null and leaf is MeshInstance3D, "%s door pivot holds a leaf mesh" % kit)
	var doors := _find_type(scene, "StructureDoor") as Array
	_check(doors.size() == pivots.size(), "%s every door pivot has its logic (%d/%d)"
			% [kit, doors.size(), pivots.size()])
	if doors.size() > 0:
		# A door must stand at its hinge, or the trigger radius is measured from the level origin.
		for node in doors:
			var placed := node as Node3D
			var hinge := (node as StructureDoor).pivot
			_check(placed.global_position.distance_to(hinge.global_position) < 0.01,
					"%s door stands at its hinge (%.2f m off)" % [kit,
					placed.global_position.distance_to(hinge.global_position)])
		var door := doors[0] as StructureDoor
		var before_yaw := door.pivot.rotation.y
		door.set_open(true, true)
		await get_tree().process_frame
		_check(absf(door.pivot.rotation.y - before_yaw) > 0.5, "%s door swings open" % kit)
		door.set_open(false, true)
		# Luminaires: separate nodes, each with a live light.
		var lights := builder.lights
		_check(lights.size() >= 4, "%s has %d driven luminaires" % [kit, lights.size()])
		var lit := 0
		for node in lights:
			var fixture := node as StructureLight
			if fixture and fixture.lamp != null and fixture.lamp.light_energy > 0.0:
				lit += 1
		_check(lit == lights.size(), "%s every luminaire has a lit lamp (%d/%d)"
				% [kit, lit, lights.size()])
		# Electricity: the level's props are placed and a forced burst draws arcs.
		_check(scene.sparks.count() >= 3, "%s places %d spark props" % [kit, scene.sparks.count()])
		if scene.sparks.count() > 0:
			var prop: SparkProp = scene.sparks.props[0]
			prop.fire()
			await get_tree().process_frame
			var live := 0
			for emitter in prop.emitters:
				live += emitter.live_arcs()
			_check(live >= 1, "%s spark prop draws %d arcs on a burst" % [kit, live])
			_check(prop.emitters.size() >= 1 and prop.emitters[0].get_node_or_null(^"Sparks") != null,
					"%s spark prop has a spark particle system" % kit)
	# The runner can stand on the geometry: spawn, settle, then shove forward for a second so the
	# floor has to carry it instead of swallowing it.
	var player := StructureShowcase.PLAYER_SCENE.instantiate() as ThirdPersonCharacter
	player.name = "Probe"
	scene.player = player
	scene.add_child(player)
	var spawn := scene.spawn_point()
	player.global_position = spawn + Vector3(0, 0.6, 0)
	player.reset_physics_interpolation()
	for i in 40:
		await get_tree().physics_frame
	_check(player.global_position.y > spawn.y - 1.5,
			"%s runner stands at spawn (y %.2f, spawn %.2f)"
			% [kit, player.global_position.y, spawn.y])
	var yaw := float(scene.hooks.get("spawn_yaw", 0.0))
	var forward := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var start := player.global_position
	for i in 60:
		player.velocity = forward * 4.0
		await get_tree().physics_frame
	var travelled := player.global_position.distance_to(start)
	_check(travelled > 1.0, "%s runner walks on the deck (%.1f m in 1 s)" % [kit, travelled])
	_check(player.global_position.y > spawn.y - 2.0,
			"%s runner stays on the deck while walking (y %.2f)"
			% [kit, player.global_position.y])
	scene.queue_free()
	await get_tree().process_frame


# --- spark props ---------------------------------------------------------------------------------

func _spark_props() -> void:
	for kind in ["junction", "conduit", "transformer", "ceiling"]:
		var path := "res://scenes/vfx/spark_%s.tscn" % (
				"ceiling_panel" if kind == "ceiling" else kind)
		var packed := load(path) as PackedScene
		if not _check(packed != null, "spark scene exists: " + path):
			continue
		var prop := packed.instantiate() as SparkProp
		add_child(prop)
		await get_tree().process_frame
		_check(prop.emitters.size() >= 1, "%s prop has %d emitters" % [kind, prop.emitters.size()])
		prop.fire()
		await get_tree().process_frame
		var arcs := 0
		for emitter in prop.emitters:
			arcs += emitter.live_arcs()
		_check(arcs >= 1, "%s prop arcs on fire (%d)" % [kind, arcs])
		var emitter := prop.emitters[0]
		_check(emitter.interval.y > emitter.interval.x, "%s fires on an interval" % kind)
		_check(emitter.light_energy > 0.0 and emitter.get_node_or_null(^"Flash") != null,
				"%s carries a light flash" % kind)
		prop.queue_free()
		await get_tree().process_frame


# --- helpers -------------------------------------------------------------------------------------

func _find_prefixed(root: Node, prefix: String) -> Array:
	var out := []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if String(node.name).begins_with(prefix):
			out.append(node)
		for child in node.get_children():
			stack.append(child)
	return out


func _find_type(root: Node, type_name: String) -> Array:
	var out := []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node.get_script() != null:
			var script := node.get_script() as Script
			if script.get_global_name() == type_name:
				out.append(node)
		for child in node.get_children():
			stack.append(child)
	return out


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if ok:
		print("  pass  " + label)
	else:
		print("  FAIL  " + label)
		failures.append(label)
	return ok


func _report() -> void:
	print("\nchecks: %d  failures: %d  errors: %d  warnings: %d" % [checks, failures.size(),
			capture.errors.size(), capture.warnings.size()])
	for i in mini(capture.errors.size(), 20):
		print("  ERROR " + capture.errors[i])
	for i in mini(capture.warnings.size(), 20):
		print("  WARN  " + capture.warnings[i])
	if failures.is_empty():
		print("STRUCTURES SMOKE PASSED")
		get_tree().quit(0)
	else:
		for failure in failures:
			print("  failed: " + failure)
		print("STRUCTURES SMOKE FAILED")
		get_tree().quit(1)
