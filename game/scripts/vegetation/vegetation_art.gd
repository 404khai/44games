## Plant art shared by the island scatter and the grass lab: pulls a species' LOD mesh out of its
## `.glb` and dresses it in the interaction shader. Split out so the test scene renders the exact
## mesh, material and wind a level uses, instead of a stand-in.
class_name VegetationArt
extends RefCounted

const ART_DIR := "res://assets/environment/vegetation/"
const SHADER := "res://levels/island/foliage.gdshader"


## LOD 0 or 1 mesh for a species, or null when the asset is missing on this checkout.
static func mesh(species: String, lod: int) -> Mesh:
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
	return (found.duplicate() as Mesh)


## The species' foliage material, tuned per kind. `source` is the glb's own material, which carries
## the authored base colour the wind and interaction pass then modulate.
static func material(species: String, source: Material) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	var source_name := source.resource_name if source else ""
	var colour := Color("2F4A3F")
	var tip := Color("3E5C4A")
	var height := 1.0
	var sway := 0.10
	if source is BaseMaterial3D:
		colour = (source as BaseMaterial3D).albedo_color
	if species.begins_with("pine"):
		colour = Color("16241F") if "Foliage" in source_name else Color("241F1B")
		tip = Color("22392E")
		height = 11.0
		sway = 0.06
	elif species.begins_with("grass") or species.begins_with("reed"):
		colour = Color("2C3A29") if "Dry" not in source_name else Color("4A5238")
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
	# shrubs and pines answer a body less than grass does; rock not at all
	if species.begins_with("rock"):
		mat.set_shader_parameter("interact_response", 0.0)
	elif species.begins_with("shrub") or species.begins_with("pine"):
		mat.set_shader_parameter("interact_response", 0.35)
	Vegetation.register_material(mat)
	return mat


static func dress(mesh: Mesh, species: String, cache: Dictionary) -> void:
	for s in mesh.get_surface_count():
		var src := mesh.surface_get_material(s)
		var key := "%s/%s" % [species, src.resource_name if src else "default"]
		var mat: ShaderMaterial = cache.get(key)
		if mat == null:
			mat = material(species, src)
			cache[key] = mat
		mesh.surface_set_material(s, mat)
