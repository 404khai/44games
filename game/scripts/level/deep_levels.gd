## The two sub-levels under the works, and the vertical circulation that gets you down to them.
##
## Everything below the ground floor is enclosed and cheap: a 96 m compound has a 32 m deep hole in
## it, and the deep decks stay small, low and dark. The pump room is the one place with a sound of
## its own.
##
## Plan (metres relative to FACILITY_ORIGIN; +x east, +z south):
##   U1 SERVICE  y -32   x[36, 64] z[16, 36]   gallery, pump hall, power room, sump, lift lobby
##   U2 SECURE   y -40   x[36, 68] z[16, 32]   anteroom, records, containment hall, bomb chamber
##   stair tower         x[28, 36] z[24, 32]   L3 <-> U1 <-> U2, switchback flights
##   service shaft       x[28, 36] z[16, 24]   L3 -> U1 drop, mantles and a pipe climb
##   lift                x[40, 44] z[32, 36]   surface <-> L3 <-> U1, working car
class_name DeepLevels
extends RefCounted

const M := FacilityKit.MODULE
const U1 := -32.0
const U2 := -40.0
const L3 := -24.0
const LOW := 3.0
const SECURE_H := 3.0
const CHAMBER_H := 3.6

const TOWER := Rect2i(7, 6, 2, 2)
const SHAFT := Rect2i(7, 4, 2, 2)
const LIFT := Rect2i(10, 8, 1, 1)

var asm: RoomBuilder
var hooks: Dictionary = {}
var sparks: SparkSpawner


func _init(builder: RoomBuilder) -> void:
	asm = builder


func build() -> Dictionary:
	sparks = SparkSpawner.new()
	sparks.name = "DeepSparks"
	asm.parent.add_child(sparks)
	_stair_tower()
	_service_shaft()
	_lift()
	_u1()
	_u2()
	return hooks


# --- helpers ------------------------------------------------------------------------------------

## One enclosed room: floor, ceiling and four walls on the 4 m grid. `doors` and `skips` are keyed
## by RoomBuilder.Side and indexed along that side, so a shared edge is opened once and closed
## everywhere else.
func _room(rect: Rect2i, y: float, height: float, doors := {}, skips := {},
		wall_piece := "", ceil_piece := "") -> void:
	var low := height <= LOW + 0.01
	var wall := wall_piece if wall_piece != "" else ("wall_4x4_low" if low else "wall_4x4")
	var ceil := ceil_piece if ceil_piece != "" else ("ceiling_low_4x4" if low else "ceiling_4x4")
	var door_piece := "wall_low_door_4x4" if low else "wall_door_4x4"
	asm.floor_rect(rect, y)
	asm.ceiling_rect(rect, y + height)
	asm.wall_run(rect, RoomBuilder.Side.NORTH, y, wall, _closed(rect, RoomBuilder.Side.NORTH,
			doors, skips))
	asm.wall_run(rect, RoomBuilder.Side.SOUTH, y, wall, _closed(rect, RoomBuilder.Side.SOUTH,
			doors, skips))
	asm.wall_run(rect, RoomBuilder.Side.WEST, y, wall, _closed(rect, RoomBuilder.Side.WEST,
			doors, skips))
	asm.wall_run(rect, RoomBuilder.Side.EAST, y, wall, _closed(rect, RoomBuilder.Side.EAST,
			doors, skips))
	for side in doors:
		for index in doors[side]:
			var cells := _side_cells(rect, side)
			if index < cells.size():
				asm.place(door_piece, asm.edge_xform(cells[index], side, y))


func _closed(rect: Rect2i, side: int, doors: Dictionary, skips: Dictionary) -> Array:
	var out: Array = []
	if doors.has(side):
		out.append_array(doors[side])
	if skips.has(side):
		out.append_array(skips[side])
	return out


