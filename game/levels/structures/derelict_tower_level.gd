## Showcase: a derelict office floor and the tower above it.
##
## A playable slice of the abandoned-tall-buildings kit (CAPY-20): three floors of open plate on an
## 18 x 18 m footprint, an open stairwell you climb floor by floor, a collapsed slab you can drop
## through or jump across, a service shaft, broken curtain walls, and a roof with plant rooms,
## water tank and parapet. Wind-blown dust, hanging conduit and ceiling panels spark on their own.
##
## Grid: 6 m bay, 3.6 m floor to floor. The route is roughly 110 m: entry, ground plate, stair to
## level 1, the collapsed slab, stair to level 2, the balcony walk, stair to the roof, plant room.
extends StructureShowcase

const BAY := 6.0
const LEVEL := 3.6
const FLOORS := 3


func kit_id() -> String:
	return "derelict"


func ground() -> Dictionary:
	# The tower stands on a wrecked slab, not in fog.
	return {"height": -0.4, "colour": Color("2B2C28"), "roughness": 0.95, "size": 260.0}


func spawn_point() -> Vector3:
	return Vector3(15.0, 1.0, 15.0)


func build_world() -> void:
	hooks["spawn_yaw"] = PI
	_floors()
	_stair_core()
	_perimeter()
	_interiors()
	_roof()
	_lighting()
	_electricity()
	hooks["route_length"] = 112.0
	hooks["collapsed_slab"] = Vector3(15.0, LEVEL, 9.0)
	hooks["roof"] = Vector3(9.0, LEVEL * FLOORS, 9.0)


func _cell(i: int, j: int, y: float) -> Vector3:
	return Vector3((i + 0.5) * BAY, y, (j + 0.5) * BAY)


func _floors() -> void:
	# Cell (0, 0) stays open at every level: it is the stairwell.
	for f in FLOORS:
		var y := f * LEVEL
		for j in 3:
			for i in 3:
				if i == 0 and j == 0:
					continue
				var piece := "slab_6x6"
				if f == 1 and i == 2 and j == 1:
					piece = "slab_6x6_broken"
				elif (i + j) % 4 == 1:
					piece = "slab_6x6_hazard"
				builder.place(piece, builder.cell_xform(Vector2i(i, j), y))
	# Columns at every bay corner intersection, on each level.
	for f in FLOORS:
		for j in 4:
			for i in 4:
				if (i == 0 or i == 3) and (j == 0 or j == 3):
					continue
				builder.place("column_3m6", Transform3D(Basis(), Vector3(i * BAY, f * LEVEL, j * BAY)))
		builder.place("column_3m6", Transform3D(Basis(), Vector3(0.6, f * LEVEL, 0.6)))
		builder.place("column_3m6", Transform3D(Basis(), Vector3(BAY * 3 - 0.6, f * LEVEL, 0.6)))


func _stair_core() -> void:
	for f in FLOORS:
		var base := Vector3(3.0, f * LEVEL, 0.7)
		builder.place("stair_core_flight", Transform3D(Basis(), base))
		builder.step_colliders(Transform3D(Basis(), base), 16, 0.225, 0.30, 1.8)
		# A rail down the open side of the shaft at each level.
		builder.place("rail_6m", Transform3D(Basis(Vector3.UP, -PI * 0.5),
				Vector3(6.0, f * LEVEL, 3.0)))
	# Two solid sides close the shaft so the flights read as a stairwell, not a ramp in space.
	for f in FLOORS:
		builder.place("wall_6x3_3", Transform3D(Basis(Vector3.UP, PI), Vector3(3.0, f * LEVEL, 0.1)))
		builder.place("wall_6x3_3", Transform3D(Basis(Vector3.UP, -PI * 0.5),
				Vector3(0.1, f * LEVEL, 3.0)))


func _perimeter() -> void:
	# Ground floor: solid and mostly boarded; upper floors: broken curtain wall.
	for f in FLOORS:
		var y := f * LEVEL
		var glazed := f > 0
		for i in 3:
			var front := "window_wall_6x3_3" if glazed else "wall_6x3_3"
			if f == 1 and i == 1:
				front = "wall_6x3_3_damaged"
			builder.place(front, builder.edge_xform(Vector2i(i, 0), 0, y))
			var south := "window_wall_6x3_3"
			if glazed and (f == 1 and i == 0 or f == 2 and i == 2):
				south = "window_wall_6x3_3_lit"
			builder.place(south if glazed else "wall_6x3_3",
					builder.edge_xform(Vector2i(i, 2), 1, y))
		for i in 3:
			var flank := "window_wall_6x3_3" if glazed else "wall_6x3_3"
			if f == 0 and i == 1:
				flank = "wall_6x3_3_damaged"
			builder.place(flank, builder.edge_xform(Vector2i(0, i), 2, y))
		builder.place("window_wall_6x3_3" if glazed else "wall_6x3_3",
				builder.edge_xform(Vector2i(2, 1), 3, y))
	# The entry: the ground floor's south wall becomes a doorway, its leaf standing open.
	builder.place("door_frame_6x3_3", builder.edge_xform(Vector2i(2, 2), 1, 0.0))
	var hinge := builder.edge_xform(Vector2i(2, 2), 1, 0.0) * Transform3D(Basis(), Vector3(-1.5, 0, 0))
	builder.door("door_leaf_derelict", hinge, {"open_angle": -94.0, "label": "L07 // OFFICES"})


