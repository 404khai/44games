## Assembles facility rooms from the 4 m module kit: merges render geometry per material (a handful
## of meshes per level instead of one node per module) and emits box colliders from the kit's
## collider table, so physics never sees a chamfer.
class_name RoomBuilder
extends RefCounted

const M := FacilityKit.MODULE
const FONT_DISPLAY := "res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf"
const FONT_MONO := "res://assets/ui/fonts/SpaceMono-Bold.ttf"

enum Side { NORTH, SOUTH, WEST, EAST }

var parent: Node3D
var body: StaticBody3D
var meshes_root: Node3D
var signs_root: Node3D
## Name of the room currently being built, used for node names.
var room_name := "room"
## World position of cell (0, 0), so a facility can be placed anywhere on the terrain.
var grid_origin := Vector3.ZERO

var _tools: Dictionary = {}
var _decal_spots: Dictionary = {}
var _colliders: Array[Array] = []
var _shape_cache: Dictionary = {}


func _init(host: Node3D) -> void:
	parent = host
	meshes_root = Node3D.new()
	meshes_root.name = "Geometry"
	host.add_child(meshes_root)
	body = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	host.add_child(body)
	signs_root = Node3D.new()
	signs_root.name = "Signage"
	host.add_child(signs_root)


static func side_vector(side: int) -> Vector2i:
	match side:
		Side.NORTH: return Vector2i(0, -1)
		Side.SOUTH: return Vector2i(0, 1)
		Side.WEST: return Vector2i(-1, 0)
		_: return Vector2i(1, 0)


static func side_yaw(side: int) -> float:
	match side:
		Side.NORTH: return 0.0
		Side.SOUTH: return 0.0
		_: return PI * 0.5


# --- placement ----------------------------------------------------------------------------------

func place(piece: String, xform: Transform3D, collide := true) -> void:
	var kit := FacilityKit.meshes()
	var mesh: Mesh = kit.get(piece)
	if mesh == null:
		push_warning("kit piece not found: " + piece)
		return
	for s in mesh.get_surface_count():
		var mat: Material = InteriorMaterials.for_kit(mesh.surface_get_material(s))
		var st: SurfaceTool = _tools.get(mat)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(mat)
			_tools[mat] = st
		st.append_from(mesh, s, xform)
	if collide:
		for entry in FacilityKit.COLLIDERS.get(piece, []):
			var size: Vector3 = entry[0]
			var centre: Vector3 = entry[1]
			var shape := _box_shape(size)
			_colliders.append([shape, xform * Transform3D(Basis.IDENTITY, centre)])


func _trimesh_shape(xform: Transform3D, piece := "stair_flight") -> ConcavePolygonShape3D:
	var mesh: Mesh = FacilityKit.meshes().get(piece)
	var faces := PackedVector3Array()
	if mesh:
		for surf in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surf)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices = arrays[Mesh.ARRAY_INDEX]
			if indices == null or (indices as PackedInt32Array).is_empty():
				for v in verts:
					faces.append(xform * v)
			else:
				for i in indices:
					faces.append(xform * verts[i])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	return shape


func _box_shape(size: Vector3) -> BoxShape3D:
	var key := "%.3f_%.3f_%.3f" % [size.x, size.y, size.z]
	var shape: BoxShape3D = _shape_cache.get(key)
	if shape == null:
		shape = BoxShape3D.new()
		shape.size = size
		_shape_cache[key] = shape
	return shape


## Places a module on the grid: cell (i, j) with its centre at ((i+0.5)*4, y, (j+0.5)*4).
func cell_xform(cell: Vector2i, y: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw),
			grid_origin + Vector3((cell.x + 0.5) * M, y, (cell.y + 0.5) * M))


func floor_rect(cells: Rect2i, y: float, hazard := false) -> void:
	var piece := "floor_4x4_hazard" if hazard else "floor_4x4"
	for j in range(cells.position.y, cells.end.y):
		for i in range(cells.position.x, cells.end.x):
			place(piece, cell_xform(Vector2i(i, j), y))


func ceiling_rect(cells: Rect2i, y: float, warm := false) -> void:
	var piece := "ceiling_4x4_warm" if warm else "ceiling_4x4"
	for j in range(cells.position.y, cells.end.y):
		for i in range(cells.position.x, cells.end.x):
			place(piece, cell_xform(Vector2i(i, j), y))


## A wall module on one cell's edge. `y` is the floor level of the wall's base.
func wall_at(cell: Vector2i, side: int, y: float, piece := "wall_4x4") -> void:
	var xf := edge_xform(cell, side, y)
	place(piece, xf)


