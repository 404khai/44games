class_name FacilityLayout
## The facility: four levels on the 4 m kit grid, joined by a switchback stair core and a vertical
## shaft, with the clearance-gated sector on the way down and the bomb chamber at the bottom.
##
## Plan (cells, 4 m each; x east, z south; local y is relative to the pad surface):
##   body   x[0,7) z[0,8)      28 x 32 m of rooms
##   core   x[7,9) z[0,2)      stairwell A (L0 <-> L1)
##          x[7,9) z[2,4)      stairwell B (L1 <-> L2 <-> L3, gated at L1)
##          x[7,9) z[4,6)      vertical shaft (L2 <-> L0, the parkour way out)
##          x[7,9) z[6,8)      plant room
const FLOOR := 8.0
const LEVEL_Y := {"L0": 0.0, "L1": -8.0, "L2": -16.0, "L3": -24.0}
const BODY := Rect2i(0, 0, 7, 8)
const ROOM_HEIGHT := 4.0

const L0_HALL := Rect2i(0, 0, 7, 4)
const L0_STORAGE := Rect2i(0, 4, 7, 4)
const L1_ADMIN := Rect2i(0, 0, 4, 2)
const L1_SERVER := Rect2i(4, 0, 3, 2)
const L1_CORRIDOR := Rect2i(0, 2, 7, 2)
const L1_MECH := Rect2i(0, 4, 7, 4)
const L2_HALL := Rect2i(0, 0, 7, 4)
const L2_SERVER := Rect2i(0, 4, 7, 4)
const L3_CHAMBER := Rect2i(0, 0, 7, 8)

const STAIR_A_CELL := Vector2i(7, 0)
const STAIR_B_CELL := Vector2i(7, 2)
const SHAFT_CELL := Vector2i(7, 4)
const PLANT_CELL := Vector2i(7, 6)

var asm: RoomBuilder
## World anchors that the level director, objectives and the gameplay threads consume.
var hooks: Dictionary = {}


func _init(builder: RoomBuilder) -> void:
	asm = builder


func build() -> Dictionary:
	_build_shell()
	_build_stairwell(STAIR_A_CELL, "L0", "L1", false)
	_build_stairwell(STAIR_B_CELL, "L1", "L2", true)
	_build_stairwell(STAIR_B_CELL, "L2", "L3", false)
	_build_shaft()
	_build_plant()
	_build_l0()
	_build_l1()
	_build_l2()
	_build_l3()
	return hooks


# --- helpers ------------------------------------------------------------------------------------

func _y(level: String) -> float:
	return LEVEL_Y[level]


func _wall_x(z_cell: int, x_from: int, x_to: int, y: float, piece: String, skip: Array = []) -> void:
	for i in range(x_from, x_to):
		if skip.has(i):
			continue
		asm.wall_at(Vector2i(i, z_cell), RoomBuilder.Side.NORTH, y, piece)


func _wall_z(x_cell: int, z_from: int, z_to: int, y: float, piece: String, skip: Array = []) -> void:
	for j in range(z_from, z_to):
		if skip.has(j):
			continue
		asm.wall_at(Vector2i(x_cell, j), RoomBuilder.Side.WEST, y, piece)


func _door_x(z_cell: int, x_cell: int, y: float) -> void:
	asm.doorway(Vector2i(x_cell, z_cell), RoomBuilder.Side.NORTH, y)


func _door_z(x_cell: int, z_cell: int, y: float, closed := false) -> void:
	asm.doorway(Vector2i(x_cell, z_cell), RoomBuilder.Side.WEST, y, closed)


func _floor_except(rect: Rect2i, y: float, holes: Array, hazard := false) -> void:
	for j in range(rect.position.y, rect.end.y):
		for i in range(rect.position.x, rect.end.x):
			var skip := false
			for hole in holes:
				if (hole as Rect2i).has_point(Vector2i(i, j)):
					skip = true
					break
			if not skip:
				asm.place("floor_4x4_hazard" if hazard else "floor_4x4", asm.cell_xform(Vector2i(i, j), y))


