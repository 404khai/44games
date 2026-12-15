## Showcase: the uplink station and its skyline.
##
## A playable slice of the futuristic-structures kit (CAPY-20): the hero uplink station with a real
## interior (console deck, ring floor, uplink core, window band, an 8 m antechamber door), a stair to
## the cantilever deck, a suspended walkway out to a free-span tower, a skybridge between them, and
## the silhouette pieces -- masts, dishes, an arch span and lit fins -- that make the skyline read at
## distance in fog. The station's own services spark at the ceiling and along the conduit.
##
## Grid: 8 m span, 4.5 m level. The route is roughly 100 m: outside, bridge, station interior, stair,
## suspended walk, bridge, tower deck.
extends StructureShowcase

const SPAN := 8.0
const LEVEL := 4.5


func kit_id() -> String:
	return "future"


func ground() -> Dictionary:
	# A pale deck plate under the whole span.
	return {"height": -0.4, "colour": Color("3A4145"), "roughness": 0.6, "metallic": 0.15,
			"size": 320.0}


func spawn_point() -> Vector3:
	return Vector3(12.0, 1.0, 21.0)


func build_world() -> void:
	hooks["spawn_yaw"] = 0.0
	_station()
	_decks()
	_skyline()
	_lighting()
	_electricity()
	hooks["route_length"] = 101.0
	hooks["station"] = Vector3(12.0, 0.0, 8.0)
	hooks["tower_deck"] = Vector3(28.0, LEVEL, 4.0)


func _station() -> void:
	# 2 x 2 bays of uplink interior at ground level, 16 x 16 m, walls 4 m. The west bay is left
	# open to the sky so the stair up to the high route has somewhere to land.
	for j in 2:
		for i in 2:
			builder.place("uplink_floor_8x8", builder.cell_xform(Vector2i(i, j), 0.0))
	for cell in [Vector2i(1, 0), Vector2i(1, 1)]:
		builder.place("uplink_ceiling_8x8", builder.cell_xform(cell, 4.0))
	for i in 2:
		builder.place("uplink_wall_8x4", builder.edge_xform(Vector2i(i, 0), 0, 0.0))
	builder.place("uplink_wall_8x4", builder.edge_xform(Vector2i(0, 1), 1, 0.0))
	builder.place("uplink_door_8x4", builder.edge_xform(Vector2i(1, 1), 1, 0.0))
	builder.place("uplink_wall_8x4", builder.edge_xform(Vector2i(0, 0), 2, 0.0))
	builder.place("uplink_wall_8x4", builder.edge_xform(Vector2i(0, 1), 2, 0.0))
	builder.place("uplink_window_8x4", builder.edge_xform(Vector2i(1, 0), 3, 0.0))
	builder.place("uplink_door_8x4", builder.edge_xform(Vector2i(1, 1), 3, 0.0))
	# Approach plaza, then the entrance itself.
	builder.place("uplink_floor_8x8", builder.cell_xform(Vector2i(1, 2), 0.0))
	builder.place("parapet_glass_8m", Transform3D(Basis(), Vector3(12.0, 0.0, 24.0)))
	builder.door("door_leaf_future", Transform3D(Basis(Vector3.UP, PI), Vector3(13.7, 0.0, 16.0)),
			{"open_angle": 88.0, "label": "UPLINK // 44"})
	# Interior: the core, the ring floor, consoles either side and a burning transformer bank.
	builder.place("uplink_core_8x8", Transform3D(Basis(), Vector3(12.0, 0.0, 8.0)))
	builder.place("uplink_ring_8x8", Transform3D(Basis(), Vector3(12.0, 0.0, 8.0)))
	builder.place("uplink_console", Transform3D(Basis(Vector3.UP, PI), Vector3(12.0, 0.0, 13.4)))
	builder.place("uplink_console", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(15.0, 0.0, 8.0)))
	builder.place("uplink_ring_8x8", Transform3D(Basis(Vector3.UP, PI), Vector3(4.0, 4.0, 4.0)))