func _side_cells(rect: Rect2i, side: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	match side:
		RoomBuilder.Side.NORTH:
			for i in range(rect.position.x, rect.end.x):
				out.append(Vector2i(i, rect.position.y))
		RoomBuilder.Side.SOUTH:
			for i in range(rect.position.x, rect.end.x):
				out.append(Vector2i(i, rect.end.y - 1))
		RoomBuilder.Side.WEST:
			for j in range(rect.position.y, rect.end.y):
				out.append(Vector2i(rect.position.x, j))
		_:
			for j in range(rect.position.y, rect.end.y):
				out.append(Vector2i(rect.end.x - 1, j))
	return out


## Walk-in threshold at a landing: a hazard floor patch and a depth stencil in acid. The stencils
## are the level's map: every landing says how far down you are. `at` is facility-local and on the
## deck (the builder adds the grid origin); it used to take a world point from `_cell_point()`, which
## put both main-deck stencils 100 m east, 122 m south and up in the yard.
func _landing(at: Vector3, depth: String, zone: String, colour := Color("C8FF1E")) -> void:
	asm.decal("res://materials/textures/decal_hazard.png", at + Vector3(0.0, 0.06, 0.0), 0.0,
			Vector3(4.0, 1.0, 2.0))
	asm.sign(depth, at + Vector3(0.0, 2.0, 1.9), 0.0, 120, colour, true)
	asm.sign(zone, at + Vector3(0.0, 2.6, 1.9), 0.0, 64, Color("E6E8E3"), true)


# --- vertical circulation -----------------------------------------------------------------------

## The stair tower: an 8 x 8 m switchback core from the core deck down to U1 and on to U2. Flights
## are two 4 m runs meeting at a landing, the same 0.25/0.40 stair the whole facility uses.
func _stair_tower() -> void:
	var x0 := TOWER.position.x * M
	var z0 := TOWER.position.y * M
	var bands := [L3, L3 - 4.0, L3 - 8.0, L3 - 12.0]
	for band in bands:
		for j in range(2):
			for i in range(2):
				var cell := Vector2i(TOWER.position.x + i, TOWER.position.y + j)
				# The two cells share the z = 28 line: north walls only on the north cell, so the
				# tower has one wall per line instead of two coplanar ones.
				if j == 0:
					asm.place("wall_4x4_concrete",
							asm.edge_xform(cell, RoomBuilder.Side.NORTH, band))
				asm.place("wall_4x4_concrete", asm.edge_xform(cell, RoomBuilder.Side.SOUTH, band))
			# East wall: the U1 and U2 landings open off it.
			var east := Vector2i(TOWER.position.x + 1, TOWER.position.y + j)
			var landing_band: bool = band == U1 or band == U1 - 4.0
			if landing_band and j == 0:
				asm.place("wall_door_4x4", asm.edge_xform(east, RoomBuilder.Side.EAST, band))
			else:
				asm.place("wall_4x4_concrete", asm.edge_xform(east, RoomBuilder.Side.EAST, band))
			# The core deck's own east wall belongs to the chamber above; skip its band.
			if band != L3:
				var west := Vector2i(TOWER.position.x, TOWER.position.y + j)
				asm.place("wall_4x4_concrete", asm.edge_xform(west, RoomBuilder.Side.WEST, band))
		if band == L3 or band == L3 - 8.0:
			asm.stair_at(Vector3(x0 + 7.6, band - 4.0, z0 + 2.0), PI * 0.5)
			asm.place_at("catwalk_4m", Vector3(x0 + 7.4, band - 4.05, z0 + 4.0), PI * 0.5)
			asm.stair_at(Vector3(x0 + 1.2, band - 8.0, z0 + 6.0), -PI * 0.5)
			asm.place_at("catwalk_4m", Vector3(x0 + 1.0, band - 7.98, z0 + 6.0), PI * 0.5)
			# The landing has to be a floor, not a tile: the whole 8 x 8 tower is floored at every
			# two-band landing, or the last step of the descent is a ledge over a well.
			for lj in range(2):
				for li in range(2):
					asm.place("floor_4x4_hazard",
							asm.cell_xform(Vector2i(TOWER.position.x + li, TOWER.position.y + lj),
									band - 8.0))
			asm.light(Vector3(x0 + 4.0, band - 1.0, z0 + 4.0), Color("22E0D6"), 2.0, 9.0, true)
			asm.sign("DN %d" % int(band - 8.0), Vector3(x0 + 0.06, band - 2.2, z0 + 6.0),
					-PI * 0.5, 96, Color("C8FF1E"), true)
	# The core deck enters the tower through the chamber's east wall; the levels director places
	# that doorway in the chamber layout.
	_landing(Vector3(x0 + 4.0, U1, z0 + 6.0), "-32 m", "SERVICE DECK", Color("22E0D6"))
	_landing(Vector3(x0 + 4.0, U2, z0 + 6.0), "-40 m", "SECURE DECK", Color("FF2A3D"))
	hooks["deep_service"] = asm.grid_origin + Vector3(x0 + 4.0, U1 + 0.1, z0 + 6.0)
	hooks["deep_secure"] = asm.grid_origin + Vector3(x0 + 4.0, U2 + 0.1, z0 + 6.0)


## The service drop: the existing vertical shaft's line continued below the core deck. Two metres
## of catwalk per step, so it is a chain of mantles, with a pipe run beside it for a free climb.
func _service_shaft() -> void:
	var x0 := SHAFT.position.x * M
	var z0 := SHAFT.position.y * M
	# Casing: poured walls on the two long sides, from the core deck down to the sump room.
	for band in [L3 - 4.0, L3 - 8.0]:
		for j in range(2):
			var cell := Vector2i(SHAFT.position.x + j, SHAFT.position.y)
			asm.place("wall_4x4_concrete", asm.edge_xform(cell, RoomBuilder.Side.NORTH, band))
		for j in range(2):
			var cell := Vector2i(SHAFT.position.x + j, SHAFT.position.y + 1)
			asm.place("wall_4x4_concrete", asm.edge_xform(cell, RoomBuilder.Side.SOUTH, band))
	# Landing at the core deck, then four 2 m mantles down to the sump floor.
	asm.place_at("floor_4x4_hazard", Vector3(x0 + 4.0, L3, z0 + 2.0), 0.0)
	asm.place_at("floor_4x4_hazard", Vector3(x0 + 2.0, L3, z0 + 6.0), 0.0)
	var y := L3
	var step := 0
	while y > U1 + 0.4:
		var side := step % 2
		var lane := int(step / 2) % 2
		var px := x0 + (2.0 if side == 0 else 6.0)
		var pz := z0 + (2.4 if lane == 0 else 5.6)
		asm.place_at("catwalk_4m", Vector3(px, y - 2.0, pz), PI * 0.5)
		asm.place_at("crate_1_2", Vector3(x0 + (5.4 if side == 0 else 2.6), y - 1.4, pz), 0.12)
		y -= 2.0
		step += 1
	# A pipe run up the west face: the free-climb way out, 3.4 m per attach with catwalk feet.
	asm.place_at("pipe_bundle_4m", Vector3(x0 + 1.4, U1, z0 + 4.0), PI * 0.5)
	for k in 3:
		asm.place_at("pipe_bundle_4m", Vector3(x0 + 1.4, U1 + 1.2 + k * 2.4, z0 + 4.0),
				PI * 0.5)
	for k in 4:
		asm.light(Vector3(x0 + 4.0, U1 + 1.0 + k * 2.0, z0 + 4.0), Color("C8FF1E"), 1.4, 7.0,
				false)
	var area := ClimbSurface.new()
	area.kind = ClimbSurface.Kind.PIPE
	area.stand_off = 0.36
	area.climb_height = 8.0
	area.lateral_tolerance = 1.4
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 8.0, 0.8)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, 4.0, 0.0)
	area.add_child(col)
	area.transform = Transform3D(Basis(Vector3.UP, PI * 0.5),
			asm.grid_origin + Vector3(x0 + 1.9, U1, z0 + 4.0))
	asm.parent.add_child(area)
	# The foot of the drop is a floor and a doorway into the sump room, not a well.
	for lj in range(2):
		for li in range(2):
			asm.place("floor_4x4_hazard",
					asm.cell_xform(Vector2i(SHAFT.position.x + li, SHAFT.position.y + lj), U1))
	asm.sign("UP // CORE", Vector3(x0 + 0.06, U1 + 2.2, z0 + 4.0), -PI * 0.5, 92,
			Color("C8FF1E"), true)
	hooks["service_shaft"] = asm.grid_origin + Vector3(x0 + 4.0, U1 + 0.1, z0 + 4.0)