func _ceiling_except(rect: Rect2i, y: float, holes: Array, warm := false) -> void:
	for j in range(rect.position.y, rect.end.y):
		for i in range(rect.position.x, rect.end.x):
			var skip := false
			for hole in holes:
				if (hole as Rect2i).has_point(Vector2i(i, j)):
					skip = true
					break
			if not skip:
				asm.place("ceiling_4x4_warm" if warm else "ceiling_4x4", asm.cell_xform(Vector2i(i, j), y))


func _railed_cell(cell: Vector2i, y: float) -> void:
	"""Hazard-edged opening in a floor: the void of a stair or shaft, fenced on all four sides."""
	for side in [RoomBuilder.Side.NORTH, RoomBuilder.Side.SOUTH, RoomBuilder.Side.WEST,
			RoomBuilder.Side.EAST]:
		asm.wall_at(cell, side, y + 0.02, "rail_4m")


# --- shell --------------------------------------------------------------------------------------

func _build_shell() -> void:
	# The visible skin is colour-blocked by construction rather than by decal: L0 is the only storey
	# above the pad, so it carries the cobalt, and the parapet over the approach carries the orange
	# band (style guide §8.1; reference: the yellow storey block on the facility in
	# marsh-exterior-teal-fog.jpg). Colour changes land on module seams; the buried storeys stay
	# concrete.
	for level in ["L0", "L1", "L2", "L3"]:
		var y := _y(level)
		var skin := "wall_4x4_cobalt" if level == "L0" else "wall_4x4_concrete"
		# Exterior skin: north and south faces, then east and west faces.
		_wall_x(0, 0, 9, y, skin, [3] if level == "L0" else [])
		for i in range(9):
			asm.wall_at(Vector2i(i, 7), RoomBuilder.Side.SOUTH, y, skin)
		# The two links to the annexes: the motor pool door on the west face, the boiler-house
		# door on the east face, both on the ground floor.
		_wall_z(0, 0, 8, y, skin, [2] if level == "L0" else [])
		for j in range(8):
			if level == "L0" and j == 2:
				continue
			asm.wall_at(Vector2i(8, j), RoomBuilder.Side.EAST, y, skin)
	# The main entrance: blast door frame plus its open leaf, signage and hazard striping.
	asm.doorway(Vector2i(3, 0), RoomBuilder.Side.NORTH, _y("L0"), false)
	asm.doorway(Vector2i(0, 2), RoomBuilder.Side.WEST, _y("L0"))
	asm.doorway(Vector2i(8, 2), RoomBuilder.Side.EAST, _y("L0"))
	hooks["west_link_door"] = asm.grid_origin + Vector3(0.0, _y("L0") + 1.0, 10.0)
	hooks["east_link_door"] = asm.grid_origin + Vector3(36.0, _y("L0") + 1.0, 10.0)
	hooks["entrance"] = asm.grid_origin + Vector3(14.0, _y("L0") + 0.1, 1.2)
	# Parapet over the north face: a four-metre orange band on the approach side, the one signal
	# colour in the exterior vista and the piece that still reads at 90 m through the haze (§8.3).
	for i in range(1, 8):
		asm.wall_at(Vector2i(i, 0), RoomBuilder.Side.NORTH, _y("L0") + ROOM_HEIGHT, "wall_4x4_orange")
	# Roof.
	for j in range(9):
		for i in range(9):
			var cell := Vector2i(i, j)
			if i >= 7 and (j <= 1 or (j >= 2 and j <= 3)):
				continue
			var xf := asm.cell_xform(cell, _y("L0") + ROOM_HEIGHT + 0.02)
			asm.place("ceiling_4x4", Transform3D(xf.basis * Basis(Vector3.RIGHT, PI), xf.origin))


# --- vertical circulation -----------------------------------------------------------------------

