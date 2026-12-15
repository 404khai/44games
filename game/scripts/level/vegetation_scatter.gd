## Plants the island: umbrella pines in clusters, wind-bent coastal grass, marsh reeds, shrubs and
## shore rocks, instanced through MultiMesh per chunk so each chunk can drop its detail with
## distance. Species art comes from `art/blender/environment/vegetation/build_vegetation.py`.
class_name VegetationScatter
extends Node3D

const ART_DIR := "res://assets/environment/vegetation/"
const SHADER := "res://levels/island/foliage.gdshader"
const CHUNK := 64.0

## density per 100 m^2 inside each species' allowed band
@export var pine_density := 0.055
@export var grass_density := 2.6
@export var reed_density := 1.1
@export var shrub_density := 0.30
@export var rock_density := 0.09
@export var seed_value := 20261215
## Detail distances: near mesh inside `near_m`, coarse mesh out to `far_m`.
@export var near_m := 58.0
@export var far_m := 430.0

var terrain: IslandTerrain
var route: PackedVector2Array = PackedVector2Array()
var counts := {}
var build_msec := 0

var _rng := RandomNumberGenerator.new()
var _species: Dictionary = {}
var _materials: Dictionary = {}
var _root: Node3D


func _ready() -> void:
	pass


func build(with_terrain: IslandTerrain, route_points: PackedVector2Array) -> void:
	var started := Time.get_ticks_msec()
	terrain = with_terrain
	route = route_points
	_rng.seed = seed_value
	_root = Node3D.new()
	_root.name = "Instances"
	add_child(_root)
	_load_species()
	_scatter_chunked()
	build_msec = Time.get_ticks_msec() - started


# --- asset loading ------------------------------------------------------------------------------

func _load_species() -> void:
	for name in ["pine_a", "pine_b", "pine_c", "grass_a", "grass_b", "reed_a", "shrub_a", "rock_a",
			"rock_b", "vine_a"]:
		var lod: Array[Mesh] = []
		for i in 2:
			var mesh := _extract_mesh(name, i)
			if mesh != null:
				lod.append(mesh)
		if not lod.is_empty():
			_species[name] = lod


func _extract_mesh(species: String, lod: int) -> Mesh:
	var path := ART_DIR + species + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var root := packed.instantiate()
	var found: Mesh = null
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.name == species + "_lod%d" % lod or (found == null and lod == 1 and mi.name.ends_with("lod1")):
			found = mi.mesh
	if found == null:
		for child in root.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				found = mi.mesh
				break
	root.free()
	if found == null:
		return null
	var mesh := found.duplicate() as Mesh
	_apply_foliage_materials(mesh, species)
	return mesh


func _apply_foliage_materials(mesh: Mesh, species: String) -> void:
	for s in mesh.get_surface_count():
		var src := mesh.surface_get_material(s)
		var key := "%s/%s" % [species, src.resource_name if src else "default"]
		var mat: ShaderMaterial = _materials.get(key)
		if mat == null:
			mat = _make_material(species, src)
			_materials[key] = mat
		mesh.surface_set_material(s, mat)


func _make_material(species: String, src: Material) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	var colour := Color("2F4A3F")
	var tip := Color("3E5C4A")
	var height := 1.0
	var sway := 0.10
	if src is BaseMaterial3D:
		colour = (src as BaseMaterial3D).albedo_color
	if species.begins_with("pine"):
		colour = Color("16241F") if "Foliage" in (src.resource_name if src else "") else Color("241F1B")
		tip = Color("22392E")
		height = 11.0
		sway = 0.06
	elif species.begins_with("grass") or species.begins_with("reed"):
		colour = Color("2C3A29") if "Dry" not in (src.resource_name if src else "") else Color("4A5238")
		tip = Color("55663F")
		height = 1.1 if species.begins_with("grass") else 1.6
		sway = 0.16
	elif species.begins_with("shrub"):
		colour = Color("15261F")
		tip = Color("24382C")
		height = 1.0
		sway = 0.05
	elif species.begins_with("rock"):
		colour = Color("23262A")
		tip = Color("343A3D")
		height = 1.0
		sway = 0.0
	else:
		height = 3.0
		sway = 0.05
	mat.set_shader_parameter("base_color", colour)
	mat.set_shader_parameter("tip_color", tip)
	mat.set_shader_parameter("height_hint", height)
	mat.set_shader_parameter("sway_strength", sway)
	return mat