## A working lift from the yard down to the service deck: shaft, car, call panels at each stop.
## It is the readable way down (the headframe is the compound's landmark) and the fast way back up.
func _lift() -> void:
	var x0 := LIFT.position.x * M
	var z0 := LIFT.position.y * M
	var y := U1
	while y < -0.5:
		var cx := Vector2i(LIFT.position.x, LIFT.position.y)
		asm.place("wall_4x4_concrete", asm.edge_xform(cx, RoomBuilder.Side.WEST, y))
		asm.place("wall_4x4_concrete", asm.edge_xform(cx, RoomBuilder.Side.EAST, y))
		asm.place("wall_4x4_concrete", asm.edge_xform(cx, RoomBuilder.Side.NORTH, y))
		asm.place("wall_4x4_concrete", asm.edge_xform(cx, RoomBuilder.Side.SOUTH, y))
		y += 4.0
	# Landing doors: both stops are entered from the west, from the service lobby and the tunnel.
	for band in [U1, L3]:
		asm.place("wall_door_4x4", asm.edge_xform(Vector2i(LIFT.position.x, LIFT.position.y),
				RoomBuilder.Side.WEST, band))
	# The core-deck tunnel: 10 m from the chamber's east wall to the lift landing.
	for i in 2:
		var px := 28.0 + i * 4.0
		for sy in [-1, 1]:
			asm.place_at("wall_4x4_low", Vector3(px + 2.0, L3, 34.0 + sy * 2.0), 0.0)
		asm.place_at("ceiling_low_4x4", Vector3(px + 2.0, L3 + LOW, 34.0), 0.0)
		asm.place_at("floor_4x4", Vector3(px + 2.0, L3, 34.0), 0.0)
		asm.light(Vector3(px + 2.0, L3 + 2.6, 34.0), Color("FFB25C"), 1.8, 8.0, false)
	asm.place_at("floor_4x4", Vector3(40.0, L3, 34.0), 0.0)
	asm.sign("LIFT 02 // TO YARD", Vector3(29.0, L3 + 2.4, 33.9), 0.0, 70, Color("C8FF1E"), true)
	hooks["lift_l3"] = asm.grid_origin + Vector3(x0 + 2.0, L3 + 0.1, z0 + 2.0)
	hooks["lift_service"] = asm.grid_origin + Vector3(x0 + 2.0, U1 + 0.1, z0 + 0.2)
	hooks["lift_surface"] = asm.grid_origin + Vector3(x0 + 2.0, 0.1, z0 + 2.0)