## A switchback stair core: two flights of 16 steps meeting at a mid landing on the east wall, with
## the level landing on the west side where the doorway is.
func _build_stairwell(cell: Vector2i, from_level: String, to_level: String, gated: bool) -> void:
	var y_top := _y(from_level)
	var z0 := cell.y * 4.0
	var z_lane_a := z0 + 2.0
	var z_lane_b := z0 + 6.0
	var x_west := cell.x * 4.0 + 1.2
	var x_east := cell.x * 4.0 + 7.6
	# Flight A: enters on the west at the upper level, drops 4 m towards the east. The module rises
	# toward its local -Z, so the yaw that makes it climb toward -X (+PI/2) puts the low end east.
	asm.stair_at(Vector3(x_east, y_top - 4.0, z_lane_a), PI * 0.5)
	# Mid landing against the east wall.
	asm.place_at("catwalk_4m", Vector3(x_east - 0.2, y_top - 4.05, z0 + 4.0), PI * 0.5)
	# Flight B: returns west, dropping the last 4 m to the level floor.
	asm.stair_at(Vector3(x_west, y_top - 8.0, z_lane_b), -PI * 0.5)
	# Level landing: the pad the doorway opens onto, on the same line as the door at z0 + 6.
	asm.place_at("catwalk_4m", Vector3(x_west - 0.2, y_top + 0.02, z0 + 6.0), PI * 0.5)
	# Rails around the open well.
	for zz in [z_lane_a - 1.6, z_lane_b + 1.6]:
		asm.place_at("rail_4m", Vector3(cell.x * 4.0 + 4.0, y_top + 0.02, zz), 0.0)
	asm.place("floor_4x4_hazard", asm.cell_xform(Vector2i(cell.x, cell.y + 1), y_top - 8.0))
	asm.place("floor_4x4_hazard", asm.cell_xform(Vector2i(cell.x + 1, cell.y + 1), y_top - 8.0))
	asm.light(Vector3(cell.x * 4.0 + 4.0, y_top + 3.4, z0 + 4.0), Color("22E0D6"), 4.0, 11.0, false)
	# Signage.
	asm.sign("DN %s" % to_level, Vector3(cell.x * 4.0 + 2.4, y_top + 2.6, z0 + 0.06), 0.0, 110,
			Color("C8FF1E"), true)
	if gated:
		hooks["gate_clearance"] = asm.grid_origin + Vector3(cell.x * 4.0 + 0.2, _y("L1") + 1.0,
				z0 + 14.0)


func _build_shaft() -> void:
	var cell := SHAFT_CELL
	var x0 := cell.x * 4.0
	var z0 := cell.y * 4.0
	var top := _y("L0")
	var bottom := _y("L2")
	# Walls of the shaft are the concrete shell; close the top with a grille and the bottom floor.
	for j in range(2):
		asm.wall_at(Vector2i(cell.x, cell.y + j), RoomBuilder.Side.WEST, top - 8.0, "wall_4x4_concrete")
		asm.wall_at(Vector2i(cell.x, cell.y + j), RoomBuilder.Side.WEST, bottom, "wall_4x4_concrete")
	asm.place("floor_4x4_hazard", asm.cell_xform(Vector2i(cell.x, cell.y), bottom))
	asm.place("floor_4x4_hazard", asm.cell_xform(Vector2i(cell.x + 1, cell.y), bottom))
	asm.place("floor_4x4_hazard", asm.cell_xform(Vector2i(cell.x, cell.y + 1), bottom))
	asm.place("floor_4x4_hazard", asm.cell_xform(Vector2i(cell.x + 1, cell.y + 1), bottom))
	# The climb: 1.2 m risers zig-zagging up the shaft, each a catwalk stub 1.2 m deep. Every hop is
	# a mantle-or-vault from the step below, so the route reads even in the dark.
	var step := 1.2
	var rung := 0
	var y := bottom
	while y < top - 0.5:
		var side := rung % 2
		var lane := int(rung / 2) % 2
		var x := x0 + (1.6 if side == 0 else 6.4)
		var z := z0 + (2.2 if lane == 0 else 5.8)
		var yaw := 0.0 if side == 0 else 0.0
		asm.place_at("catwalk_4m", Vector3(x, y + step - 0.06, z), PI * 0.5 + yaw)
		asm.place_at("crate_1_2", Vector3(x0 + (5.2 if side == 0 else 2.8), y + 0.6, z), 0.15)
		y += step
		rung += 1
	# Landings at the lower level and at the pad level.
	asm.place_at("catwalk_4m", Vector3(x0 + 3.6, bottom + 0.02, z0 + 1.2), 0.0)
	asm.place_at("catwalk_4m", Vector3(x0 + 3.6, top - 0.02, z0 + 6.4), 0.0)
	var climb_y := bottom + 1.4
	while climb_y < top:
		asm.light(Vector3(x0 + 4.0, climb_y + 1.2, z0 + 4.0), Color("C8FF1E"), 2.6, 9.0, false)
		climb_y += 4.0
	asm.sign("UP // EXIT", Vector3(x0 + 0.06, bottom + 2.4, z0 + 4.0), -PI * 0.5, 96,
			Color("C8FF1E"), true)
	hooks["shaft_bottom"] = asm.grid_origin + Vector3(x0 + 3.6, bottom + 0.1, z0 + 1.2)
	hooks["shaft_top"] = asm.grid_origin + Vector3(x0 + 3.6, top + 0.1, z0 + 6.4)


