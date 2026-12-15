## Facility expansion suite: the compound, the fence routes and the sub-levels.
##
## It walks the real controller over every way the brief asks for (ladder, free climb, thruster
## burst) with the published movement stats, checks the descent's structure and lighting depth,
## checks that the secure deck's lock is the chip, rides the lift, and prints the per-area triangle,
## light and draw-call budget.
##
## Run: godot --headless --path game res://levels/tests/facility_smoke.tscn
extends Node

const ErrorCapture := preload("res://tests/error_capture.gd")
const CAMPAIGN := "res://scenes/levels/campaign.tscn"

var capture := ErrorCapture.new()
var failures: PackedStringArray = []
var checks := 0
var level: Node3D
var player: ThirdPersonCharacter
var hooks: Dictionary = {}
var origin := Vector3.ZERO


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
	level.set("start_area", "gate")
	add_child(level)
	await _physics(80)
	player = level.player
	hooks = level.hooks
	origin = LevelParts.FACILITY_ORIGIN
	_check(player != null, "campaign level spawns the runner")
	if player == null:
		return
	_structure_checks()
	_enclosure_checks()
	await _fence_checks()
	await _descent_checks()
	await _lift_checks()
	_budget_report()
	level.queue_free()
	await get_tree().process_frame


# --- structure ----------------------------------------------------------------------------------

func _structure_checks() -> void:
	for key in ["compound_gate", "fence_ladder", "fence_climb", "fence_burst", "fence_walk",
			"deep_service", "deep_secure", "vault_gate", "bomb", "chamber", "lift_shaft",
			"motor_pool", "plant", "yard"]:
		_check(hooks.has(key), "works anchor %s" % key)
	# The fence stands between the approach and the yard, at the published 4-5 m with the angled top.
	var fence_z: float = (hooks["gate_line"] as Vector3).z
	var blocked: Variant = _ray_between(Vector3(origin.x + 10.0, origin.y + 1.4, fence_z - 1.2),
			Vector3(origin.x + 10.0, origin.y + 1.4, fence_z + 1.2))
	_check(blocked != null, "the fence blocks the approach at the gate line")
	var walkway: Variant = _ray_down(hooks["fence_walk"] + Vector3(0.0, 1.2, 0.0), 2.4)
	_check(walkway != null and absf(walkway.y - (origin.y + FenceLine.WALK_DECK)) < 0.25,
			"service walkway stands at %.2f m" % (float(walkway.y - origin.y) if walkway else -1.0))
	# Climb surfaces: one ladder and at least one free-climb panel on the fence line.
	var ladders := 0
	var walls := 0
	for surface in level.find_children("*", "ClimbSurface", true, false):
		var climb := surface as ClimbSurface
		if climb.kind == ClimbSurface.Kind.LADDER:
			ladders += 1
		elif climb.kind == ClimbSurface.Kind.WALL:
			walls += 1
	_check(ladders >= 1, "ladder climb surfaces on the fence (%d)" % ladders)
	_check(walls >= 1, "free climb surfaces on the fence (%d)" % walls)


