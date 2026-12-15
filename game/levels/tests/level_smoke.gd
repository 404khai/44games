## Level smoke + route tests: every level scene loads clean, the kit covers the layout, the planting
## exists, the objective chain gates correctly, the clearance doors block and open, and the placed
## parkour works with the real controller.
##
## Run: /Applications/Godot.app/Contents/MacOS/Godot --headless --path game \
##          res://levels/tests/level_smoke.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const EXTERIOR := "res://levels/island/island_exterior.tscn"
const INTERIOR := "res://levels/facility/facility_interior.tscn"
const SLICE := "res://levels/island/island_slice.tscn"

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	OS.add_logger(capture)
	await _run()
	OS.remove_logger(capture)
	_report()


func _run() -> void:
	await _scene_checks()
	await _exterior_checks()
	await _facility_checks()
	await _slice_route_checks()


# --- scenes -------------------------------------------------------------------------------------

func _scene_checks() -> void:
	for path in [EXTERIOR, INTERIOR, SLICE]:
		var before := capture.snapshot()
		var packed: PackedScene = load(path)
		if not _check(packed != null, "load scene " + path):
			continue
		var node := packed.instantiate()
		if path == SLICE:
			node.set("spawn_player", false)
		add_child(node)
		for i in 30:
			await get_tree().process_frame
		var after := capture.snapshot()
		_check(after == before, "scene runs clean: %s" % path)
		node.queue_free()
		await get_tree().process_frame


func _force_build(host: Node3D) -> Dictionary:
	var terrain := LevelParts.make_terrain(host)
	var hooks := LevelParts.make_exterior(host, terrain)
	LevelParts.make_vegetation(host, terrain)
	var facility := LevelParts.make_facility(host)
	for key in facility:
		hooks[key] = facility[key]
	hooks["terrain"] = terrain
	return hooks


func _exterior_checks() -> void:
	var host := Node3D.new()
	add_child(host)
	var hooks := _force_build(host)
	var terrain: IslandTerrain = hooks["terrain"]
	await _physics(3)
	# The route in the layout file must match the ground the mesh actually generated.
	var route: Array = terrain.layout.get("route", [])
	var worst := 0.0
	for p in route:
		var got := terrain.height_at(float(p["x"]), float(p["z"]))
		worst = maxf(worst, absf(got - float(p["y"])))
	_check(not route.is_empty() and worst < 3.0, "route profile matches terrain (worst %.2f m)" % worst)
	_check(terrain.slope_at(-70.0, -46.0) < 30.0, "ridge pass is walkable (%.1f deg)" % terrain.slope_at(-70.0, -46.0))
	_check(terrain.chunk_root.get_child_count() > 20,
			"terrain meshed in %d chunks" % terrain.chunk_root.get_child_count())
	_check(terrain.body != null, "terrain has collision")
	for key in ["drop", "marsh", "approach", "extraction", "entrance"]:
		_check(hooks.has(key), "exterior hook %s" % key)
	# Planting: every authored species must have landed and been instanced.
	var veg := host.find_child("Vegetation", true, false) as VegetationScatter
	if veg:
		for species in ["pine_a", "pine_c", "grass_a", "reed_a", "shrub_a", "rock_a"]:
			_check(int(veg.counts.get(species, 0)) > 0, "planted %s (%d)" % [species, veg.counts.get(species, 0)])
	_check(veg != null and veg.build_msec > 0, "vegetation built")
	if veg:
		print("  planting: %d instances in %d ms (%s)" % [veg.total_instances(), veg.build_msec,
			", ".join(veg.counts.keys().map(func(k: String) -> String:
				return "%s %d" % [k, veg.counts[k]]))])
		_check(Vegetation.covered_cells > 0,
			"the stand registered %d cover cells for footsteps and stealth"
			% Vegetation.covered_cells)
	host.queue_free()
	await get_tree().process_frame


func _facility_checks() -> void:
	var host := Node3D.new()
	add_child(host)
	var hooks := LevelParts.make_facility(host)
	await _physics(2)
	_check(FacilityKit.meshes().size() >= 20, "kit loaded (%d pieces)" % FacilityKit.meshes().size())
	# Every piece the layouts place must exist in the kit, else geometry silently vanishes.
	var pieces := ["floor_4x4", "floor_4x4_hazard", "wall_4x4", "wall_4x4_concrete", "wall_door_4x4",
			"door_leaf", "ceiling_4x4", "stair_flight", "catwalk_4m", "rail_4m", "column_4m",
			"shaft_wall_4x4", "rack_industrial", "pipe_bundle_4m", "crate_1_2", "barrel",
			"emplacement", "spur_rusted", "terminal_console", "beam_4m"]
	for piece in pieces:
		_check(FacilityKit.has_piece(piece), "kit piece %s" % piece)
	for key in ["bomb", "carrier", "gate_door", "shaft_door", "chamber", "entrance"]:
		_check(hooks.has(key), "facility hook %s" % key)
	# Geometry merged per material rather than one node per module.
	var geometry := host.find_child("Facility", true, false).find_child("Geometry", true, false)
	_check(geometry != null and geometry.get_child_count() > 0 and geometry.get_child_count() < 20,
			"facility merged into %d meshes" % (geometry.get_child_count() if geometry else -1))
	host.queue_free()
	await get_tree().process_frame


# --- the played route ---------------------------------------------------------------------------