func _build_plant() -> void:
	var cell := PLANT_CELL
	for level in ["L0", "L1", "L2"]:
		var y := _y(level)
		for j in range(2):
			asm.place("floor_4x4", asm.cell_xform(Vector2i(cell.x, cell.y + j), y))
			asm.place("floor_4x4", asm.cell_xform(Vector2i(cell.x + 1, cell.y + j), y))
			asm.place("ceiling_4x4", asm.cell_xform(Vector2i(cell.x, cell.y + j), y + ROOM_HEIGHT))
			asm.place("ceiling_4x4", asm.cell_xform(Vector2i(cell.x + 1, cell.y + j), y + ROOM_HEIGHT))
		asm.wall_at(Vector2i(cell.x, cell.y), RoomBuilder.Side.WEST, y, "wall_4x4_concrete")
		asm.wall_at(Vector2i(cell.x, cell.y + 1), RoomBuilder.Side.WEST, y, "wall_4x4_concrete")
		for i in range(2):
			asm.prop("rack_industrial", Vector3(cell.x * 4.0 + 1.2 + i * 1.6, y, cell.y * 4.0 + 1.4), PI)
			asm.prop("pipe_bundle_4m", Vector3(cell.x * 4.0 + 4.0, y, cell.y * 4.0 + 6.4), 0.0)


# --- L0: entry ----------------------------------------------------------------------------------