# --- U1: service and utility ---------------------------------------------------------------------

func _u1() -> void:
	var lobby := Rect2i(9, 6, 2, 2)
	var sump := Rect2i(9, 4, 2, 2)
	var gallery := Rect2i(11, 6, 4, 1)
	var pumps := Rect2i(11, 4, 2, 2)
	var power := Rect2i(13, 4, 2, 2)
	var lift_lobby := Rect2i(9, 8, 1, 1)
	# Shared edges are built once, by the room on the north or east side of the edge, so the
	# merged mesh has one wall per edge rather than two shells back to back.
	_room(lobby, U1, LOW, {}, {RoomBuilder.Side.WEST: [0, 1], RoomBuilder.Side.NORTH: [0, 1],
			RoomBuilder.Side.SOUTH: [0, 1], RoomBuilder.Side.EAST: [0]})
	_room(sump, U1, LOW,
			{RoomBuilder.Side.SOUTH: [0], RoomBuilder.Side.WEST: [1]},
			{RoomBuilder.Side.EAST: [0, 1]})
	_room(gallery, U1, LOW, {RoomBuilder.Side.WEST: [0]},
			{RoomBuilder.Side.NORTH: [0, 1, 2, 3]})
	_room(pumps, U1, LOW, {RoomBuilder.Side.SOUTH: [0]}, {RoomBuilder.Side.EAST: [0, 1]})
	_room(power, U1, LOW, {RoomBuilder.Side.SOUTH: [0]})
	_room(lift_lobby, U1, LOW, {RoomBuilder.Side.NORTH: [0]}, {RoomBuilder.Side.EAST: [0]})
	# The lobby's own skin: the tower wall leaves a doorway on its west side, and the gallery
	# door is cut in the wall the gallery builds, so the lobby only paints and lights.

	# The lobby: a plant board, a fire point, cable trays overhead, the depth stencil on the wall.
	_landing(_local(38.0, U1, 26.0), "-32 m", "U1 // SERVICE", Color("22E0D6"))
	for i in 3:
		asm.prop("cable_tray_4m", _local(37.0 + i * 4.0, U1 + 2.7, 27.0), 0.0)
	asm.prop("terminal_console", _local(37.2, U1, 26.0), PI * 0.5)
	asm.prop("cover_low", _local(42.0, U1, 30.0), PI * 0.5)
	asm.light(_local(40.0, U1 + 2.7, 28.0), Color("22E0D6"), 4.2, 9.0, true)
	asm.sign("SERVICE DECK // U1", _local(43.9, U1 + 2.2, 28.0), -PI * 0.5, 84,
			Color("22E0D6"), true)

	# The sump room: the service water. A standing pool, four pumps on skids, drip trays, and the
	# pipe run that comes down from the works above.
	_water(_local(40.0, U1 - 0.02, 20.0), 7.6)
	for entry in [[45.0, 17.5, 0.0], [45.0, 21.0, PI], [50.0, 17.5, 0.0], [50.0, 21.0, PI]]:
		asm.prop("pump_skid", _local(entry[0], U1, entry[1]), float(entry[2]))
	for i in 2:
		asm.prop("pipe_bundle_4m", _local(41.0, U1 + 1.4 + i * 0.9, 17.6), 0.0)
	asm.prop("pipe_bundle_4m", _local(37.0, U1 + 2.3, 22.0), PI * 0.5)
	asm.light(_local(40.0, U1 + 2.7, 18.0), Color("35D5D1"), 4.6, 10.0, true)
	asm.light(_local(41.0, U1 + 2.7, 23.0), Color("BFE9F2"), 1.6, 8.0, false)
	# Sparks on the pump terminal boxes: the deck is wet and the power is old.
	for at in [[44.4, 16.8], [50.4, 21.8]]:
		sparks.spawn("junction", Transform3D(Basis(), _world(at[0], U1 + 0.75, at[1])))
	_drips(Vector3(38.0, U1 + LOW - 0.1, 19.0), 5.0)
	_drips(Vector3(42.0, U1 + LOW - 0.1, 23.0), 4.0)
	# The service drop lands here: the parkour route from the core deck and the shaft length.
	asm.sign("SERVICE SHAFT", _local(35.9, U1 + 2.0, 20.0), PI * 0.5, 62, Color("C8FF1E"), true)
	hooks["sump"] = asm.grid_origin + Vector3(40.0, U1 + 0.1, 20.0)

	# The gallery: 16 m of 4 m wide corridor with the cable trays, the ducts and a pair of
	# junction boxes, the tightest space in the level. Its lamps are the deck's teal, so the corridor
	# is a line of coloured pools under the trays rather than an evenly lit tube.
	for i in 4:
		asm.place_at("cable_tray_4m", _local(46.0 + i * 4.0, U1 + 2.7, 25.4), 0.0)
		asm.place_at("duct_4m", _local(46.0 + i * 4.0, U1 + 2.35, 26.6), 0.0)
	asm.prop("cover_high", _local(50.0, U1, 26.4), 0.0)
	asm.prop("cover_low", _local(56.0, U1, 25.2), PI * 0.5)
	asm.prop("crate_1_2", _local(58.0, U1, 27.0), 0.2)
	for i in 3:
		asm.light(_local(46.0 + i * 5.0, U1 + 2.7, 26.0), Color("35D5D1"), 4.0, 9.0, true)
	sparks.spawn("conduit", Transform3D(Basis(), _world(54.0, U1 + 2.4, 24.6)))
	_drips(Vector3(52.0, U1 + LOW - 0.1, 26.0), 3.5)

	# The pump hall: the big plant. Two skids, pressure vessels, valves and the wet floor.
	_water(_local(48.0, U1 - 0.02, 20.0), 6.8)
	asm.prop("pump_skid", _local(46.0, U1, 18.0), 0.0)
	asm.prop("pump_skid", _local(50.0, U1, 18.0), PI)
	asm.prop("pump_skid", _local(48.0, U1, 22.0), PI * 0.5)
	for i in 3:
		asm.place_at("pipe_bundle_4m", _local(45.2, U1 + 1.2 + i * 0.95, 20.0), PI * 0.5)
	asm.prop("rack_industrial", _local(51.0, U1, 22.6), PI)
	asm.light(_local(48.0, U1 + 2.7, 20.0), Color("35D5D1"), 4.6, 10.0, true)
	asm.sign("PUMPS // 01", _local(45.9, U1 + 2.2, 21.0), PI * 0.5, 70, Color("E6E8E3"), true)
	sparks.spawn("transformer", Transform3D(Basis(), _world(51.6, U1 + 0.4, 17.2)))
	hooks["pump_hall"] = asm.grid_origin + Vector3(48.0, U1 + 0.1, 20.0)

	# The power room: switchgear, the transformer bank and the board the sparks come off.
	for i in 3:
		asm.place_at("cable_tray_4m", _local(53.0 + i * 2.6, U1 + 2.4, 17.0), PI * 0.5)
		asm.prop("rack_industrial", _local(54.0 + i * 2.0, U1, 18.0), PI)
	asm.prop("terminal_console", _local(58.0, U1, 22.0), -PI * 0.5)
	asm.light(_local(56.0, U1 + 2.7, 20.0), Color("FF6A1A"), 4.4, 9.0, true)
	asm.sign("POWER // 11 kV", _local(55.0, U1 + 2.2, 22.8), 0.0, 72, Color("FF2A3D"), true)
	for at in [[56.0, 21.4], [52.4, 19.0]]:
		sparks.spawn("ceiling", Transform3D(Basis(), _world(at[0], U1 + LOW - 0.2, at[1])))
	_drips(Vector3(56.0, U1 + LOW - 0.1, 20.0), 3.0)
	hooks["power_room"] = asm.grid_origin + Vector3(56.0, U1 + 0.1, 20.0)