func _slice_route_checks() -> void:
	var packed: PackedScene = load(SLICE)
	var level := packed.instantiate()
	level.set("spawn_player", true)
	add_child(level)
	await _physics(40)
	var player: ThirdPersonCharacter = level.player
	var director: SliceDirector = level.director
	_check(player != null and player.is_on_floor(), "slice spawns the player on the ground")
	_check(director != null, "director exists")
	var ids: Array = []
	for o in director.objectives:
		ids.append(o.id)
	_check(ids == [&"drop", &"traverse", &"entry", &"carrier", &"sector_gate", &"bomb", &"extract"],
			"objective chain order %s" % [ids])
	_check(director.completed.has(&"drop") and director.active_id == &"traverse",
			"spawn completes the drop objective and arms the traverse (%s)" % director.active_id)

	# Gating: the sector door must block until the clearance token is granted, then open.
	var gate: ClearanceGate = director.gates.get(&"sector_b_gate")
	_check(gate != null, "clearance gate registered")
	if gate:
		_check(not gate.opened, "clearance gate starts closed")
		await _physics(6)
		_check(_ray_blocked_between(gate), "closed leaf blocks the doorway")
		director.grant_clearance(&"ID")
		await _physics(40)
		_check(gate.opened, "clearance token opens the gate")
		_check(not _ray_blocked_between(gate), "open doorway is passable")
	var shaft_lock: ClearanceGate = director.gates.get(&"shaft_lock")
	_check(shaft_lock != null and not shaft_lock.opened, "shaft pressure lock starts closed")

	# Objective chain: cannot complete out of order, and grants the tokens the gates need.
	director.complete(&"bomb")
	_check(not director.completed.has(&"bomb"), "bomb objective refuses to complete early")
	for id in [&"drop", &"traverse", &"entry", &"carrier"]:
		director.complete(id)
	await _physics(4)
	_check(director.clearances.has(&"ID"), "carrier objective grants the ID clearance")
	_check(director.clearances.has(&"BOMB") == false, "bomb clearance withheld before retrieval")

	# Parkour: the crate stacks and catwalks used as the route must work with the controller.
	var origin: Vector3 = LevelParts.FACILITY_ORIGIN
	# 1.6 m high cover block: too high to jump (apex 1.27 m), inside the mantle limit.
	await _vault(level, player, origin + Vector3(14.0, 0.15, 24.9), 1.6, &"mantle")
	# 0.9 m barrel cluster: a vault, not a mantle.
	await _vault(level, player, origin + Vector3(20.0, 0.15, 18.9), 0.9, &"vault")
	# Stair flights: stand the real controller on the middle of a flight. If the ramp collider does
	# not follow the treads the player falls through it, which a ray probe can mask.
	var mid := origin + Vector3(35.6 - 3.2, -4.0 + 4.0 * (3.2 / 6.4) + 0.6, 2.0)
	_teleport(player, mid)
	await _physics(40)
	var on_stair := player.is_on_floor() and absf(player.global_position.y - (mid.y - 0.6)) < 0.5
	_check(on_stair, "stair flight carries the player (y %.2f, floor %s)" % [
			player.global_position.y, player.is_on_floor()])
	# The L3 chamber must be reachable through the stairwell door.
	var door_ray = _ray_between(origin + Vector3(29.0, -24.0 + 1.4, 14.0),
			origin + Vector3(24.0, -24.0 + 1.4, 14.0))
	_check(door_ray == null, "bomb chamber stairwell door is open (%s)" % str(door_ray))
	# The shaft pressure lock must release once the bomb is taken.
	director.complete(&"sector_gate")
	director.complete(&"bomb")
	await _physics(40)
	if shaft_lock:
		_check(shaft_lock.opened, "bomb retrieval releases the shaft pressure lock")

	level.queue_free()
	await get_tree().process_frame


func _vault(level: Node3D, player: ThirdPersonCharacter, from: Vector3, height: float,
		expect_state: StringName) -> void:
	_teleport(player, from)
	await _physics(10)
	var heights: Array[float] = []
	var states: Array[StringName] = []
	var on_vault := func(h: float) -> void:
		heights.append(h)
		states.append(player.state)
	player.vaulted.connect(on_vault)
	_press(&"move_forward")
	await _physics(2)
	_tap(&"jump")
	await _physics(50)
	_release(&"move_forward")
	await _physics(15)
	player.vaulted.disconnect(on_vault)
	_check(heights.size() == 1 and absf(heights[0] - height) < 0.35,
			"vault %.1f m over the placed crate (%s)" % [height, heights])
	if not states.is_empty():
		_check(states[0] == expect_state, "reads as %s (%s)" % [expect_state, states[0]])


func _ray_down(from: Vector3, length: float) -> Variant:
	var space := get_viewport().world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * length, 1))
	return hit["position"] if not hit.is_empty() else null


func _ray_between(from: Vector3, to: Vector3) -> Variant:
	var space := get_viewport().world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	return hit["position"] if not hit.is_empty() else null


func _ray_blocked_between(gate: ClearanceGate) -> bool:
	var space := get_viewport().world_3d.direct_space_state
	var through := gate.global_transform.basis.z.normalized() * 2.6
	var from := gate.global_position - through + Vector3(0, 1.0, 0)
	var to := gate.global_position + through + Vector3(0, 1.0, 0)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := space.intersect_ray(query)
	return not hit.is_empty()


# --- helpers ------------------------------------------------------------------------------------

func _teleport(player: ThirdPersonCharacter, at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	player.model_root.rotation.y = 0.0
	player.camera_rig.snap_to(0.0)
	player.reset_physics_interpolation()


func _physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _press(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	e.strength = 1.0
	Input.parse_input_event(e)


func _release(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = false
	Input.parse_input_event(e)


func _tap(action: StringName) -> void:
	_press(action)
	_release(action)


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
	print("LEVEL SMOKE %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)