func _build_l0() -> void:
	var y := _y("L0")
	_floor_except(Rect2i(0, 0, 7, 8), y, [Rect2i(7, 0, 2, 2), Rect2i(7, 2, 2, 2), Rect2i(7, 4, 2, 2)])
	# Entry hall / storage partition with the doorway between them.
	_wall_x(4, 0, 7, y, "wall_4x4", [3])
	_door_x(4, 3, y)
	# Core wall along x = 28.
	_wall_z(7, 0, 8, y, "wall_4x4_concrete", [1, 4])
	_door_z(7, 1, y)
	_door_z(7, 4, y)
	hooks["shaft_door"] = asm.grid_origin + Vector3(28.0, y + 1.0, 18.0)
	# Entry hall dressing: reception desk, cover crates, a catwalk gallery over the north side.
	# Lighting: one hard down-light per bay over the entry, cool white, plus a cobalt wash on the
	# feature wall so the hall reads in the interior preset's fog.
	for bx in [7.0, 21.0]:
		asm.light(Vector3(bx, y + 3.6, 5.0), Color("E4ECF0"), 4.2, 12.0, true)
	asm.light(Vector3(12.0, y + 3.0, 15.4), Color("3D5BFF"), 1.4, 8.0)
	asm.prop("terminal_console", Vector3(3.0, y, 6.0), PI)
	asm.prop("crate_1_2", Vector3(18.0, y, 5.0), 0.2)
	asm.prop("crate_1_2", Vector3(19.3, y, 5.1), 0.5)
	asm.prop("crate_1_2", Vector3(18.6, y, 5.0), 0.1)
	asm.prop("barrel", Vector3(23.0, y, 10.0), 0.0)
	asm.prop("barrel", Vector3(24.0, y, 10.6), 0.0)
	asm.prop("catwalk_4m", Vector3(6.0, y + 2.6, 2.0), 0.0)
	asm.prop("catwalk_4m", Vector3(10.0, y + 2.6, 2.0), 0.0)
	asm.prop("rail_4m", Vector3(8.0, y + 2.6, 2.6), 0.0)
	asm.prop("column_4m", Vector3(8.0, y, 8.0), 0.0)
	asm.prop("column_4m", Vector3(20.0, y, 8.0), 0.0)
	# Cover: height the fight is fought over in a lobby, laid out along the entry sightline.
	asm.prop("cover_low", Vector3(8.0, y, 10.0), 0.0)
	asm.prop("cover_high", Vector3(20.0, y, 6.0), PI * 0.5)
	asm.prop("cover_low", Vector3(22.0, y, 12.0), 0.0)
	asm.sign("01", Vector3(0.14, y + 2.4, 12.0), PI * 0.5, 300, Color("D9DCD6"))
	asm.sign("SEAL // 01", Vector3(13.9, y + 3.4, 0.16), PI, 90, Color("E6E8E3"), true)
	asm.decal("res://materials/textures/decal_seal_band.png", Vector3(14.0, y + 2.9, 15.88), 0.0,
			Vector3(12, 1.2, 0.3))
	asm.decal("res://materials/textures/decal_hazard.png", Vector3(14.0, y + 0.05, 15.7), 0.0,
			Vector3(9, 1, 0.5))
	asm.sign("SERVICE", Vector3(27.86, y + 3.0, 6.0), -PI * 0.5, 110, Color("E6E8E3"), true)
	asm.decal("res://materials/textures/decal_hazard.png", Vector3(14.0, y + 0.05, 15.7), 0.0,
			Vector3(9, 1, 0.5))
	for bx in [8.0, 22.0]:
		asm.light(Vector3(bx, y + 3.6, 24.0), Color("D6E2E8"), 3.0, 12.0, true)
	# Storage: the first parkour course. Crates and a collapsed mezzanine make a readable route up.
	asm.prop("crate_1_2", Vector3(4.0, y, 20.0), 0.0)
	asm.prop("crate_1_2", Vector3(4.0, y + 1.2, 20.0), 0.3)
	asm.prop("crate_1_2", Vector3(10.0, y, 24.0), 0.7)
	asm.prop("crate_1_2", Vector3(11.3, y, 24.1), 0.1)
	asm.prop("catwalk_4m", Vector3(7.2, y + 1.9, 26.0), 0.0)
	asm.prop("catwalk_4m", Vector3(11.2, y + 1.9, 26.0), 0.0)
	asm.prop("rail_4m", Vector3(9.2, y + 1.9, 26.6), 0.0)
	asm.prop("barrel", Vector3(20.0, y, 18.0), 0.0)
	asm.prop("barrel", Vector3(21.0, y, 18.4), 0.0)
	asm.prop("barrel", Vector3(20.6, y, 19.3), 0.0)
	asm.prop("rack_industrial", Vector3(24.0, y, 22.0), PI * 0.5)
	for bx in [8.0, 22.0]:
		asm.light(Vector3(bx, y + 3.6, 24.0), Color("DCE6EA"), 3.8, 13.0, false)
	asm.light(Vector3(15.0, y + 3.2, 29.0), Color("FF6A1A"), 2.4, 9.0)
	# The maintenance barrier: 1.6 m high cover that has to be mantled, not jumped.
	asm.prop("cover_high", Vector3(14.0, y, 24.0), 0.0)
	asm.prop("cover_low", Vector3(18.0, y, 20.0), PI * 0.5)
	asm.prop("pipe_bundle_4m", Vector3(14.0, y + 2.4, 30.0), 0.0)
	asm.sign("03", Vector3(0.14, y + 2.4, 28.0), PI * 0.5, 300, Color("D9DCD6"))
	asm.decal("res://materials/textures/decal_seal_band.png", Vector3(14.0, y + 0.06, 30.0), 0.0,
			Vector3(10, 1, 3))
	hooks["facility_l0"] = asm.grid_origin + Vector3(14.0, y + 0.1, 8.0)


# --- L1: admin, the clearance gate ---------------------------------------------------------------