## The compound is closed and every descent ends on a floor: the review found four corner holes, a
## vault that could be walked around, a service drop into a well and a stair landing over a void, so
## each of those is a probe now.
func _enclosure_checks() -> void:
	var y := 1.2
	for entry in [[Vector3(-30.0, y, -14.0), Vector3(-30.0, y, -18.0)],
			[Vector3(62.0, y, -14.0), Vector3(62.0, y, -18.0)],
			[Vector3(-30.0, y, 38.0), Vector3(-30.0, y, 42.0)],
			[Vector3(62.0, y, 38.0), Vector3(62.0, y, 42.0)],
			[Vector3(-30.0, y, -14.0), Vector3(-34.0, y, -14.0)],
			[Vector3(62.0, y, -14.0), Vector3(66.0, y, -14.0)],
			[Vector3(-30.0, y, 38.0), Vector3(-34.0, y, 38.0)],
			[Vector3(62.0, y, 38.0), Vector3(66.0, y, 38.0)]]:
		var corner: Variant = _ray_between(origin + entry[0], origin + entry[1])
		if corner == null:
			print("    corner probe open: %s -> %s" % [str(entry[0]), str(entry[1])])
		_check(corner != null, "the wall closes the corner at %s" % str(entry[0]))
	# The drop lands outside the fence on the compound's edge: the insertion apron is a floor at
	# compound level, north of the fence line, with the works reading over it.
	var plate: Variant = _ray_down(hooks["drop"] + Vector3(0.0, 1.0, 0.0), 2.0)
	_check(plate != null and absf(plate.y - origin.y) < 0.5, "the insertion plate is at compound level")
	_check((hooks["drop"] as Vector3).z < (hooks["gate_line"] as Vector3).z - 4.0,
			"the drop lands outside the fence (%.1f m clear)" %
			((hooks["gate_line"] as Vector3).z - (hooks["drop"] as Vector3).z))
	# The vault opening: the leaf pair has to fill the 2.6 m doorway, not part of it.
	var vault_open := 0
	for z in [25.0, 25.8, 26.6, 27.4]:
		var blocked: Variant = _ray_between(
				origin + Vector3(42.5, DeepLevels.U2 + 1.2, z),
				origin + Vector3(45.5, DeepLevels.U2 + 1.2, z))
		if blocked != null:
			vault_open += 1
	_check(vault_open == 4, "the vault leaf fills its doorway (%d/4 probes blocked)" % vault_open)
	# The service drop ends on a floor, and that floor reaches the sump room's door.
	var drop_floor: Variant = _ray_down(hooks["service_shaft"] + Vector3(0.0, 1.0, 0.0), 3.0)
	_check(drop_floor != null and absf(drop_floor.y - (origin.y + DeepLevels.U1)) < 0.5,
			"the service drop lands on a floor")
	var shaft_door: Variant = _ray_between(origin + Vector3(34.0, DeepLevels.U1 + 1.2, 21.0),
			origin + Vector3(38.0, DeepLevels.U1 + 1.2, 21.0))
	_check(shaft_door == null, "the service drop opens into the sump room")
	# The stair tower's secure landing is floored across the tower, not one tile of it.
	var landing_free := 0
	for entry in [Vector3(30.0, 0.0, 26.0), Vector3(34.0, 0.0, 30.0), Vector3(29.5, 0.0, 31.0)]:
		var floor_hit: Variant = _ray_down(origin + entry + Vector3(0.0, DeepLevels.U2 + 1.0, 0.0), 3.0)
		if floor_hit != null and absf(floor_hit.y - (origin.y + DeepLevels.U2)) < 0.5:
			landing_free += 1
	_check(landing_free == 3, "the secure landing is floored across the tower (%d/3)" % landing_free)
	# The lift car is open: a body crosses the shaft at the landing threshold instead of meeting a wall.
	var into_car: Variant = _ray_between(origin + Vector3(38.0, DeepLevels.U1 + 1.2, 34.0),
			origin + Vector3(42.0, DeepLevels.U1 + 1.2, 34.0))
	_check(into_car == null, "the lift car can be boarded")
	# The west link runs into the motor pool, and the boiler house closes on the east wall.
	var link: Variant = _ray_between(origin + Vector3(-2.0, 1.2, 10.0),
			origin + Vector3(-18.0, 1.2, 10.0))
	_check(link == null, "the west link reaches the motor pool")
	var annex: Variant = _ray_between(origin + Vector3(52.0, 1.2, 10.0),
			origin + Vector3(66.0, 1.2, 10.0))
	_check(annex != null, "the boiler house is closed on the east wall")


# --- the fence routes ---------------------------------------------------------------------------