## The placement of a module on one cell edge, origin at the bottom of the piece and on the cell
## boundary. Public so perimeter fences and yard structures follow the same grid as the rooms.
func edge_xform(cell: Vector2i, side: int, y: float) -> Transform3D:
	var cx := grid_origin.x + (cell.x + 0.5) * M
	var cz := grid_origin.z + (cell.y + 0.5) * M
	var gy := grid_origin.y + y
	var xform: Transform3D
	match side:
		Side.NORTH:
			xform = Transform3D(Basis.IDENTITY, Vector3(cx, gy, grid_origin.z + cell.y * M))
		Side.SOUTH:
			xform = Transform3D(Basis(Vector3.UP, PI), Vector3(cx, gy, grid_origin.z + (cell.y + 1) * M))
		Side.WEST:
			xform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(grid_origin.x + cell.x * M, gy, cz))
		_:
			xform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(grid_origin.x + (cell.x + 1) * M, gy, cz))
	return xform


## Runs a wall along one side of a rect. `skip` lists cell indices along that side to leave open or
## to fill with a doorway.
func wall_run(cells: Rect2i, side: int, y: float, piece := "wall_4x4",
		skip: Array = []) -> void:
	var list := _side_cells(cells, side)
	var index := 0
	for cell in list:
		if not skip.has(index):
			wall_at(cell, side, y, piece)
		index += 1


func _side_cells(cells: Rect2i, side: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	match side:
		Side.NORTH:
			for i in range(cells.position.x, cells.end.x):
				out.append(Vector2i(i, cells.position.y))
		Side.SOUTH:
			for i in range(cells.position.x, cells.end.x):
				out.append(Vector2i(i, cells.end.y - 1))
		Side.WEST:
			for j in range(cells.position.y, cells.end.y):
				out.append(Vector2i(cells.position.x, j))
		_:
			for j in range(cells.position.y, cells.end.y):
				out.append(Vector2i(cells.end.x - 1, j))
	return out


## A doorway module with a clearance reader, plus the sliding leaf standing open or closed.
func doorway(cell: Vector2i, side: int, y: float, closed := false) -> void:
	var xf := edge_xform(cell, side, y)
	place("wall_door_4x4", xf)
	if closed:
		place("door_leaf", xf)
	else:
		# Leaf parked to one side of the opening, against the wall.
		var offset := Basis(Vector3.UP, side_yaw(side)) * Vector3(-2.36, 0, 0)
		place("door_leaf", Transform3D(xf.basis, xf.origin + offset))


## One stair flight of 16 x 0.25 m steps, placed by cell centre.
func stair_flight(cell: Vector2i, y: float, yaw := 0.0) -> void:
	stair_at(Vector3((cell.x + 0.5) * M, y, (cell.y + 0.5) * M), yaw)


## A flight at an explicit world position. The exported module sits with its run centred between
## local z = -4.4 and z = +2.0, so the mesh is shifted to start at the placement point and climb
## toward local -Z. Collision is the exact stair mesh: a box approximation kept leaving treads
## unsupported, and the player has to be able to walk every stair in the facility.
func stair_at(pos: Vector3, yaw := 0.0, piece := "stair_flight") -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), grid_origin + pos) * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.4))
	place(piece, xf, false)
	var shape := _trimesh_shape(xf, piece)
	_colliders.append([shape, Transform3D(Basis.IDENTITY, Vector3.ZERO)])


## A climbable region in front of a wall, panel or ladder. `at` is the base of the region on the
## level floor; `normal_yaw` points away from the surface the runner climbs (the area's local +Z).
## The box is what the controller's sphere query finds, so it must sit on the surface, not behind
## it.
func climb(kind: int, at: Vector3, height: float, span: float, depth := 0.6,
		stand_off := 0.34) -> ClimbSurface:
	var area := ClimbSurface.new()
	area.name = "Climb_%s_%s" % [ClimbSurface.Kind.keys()[kind].to_lower(), str(grid_origin + at)]
	area.kind = kind
	area.stand_off = stand_off
	area.climb_height = height
	area.lateral_tolerance = span * 0.5
	var shape := BoxShape3D.new()
	shape.size = Vector3(span, height, depth)
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	col.position = Vector3(0.0, height * 0.5, 0.0)
	area.add_child(col)
	area.transform = Transform3D(Basis.IDENTITY, grid_origin + at)
	parent.add_child(area)
	return area


func prop(piece: String, at: Vector3, yaw := 0.0, collide := true) -> void:
	place(piece, Transform3D(Basis(Vector3.UP, yaw), grid_origin + at), collide)


## Free placement in grid-local metres, for stairs and ledges that do not sit on a cell centre.
func place_at(piece: String, at: Vector3, yaw := 0.0, collide := true) -> void:
	place(piece, Transform3D(Basis(Vector3.UP, yaw), grid_origin + at), collide)


func world(cell: Vector2i, y: float) -> Vector3:
	return grid_origin + Vector3((cell.x + 0.5) * M, y, (cell.y + 0.5) * M)


# --- signage ------------------------------------------------------------------------------------