func _build_l1() -> void:
	var y := _y("L1")
	_floor_except(Rect2i(0, 0, 7, 8), y, [Rect2i(7, 0, 2, 2), Rect2i(7, 2, 2, 2), Rect2i(7, 4, 2, 2)])
	_ceiling_except(Rect2i(0, 0, 7, 8), y + ROOM_HEIGHT, [])
	# Partitions: admin | server along x = 16, corridor along z = 8 and z = 16.
	_wall_z(4, 0, 2, y, "wall_4x4", [])
	_wall_x(2, 0, 7, y, "wall_4x4", [1, 5])
	_door_x(2, 1, y)
	_door_x(2, 5, y)
	_wall_x(4, 0, 7, y, "wall_4x4", [2])
	_door_x(4, 2, y)
	# Core doors: stairwell A (back up to L0) and the gated stairwell B (down to L2 and L3).
	_wall_z(7, 0, 8, y, "wall_4x4_concrete", [1, 3])
	_door_z(7, 1, y)
	_door_z(7, 3, y)
	hooks["gate_door"] = asm.grid_origin + Vector3(28.0, y + 1.0, 14.0)
	for bx in [4.0, 12.0]:
		asm.light(Vector3(bx, y + 3.5, 4.0), Color("BFE9F2"), 2.8, 10.0, true)
	# Admin: the clearance carrier's post. A desk, a chair block, cover, and the ID drum.
	asm.prop("terminal_console", Vector3(4.0, y, 3.0), 0.0)
	asm.prop("crate_1_2", Vector3(9.0, y, 2.0), 0.4)
	asm.prop("crate_1_2", Vector3(9.0, y + 1.2, 2.0), 0.9)
	asm.prop("column_4m", Vector3(12.0, y, 4.0), 0.0)
	asm.prop("crate_1_2", Vector3(2.0, y, 6.0), 0.0)
	asm.prop("cover_low", Vector3(11.0, y, 6.0), 0.0)
	asm.prop("cover_high", Vector3(4.0, y, 13.0), PI * 0.5)
	asm.sign("OPS // CLEARANCE", Vector3(0.14, y + 2.6, 6.0), PI * 0.5, 90, Color("E6E8E3"), true)
	asm.sign("02", Vector3(15.86, y + 2.4, 4.0), -PI * 0.5, 300, Color("D9DCD6"))
	hooks["carrier"] = asm.grid_origin + Vector3(6.0, y + 0.1, 4.0)
	# Server room: rack rows with an aisle between them.
	asm.light(Vector3(20.0, y + 3.4, 4.0), Color("22E0D6"), 3.6, 13.0, false)
	for i in 3:
		asm.prop("rack_industrial", Vector3(17.5 + i * 1.3, y, 2.2), 0.0)
		asm.prop("rack_industrial", Vector3(17.5 + i * 1.3, y, 6.2), PI)
	asm.prop("pipe_bundle_4m", Vector3(20.0, y + 2.0, 4.0), 0.0)
	asm.sign("SECTOR B // CLEARANCE REQUIRED", Vector3(27.86, y + 3.2, 13.0), -PI * 0.5, 72,
			Color("FF2A3D"), true)
	for bx in [6.0, 14.0, 22.0]:
		asm.light(Vector3(bx, y + 3.6, 12.0), Color("E8EEF2"), 3.4, 10.0, true)
	# Corridor: hazard edges, sign bands, and cover at the junction.
	asm.prop("crate_1_2", Vector3(20.0, y, 10.0), 0.0)
	asm.prop("barrel", Vector3(24.0, y, 12.0), 0.0)
	asm.prop("cover_low", Vector3(22.0, y, 12.0), PI * 0.5)
	asm.decal("res://materials/textures/decal_sector.png", Vector3(10.0, y + 0.06, 11.0), 0.0,
			Vector3(6, 1, 2.4))
	# Mech room: machinery blocks, a catwalk above, pipes and the pumps. Cover in every direction.
	for i in 4:
		asm.prop("rack_industrial", Vector3(3.0 + i * 5.0, y, 22.0), PI * 0.5)
	asm.prop("pipe_bundle_4m", Vector3(14.0, y, 18.4), 0.0)
	asm.prop("pipe_bundle_4m", Vector3(14.0, y + 0.9, 18.4), 0.0)
	asm.prop("catwalk_4m", Vector3(6.0, y + 2.4, 18.0), PI * 0.5)
	asm.prop("catwalk_4m", Vector3(6.0, y + 2.4, 22.0), PI * 0.5)
	asm.prop("rail_4m", Vector3(6.6, y + 2.4, 20.0), PI * 0.5)
	asm.prop("crate_1_2", Vector3(22.0, y, 26.0), 0.0)
	asm.prop("crate_1_2", Vector3(23.3, y, 26.2), 0.2)
	asm.prop("cover_high", Vector3(6.0, y, 28.0), 0.0)
	asm.prop("cover_high", Vector3(18.0, y, 20.0), PI * 0.5)
	asm.prop("barrel", Vector3(10.0, y, 28.0), 0.0)
	asm.sign("04", Vector3(0.14, y + 2.4, 26.0), PI * 0.5, 300, Color("D9DCD6"))
	hooks["sector_b"] = asm.grid_origin + Vector3(14.0, y + 0.1, 10.0)


