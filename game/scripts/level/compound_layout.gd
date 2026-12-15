## The ground-level complex: a walled ordnance works, not a single shed.
##
## Plan (4 m grid, metres relative to FACILITY_ORIGIN; +x east, +z south):
##   compound      x[-32, 64]  z[-16, 40]   a 96 x 56 m walled yard
##   works         x[0, 36]    z[0, 32]     the existing four-storey block
##   motor pool    x[-32, -12] z[0, 20]     garage annex against the west wall
##   plant annex   x[44, 64]   z[0, 20]     boiler house on the east side
##   lift head     x[60, 64]   z[28, 32]    headframe over the L3 lift shaft
##   north fence   x[-16, 32] at z[-16]     service gate, ladder, climb bay, burst bay
##   roads         north avenue z[-12,-4], east avenue x[36,44], south avenue z[32,40]
##   yards         north gate yard, south service yard, east pipe yard
##
## Every anchor the mission and the parkour need comes back in `hooks`: the gate, each fence
## route, the yard, both annexes, the lift head and the overhead runs.
class_name CompoundLayout
extends RefCounted

const M := FacilityKit.MODULE
const WALL_PIECE := "perimeter_wall_4x4"
const FENCE_ROWS := 5

## Yard paving is visual: the floor modules carry the collision.
const PAD_Y := 0.0

var asm: RoomBuilder
var hooks: Dictionary = {}
var fence: FenceLine


func _init(builder: RoomBuilder) -> void:
	asm = builder
	fence = FenceLine.new(builder)


func build() -> Dictionary:
	_pave()
	_roads()
	_perimeter()
	_gate()
	_motor_pool()
	_plant_annex()
	_links()
	_insertion_apron()
	_yard_services()
	_overhead()
	_lighting()
	_graphics()
	hooks["compound"] = asm.grid_origin + Vector3(16.0, 0.1, -8.0)
	return hooks


# --- ground -------------------------------------------------------------------------------------

## Paving around the works. The 96 m yard is poured in rects rather than one slab so the works'
## own floors are never doubled at the same height (which z-fights and costs triangles).
func _pave() -> void:
	for rect in [
		Rect2i(-8, -4, 8, 4),   # north-west of the gate yard
		Rect2i(-3, 0, 3, 5),    # between the motor pool and the works
		Rect2i(-8, 5, 8, 5),    # south-west yard
		Rect2i(0, -4, 9, 4),    # gate yard, in front of the works
		# East pipe yard, up to the lift shaft mouth, split around the plant annex (cells x[11,16)
		# z[0,5)): the annex pours its own floor at the same height, and paving laid under it is a
		# second coplanar surface on the same pixels.
		Rect2i(9, -4, 7, 4),    # north of the plant annex
		Rect2i(9, 0, 2, 5),     # the strip between the works and the annex
		Rect2i(9, 5, 7, 3),     # south of the plant annex
		Rect2i(9, 8, 1, 1),     # lift lobby at the yard floor
		Rect2i(11, 8, 5, 1),    # east of the lift shaft
		Rect2i(9, 9, 7, 1),     # south of the lift shaft
		Rect2i(0, 8, 9, 2),     # south service yard
	]:
		asm.floor_rect(rect, PAD_Y)


## The road grid: a north avenue across the gate, an east avenue past the plant, a south service
## avenue to the motor pool. Tiles are laid over the paving and carry no collision of their own.
func _roads() -> void:
	for j in range(-3, 0):
		for i in range(-8, 16):
			asm.place("road_4x4", asm.cell_xform(Vector2i(i, j), PAD_Y + 0.04), false)
	for j in range(0, 8):
		for i in range(9, 11):
			asm.place("road_4x4", asm.cell_xform(Vector2i(i, j), PAD_Y + 0.04, PI * 0.5), false)
	for j in range(8, 10):
		for i in range(-8, 16):
			asm.place("road_4x4", asm.cell_xform(Vector2i(i, j), PAD_Y + 0.04), false)


