## The island the runner drops onto: a fogged marsh clearing ringed by umbrella pines, with the
## facility block that the mission heads for standing in the haze as the one acid landmark.
## Built procedurally so the intro owns no shared level files; the spawn transform is what the
## drop hands to the controller.
class_name DropIsland
extends Node3D

const SIZE := 1700.0
const CELL := 6.0
const CLEARING := 26.0
const FACILITY_AT := Vector3(26.0, 0.0, -92.0)

const MUD := Color("#2A3029")
const MUD_LIGHT := Color("#43503F")
const WATER := Color("#35D5D1")
const FOLIAGE := Color("#2F4A3F")
const TRUNK := Color("#2B2E27")
const REED := Color("#5A6B4E")
const HULL_WHITE := Color("#D9DCD6")
const ORANGE := Color("#E5541C")
const COBALT := Color("#1E35C8")
const ACID := Color("#C8FF1E")
const HAZARD := Color("#FFD21F")

var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _planting := FastNoiseLite.new()


func _ready() -> void:
	_noise.seed = 4711
	_noise.frequency = 0.006
	_noise.fractal_octaves = 3
	_detail.seed = 90210
	_detail.frequency = 0.05
	_detail.fractal_octaves = 2
	_planting.seed = 1234
	_planting.frequency = 0.02
	_build_ground()
	_build_water()
	_build_forest()
	_build_reeds()
	_build_facility()
	_build_landmarks()
	_build_distant_islands()


## Where the runner touches down, facing the facility.
func spawn_transform() -> Transform3D:
	var direction := (Vector3(FACILITY_AT.x, 0.0, FACILITY_AT.z) - global_position).normalized()
	var yaw := atan2(-direction.x, -direction.z)
	return Transform3D(Basis(Vector3.UP, yaw), to_global(Vector3(0.0, 0.02, 0.0)))


func height_at(x: float, z: float) -> float:
	var distance := sqrt(x * x + z * z)
	var h := _noise.get_noise_2d(x, z) * 7.5 + absf(_detail.get_noise_2d(x * 0.6, z * 0.6)) * 3.2
	# Marsh channels: long shallow cuts that hold water and break up the silhouette from the air.
	var channel := sin((x * 0.9 + z * 0.35) * 0.021 + _noise.get_noise_2d(x * 0.3, z * 0.3) * 1.8)
	h -= smoothstep(0.62, 1.0, absf(channel)) * 2.0
	var clearing := clampf((distance - CLEARING * 0.6) / (CLEARING * 0.9), 0.0, 1.0)
	h *= clearing
	var shore := clampf((distance - 660.0) / 140.0, 0.0, 1.0)
	return h - shore * shore * 13.0


func _build_ground() -> void:
	var steps := int(SIZE / CELL)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in steps:
		for ix in steps:
			var x0 := -SIZE * 0.5 + float(ix) * CELL
			var z0 := -SIZE * 0.5 + float(iz) * CELL
			var a := Vector3(x0, height_at(x0, z0), z0)
			var b := Vector3(x0 + CELL, height_at(x0 + CELL, z0), z0)
			var c := Vector3(x0 + CELL, height_at(x0 + CELL, z0 + CELL), z0 + CELL)
			var d := Vector3(x0, height_at(x0, z0 + CELL), z0 + CELL)
			for vertex in [a, b, c, a, c, d]:
				var tint := MUD.lerp(MUD_LIGHT, clampf(0.5 + _detail.get_noise_2d(vertex.x, vertex.z), 0.0, 1.0))
				surface.set_color(tint)
				surface.add_vertex(vertex)
	surface.generate_normals()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.82
	surface.set_material(material)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = surface.commit()
	add_child(ground)

	# One flat collision slab under the clearing: the intro only ever walks a few metres of it,
	# and the level that follows owns the real collision.
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(SIZE, 2.0, SIZE)
	shape.shape = box
	shape.position.y = -1.0
	body.add_child(shape)
	add_child(body)


