## Showcase: the oil platform deck.
##
## A playable slice of the oil platform kit (CAPY-20): a boat landing and gangway, a 24 x 24 m deck
## on steel lattice, a pump control room and crew quarters you can walk into, a caged-ladder spine,
## a stair up to the topside mezzanine, the tank and pump-jack plant, and the derrick crown. The
## deck's junction boxes and torn cable runs spark on their own timers.
##
## Grid: 4 m deck module, 3.6 m deck to deck. The route runs roughly 100 m of walking, about 55 s at
## the controller's walk speed and 25 s at a sprint, plus the time spent inside the rooms.
extends StructureShowcase

const M := 4.0
const LEVEL := 3.6


func kit_id() -> String:
	return "oil"


func ground() -> Dictionary:
	# The platform stands in open water: a sea plane, so the lattice emerges from something.
	return {"height": -6.0, "colour": Color("1E2E31"), "roughness": 0.18, "metallic": 0.35,
			"size": 320.0}


func spawn_point() -> Vector3:
	return Vector3(6.0, 1.0, -6.0)


func build_world() -> void:
	hooks["spawn_yaw"] = PI
	_deck()
	_substructure()
	_mezzanine()
	_control_room()
	_crew_quarters()
	_plant()
	_lighting()
	_electricity()
	hooks["route_length"] = 102.0
	hooks["topside"] = Vector3(20.0, LEVEL, 10.0)
	hooks["control_room"] = Vector3(8.0, 0.0, 8.0)
	hooks["derrick"] = Vector3(20.0, 0.0, 4.0)


func _deck() -> void:
	for j in 6:
		for i in 6:
			var piece := "deck_4x4"
			if (i == 0 or i == 5 or j == 0 or j == 5) and (i + j) % 3 == 0:
				piece = "deck_4x4_hazard"
			elif (i + j) % 7 == 3:
				piece = "deck_4x4_grate"
			elif i == 2 and j == 3:
				piece = "deck_4x4_hatch"
			builder.place(piece, builder.cell_xform(Vector2i(i, j), 0.0))
	# Boat landing two cells south of the deck, joined to it by the gangway.
	for i in [1, 2]:
		builder.place("deck_4x4_grate", builder.cell_xform(Vector2i(i, -2), 0.0))
	builder.place("rail_4m", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(4.0, 0.0, -6.0)))
	builder.place("rail_4m", Transform3D(Basis(), Vector3(8.0, 0.0, -8.0)))
	builder.place("gangway_6m", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(8.0, 0.0, -3.0)))
	# Deck-edge rails where the platform ends and the sea is below.
	for i in [0, 3, 4]:
		builder.place("rail_4m", Transform3D(Basis(), Vector3(i * M + 2.0, 0.0, 0.0)))
	for j in [1, 2, 4]:
		builder.place("rail_4m", Transform3D(Basis(Vector3.UP, PI * 0.5),
				Vector3(0.0, 0.0, j * M + 2.0)))
	for j in [1, 3, 4]:
		builder.place("rail_4m", Transform3D(Basis(Vector3.UP, PI * 0.5),
				Vector3(24.0, 0.0, j * M + 2.0)))


func _substructure() -> void:
	# The platform sits on a lattice: truss bands under the deck and columns down into the fog.
	for j in 6:
		for i in 6:
			if i % 2 == 0 and j % 2 == 0:
				builder.place("lattice_frame_4x4", builder.cell_xform(Vector2i(i, j), 0.0))
	for j in [0, 2, 4]:
		for i in [0, 2, 4]:
			builder.place("lattice_column_3m6", builder.cell_xform(Vector2i(i, j), -LEVEL), false)
	# Pipework along the west edge and the derrick's supply lines.
	for j in [1, 2, 3]:
		builder.place("pipe_run_4m", builder.cell_xform(Vector2i(0, j), 0.0))
	builder.place("pipe_riser_3m6", builder.cell_xform(Vector2i(0, 4), 0.0))


