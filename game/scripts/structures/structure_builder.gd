## Assembles structure interiors from a Blender kit on its strict module grid.
##
## The sibling of `RoomBuilder` (the 4 m facility kit), generalised for the CAPY-20 structure kits:
## arbitrary module sizes, dynamic pieces that stay as their own nodes, luminaires that carry a
## real light, and door leaves parented to a node named `Door_Pivot` so door logic can drive them.
##
## Static geometry is merged per material (a handful of draw calls per level instead of one per
## module) and colliders are axis-aligned boxes from `StructureKit.COLLIDERS`, so physics never sees
## a chamfer. Stairs add their own step colliders because a flight's silhouette cannot be a box.
class_name StructureBuilder
extends RefCounted

const MESH_CHUNK_TRIANGLES := 90000

var kit_id: String
var parent: Node3D
var body: StaticBody3D
var meshes_root: Node3D
var dynamic_root: Node3D
## World position of grid cell (0, 0): lets a structure be placed anywhere.
var grid_origin := Vector3.ZERO

var _module := 4.0
var _tools: Dictionary = {}
var _colliders: Array = []
var _shape_cache: Dictionary = {}
var _uses: Dictionary = {}
var door_pivots: Array[Node3D] = []
var lights: Array[Node3D] = []


func _init(host: Node3D, id: String = "oil") -> void:
	kit_id = id
	parent = host
	_module = float(StructureKit.info(id)["module"])
	meshes_root = Node3D.new()
	meshes_root.name = "Geometry"
	host.add_child(meshes_root)
	dynamic_root = Node3D.new()
	dynamic_root.name = "Dynamic"
	host.add_child(dynamic_root)
	body = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	host.add_child(body)


func module_size() -> float:
	return _module


# --- placement ------------------------------------------------------------------------------------

## Places one kit piece. Static pieces are merged, dynamic pieces become their own nodes.
func place(piece: String, xform: Transform3D, collide := true) -> void:
	var mesh: Mesh = StructureKit.meshes(kit_id).get(piece)
	if mesh == null:
		push_warning("structure kit %s has no piece %s" % [kit_id, piece])
		return
	_uses[piece] = int(_uses.get(piece, 0)) + 1
	if StructureKit.is_dynamic(piece):
		var node := MeshInstance3D.new()
		node.name = "%s_%d" % [piece, _uses[piece]]
		node.mesh = mesh
		dynamic_root.add_child(node)
		node.transform = xform
		if collide:
			_attach_leaf_body(node, piece, xform, true)
		return
	_merge(mesh, xform)
	if collide:
		for entry in StructureKit.colliders(kit_id, piece):
			var size: Vector3 = entry[0]
			var centre: Vector3 = entry[1]
			_colliders.append([_box_shape(size), xform * Transform3D(Basis.IDENTITY, centre)])


func _merge(mesh: Mesh, xform: Transform3D) -> void:
	var scale := InteriorMaterials.kit_scale(kit_id)
	for s in mesh.get_surface_count():
		var mat: Material = InteriorMaterials.for_kit(mesh.surface_get_material(s), scale)
		var st: SurfaceTool = _tools.get(mat)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(mat)
			_tools[mat] = st
		st.append_from(mesh, s, xform)


func _box_shape(size: Vector3) -> BoxShape3D:
	var key := "%.3f_%.3f_%.3f" % [size.x, size.y, size.z]
	var shape: BoxShape3D = _shape_cache.get(key)
	if shape == null:
		shape = BoxShape3D.new()
		shape.size = size
		_shape_cache[key] = shape
	return shape


func add_box(size: Vector3, xform: Transform3D) -> void:
	_colliders.append([_box_shape(size), xform])


## Cell (i, j) has its centre at ((i+0.5)*module, y, (j+0.5)*module) from the grid origin.
func cell_xform(cell: Vector2i, y: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw),
			grid_origin + Vector3((cell.x + 0.5) * _module, y, (cell.y + 0.5) * _module))


## A wall module on one side of a cell: NORTH is -Z, SOUTH +Z, WEST -X, EAST +X.
func edge_xform(cell: Vector2i, side: int, y: float) -> Transform3D:
	var cx := grid_origin.x + (cell.x + 0.5) * _module
	var cz := grid_origin.z + (cell.y + 0.5) * _module
	var gy := grid_origin.y + y
	match side:
		0:
			return Transform3D(Basis.IDENTITY, Vector3(cx, gy, grid_origin.z + cell.y * _module))
		1:
			return Transform3D(Basis(Vector3.UP, PI),
					Vector3(cx, gy, grid_origin.z + (cell.y + 1) * _module))
		2:
			return Transform3D(Basis(Vector3.UP, -PI * 0.5),
					Vector3(grid_origin.x + cell.x * _module, gy, cz))
		_:
			return Transform3D(Basis(Vector3.UP, PI * 0.5),
					Vector3(grid_origin.x + (cell.x + 1) * _module, gy, cz))


func _side_cells(cells: Rect2i, side: int) -> Array:
	var out := []
	match side:
		0:
			for i in range(cells.position.x, cells.end.x):
				out.append(Vector2i(i, cells.position.y))
		1:
			for i in range(cells.position.x, cells.end.x):
				out.append(Vector2i(i, cells.end.y - 1))
		2:
			for j in range(cells.position.y, cells.end.y):
				out.append(Vector2i(cells.position.x, j))
		_:
			for j in range(cells.position.y, cells.end.y):
				out.append(Vector2i(cells.end.x - 1, j))
	return out


func floor_rect(cells: Rect2i, y: float, piece := "floor_4x4") -> void:
	for j in range(cells.position.y, cells.end.y):
		for i in range(cells.position.x, cells.end.x):
			place(piece, cell_xform(Vector2i(i, j), y))