func _build_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE * 6.0, SIZE * 6.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = WATER
	material.emission_enabled = true
	material.emission = WATER
	material.emission_energy_multiplier = 0.1
	material.roughness = 0.06
	material.metallic = 0.15
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color.a = 0.86
	var water := MeshInstance3D.new()
	water.name = "Marsh"
	water.mesh = plane
	water.material_override = material
	water.position.y = -2.1
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _build_forest() -> void:
	var trunks := MultiMeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.3
	trunk_mesh.height = 11.0
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 1
	trunks.multimesh = MultiMesh.new()
	trunks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	trunks.multimesh.mesh = trunk_mesh

	var canopies := MultiMeshInstance3D.new()
	var canopy_mesh := CylinderMesh.new()
	canopy_mesh.top_radius = 0.0
	canopy_mesh.bottom_radius = 2.6
	canopy_mesh.height = 0.5
	canopy_mesh.radial_segments = 7
	canopy_mesh.rings = 1
	canopies.multimesh = MultiMesh.new()
	canopies.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	canopies.multimesh.mesh = canopy_mesh

	var trunk_xforms: Array[Transform3D] = []
	var canopy_xforms: Array[Transform3D] = []
	var pad_mesh := CylinderMesh.new()
	pad_mesh.top_radius = 0.6
	pad_mesh.bottom_radius = 2.6
	pad_mesh.height = 0.9
	pad_mesh.radial_segments = 9
	pad_mesh.rings = 2
	for cluster in 420:
		var angle := fmod(float(cluster) * 2.399963, TAU)
		var radius := lerpf(30.0, 700.0, sqrt(float(cluster) / 420.0))
		var centre := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		centre.x += _planting.get_noise_2d(centre.x, centre.z) * 26.0
		centre.z += _planting.get_noise_2d(centre.z + 100.0, centre.x) * 26.0
		if Vector2(centre.x - FACILITY_AT.x, centre.z - FACILITY_AT.z).length() < 42.0:
			continue
		var count := 3 + int(fmod(float(cluster) * 7.0, 5.0))
		for i in count:
			var offset := Vector3(_planting.get_noise_2d(centre.x + float(i) * 9.0, centre.z) * 7.0, 0.0,
					_planting.get_noise_2d(centre.z + float(i) * 5.0, centre.x) * 7.0)
			var at := centre + offset
			if Vector2(at.x, at.z).length() < CLEARING + 6.0:
				continue
			if height_at(at.x, at.z) < -1.2:
				continue
			var height := 9.0 + absf(_planting.get_noise_2d(at.x, at.z + 40.0)) * 7.0
			var lean := _planting.get_noise_2d(at.x + 30.0, at.z) * 0.12
			var ground := Vector3(at.x, height_at(at.x, at.z), at.z)
			var basis := Basis(Vector3.FORWARD, lean) * Basis(Vector3.BACK, lean * 0.6)
			trunk_xforms.append(Transform3D(basis.scaled(Vector3(1.0, height / 11.0, 1.0)),
					ground + Vector3(0, height * 0.5, 0)))
			# Umbrella crown: three wide pads, widest in the middle, thinning to the top.
			var scales := [1.35, 1.9, 1.1]
			for p in 3:
				var pad_y := height * (0.70 + float(p) * 0.12)
				var pad_scale: float = scales[p]
				canopy_xforms.append(Transform3D(basis.scaled(Vector3(pad_scale, 1.4, pad_scale)),
						ground + Vector3(lean * pad_y * 0.6, pad_y, 0.0)))

	trunks.multimesh.instance_count = trunk_xforms.size()
	trunks.multimesh.mesh = trunk_mesh
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = TRUNK
	trunk_material.roughness = 0.85
	trunks.material_override = trunk_material
	for i in trunk_xforms.size():
		trunks.multimesh.set_instance_transform(i, trunk_xforms[i])
	canopies.multimesh.instance_count = canopy_xforms.size()
	canopies.multimesh.mesh = pad_mesh
	var canopy_material := StandardMaterial3D.new()
	canopy_material.albedo_color = FOLIAGE
	canopy_material.roughness = 0.78
	canopy_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	canopies.material_override = canopy_material
	for i in canopy_xforms.size():
		canopies.multimesh.set_instance_transform(i, canopy_xforms[i])
	trunks.name = "PineTrunks"
	canopies.name = "PineCanopies"
	add_child(trunks)
	add_child(canopies)


func _build_reeds() -> void:
	var reeds := MultiMeshInstance3D.new()
	reeds.name = "Reeds"
	var blade := BoxMesh.new()
	blade.size = Vector3(0.09, 1.2, 0.09)
	reeds.multimesh = MultiMesh.new()
	reeds.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	reeds.multimesh.mesh = blade
	var count := 5200
	var xforms: Array[Transform3D] = []
	for i in count:
		var angle := fmod(float(i) * 2.399963, TAU)
		var radius := 18.0 + sqrt(float(i) / float(count)) * 520.0
		var at := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		at.x += _planting.get_noise_2d(at.x * 2.0, at.z) * 9.0
		at.z += _planting.get_noise_2d(at.z * 2.0, at.x + 50.0) * 9.0
		var h := height_at(at.x, at.z)
		if h < -0.9:
			continue
		var scale := 0.6 + absf(_planting.get_noise_2d(at.x, at.z)) * 1.1
		xforms.append(Transform3D(Basis(Vector3.UP, angle).scaled(Vector3(1.0, scale, 1.0)),
				Vector3(at.x, h + scale * 0.42, at.z)))
	reeds.multimesh.instance_count = xforms.size()
	for i in xforms.size():
		reeds.multimesh.set_instance_transform(i, xforms[i])
	var material := StandardMaterial3D.new()
	material.albedo_color = REED
	material.roughness = 0.8
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	reeds.material_override = material
	add_child(reeds)