func _fence_checks() -> void:
	# 1. Ladder: walk into the ladder and go up; the ladder hands off to a mantle on the walkway.
	var climbed: Array[StringName] = []
	var on_climb := func(kind: StringName) -> void:
		climbed.append(kind)
	player.climbed.connect(on_climb)
	await _face_and_walk(hooks["fence_ladder"], PI, 300)
	_check(climbed.has(&"ladder"), "ladder route attaches (%s)" % [climbed])
	var over := _inside_compound()
	_check(over, "ladder route puts the runner inside the wire (z %.2f)" % _local_z())
	player.climbed.disconnect(on_climb)

	# 2. Free climb: the mesh panel is structure; climb it and mantle the walkway.
	climbed.clear()
	player.climbed.connect(on_climb)
	await _face_and_walk(hooks["fence_climb"], PI, 300)
	_check(climbed.has(&"wall"), "free climb attaches on the mesh (%s)" % [climbed])
	_check(player.global_position.y > origin.y + 2.0, "free climb gains height (%.2f m)" % _local_y())
	_check(_inside_compound(), "free climb mantles onto the walkway (z %.2f)" % _local_z())
	player.climbed.disconnect(on_climb)

	# 3. Thruster burst: off the 1.2 m crate stack outside the arm bay, jump and spend the charge
	# while the runner is over the fence rather than at it.
	var crate := Vector3(hooks["fence_burst"].x, hooks["fence_burst"].y + 1.45,
			hooks["fence_burst"].z - 0.1)
	await _teleport(crate)
	await _physics(30)
	_check(player.is_on_floor() and _local_y() > 1.0,
			"the runner stands on the burst crate (%.2f m)" % _local_y())
	var charges_before := player.thruster_charges
	_press(&"move_forward")
	_press(&"sprint")
	await _physics(8)
	_tap(&"jump")
	await _physics(2)
	_tap(&"jump")
	var top := -99.0
	var far := -99.0
	for i in 120:
		await get_tree().physics_frame
		top = maxf(top, _local_y())
		far = maxf(far, _local_z())
	_release(&"move_forward")
	_release(&"sprint")
	await _physics(40)
	print("  burst trace: peak y %.2f  far z %.2f  end y %.2f z %.2f  charges %d" % [top, far,
			_local_y(), _local_z(), player.thruster_charges])
	_check(player.thruster_charges < charges_before, "the thruster charge is spent")
	_check(top > 4.4, "thruster burst clears the fence (%.2f m)" % top)
	_check(_inside_compound(), "thruster burst crosses the fence line (z %.2f)" % _local_z())


func _face_and_walk(at: Vector3, yaw: float, frames: int) -> void:
	await _teleport(Vector3(at.x, at.y + 0.4, at.z))
	player.model_root.rotation.y = yaw
	player.camera_rig.snap_to(yaw)
	await _physics(12)
	_press(&"move_forward")
	await _physics(16)
	_tap(&"jump")
	for i in frames:
		await get_tree().physics_frame
		if i % 30 == 0:
			print("    trace f%03d y %.2f z %.2f state %s" % [i, _local_y(), _local_z(),
					player.state])
	_release(&"move_forward")
	await _physics(24)


func _origin_z() -> float:
	return origin.z


func _fence_z() -> float:
	return (hooks["gate_line"] as Vector3).z - origin.z


func _inside_compound() -> bool:
	return _local_z() > -15.0


func _local_z() -> float:
	return player.global_position.z - origin.z


func _local_y() -> float:
	return player.global_position.y - origin.y


# --- the descent ---------------------------------------------------------------------------------

func _descent_checks() -> void:
	# U1 and U2 exist, are floored, and are low: the deck above the service deck's floor is 3 m.
	var service: Variant = _ray_down(hooks["deep_service"] + Vector3(0.0, 1.4, 0.0), 4.0)
	_check(service != null and absf(service.y - (origin.y + DeepLevels.U1)) < 0.4,
			"service deck floor at -32 m (%s)" % str(service.y - origin.y if service else null))
	var secure: Variant = _ray_down(hooks["deep_secure"] + Vector3(0.0, 1.4, 0.0), 4.0)
	_check(secure != null and absf(secure.y - (origin.y + DeepLevels.U2)) < 0.4,
			"secure deck floor at -40 m (%s)" % str(secure.y - origin.y if secure else null))
	var ceiling: Variant = _ray_up(hooks["sump"] + Vector3(0.0, 2.0, 0.0), 2.4)
	_check(ceiling != null and absf(ceiling.y - (origin.y + DeepLevels.U1 + 3.0)) < 0.5,
			"service deck is a low space (\u2264 %.1f m to the deck above)"
			% (float(ceiling.y - origin.y - DeepLevels.U1) if ceiling else -1.0))
	# The bomb sits on the secure deck, not on the surface.
	var bomb: Vector3 = hooks["bomb"]
	_check(bomb.y < origin.y - 35.0, "the charge is on the secure deck (%.1f m)" % (bomb.y - origin.y))
	# The vault is the chip: shut until the belt carries T2, then it opens and the way is clear.
	var vault: SectorDoor = level.vault_door()
	_check(vault != null, "the secure deck has an airlock on the charge")
	if vault:
		_check(not vault.is_open, "vault airlock starts shut")
		await _teleport(vault.global_position + Vector3(-2.0, 0.4, 0.0))
		await _physics(40)
		_check(not vault.is_open, "vault refuses a runner with no chip")
		level.mission().force_clearance(2)
		await _physics(40)
		_check(vault.is_open, "T2 clearance opens the vault")
		vault.free()
	# The decks are interiors: under the yard the level swaps to the interior preset, so the deep
	# rooms never render under the exterior height fog (which pools by height and washed them out).
	var env: Environment = level.active_environment()
	_check(level.area_is_interior(), "the secure deck is lit as an interior")
	_check(env != null and not env.fog_enabled, "the secure deck renders without exterior fog")