# --- U2: secure ----------------------------------------------------------------------------------

func _u2() -> void:
	var anteroom := Rect2i(9, 6, 2, 2)
	var records := Rect2i(9, 4, 2, 2)
	var containment := Rect2i(11, 5, 3, 3)
	var chamber := Rect2i(14, 5, 3, 3)
	_room(anteroom, U2, SECURE_H, {},
			{RoomBuilder.Side.WEST: [0, 1], RoomBuilder.Side.EAST: [0, 1],
			RoomBuilder.Side.NORTH: [1]})
	_room(records, U2, SECURE_H, {RoomBuilder.Side.SOUTH: [1]},
			{RoomBuilder.Side.EAST: [1]})
	_room(containment, U2, SECURE_H, {RoomBuilder.Side.WEST: [1]},
			{RoomBuilder.Side.EAST: [1]})
	_room(chamber, U2, CHAMBER_H, {RoomBuilder.Side.WEST: [1]})

	# The anteroom: the lock. A poured vault frame with its disc standing open behind the sector
	# door, hazard floor, the depth stencil and the board that explains what is behind it.
	_landing(_local(38.0, U2, 26.0), "-40 m", "U2 // SECURE", Color("FF2A3D"))
	asm.place_at("vault_door", _local(44.0, U2, 26.0), -PI * 0.5)
	asm.prop("cover_high", _local(41.0, U2, 24.6), 0.0)
	asm.prop("cover_low", _local(38.0, U2, 29.0), PI * 0.5)
	# Red is the lock's warning, not the lock's light: at 4.8 the anteroom measured 49% red-dominant
	# pixels against a guide that spends at most 5% of a frame on signal colour, so the red spot is
	# the accent over a cool key.
	asm.light(_local(40.0, U2 + 2.7, 28.0), Color("FF2A3D"), 2.6, 9.0, true)
	asm.light(_local(40.0, U2 + 2.7, 25.0), Color("BFE9F2"), 3.4, 9.0, true)
	asm.sign("VAULT 02 // SECURE", _local(43.9, U2 + 2.2, 29.0), -PI * 0.5, 66, Color("FF2A3D"),
			true)
	asm.sign("T2 CLEARANCE", _local(43.9, U2 + 1.3, 29.0), -PI * 0.5, 44, Color("FFD21F"), true)
	hooks["vault_gate"] = asm.grid_origin + Vector3(44.0, U2, 26.0)

	# Records: lockers, a desk and the duty terminal — the paper trail that explains the vault.
	for i in 3:
		asm.prop("rack_industrial", _local(38.0 + i * 1.4, U2, 17.2), 0.0)
	asm.prop("terminal_console", _local(41.4, U2, 21.0), PI)
	asm.prop("crate_1_2", _local(37.2, U2, 22.4), 0.3)
	asm.light(_local(40.0, U2 + 2.7, 20.0), Color("22E0D6"), 3.8, 8.0, true)
	asm.sign("RECORDS // U2", _local(40.0, U2 + 2.2, 23.9), 0.0, 62, Color("E6E8E3"), true)

	# Containment: six cells down the north wall, lit red, with the walk lane between them and the
	# cover the fight is fought over. This is the tightest fighting on the map.
	for i in 3:
		asm.place_at("containment_cell_4m", _local(46.0 + i * 4.0, U2, 20.0), 0.0)
	for i in 2:
		asm.place_at("catwalk_4m", _local(48.0 + i * 4.0, U2 + 2.4, 26.0), 0.0)
		asm.place_at("rail_4m", _local(48.0 + i * 4.0, U2 + 2.4, 26.6), 0.0)
	asm.prop("cover_high", _local(50.0, U2, 28.0), 0.0)
	asm.prop("cover_low", _local(54.0, U2, 24.0), PI * 0.5)
	asm.prop("crate_1_2", _local(45.0, U2, 30.0), 0.2)
	for i in 3:
		asm.light(_local(46.0 + i * 5.0, U2 + 2.7, 24.0), Color("FF2A3D"), 3.4, 8.0, true)
	asm.sign("CONTAINMENT", _local(44.1, U2 + 2.2, 30.4), PI * 0.5, 68, Color("FF2A3D"), true)
	asm.decal("res://materials/textures/decal_hazard.png", _local(56.0, U2 + 0.06, 22.0), 0.0,
			Vector3(8.0, 1.0, 6.0))
	_drips(Vector3(50.0, U2 + SECURE_H - 0.1, 24.0), 4.0)
	hooks["containment"] = asm.grid_origin + Vector3(50.0, U2 + 0.1, 26.0)

	# The bomb chamber: three-storey-high caged breacher on its cradle, hazard everywhere, the
	# warmest light in the level on the one object the mission is about.
	asm.prop("floor_4x4_hazard", _local(62.0, U2 + 0.32, 26.0), 0.0)
	for k in 4:
		var a := k * PI * 0.5 + PI * 0.25
		asm.prop("crate_1_2", _local(62.0 + cos(a) * 2.0, U2, 26.0 + sin(a) * 2.0), a)
	asm.prop("column_4m", _local(58.0, U2, 21.0), 0.0)
	asm.prop("column_4m", _local(66.0, U2, 21.0), 0.0)
	asm.prop("column_4m", _local(58.0, U2, 31.0), 0.0)
	asm.prop("column_4m", _local(66.0, U2, 31.0), 0.0)
	asm.prop("catwalk_4m", _local(60.0, U2 + 2.6, 30.0), 0.0)
	asm.prop("catwalk_4m", _local(64.0, U2 + 2.6, 30.0), 0.0)
	asm.prop("rail_4m", _local(62.0, U2 + 2.6, 30.6), 0.0)
	asm.prop("terminal_console", _local(58.0, U2, 24.0), PI * 0.5)
	asm.prop("terminal_console", _local(66.0, U2, 24.0), -PI * 0.5)
	asm.prop("cover_high", _local(58.4, U2, 28.6), PI * 0.5)
	asm.spot(_local(62.0, U2 + CHAMBER_H - 0.3, 26.0), Color("FFE7C4"), 6.0, 16.0, 62.0)
	# The chamber's own wash, so the three bays off the cradle are not black behind their pools.
	asm.omni(_local(62.0, U2 + 2.9, 26.0), Color("FFD9A8"), 3.4, 12.0)
	asm.omni(_local(65.0, U2 + 2.2, 28.5), Color("FFD9A8"), 1.8, 8.0)
	asm.omni(_local(66.0, U2 + 1.5, 23.0), Color("FFD9A8"), 1.6, 7.0)
	for bx in [58.5, 65.5]:
		asm.light(_local(bx, U2 + 3.0, 30.0), Color("FF2A3D"), 2.6, 9.0, true)
	asm.sign("ORDNANCE // CORE 02", _local(62.0, U2 + 2.9, 31.9), 0.0, 84, Color("FFD21F"), true)
	asm.sign("DO NOT SEAL", _local(62.0, U2 + 2.2, 31.9), 0.0, 54, Color("FF2A3D"), true)
	asm.decal("res://materials/textures/decal_hazard.png", _local(62.0, U2 + 0.06, 26.0), 0.0,
			Vector3(12.0, 1.0, 8.0))
	sparks.spawn("ceiling", Transform3D(Basis(), _world(60.0, U2 + CHAMBER_H - 0.2, 23.0)))
	hooks["bomb"] = asm.grid_origin + Vector3(62.0, U2 + 0.78, 26.0)
	hooks["chamber"] = asm.grid_origin + Vector3(62.0, U2 + 0.1, 29.0)