# --- L2: industrial hall and the shaft entrance ---------------------------------------------------

func _build_l2() -> void:
	var y := _y("L2")
	_floor_except(Rect2i(0, 0, 7, 8), y, [Rect2i(7, 2, 2, 2), Rect2i(7, 4, 2, 2)])
	_ceiling_except(Rect2i(0, 0, 7, 8), y + ROOM_HEIGHT, [])
	_wall_x(4, 0, 7, y, "wall_4x4", [2])
	_door_x(4, 2, y)
	_wall_z(7, 0, 8, y, "wall_4x4_concrete", [3, 4])
	_door_z(7, 3, y)
	_door_z(7, 4, y)
	for bx in [8.0, 22.0]:
		asm.light(Vector3(bx, y + 3.6, 8.0), Color("35D5D1"), 3.0, 12.0, true)
	# Industrial hall: a pipe gantry across the room, a catwalk run, and a jump gap between two
	# pipe runs. Cover blocks sit where enemies would hold the gantry.
	for i in 3:
		asm.prop("pipe_bundle_4m", Vector3(4.0 + i * 8.0, y, 8.0), 0.0)
		asm.prop("pipe_bundle_4m", Vector3(4.0 + i * 8.0, y + 0.9, 8.0), 0.0)
	asm.prop("catwalk_4m", Vector3(8.0, y + 2.2, 6.0), 0.0)
	asm.prop("catwalk_4m", Vector3(12.0, y + 2.2, 6.0), 0.0)
	asm.prop("rail_4m", Vector3(10.0, y + 2.2, 6.6), 0.0)
	asm.prop("crate_1_2", Vector3(6.0, y, 12.0), 0.0)
	asm.prop("crate_1_2", Vector3(6.0, y + 1.2, 12.0), 0.4)
	asm.prop("crate_1_2", Vector3(14.0, y, 13.0), 0.2)
	asm.prop("barrel", Vector3(18.0, y, 4.0), 0.0)
	asm.prop("barrel", Vector3(19.0, y, 4.6), 0.0)
	asm.prop("column_4m", Vector3(10.0, y, 14.0), 0.0)
	asm.prop("column_4m", Vector3(22.0, y, 14.0), 0.0)
	asm.prop("cover_low", Vector3(10.0, y, 12.0), 0.0)
	asm.prop("cover_high", Vector3(20.0, y, 6.0), PI * 0.5)
	asm.sign("05", Vector3(0.14, y + 2.4, 6.0), PI * 0.5, 300, Color("D9DCD6"))
	asm.sign("SECTOR C // AUX POWER", Vector3(27.86, y + 3.0, 12.0), -PI * 0.5, 72,
			Color("E6E8E3"), true)
	for bx in [6.0, 20.0]:
		asm.light(Vector3(bx, y + 3.6, 24.0), Color("BFE9F2"), 2.8, 12.0, true)
	asm.light(Vector3(30.0, y + 3.0, 20.0), Color("C8FF1E"), 2.4, 8.0)
	# Server hall: aisle of racks plus the shaft door on the east wall.
	for i in 4:
		asm.prop("rack_industrial", Vector3(4.0 + i * 5.0, y, 20.0), PI)
		asm.prop("rack_industrial", Vector3(4.0 + i * 5.0, y, 26.0), 0.0)
	asm.prop("pipe_bundle_4m", Vector3(14.0, y + 2.6, 23.0), 0.0)
	asm.prop("terminal_console", Vector3(22.0, y, 30.0), PI)
	asm.prop("cover_low", Vector3(12.0, y, 22.0), PI * 0.5)
	asm.sign("06", Vector3(0.14, y + 2.4, 28.0), PI * 0.5, 300, Color("D9DCD6"))
	asm.decal("res://materials/textures/decal_hazard.png", Vector3(26.0, y + 0.06, 20.0), 0.0,
			Vector3(6, 1, 2.4))
	hooks["industrial"] = asm.grid_origin + Vector3(14.0, y + 0.1, 8.0)


