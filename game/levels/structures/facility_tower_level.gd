## Showcase: a Wardens facility hall and the floors above it.
##
## A playable slice of the tall-facility kit (CAPY-20): a server hall on the ground floor, a control
## room above it, an observation deck on the roof, an external service gantry, a stair and shaft
## spine, and the faction's big antechamber doorway with its clearance reader. The hall's conduit
## junctions, its transformer bank and a damaged ceiling panel spark; the Wardens' stencils and
## clearance markers are on the walls and the door.
##
## Grid: 6 m bay, 4.5 m floor to floor. The route is roughly 105 m: entry, hall, stair, control
## room, gantry walk, roof deck.
extends StructureShowcase

const BAY := 6.0
const LEVEL := 4.5


func kit_id() -> String:
	return "facility"


func ground() -> Dictionary:
	# Wardens apron: a clean, cold slab under the tower.
	return {"height": -0.4, "colour": Color("323739"), "roughness": 0.88, "size": 260.0}


func spawn_point() -> Vector3:
	return Vector3(13.0, 1.0, 15.0)


func build_world() -> void:
	hooks["spawn_yaw"] = PI
	_floors()
	_shell()
	_hall()
	_control_room()
	_roof()
	_lighting()
	_electricity()
	hooks["route_length"] = 106.0
	hooks["hall"] = Vector3(9.0, 0.0, 9.0)
	hooks["control_room"] = Vector3(9.0, LEVEL, 9.0)
	hooks["observation"] = Vector3(9.0, LEVEL * 2, 3.0)


func _floors() -> void:
	# Levels 0 and 1 are floored except over the stair shaft (cells (0,0) and (0,1)).
	for f in 2:
		var y := f * LEVEL
		for j in 3:
			for i in 3:
				if f > 0 and i == 0 and j < 2:
					continue
				var piece := "floor_6x6"
				if i == 2 and j == 2:
					piece = "floor_6x6_cobalt"
				elif (i + j) % 3 == 2:
					piece = "floor_6x6_grated"
				builder.place(piece, builder.cell_xform(Vector2i(i, j), y))
		# Columns at the bay corners and the ceiling over every floored cell.
		for j in 4:
			for i in 4:
				if (i % 3 == 0) and (j % 3 == 0):
					builder.place("column_4x4",
							Transform3D(Basis(), Vector3(i * BAY, y, j * BAY)))
		for j in 3:
			for i in 3:
				if f > 0 and i == 0 and j < 2:
					continue
				var ceiling := "ceiling_6x6" if (i + j) % 4 != 2 else "ceiling_6x6_plain"
				builder.place(ceiling, builder.cell_xform(Vector2i(i, j), y + LEVEL - 0.3))
	# The stair spine in the shaft cells, one flight per level.
	for f in 2:
		var base := Vector3(3.0, f * LEVEL, 0.8)
		builder.place("gantry_stair_4m5", Transform3D(Basis(), base))
		builder.step_colliders(Transform3D(Basis(), base), 18, 0.25, 0.36, 1.4)
		builder.place("rail_6m", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(6.2, f * LEVEL, 3.4)))


func _shell() -> void:
	for f in 2:
		var y := f * LEVEL
		for i in 3:
			builder.place("wall_6x4" if i != 1 else "wall_6x4_wardens",
					builder.edge_xform(Vector2i(i, 0), 0, y))
			if not (f == 0 and i == 2):
				builder.place("wall_6x4_teal" if i == 1 else "wall_6x4",
						builder.edge_xform(Vector2i(i, 2), 1, y))
		builder.place("wall_6x4_cobalt", builder.edge_xform(Vector2i(0, 1), 2, y))
		builder.place("wall_6x4", builder.edge_xform(Vector2i(2, 1), 3, y))
	# Ground floor entrance: the antechamber doorway with the clearance reader on its jamb, and a
	# heavy leaf standing open.
	builder.place("wall_antechamber_6x4", builder.edge_xform(Vector2i(2, 2), 1, 0.0))
	builder.door("door_leaf_facility", Transform3D(Basis(), Vector3(13.3, 0.0, 18.0)),
			{"open_angle": 88.0, "label": "BAY 07 // HALL"})
	builder.place("reader_clearance", Transform3D(Basis(Vector3.UP, PI), Vector3(14.1, 1.1, 17.85)))
	# Level 1: the antechamber out onto the east gantry.
	builder.place("wall_antechamber_6x4", builder.edge_xform(Vector2i(2, 1), 3, LEVEL))
	builder.door("door_leaf_facility",
			Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(18.0, LEVEL, 9.0 - 1.7)),
			{"open_angle": -88.0, "label": "GANTRIES"})
	builder.place("reader_clearance", Transform3D(Basis(Vector3.UP, -PI * 0.5),
			Vector3(17.85, LEVEL + 1.1, 8.1)))