func _mezzanine() -> void:
	# Topside: an L of deck at 3.6 m over the east end, reached by the stair from the south.
	for cell in [Vector2i(4, 2), Vector2i(5, 2), Vector2i(5, 3)]:
		builder.place("deck_4x4_grate", builder.cell_xform(cell, LEVEL))
		builder.place("lattice_frame_4x4", builder.cell_xform(cell, LEVEL))
	for corner in [Vector3(16.4, 0, 8.4), Vector3(23.6, 0, 8.4), Vector3(23.6, 0, 15.6)]:
		builder.place("lattice_column_3m6", Transform3D(Basis(), corner))
	# Rails on the open sides of the mezzanine; the south edge stays clear for the stair.
	for x in [18.0, 22.0]:
		builder.place("rail_4m", Transform3D(Basis(), Vector3(x, LEVEL, 8.0)))
	builder.place("rail_4m", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(16.0, LEVEL, 10.0)))
	for z in [10.0, 14.0]:
		builder.place("rail_4m", Transform3D(Basis(Vector3.UP, PI * 0.5),
				Vector3(24.0, LEVEL, z)))
	# Stair from the deck up to the mezzanine's south edge: base 5.6 m back, rising -Z.
	builder.stairs("stairs_3m6", Transform3D(Basis(), Vector3(18.0, 0.0, 17.6)), 14, 0.25, 0.40,
			1.2)
	# A catwalk west off the mezzanine, ending over the control room roof: drop down to it, then
	# to the deck, which is the level's second route down.
	builder.place("catwalk_4m", Transform3D(Basis(), Vector3(14.0, LEVEL, 10.0)))
	builder.place("catwalk_4m", Transform3D(Basis(), Vector3(10.0, LEVEL, 10.0)))
	# The catwalk's far end is bracketed off the mezzanine lattice; nothing may stand inside the
	# pump control room below it.
	builder.place("lattice_column_3m6", Transform3D(Basis(), Vector3(16.3, 0.0, 10.0)))


func _control_room() -> void:
	var room := Rect2i(1, 1, 2, 2)
	builder.wall_run(room, 0, 0.0, "wall_cabin_4x4_window")
	builder.wall_run(room, 1, 0.0, "wall_cabin_4x4_window", [0])
	builder.wall_run(room, 2, 0.0, "wall_cabin_4x4")
	builder.wall_run(room, 3, 0.0, "wall_cabin_4x4")
	# The door: its frame replaces the first cell of the south wall.
	builder.place("wall_cabin_door_4x4", builder.edge_xform(Vector2i(1, 2), 1, 0.0))
	builder.door("door_leaf_cabin", Transform3D(Basis(), Vector3(5.475, 0.0, 12.0)),
			{"open_angle": 96.0, "label": "PUMP CONTROL"})
	for cell in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)]:
		builder.place("ceiling_cabin_4x4", builder.cell_xform(cell, 2.84))
		builder.place("cabin_roof_4x4", builder.cell_xform(cell, 2.94))
	# Plant and furniture: console facing the door, manifold, skid, crates.
	builder.place("control_console", Transform3D(Basis(Vector3.UP, PI), Vector3(6.0, 0.0, 5.2)))
	builder.place("valve_manifold", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(11.0, 0.0, 9.0)))
	builder.place("skid_pump", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(10.0, 0.0, 5.4)))
	builder.place("crate_1_2", Transform3D(Basis(Vector3.UP, 0.4), Vector3(5.2, 0.0, 10.6)))
	builder.place("pipe_riser_3m6", Transform3D(Basis(), Vector3(11.4, 0.0, 11.4)))



func _crew_quarters() -> void:
	var cell := Vector2i(1, 4)
	builder.place("wall_cabin_4x4_window", builder.edge_xform(cell, 0, 0.0))
	builder.wall_run(Rect2i(cell.x, cell.y, 1, 1), 2, 0.0, "wall_cabin_4x4")
	builder.wall_run(Rect2i(cell.x, cell.y, 1, 1), 3, 0.0, "wall_cabin_4x4")
	builder.place("wall_cabin_door_4x4", builder.edge_xform(cell, 1, 0.0))
	builder.door("door_leaf_cabin", Transform3D(Basis(), Vector3(5.475, 0.0, 20.0)),
			{"open_angle": 96.0, "label": "CREW"})
	builder.place("ceiling_cabin_4x4", builder.cell_xform(cell, 2.84))
	builder.place("cabin_roof_4x4", builder.cell_xform(cell, 2.94))
	builder.place("bunk_unit", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(5.0, 0.0, 17.0)))
	builder.place("barrel_0_6", Transform3D(Basis(), Vector3(7.2, 0.0, 18.2)))
	builder.place("crate_1_2", Transform3D(Basis(Vector3.UP, 0.2), Vector3(4.9, 0.0, 19.2)))