# --- perimeter ----------------------------------------------------------------------------------

## Wall and fence, alternating by role rather than by taste: poured wall where the compound keeps
## something in, fence where the guards need to see out, and the fence bays are the parkour.
func _perimeter() -> void:
	# North edge, west to east: wall, fence run, gate, fence run, wall.
	for i in range(-8, -4):
		asm.wall_at(Vector2i(i, -4), RoomBuilder.Side.NORTH, 0.0, WALL_PIECE)
		_footing(Vector2i(i, -4), RoomBuilder.Side.NORTH)
	var west_run: Array = []
	for i in range(-4, 2):
		west_run.append(Vector2i(i, -4))
	var bays := fence.run(west_run, RoomBuilder.Side.NORTH,
			{"ladder_at": 1, "climb_at": 2, "gate_at": -1})
	for bay in bays:
		_footing(bay["cell"], RoomBuilder.Side.NORTH)
		if bay["ladder"]:
			hooks["fence_ladder"] = bay["outside"]
			hooks["fence_walk"] = bay["inside"]
		elif bay["climb"]:
			hooks["fence_climb"] = bay["outside"]
	# The service gate sits between the two fence runs.
	var gate := fence.run([Vector2i(2, -4)], RoomBuilder.Side.NORTH, {"gate_at": 0, "arm": false})
	_footing(gate[0]["cell"], RoomBuilder.Side.NORTH)
	hooks["compound_gate"] = gate[0]["outside"]
	hooks["gate_line"] = gate[0]["line"]
	var east_run: Array = []
	for i in range(3, 8):
		east_run.append(Vector2i(i, -4))
	var arm_bays := fence.run(east_run, RoomBuilder.Side.NORTH, {})
	for bay in arm_bays:
		_footing(bay["cell"], RoomBuilder.Side.NORTH)
	hooks["fence_burst"] = arm_bays[3]["outside"]
	hooks["fence_top"] = arm_bays[3]["inside"]
	for i in range(8, 16):
		asm.wall_at(Vector2i(i, -4), RoomBuilder.Side.NORTH, 0.0, WALL_PIECE)
		_footing(Vector2i(i, -4), RoomBuilder.Side.NORTH)

	# West, east and south walls: poured, with a capped corner at each end.
	for j in range(-4, 10):
		asm.wall_at(Vector2i(-8, j), RoomBuilder.Side.WEST, 0.0, WALL_PIECE)
		_footing(Vector2i(-8, j), RoomBuilder.Side.WEST)
		asm.wall_at(Vector2i(15, j), RoomBuilder.Side.EAST, 0.0, WALL_PIECE)
		_footing(Vector2i(15, j), RoomBuilder.Side.EAST)
	for i in range(-8, 16):
		asm.wall_at(Vector2i(i, 9), RoomBuilder.Side.SOUTH, 0.0, WALL_PIECE)
		_footing(Vector2i(i, 9), RoomBuilder.Side.SOUTH)
	# Wall lamps along the outside of the north wall: the compound has to be legible from the
	# approach at night, so the wall carries its own light and not just bulk.
	for i in range(-7, 15, 3):
		asm.light(Vector3(i * M + 2.0, 4.6, -15.4), Color("FFB25C"), 1.4, 9.0, false)


## The battered footing that grounds a perimeter module. Every wall and fence bay on the compound
## edge gets one: the marsh falls away under the north and west walls, and a wall that ends in air
## is the one thing that makes a bastion read as a floating slab.
func _footing(cell: Vector2i, side: int) -> void:
	var xf := asm.edge_xform(cell, side, -4.5)
	asm.place("perimeter_footing_4x4", xf, false)