func ceiling_rect(cells: Rect2i, y: float, piece: String) -> void:
	for j in range(cells.position.y, cells.end.y):
		for i in range(cells.position.x, cells.end.x):
			place(piece, cell_xform(Vector2i(i, j), y))


## Runs a wall module along one side of a rect; `skip` cell indices are left open.
func wall_run(cells: Rect2i, side: int, y: float, piece: String, skip: Array = [],
		collide := true) -> void:
	var index := 0
	for cell in _side_cells(cells, side):
		if not skip.has(index):
			place(piece, edge_xform(cell, side, y), collide)
		index += 1


# --- doors ----------------------------------------------------------------------------------------

## A door: the leaf mesh hinged at `hinge`, parented to a `Door_Pivot` node so any door logic can
## drive it. `hinge` is the world transform of the hinge line, with +X pointing along the opening.
func door(leaf_piece: String, hinge: Transform3D, opts := {}) -> StructureDoor:
	var leaf: Mesh = StructureKit.meshes(kit_id).get(leaf_piece)
	if leaf == null:
		push_warning("structure kit %s has no leaf %s" % [kit_id, leaf_piece])
		return null
	var pivot := Node3D.new()
	pivot.name = "Door_Pivot" if door_pivots.is_empty() else "Door_Pivot_%d" % (door_pivots.size() + 1)
	pivot.transform = hinge
	dynamic_root.add_child(pivot)
	var node := MeshInstance3D.new()
	node.name = "Leaf"
	node.mesh = leaf
	pivot.add_child(node)
	_attach_leaf_body(node, leaf_piece, Transform3D.IDENTITY, true)
	door_pivots.append(pivot)
	var door := StructureDoor.new()
	door.name = "Door_%s_%d" % [leaf_piece, door_pivots.size()]
	door.pivot = pivot
	door.open_angle = float(opts.get("open_angle", 96.0))
	door.open_seconds = float(opts.get("open_seconds", 0.55))
	door.lever_radius = float(opts.get("lever_radius", 3.2))
	door.close_after = float(opts.get("close_after", 0.0))
	door.starts_open = bool(opts.get("starts_open", false))
	door.label = String(opts.get("label", ""))
	dynamic_root.add_child(door)
	door.transform = Transform3D(Basis(), hinge.origin)
	door.bind()
	return door


## The moving collider that travels with a leaf (a door or a dynamic prop).
func _attach_leaf_body(node: MeshInstance3D, piece: String, xform: Transform3D,
		local := false) -> void:
	var entries := StructureKit.colliders(kit_id, piece)
	if entries.is_empty():
		return
	var holder := StaticBody3D.new()
	holder.collision_layer = 1
	holder.collision_mask = 0
	if not local:
		holder.transform = xform
	for entry in entries:
		var cs := CollisionShape3D.new()
		cs.shape = _box_shape(entry[0])
		cs.position = entry[1]
		holder.add_child(cs)
	node.add_child(holder)


# --- luminaires -----------------------------------------------------------------------------------

## Places a luminaire piece as its own node with a light, so lighting can be driven at runtime.
## `light_offset` moves the light off the fixture body; `kind` picks the light shape.
func fixture(piece: String, xform: Transform3D, opts := {}) -> StructureLight:
	var mesh: Mesh = StructureKit.meshes(kit_id).get(piece)
	if mesh == null:
		push_warning("structure kit %s has no fixture %s" % [kit_id, piece])
		return null
	var node := StructureLight.new()
	node.name = "Light_%s_%d" % [piece, lights.size()]
	node.transform = xform
	node.energy = float(opts.get("energy", 1.8))
	node.light_range = float(opts.get("range", 6.0))
	node.colour = opts.get("colour", Color("E8F4F8"))
	node.spot = bool(opts.get("spot", false))
	node.flicker_amount = float(opts.get("flicker", 0.0))
	dynamic_root.add_child(node)
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = mesh
	node.add_child(mi)
	node.build_light(Vector3(opts.get("at", Vector3(0, -0.25, 0))))
	lights.append(node)
	return node


# --- circulation ----------------------------------------------------------------------------------

## One collider per step of a flight (shared box shapes). Flights rise along the piece's local -Z,
## which is where the Blender authoring puts them once the glTF axes are converted.
func step_colliders(base: Transform3D, steps: int, rise: float, run: float, width: float) -> void:
	for i in steps:
		add_box(Vector3(width, rise, run),
				base * Transform3D(Basis.IDENTITY,
						Vector3(0, rise * (i + 0.5), -run * (i + 0.5))))


## A stair flight: places the piece and emits its step colliders.
func stairs(piece: String, base: Transform3D, steps: int, rise: float, run: float,
		width: float) -> void:
	place(piece, base)
	step_colliders(base, steps, rise, run, width)


## A walking ramp collision for a stair flight, when a single sloped box fits better than steps.
func ramp(size: Vector3, centre: Transform3D) -> void:
	add_box(size, centre)


# --- output ---------------------------------------------------------------------------------------

func commit() -> void:
	var index := 0
	for mat in _tools:
		var st: SurfaceTool = _tools[mat]
		var mesh: ArrayMesh = st.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var node := MeshInstance3D.new()
		node.name = "Merged_%02d" % index
		node.mesh = mesh
		meshes_root.add_child(node)
		index += 1
	for entry in _colliders:
		var cs := CollisionShape3D.new()
		cs.shape = entry[0]
		cs.transform = entry[1]
		body.add_child(cs)
	_tools.clear()
	_colliders.clear()