# --- dressing helpers ----------------------------------------------------------------------------

## Facility-local metres. `RoomBuilder` adds `grid_origin` itself when it places a piece, a light, a
## sign or a decal, so handing it a world position put every prop, every practical and every stencil
## on both sub-levels a whole facility origin (100 m east, 122 m south) away from the rooms they
## belong to -- the decks were built, lit by nothing but their own emissive ceilings and the sky above.
func _local(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, y, z)


## World metres, for the nodes this file adds itself instead of through the builder.
func _world(x: float, y: float, z: float) -> Vector3:
	return asm.grid_origin + Vector3(x, y, z)


## A shallow standing pool: the marsh water shader at close range, 6 cm deep, no collision. The
## reflection reads as damp concrete better than any amount of grime decal.
func _water(at: Vector3, size: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://levels/island/water.gdshader")
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.position = asm.grid_origin + at
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	asm.parent.add_child(node)


## Dripping water from a ceiling point: square droplets, short fall, additive, so the light picks
## up the fall without a smoke puff.
func _drips(at: Vector3, spread: float) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = 14
	particles.lifetime = 1.6
	particles.preprocess = 0.8
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(spread, 0.05, spread)
	process.direction = Vector3.DOWN
	process.spread = 4.0
	process.initial_velocity_min = 0.2
	process.initial_velocity_max = 0.6
	process.gravity = Vector3(0.0, -9.8, 0.0)
	particles.process_material = process
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.035, 0.16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color("BFE9F2")
	mat.emission_enabled = true
	mat.emission = Color("BFE9F2")
	mat.emission_energy_multiplier = 1.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	particles.draw_pass_1 = mesh
	particles.position = asm.grid_origin + at
	particles.visibility_aabb = AABB(Vector3(-spread, -3.0, -spread),
			Vector3(spread * 2.0, 3.5, spread * 2.0))
	asm.parent.add_child(particles)