## A practical light: a fixture in the ceiling aimed down, which is what an interior practical is.
## Omnis used to hang here at 2.6x the authored energy, which lit every bay evenly and left no shadow
## anywhere -- the flat interior the lighting brief calls out. A downward spot with shadows gives the
## room a floor pool, a wall terminator and something for the haze to shape. The volumetric energy is
## what puts the lamp's own colour into the room's air: with the interior preset's thin fog a lamp at
## 2.0 leaves no cone at all, and the deck goes back to being a box with a bright floor.
func light(at: Vector3, colour := Color("DCE6EA"), energy := 2.4, range := 11.0,
		shadows := true) -> void:
	var lamp := SpotLight3D.new()
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.spot_range = range
	# A 58 degree cone on a 3 m ceiling covers a 1.7 m pool and never touches the walls, which is why
	# a sub-level's rooms were black above the floor even once their practicals were in the right
	# place: the paint only reads where the cone lands. Wide and soft, so a lamp lights its room.
	lamp.spot_angle = 78.0
	lamp.spot_angle_attenuation = 0.55
	lamp.spot_attenuation = 0.9
	lamp.light_volumetric_fog_energy = 3.2
	lamp.shadow_enabled = shadows
	lamp.shadow_bias = 0.08
	lamp.shadow_normal_bias = 2.5
	lamp.rotation_degrees = Vector3(-90, 0, 0)
	lamp.transform = Transform3D(lamp.transform.basis, grid_origin + at)
	parent.add_child(lamp)
	# A low-energy omni at the fixture is the room's wash: the spot paints the floor and the walls
	# inside its cone, and without a wash of the same colour the ceiling above the lamp and the
	# corners outside the cone stay at the black floor and the room reads as a hole with a puddle.
	var wash := OmniLight3D.new()
	wash.light_color = colour
	wash.light_energy = 1.0
	wash.omni_range = 5.5
	wash.omni_attenuation = 1.2
	wash.light_volumetric_fog_energy = 0.55
	wash.shadow_enabled = false
	wash.transform = Transform3D(Basis.IDENTITY, grid_origin + at - Vector3(0.0, 0.35, 0.0))
	parent.add_child(wash)


func spot(at: Vector3, colour := Color("DCE6EA"), energy := 4.0, range := 14.0,
		angle := 38.0) -> void:
	var lamp := SpotLight3D.new()
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.spot_range = range
	lamp.spot_angle = angle
	lamp.spot_attenuation = 1.2
	lamp.light_volumetric_fog_energy = 3.4
	lamp.shadow_enabled = true
	lamp.shadow_bias = 0.08
	lamp.shadow_normal_bias = 2.5
	lamp.rotation_degrees = Vector3(-90, 0, 0)
	lamp.transform = Transform3D(lamp.transform.basis, grid_origin + at)
	parent.add_child(lamp)


## A bare omni: a room's wash or a prop's glow, at low energy. Never the room's key -- a room's key is
## the shadowed spot in `light()` -- but the light that keeps the paint between the pools readable.
func omni(at: Vector3, colour := Color("DCE6EA"), energy := 1.2, range := 8.0) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.omni_range = range
	lamp.omni_attenuation = 1.3
	lamp.light_volumetric_fog_energy = 0.6
	lamp.shadow_enabled = false
	lamp.transform = Transform3D(Basis.IDENTITY, grid_origin + at)
	parent.add_child(lamp)


func sign(text: String, at: Vector3, yaw: float, size := 96, color := Color("E6E8E3"),
		mono := false) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = load(FONT_MONO if mono else FONT_DISPLAY)
	label.font_size = size
	label.modulate = color
	label.outline_size = 0
	label.pixel_size = 0.004
	label.double_sided = false
	label.shaded = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.transform = Transform3D(Basis(Vector3.UP, yaw), grid_origin + at)
	signs_root.add_child(label)


func decal(texture_path: String, at: Vector3, yaw: float, size: Vector3) -> void:
	# Two decals on the same square metre double-blend and brighten the band they share, so a
	# second one at the same place and texture is a placement mistake, not a look.
	var spot := grid_origin + at
	var key := "%s@%.2f,%.2f,%.2f" % [texture_path.get_file(), spot.x, spot.y, spot.z]
	if _decal_spots.has(key):
		push_warning("decal already placed at " + key)
		return
	_decal_spots[key] = true
	var decal := Decal.new()
	decal.texture_albedo = load(texture_path)
	decal.size = size
	decal.upper_fade = 0.05
	decal.lower_fade = 0.05
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 40.0
	decal.distance_fade_length = 8.0
	decal.transform = Transform3D(Basis(Vector3.UP, yaw), grid_origin + at)
	signs_root.add_child(decal)


# --- finish -------------------------------------------------------------------------------------

## Commits merged meshes and colliders into the scene. Call once per level group.
func commit() -> void:
	for mat in _tools:
		var st: SurfaceTool = _tools[mat]
		var mesh := st.commit()
		if mesh == null:
			continue
		var instance := MeshInstance3D.new()
		instance.name = "Merged_" + (mat.resource_name if mat else "kit")
		instance.mesh = mesh
		instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		meshes_root.add_child(instance)
	_tools.clear()
	for entry in _colliders:
		var cs := CollisionShape3D.new()
		cs.shape = entry[0]
		cs.transform = entry[1]
		body.add_child(cs)
	_colliders.clear()