func _build_facility() -> void:
	var root := Node3D.new()
	root.name = "Facility"
	root.position = Vector3(FACILITY_AT.x, height_at(FACILITY_AT.x, FACILITY_AT.z), FACILITY_AT.z)
	root.rotation.y = deg_to_rad(-18.0)
	add_child(root)
	var hull := _material(HULL_WHITE, 0.68)
	var concrete := _material(Color("#6B7177"), 0.72)
	_part(root, Vector3(46, 17, 28), Vector3(0, 8.5, 0), hull)
	_part(root, Vector3(46.4, 2.4, 28.4), Vector3(0, 11.4, 0), _material(ORANGE, 0.45))
	_part(root, Vector3(48, 1.4, 30), Vector3(0, 0.7, 0), concrete)
	_part(root, Vector3(18, 9, 1.2), Vector3(6, 4.5, 14.2), _material(COBALT, 0.5))
	_part(root, Vector3(9, 26, 9), Vector3(-14, 13, -6), hull)
	_part(root, Vector3(9.4, 1.1, 9.4), Vector3(-14, 22, -6), _material(ORANGE, 0.45))
	# Hazard banding at the apron edge and a gantry mast so the silhouette is not a slab.
	for i in 24:
		_part(root, Vector3(2.1, 0.18, 0.5), Vector3(-21.0 + float(i) * 1.85, 1.5, 15.2),
				_material(HAZARD if i % 2 == 0 else Color("#0A0B0D"), 0.5))
	_part(root, Vector3(1.4, 20, 1.4), Vector3(19, 24, 12), concrete)
	_part(root, Vector3(6.0, 8.0, 0.6), Vector3(19, 21, 12), _material(ORANGE, 0.45))
	var beacon := _part(root, Vector3(1.4, 1.4, 1.4), Vector3(19, 34.6, 12), _glow(ACID, 2.6))  # the drop beacon: bright, but its colour has to survive AgX
	var landing_light := OmniLight3D.new()
	landing_light.position = Vector3(19, 33.0, 12)
	landing_light.light_color = ACID
	landing_light.light_energy = 2.2
	landing_light.omni_range = 22.0
	root.add_child(landing_light)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_label(root, "07", Vector3(-13, 12.4, 14.35), 7.0, HULL_WHITE)
	_label(root, "HANGAR  02  //  EXTRACTION", Vector3(6, 8.0, 14.25), 0.9, HULL_WHITE)
	var flare := OmniLight3D.new()
	flare.position = Vector3(-14, 24.0, -6)
	flare.light_color = ACID
	flare.light_energy = 4.0
	flare.omni_range = 26.0
	root.add_child(flare)


func _build_distant_islands() -> void:
	for i in 3:
		var angle := deg_to_rad(-8.0 + float(i) * 26.0)
		var distance := 1500.0 + float(i) * 300.0
		var centre := Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
		var root := Node3D.new()
		root.position = centre
		add_child(root)
		var ridge := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 210.0 + float(i) * 90.0
		mesh.bottom_radius = 520.0 + float(i) * 160.0
		mesh.height = 30.0 + float(i) * 8.0
		mesh.radial_segments = 9
		ridge.mesh = mesh
		ridge.material_override = _material(Color("#2E3B3E"), 0.85)
		ridge.position.y = -6.0
		root.add_child(ridge)
		# A tooth line of pines on the ridge, for the silhouette the style guide asks for.
		for t in 26:
			var trunk := MeshInstance3D.new()
			var crown := CylinderMesh.new()
			crown.top_radius = 3.0
			crown.bottom_radius = 15.0
			crown.height = 6.0
			crown.radial_segments = 7
			trunk.mesh = crown
			trunk.material_override = _material(Color("#22302B"), 0.9)
			var spread := 380.0
			trunk.position = Vector3(cos(float(t) * 2.4) * spread * 0.5, 14.0 + float(t % 5) * 2.0,
					sin(float(t) * 1.7) * spread * 0.4)
			root.add_child(trunk)


func _build_landmarks() -> void:
	# Distant silhouettes so the horizon has structure under the fog.
	for i in 2:
		var angle := deg_to_rad(-158.0 + float(i) * 22.0)
		var distance := 900.0 + float(i) * 140.0
		var at := Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
		var root := Node3D.new()
		root.position = at
		add_child(root)
		var height := 26.0 + float(i) * 10.0
		_part(root, Vector3(46, height, 38), Vector3(0, height * 0.5 - 6.0, 0),
				_material(Color("#5B6668"), 0.85))
	var needle := Node3D.new()
	needle.position = Vector3(-120.0, 0.0, 180.0)
	add_child(needle)
	_part(needle, Vector3(1.6, 74, 1.6), Vector3(0, 33, 0), _material(HULL_WHITE, 0.7))
	_part(needle, Vector3(4.2, 1.6, 4.2), Vector3(0, 66, 0), _glow(ORANGE, 2.4))


func _part(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance


func _label(parent: Node3D, text: String, at: Vector3, size: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = preload("res://assets/ui/fonts/SairaExtraCondensed-Bold.ttf")
	label.font_size = 220
	label.pixel_size = size / 220.0
	label.modulate = color
	label.position = at
	label.shaded = true
	parent.add_child(label)
	return label


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material