func _hall() -> void:
	# Server rows: two aisles of racks down the hall, pods at the head, a console at the door.
	for i in 3:
		builder.place("server_rack", Transform3D(Basis(Vector3.UP, PI * 0.5),
				Vector3(4.6 + i * 1.5, 0.0, 6.2)))
		builder.place("server_rack", Transform3D(Basis(Vector3.UP, -PI * 0.5),
				Vector3(4.6 + i * 1.5, 0.0, 11.8)))
	for i in 2:
		builder.place("server_rack", Transform3D(Basis(Vector3.UP, PI * 0.5),
				Vector3(4.6 + i * 1.5, 0.0, 9.0)))
	builder.place("server_pod", Transform3D(Basis(), Vector3(9.0, 0.0, 6.0)))
	builder.place("server_pod", Transform3D(Basis(), Vector3(15.0, 0.0, 6.0)))
	builder.place("control_console_wide", Transform3D(Basis(Vector3.UP, PI * 0.5),
			Vector3(15.0, 0.0, 15.6)))
	builder.place("terminal_6m", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3.1, 0.0, 13.6)))
	builder.place("duct_6m", Transform3D(Basis(), Vector3(9.0, 3.9, 3.2)))
	builder.place("conduit_6m", Transform3D(Basis(Vector3.UP, PI), Vector3(9.0, 3.6, 15.0)))
	for i in 3:
		builder.place("conduit_6m", Transform3D(Basis(Vector3.UP, PI * 0.5),
				Vector3(3.2, 1.2, 4.0 + i * 6.0)))
	builder.place("cov_low", Transform3D(Basis(), Vector3(15.0, 0.0, 12.0)))
	builder.place("cov_high", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(12.0, 0.0, 15.0)))
	builder.place("crate_1_2", Transform3D(Basis(Vector3.UP, 0.4), Vector3(16.6, 0.0, 16.6)))
	builder.place("barrel_0_6", Transform3D(Basis(), Vector3(17.2, 0.0, 14.6)))


func _control_room() -> void:
	var y := LEVEL
	builder.place("control_console_wide", Transform3D(Basis(Vector3.UP, PI), Vector3(9.0, y, 12.5)))
	builder.place("control_console_wide", Transform3D(Basis(), Vector3(9.0, y, 6.0)))
	builder.place("terminal_6m", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(15.4, y, 9.0)))
	builder.place("cov_high", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(6.0, y, 9.0)))
	builder.place("crate_1_2", Transform3D(Basis(Vector3.UP, 0.9), Vector3(13.4, y, 6.4)))
	for i in 2:
		builder.place("server_rack", Transform3D(Basis(Vector3.UP, PI * 0.5),
				Vector3(12.4 + i * 1.4, y, 3.4)))
	# Interior partition wall making the control room a room inside the floor plate.
	builder.place("wall_6x4_cobalt", Transform3D(Basis(Vector3.UP, PI * 0.5),
			Vector3(12.0, y, 9.0)))


func _roof() -> void:
	var y := LEVEL * 2
	# Observation deck on the north bay, a gantry run along the east face at control level.
	builder.place("observation_deck_6x6", builder.cell_xform(Vector2i(1, 0), y))
	builder.place("floor_6x6", builder.cell_xform(Vector2i(0, 0), y))
	builder.place("floor_6x6", builder.cell_xform(Vector2i(2, 0), y))
	builder.place("cov_low", Transform3D(Basis(), Vector3(9.0, y, 1.6)))
	builder.place("rail_6m", Transform3D(Basis(), Vector3(9.0, y, 5.8)))
	for i in 2:
		builder.place("gantry_6m", Transform3D(Basis(Vector3.UP, PI * 0.5),
				Vector3(19.6, LEVEL, 6.0 + i * 6.0)))
	for z in [3.0, 9.0]:
		builder.place("beam_6m", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(18.0, LEVEL + 3.9, z)))


func _lighting() -> void:
	for cell in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 0)]:
		builder.fixture("light_strip_6m", builder.cell_xform(cell, LEVEL - 0.42),
				{"energy": 2.2, "range": 9.0, "colour": Color("E8F4F8")})
	for cell in [Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, 2)]:
		builder.fixture("light_strip_6m", builder.cell_xform(cell, LEVEL * 2 - 0.42),
				{"energy": 1.8, "range": 8.0, "colour": Color("E8F4F8")})
	for cell in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2)]:
		builder.fixture("light_downlight", builder.cell_xform(cell, 3.62),
				{"energy": 1.4, "range": 6.0, "spot": true, "colour": Color("DFF6FF")})
	builder.fixture("light_emergency", Transform3D(Basis(Vector3.UP, PI),
			Vector3(11.0, 2.2, 17.9)),
			{"energy": 0.9, "range": 5.0, "colour": Color("FF2A3D"), "flicker": 0.15})
	builder.fixture("light_emergency", Transform3D(Basis(Vector3.UP, -PI * 0.5),
			Vector3(17.9, LEVEL + 2.2, 11.0)),
			{"energy": 0.8, "range": 4.5, "colour": Color("C8FF1E"), "flicker": 0.1})
	builder.fixture("light_downlight", Transform3D(Basis(), Vector3(9.0, LEVEL * 2 + 4.0, 3.0)),
			{"energy": 2.0, "range": 9.0, "spot": true, "colour": Color("DFF6FF")})


func _electricity() -> void:
	# The hall's failing services: two junctions, a torn run in the aisle, a transformer bank and a
	# dropped ceiling panel over the pods.
	sparks.spawn("junction", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3.35, 0.0, 7.2)))
	sparks.spawn("junction", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3.35, 0.0, 13.2)))
	sparks.spawn("conduit", Transform3D(Basis(Vector3.UP, PI), Vector3(12.0, 1.2, 15.1)))
	sparks.spawn("transformer", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(16.9, 0.0, 8.4)))
	sparks.spawn("ceiling", Transform3D(Basis(), Vector3(9.0, LEVEL - 0.32, 12.4)))
	sparks.spawn("junction", Transform3D(Basis(Vector3.UP, PI), Vector3(12.6, LEVEL, 15.6)))
	sparks.spawn("conduit", Transform3D(Basis(), Vector3(9.0, LEVEL - 0.6, 9.0)))