func _interiors() -> void:
	# Ground plate: reception debris, a service counter, crates thrown by the wind.
	for i in 4:
		builder.place("debris_pile", Transform3D(Basis(Vector3.UP, i * 1.3),
				Vector3(4.5 + i * 3.4, 0.0, 4.0 + (i % 2) * 5.0)))
	builder.place("cover_high", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(14.5, 0.0, 4.5)))
	builder.place("cover_low", Transform3D(Basis(), Vector3(10.0, 0.0, 14.5)))
	builder.place("crate_1_2", Transform3D(Basis(Vector3.UP, 0.5), Vector3(11.4, 0.0, 3.0)))
	builder.place("crate_1_2", Transform3D(Basis(Vector3.UP, 1.1), Vector3(12.6, 0.0, 3.4)))
	builder.place("barrel_0_6", Transform3D(Basis(), Vector3(6.6, 0.0, 10.5)))
	# Level 1: the floor plate you reach first, with the collapsed slab beside it.
	for i in 3:
		builder.place("debris_pile", Transform3D(Basis(Vector3.UP, 0.3 * i),
				Vector3(9.0 + i * 4.0, LEVEL, 9.0)))
	builder.place("ledge_6m", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(11.0, LEVEL, 12.0)))
	builder.place("cover_low", Transform3D(Basis(), Vector3(15.0, LEVEL, 15.0)))
	# Level 1 balcony off the east face, reachable by the window gap, with a jump back inside.
	builder.place("balcony_6x2", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(18.0, LEVEL, 9.0)))
	# Level 2: bare plate with a collapsed span over the middle.
	builder.place("debris_pile", Transform3D(Basis(Vector3.UP, 0.7), Vector3(9.0, LEVEL * 2, 9.0)))
	builder.place("joist_6m", Transform3D(Basis(), Vector3(9.0, LEVEL * 2 + 3.2, 6.4)))
	builder.place("joist_6m", Transform3D(Basis(), Vector3(15.0, LEVEL * 2 + 3.2, 6.4)))
	builder.place("cover_high", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(13.0, LEVEL * 2, 4.5)))


func _roof() -> void:
	var y := LEVEL * FLOORS
	for j in 3:
		for i in 3:
			if i == 0 and j == 0:
				continue
			builder.place("roof_slab_6x6", builder.cell_xform(Vector2i(i, j), y))
	# Parapet all round, with a gap on the west run that is the roof-parkour jump.
	for i in 3:
		if i != 1:
			builder.place("parapet_6m", builder.edge_xform(Vector2i(i, 0), 0, y))
		builder.place("parapet_6m", builder.edge_xform(Vector2i(i, 2), 1, y))
	builder.place("parapet_corner", Transform3D(Basis(), Vector3(18.0, y, 0.0)))
	builder.place("parapet_6m", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(18.0, y, 9.0)))
	builder.place("parapet_6m", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.0, y, 9.0)))
	builder.place("roof_plant_room", Transform3D(Basis(), Vector3(12.0, y, 3.0)))
	builder.place("roof_ac_unit", Transform3D(Basis(Vector3.UP, 0.2), Vector3(4.5, y, 14.5)))
	builder.place("roof_ac_unit", Transform3D(Basis(Vector3.UP, -0.4), Vector3(16.0, y, 15.0)))
	builder.place("roof_water_tank", Transform3D(Basis(), Vector3(6.0, y, 6.0)))
	builder.place("rail_6m", Transform3D(Basis(), Vector3(12.0, y, 9.4)))


func _lighting() -> void:
	# Ground floor is lit only by the shaft of daylight through the door: two caged lamps.
	builder.fixture("light_caged", Transform3D(Basis(), Vector3(9.0, 3.1, 9.0)),
			{"energy": 1.5, "range": 7.0, "flicker": 0.10})
	builder.fixture("light_caged", Transform3D(Basis(), Vector3(15.0, 3.1, 15.0)),
			{"energy": 1.2, "range": 6.0, "flicker": 0.16})
	builder.fixture("light_caged", Transform3D(Basis(), Vector3(2.6, 3.1, 2.6)),
			{"energy": 1.1, "range": 6.0, "flicker": 0.2})
	for f: int in [1, 2]:
		var y := f * LEVEL
		builder.fixture("light_ceiling_tube", Transform3D(Basis(), Vector3(9.0, y + 3.1, 6.0)),
				{"energy": 1.1, "range": 6.5, "flicker": 0.3})
		builder.fixture("light_ceiling_tube", Transform3D(Basis(), Vector3(15.0, y + 3.1, 12.0)),
				{"energy": 0.9, "range": 6.0, "flicker": 0.45})
		builder.fixture("light_emergency", Transform3D(Basis(), Vector3(4.0, y + 2.2, 8.0)),
				{"energy": 0.8, "range": 4.0, "colour": Color("FF2A3D"), "flicker": 0.25})
	builder.fixture("light_emergency", Transform3D(Basis(), Vector3(12.0, LEVEL * FLOORS + 2.6, 9.0)),
			{"energy": 0.9, "range": 5.0, "colour": Color("C8FF1E"), "flicker": 0.1})


func _electricity() -> void:
	sparks.spawn("ceiling", Transform3D(Basis(Vector3.UP, 0.3), Vector3(9.0, 3.5, 6.6)))
	sparks.spawn("ceiling", Transform3D(Basis(Vector3.UP, -0.5), Vector3(15.0, LEVEL + 3.1, 9.2)))
	sparks.spawn("conduit", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(4.2, 0.9, 6.6)))
	sparks.spawn("junction", Transform3D(Basis(), Vector3(11.6, LEVEL, 3.2)))
	sparks.spawn("transformer", Transform3D(Basis(Vector3.UP, 0.3), Vector3(16.4, 0.0, 4.2)))
	sparks.spawn("conduit", Transform3D(Basis(), Vector3(9.0, LEVEL * 2 + 2.9, 13.4)))