func _decks() -> void:
	# High route: a cantilever over the open west bay, two bridges east to the tower deck, and the
	# stair from the plaza up to that deck.
	builder.place("cantilever_8m", Transform3D(Basis(Vector3.UP, PI), Vector3(4.0, LEVEL, 8.0)))
	builder.place("skybridge_8m_open", Transform3D(Basis(), Vector3(12.0, LEVEL, 4.0)))
	builder.place("skybridge_8m", Transform3D(Basis(), Vector3(20.0, LEVEL, 4.0)))
	builder.place("tower_truss_8m", Transform3D(Basis(), Vector3(28.0, 0.0, 4.0)))
	builder.place("tower_truss_8m", Transform3D(Basis(), Vector3(28.0, 8.0, 4.0)))
	builder.place("tower_truss_8m", Transform3D(Basis(), Vector3(28.0, 16.0, 4.0)))
	builder.place("uplink_floor_8x8", Transform3D(Basis(), Vector3(28.0, LEVEL, 4.0)))
	builder.place("parapet_glass_8m", Transform3D(Basis(), Vector3(28.0, LEVEL, 8.0)))
	builder.place("antenna_array", Transform3D(Basis(), Vector3(28.0, LEVEL + 8.0, 4.0)))
	builder.place("dish_mast_6m", Transform3D(Basis(Vector3.UP, 0.7), Vector3(33.0, 8.0, 8.0)))
	# Stair from the plaza floor up to the deck's south edge.
	builder.place("stair_future_4m5", Transform3D(Basis(), Vector3(28.0, 0.0, 14.5)))
	builder.step_colliders(Transform3D(Basis(), Vector3(28.0, 0.0, 14.5)), 18, 0.25, 0.36, 1.6)
	# A lower catwalk loop, one jump below the high route, for the way back down.
	builder.place("walkway_suspended_8m", Transform3D(Basis(Vector3.UP, PI * 0.5),
			Vector3(16.0, 0.0, 8.0)))
	builder.place("skybridge_8m_open", Transform3D(Basis(Vector3.UP, PI * 0.5),
			Vector3(20.0, 0.0, 4.0)))
	builder.place("mast_section_8m", Transform3D(Basis(), Vector3(16.0, 0.0, 4.0)))
	builder.place("cable_stay_12m", Transform3D(Basis(), Vector3(16.0, 8.0, 4.0)))


func _skyline() -> void:
	# Silhouette pieces placed to read from the level's own vantage points.
	builder.place("arch_span_8m", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-8.0, 0.0, 4.0)))
	builder.place("pylon_fin_8m", Transform3D(Basis(), Vector3(2.0, 0.0, 32.0)))
	builder.place("pylon_fin_8m", Transform3D(Basis(), Vector3(2.0, 8.0, 32.0)))
	builder.place("mast_section_8m", Transform3D(Basis(), Vector3(-12.0, 0.0, 26.0)))
	builder.place("antenna_array", Transform3D(Basis(), Vector3(-12.0, 8.0, 26.0)))
	builder.place("dish_mast_6m", Transform3D(Basis(Vector3.UP, -0.6), Vector3(22.0, 0.0, 30.0)))
	builder.place("tower_truss_8m", Transform3D(Basis(), Vector3(42.0, 0.0, 16.0)))
	builder.place("tower_truss_8m", Transform3D(Basis(), Vector3(42.0, 8.0, 16.0)))


func _lighting() -> void:
	for cell in [Vector2i(1, 0), Vector2i(1, 1)]:
		builder.fixture("light_strip_8m", builder.cell_xform(cell, 3.88),
				{"energy": 2.2, "range": 11.0, "colour": Color("DFF6FF")})
	builder.fixture("light_deck", Transform3D(Basis(), Vector3(12.0, 3.2, 8.0)),
			{"energy": 0.8, "range": 9.0, "colour": Color("22E0D6")})
	builder.fixture("beacon_ring", Transform3D(Basis(), Vector3(12.0, 3.4, 8.0)),
			{"energy": 1.2, "range": 6.0, "colour": Color("FF2A3D"), "flicker": 0.05})
	builder.fixture("light_beacon", Transform3D(Basis(), Vector3(28.0, LEVEL + 8.4, 4.0)),
			{"energy": 2.4, "range": 14.0, "colour": Color("FF2A3D")})
	builder.fixture("light_deck", Transform3D(Basis(), Vector3(28.0, LEVEL + 0.1, 4.0)),
			{"energy": 2.0, "range": 9.0, "colour": Color("DFF6FF")})
	builder.fixture("light_deck", Transform3D(Basis(), Vector3(4.0, LEVEL + 0.1, 8.0)),
			{"energy": 1.8, "range": 9.0, "colour": Color("DFF6FF")})
	builder.fixture("light_strip_8m", Transform3D(Basis(), Vector3(12.0, 3.9, 21.0)),
			{"energy": 1.6, "range": 8.0, "colour": Color("DFF6FF")})
	builder.fixture("light_beacon", Transform3D(Basis(), Vector3(2.0, 16.2, 32.0)),
			{"energy": 2.0, "range": 12.0, "colour": Color("FF2A3D")})


func _electricity() -> void:
	sparks.spawn("junction", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(15.4, 0.0, 12.0)))
	sparks.spawn("ceiling", Transform3D(Basis(Vector3.UP, 0.4), Vector3(14.0, 3.7, 4.0)))
	sparks.spawn("conduit", Transform3D(Basis(), Vector3(12.0, 1.1, 15.4)))
	sparks.spawn("transformer", Transform3D(Basis(Vector3.UP, 0.8), Vector3(4.4, 0.0, 3.4)))
	sparks.spawn("junction", Transform3D(Basis(), Vector3(27.0, LEVEL, 6.6)))