# --- scatter ------------------------------------------------------------------------------------

func _scatter_chunked() -> void:
	var half := IslandTerrain.EXTENT * 0.5
	var per_chunk := {}
	var steps := int(ceil(IslandTerrain.EXTENT / CHUNK))
	for cz in steps:
		for cx in steps:
			var key := Vector2i(cx, cz)
			var bucket := {"pine_a": [], "pine_b": [], "pine_c": [], "grass_a": [], "grass_b": [],
					"reed_a": [], "shrub_a": [], "rock_a": [], "rock_b": []}
			_fill_chunk(cx, cz, half, bucket)
			if _bucket_is_empty(bucket):
				continue
			per_chunk[key] = bucket
	for key in per_chunk:
		_emit_chunk(key, per_chunk[key])


func _bucket_is_empty(bucket: Dictionary) -> bool:
	for k in bucket:
		if not bucket[k].is_empty():
			return false
	return true


func _fill_chunk(cx: int, cz: int, half: float, bucket: Dictionary) -> void:
	var origin := Vector2(-half + cx * CHUNK, -half + cz * CHUNK)
	var area := CHUNK * CHUNK / 100.0
	# Pines: clusters rather than an even spread.
	var pine_tries := int(area * pine_density * 1.6)
	for i in pine_tries:
		var p := origin + Vector2(_rng.randf(), _rng.randf()) * CHUNK
		if not _pine_ok(p):
			continue
		var cluster := _rng.randi_range(4, 7)
		for c in cluster:
			var jitter := Vector2(_rng.randf_range(-7, 7), _rng.randf_range(-7, 7))
			var q := p + jitter
			if not _pine_ok(q):
				continue
			var species: String = ["pine_a", "pine_b", "pine_c"][_rng.randi_range(0, 2)]
			# Three size classes so a stand has trunks at 0.7, 1.0 and 1.35 scale rather than one silhouette.
			var size_class: float = [0.70, 1.0, 1.35][_rng.randi_range(0, 2)]
			bucket[species].append(_instance(q, size_class * _rng.randf_range(0.92, 1.08), _rng.randf() * TAU))

	for i in int(area * grass_density):
		var p := origin + Vector2(_rng.randf(), _rng.randf()) * CHUNK
		if not _grass_ok(p):
			continue
		var species: String = "grass_a" if _rng.randf() < 0.65 else "grass_b"
		bucket[species].append(_instance(p, _rng.randf_range(0.7, 1.5), _rng.randf() * TAU))

	for i in int(area * reed_density):
		var p := origin + Vector2(_rng.randf(), _rng.randf()) * CHUNK
		if not _reed_ok(p):
			continue
		bucket["reed_a"].append(_instance(p, _rng.randf_range(0.7, 1.3), _rng.randf() * TAU))

	for i in int(area * shrub_density):
		var p := origin + Vector2(_rng.randf(), _rng.randf()) * CHUNK
		if not _shrub_ok(p):
			continue
		bucket["shrub_a"].append(_instance(p, _rng.randf_range(0.7, 1.3), _rng.randf() * TAU))

	for i in int(area * rock_density):
		var p := origin + Vector2(_rng.randf(), _rng.randf()) * CHUNK
		if not _rock_ok(p):
			continue
		var species: String = "rock_a" if _rng.randf() < 0.6 else "rock_b"
		bucket[species].append(_instance(p, _rng.randf_range(0.5, 1.6), _rng.randf() * TAU))


func _instance(p: Vector2, scale: float, yaw: float) -> Transform3D:
	var y := terrain.height_at(p.x, p.y)
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
	return Transform3D(basis, Vector3(p.x, y - 0.12, p.y))