# --- L3: bomb chamber ----------------------------------------------------------------------------

func _build_l3() -> void:
	var y := _y("L3")
	_floor_except(L3_CHAMBER, y, [Rect2i(7, 2, 2, 2)])
	_ceiling_except(L3_CHAMBER, y + 8.0, [])
	_wall_z(7, 0, 8, y, "wall_4x4_concrete", [3, 5, 6, 7])
	for j in [3, 5, 6, 7]:
		_door_z(7, j, y)
	# Two-storey chamber: a ring of catwalk above, a cradle in the middle, hazard everywhere.
	for side in [0, 1]:
		for i in 4:
			asm.prop("catwalk_4m", Vector3(6.0 + i * 4.0, y + 4.6, 2.0 if side == 0 else 30.0), 0.0)
			asm.prop("rail_4m", Vector3(6.0 + i * 4.0, y + 4.6, 2.6 if side == 0 else 29.4), 0.0)
	for i in 4:
		asm.prop("column_4m", Vector3(4.0 + i * 6.0, y, 16.0), 0.0)
		asm.prop("column_4m", Vector3(4.0 + i * 6.0, y + 4.0, 16.0), 0.0)
	# Chamber lighting: hard down-lights over the cradle and an amber wash on the catwalk ring.
	asm.spot(Vector3(14.0, y + 7.0, 16.0), Color("FFE7C4"), 6.0, 20.0, 42.0)
	for bx in [5.0, 23.0]:
		asm.light(Vector3(bx, y + 5.0, 12.0), Color("FF2A3D"), 1.9, 13.0, true)
		asm.light(Vector3(bx, y + 5.0, 22.0), Color("FF6A1A"), 1.6, 12.0, false)
	# The bomb cradle: a raised plinth with hazard banding.
	asm.prop("floor_4x4_hazard", Vector3(14.0, y + 0.3, 16.0), 0.0)
	asm.prop("crate_1_2", Vector3(12.6, y, 14.6), 0.0)
	asm.prop("crate_1_2", Vector3(15.4, y, 14.6), 0.0)
	asm.prop("crate_1_2", Vector3(12.6, y, 17.4), 0.0)
	asm.prop("crate_1_2", Vector3(15.4, y, 17.4), 0.0)
	asm.prop("terminal_console", Vector3(9.0, y, 12.0), PI * 0.5)
	asm.prop("terminal_console", Vector3(19.0, y, 12.0), -PI * 0.5)
	asm.prop("cover_high", Vector3(8.0, y, 8.0), PI * 0.5)
	asm.prop("cover_high", Vector3(20.0, y, 8.0), PI * 0.5)
	asm.prop("cover_low", Vector3(20.0, y, 24.0), 0.0)
	asm.sign("07 // CORE", Vector3(0.14, y + 3.0, 12.0), PI * 0.5, 220, Color("FF2A3D"))
	asm.sign("ORDNANCE STORE // 07", Vector3(14.0, y + 5.4, 30.14), PI, 90, Color("FFD21F"), true)
	asm.decal("res://materials/textures/decal_hazard.png", Vector3(14.0, y + 0.06, 20.0), 0.0,
			Vector3(12, 1, 4))
	# The charge moved to the secure deck: this hall is the store that used to hold it, and it
	# publishes no bomb anchor (the sub-levels' anchors are the authoritative ones).
	hooks["store"] = asm.grid_origin + Vector3(14.0, y + 0.1, 12.0)