## The service gate: a guard post on each side, a boom, hazard striping on the apron and the
## stencilled gate number, so the way in reads from the approach.
func _gate() -> void:
	var gate_x := 10.0
	asm.prop("guard_post", Vector3(gate_x + 3.6, 0.0, -14.4), PI)
	asm.prop("guard_post", Vector3(gate_x - 4.0, 0.0, -14.4), 0.0)
	for i in 3:
		asm.prop("barrel", Vector3(gate_x - 1.6 + i * 0.8, 0.0, -17.6), i * 0.6)
	asm.prop("cover_high", Vector3(gate_x + 6.0, 0.0, -18.0), 0.0)
	asm.prop("spur_rusted", Vector3(gate_x - 7.5, 0.0, -19.0), 0.4)
	asm.sign("GATE 02 // SERVICE", Vector3(gate_x, 4.9, -16.1), PI, 78, Color("FF6A1A"), true)
	asm.sign("L96", Vector3(gate_x - 4.0, 3.4, -16.1), PI, 240, Color("E6E8E3"))
	asm.decal("res://materials/textures/decal_hazard.png", Vector3(gate_x, 0.06, -14.0), 0.0,
			Vector3(7.0, 1.0, 4.0))
	asm.light(Vector3(gate_x, 4.4, -14.6), Color("FFE7C4"), 3.0, 12.0, true)


# --- buildings ----------------------------------------------------------------------------------

## The motor pool: a 20 x 20 m garage against the west wall, two roller bays open to the yard,
## racks, a parts mezzanine and its own power drop.
func _motor_pool() -> void:
	var rect := Rect2i(-8, 0, 5, 5)
	asm.floor_rect(rect, 0.0)
	asm.ceiling_rect(rect, 4.0)
	asm.wall_run(rect, RoomBuilder.Side.NORTH, 0.0, "wall_4x4")
	# East face: two open roller bays onto the yard, wall elsewhere.
	for j in range(0, 5):
		if j == 1 or j == 2 or j == 3:
			asm.doorway(Vector2i(-4, j), RoomBuilder.Side.EAST, 0.0)
		else:
			asm.wall_at(Vector2i(-4, j), RoomBuilder.Side.EAST, 0.0, "wall_4x4")
	asm.wall_run(rect, RoomBuilder.Side.SOUTH, 0.0, "wall_4x4")
	# The west face is the compound wall: poured, no openings.
	for i in range(3):
		asm.prop("rack_industrial", Vector3(-28.0 + i * 1.3, 0.0, 6.0), PI)
		asm.prop("rack_industrial", Vector3(-28.0 + i * 1.3, 0.0, 16.0), 0.0)
	asm.prop("catwalk_4m", Vector3(-20.0, 2.6, 4.0), 0.0)
	asm.prop("catwalk_4m", Vector3(-24.0, 2.6, 4.0), 0.0)
	asm.prop("rail_4m", Vector3(-22.0, 2.6, 4.6), 0.0)
	asm.prop("crate_1_2", Vector3(-14.0, 0.0, 12.0), 0.2)
	asm.prop("crate_1_2", Vector3(-14.0, 1.2, 12.0), 0.6)
	asm.prop("crate_1_2", Vector3(-15.3, 0.0, 12.1), 0.1)
	asm.prop("cover_low", Vector3(-18.0, 0.0, 8.0), PI * 0.5)
	asm.prop("pump_skid", Vector3(-26.0, 0.0, 4.0), PI * 0.5)
	asm.light(Vector3(-22.0, 3.6, 4.0), Color("E8EEF2"), 2.2, 11.0, true)
	asm.light(Vector3(-14.0, 3.6, 14.0), Color("FFB25C"), 1.8, 10.0, true)
	asm.sign("MOTOR POOL // 03", Vector3(-16.0, 3.2, 19.9), PI, 92, Color("E6E8E3"), true)
	hooks["motor_pool"] = asm.grid_origin + Vector3(-20.0, 0.1, 10.0)
	hooks["motor_door"] = asm.grid_origin + Vector3(-16.0, 0.1, 6.0)