func _plant() -> void:
	builder.place("storage_tank", Transform3D(Basis(), Vector3(8.0, 0.0, 21.0)))
	builder.place("pump_jack", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(20.0, 0.0, 20.0)))
	builder.place("pump_jack", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(20.0, 0.0, 15.5)))
	builder.place("derrick_section_4m", Transform3D(Basis(), Vector3(20.0, 0.0, 4.0)))
	builder.place("derrick_section_4m", Transform3D(Basis(), Vector3(20.0, 4.0, 4.0)))
	builder.place("derrick_section_4m", Transform3D(Basis(), Vector3(20.0, 8.0, 4.0)))
	builder.place("derrick_crown_4m", Transform3D(Basis(), Vector3(20.0, 12.0, 4.0)))
	builder.place("beacon_mast_6m", Transform3D(Basis(), Vector3(2.5, 0.0, 2.5)))
	builder.place("valve_manifold", Transform3D(Basis(Vector3.UP, PI), Vector3(13.5, 0.0, 2.2)))
	builder.place("skid_pump", Transform3D(Basis(), Vector3(13.0, 0.0, 15.0)))
	for i in 3:
		builder.place("barrel_0_6", Transform3D(Basis(), Vector3(4.4 + i * 0.9, 0.0, 13.6)))


func _lighting() -> void:
	# Control room: cool tubes on the ceiling and a work light over the console.
	builder.fixture("light_ceiling_tube", Transform3D(Basis(), Vector3(8.0, 2.72, 6.0)),
			{"energy": 3.4, "range": 8.0, "at": Vector3(0, -0.15, 0)})
	builder.fixture("light_ceiling_tube", Transform3D(Basis(), Vector3(8.0, 2.72, 10.0)),
			{"energy": 3.0, "range": 7.5, "at": Vector3(0, -0.15, 0)})
	builder.fixture("light_ceiling_tube", Transform3D(Basis(Vector3.UP, PI * 0.5),
			Vector3(5.0, 2.72, 8.0)), {"energy": 2.4, "range": 6.5, "at": Vector3(0, -0.15, 0)})
	builder.fixture("light_emergency", Transform3D(Basis(Vector3.UP, PI), Vector3(8.0, 1.9, 12.1)),
			{"energy": 0.8, "range": 4.0, "colour": Color("FF2A3D"), "flicker": 0.12})
	# Crew quarters and the topside floods.
	builder.fixture("light_ceiling_tube", Transform3D(Basis(), Vector3(6.0, 2.72, 17.6)),
			{"energy": 2.6, "range": 7.0, "at": Vector3(0, -0.15, 0)})
	builder.fixture("light_emergency", Transform3D(Basis(), Vector3(4.2, 1.9, 17.0)),
			{"energy": 0.7, "range": 3.5, "colour": Color("FF2A3D"), "flicker": 0.1})
	for pos in [Vector3(17.0, LEVEL, 12.6), Vector3(23.0, LEVEL, 8.6)]:
		builder.place("beacon_mast_6m", Transform3D(Basis(), pos))
		builder.fixture("light_flood", Transform3D(Basis(Vector3.UP, PI), pos + Vector3(0, 1.2, 0.0)),
				{"energy": 2.4, "range": 14.0, "spot": false, "at": Vector3(0, 0, -0.3)})
	builder.fixture("light_flood", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(24.0, 3.2, 20.0)),
			{"energy": 2.0, "range": 12.0})


func _electricity() -> void:
	# Junction boxes in the control room and at the crew door, a torn cable run on the deck wall,
	# and the derrick's transformer spur. Every one of them is a reusable spark scene.
	sparks.spawn("junction", Transform3D(Basis(), Vector3(11.55, 0.0, 10.0)))
	sparks.spawn("junction", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(5.35, 0.0, 3.2)))
	sparks.spawn("conduit", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(9.2, 1.7, 12.15)))
	sparks.spawn("transformer", Transform3D(Basis(), Vector3(17.4, 0.0, 4.6)))
	sparks.spawn("ceiling", Transform3D(Basis(Vector3.UP, 0.6), Vector3(9.4, 2.84, 9.6)))
