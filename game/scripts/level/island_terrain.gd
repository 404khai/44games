## The island's ground: height field, render mesh, collision and the height queries that the
## scatter, the level dressing and gameplay threads all use.
##
## The height field is authored in `art/blender/environment/island/build_island_heightmap.py`,
## which also writes `island_layout.json`. Everything downstream reads those two files, so the
## mesh, the collision, the planting and the objective placement cannot drift apart.
class_name IslandTerrain
extends Node3D

const GRID := 640
const EXTENT := 800.0
const CELL := EXTENT / GRID
const H_MIN := -10.0
const H_MAX := 74.0
const SEA_LEVEL := 1.15
const HALF := EXTENT * 0.5

@export var heightmap_path := "res://levels/island/data/island_height.u16"
@export var layout_path := "res://levels/island/data/island_layout.json"
## Chunk size in height-field cells. 64 cells = 80 m, which culls well from most viewpoints.
@export var chunk_cells := 64
@export var build_collision := true

var heights := PackedFloat32Array()
var layout: Dictionary = {}
var chunk_root: Node3D
var body: StaticBody3D
## Wall-clock cost of the last terrain build, for the perf report.
var build_msec := 0

var _terrain_material: ShaderMaterial


func _ready() -> void:
	if heights.is_empty():
		load_heightmap()
	if layout.is_empty():
		layout = _read_json(layout_path)
	build()


func load_heightmap() -> void:
	var bytes := FileAccess.get_file_as_bytes(heightmap_path)
	assert(not bytes.is_empty(), "missing height field: " + heightmap_path)
	var count := bytes.size() / 2
	heights.resize(count)
	var offset := 0
	for i in count:
		var v := bytes[offset] | (bytes[offset + 1] << 8)
		heights[i] = H_MIN + float(v) / 65535.0 * (H_MAX - H_MIN)
		offset += 2


func build() -> void:
	var started := Time.get_ticks_msec()
	_terrain_material = _make_material()
	chunk_root = Node3D.new()
	chunk_root.name = "Chunks"
	add_child(chunk_root)
	var faces := PackedVector3Array()
	var chunks := GRID / chunk_cells
	for cz in chunks:
		for cx in chunks:
			_build_chunk(cx, cz, faces)
	if build_collision and not faces.is_empty():
		body = StaticBody3D.new()
		body.name = "TerrainBody"
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var mesh_shape := ConcavePolygonShape3D.new()
		mesh_shape.backface_collision = true
		mesh_shape.set_faces(faces)
		shape.shape = mesh_shape
		body.add_child(shape)
		add_child(body)
	build_msec = Time.get_ticks_msec() - started


func _build_chunk(cx: int, cz: int, faces: PackedVector3Array) -> void:
	var gx0 := cx * chunk_cells
	var gz0 := cz * chunk_cells
	var span := chunk_cells + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(span * span)
	normals.resize(span * span)
	var any_land := false
	for j in span:
		var gz := gz0 + j
		var wz := -HALF + gz * CELL
		for i in span:
			var gx := gx0 + i
			var wx := -HALF + gx * CELL
			var idx := j * span + i
			verts[idx] = Vector3(wx, _h_index(gx, gz), wz)
			normals[idx] = _normal_index(gx, gz)
			if heights[_index(gx, gz)] > SEA_LEVEL - 0.6:
				any_land = true
	if not any_land:
		return

	var indices := PackedInt32Array()
	for j in chunk_cells:
		for i in chunk_cells:
			var a := j * span + i
			var b := a + 1
			var c := a + span
			var d := c + 1
			if not _cell_is_land(gx0 + i, gz0 + j):
				continue
			indices.append_array([a, c, b, b, c, d])
			if build_collision:
				faces.append(verts[a])
				faces.append(verts[c])
				faces.append(verts[b])
				faces.append(verts[b])
				faces.append(verts[c])
				faces.append(verts[d])
	if indices.is_empty():
		return

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _terrain_material)
	var instance := MeshInstance3D.new()
	instance.name = "Chunk_%02d_%02d" % [cx, cz]
	instance.mesh = mesh
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	chunk_root.add_child(instance)


func _cell_is_land(gx: int, gz: int) -> bool:
	var sea := SEA_LEVEL - 0.35
	return (heights[_index(gx, gz)] > sea or heights[_index(gx + 1, gz)] > sea
			or heights[_index(gx, gz + 1)] > sea or heights[_index(gx + 1, gz + 1)] > sea)


func _make_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://levels/island/terrain.gdshader")
	mat.set_shader_parameter("sea_level", SEA_LEVEL)
	return mat


# --- height queries -------------------------------------------------------------------------

## Bilinear height at a world position, matching the collision surface to within a centimetre.
func height_at(x: float, z: float) -> float:
	var fx := (x + HALF) / CELL
	var fz := (z + HALF) / CELL
	var x0 := int(floor(fx))
	var z0 := int(floor(fz))
	var tx := fx - x0
	var tz := fz - z0
	var h00 := heights[_index(x0, z0)]
	var h10 := heights[_index(x0 + 1, z0)]
	var h01 := heights[_index(x0, z0 + 1)]
	var h11 := heights[_index(x0 + 1, z0 + 1)]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func normal_at(x: float, z: float) -> Vector3:
	var d := CELL
	var dx := height_at(x - d, z) - height_at(x + d, z)
	var dz := height_at(x, z - d) - height_at(x, z + d)
	return Vector3(dx, 2.0 * d, dz).normalized()


## Slope in degrees from horizontal.
func slope_at(x: float, z: float) -> float:
	return rad_to_deg(acos(clampf(normal_at(x, z).y, -1.0, 1.0)))


func is_land(x: float, z: float) -> bool:
	return height_at(x, z) > SEA_LEVEL


func is_inside(x: float, z: float) -> bool:
	return absf(x) < HALF - CELL and absf(z) < HALF - CELL


func _index(gx: int, gz: int) -> int:
	return clampi(gz, 0, GRID - 1) * GRID + clampi(gx, 0, GRID - 1)


func _h_index(gx: int, gz: int) -> float:
	return heights[_index(gx, gz)]


func _normal_index(gx: int, gz: int) -> Vector3:
	var dx := heights[_index(gx - 1, gz)] - heights[_index(gx + 1, gz)]
	var dz := heights[_index(gx, gz - 1)] - heights[_index(gx, gz + 1)]
	return Vector3(dx, 2.0 * CELL, dz).normalized()


func _read_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}