# --- lift ----------------------------------------------------------------------------------------

func _lift_checks() -> void:
	var lift: ServiceLift = level.lift()
	_check(lift != null, "the service lift is built")
	if lift == null:
		return
	_check(lift.call_stop(2), "the lift answers a call at the yard")
	await _physics(600)
	_check(lift.is_settled() and absf(lift.car_height() - 0.1) < 0.2,
			"the lift parks at the yard (%.2f m)" % lift.car_height())
	# A runner standing in the car rides it: the yard call arrives with the runner inside.
	await _teleport(hooks["lift_shaft"] + Vector3(0.0, 0.4, 0.0))
	await _physics(30)
	var start_y := _local_y()
	lift.call_stop(0)
	await _physics(900)
	_check(_local_y() < start_y - 20.0,
			"a runner in the car rides it down (%.1f -> %.1f m)" % [start_y, _local_y()])
	_check(lift.call_stop(2), "the lift answers a call back at the yard")
	await _physics(900)
	_check(lift.is_settled() and absf(lift.car_height() - 0.1) < 0.2,
			"the lift parks back at the yard (%.2f m)" % lift.car_height())


# --- budget --------------------------------------------------------------------------------------

## Triangles, lights and draw calls per area: what this work costs the frame.
func _budget_report() -> void:
	print("")
	print("area            tris    lights  meshes  spot  omni")
	var total_tris := 0
	for area in ["", "Compound", "SubLevels"]:
		var node: Node3D = level.find_child("Facility", true, false)
		if area != "":
			node = node.find_child(area, true, false)
		if node == null:
			continue
		var tris := 0
		var meshes := 0
		for child in node.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if mi.mesh == null:
				continue
			meshes += 1
			for s in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(s)
				var index: Variant = arrays[Mesh.ARRAY_INDEX]
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				tris += (int(index.size()) if index != null and (index as PackedInt32Array).size() > 0
						else verts.size()) / 3
		var spots := 0
		var omnis := 0
		for child in node.find_children("*", "SpotLight3D", true, false):
			spots += 1
		for child in node.find_children("*", "OmniLight3D", true, false):
			omnis += 1
		total_tris += tris
		print("%-14s %7d  %6d  %6d  %4d  %4d" % [
			"works" if area == "" else area, tris, spots + omnis, meshes, spots, omnis])
	print("works total    %7d tris" % total_tris)
	print("")


# --- helpers -------------------------------------------------------------------------------------

func _teleport(at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	player.reset_physics_interpolation()
	await get_tree().physics_frame


func _ray_down(from: Vector3, length: float) -> Variant:
	var space := get_viewport().world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * length, 1))
	return hit["position"] if not hit.is_empty() else null


func _ray_up(from: Vector3, length: float) -> Variant:
	var space := get_viewport().world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * length, 1))
	return hit["position"] if not hit.is_empty() else null


func _ray_between(from: Vector3, to: Vector3) -> Variant:
	var space := get_viewport().world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	return hit["position"] if not hit.is_empty() else null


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
	print("FACILITY SMOKE %s" % ("PASSED" if ok else "FAILED"))
	get_tree().quit(0 if ok else 1)