## The plant annex: a boiler house against the east wall with two stacks, a turbine deck and the
## conveyor head that feeds the works.
func _plant_annex() -> void:
	var rect := Rect2i(11, 0, 5, 5)
	asm.floor_rect(rect, 0.0)
	asm.ceiling_rect(rect, 4.0)
	asm.wall_run(rect, RoomBuilder.Side.NORTH, 0.0, "wall_4x4")
	asm.wall_run(rect, RoomBuilder.Side.SOUTH, 0.0, "wall_4x4")
	for j in range(0, 5):
		if j == 2:
			asm.doorway(Vector2i(11, j), RoomBuilder.Side.WEST, 0.0)
		else:
			asm.wall_at(Vector2i(11, j), RoomBuilder.Side.WEST, 0.0, "wall_4x4")
	for i in range(4):
		asm.prop("rack_industrial", Vector3(46.0 + i * 1.3, 0.0, 6.0), PI)
	asm.prop("pipe_bundle_4m", Vector3(52.0, 0.0, 12.0), 0.0)
	asm.prop("pipe_bundle_4m", Vector3(52.0, 0.9, 12.0), 0.0)
	asm.prop("pump_skid", Vector3(48.0, 0.0, 16.0), 0.0)
	asm.prop("pump_skid", Vector3(56.0, 0.0, 16.0), PI)
	asm.prop("cover_high", Vector3(60.0, 0.0, 8.0), PI * 0.5)
	asm.light(Vector3(52.0, 3.6, 8.0), Color("FFB25C"), 2.4, 12.0, true)
	asm.light(Vector3(56.0, 3.6, 16.0), Color("FF6A1A"), 1.6, 9.0, false)
	# Stacks: two 18 m flues with hazard collars, the annex's silhouette over the wall.
	for i in 2:
		var stack := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.55
		cyl.bottom_radius = 0.75
		cyl.height = 18.0
		stack.mesh = cyl
		stack.position = asm.grid_origin + Vector3(50.0 + i * 6.0, 9.0, 18.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("6B7177")
		mat.roughness = 0.7
		stack.material_override = mat
		asm.parent.add_child(stack)
		var collar := MeshInstance3D.new()
		var ring := CylinderMesh.new()
		ring.top_radius = 0.82
		ring.bottom_radius = 0.82
		ring.height = 0.5
		collar.mesh = ring
		collar.position = asm.grid_origin + Vector3(50.0 + i * 6.0, 14.5, 18.0)
		var hazard := StandardMaterial3D.new()
		hazard.albedo_color = Color("FFD21F")
		hazard.emission_enabled = true
		hazard.emission = Color("FFD21F")
		hazard.emission_energy_multiplier = 1.4
		collar.material_override = hazard
		asm.parent.add_child(collar)
	asm.sign("BOILER HOUSE // 04", Vector3(52.0, 3.4, -0.1), 0.0, 90, Color("E6E8E3"), true)
	hooks["plant"] = asm.grid_origin + Vector3(52.0, 0.1, 10.0)


## The two links that make the buildings one works: an enclosed ground link from the works to the
## motor pool, and an overhead conveyor bridge to the boiler house.
func _links() -> void:
	# Ground link: 12 m of low corridor from the works' west door to the motor pool's east face.
	for k in 3:
		var x := -12.0 + k * 4.0
		for sy in [-1, 1]:
			asm.place_at("wall_4x4", Vector3(x + 2.0, 0.0, 10.0 + sy * 2.0), 0.0)
		asm.place_at("ceiling_4x4", Vector3(x + 2.0, 3.4, 10.0), 0.0)
	asm.place_at("ceiling_4x4", Vector3(-11.0, 3.4, 10.0), 0.0)
	asm.light(Vector3(-6.0, 3.0, 10.0), Color("E8EEF2"), 1.6, 8.0, false)
	asm.sign("TO WORKS", Vector3(-11.9, 2.2, 8.1), 0.0, 70, Color("C8FF1E"), true)
	hooks["west_link"] = asm.grid_origin + Vector3(-6.0, 0.1, 10.0)
	# Overhead: the conveyor leaves the plant, crosses the east avenue on a gantry and lands on
	# the works' roof plant deck.
	for i in 2:
		var x := 36.0 + i * 4.0
		asm.place_at("conveyor_4m", Vector3(x + 2.0, 5.60, 6.0), 0.0)
	asm.place_at("gantry_4m", Vector3(40.0, 0.0, 6.0), PI * 0.5)
	asm.place_at("gantry_4m", Vector3(36.0, 0.0, 6.0), PI * 0.5)
	asm.place_at("pipe_bundle_4m", Vector3(38.0, 4.60, 8.6), PI * 0.5)
	asm.place_at("pipe_bundle_4m", Vector3(38.0, 4.60, 10.4), PI * 0.5)


# --- yard ---------------------------------------------------------------------------------------

## Cable trenches, crates, the fuel farm, the lift headframe and the yard furniture. Every 8 m of
## yard has something at knee or head height to read.
func _yard_services() -> void:
	# Trenches: one along the north wall, one down the east yard, lids hazard-striped.
	for i in 7:
		asm.prop("cable_trench_4m", Vector3(-26.0 + i * 4.0, 0.0, -13.0), 0.0)
	for i in 6:
		asm.prop("cable_trench_4m", Vector3(58.0, 0.0, 26.0 - i * 4.0), PI * 0.5)
	# Fuel farm in the south-west corner: drums on a spill bund, hazard decal, a drum rack.
	for i in 4:
		for j in 2:
			asm.prop("barrel", Vector3(-28.0 + i * 0.9, 0.0, 30.0 + j * 0.9), 0.0)
	asm.prop("cover_low", Vector3(-25.0, 0.0, 34.0), 0.0)
	asm.decal("res://materials/textures/decal_hazard.png", Vector3(-26.0, 0.06, 31.0), 0.0,
			Vector3(6.0, 1.0, 6.0))
	asm.sign("FUEL // 05", Vector3(-30.0, 2.4, 32.0), PI * 0.5, 90, Color("FFD21F"), true)
	# Spares and cargo in the gate yard and along the south avenue: the compound is working.
	for entry in [
		[Vector3(20.0, 0.0, -10.0), 0.2], [Vector3(21.3, 0.0, -10.1), 0.5],
		[Vector3(20.6, 1.2, -10.0), 0.1], [Vector3(28.0, 0.0, -8.0), 0.8],
		[Vector3(34.0, 0.0, 14.0), 0.3], [Vector3(40.0, 0.0, 30.0), 0.6],
		[Vector3(44.0, 0.0, 36.0), 0.0], [Vector3(45.3, 0.0, 36.1), 0.4],
	]:
		asm.prop("crate_1_2", entry[0], float(entry[1]))
	for entry in [
		[Vector3(30.0, 0.0, -12.0), 0.5], [Vector3(24.0, 0.0, 26.0), 0.0],
		[Vector3(12.0, 0.0, 34.0), 0.4], [Vector3(52.0, 0.0, 26.0), 0.2],
	]:
		asm.prop("cover_high", entry[0], float(entry[1]))
	asm.prop("rack_industrial", Vector3(24.0, 0.0, -6.0), PI)
	# The burst bay: a 1.2 m crate stack outside the arm, the step a thruster charge needs.
	asm.prop("crate_1_2", Vector3(26.0, 0.0, -17.5), 0.05)
	asm.prop("crate_1_2", Vector3(27.4, 0.0, -17.4), 0.3)
	asm.prop("terminal_console", Vector3(9.0, 0.0, -13.2), PI)
	# The lift headframe: the compound's one tall landmark, over the shaft down to the core deck.
	_lift_head()
	hooks["yard"] = asm.grid_origin + Vector3(26.0, 0.1, -4.0)
	hooks["south_yard"] = asm.grid_origin + Vector3(30.0, 0.1, 30.0)


## The insertion apron: the drop plate outside the north fence. Khai's "land on the edge of the
## complex" — the runner touches down on poured concrete in the grass under the wall, with the
## gate to the west, the crates that make the burst over the fence to the east, and the works
## reading over the coping. The plate sits at compound level so the fence is the 4.3 m climb the
## parkour is tuned for, and it is carried down to the falling ground by two courses of footing.
func _insertion_apron() -> void:
	var plate := Rect2i(4, -8, 5, 3)
	asm.floor_rect(plate, 0.0)
	# One hazard lane along the drop line, not the whole plate: the guide spends about 5% of a frame
	# on signal colour, and a 20 x 12 m slab poured end to end in hazard yellow is a yellow frame
	# with no dark to be a pool against.
	for i in range(plate.position.x, plate.end.x):
		asm.place("floor_4x4_hazard", asm.cell_xform(Vector2i(i, -6), 0.0))
		for row in [-9.0, -4.5]:
			asm.place("perimeter_footing_4x4",
					asm.edge_xform(Vector2i(i, plate.position.y), RoomBuilder.Side.NORTH, row), false)
	for j in range(plate.position.y, -5):
		for row in [-9.0, -4.5]:
			asm.place("perimeter_footing_4x4",
					asm.edge_xform(Vector2i(plate.position.x, j), RoomBuilder.Side.WEST, row), false)
			asm.place("perimeter_footing_4x4",
					asm.edge_xform(Vector2i(plate.end.x - 1, j), RoomBuilder.Side.EAST, row), false)
	var centre := Vector3(26.0, 0.0, -26.0)
	asm.decal("res://materials/textures/decal_hazard.png", centre + Vector3(0.0, 0.06, -4.6), 0.0,
			Vector3(14.0, 1.0, 2.2))
	asm.sign("LZ // 00", centre + Vector3(0.0, 2.6, -5.6), 0.0, 140, Color("C8FF1E"))
	asm.sign("DROP 01 // manta", centre + Vector3(0.0, 1.4, -5.4), 0.0, 76, Color("FF6A1A"), true)
	asm.sign("FACILITY EDGE // 04", centre + Vector3(-7.8, 2.2, 0.0), -PI * 0.5, 72,
			Color("E6E8E3"), true)
	asm.prop("crate_1_2", centre + Vector3(-4.2, 0.0, 3.0), 0.3)
	asm.prop("crate_1_2", centre + Vector3(-3.0, 0.0, 3.2), 0.1)
	asm.prop("barrel", centre + Vector3(4.6, 0.0, 2.4), 0.0)
	asm.prop("cover_low", centre + Vector3(2.0, 0.0, 4.4), 0.0)
	asm.prop("guard_post", centre + Vector3(-6.6, 0.0, 4.6), PI * 0.5)
	asm.light(centre + Vector3(0.0, 4.6, 4.4), Color("E8EEF2"), 1.5, 9.0, true)
	# The plate had one acid spot four metres over it and nothing else: a green pool on a slab in a
	# black field. It is a place to land on, so it gets a landing rig of its own (mast floods across
	# the markings, the gate lit at the end of a bollard path, the works reading over the wall).
	var gate: Vector3 = hooks.get("compound_gate", asm.grid_origin + Vector3(10.0, 0.0, -17.4))
	if gate is Vector3:
		gate = gate - asm.grid_origin
	hooks.merge(LandingLights.new(asm).install(centre, gate))
	# Cover around the plate, not on it: the clump stands off the north-west corner, out of the
	# 4.6 m the landed camera orbits through. Planted on the slab's own line, the pines put a canopy
	# pad between the camera and the runner for the whole hold after touchdown.
	_growth(Vector3(17.0, 0.0, -34.0), 8, 3.2)
	hooks["drop"] = asm.grid_origin + Vector3(26.0, 0.25, -25.0)
	hooks["insertion"] = asm.grid_origin + Vector3(26.0, 0.25, -25.0)


## Reed clumps and umbrella pines around the plate: the drop has to land in cover, not on a slab in
## the open, and the pines are what give the wall its scale when the runner looks up.
func _growth(at: Vector3, pines: int, spread: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4407
	var pine := _mesh("res://assets/environment/vegetation/pine_a.glb", "pine_a_lod0")
	var reed := _mesh("res://assets/environment/vegetation/reed_a.glb", "reed_a_lod0")
	if pine:
		for i in pines:
			var node := MeshInstance3D.new()
			node.mesh = pine
			node.position = asm.grid_origin + at + Vector3(rng.randf_range(-spread, spread), -1.0,
					rng.randf_range(-spread * 0.6, spread * 0.6))
			node.rotation.y = rng.randf() * TAU
			node.scale = Vector3.ONE * rng.randf_range(1.0, 1.5)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			asm.parent.add_child(node)
	if reed:
		for i in 26:
			var node := MeshInstance3D.new()
			node.mesh = reed
			node.position = asm.grid_origin + at + Vector3(rng.randf_range(-spread - 4.0, spread + 4.0),
					0.0, rng.randf_range(-spread, spread))
			node.rotation.y = rng.randf() * TAU
			node.scale = Vector3.ONE * rng.randf_range(0.8, 1.5)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			asm.parent.add_child(node)


func _mesh(path: String, node_name: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var root := packed.instantiate()
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.name == node_name and mi.mesh:
			var mesh := mi.mesh
			root.free()
			return mesh
	root.free()
	return null


## A winding headframe over the lift shaft: four raked legs, a sheave deck at 14 m, hazard bands
## and the depth stencil. The player reads the way down from anywhere in the yard.
func _lift_head() -> void:
	var base := Vector3(42.0, 0.0, 34.0)
	var legs := [
		Vector3(-2.4, 0.0, -2.4), Vector3(2.4, 0.0, -2.4), Vector3(-2.4, 0.0, 2.4),
		Vector3(2.4, 0.0, 2.4),
	]
	for leg in legs:
		asm.place_at("column_4m", base + leg + Vector3(0.0, 0.0, 0.0), 0.0)
		asm.place_at("column_4m", base + leg * 0.82 + Vector3(0.0, 4.0, 0.0), 0.0)
		asm.place_at("column_4m", base + leg * 0.6 + Vector3(0.0, 8.0, 0.0), 0.0)
	# Sheave deck.
	asm.place_at("floor_4x4", base + Vector3(0.0, 12.0, 0.0), 0.0)
	asm.place_at("beam_4m", base + Vector3(0.0, 12.4, -1.6), 0.0)
	asm.place_at("beam_4m", base + Vector3(0.0, 12.4, 1.6), 0.0)
	asm.place_at("catwalk_4m", base + Vector3(0.0, 12.6, 2.4), PI * 0.5)
	asm.place_at("rail_4m", base + Vector3(0.0, 12.6, 3.0), PI * 0.5)
	# Winding sheaves: two wheels over the shaft mouth.
	for i in 2:
		var wheel := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.75
		torus.outer_radius = 1.05
		wheel.mesh = torus
		wheel.position = asm.grid_origin + base + Vector3(-1.1 + i * 2.2, 13.4, 0.0)
		wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("34383D")
		mat.metallic = 0.8
		mat.roughness = 0.35
		wheel.material_override = mat
		asm.parent.add_child(wheel)
	asm.sign("SUB // LIFT 02", base + Vector3(0.0, 13.9, 3.2), PI, 96, Color("C8FF1E"), true)
	asm.sign("L3  -24", base + Vector3(0.0, 4.2, -2.9), PI, 80, Color("E6E8E3"), true)
	asm.decal("res://materials/textures/decal_hazard.png", base + Vector3(0.0, 0.06, 0.0), 0.0,
			Vector3(6.0, 1.0, 6.0))
	asm.light(base + Vector3(0.0, 3.2, 0.0), Color("C8FF1E"), 2.2, 10.0, false)
	hooks["lift_head"] = asm.grid_origin + base + Vector3(0.0, 0.5, 0.0)
	hooks["lift_shaft"] = asm.grid_origin + base


## Overhead services between the buildings: pipe runs and ducts on the gantries, so the yard reads
## as a working plant from below as well as above.
func _overhead() -> void:
	for i in 3:
		asm.place_at("gantry_4m", Vector3(20.0 + i * 4.0, 0.0, 22.0), PI * 0.5)
		asm.place_at("conveyor_4m", Vector3(21.0 + i * 4.0, 5.60, 22.0), 0.0)
	for i in 4:
		asm.place_at("pipe_bundle_4m", Vector3(46.0, 5.40, 24.0 + i * 4.0), PI * 0.5)
		asm.place_at("beam_4m", Vector3(44.4, 5.20, 24.0 + i * 4.0), PI * 0.5)
	asm.place_at("gantry_4m", Vector3(46.0, 0.0, 34.0), PI * 0.5)
	asm.place_at("gantry_4m", Vector3(46.0, 0.0, 26.0), PI * 0.5)
	asm.place_at("duct_4m", Vector3(34.0, 5.10, -8.0), 0.0)
	asm.place_at("duct_4m", Vector3(30.0, 5.10, -8.0), 0.0)


## Yard lighting: five masts, each a real spot aimed down so the yard has pools and terminators
## rather than a flat wash. Six wall lamps already run along the north wall.
func _lighting() -> void:
	for entry in [
		[Vector3(-27.0, 0.0, -11.0), Vector3(-20.0, 0.0, -4.0)],
		[Vector3(57.0, 0.0, -11.0), Vector3(48.0, 0.0, -4.0)],
		[Vector3(-27.0, 0.0, 35.0), Vector3(-22.0, 0.0, 30.0)],
		[Vector3(56.0, 0.0, 36.0), Vector3(50.0, 0.0, 32.0)],
		[Vector3(30.0, 0.0, 12.0), Vector3(30.0, 0.0, 20.0)],
	]:
		var at: Vector3 = entry[0]
		var aim: Vector3 = entry[1]
		asm.prop("floodlight_mast", at, 0.0)
		var lamp := SpotLight3D.new()
		lamp.position = asm.grid_origin + at + Vector3(0.0, 8.6, 0.0)
		asm.parent.add_child(lamp)
		lamp.look_at(asm.grid_origin + aim, Vector3.UP)
		lamp.light_color = Color("FFE7C4")
		lamp.light_energy = 5.6
		lamp.spot_range = 36.0
		lamp.spot_angle = 46.0
		lamp.spot_angle_attenuation = 0.85
		lamp.light_volumetric_fog_energy = 1.6
		lamp.shadow_enabled = true
		lamp.shadow_bias = 0.08


## Paint and stencils: the compound's unit numbers, the gate lane marks and the fence warnings,
## which are what make 96 m of wall read as a facility rather than a fence around a field.
func _graphics() -> void:
	asm.sign("SECTOR 44 // ORDNANCE WORKS", Vector3(-2.0, 3.6, -15.6), PI, 92, Color("E6E8E3"))
	asm.sign("02", Vector3(-16.0, 3.6, -15.6), PI, 360, Color("D9DCD6"))
	asm.sign("03", Vector3(30.0, 3.6, -15.6), PI, 360, Color("D9DCD6"))
	asm.sign("NO ENTRY // LIVE RANGE", Vector3(50.0, 3.4, 39.6), 0.0, 80, Color("FF2A3D"), true)
	asm.sign("FENCE LIVE // 11 kV", Vector3(-4.0, 2.2, -16.2), PI, 60, Color("FFD21F"), true)
	for i in 4:
		asm.decal("res://materials/textures/decal_seal_band.png",
				Vector3(-24.0 + i * 16.0, 0.06, 38.0), 0.0, Vector3(10.0, 1.0, 3.0))
	asm.decal("res://materials/textures/decal_sector.png", Vector3(26.0, 0.06, -6.0), 0.0,
			Vector3(6.0, 1.0, 2.4))