func _distance_to_route(p: Vector2) -> float:
	var best := 1e9
	for i in range(route.size() - 1):
		var a := route[i]
		var b := route[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _on_pad(p: Vector2) -> bool:
	var pad: Dictionary = terrain.layout.get("facility_pad", {})
	if pad.is_empty():
		return false
	var c: Array = pad["center"]
	var h: Array = pad["half"]
	return absf(p.x - float(c[0])) < float(h[0]) + 4.0 and absf(p.y - float(c[1])) < float(h[1]) + 4.0


func _pine_ok(p: Vector2) -> bool:
	if not terrain.is_inside(p.x, p.y) or _on_pad(p):
		return false
	var h := terrain.height_at(p.x, p.y)
	if h < 5.0 or h > 44.0:
		return false
	if terrain.slope_at(p.x, p.y) > 32.0:
		return false
	var d := _distance_to_route(p)
	if d < 7.0:
		return false
	return true


func _grass_ok(p: Vector2) -> bool:
	if not terrain.is_inside(p.x, p.y) or _on_pad(p):
		return false
	var h := terrain.height_at(p.x, p.y)
	if h < IslandTerrain.SEA_LEVEL + 0.9 or h > 40.0:
		return false
	if terrain.slope_at(p.x, p.y) > 30.0:
		return false
	if _distance_to_route(p) > 150.0:
		return false
	return true


func _reed_ok(p: Vector2) -> bool:
	if not terrain.is_inside(p.x, p.y):
		return false
	var h := terrain.height_at(p.x, p.y)
	return h > IslandTerrain.SEA_LEVEL - 0.2 and h < IslandTerrain.SEA_LEVEL + 2.4 \
			and terrain.slope_at(p.x, p.y) < 16.0


func _shrub_ok(p: Vector2) -> bool:
	if not terrain.is_inside(p.x, p.y) or _on_pad(p):
		return false
	var h := terrain.height_at(p.x, p.y)
	if h < IslandTerrain.SEA_LEVEL + 1.0 or h > 42.0:
		return false
	return terrain.slope_at(p.x, p.y) < 34.0


func _rock_ok(p: Vector2) -> bool:
	if not terrain.is_inside(p.x, p.y) or _on_pad(p):
		return false
	var h := terrain.height_at(p.x, p.y)
	if h < IslandTerrain.SEA_LEVEL - 1.0:
		return false
	return terrain.slope_at(p.x, p.y) > 12.0 or h < IslandTerrain.SEA_LEVEL + 3.0


func _emit_chunk(key: Vector2i, bucket: Dictionary) -> void:
	var half := IslandTerrain.EXTENT * 0.5
	var centre := Vector3(-half + (key.x + 0.5) * CHUNK, 0.0, -half + (key.y + 0.5) * CHUNK)
	for species in bucket:
		var list: Array = bucket[species]
		if list.is_empty():
			continue
		counts[species] = int(counts.get(species, 0)) + list.size()
		var lods: Array = _species.get(species, [])
		for lod_index in lods.size():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = lods[lod_index]
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, list[i])
				var tint := 0.85 + _rng.randf() * 0.3
				mm.set_instance_custom_data(i, Color(tint, tint * (0.94 + _rng.randf() * 0.12),
						tint * (0.9 + _rng.randf() * 0.16), 1.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%s_lod%d" % [species, key, lod_index]
			mmi.multimesh = mm
			mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mmi.custom_aabb = AABB(centre - Vector3(CHUNK, 60, CHUNK) * 0.5,
					Vector3(CHUNK, 120, CHUNK))
			if lod_index == 0:
				mmi.visibility_range_end = near_m
				mmi.visibility_range_end_margin = 6.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			else:
				mmi.visibility_range_begin = near_m - 8.0
				mmi.visibility_range_begin_margin = 6.0
				mmi.visibility_range_end = far_m
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			_root.add_child(mmi)
